local _, ns = ...
if not (ns.Build.Is("classic-infinite") and ns.Build.HasModule("ExtraTools")) then return end

-- Only extend the existing EUI Dual Spec block. Keep its native layout,
-- profile and secure delegates. Restore the original routes on detach.
local Spec = { DEFAULT_ICON_SCALE = 80 }
local TEXT_BASE = 115 -- Approved size at 115% bar text and 80% RS icon.
ns.EllesmereDualSpec = Spec
local events = { "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "TRAIT_CONFIG_UPDATED",
    "TRAIT_TREE_CURRENCY_INFO_UPDATED", "CHARACTER_POINTS_CHANGED" }
-- Blizzard ChrSpecialization.SpellIconFileID (retail client), arranged in
-- Forever's left-to-right talent-tree order. Combat rogue uses Outlaw art.
local icons = {
    WARRIOR = {132355,132347,132341}, PALADIN = {135920,236264,135873},
    HUNTER = {461112,236179,461113}, ROGUE = {236270,236286,132320},
    PRIEST = {135940,237542,136207}, SHAMAN = {136048,237581,136052},
    MAGE = {135932,135810,135846}, WARLOCK = {136145,136172,136186},
    DRUID = {136096,132115,136041},
}
-- Forever Interface/Icons/ClassIcon_*. Keep the fallback reusable, but never
-- cache a failed talent read: the next native refresh may have real points.
local classArt = {
    WARRIOR = {icon=626008}, PALADIN = {icon=626003}, HUNTER = {icon=626000},
    ROGUE = {icon=626005}, PRIEST = {icon=626004}, SHAMAN = {icon=626006},
    MAGE = {icon=626001}, WARLOCK = {icon=626007}, DRUID = {icon=625999},
}
local labels = {
    WARRIOR = {"武器","狂怒","防护"}, PALADIN = {"神圣","防护","惩戒"},
    HUNTER = {"野兽控制","射击","生存"}, ROGUE = {"刺杀","战斗","敏锐"},
    PRIEST = {"戒律","神圣","暗影"}, SHAMAN = {"元素","增强","恢复"},
    MAGE = {"奥术","火焰","冰霜"}, WARLOCK = {"痛苦","恶魔学识","毁灭"},
    DRUID = {"平衡","野性","恢复"},
}
local records = {}
local owner, api, originalFactory, factoryWrapper, cached, watched
local function locked()
    return InCombatLockdown and InCombatLockdown()
end
local function enabled()
    return owner and owner.runtimeActive and owner:GetProfile().ellesmereDualSpec ~= false
end
local function invalidate() cached = nil end
function Spec:Invalidate() invalidate() end
function Spec:GetScale(current)
    return math.max(50, math.min(100, tonumber(current:GetProfile().ellesmereDualSpecIconScale) or self.DEFAULT_ICON_SCALE))
end
function Spec:RefreshAppearance()
    if locked() then return end
    for inst, rec in pairs(records) do
        if rec.active and not inst._dead then inst:Refresh() end
    end
end
local function syncEvents()
    local wanted = false
    if enabled() then
        for _, rec in pairs(records) do if rec.active then wanted = true; break end end
    end
    if watched == wanted or not owner then return end
    watched = wanted
    invalidate()
    -- The world event already belongs to PluginEnhancements; never take it over.
    for i = 1, #events do
        if wanted then owner:RegisterEvent(events[i], invalidate) else owner:UnregisterEvent(events[i]) end
    end
end

local function snapshot()
    if cached ~= nil then return cached or nil end
    local _, class = UnitClass("player")
    if locked() then return classArt[class] end
    local talent = ns.InfiniteTalentRole
    if not icons[class] then return end
    if not talent or not talent.ReadActivePointDistribution then return classArt[class] end
    local ok, points = pcall(talent.ReadActivePointDistribution)
    if not ok or not points or not icons[class][points.lead] then return classArt[class] end
    local localized = GetLocale and GetLocale() == "zhCN"
    cached = { points = points, icon = icons[class][points.lead],
        label = localized and (points.tied and "混合" or labels[class][points.lead])
            or (points.tied and "Hybrid" or nil) }
    return cached
end
local function regions(content)
    if not content or type(content.GetRegions) ~= "function" then return end
    local text, icon
    for _, region in ipairs({content:GetRegions()}) do
        local kind = region.GetObjectType and region:GetObjectType()
        if kind == "FontString" then if text then return end; text = region
        elseif kind == "Texture" then if icon then return end; icon = region end
    end
    if text and icon and type(text.SetText) == "function" and type(icon.SetTexture) == "function" then
        return text, icon
    end
end

-- Elles 10.2.7 hides the texture and removes the slot when it has no lead.
-- Restore the same slot before MaybeRelayout measures the block, so an auto
-- bar never alternates between its text-only and icon widths.
local function fillClassSlot(inst, text, icon, art, width, height)
    local content, kit = inst.content, api.BlockKit
    local base = kit.CONTENT_BASE
    local font = math.max(9, math.floor(base * 0.4333 + 0.5))
    local size = math.min(font + 8, math.max(14, math.floor(base * 0.72 + 0.5)))
    icon:SetTexture(art)
    icon:SetSize(size, size)
    text:ClearAllPoints()
    if inst.ctx.IsVertical() then
        local y = 4 + size + 2
        icon:SetPoint("TOP", content, "TOP", 0, -4)
        text:SetPoint("TOP", content, "TOP", 0, -y)
        height = math.max(height, y + api.SnapToPixelGrid(text:GetStringHeight()) + 4)
    else
        local x = size + kit.ICON_GAP
        icon:SetPoint("LEFT", content, "LEFT", 0, 0)
        text:SetPoint("LEFT", content, "LEFT", x, 0)
        width = x + api.SnapToPixelGrid(text:GetStringWidth()) + 4
    end
    icon:Show()
    return width, height
end

-- EUI tints its monochrome art on refresh AND on hover/leave. Only the
-- texture holding our full-color icon should ignore those RGB writes.
local function releaseTint(rec)
    if rec.tint and rec.icon.SetVertexColor == rec.tint then
        rec.icon.SetVertexColor = rec.setColor
    end
    rec.art = nil
end

-- GroupName in Elles already selected the active group (including zero
-- points). Translate only its stock group labels, never the player's names.
local function groupLabel(original, cfg)
    if not GetLocale or GetLocale() ~= "zhCN" then return original end
    local translate = _G.EllesmereUI and _G.EllesmereUI.L
    if not translate then return original end
    if original == translate("Secondary Spec") and original ~= cfg.secondaryLabel then return "副天赋" end
    if original == translate("Primary Spec") and original ~= cfg.primaryLabel then return "主天赋" end
    return original
end

local hints = {
    zhCN = {
        left="左键：", right="右键：", middle="中键：",
        swap="切换双天赋", talents="天赋面板", book="法术书",
    },
    zhTW = {
        left="左鍵：", right="右鍵：", middle="中鍵：",
        swap="切換雙天賦", talents="天賦面板", book="法術書",
    },
    enUS = {
        left="Left Button:", right="Right Button:", middle="Middle Button:",
        swap="Switch talents", talents="Talents", book="Spellbook",
    },
}
hints.enGB = hints.enUS

-- EUI builds the same tooltip on enter and during hovered refreshes.
-- Limit the hint change to this call, leaving other data blocks alone.
local function callWithHint(module, fn, ...)
    local add = module.Tip_AddDouble
    local lang = EllesmereUI.LOCALE or GetLocale()
    local dual = not locked() and (GetNumSpecGroups() or 0) >= 2
    local L, words = module.L, hints[lang]
    local function hint(left, right, ...)
        if left == L.LEFT_CLICK and right == L.OPEN_TALENTS then
            if not dual then return end
            return add(words and words.left or left, (words or hints.enUS).swap, ...)
        elseif left == L.RIGHT_CLICK then
            add(words and words.right or left, words and words.talents or L.OPEN_TALENTS, ...)
            return add(words and words.middle or L.MIDDLE_CLICK, words and words.book or right, ...)
        elseif left == L.SHIFT_LEFT_CLICK or left == L.SHIFT_RIGHT_CLICK then
            return
        end
        return add(left, right, ...)
    end
    module.Tip_AddDouble = hint
    local ok, result = pcall(fn, ...)
    if module.Tip_AddDouble == hint then module.Tip_AddDouble = add end
    return ok, result
end

local function releaseClick(rec)
    local click = rec.click
    if not click then return end
    local button = click.button
    local function restore()
        if rec.click ~= click then return end
        rec.click = nil
        if button:GetScript("PostClick") == click.post then
            button:SetScript("PostClick", click.originalPost)
        end
        if click.target and not button:GetAttribute("*clickbutton1") then
            button:SetAttribute("*clickbutton1", click.target)
        end
        if button:GetAttribute("*clickbutton2") == click.target then
            button:SetAttribute("*clickbutton2", click.book)
        end
        if button:GetAttribute("_onstate-combatlock") == click.driver then
            button:SetAttribute("_onstate-combatlock", click.originalDriver)
        end
        if button:GetAttribute("*clickbutton3") == click.book then
            button:SetAttribute("*clickbutton3", nil)
            if button:GetAttribute("type3") == "click" then button:SetAttribute("type3", nil) end
        end
        if button:GetScript("OnEnter") == click.enter then button:SetScript("OnEnter", click.originalEnter) end
    end
    if locked() then
        click.module.DeferUntilOOC("rs:dualspec:" .. tostring(button), function()
            if records[click.inst] ~= rec or not rec.active or not enabled() then restore() end
        end)
    else
        restore()
    end
end

local function syncClick(inst, rec)
    if locked() then return end
    local si = C_SpecializationInfo
    if not si or not si.GetActiveSpecGroup or not si.SetActiveSpecGroup
        or not GetNumSpecGroups then
        releaseClick(rec)
        return
    end
    if rec.click or not inst.key or not api.DeferUntilOOC or not api.Tip_AddDouble or not api.L then return end
    local button = _G["EWB_DUALSPEC_" .. inst.key]
    if not button or button:GetParent() ~= inst.content or button:GetAttribute("type1") ~= "click" then return end
    local target = button:GetAttribute("*clickbutton1")
    local book = button:GetAttribute("*clickbutton2")
    local driver = button:GetAttribute("_onstate-combatlock")
    if not target or (target ~= _G.EUI_TalentsRoute and target ~= _G.TalentMicroButton) then return end
    if not book or (book ~= _G.EUI_SpellbookRoute and book ~= _G.SpellbookMicroButton) then return end
    if type(driver) ~= "string" or button:GetAttribute("type2") ~= "click"
        or button:GetAttribute("type3") or button:GetAttribute("*clickbutton3") then return end
    local post, enter = button:GetScript("PostClick"), button:GetScript("OnEnter")
    if not post or not enter then return end
    local click = { inst=inst, button=button, module=api, target=target, originalPost=post, originalEnter=enter }
    click.book, click.originalDriver = book, driver
    click.driver = driver .. "\nself:SetAttribute('type3', newstate == 'nocombat' and 'click' or nil)"
    click.enter = function(...)
        if rec.click ~= click or not rec.active or not enabled() then return enter(...) end
        local ok, result = callWithHint(click.module, enter, ...)
        if not ok then error(result, 0) end
        return result
    end
    click.post = function(frame, mouse, ...)
        if mouse == "MiddleButton" and rec.click == click and rec.active and enabled() and not locked()
            and click.module.Tip_Hide then
            click.module.Tip_Hide(frame)
        end
        if mouse == "LeftButton" and rec.click == click and rec.active and records[inst] == rec and enabled() and not locked()
            and not IsShiftKeyDown() and not IsControlKeyDown() and not IsAltKeyDown()
            and not frame:GetAttribute("*clickbutton1") and (GetNumSpecGroups() or 0) >= 2 then
            local group = si.GetActiveSpecGroup()
            if group == 1 or group == 2 then
                local ok = pcall(si.SetActiveSpecGroup, 3 - group)
                if not ok then EllesmereUI.PrintError(EllesmereUI.L("Could not switch specialization.")) end
            end
        end
        return post(frame, mouse, ...)
    end
    -- EUI registers AnyUp. Its secure driver gates buttons 1/2; extend the
    -- same state transition to 3. Modifier clicks still use EUI's PostClick.
    button:SetAttribute("*clickbutton1", nil)
    button:SetAttribute("*clickbutton2", target)
    button:SetAttribute("*clickbutton3", book)
    button:SetAttribute("_onstate-combatlock", click.driver)
    button:SetAttribute("type3", "click")
    button:SetScript("PostClick", click.post)
    button:SetScript("OnEnter", click.enter)
    rec.click = click
end

local function track(inst, active)
    if not inst or not inst.cfg or inst.cfg.type ~= "dualspec" or records[inst]
        or type(inst.Refresh) ~= "function" or type(inst.Enable) ~= "function"
        or type(inst.Disable) ~= "function" or type(inst.Destroy) ~= "function" then return end
    local text, icon = regions(inst.content)
    if not text then return end -- Unknown EUI block layout must remain untouched.
    local rec = { active = active, refresh = inst.Refresh, enable = inst.Enable,
        disable = inst.Disable, destroy = inst.Destroy }
    if icon.SetVertexColor and icon.GetTexture then
        local setColor = icon.SetVertexColor
        rec.icon, rec.setColor = icon, setColor
        rec.tint = function(frame, r, g, b, ...)
            if rec.art and frame:GetTexture() == rec.art then
                return setColor(frame, 1, 1, 1, ...)
            end
            return setColor(frame, r, g, b, ...)
        end
    end
    records[inst] = rec
    local function refresh(self, ...)
        local data = rec.active and enabled() and snapshot()
        if not data then return rec.refresh(self, ...) end
        local d, cfg = data.points, self.cfg.settings or {}
        local custom = d and cfg[d.group == 2 and "secondaryLabel" or "primaryLabel"]
        local textSetter, textureSetter = text.SetText, icon.SetTexture
        local sizeSetter, pointSetter = icon.SetSize, icon.SetPoint
        -- Content scale is already inherited by both regions from EUI.
        local bar = self.ctx and self.ctx.cfg
        local fontScale = tonumber(bar and bar.fontScale) or 100
        local scale = (Spec:GetScale(owner) / 100) * (fontScale / TEXT_BASE)
        local shrinkX, shrinkY = 0, 0
        local resized, repositioned
        -- Keep the provider's reserved icon slot and layout calculation.
        if not locked() and scale ~= 1 and type(sizeSetter) == "function" and type(pointSetter) == "function" then
            resized = function(frame, w, h)
                local newW = math.max(1, math.floor(w * scale + 0.5))
                local newH = math.max(1, math.floor(h * scale + 0.5))
                shrinkX, shrinkY = (w - newW) / 2, (h - newH) / 2
                return sizeSetter(frame, newW, newH)
            end
            repositioned = function(frame, point, relative, relativePoint, x, y)
                if point == "LEFT" and relativePoint == "LEFT" then
                    x = (x or 0) + shrinkX
                elseif point == "TOP" and relativePoint == "TOP" then
                    y = (y or 0) - shrinkY
                end
                return pointSetter(frame, point, relative, relativePoint, x, y)
            end
            icon.SetSize, icon.SetPoint = resized, repositioned
        end
        local decorated = function(frame, original)
            if type(original) ~= "string" then return textSetter(frame, original) end
            local label = type(custom) == "string" and custom ~= "" and custom or data.label
            return textSetter(frame, label or groupLabel(original, cfg))
        end
        local replacedIcon = false
        local nativeIcon = function(frame, _)
            replacedIcon = true
            return textureSetter(frame, data.icon)
        end
        -- The two regions are local to this block, not Blizzard's secure
        -- click button. Decorate only within the native refresh, so EUI
        -- measures the complete string and manages its own anchors.
        local content, setSize = self.content, self.content.SetSize
        local withSlot
        if not d and cfg.showIcon ~= false and not locked() and self.ctx and self.ctx.IsVertical
            and setSize and api.BlockKit.CONTENT_BASE and api.BlockKit.ICON_GAP and api.SnapToPixelGrid then
            withSlot = function(frame, w, h)
                if not replacedIcon then
                    w, h = fillClassSlot(self, text, icon, data.icon, w, h)
                end
                return setSize(frame, w, h)
            end
            content.SetSize = withSlot
        end
        text.SetText, icon.SetTexture = decorated, nativeIcon
        local ok, result
        if rec.click and api.Tip_IsOwned and api.Tip_IsOwned(rec.click.button) then
            ok, result = callWithHint(api, rec.refresh, self, ...)
        else
            ok, result = pcall(rec.refresh, self, ...)
        end
        if withSlot and content.SetSize == withSlot then content.SetSize = setSize end
        if text.SetText == decorated then text.SetText = textSetter end
        if icon.SetTexture == nativeIcon then icon.SetTexture = textureSetter end
        if resized and icon.SetSize == resized then icon.SetSize = sizeSetter end
        if repositioned and icon.SetPoint == repositioned then icon.SetPoint = pointSetter end
        if not ok then error(result, 0) end
        -- EUI resets UVs after SetTexture. Crop only the Blizzard art it just drew.
        if replacedIcon and icon.SetTexCoord then
            icon:SetTexCoord(0.10, 0.90, 0.10, 0.90)
        end
        if replacedIcon and rec.tint then
            rec.art = data.icon
            if icon.SetVertexColor == rec.setColor then icon.SetVertexColor = rec.tint end
            icon:SetVertexColor(1, 1, 1, 1)
        end
        syncClick(self, rec)
        return result
    end
    local function enable(self, ...)
        rec.active = true
        invalidate(); syncEvents()
        return rec.enable(self, ...)
    end
    local function disable(self, ...)
        releaseClick(rec)
        releaseTint(rec)
        rec.active = false; syncEvents()
        return rec.disable(self, ...)
    end
    local function destroy(self, ...)
        releaseClick(rec)
        releaseTint(rec)
        rec.active = false
        records[self] = nil
        syncEvents()
        return rec.destroy(self, ...)
    end
    rec.hooks = { Refresh = refresh, Enable = enable, Disable = disable, Destroy = destroy }
    inst.Refresh, inst.Enable, inst.Disable, inst.Destroy = refresh, enable, disable, destroy
    syncEvents()
end

function Spec:Detach()
    if api and api.BlockFactories.dualspec == factoryWrapper then
        api.BlockFactories.dualspec = originalFactory
    end
    local restore = {}
    for inst, rec in pairs(records) do
        releaseClick(rec)
        releaseTint(rec)
        for field, hook in pairs(rec.hooks) do
            if inst[field] == hook then
                inst[field] = rec[field:lower()]
            end
        end
        if rec.active and not inst._dead then restore[#restore+1] = inst end
        records[inst] = nil
    end
    syncEvents()
    api, originalFactory, factoryWrapper, cached, owner, watched = nil,nil,nil,nil,nil,nil
    for _, inst in ipairs(restore) do inst:Refresh() end
end

function Spec:Sync(current)
    if not current.runtimeActive or current:GetProfile().ellesmereDualSpec == false then
        if owner then self:Detach() end
        return
    end
    if locked() then return end
    local eui = _G.EllesmereUI
    local module = eui and eui.IS_FOREVER and eui._ModuleNS and eui._ModuleNS.EllesmereUIDataBars
    if api and module == api then return end
    if api then self:Detach() end
    if not module or not module.BlockFactories or type(module.BlockFactories.dualspec) ~= "function"
        or not module.BlockKit or type(module.BlockKit.MaybeRelayout) ~= "function"
        or type(module.BarsInOrder) ~= "function" or type(module.ApplyBar) ~= "function"
        or type(module.VisIsNever) ~= "function" then return end
    api, owner, originalFactory = module, current, module.BlockFactories.dualspec
    local nativeFactory = originalFactory
    factoryWrapper = function(...)
        local inst = nativeFactory(...)
        if api == module and enabled() then track(inst, false) end
        return inst
    end
    module.BlockFactories.dualspec = factoryWrapper

    -- Existing EUI instances are private. Discover only configured dualspec
    -- bars through a bounded native ApplyBar call; no permanent shared hook.
    local kit, found = module.BlockKit, {}
    local original = kit.MaybeRelayout
    local probe = function(inst, ...)
        if inst and inst.cfg and inst.cfg.type == "dualspec" then found[inst] = true end
        return original(inst, ...)
    end
    kit.MaybeRelayout = probe
    local ok = pcall(function()
        for _, bar in ipairs(module.BarsInOrder() or {}) do
            if not module.VisIsNever(bar) then
                for _, block in ipairs(bar.blocks or {}) do
                    if block.type == "dualspec" then module.ApplyBar(bar.id); break end
                end
            end
        end
    end)
    if kit.MaybeRelayout == probe then kit.MaybeRelayout = original end
    if not ok then self:Detach(); return end
    for inst in pairs(found) do
        if not records[inst] then track(inst, true); inst:Refresh() end
    end
end
