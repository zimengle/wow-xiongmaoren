local _, ns = ...
if not ns.Build.HasModule("TerrainIndicator") then return end
local Adapter, data = ns.TerrainIndicatorAdapter, ns.TerrainAreas
local DEFAULTS = { mode = "icons", iconSize = 18, fontSize = 15,
    maxLevelOnly = true, insideOpacity = 100, outsideOpacity = 40 }
local SCENES = { "none", "party", "raid", "pvp" }
local EMPTY_IDS = {}
local function scopeValue(scope)
    local value = { all = true }
    for _, key in ipairs(SCENES) do
        value[key] = scope[key]
        if not scope[key] then value.all = false end
    end
    return value
end
local Definition = { defaultEnabled = true, defaults = { profile = DEFAULTS } }
local ICON_GAP, MIN_SIZE, MAX_ICON, MAX_FONT = 3, 10, 48, 32
local ATLAS = "Interface\\AddOns\\RurutiaSuite\\Media\\Textures\\TerrainTypes.tga"
local function Hide(frame) frame:Hide() end
local function HideOverlay(frame)
    if ns.MoveOverlay and frame.__rsMoveOverlayRecord then ns.MoveOverlay:CancelDrag(frame.__rsMoveOverlayRecord) end
    frame:Hide()
    frame:SetScript("OnDragStart", nil); frame:SetScript("OnDragStop", nil); frame:SetScript("OnClick", nil)
end
local function finite(v)
    return type(v) == "number" and v == v and math.abs(v) < math.huge
end
local function bounded(key, value, minimum, maximum)
    if not finite(value) then return DEFAULTS[key] end
    return math.max(minimum, math.min(maximum, math.floor(value + 0.5)))
end
function Definition:Initialize()
    self:Normalize()
    ns:RegisterMoveProvider({ name = "TerrainIndicator", reset = "ResetPosition",
        isMovable = function(module) return module.active == true end })
end
function Definition:Normalize()
    local p = self.db.profile
    if p.mode ~= "icons" and p.mode ~= "text" then p.mode = "icons" end
    p.iconSize = bounded("iconSize", p.iconSize, MIN_SIZE, MAX_ICON)
    p.fontSize = bounded("fontSize", p.fontSize, MIN_SIZE, MAX_FONT)
    p.insideOpacity = bounded("insideOpacity", p.insideOpacity, 0, 100)
    p.outsideOpacity = bounded("outsideOpacity", p.outsideOpacity, 0, 100)
    p.maxLevelOnly = p.maxLevelOnly ~= false
    if type(p.scope) ~= "table" then p.scope = {} end
    for _, key in ipairs(SCENES) do p.scope[key] = p.scope[key] ~= false end
    if not finite(p.x) or not finite(p.y) then p.x, p.y = nil, nil end
end
local function labelsFor(ids)
    local labels = {}
    for i, id in ipairs(ids) do labels[i] = data.labels[id] end
    return table.concat(labels, " ")
end
function Definition:HideTooltip()
    if self.tooltip then self.tooltip:Hide() end
end
function Definition:ShowTooltip()
    if not self.active or not self.hoverEnabled or self.unlocked
        or self.db.profile.mode ~= "icons" or not self.frame:IsShown()
        or not self.last or #self.last == 0 then return end
    local tip = self.tooltip
    if not tip then
        -- A private native tooltip avoids modifying the shared GameTooltip's
        -- mouse flags or hiding another addon's tooltip.
        tip = self:CreateFrame("GameTooltip", "RSTerrainIndicatorTooltip", UIParent,
            "GameTooltipTemplate", Hide, "Terrain tooltip")
        self.tooltip = tip
        tip:SetFrameStrata("TOOLTIP")
        tip:EnableMouse(false)
        if tip.SetMouseClickEnabled then tip:SetMouseClickEnabled(false) end
        if tip.SetMouseMotionEnabled then tip:SetMouseMotionEnabled(false) end
    elseif not self.tooltipOwned then
        self:OwnFrame(tip, Hide, "Terrain tooltip")
    end
    self.tooltipOwned = true
    -- Only already-resolved, static labels are used, including while in combat.
    tip:SetOwner(self.frame, "ANCHOR_TOP")
    tip:ClearLines()
    tip:AddLine(labelsFor(self.last), 1, 1, 1)
    tip:Show()
end
function Definition:UpdateHover()
    local frame = self.frame
    if not frame then return end
    local supported = self.hoverSupported
    local wanted = supported and self.active == true and not self.unlocked
        and self.db.profile.mode == "icons" and self.last ~= nil and #self.last > 0
        and frame:IsShown()
    wanted = wanted == true
    if not wanted then self:HideTooltip() end
    if self.hoverEnabled == wanted then return end
    if supported then
        -- Both APIs must be present; never fall back to EnableMouse(true).
        local clickOK = pcall(frame.SetMouseClickEnabled, frame, false)
        local motionOK = clickOK and pcall(frame.SetMouseMotionEnabled, frame, wanted)
        if not motionOK then
            frame:EnableMouse(false)
            self.hoverSupported, wanted = false, false
        end
    else
        frame:EnableMouse(false)
    end
    self.hoverEnabled = wanted
end
function Definition:BindHover(frame)
    frame:EnableMouse(false)
    self.hoverSupported = type(frame.SetMouseClickEnabled) == "function"
        and type(frame.SetMouseMotionEnabled) == "function"
    self.hoverEnabled = nil
    if self.hoverSupported then
        frame:SetScript("OnEnter", function() self:ShowTooltip() end)
        frame:SetScript("OnLeave", function() self:HideTooltip() end)
        frame:SetScript("OnHide", function() self:HideTooltip() end)
    end
end
function Definition:CleanupDisplay(frame)
    self:HideTooltip()
    frame:EnableMouse(false)
    frame:SetScript("OnEnter", nil); frame:SetScript("OnLeave", nil); frame:SetScript("OnHide", nil)
    self.hoverEnabled, self.hoverSupported = nil, false
    frame:Hide()
end
function Definition:EnsureFrame()
    if self.frame then
        if not self.frameOwned then
            self:OwnFrame(self.frame, self.displayCleanup, "Terrain indicator")
            self:BindHover(self.frame)
            self.frameOwned = true
        end
        return self.frame
    end
    self.displayCleanup = self.displayCleanup or function(frame) self:CleanupDisplay(frame) end
    local frame = self:CreateFrame("Frame", "RSTerrainIndicator", UIParent, nil,
        self.displayCleanup, "Terrain indicator")
    self.frame, self.icons, self.frameOwned = frame, {}, true
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true); frame:SetClampedToScreen(true)
    self:BindHover(frame)
    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    self.text = text
    text:SetPoint("CENTER", frame, "CENTER", 0, 0)
    text:SetTextColor(1, 1, 1, 1)
    frame:Hide()
    self:ApplyPosition()
    return frame
end
function Definition:ApplyPosition()
    if Adapter:InCombat() or not self.frame then return false end
    local frame, p = self.frame, self.db.profile
    local drag = frame.__rsMoveOverlayRecord
    if drag and drag.dragActive then return false end
    local anchor = Adapter:DefaultAnchor()
    self.anchor = anchor
    frame:ClearAllPoints()
    if p.x and p.y then
        frame:SetPoint("CENTER", UIParent, "CENTER", p.x, p.y)
    elseif anchor then
        -- Bottom-center, above the reputation strip, matching the requested red box.
        frame:SetPoint("BOTTOM", anchor, "BOTTOM", 0, 13)
    else
        frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -70, -180)
    end
    return true
end
function Definition:GetPosition()
    local p = self.db.profile
    if finite(p.x) and finite(p.y) then return p.x, p.y end
    if not self.frame then return 0, 0 end
    local x, y = self.frame:GetCenter()
    local cx, cy = UIParent:GetCenter()
    local scale, root = self.frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not (finite(x) and finite(y) and finite(cx) and finite(cy) and finite(scale) and finite(root) and root > 0) then
        return 0, 0
    end
    return (x * scale - cx * root) / root, (y * scale - cy * root) / root
end
function Definition:SetPosition(x, y)
    if Adapter:InCombat() or not finite(x) or not finite(y) then return false end
    self.db.profile.x, self.db.profile.y = x, y
    return self:ApplyPosition()
end
function Definition:ResetPosition()
    if Adapter:InCombat() then return false end
    local drag = self.frame and self.frame.__rsMoveOverlayRecord
    if drag and drag.dragActive then return false end
    self.db.profile.x, self.db.profile.y = nil, nil
    self:ApplyPosition()
    return true
end
local function same(a, b)
    if not a or #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end
function Definition:ApplyVisibility()
    local frame = self.frame
    if not frame then return end
    local p = self.db.profile
    local opacity = self.scene == "none" and p.outsideOpacity or p.insideOpacity
    if self.unlocked then opacity = 100 end
    if not self.unlocked and (not self.last or #self.last == 0 or opacity == 0) then
        frame:Hide()
    else
        if self.opacity ~= opacity then frame:SetAlpha(opacity / 100); self.opacity = opacity end
        frame:Show()
    end
    self:UpdateHover()
end
function Definition:Paint(force)
    if not self.active or Adapter:InCombat() then return end
    local ids = self.last or EMPTY_IDS
    local p = self.db.profile
    local mode = p.mode
    local size = mode == "icons" and p.iconSize or p.fontSize
    if #ids == 0 and not self.unlocked then
        self:ApplyVisibility()
        return
    end
    local frame = self:EnsureFrame()
    local drag = frame.__rsMoveOverlayRecord
    if drag and drag.dragActive then return end
    if force or self.paintedMode ~= mode or self.paintedSize ~= size
        or not same(self.paintedIDs, ids) or self.paintedUnlocked ~= self.unlocked then
        self:HideTooltip()
        local count = mode == "icons" and #ids or 0
        for index = 1, count do
            local icon = self.icons[index]
            if not icon then
                icon = frame:CreateTexture(nil, "ARTWORK")
                icon:SetTexture(ATLAS)
                self.icons[index] = icon
            end
            local k = ids[index] - 10
            local x, y = k % 4 / 4, math.floor(k / 4) / 4
            icon:SetTexCoord(x, x + .25, y, y + .25)
            icon:SetSize(size, size)
            icon:ClearAllPoints(); icon:SetPoint("CENTER", frame, "CENTER", (index - (count + 1) / 2) * (size + ICON_GAP), 0)
            icon:Show()
        end
        for i = count + 1, #self.icons do self.icons[i]:Hide() end
        if mode == "text" and #ids > 0 then
            if ns.Font then ns.Font:ApplyFontString(self.text, ns.Font:GetPath("interface"), size, "OUTLINE") end
            self.text:SetText(labelsFor(ids))
            self.text:Show()
            frame:SetSize(math.max(48, self.text:GetStringWidth() + 8), math.max(size, self.text:GetStringHeight()) + 8)
        else
            self.text:Hide()
            frame:SetSize(count > 0 and count * (size + ICON_GAP) - ICON_GAP or 120, size + 5)
        end
        self.paintedMode, self.paintedIDs, self.paintedUnlocked, self.paintedSize = mode, ids, self.unlocked, size
    end
    if not self.db.profile.x and self.anchor ~= Adapter:DefaultAnchor() then self:ApplyPosition() end
    self:ApplyVisibility()
end
function Definition:Refresh(event, newLevel)
    if not self.active or Adapter:InCombat() then return end
    local p = self.db.profile
    if p.maxLevelOnly and not Adapter:AtMaxLevel(event == "PLAYER_LEVEL_UP" and newLevel or nil) then
        self.last = nil
    else
        local scene, map = Adapter:ReadInstance()
        self.scene = scene or self.scene
        if not p.scope[self.scene] then
            self.last = nil
        elseif scene then
            local current = Adapter:ReadTerrain(map)
            if current and not same(self.last, current) then self.last = current end
        end
    end
    self:Paint()
end
function Definition:OnCombat()
    -- Keep the last resolved area visible. Never ask the location APIs in combat.
    if self.unlocked then self:SetUnlocked(false) end
end
function Definition:Enable()
    self.active = true
    self:Normalize()
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
        "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED"}) do
        self:RegisterEvent(event, self.Refresh)
    end
    self:RegisterEvent("PLAYER_REGEN_DISABLED", self.OnCombat)
    self:Refresh()
end
function Definition:Disable()
    self.active, self.last, self.scene = false, nil, nil
    self:SetUnlocked(false)
    self.paintedMode, self.paintedIDs = nil, nil
    self:UnregisterAllEvents()
    if self.frameOwned then self:ReleaseFrame(self.frame); self.frameOwned = false end
    if self.tooltipOwned then self:ReleaseFrame(self.tooltip); self.tooltipOwned = false end
end
function Definition:ProfileChanged()
    self:Normalize()
    if self.active then self:ApplyPosition(); self:Refresh() end
end
function Definition:SetEnabled(value)
    if Adapter:InCombat() then return false end
    return ns.Assembly:SetModuleEnabled("TerrainIndicator", value == true)
end
function Definition:SetMode(mode)
    if Adapter:InCombat() or (mode ~= "icons" and mode ~= "text") then return false end
    self.db.profile.mode = mode
    self:Paint(true)
    return true
end
function Definition:ResetDefaults()
    if not self:ResetPosition() then return false end
    for key, value in pairs(DEFAULTS) do self.db.profile[key] = value end
    for _, key in ipairs(SCENES) do self.db.profile.scope[key] = true end
    if not self:IsEnabled() then return self:SetEnabled(true) end
    self:Refresh()
    return true
end
function Definition:OpenSettings() return ns.UI:OpenMain("blizzard-ui") end
function Definition:SetUnlocked(value)
    value = value == true
    if value and (Adapter:InCombat() or not self.active) then return false end
    self.unlocked = value
    self:UpdateHover()
    if value then
        self:Paint(true)
        if not self.moveConfig then
            self.moveConfig = {
                id = "TerrainIndicator", label = "区域类型", exactBounds = true,
                createFrame = function(parent)
                    return self:CreateFrame("Button", nil, parent, "BackdropTemplate", HideOverlay, "Terrain movement")
                end,
                canInteract = function() return self.active and self.unlocked and not Adapter:InCombat() end,
                onDragStop = function(_, x, y) return self:SetPosition(x, y) end,
                onSettings = function() return self:OpenSettings() end,
                nudgeConfig = {
                    label = "区域类型",
                    onLock = function() return self:SetUnlocked(false) end,
                    resetPosition = function() return self:ResetPosition() end,
                    getPosition = function() return self:GetPosition() end,
                    setPosition = function(x,y) return self:SetPosition(x,y) end,
                    onSettings = function() return self:OpenSettings() end,
                },
            }
        end
        self.overlay = ns.MoveOverlay:Ensure(self.frame, self.moveConfig)
        if self.overlay then
            self:OwnFrame(self.overlay, HideOverlay, "Terrain movement")
            self.overlay:Show()
        end
    else
        if self.overlay then self:ReleaseFrame(self.overlay) end
        if ns.MoveNudge and ns.MoveNudge.target == self.frame then ns.MoveNudge:Hide() end
        self:ApplyVisibility()
    end
    return true
end
local function percent(value) return tostring(math.floor(value + .5)) .. "%" end
function Definition:BuildSettings(page)
    local row = page:Section("区域类型"):QuadRow()
    local function editable() return not Adapter:InCombat() end
    row:Checkbox("terrainIndicatorEnabled", {
        text = "显示区域类型",
        getValue = function() return self:IsEnabled() end, getEnabled = editable,
        onChange = function(control, value)
            self:SetEnabled(value); control:SetValue(self:IsEnabled(), true); page:Refresh("terrain-indicator")
        end,
    })
    local function slider(id, text, key, min, max, format)
        return {
            kind = "slider", key = id, text = text, fullRow = true,
            min = min, max = max, step = 1, formatValue = format, getEnabled = editable,
            getValue = function() return self.db.profile[key] end,
            onChange = function(control, value)
                local p = self.db.profile
                if not editable() then control:SetValue(p[key], true); return end
                p[key] = bounded(key, value, min, max)
                self:Paint()
            end,
        }
    end
    local labels = ns.FastFocusData.castSoundScopeOptions
    row:Popover("terrainIndicatorDetails", {
        attachTo = "terrainIndicatorEnabled", title = "区域类型",
        tooltip = "调整等级、显示场景、样式和透明度。",
        rows = {
            {
                kind = "checkbox", key = "terrainIndicatorMaxLevelOnly", text = "仅满级显示",
                fullRow = true, getEnabled = editable,
                getValue = function() return self.db.profile.maxLevelOnly end,
                onChange = function(control, value)
                    if not editable() then control:SetValue(self.db.profile.maxLevelOnly, true); return end
                    self.db.profile.maxLevelOnly = value == true
                    self:Refresh()
                end,
            },
            {
                kind = "dropdown", key = "terrainIndicatorScope", text = "显示场景",
                fullRow = true, getEnabled = editable, multiple = true, showSelectedNames = true,
                maxSelectedNames = 1, allText = "全部", tooltip = "野外包含主城，战场包含竞技场。",
                options = { all = "全部", none = labels.none, party = "地下城（五人本）",
                    raid = labels.raid, pvp = labels.pvp },
                order = { "all", unpack(SCENES) },
                getValue = function() return scopeValue(self.db.profile.scope) end,
                onChange = function(control, value)
                    local scope = self.db.profile.scope
                    if editable() then
                        -- The first item is derived, never stored alongside the four scene flags.
                        local toggleAll = value.all ~= scopeValue(scope).all
                        for _, key in ipairs(SCENES) do
                            if toggleAll then scope[key] = value.all == true
                            else scope[key] = value[key] == true end
                        end
                        self:Refresh()
                    end
                    control:SetValue(scopeValue(scope), true)
                end,
            },
            {
                kind = "dropdown", key = "terrainIndicatorMode", text = "显示方式",
                fullRow = true, getEnabled = editable,
                options = { icons = "图标", text = "文字" }, order = { "icons", "text" },
                getValue = function() return self.db.profile.mode end,
                onChange = function(control, value)
                    if not self:SetMode(value) then control:SetValue(self.db.profile.mode, true) end
                end,
            },
            slider("terrainIndicatorIconSize", "图标大小", "iconSize", MIN_SIZE, MAX_ICON),
            slider("terrainIndicatorFontSize", "文字大小", "fontSize", MIN_SIZE, MAX_FONT),
            slider("terrainIndicatorInsideOpacity", "本内透明度", "insideOpacity", 0, 100, percent),
            slider("terrainIndicatorOutsideOpacity", "本外透明度", "outsideOpacity", 0, 100, percent),
        },
    })
end
ns.TerrainIndicator = ns.RegisterModule("TerrainIndicator", Definition)
