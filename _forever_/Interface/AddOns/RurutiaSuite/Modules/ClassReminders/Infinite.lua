-- 无限服职业增益、食物和武器提醒的 Runtime 生命周期与事件合并。
local _, ns = ...
if not ns.Build.Is("classic-infinite") or not ns.Build.HasModule("ClassReminders") then return end
local Adapter, View = ns.ClassReminderAdapter, ns.ClassReminderView
local TalentRole = ns.InfiniteTalentRole
if type(Adapter) ~= "table" or type(View) ~= "table" then
    error("ClassReminders infinite core requires the infinite adapter and shared view", 2)
end

local Definition = {defaultEnabled = true, defaults = {profile = {
    classEnabled = true, generalEnabled = false, intellect = true, frostArmor = true, hideResting = true, arcaneBlast = true,
    blastHighlightMode = "fixed", blastHighlightSeconds = 1.45, blastFrameStrata = "HIGH", blastFrameLevel = 20,
    fortitude = true, innerFire = false, wild = true, righteousFury = true, warlockArmor = true, elementalShield = false,
    shout = true, food = false, foodDuration = 3, foodOwnedOnly = true,
    poison = true, poisonMain = true, poisonOff = true, poisonWarnMinutes = 3,
    shamanWeapon = true, shamanWeaponMain = true, shamanWeaponOff = true, shamanWeaponWarnMinutes = 3,
}}}
local ClassRows = {
    MAGE = {
        {setting = "intellect", label = "奥术智慧", key = "class.intellect", order = 10,
            spellID = 1459, members = {{id = 1459, level = 1}, {id = 23028, level = 56}}, text = "智力没了"},
        {setting = "frostArmor", label = "护甲提醒", key = "class.frostArmor", order = 20,
            spellID = 168, members = {{id = 168, label = "霜甲术", level = 1}, {id = 7302, label = "冰甲术", level = 30},
                {id = 6117, label = "魔甲术", level = 34}, {id = 428741, label = "熔岩护甲", level = 1}}, text = "护甲没了"},
    },
    PRIEST = {
        {setting = "fortitude", label = "耐力提醒", key = "class.fortitude", order = 10,
            staminaScrolls = {[8099] = true, [8100] = true, [8101] = true, [12178] = true},
            spellID = 1243, members = {{id = 1243, level = 1}, {id = 21562, level = 48}}, text = "耐力没了"},
        {setting = "innerFire", label = "心灵之火", key = "class.innerFire", order = 20,
            spellID = 588, members = {{id = 588, level = 12}}, text = "心火没了"},
    },
    PALADIN = {
        {setting = "righteousFury", label = "正义之怒", key = "class.righteousFury", order = 10,
            spellID = 25780, members = {{id = 25780, level = 16}}, requiredTalent = 20468, tankOnly = true, text = "正义之怒没了"},
    },
    DRUID = {
        {setting = "wild", label = "爪子提醒", key = "class.wild", order = 10,
            spellID = 1126, members = {{id = 1126, level = 1}, {id = 21849, level = 50}}, text = "爪子没了"},
    },
    WARLOCK = {
        {setting = "warlockArmor", label = "护甲提醒", key = "class.warlockArmor", order = 10,
            spellID = 687, members = {{id = 687, label = "恶魔皮肤", level = 1}, {id = 706, label = "魔甲术", level = 20},
                {id = 403619, label = "邪甲术", level = 1}}, text = "护甲没了"},
    },
    SHAMAN = {
        {setting = "elementalShield", label = "元素护盾", key = "class.elementalShield", order = 10,
            spellID = 324, members = {{id = 324, level = 8}, {id = 408510, level = 1}}, text = "护盾没了"},
    },
    WARRIOR = {
        {setting = "shout", label = "怒吼提醒", key = "class.shout", order = 10,
            spellID = 6673, members = {{id = 6673, level = 1}, {id = 403215, level = 1}}, text = "怒吼没了"},
    },
}

local function Cancel(module, key)
    if module[key] then module:CancelSchedule(module[key]); module[key] = nil end
end

local blastSpells = { [400574] = true, [1239696] = true, [1239697] = true, [1239699] = true, [1239700] = true }
local blastDuration = 18
local blastModes = {fixed = true, smart = true, off = true}
local blastStrata = {LOW = true, MEDIUM = true, HIGH = true, DIALOG = true, FULLSCREEN = true, FULLSCREEN_DIALOG = true}

local function ValidBlastLevel(value)
    return type(value) == "number" and value >= 1 and value <= 100 and value == math.floor(value)
end

function Definition:ApplyBlastLayer()
    local icon, p = self.blastIcon, self.db.profile
    if not icon then return end
    local strata = blastStrata[p.blastFrameStrata] and p.blastFrameStrata or Definition.defaults.profile.blastFrameStrata
    local level = ValidBlastLevel(p.blastFrameLevel) and p.blastFrameLevel or Definition.defaults.profile.blastFrameLevel
    -- 子框体继承图标的层级。先排好同层顺序，再让移动遮罩按最终高度定位。
    if icon:GetFrameLevel() ~= level then icon:SetFrameLevel(level) end
    if icon.cooldown:GetFrameLevel() ~= level + 1 then icon.cooldown:SetFrameLevel(level + 1) end
    if icon.labels:GetFrameLevel() ~= level + 2 then icon.labels:SetFrameLevel(level + 2) end
    if ns.MoveOverlay and ns.MoveOverlay.SetTargetStrata then
        ns.MoveOverlay:SetTargetStrata(icon, strata)
    elseif icon:GetFrameStrata() ~= strata then
        icon:SetFrameStrata(strata)
    end
end

local blastKey = "class.arcaneBlast"
local foodKey = "class.food"
local weaponWarnMinutes = {[0] = true, [1] = true, [2] = true, [3] = true, [5] = true}
local numericSettings = {
    foodDuration = {[0] = true, [3] = true, [5] = true, [10] = true},
    poisonWarnMinutes = weaponWarnMinutes,
    shamanWeaponWarnMinutes = weaponWarnMinutes,
}
local weaponReminders = {
    ROGUE = { key = "class.poison", order = 110, icon = 8680, main = "poisonMain", off = "poisonOff",
        minutes = "poisonWarnMinutes", missing = "毒药没了", expiring = "毒药快没了" },
    SHAMAN = { key = "class.shamanWeapon", order = 115, icon = 8232, main = "shamanWeaponMain", off = "shamanWeaponOff",
        minutes = "shamanWeaponWarnMinutes", missing = "武器附魔没了", expiring = "武器附魔快没了" },
}
local foodCooldown = 20

local function BlastPosition(module)
    local p = module.db.profile
    if tonumber(p.blastX) and tonumber(p.blastY) then return p.blastX, p.blastY end
    -- Player-frame left edge aligned: icon center (1516, 752) in the 2560 x 1440 reference viewport.
    return UIParent:GetWidth() * (236 / 2560), -UIParent:GetHeight() * (32 / 1440)
end

function Definition:ApplyBlastPosition()
    if self.blastIcon then
        local record = self.blastIcon.__rsMoveOverlayRecord
        if record and record.dragActive then return end
        self.blastIcon:ClearAllPoints()
        self.blastIcon:SetPoint("CENTER", UIParent, "CENTER", BlastPosition(self))
    end
end

function Definition:ResetBlastPosition()
    if Adapter:IsInCombat() then return false end
    self.db.profile.blastX, self.db.profile.blastY = nil, nil
    self:ApplyBlastPosition()
    return true
end

function Definition:SetUnlocked(value)
    if value and (not self.active or not self.isMage or not self.db.profile.arcaneBlast or Adapter:IsInCombat()) then return false end
    self.blastUnlocked = value == true
    if not value then
        if self.blastOverlay then
            self.blastOverlay:Hide()
            if ns.MoveNudge and ns.MoveNudge.target == self.blastIcon then ns.MoveNudge:Hide() end
        end
        self:RenderBlast()
        return true
    end
    self:RenderBlast()
    self:ApplyBlastPosition()
    local function SetPosition(x, y)
        if Adapter:IsInCombat() then return false end
        self.db.profile.blastX, self.db.profile.blastY = x, y
        self:ApplyBlastPosition()
        return true
    end
    local function OpenSettings() return ns.UI:OpenMain("classreminders") end
    self.blastOverlay = ns.MoveOverlay:Ensure(self.blastIcon, {
        id = "ClassReminders",
        label = "奥冲层数提醒",
        createFrame = function(parent) return self:CreateFrame("Button", nil, parent, "BackdropTemplate") end,
        canInteract = function() return self.blastUnlocked and not Adapter:IsInCombat() end,
        onDragStop = function(icon)
            local x, y = icon:GetCenter()
            local cx, cy = UIParent:GetCenter()
            if x and y and cx and cy then
                local round = ns.MoveGeometry.RoundCoordinate
                SetPosition(round(x - cx), round(y - cy))
            end
        end,
        onSettings = OpenSettings,
        nudgeConfig = {
            label = "奥冲层数提醒", resetPosition = function() return self:ResetBlastPosition() end,
            getPosition = function() return BlastPosition(self) end,
            setPosition = SetPosition, applyPosition = function() self:ApplyBlastPosition() end,
            onSettings = OpenSettings,
        },
    })
    if not self.blastOverlay then self:SetUnlocked(false); return false end
    self:OwnFrame(self.blastOverlay, nil, "Arcane Blast movement")
    self.blastOverlay:Show()
    return true
end

-- 与 RSA 饰品的 ProcGlow 循环段一致。复用数字层，在冷却扫光上方、白字下方绘制。
local function CreateBlastGlow(icon, labels)
    local glow = labels:CreateTexture(nil, "ARTWORK")
    labels.blastGlow = glow
    glow:SetAtlas("UI-HUD-ActionBar-Proc-Loop-Flipbook")
    local offset = icon:GetWidth() * 0.2
    glow:SetPoint("TOPLEFT", icon, "TOPLEFT", -offset, offset)
    glow:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", offset, -offset)
    glow:Hide()

    local loop = labels:CreateAnimationGroup()
    loop:SetLooping("REPEAT")
    local flip = loop:CreateAnimation("FlipBook")
    flip:SetChildKey("blastGlow")
    flip:SetDuration(1)
    flip:SetOrder(0)
    flip:SetFlipBookRows(6)
    flip:SetFlipBookColumns(5)
    flip:SetFlipBookFrames(30)
    flip:SetFlipBookFrameWidth(0)
    flip:SetFlipBookFrameHeight(0)
    icon.blastGlow, icon.blastGlowLoop = glow, loop
end

function Definition:RenderBlast()
    local icon = self.blastIcon
    if not (self.blastStacks or self.blastUnlocked) then
        if icon and icon:IsShown() then icon:Hide() end
        return
    end
    if not icon then
        icon = self:CreateFrame("Frame", nil, UIParent, nil, nil, blastKey)
        self.blastIcon = icon
        icon:SetSize(40, 40)
        icon:SetMovable(true)
        icon:SetClampedToScreen(true)
        self:ApplyBlastPosition()
        icon:EnableMouse(false)
        local border = icon:CreateTexture(nil, "BACKGROUND")
        border:SetAllPoints()
        border:SetColorTexture(0, 0, 0, 1)
        local art = icon:CreateTexture(nil, "ARTWORK")
        ns.UI.PixelBorder:SetInset(icon, art, 1)
        art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        art:SetTexture(Adapter:GetTexture(400573))
        local cooldown = self:CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate", nil, "Arcane Blast sweep")
        icon.cooldown = cooldown
        cooldown:SetAllPoints(icon)
        cooldown:EnableMouse(false)
        cooldown:SetReverse(true)
        cooldown:SetDrawEdge(false)
        cooldown:SetDrawBling(false)
        cooldown.noCooldownCount = true
        cooldown:SetHideCountdownNumbers(true)
        local labels = self:CreateFrame("Frame", nil, icon, nil, nil, "Arcane Blast stacks")
        icon.labels = labels
        labels:SetAllPoints(icon)
        CreateBlastGlow(icon, labels)
        icon.secondsText = labels:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        icon.secondsText:SetPoint("CENTER", icon, "CENTER")
        ns.Font:ApplyFontString(icon.secondsText, ns.Font:GetDefaultFontPath(), 16, "OUTLINE")
        icon.secondsText:SetTextColor(1, 1, 1)
        icon.stackText = labels:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        icon.stackText:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
        ns.Font:ApplyFontString(icon.stackText, ns.Font:GetDefaultFontPath(), 14, "OUTLINE")
        icon.stackText:SetTextColor(1, 1, 1)
    elseif not self.blastOwned then
        self:OwnFrame(icon, nil, blastKey)
        self:OwnFrame(icon.cooldown, nil, "Arcane Blast sweep")
        self:OwnFrame(icon.labels, nil, "Arcane Blast stacks")
    end
    if not self.blastOwned then self:ApplyBlastLayer() end
    self.blastOwned = true
    icon.labels:Show()
    icon.stackText:SetText(self.blastStacks or 2)
    if self.blastStart then
        icon.cooldown:SetCooldown(self.blastStart, blastDuration)
        icon.cooldown:Show()
    else
        icon.cooldown:Hide()
        icon.secondsText:SetText("")
    end
    icon:Show()
end

local function SetBlastHighlight(icon, active)
    if not icon or icon.blastGlow:IsShown() == active then return end
    if active then
        icon.blastGlow:Show()
        icon.blastGlowLoop:Play()
    else
        icon.blastGlowLoop:Stop()
        icon.blastGlow:Hide()
    end
end

function Definition:ClearBlast()
    Cancel(self, "blastTimer")
    if self.blastWatchHaste then self:UnregisterEvent("UNIT_SPELL_HASTE") end
    self.blastWatchHaste, self.blastThreshold = nil, nil
    self.blastStacks, self.blastStart = nil, nil
    SetBlastHighlight(self.blastIcon, false)
    self:RenderBlast()
end

function Definition:UpdateBlastSeconds()
    self.blastTimer = nil
    if not self.active or not self.blastStart then return end
    local remaining = self.blastStart + blastDuration - GetTime()
    if remaining <= 0 then return self:ClearBlast() end
    local threshold = self.blastThreshold
    SetBlastHighlight(self.blastIcon, threshold ~= nil and remaining < threshold)
    -- 只预约下一个数字或高亮边界。显示取整不能参与判定。
    local seconds, delay = math.ceil(remaining), nil
    if threshold and remaining <= 2 then
        local tenths = math.max(1, math.ceil(remaining * 10 - 0.5))
        seconds = string.format("%.1f", tenths / 10)
        delay = tenths == 1 and remaining or remaining - (tenths - 0.5) / 10
    else
        delay = remaining - (seconds - 1)
    end
    self.blastIcon.secondsText:SetText(seconds)
    if threshold and remaining >= threshold then
        delay = math.min(delay, remaining - threshold + 0.001)
    end
    self.blastTimer = self:Schedule(math.max(0.001, delay), self.UpdateBlastSeconds, "Arcane Blast seconds")
end

-- 无限服五级奥冲均为 1500ms（SpellCastTimes 16）。法术急速已包含种族与临时增益。
function Definition:BlastCastSeconds()
    if type(UnitSpellHaste) ~= "function" then return end
    local ok, haste = pcall(UnitSpellHaste, "player")
    if not ok or (issecretvalue and issecretvalue(haste)) or type(haste) ~= "number" then return end
    if haste > -100 and haste < math.huge then return 1.5 / (1 + haste / 100) end
end

function Definition:RefreshBlastThreshold()
    if not self.blastStart then return end
    local p = self.db.profile
    local smart = p.blastHighlightMode == "smart"
    if smart and not self.blastWatchHaste then
        self:RegisterUnitEvent("UNIT_SPELL_HASTE", self.RefreshBlastThreshold, "player")
    elseif not smart and self.blastWatchHaste then
        self:UnregisterEvent("UNIT_SPELL_HASTE")
    end
    self.blastWatchHaste = smart
    self.blastThreshold = nil
    if p.blastHighlightMode ~= "off" then
        self.blastThreshold = smart and self:BlastCastSeconds() or p.blastHighlightSeconds
    end
    Cancel(self, "blastTimer")
    self:UpdateBlastSeconds()
end

function Definition:OnBlastCast(event, unit, castGUID, spellID)
    if (issecretvalue and (issecretvalue(unit) or issecretvalue(spellID)))
        or unit ~= "player" or not blastSpells[spellID] then return end
    local now = GetTime()
    if not self.blastStart or now >= self.blastStart + blastDuration then
        self.blastStart, self.blastStacks = now, 1
        self:RenderBlast()
        self:RefreshBlastThreshold()
    elseif self.blastStacks < 4 then
        self.blastStacks = self.blastStacks + 1
        self.blastIcon.stackText:SetText(self.blastStacks)
    end
end

function Definition:Initialize()
    self.adapter = Adapter
    local class = Adapter:PlayerClass()
    self.buffRows = ClassRows[class] or {}
    self.isMage = class == "MAGE"
    self.settingGroups = {}
    self.armorOwners = {}
    self.isRogue = class == "ROGUE"
    self.isShaman = class == "SHAMAN"
    self.weaponReminder = weaponReminders[class]
    self.localSettings = {hideResting = true, arcaneBlast = self.isMage,
        food = true, foodDuration = true, foodOwnedOnly = true,
        poison = self.isRogue, poisonMain = self.isRogue, poisonOff = self.isRogue, poisonWarnMinutes = self.isRogue,
        shamanWeapon = self.isShaman, shamanWeaponMain = self.isShaman, shamanWeaponOff = self.isShaman,
        shamanWeaponWarnMinutes = self.isShaman}
    for _, entry in ipairs({
        {"MAGE", "法师"}, {"WARLOCK", "术士"}, {"PRIEST", "牧师"},
        {"PALADIN", "圣骑士"}, {"DRUID", "德鲁伊"}, {"SHAMAN", "萨满"}, {"WARRIOR", "战士"},
    }) do
        local classKey, options = entry[1], {}
        for _, spec in ipairs(ClassRows[classKey]) do
            local armor = spec.setting == "frostArmor" or spec.setting == "warlockArmor"
            options[#options + 1] = {spec.setting, spec.label, armor and spec.members or nil}
            if armor then
                for _, member in ipairs(spec.members) do self.armorOwners[member.id] = classKey end
                if classKey == class then self.armorRow = spec end
            end
            if classKey == class then self.localSettings[spec.setting] = true end
        end
        if classKey == "MAGE" then options[#options + 1] = {"arcaneBlast", "奥冲层数"} end
        if classKey == "SHAMAN" then options[#options + 1] = {"shamanWeapon", "武器附魔"} end
        self.settingGroups[#self.settingGroups + 1] = {entry[2], options}
    end
    self.settingGroups[#self.settingGroups + 1] = {"盗贼", {{"poison", "毒药提醒"}}}
    table.insert(self.settingGroups, 1, {"通用", {{"hideResting", "休息时不提醒"}, {"food", "食物提醒"}}})
    self:MigratePageSwitches()
    self.states = nil
    ns.CenterTextGroup:RegisterSource("class", self)
    ns.ClassReminderSettings:Register(self)
    if self.isMage and ns.RegisterMoveProvider then
        ns:RegisterMoveProvider({name = "ClassReminders", reset = "ResetBlastPosition",
            isMovable = function(module) return module.active and module.db.profile.arcaneBlast end})
    end
end

function Definition:MigratePageSwitches()
    local p = self.db.profile
    if p.pageSwitchesV1 then return end
    if ns.Assembly and ns.Assembly.IsModuleEnabled and not ns.Assembly:IsModuleEnabled("ClassReminders") then
        p.classEnabled, p.generalEnabled = false, false
    end
    p.pageSwitchesV1 = true
end
function Definition:ProfileChanged() self:MigratePageSwitches() end

-- Page switches preserve individual reminder choices; shared work runs only
-- while at least one page needs it.
function Definition:SetPageEnabled(key, value)
    if Adapter:IsInCombat() or (key ~= "classEnabled" and key ~= "generalEnabled") then return false end
    self.db.profile[key] = value == true
    local wanted = self.db.profile.classEnabled ~= false
        or (type(Adapter.SupportsFeast) == "function" and Adapter:SupportsFeast() and self.db.profile.generalEnabled ~= false)
    local ok, reason = ns.Assembly:SetModuleEnabled("ClassReminders", wanted)
    if ok and wanted and self:IsEnabled() then self:Restart() end
    return ok, reason
end

function Definition:IsArmorSpellEnabled(id)
    local disabled = self.db.profile.disabledArmorSpells
    return type(disabled) ~= "table" or disabled[tostring(id)] ~= true
end

function Definition:SetArmorSpellEnabled(id, enabled)
    local owner = self.armorOwners[id]
    if Adapter:IsInCombat() or not owner then return false end
    local profile = self.db.profile
    if type(profile.disabledArmorSpells) ~= "table" then profile.disabledArmorSpells = {} end
    profile.disabledArmorSpells[tostring(id)] = not enabled or nil
    if owner == Adapter:PlayerClass() and self:IsEnabled() then self:Restart() end
    return true
end

function Definition:SetSetting(key, value)
    if Adapter:IsInCombat() or self.db.profile[key] == nil then return false end
    if key == "blastFrameStrata" or key == "blastFrameLevel" then
        if key == "blastFrameStrata" and not blastStrata[value] then return false end
        if key == "blastFrameLevel" and not ValidBlastLevel(value) then return false end
        self.db.profile[key] = value
        self:ApplyBlastLayer()
        return true
    end
    if key == "blastHighlightMode" or key == "blastHighlightSeconds" then
        if key == "blastHighlightMode" then
            if not blastModes[value] then return false end
        else
            if type(value) ~= "number" or not (value >= 0.1 and value <= 5) then return false end
            value = math.floor(value * 100 + 0.5) / 100
        end
        self.db.profile[key] = value
        self:RefreshBlastThreshold()
        return true
    end
    local options = numericSettings[key]
    if options then
        if not options[value] then return false end
        self.db.profile[key] = value
    else
        self.db.profile[key] = value == true
    end
    if key == "food" or key == "foodDuration" or key == "foodOwnedOnly" then
        self.lastFoodShow = nil
    end
    if self.localSettings[key] and self:IsEnabled() then self:Restart() end
    return true
end
function Definition:RestorePageDefaults(key)
    if Adapter:IsInCombat() or (key ~= "classEnabled" and key ~= "generalEnabled") then return false end
    if key == "classEnabled" then self.db.profile.disabledArmorSpells = nil end
    for option, value in pairs(Definition.defaults.profile) do
        if option ~= "classEnabled" and option ~= "generalEnabled"
            and ((key == "generalEnabled") == (option == "feast")) then
            self.db.profile[option] = value
        end
    end
    return self:SetPageEnabled(key, Definition.defaults.profile[key])
end

function Definition:IsWatching()
    return self.active == true and ns.CenterTextGroup.active == true
        and not Adapter:IsInCombat() and not Adapter:IsPlayerDeadOrGhost() and not Adapter:IsOnTaxi()
        and not Adapter:IsFlying()
        and not (self.db.profile.hideResting and Adapter:IsResting())
end

function Definition:OnAura(_, unit)
    if (not issecretvalue or not issecretvalue(unit)) and unit == "player" then self:QueueRefresh() end
end

function Definition:QueueRefresh()
    if self.refreshTimer then return end
    self.refreshTimer = self:Schedule(0.1, function(module)
        module.refreshTimer = nil; module:Refresh()
    end, "ClassReminders aura refresh")
end

function Definition:OnCarriedItemsChanged()
    self.carriedFood, self.carriedPoison = nil, nil
    self:QueueRefresh()
end

function Definition:OnWeaponInventory(event, unitOrSlot)
    if event == "UNIT_INVENTORY_CHANGED" then
        if (issecretvalue and issecretvalue(unitOrSlot)) or unitOrSlot ~= "player" then return end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if (issecretvalue and issecretvalue(unitOrSlot)) or (unitOrSlot ~= 16 and unitOrSlot ~= 17) then return end
        self.carriedPoison = nil
    end
    self:QueueRefresh()
end

function Definition:OnMovementChanged()
    if self.listeningWeapon then
        if not self:IsWatching() then self:Refresh(); return end
        Cancel(self, "weaponWarnTimer")
    end
    self:QueueRefresh()
end

function Definition:HideFood()
    Cancel(self, "foodHideTimer")
    View:Hide(self, foodKey)
end

local function EndFoodDisplay(module)
    module.foodHideTimer = nil
    View:Hide(module, foodKey)
end

function Definition:RenderFood(preview)
    if not self.watchFood then return end
    if preview then
        self:HideFood()
        View:RenderRow(self, foodKey, 100, "食物没了", 19705)
        return
    end
    local p = self.db.profile
    if p.foodOwnedOnly and self.carriedFood == nil then
        self.carriedFood = Adapter:HasCarriedFood(self.foodItems)
    end
    if (p.foodOwnedOnly and not self.carriedFood) or Adapter:HasFoodBuff(self.foodBuffs) ~= false then
        self:HideFood()
        return
    end
    local duration = numericSettings.foodDuration[p.foodDuration] and p.foodDuration or 3
    if duration == 0 then
        Cancel(self, "foodHideTimer")
        View:RenderRow(self, foodKey, 100, "食物没了", 19705)
        return
    end
    local now = GetTime()
    if self.lastFoodShow and now - self.lastFoodShow < foodCooldown then
        if not self.foodHideTimer then View:Hide(self, foodKey) end
        return
    end
    Cancel(self, "foodHideTimer")
    self.lastFoodShow = now
    View:RenderRow(self, foodKey, 100, "食物没了", 19705)
    self.foodHideTimer = self:Schedule(duration, EndFoodDisplay, "ClassReminders food display")
end

local function ReadWeaponReminder(p, spec)
    local minutes = p[spec.minutes]
    local threshold = (weaponWarnMinutes[minutes] and minutes or 3) * 60
    local text, delay
    for slot = 16, 17 do
        if p[slot == 16 and spec.main or spec.off] then
            local status, seconds = Adapter:ReadWeaponImbue(slot)
            if status == "missing" then return spec.missing end
            if seconds then
                if seconds > threshold then
                    local remaining = seconds - threshold
                    delay = delay and math.min(delay, remaining) or remaining
                elseif threshold > 0 then
                    text = spec.expiring
                end
            end
        end
    end
    return text, delay
end

local function RefreshWeaponReminder(module)
    module.weaponWarnTimer = nil
    module:Refresh()
end

function Definition:RenderWeapon(preview)
    local spec = self.weaponReminder
    if not spec then return end
    local text, delay
    local shaman = self.shamanWeaponState
    if preview then
        if self.watchPoison or self.watchShamanWeapon then text = spec.missing end
    else
        if self.watchPoison and self.carriedPoison == nil then
            self.carriedPoison = self.poisonItems ~= nil and Adapter:HasCarriedPoison(self.poisonItems)
        end
        if (self.watchPoison and self.carriedPoison) or (self.watchShamanWeapon and shaman and shaman.known) then
            text, delay = ReadWeaponReminder(self.db.profile, spec)
        end
    end
    local icon = shaman and (shaman.iconID or shaman.previewID) or spec.icon
    View:RenderRow(self, spec.key, spec.order, text or spec.missing, text and icon or nil)
    if not text and delay then
        self.weaponWarnTimer = self:Schedule(math.max(0.2, delay), RefreshWeaponReminder, "ClassReminders weapon warning")
    end
end

function Definition:Render()
    local preview = self.preview == true
    if not preview and self.watchShamanWeapon and not self.shamanWeaponState then
        self.shamanWeaponState, self.states = Adapter:ResolveShamanWeaponImbue(self.buffRows, self.armorRow, self.selectedArmor)
    elseif not self.states then
        self.states = Adapter:BuildStates(self.buffRows, self.armorRow, self.selectedArmor)
    end
    if not preview then Adapter:ReadAuras(self.states) end
    for index = 1, #self.buffRows do
        local spec, state = self.buffRows[index], self.states[index]
        local missing = self.db.profile[spec.setting] == true
            and ((preview and state.previewID ~= nil) or (state.known and state.has == false
                and (not spec.tankOnly or Adapter:IsTank(state))))
        View:RenderRow(self, spec.key, spec.order, spec.text, missing and (state.iconID or state.previewID) or nil)
    end
    self:RenderFood(preview)
    self:RenderWeapon(preview)
end

function Definition:Refresh()
    Cancel(self, "refreshTimer")
    Cancel(self, "weaponWarnTimer")
    local watching = self:IsWatching()
    local preview = self.preview == true and self.active == true and ns.CenterTextGroup.active == true
    local listening = watching and not preview and (self.watchBuffs or self.watchFood)
    if listening ~= self.listening then
        self.listening = listening
        if listening then self:RegisterEvent("UNIT_AURA", self.OnAura)
        else self:UnregisterEvent("UNIT_AURA") end
    end
    local listenPoison = watching and not preview and self.watchPoison
    local listenWeapon = watching and not preview and (self.watchPoison or self.watchShamanWeapon)
    self.listeningFoodBags = listening and self.watchFood and self.db.profile.foodOwnedOnly == true
    local listenBags = self.listeningFoodBags or listenPoison
    if listenBags ~= self.listeningBags then
        self.listeningBags, self.carriedFood, self.carriedPoison = listenBags, nil, nil
        if listenBags then
            self:RegisterEvent("BAG_UPDATE_DELAYED", self.OnCarriedItemsChanged)
            self:RegisterEvent("PLAYER_LEVEL_UP", self.OnCarriedItemsChanged)
        else
            self:UnregisterEvent("BAG_UPDATE_DELAYED")
            self:UnregisterEvent("PLAYER_LEVEL_UP")
        end
    end
    if listenWeapon ~= self.listeningWeapon then
        self.listeningWeapon = listenWeapon
        if listenWeapon then
            self.weaponEnchantEvent = Adapter:GetWeaponEnchantEvent()
            self:RegisterEvent(self.weaponEnchantEvent, self.OnWeaponInventory)
            self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", self.OnWeaponInventory)
        else
            if self.weaponEnchantEvent then self:UnregisterEvent(self.weaponEnchantEvent) end
            self.weaponEnchantEvent = nil
            self:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED")
        end
    end
    if not (preview or watching and (self.watchBuffs or self.watchFood or self.watchPoison or self.watchShamanWeapon)) then
        for _, spec in ipairs(self.buffRows) do View:Hide(self, spec.key) end
        self:HideFood()
        if self.weaponReminder then View:Hide(self, self.weaponReminder.key) end
        return
    end
    self:Render()
end

local function RefreshTalents(module)
    module.states = nil
    module:Refresh()
end

function Definition:OnTalentChanged(event, unit)
    if event == "PLAYER_SPECIALIZATION_CHANGED" and not TalentRole.IsSecret(unit) and unit ~= nil and unit ~= "player" then return end
    RefreshTalents(self)
    if self:IsWatching() then
        self:RequestRefresh("talentRecheck", RefreshTalents, TalentRole.recheckDelay)
    end
end

function Definition:OnContextChanged(event)
    if event == "PLAYER_DEAD" and self.blastStacks then self:ClearBlast() end
    if self.blastUnlocked and event == "PLAYER_REGEN_DISABLED" then self:SetUnlocked(false) end
    if event == "PLAYER_REGEN_DISABLED" and self:CancelRefresh("talentRecheck") then self.states = nil end
    if event == "PLAYER_ENTERING_WORLD" then self.carriedFood = nil end
    if event == "PLAYER_ENTERING_WORLD" or event == "SPELLS_CHANGED" then
        self.carriedPoison, self.shamanWeaponState = nil, nil
    end
    if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then self.states = nil end
    self:Refresh()
end

function Definition:StartWork()
    self:ApplyBlastPosition()
    self.selectedArmor = nil
    if self.armorRow then
        self.selectedArmor = {}
        for _, member in ipairs(self.armorRow.members) do
            if self:IsArmorSpellEnabled(member.id) then
                self.selectedArmor[#self.selectedArmor + 1] = member
            end
        end
    end
    self.watchBuffs = false
    for _, spec in ipairs(self.buffRows) do
        if self.db.profile[spec.setting] and (spec ~= self.armorRow or #self.selectedArmor > 0) then
            self.watchBuffs = true
            break
        end
    end
    local watchBlast = self.isMage and self.db.profile.arcaneBlast
    local p = self.db.profile
    if p.classEnabled ~= false and p.food and not self.foodItems then
        self.foodItems, self.foodBuffs = Adapter:GetAttributeFood()
    end
    self.watchFood = p.food == true and self.foodItems ~= nil
    self.watchPoison = self.isRogue and p.poison == true and (p.poisonMain or p.poisonOff) == true
    self.watchShamanWeapon = self.isShaman and p.shamanWeapon == true and (p.shamanWeaponMain or p.shamanWeaponOff) == true
    local watchWeapon = self.watchPoison or self.watchShamanWeapon
    if p.classEnabled ~= false and self.watchPoison then self.poisonItems = Adapter:GetPoisonItems() end
    self.active = p.classEnabled ~= false and (self.watchBuffs or self.watchFood or watchWeapon or watchBlast)
    if not self.active then return end
    if watchBlast then
        self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", self.OnBlastCast)
    end
    self:RegisterEvent("PLAYER_DEAD", self.OnContextChanged)
    if self.watchBuffs or watchWeapon then self:RegisterEvent("SPELLS_CHANGED", self.OnContextChanged) end
    if self.watchBuffs or self.watchFood or watchWeapon then
        self:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED", self.OnMovementChanged)
        self:RegisterEvent("UPDATE_SHAPESHIFT_FORM", self.OnMovementChanged)
        -- Control events can precede the taxi flag transition. Sample it after the event.
        self:RegisterEvent("PLAYER_CONTROL_LOST", self.OnMovementChanged)
        self:RegisterEvent("PLAYER_CONTROL_GAINED", self.OnMovementChanged)
        self:RegisterEvent("PLAYER_ALIVE", self.OnContextChanged)
        self:RegisterEvent("PLAYER_UNGHOST", self.OnContextChanged)
        if self.watchBuffs and self.buffRows[1].requiredTalent then
            for event in pairs(TalentRole.talentEvents) do self:RegisterEvent(event, self.OnTalentChanged) end
            self:RegisterEvent("PLAYER_ROLES_ASSIGNED", self.OnContextChanged)
            self:RegisterEvent("ROLE_CHANGED_INFORM", self.OnContextChanged)
            self:RegisterEvent("GROUP_ROSTER_UPDATE", self.OnContextChanged)
        end
    end
    self.states = nil
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED",
        "PLAYER_REGEN_ENABLED", "PLAYER_UPDATE_RESTING"}) do
        self:RegisterEvent(event, self.OnContextChanged)
    end
    self:OnContextChanged()
end

function Definition:StopWork()
    self:UnregisterAllEvents()
    self:CancelRefresh("talentRecheck")
    Cancel(self, "refreshTimer")
    Cancel(self, "weaponWarnTimer")
    self:HideFood()
    self.listeningBags, self.listeningFoodBags, self.listeningWeapon = false, false, false
    self.carriedFood, self.carriedPoison, self.poisonItems = nil, nil, nil
    self.weaponEnchantEvent, self.shamanWeaponState = nil, nil
    self.foodItems, self.foodBuffs = nil, nil
    self.active, self.watching, self.listening, self.preview = false, false, false, false
    self.states = nil
    self:SetUnlocked(false)
    self:ClearBlast()
    if self.blastOverlay then self:ReleaseFrame(self.blastOverlay) end
    if self.blastOwned then
        self:ReleaseFrame(self.blastIcon.cooldown)
        self:ReleaseFrame(self.blastIcon.labels)
        self:ReleaseFrame(self.blastIcon)
        self.blastOwned = false
    end
    View:Release(self)
end

function Definition:Enable() self:StartWork() end
function Definition:Disable() self:StopWork() end
function Definition:Restart() self:StopWork(); self:StartWork() end
function Definition:OnCenterStateChanged(active)
    if not self:IsEnabled() then return end
    self.preview = false
    self:Refresh()
    if not active then View:Release(self) end
end
function Definition:SetCenterPreview(value)
    self.preview = self.active == true and value == true
    if self.active then self:Refresh() end
end
function Definition:RefreshCenterStyle()
    if self.active then self:Refresh() end
end

ns.ClassReminders = ns.RegisterModule("ClassReminders", Definition)
