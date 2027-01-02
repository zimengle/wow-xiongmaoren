-- 无限服职业增益、食物和武器提醒的 Runtime 生命周期与事件合并。
local _, ns = ...
if not ns.Build.Is("classic-infinite") or not ns.Build.HasModule("ClassReminders") then return end
local Adapter, View = ns.ClassReminderAdapter, ns.ClassReminderView
local TalentRole = ns.InfiniteTalentRole
if type(Adapter) ~= "table" or type(View) ~= "table" then
    error("ClassReminders infinite core requires the infinite adapter and shared view", 2)
end

local Definition = {defaultEnabled = true, defaults = {profile = {
    classEnabled = true, generalEnabled = false, intellect = true, frostArmor = true, hideResting = true, arcaneBlast = true, flamestrike = true,
    importantAuras = true, garrote = true, arcanePower = true, powerInfusion = true, innervate = true, burstPotion = true,
    shieldTest = false, inspiration = true, ancestralFortitude = true, armorTankOnly = true,
    auraIconSize = 40, auraColumns = 5, auraRowDirection = "UP",
    blastHighlightMode = "fixed", blastHighlightSeconds = 1.45, blastFrameStrata = "HIGH", blastFrameLevel = 20,
    fortitude = true, innerFire = false, shadowform = true, wild = true, righteousFury = true, warlockArmor = true, elementalShield = false,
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
        {setting = "shadowform", label = "暗影形态", key = "class.shadowform", order = 30,
            spellID = 15473, members = {{id = 15473, level = 1}}, text = "暗影形态"},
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
-- Infinite mage Fire ranks. Ignore the periodic damage and ground aura IDs.
local flameSpells = {[2120]=true, [2121]=true, [8422]=true, [8423]=true, [10215]=true, [10216]=true}
local flameDuration = 8
local blastModes = {fixed = true, smart = true, off = true}
local blastStrata = {LOW = true, MEDIUM = true, HIGH = true, DIALOG = true, FULLSCREEN = true, FULLSCREEN_DIALOG = true}

local function ValidBlastLevel(value)
    return type(value) == "number" and value >= 1 and value <= 100 and value == math.floor(value)
end

-- 每组只有一个可见图标。职业组在前，通用组不限制施法者（尤其是队友的灌注）。
local burstGroups = {
    {key = "arcanePower", class = "MAGE", label = "奥术强化", icon = 12042, spells = {[12042] = true}},
    -- 盗贼技能系的绞喉和锁喉各六级，排除同名 NPC 流血。
    {key = "garrote", class = "ROGUE", target = true, label = "锁喉", icon = 703, spells = {
        [703] = true, [8631] = true, [8632] = true, [8633] = true, [11289] = true, [11290] = true,
        [462724] = true, [462726] = true, [462727] = true, [462728] = true, [462729] = true, [462730] = true,
    }},
    {key = "powerInfusion", label = "能量灌注", icon = 10060, spells = {[10060] = true}},
    -- 同名“激活”还包含多个任务标记，只收有法力回复效果的两种。
    {key = "innervate", label = "激活", icon = 29166, spells = {[29166] = true, [456195] = true}},
    {key = "burstPotion", label = "爆发药水", icon = 1251932, spells = {
        -- 无限服法术爆破、狂乱各六级，以及屠兽。使用增益 ID，不使用炼金配方 ID。
        [1251919] = true, [1251922] = true, [1251923] = true, [1251924] = true, [1251931] = true, [1251932] = true,
        [1251933] = true, [1251935] = true, [1251936] = true, [1251937] = true, [1251938] = true, [1251940] = true,
        [1252559] = true,
    }},
    -- 保留原存档键，已关闭盾的角色不重新开启。
    {key = "shieldTest", label = "真言术：盾", icon = 10901, spells = {[10901] = true}},
    {key = "inspiration", armor = true, label = "灵感", icon = 14893, spells = {[14893] = true}},
    {key = "ancestralFortitude", armor = true, label = "先祖坚韧", icon = 16177, spells = {[16177] = true}},
}
-- 原生按钮按固定设计尺寸初始化。只缩放普通父框，不在运行中重设受限按钮。
local iconSize, iconGap, borderPixels = Definition.defaults.profile.auraIconSize, 0, 1
local flameIconSpell = 10216
local function CropAuraIcon(texture, spellID)
    -- 只裁掉烈焰风暴贴图自带的粗边。解锁时首格可能在不同法术间复用。
    if spellID == flameIconSpell then
        texture:SetTexCoord(0.10, 0.90, 0.10, 0.90)
    else
        texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end
local function ValidIconSize(size)
    return type(size) == "number" and size >= 16 and size <= 80 and size == math.floor(size)
end

local function AuraSize(module)
    local size = module.db.profile.auraIconSize
    return ValidIconSize(size) and size or iconSize
end

local function InnerSize(size)
    return math.max(1, size - 2 * borderPixels * ns.UI.PixelBorder.OnePixel(UIParent))
end

-- 原生流整体缩放。只在脱战改尺寸时更新自建贴图，不调整按钮或读取光环状态。
local function SizeBurstArt(module)
    local size = AuraSize(module)
    local width = InnerSize(size) * iconSize / size
    if module.burstArtWidth == width and not module.burstArtPending then return end
    module.burstArtPending = nil
    for _, art in ipairs(module.burstArt) do
        if not art.CanBeAccessedInContext or art:CanBeAccessedInContext() then
            art:SetSize(width, width)
        else
            module.burstArtPending = true
        end
    end
    module.burstArtWidth = width
end

local function RefreshBurstBorder(module)
    if Adapter:IsInCombat() then
        module.burstArtPending = true
        return
    end
    SizeBurstArt(module)
    if module.blastUnlocked then module:RenderBlast() end
end

local function ValidColumns(n)
    return type(n) == "number" and n >= 1 and n <= 8 and n == math.floor(n)
end

local function AuraEnabled(module, group)
    return module.db.profile[group.key] == true and (not group.armor or module.showArmorAuras == true)
end

-- 已分配的职责优先。仅在未分配且脱战时解析已提交的天赋，队伍刷新复用结果。
local function ArmorVisible(module)
    local p = module.db.profile
    if not p.armorTankOnly then return true end
    if not p.inspiration and not p.ancestralFortitude then return false end
    local state = module.armorRoleState
    local assigned = Adapter:IsTank(state)
    if assigned ~= nil then return assigned end
    if Adapter:IsInCombat() or not module.tankCapable then return false end
    local ok, role = pcall(TalentRole.GroupRole, module.playerClass)
    state.tankPreset = ok and role == "TANK"
    return state.tankPreset
end

local function RefreshArmorRole(module, invalidate)
    if not module.watchBurst then return end
    if invalidate then module.armorRoleState.tankPreset = nil end
    local visible = ArmorVisible(module)
    if visible == module.showArmorAuras then return end
    module.showArmorAuras = visible
    if module.blastUnlocked then module:RenderBlast() end
    if not module.burstRunning or not module.playerAurasActive then return end
    for _, group in ipairs(module.burstGroups) do
        if group.armor and module.burstContainer:HasAuraGroup(group.key) then
            local enabled = AuraEnabled(module, group)
            module.burstContainer:SetAuraGroupEnabled(group.key, enabled)
            if module.wrapActive and module.wrapContainer:HasAuraGroup(group.key) then
                module.wrapContainer:SetAuraGroupEnabled(group.key, enabled)
            end
        end
    end
end

local function FirstEnabledAura(module, preview)
    local p = module.db.profile
    for _, group in ipairs(module.burstGroups) do
        if p[group.key] and (not preview or AuraEnabled(module, group)) then return group.icon end
    end
end

local function CanMoveBurst(module)
    local p = module.db.profile
    return module.active and p.importantAuras and ((module.isMage and (p.arcaneBlast or p.flamestrike))
        or (module.watchBurst and FirstEnabledAura(module, true) ~= nil))
end

local function WantsBurst(module)
    return module.db.profile.importantAuras and AnchorUtil and AnchorUtil.FlowLayoutAxis
        and AnchorUtil.FlowDirection and FirstEnabledAura(module) ~= nil or false
end

function Definition:ApplyBlastLayer()
    local icon, p = self.blastIcon, self.db.profile
    local strata = blastStrata[p.blastFrameStrata] and p.blastFrameStrata or Definition.defaults.profile.blastFrameStrata
    local level = ValidBlastLevel(p.blastFrameLevel) and p.blastFrameLevel or Definition.defaults.profile.blastFrameLevel
    local host = self.burstWindow
    if host then
        if host:GetFrameStrata() ~= strata then host:SetFrameStrata(strata) end
        if host:GetFrameLevel() ~= level then host:SetFrameLevel(level) end
    end
    local flame = self.flameIcon
    if flame then
        if flame:GetFrameStrata() ~= strata then flame:SetFrameStrata(strata) end
        if flame:GetFrameLevel() ~= level then flame:SetFrameLevel(level) end
        if flame.cooldown:GetFrameLevel() ~= level + 1 then flame.cooldown:SetFrameLevel(level + 1) end
        if flame.labels:GetFrameLevel() ~= level + 2 then flame.labels:SetFrameLevel(level + 2) end
    end
    if not icon then return end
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

local function AuraColumns(p)
    return ValidColumns(p.auraColumns) and p.auraColumns or Definition.defaults.profile.auraColumns
end

-- 容器容量和解锁预览按勾选项计算，实战只为当前生效的倒计时占位。
local function MageSlots(blast, flame)
    return (blast and 1 or 0) + (flame and 1 or 0)
end
local function FlameFollowsBlast(module)
    return module.blastIcon and (module.blastStacks or (module.blastUnlocked and module.db.profile.arcaneBlast))
end
local function PositionBurst(module)
    local host = module.burstHost
    if not host or not module.burstRunning then return end
    local window = module.burstWindow
    local scale = AuraSize(module) / iconSize
    if window.auraScale ~= scale then
        window:SetScale(scale)
        window.auraScale = scale
    end
    if module.blastUnlocked then host:Hide(); return end
    local x, y = BlastPosition(module)
    -- 存档和拖动使用 UIParent 坐标，原生容器及裁剪窗口使用缩放后的局部坐标。
    x, y = x / scale, y / scale
    local up = module.db.profile.auraRowDirection ~= "DOWN"
    if window.anchorX ~= x or window.anchorY ~= y or window.up ~= up then
        window:ClearAllPoints()
        window:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", UIParent, "CENTER",
            x - iconSize / 2, y + (up and -iconSize or iconSize) / 2)
        window.anchorX, window.anchorY, window.up = x, y, up
    end
    if module.isMage then
        local p = module.db.profile
        local columns, stride = AuraColumns(p), iconSize + iconGap
        local slots = MageSlots(module.blastStacks, module.flameStart)
        local offset = slots % columns
        x = x + offset * stride
        y = y + math.floor(slots / columns) * (up and stride or -stride)
        if module.wrapActive then
            if offset > 0 then module.wrapContainer:Show() else module.wrapContainer:Hide() end
        end
    end
    if host.anchorX ~= x or host.anchorY ~= y then
        host:ClearAllPoints()
        host:SetPoint("CENTER", UIParent, "CENTER", x, y)
        host.anchorX, host.anchorY = x, y
    end
    host:Show()
end

-- 初始化后子视觉随原生按钮池一起管理，不能在停用时再对受限子框调用 Hide/SetScript。
local function NativeChildCleanup() end
local function NativeChild(module, button, kind, template)
    local child = module:CreateFrame(kind, nil, button, template, NativeChildCleanup, "Burst aura visual")
    module:ReleaseFrame(child)
    child:EnableMouse(false)
    return child
end

-- 与饰品光环一致，交给客户端格式化受限的剩余时间。整排只创建一个格式器。
local function CreateAuraFormatter()
    local rounding = Enum and Enum.NumericRuleFormatRounding
    if not rounding or not C_StringUtil or not C_StringUtil.CreateNumericRuleFormatter then return end
    local formatter = C_StringUtil.CreateNumericRuleFormatter()
    formatter:SetBreakpoints({
        {threshold = 0, step = 1, rounding = rounding.Up, format = "%d"},
        {threshold = 60, step = 1, rounding = rounding.Up, format = "%d:%02d", components = {
            {div = 60, step = 1, rounding = rounding.Down},
            {mod = 60, step = 1, rounding = rounding.Down},
        }},
    })
    return formatter
end

local function InitBurstButton(module, button)
    button:SetSize(iconSize, iconSize)
    button:EnableMouse(false)
    local border = button:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(button)
    border:SetColorTexture(0, 0, 0, 1)
    local art = button:CreateTexture(nil, "ARTWORK")
    art:SetPoint("CENTER", button, "CENTER", 0, 0)
    art:SetSize(module.burstArtWidth, module.burstArtWidth)
    module.burstArt[#module.burstArt + 1] = art
    CropAuraIcon(art)
    button:SetIcon(art)
    local template = "DisableUntrustedLayoutScriptsTemplate"
    local sweep = NativeChild(module, button, "Cooldown", "CooldownFrameTemplate," .. template)
    sweep:SetAllPoints(button)
    sweep:SetFrameLevel(button:GetFrameLevel() + 1)
    sweep:SetReverse(true)
    sweep:SetDrawEdge(false)
    sweep:SetDrawBling(false)
    sweep.noCooldownCount = true
    sweep:SetHideCountdownNumbers(true)
    button:SetDurationCooldown(sweep)
    local labels = NativeChild(module, button, "Frame", template)
    labels:SetAllPoints(button)
    labels:SetFrameLevel(sweep:GetFrameLevel() + 1)
    local seconds = labels:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    seconds:SetPoint("CENTER", labels, "CENTER")
    ns.Font:ApplyFontString(seconds, ns.Font:GetDefaultFontPath(), 16, "OUTLINE")
    seconds:SetTextColor(1, 1, 1)
    local formatter = module.auraFormatter
    button:SetDurationText(seconds, formatter and {textFormatter = formatter} or nil)
end

local function DisableBurstContainer(container)
    container:Hide()
    if container.SetEnabled then container:SetEnabled(false) end
end

function Definition:RefreshTargetAuras()
    -- 切换或清空目标时，单位标识仍为 target，不能靠重复 SetUnit 触发刷新。
    if self.burstRunning and self.watchTargetAuras then self.targetContainer:UpdateAllAuras() end
end

local function EnsureAuraContainer(module, field)
    local target = field == "targetContainer"
    local unit = target and "target" or "player"
    local container = module[field]
    if container then
        module:OwnFrame(container, DisableBurstContainer, "Important auras " .. unit)
        return container
    end
    container = module:CreateFrame("AuraContainer", nil, module.burstHost, "CustomAuraContainerTemplate",
        DisableBurstContainer, "Important auras " .. unit)
    module[field] = container
    container:EnableMouse(false)
    container:SetUnit(unit)
    container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    container:SetFlowLayoutPadding(0, 0, 0, 0)
    return container
end

-- 暴雪每组预建一批按钮，即使只显示一个。关掉的项目等脱战勾选时再建；
-- 已勾选的护甲增益保留池，战斗中切职责只改启用状态。
local function SyncAuraGroup(module, container, group, index)
    if not container:HasAuraGroup(group.key) then
        if not module.db.profile[group.key] then return end
        -- 空目标容器宽 1，锁喉生效时补回后排锚点回退的 1 点。
        local width = group.target and iconSize + iconGap + 1 or iconSize
        container:AddAuraGroup(group.key, group.target and "HARMFUL|PLAYER" or "HELPFUL", {
            candidateFilters = {includeSpellIDs = group.spells}, maxFrameCount = 1,
            initializeFrame = module.initBurstButton,
            layout = {layoutIndex = index, elementWidth = width, elementHeight = iconSize,
                groupSpacing = iconGap, forceNewLine = false},
        })
    end
    container:SetAuraGroupEnabled(group.key, AuraEnabled(module, group))
end

-- 奥冲、烈焰风暴或目标锁喉在玩家增益流之外。右移后溢出的图标折到下一行开头。
-- 同一过滤和排序的第二个原生流向左偏移一行宽、纵向偏移一行高。
-- 裁剪窗口只留下折回的图标；无须读受限的目标宽度、按钮显隐或倒计时。
local function LayoutBurst(module)
    local p = module.db.profile
    local up = p.auraRowDirection ~= "DOWN"
    local columns = AuraColumns(p)
    local edge = up and "BOTTOMLEFT" or "TOPLEFT"
    local flow = AnchorUtil.FlowDirection
    local stride = iconSize + iconGap
    local width = columns * stride
    local target = module.watchTargetAuras and module.targetContainer
    local prefix = module.isMage and MageSlots(p.arcaneBlast, p.flamestrike) or (target and 1 or 0)
    local count = 0
    for _, group in ipairs(module.burstGroups) do
        if not group.target and p[group.key] then count = count + 1 end
    end
    local rows = math.ceil((count + prefix) / columns)
    local window, host = module.burstWindow, module.burstHost
    window:SetSize(width, math.max(1, rows) * stride)
    if target then
        target:ClearAllPoints()
        target:SetPoint(edge, host, edge)
        target:SetFlowLayoutAnchorPoint(edge)
        target:SetFlowLayoutGrowthDirection(flow.Right, up and flow.Up or flow.Down)
    end
    local function Place(container, dx, dy)
        container:SetFlowLayoutAnchorPoint(edge)
        container:SetFlowLayoutGrowthDirection(flow.Right, up and flow.Up or flow.Down)
        container:SetFlowLayoutMaximumLineSize(width)
        container:ClearAllPoints()
        if target then
            container:SetPoint(edge, target, up and "BOTTOMRIGHT" or "TOPRIGHT", dx - 1, dy)
        else
            container:SetPoint(edge, host, edge, dx, dy)
        end
    end
    if count > 0 then Place(module.burstContainer, 0, 0) end
    if prefix > 0 and count + prefix > columns then
        local wrap = EnsureAuraContainer(module, "wrapContainer")
        for index, group in ipairs(module.burstGroups) do
            if not group.target then SyncAuraGroup(module, wrap, group, index) end
        end
        Place(wrap, -width, up and stride or -stride)
        module.wrapActive = true
        wrap:SetEnabled(true)
        if target then wrap:Show() end
    elseif module.wrapActive then
        module:ReleaseFrame(module.wrapContainer)
        module.wrapActive = false
    end
end

local function SetupBurst(module)
    local host = module.burstHost
    if not host then
        local window = module:CreateFrame("Frame", nil, UIParent, nil, nil, "Important aura bounds")
        module.burstWindow = window
        window:EnableMouse(false)
        window:SetClipsChildren(true)
        host = module:CreateFrame("Frame", nil, window, nil, nil, "Burst anchor")
        module.burstHost = host
        module.burstArt = {}
        host:Hide()
        host:SetSize(iconSize, iconSize)
        host:EnableMouse(false)
        module.initBurstButton = function(button) InitBurstButton(module, button) end
        local ok, formatter = pcall(CreateAuraFormatter)
        if ok then module.auraFormatter = formatter end
    else
        module:OwnFrame(module.burstWindow, nil, "Important aura bounds")
        module:OwnFrame(host, nil, "Burst anchor")
    end
    SizeBurstArt(module)
    local p = module.db.profile
    local target, player
    for _, group in ipairs(module.burstGroups) do
        if p[group.key] then
            if group.target then target = target or EnsureAuraContainer(module, "targetContainer")
            else player = player or EnsureAuraContainer(module, "burstContainer") end
        end
    end
    for index, group in ipairs(module.burstGroups) do
        local container = player
        if group.target then container = target end
        if container then SyncAuraGroup(module, container, group, index) end
    end
    module:ApplyBlastLayer()
    module.playerAurasActive = player ~= nil
    module.watchTargetAuras = target ~= nil
    LayoutBurst(module)
    if target then
        target:SetEnabled(true)
        target:Show()
        module:RegisterEvent("PLAYER_TARGET_CHANGED", module.RefreshTargetAuras)
    end
    if player then
        player:SetEnabled(true)
        player:Show()
    end
    module.burstWindow:Show()
    module.burstRunning = true
    module:RegisterEvent("DISPLAY_SIZE_CHANGED", RefreshBurstBorder)
    module:RegisterEvent("UI_SCALE_CHANGED", RefreshBurstBorder)
    PositionBurst(module)
end

local function StopBurst(module)
    if module.burstRunning then
        module:UnregisterEvent("DISPLAY_SIZE_CHANGED")
        module:UnregisterEvent("UI_SCALE_CHANGED")
    end
    module.burstRunning, module.playerAurasActive = false, false
    if module.watchTargetAuras then
        module:UnregisterEvent("PLAYER_TARGET_CHANGED")
        module.watchTargetAuras = false
    end
    module.wrapActive = false
    if module.wrapContainer then module:ReleaseFrame(module.wrapContainer) end
    if module.targetContainer then module:ReleaseFrame(module.targetContainer) end
    if module.burstContainer then module:ReleaseFrame(module.burstContainer) end
    if module.burstHost then module:ReleaseFrame(module.burstHost) end
    if module.burstWindow then module:ReleaseFrame(module.burstWindow) end
end

function Definition:StartBurst()
    if not self.watchBurst or self.burstRunning or self.burstError or Adapter:IsInCombat() then return end
    local ok, err = pcall(SetupBurst, self)
    if not ok then
        self.burstError = tostring(err)
        StopBurst(self)
    end
end

function Definition:ApplyBlastPosition()
    PositionBurst(self)
    if self.blastIcon then
        local record = self.blastIcon.__rsMoveOverlayRecord
        if record and record.dragActive then return end
        self.blastIcon:ClearAllPoints()
        self.blastIcon:SetPoint("CENTER", UIParent, "CENTER", BlastPosition(self))
    end
    if self.flameIcon and not FlameFollowsBlast(self) then
        self:RenderFlame()
    end
end

function Definition:ResetBlastPosition()
    if Adapter:IsInCombat() then return false end
    self.db.profile.blastX, self.db.profile.blastY = nil, nil
    self:ApplyBlastPosition()
    return true
end

function Definition:SetUnlocked(value)
    if value and (not CanMoveBurst(self) or Adapter:IsInCombat()) then return false end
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
        label = "重要光环",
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
            label = "重要光环", resetPosition = function() return self:ResetBlastPosition() end,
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

local function HidePreviewCell(texture)
    texture:Hide()
    texture.border:Hide()
end

-- 解锁时复用首格作为拖动手柄，其余格只画预览纹理，没有点击区域或计时。
local function PreviewAuraRows(module, icon, blast)
    local p = module.db.profile
    local columns = AuraColumns(p)
    local size = AuraSize(module)
    local insetSize = InnerSize(size)
    local stride = size + iconGap
    local stepY = p.auraRowDirection == "DOWN" and -stride or stride
    local prefix = module.isMage and MageSlots(blast, p.flamestrike) or 0
    local n = prefix > 0 and 1 or 0
    icon.preview = icon.preview or {}
    for _, group in ipairs(module.burstGroups) do
        if AuraEnabled(module, group) then
            if n > 0 then
                local texture = icon.preview[n]
                if not texture then
                    texture = icon:CreateTexture(nil, "ARTWORK")
                    texture.border = icon:CreateTexture(nil, "BACKGROUND")
                    texture.border:SetColorTexture(0, 0, 0, 1)
                    texture.border:SetPoint("CENTER", texture, "CENTER", 0, 0)
                    CropAuraIcon(texture)
                    icon.preview[n] = texture
                end
                if texture.border:GetWidth() ~= size then texture.border:SetSize(size, size) end
                if texture:GetWidth() ~= insetSize then texture:SetSize(insetSize, insetSize) end
                texture:ClearAllPoints()
                local slot = prefix == 2 and n + 1 or n
                texture:SetPoint("CENTER", icon, "CENTER", (slot % columns) * stride, math.floor(slot / columns) * stepY)
                texture:SetTexture(Adapter:GetTexture(group.icon))
                texture.border:Show()
                texture:Show()
            end
            n = n + 1
        end
    end
    for i = math.max(n, 1), #icon.preview do HidePreviewCell(icon.preview[i]) end
end

local function ResizeBlastIcon(module)
    local icon = module.blastIcon
    if not icon then return end
    local size = AuraSize(module)
    if icon:GetWidth() == size then return end
    -- 首格本身不缩放，保持 /rsm 拖动和微调的坐标不变。
    icon:SetSize(size, size)
    icon.labels:SetScale(size / iconSize)
    if module.blastUnlocked and icon.__rsMoveOverlayRecord then
        ns.MoveOverlay:Refresh(icon.__rsMoveOverlayRecord)
    end
end

local function InitTimedIcon(module, icon, key)
    icon:EnableMouse(false)
    local border = icon:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0, 0, 0, 1)
    local art = icon:CreateTexture(nil, "ARTWORK")
    ns.UI.PixelBorder:SetInset(icon, art, borderPixels)
    icon.art = art
    local cooldown = module:CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate", nil, key .. " sweep")
    icon.cooldown = cooldown
    cooldown:SetAllPoints(icon)
    cooldown:EnableMouse(false)
    cooldown:SetReverse(true)
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawBling(false)
    cooldown.noCooldownCount = true
    cooldown:SetHideCountdownNumbers(true)
    local labels = module:CreateFrame("Frame", nil, icon, nil, nil, key .. " labels")
    icon.labels = labels
    labels:SetAllPoints(icon)
    icon.secondsText = labels:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    icon.secondsText:SetPoint("CENTER", icon, "CENTER")
    ns.Font:ApplyFontString(icon.secondsText, ns.Font:GetDefaultFontPath(), 16, "OUTLINE")
    icon.secondsText:SetTextColor(1, 1, 1)
end

function Definition:RenderFlame()
    local icon, p = self.flameIcon, self.db.profile
    -- 只开烈焰风暴时，解锁预览由首格拖动手柄代画。
    local preview = self.blastUnlocked and self.isMage and p.flamestrike and p.arcaneBlast
    if not preview and (self.blastUnlocked or not self.flameStart) then
        if icon and icon:IsShown() then icon:Hide() end
        return
    end
    if not icon then
        icon = self:CreateFrame("Frame", nil, UIParent, nil, nil, "Flamestrike")
        self.flameIcon = icon
        icon:SetSize(iconSize, iconSize)
        InitTimedIcon(self, icon, "Flamestrike")
        icon.art:SetTexture(Adapter:GetTexture(flameIconSpell))
        CropAuraIcon(icon.art, flameIconSpell)
    elseif not self.flameOwned then
        self:OwnFrame(icon, nil, "Flamestrike")
        self:OwnFrame(icon.cooldown, nil, "Flamestrike sweep")
        self:OwnFrame(icon.labels, nil, "Flamestrike labels")
    end
    if not self.flameOwned then self:ApplyBlastLayer() end
    self.flameOwned = true
    icon.labels:Show()
    local size = AuraSize(self)
    if icon:GetWidth() ~= size then
        icon:SetSize(size, size)
        icon.labels:SetScale(size / iconSize)
    end
    icon:ClearAllPoints()
    if not FlameFollowsBlast(self) then
        icon:SetPoint("CENTER", UIParent, "CENTER", BlastPosition(self))
    elseif AuraColumns(p) > 1 then
        icon:SetPoint("LEFT", self.blastIcon, "RIGHT", iconGap, 0)
    else
        local stride = size + iconGap
        icon:SetPoint("CENTER", self.blastIcon, "CENTER", 0, p.auraRowDirection == "DOWN" and -stride or stride)
    end
    if self.flameStart then
        icon.cooldown:SetCooldown(self.flameStart, flameDuration)
        icon.secondsText:SetText(math.max(0, math.ceil(self.flameStart + flameDuration - GetTime())))
        icon.cooldown:Show()
    else
        icon.cooldown:Hide()
        icon.secondsText:SetText("")
    end
    icon:Show()
end

function Definition:ClearFlame()
    Cancel(self, "flameTimer")
    self.flameStart = nil
    PositionBurst(self)
    self:RenderFlame()
end

function Definition:UpdateFlameSeconds()
    self.flameTimer = nil
    if not self.active or not self.flameStart then return end
    local left = self.flameStart + flameDuration - GetTime()
    if left <= 0 then return self:ClearFlame() end
    local seconds = math.ceil(left)
    if self.flameIcon then self.flameIcon.secondsText:SetText(seconds) end
    self.flameTimer = self:Schedule(math.max(0.001, left - seconds + 1), self.UpdateFlameSeconds, "Flamestrike seconds")
end

function Definition:RenderBlast()
    PositionBurst(self)
    local icon = self.blastIcon
    if not self.blastUnlocked and icon and icon.preview then
        for _, texture in ipairs(icon.preview) do HidePreviewCell(texture) end
    end
    if not (self.blastStacks or self.blastUnlocked) then
        if icon and icon:IsShown() then icon:Hide() end
        self:RenderFlame()
        return
    end
    if not icon then
        icon = self:CreateFrame("Frame", nil, UIParent, nil, nil, blastKey)
        self.blastIcon = icon
        icon:SetSize(iconSize, iconSize)
        icon:SetMovable(true)
        icon:SetClampedToScreen(true)
        self:ApplyBlastPosition()
        InitTimedIcon(self, icon, "Arcane Blast")
        local labels = icon.labels
        CreateBlastGlow(icon, labels)
        icon.stackText = labels:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        icon.stackText:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
        ns.Font:ApplyFontString(icon.stackText, ns.Font:GetDefaultFontPath(), 14, "OUTLINE")
        icon.stackText:SetTextColor(1, 1, 1)
    elseif not self.blastOwned then
        self:OwnFrame(icon, nil, blastKey)
        self:OwnFrame(icon.cooldown, nil, "Arcane Blast sweep")
        self:OwnFrame(icon.labels, nil, "Arcane Blast stacks")
    end
    ResizeBlastIcon(self)
    if not self.blastOwned then self:ApplyBlastLayer() end
    self.blastOwned = true
    icon.labels:Show()
    local blast = self.isMage and self.db.profile.arcaneBlast
    local first = blast and 400573 or (self.isMage and self.db.profile.flamestrike and flameIconSpell)
        or FirstEnabledAura(self, true)
    self:RenderFlame()
    if not first then
        if self.blastUnlocked then self:SetUnlocked(false) end
        return
    end
    icon.art:SetTexture(Adapter:GetTexture(first))
    CropAuraIcon(icon.art, first)
    if self.blastUnlocked then PreviewAuraRows(self, icon, blast) end
    icon.stackText:SetText(self.blastStacks or (blast and 2 or ""))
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
        or unit ~= "player" then return end
    local p = self.db.profile
    if p.flamestrike and flameSpells[spellID] then
        Cancel(self, "flameTimer")
        self.flameStart = GetTime()
        PositionBurst(self)
        self:RenderFlame()
        self:UpdateFlameSeconds()
        return
    end
    if not p.arcaneBlast or not blastSpells[spellID] then return end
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
    self.playerClass = class
    self.tankCapable = class == "PALADIN" or class == "WARRIOR" or class == "DRUID"
    self.armorRoleState = {}
    self.settingGroups = {}
    self.armorOwners = {}
    self.isRogue = class == "ROGUE"
    self.isShaman = class == "SHAMAN"
    self.weaponReminder = weaponReminders[class]
    self.localSettings = {importantAuras = true, hideResting = true, arcaneBlast = self.isMage, flamestrike = self.isMage,
        food = true, foodDuration = true, foodOwnedOnly = true,
        poison = self.isRogue, poisonMain = self.isRogue, poisonOff = self.isRogue, poisonWarnMinutes = self.isRogue,
        shamanWeapon = self.isShaman, shamanWeaponMain = self.isShaman, shamanWeaponOff = self.isShaman,
        shamanWeaponWarnMinutes = self.isShaman}
    self.burstGroups = {}
    for _, group in ipairs(burstGroups) do
        if not group.class or group.class == class then
            self.burstGroups[#self.burstGroups + 1] = group
        end
    end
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
        if classKey == "SHAMAN" then options[#options + 1] = {"shamanWeapon", "武器附魔"} end
        self.settingGroups[#self.settingGroups + 1] = {entry[2], options}
    end
    self.settingGroups[#self.settingGroups + 1] = {"盗贼", {{"poison", "毒药提醒"}}}
    table.insert(self.settingGroups, 1, {"通用", {{"hideResting", "休息时不提醒"}, {"food", "食物提醒"},
        {"importantAuras", "重要光环"}}})
    self:MigratePageSwitches()
    self.states = nil
    ns.CenterTextGroup:RegisterSource("class", self)
    ns.ClassReminderSettings:Register(self)
    if ns.RegisterMoveProvider then
        ns:RegisterMoveProvider({name = "ClassReminders", reset = "ResetBlastPosition",
            isMovable = CanMoveBurst})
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

-- 复用正义之怒的职责/天赋事件。两种护甲都关闭或允许所有职责时撤掉额外订阅。
local function SyncRoleEvents(module)
    local p = module.db.profile
    local armor = module.watchBurst and p.armorTankOnly and (p.inspiration or p.ancestralFortitude)
    local fury = module.watchBuffs and module.buffRows[1].requiredTalent ~= nil
    local roles = fury or armor
    local talents = fury or (armor and module.tankCapable)
    if roles ~= module.roleListening then
        for _, event in ipairs({"PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM", "GROUP_ROSTER_UPDATE"}) do
            if roles then module:RegisterEvent(event, module.OnRoleChanged) else module:UnregisterEvent(event) end
        end
        module.roleListening = roles
    end
    if talents ~= module.talentListening then
        for event in pairs(TalentRole.talentEvents) do
            if talents then module:RegisterEvent(event, module.OnTalentChanged) else module:UnregisterEvent(event) end
        end
        if not talents then module:CancelRefresh("talentRecheck") end
        module.talentListening = talents
    end
    RefreshArmorRole(module, true)
end

-- 全部取消时不留占位。若同一轮 /rsm 又勾回首项，仅恢复本次已打开的移动对象。
local function ResumeAuraPreview(module)
    local manager = ns.MoveManager
    if module.blastUnlocked or not manager or not manager.isMoveMode or not CanMoveBurst(module) then return end
    for _, opened in ipairs(manager.opened) do
        if opened == module then return module:SetUnlocked(true) end
    end
end

function Definition:SetSetting(key, value)
    if Adapter:IsInCombat() or self.db.profile[key] == nil then return false end
    if key == "auraIconSize" then
        if not ValidIconSize(value) then return false end
        self.db.profile.auraIconSize = value
        if self.burstRunning then SizeBurstArt(self) end
        if self.blastUnlocked then
            self:RenderBlast()
        else
            ResizeBlastIcon(self)
            self:RenderFlame()
            PositionBurst(self)
        end
        return true
    end
    if key == "armorTankOnly" then
        self.db.profile.armorTankOnly = value == true
        if self.active and self.watchBurst then
            SyncRoleEvents(self)
            ResumeAuraPreview(self)
        end
        return true
    end
    if key == "auraColumns" or key == "auraRowDirection" then
        if key == "auraColumns" and not ValidColumns(value) then return false end
        if key == "auraRowDirection" and value ~= "UP" and value ~= "DOWN" then return false end
        self.db.profile[key] = value
        if self.burstRunning then
            LayoutBurst(self)
            PositionBurst(self)
        end
        if self.blastUnlocked then self:RenderBlast() else self:RenderFlame() end
        return true
    end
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
    -- 改动原生组不重置奥冲的首层时间。只有整排开始或停止工作时才重建事件。
    for index, group in ipairs(self.burstGroups) do
        if group.key == key then
            local p = self.db.profile
            p[key] = value == true
            if not self:IsEnabled() or not p.classEnabled or not p.importantAuras then return true end
            local wanted = WantsBurst(self)
            -- 盗贼可单独开关前后两种单位，脱战切换时复用两池并重新连接锚点。
            if self.isRogue or (wanted ~= self.watchBurst and not (self.isMage and (p.arcaneBlast or p.flamestrike))) then
                self:Restart()
                return true
            end
            self.watchBurst = wanted
            if group.armor then SyncRoleEvents(self) end
            if not wanted then
                StopBurst(self)
            elseif self.burstRunning then
                SyncAuraGroup(self, self.burstContainer, group, index)
                LayoutBurst(self)
                PositionBurst(self)
            else
                self:StartBurst()
            end
            if self.blastUnlocked then self:RenderBlast() else ResumeAuraPreview(self) end
            return true
        end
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

local function ReadWeaponReminder(p, spec, initialWeapons)
    local minutes = p[spec.minutes]
    local threshold = (weaponWarnMinutes[minutes] and minutes or 3) * 60
    local text, delay, hasUnknown, hasPresent
    for slot = 16, 17 do
        if p[slot == 16 and spec.main or spec.off] then
            local status, seconds, weapon = Adapter:ReadWeaponImbue(slot)
            -- 首次读到附魔后，同一把武器仍可能短暂报空。真正换武器则立即解除该手保护。
            if initialWeapons then
                if initialWeapons[slot] == nil then
                    initialWeapons[slot] = status == "present" and weapon or false
                elseif weapon and initialWeapons[slot] ~= weapon then
                    initialWeapons[slot] = false
                end
                if status == "missing" and weapon and initialWeapons[slot] == weapon then
                    status = "unknown"
                end
            end
            if status == "missing" then return spec.missing end
            if status == "unknown" then hasUnknown = true
            elseif status == "present" then hasPresent = true end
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
    return text, delay, hasUnknown, hasPresent
end

local weaponTransitionGrace = 3.0
local weaponTransitionInterval = 1.0

local function ClearWeaponTransition(module)
    module.weaponTransitionDeadline, module.weaponRecheckDeadline, module.initialWeapons = nil, nil, nil
end

local function RefreshWeaponReminder(module)
    module.weaponWarnTimer = nil
    module:Refresh()
end

function Definition:RenderWeapon(preview)
    local spec = self.weaponReminder
    if not spec then return end
    local text, delay, hasUnknown, hasPresent
    local shaman = self.shamanWeaponState
    local now = GetTime()
    local transitionRemaining = self.weaponTransitionDeadline and (self.weaponTransitionDeadline - now)
    if transitionRemaining and transitionRemaining <= 0 then
        self.weaponTransitionDeadline, transitionRemaining = nil, nil
    end
    local recheckRemaining = self.weaponRecheckDeadline and (self.weaponRecheckDeadline - now)
    if recheckRemaining and recheckRemaining <= 0 then
        ClearWeaponTransition(self)
        recheckRemaining = nil
    end
    if preview then
        ClearWeaponTransition(self)
        if self.watchPoison or self.watchShamanWeapon then text = spec.missing end
    else
        if self.watchPoison and self.carriedPoison == nil then
            self.carriedPoison = self.poisonItems ~= nil and Adapter:HasCarriedPoison(self.poisonItems)
        end
        local active = (self.watchPoison and self.carriedPoison) or (self.watchShamanWeapon and shaman and shaman.known)
        if active then
            text, delay, hasUnknown, hasPresent = ReadWeaponReminder(self.db.profile, spec, self.initialWeapons)
            if text == spec.missing and transitionRemaining then
                text = nil
            elseif text ~= spec.missing and hasPresent and not hasUnknown then
                self.weaponTransitionDeadline = nil
            end
            if recheckRemaining then
                local wait = math.min(weaponTransitionInterval, recheckRemaining)
                delay = delay and math.min(delay, wait) or wait
            end
        end
    end
    local icon = shaman and (shaman.iconID or shaman.previewID) or spec.icon
    View:RenderRow(self, spec.key, spec.order, text or spec.missing, text and icon or nil)
    if delay and (recheckRemaining or not text) then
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
            self.weaponSlotEvent = Adapter:GetWeaponSlotEvent()
            self:RegisterEvent(self.weaponEnchantEvent, self.OnWeaponInventory)
            if self.weaponSlotEvent then self:RegisterEvent(self.weaponSlotEvent, self.OnWeaponInventory) end
            self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", self.OnWeaponInventory)
        else
            if self.weaponEnchantEvent then self:UnregisterEvent(self.weaponEnchantEvent) end
            if self.weaponSlotEvent then self:UnregisterEvent(self.weaponSlotEvent) end
            self.weaponEnchantEvent, self.weaponSlotEvent = nil, nil
            self:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED")
        end
    end
    if not (preview or watching and (self.watchBuffs or self.watchFood or self.watchPoison or self.watchShamanWeapon)) then
        -- 暂时隐藏时不运行计时器。恢复显示只使用原截止时间，不能在脱战时重开宽限。
        if self.weaponRecheckDeadline and GetTime() >= self.weaponRecheckDeadline then
            ClearWeaponTransition(self)
        end
        for _, spec in ipairs(self.buffRows) do View:Hide(self, spec.key) end
        self:HideFood()
        if self.weaponReminder then View:Hide(self, self.weaponReminder.key) end
        return
    end
    self:Render()
end

function Definition:OnRoleChanged()
    RefreshArmorRole(self, false)
    if self.watchBuffs and self.buffRows[1].requiredTalent then self:Refresh() end
end

local function RefreshTalents(module)
    RefreshArmorRole(module, true)
    module.states = nil
    module:Refresh()
end

function Definition:OnTalentChanged(event, unit)
    if event == "PLAYER_SPECIALIZATION_CHANGED" and not TalentRole.IsSecret(unit) and unit ~= nil and unit ~= "player" then return end
    RefreshTalents(self)
    if self:IsWatching() or (self.watchBurst and self.tankCapable and not Adapter:IsInCombat()) then
        self:RequestRefresh("talentRecheck", RefreshTalents, TalentRole.recheckDelay)
    end
end

function Definition:OnContextChanged(event)
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
        RefreshArmorRole(self, event == "PLAYER_ENTERING_WORLD")
    end
    if event == "PLAYER_REGEN_ENABLED" then
        self:StartBurst()
        if self.burstRunning and self.burstArtPending then RefreshBurstBorder(self) end
    end
    if event == "PLAYER_DEAD" and self.flameStart then self:ClearFlame() end
    if event == "PLAYER_DEAD" and self.blastStacks then self:ClearBlast() end
    if self.blastUnlocked and event == "PLAYER_REGEN_DISABLED" then self:SetUnlocked(false) end
    if event == "PLAYER_REGEN_DISABLED" and self:CancelRefresh("talentRecheck") then self.states = nil end
    if event == "PLAYER_ENTERING_WORLD" then self.carriedFood = nil end
    if event == "PLAYER_ENTERING_WORLD" or event == "SPELLS_CHANGED" then
        self.carriedPoison, self.shamanWeaponState = nil, nil
    end
    if event == "PLAYER_DEAD" then
        ClearWeaponTransition(self)
    elseif (event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST")
        and (self.watchPoison or self.watchShamanWeapon) then
        -- 复活或跑本进门瞬间武器附魔可能尚未同步，先宽限复查避免误报卡住。
        local deadline = GetTime() + weaponTransitionGrace
        self.weaponTransitionDeadline = deadline
        self.weaponRecheckDeadline = deadline
        self.initialWeapons = {}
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
    local p = self.db.profile
    local watchBlast = self.isMage and p.importantAuras and (p.arcaneBlast or p.flamestrike)
    if p.classEnabled ~= false and p.food and not self.foodItems then
        self.foodItems, self.foodBuffs = Adapter:GetAttributeFood()
    end
    self.watchFood = p.food == true and self.foodItems ~= nil
    self.watchPoison = self.isRogue and p.poison == true and (p.poisonMain or p.poisonOff) == true
    self.watchShamanWeapon = self.isShaman and p.shamanWeapon == true and (p.shamanWeaponMain or p.shamanWeaponOff) == true
    local watchWeapon = self.watchPoison or self.watchShamanWeapon
    if p.classEnabled ~= false and self.watchPoison then self.poisonItems = Adapter:GetPoisonItems() end
    self.watchBurst = WantsBurst(self)
    self.active = p.classEnabled ~= false and (self.watchBuffs or self.watchFood or watchWeapon or watchBlast or self.watchBurst)
    if not self.active then return end
    SyncRoleEvents(self)
    self:StartBurst()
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
    end
    self.states = nil
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED",
        "PLAYER_REGEN_ENABLED", "PLAYER_UPDATE_RESTING"}) do
        self:RegisterEvent(event, self.OnContextChanged)
    end
    self:OnContextChanged()
end

function Definition:StopWork()
    StopBurst(self)
    self.watchBurst, self.roleListening, self.talentListening = false, false, false
    self.armorRoleState.tankPreset = nil
    self:UnregisterAllEvents()
    self:CancelRefresh("talentRecheck")
    Cancel(self, "refreshTimer")
    Cancel(self, "weaponWarnTimer")
    self:HideFood()
    self.listeningBags, self.listeningFoodBags, self.listeningWeapon = false, false, false
    self.carriedFood, self.carriedPoison, self.poisonItems = nil, nil, nil
    self.weaponEnchantEvent, self.weaponSlotEvent, self.shamanWeaponState = nil, nil, nil
    ClearWeaponTransition(self)
    self.foodItems, self.foodBuffs = nil, nil
    self.active, self.watching, self.listening, self.preview = false, false, false, false
    self.states = nil
    self:SetUnlocked(false)
    self:ClearFlame()
    self:ClearBlast()
    if self.flameOwned then
        self:ReleaseFrame(self.flameIcon.cooldown)
        self:ReleaseFrame(self.flameIcon.labels)
        self:ReleaseFrame(self.flameIcon)
        self.flameOwned = false
    end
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
function Definition:Restart()
    local preview = self.blastUnlocked
    self:StopWork()
    self:StartWork()
    if preview and CanMoveBurst(self) then self:SetUnlocked(true) else ResumeAuraPreview(self) end
end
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
