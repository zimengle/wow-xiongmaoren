local _, ns = ...
local cards, view = ns.PlayerStatsAdapter, ns.PlayerStatsView
if not cards then return end

local defaults = { fontSize = 16, valueScale = 100, firstRowBoost = 0, spacing = 3, columnGap = 8, digits = 1,
    outline = "OUTLINE", layoutDirection = "label-left", labelAlign = "LEFT", shortLabels = true,
    labelMode = "white", valueMode = "white", followValue = false, customColor = { 1, 1, 1 },
    rowModes = { ilvl = "class" }, rowColors = {}, presetOrders = {},
    combatAlpha = 100, oocAlpha = 100, anchorTarget = "screen",
    point = "BOTTOMLEFT", relativePoint = "BOTTOMLEFT", x = 395, y = 20 }
for field, value in pairs(cards.defaultProfile or {}) do defaults[field] = value end
-- Keep saved horizontal offsets even when they match one of the UI defaults.
if cards.GetDefaultX then defaults.x = nil end
local stylePresets = {
    retail = {
        fontSize = 16, valueScale = 100, firstRowBoost = 0, spacing = 3, columnGap = 8, digits = 1,
        outline = "OUTLINE", layoutDirection = "label-left", labelAlign = "LEFT", shortLabels = true,
        labelMode = "white", valueMode = "white", followValue = false,
        rowModes = { ilvl = "class" }, combatAlpha = 100, oocAlpha = 100,
    },
    classicWA = {
        fontSize = 18, valueScale = 100, firstRowBoost = 20, spacing = 3, columnGap = 3, digits = 2,
        outline = "OUTLINE", layoutDirection = "value-left", labelAlign = "LEFT", shortLabels = true,
        labelMode = "white", valueMode = "classic", followValue = false,
        rowModes = { ilvl = "global" }, combatAlpha = 100, oocAlpha = 70,
    },
}
local Definition = { defaultEnabled = cards.defaultEnabled, defaults = { profile = defaults, char = {} } }

function Definition:Initialize()
    ns.PlayerStatsSettings:Register(self)
end

function Definition:ManualPreset()
    local key = self.db.char.role
    if cards.presets[key] then return key end
    if cards.ResolveLegacyPreset then return cards:ResolveLegacyPreset(key) end
end

function Definition:Preset()
    return self:ManualPreset() or self.autoPreset or cards:DefaultPreset()
end

function Definition:IsAutoPreset()
    return cards.DetectPreset ~= nil and not self:ManualPreset()
end

function Definition:RefreshStats()
    if self.presetDirty then
        self.presetDirty = nil
        if self:IsAutoPreset() then
            local previous = self:Preset()
            self.autoPreset = cards:DetectPreset() or self.autoPreset
            if self:Preset() ~= previous then
                self:Rebuild()
                local system = ns.UI and ns.UI:GetSystem()
                if system and system.pages then system.pages:Refresh("player-stats", "preset") end
                return
            end
        end
    end
    self:RefreshValues()
end

function Definition:Rows()
    if self.visible then return self.visible end
    local role = self:Preset()
    local orders = self.db.profile.presetOrders
    local saved = orders and orders[role]
    if saved == nil and orders and cards.ResolveLegacyPreset
        and self.db.char.role ~= role and self:ManualPreset() == role then
        saved = orders[self.db.char.role]
    end
    local source = type(saved) == "table" and saved or cards.presets[role]
    local rows, seen = {}, {}
    if type(source) == "table" then
        for _, id in ipairs(source) do
            if cards.byID[id] and not seen[id] then
                rows[#rows + 1], seen[id] = id, true
            end
        end
    end
    self.visible = rows
    return rows
end

function Definition:RefreshValues()
    local captionWidthChanged
    self.statSources.compared = false
    for index, id in ipairs(self.visible) do
        local pair, card = self.pool[index], cards.byID[id]
        local labelKey = view.Render(pair.value, card, self.db.profile.digits, self.statSources)
        if card.dynamicLabels and view.UpdateLabel(self, pair, card, labelKey) then captionWidthChanged = true end
    end
    if captionWidthChanged then view.RefreshLabelWidth(self) end
end

function Definition:ApplyAlpha(inCombat)
    if not self.frame or not self.frame.SetAlpha then return end
    if self.previewMode or self.isUnlocked then
        self.frame:SetAlpha(1)
        return
    end
    local p = self.db.profile
    if inCombat == nil then inCombat = InCombatLockdown() == true end
    local pct = inCombat and (tonumber(p.combatAlpha) or 100) or (tonumber(p.oocAlpha) or 100)
    if pct < 10 then pct = 10 elseif pct > 100 then pct = 100 end
    self.frame:SetAlpha(pct / 100)
end

local function InvalidateTalentStats(module)
    return cards.InvalidateTalentStats and cards:InvalidateTalentStats(module)
end

local function RecheckPreset(module)
    if not module.active then return end
    local refreshStats = InvalidateTalentStats(module)
    if module:IsAutoPreset() then module.presetDirty = true end
    if module.presetDirty or refreshStats then
        module:RequestRefresh("values", module.RefreshStats)
    end
end

local function RecheckAnchor(module)
    if module.active and #module:Rows() > 0 then view.Position(module) end
end

function Definition:OnStatsEvent(event, unit)
    if event == "PLAYER_SPECIALIZATION_CHANGED" and not cards.Secret(unit) and unit ~= nil and unit ~= "player" then return end
    if event == "PLAYER_ENTERING_WORLD" or event == "ACTIVE_TALENT_GROUP_CHANGED"
        or event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" then
        self.statSources = {}
    end
    if event == "PLAYER_ENTERING_WORLD" and #self:Rows() > 0
        and (cards.GetDefaultX or self:AnchorTarget() ~= "screen") then
        if view.Position(self) then
            self:CancelRefresh("anchorRecheck")
        else
            self:RequestRefresh("anchorRecheck", RecheckAnchor, 0.5)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        self:SetPreview(false)
        self:SetUnlocked(false)
        self:ApplyAlpha(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:ApplyAlpha(false)
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" and not cards.presetEvents then
        view.Layout(self)
    end
    local detect = cards.presetEvents and cards.presetEvents[event] and self:IsAutoPreset()
    if detect then self.presetDirty = true end
    self:RequestRefresh("values", self.RefreshStats)
    if cards.presetRecheckEvents and cards.presetRecheckEvents[event] and (InvalidateTalentStats(self) or detect) then
        self:RequestRefresh("presetRecheck", RecheckPreset, cards.presetRecheckDelay)
    end
end

function Definition:Rebuild()
    self.visible = nil
    if not self.active then return end
    if not self.presetDirty then self:CancelRefresh("values") end
    local events = {}
    local rows = self:Rows()
    if #rows > 0 then
        events.PLAYER_ENTERING_WORLD = true
        events.PLAYER_REGEN_ENABLED = true
        for _, id in ipairs(rows) do
            for _, event in ipairs(cards.byID[id].events) do events[event] = true end
        end
    else
        self:CancelRefresh("anchorRecheck")
        self:SetPreview(false)
        self:SetUnlocked(false)
    end
    if self:IsAutoPreset() then
        for event in pairs(cards.presetEvents) do events[event] = true end
    end
    local previous = self.statEvents or {}
    local hasExp = self:RowIndex("exp") ~= nil
    if previous.PLAYER_REGEN_DISABLED and not events.PLAYER_REGEN_DISABLED then
        local dualWield = hasExp and self.statSources and self.statSources.dualWield or nil
        self.statSources = {}
        if dualWield ~= nil then self.statSources.dualWield = dualWield end
    elseif not hasExp and self.statSources then
        self.statSources.dualWield = nil
    end
    local activeEvents = {}
    for event in pairs(previous) do
        if not events[event] then
            self:UnregisterEvent(event)
        else
            activeEvents[event] = true
        end
    end
    self.statEvents = activeEvents
    local isValidEvent = C_EventUtils and C_EventUtils.IsEventValid
    for event in pairs(events) do
        if not activeEvents[event] and (not isValidEvent or isValidEvent(event)) then
            if event:sub(1, 5) == "UNIT_" or (event == "PLAYER_SPECIALIZATION_CHANGED" and not cards.presetEvents) then
                self:RegisterUnitEvent(event, self.OnStatsEvent, "player")
            else
                self:RegisterEvent(event, self.OnStatsEvent)
            end
            activeEvents[event] = true
        end
    end
    -- Re-enable a hidden talent-dependent row after its events were absent.
    InvalidateTalentStats(self)
    self:SyncCombatLock()
    view.Layout(self)
    self:ApplyAlpha()
    self:RefreshValues()
end

function Definition:ApplyStylePreset(key)
    local preset = stylePresets[key]
    if not preset then return false end
    local profile = self.db.profile
    for field, value in pairs(preset) do
        if type(value) == "table" then
            local copy = {}
            for k, v in pairs(value) do copy[k] = v end
            profile[field] = copy
        else
            profile[field] = value
        end
    end
    self:ApplyAppearance()
    return true
end

function Definition:ChoosePreset(key)
    if key == "auto" and cards.DetectPreset then
        self.db.char.role = nil
        self.autoPreset = cards:DetectPreset() or self.autoPreset
    elseif cards.presets[key] then
        self.db.char.role = key
    else
        return
    end
    self:CancelRefresh("presetRecheck")
    self.presetDirty = nil
    self:Rebuild()
end

function Definition:RowIndex(key)
    for index, id in ipairs(self:Rows()) do
        if id == key then return index end
    end
end

function Definition:SetRow(key, enabled)
    if not cards.byID[key] then return end
    local rows, index = self:Rows(), self:RowIndex(key)
    if enabled and not index then rows[#rows + 1] = key
    elseif not enabled and index then table.remove(rows, index)
    else return end
    local orders = self.db.profile.presetOrders
    if type(orders) ~= "table" then
        orders = {}
        self.db.profile.presetOrders = orders
    end
    orders[self:Preset()] = rows
    self:Rebuild()
end

function Definition:MoveRow(key, offset)
    local rows, index = self:Rows(), self:RowIndex(key)
    if not index or not rows[index + offset] then return end
    rows[index], rows[index + offset] = rows[index + offset], key
    local orders = self.db.profile.presetOrders
    if type(orders) ~= "table" then
        orders = {}
        self.db.profile.presetOrders = orders
    end
    orders[self:Preset()] = rows
    self:Rebuild()
end

function Definition:ApplyAppearance()
    if self.active then
        self:SyncCombatLock()
        view.Layout(self)
        self:ApplyAlpha()
        self:RefreshValues()
    end
end

local function FontChanged(module, _, role)
    if role == "interface" then module:ApplyAppearance() end
end

function Definition:Enable()
    self.active = true
    self.statSources = {}
    if self:IsAutoPreset() then self.autoPreset = cards:DetectPreset() end
    view.Acquire(self)
    self:Rebuild()
    ns.Font:Subscribe(self, FontChanged)
end

function Definition:Disable()
    ns.Font:Unsubscribe(self)
    self.active, self.statEvents = false, nil
    self.statSources = nil
    self.autoPreset, self.presetDirty = nil, nil
    self.isUnlocked = false
    self:SetPreview(false)
    self:UnregisterAllEvents()
    self:CancelRefresh("values")
    self:CancelRefresh("presetRecheck")
    view.Unlock(self, false)
    self:CancelRefresh("anchorRecheck")
    self.position = nil
    if self.frame then self.frame:Hide() end
end

function Definition:ProfileChanged()
    self:CancelRefresh("anchorRecheck")
    self:Rebuild()
end

-- Aggregate rows also switch from comparing sources to reading their locked source.
function Definition:SyncCombatLock()
    if not self.active or (self.statEvents and self.statEvents.PLAYER_REGEN_DISABLED) then return end
    local p = self.db.profile
    local splitAlpha = #self:Rows() > 0 and (tonumber(p.combatAlpha) or 100) ~= (tonumber(p.oocAlpha) or 100)
    if self.previewMode or self.isUnlocked or splitAlpha then
        self:RegisterEvent("PLAYER_REGEN_DISABLED", self.OnStatsEvent)
    else
        self:UnregisterEvent("PLAYER_REGEN_DISABLED")
    end
end

function Definition:SetPreview(value)
    if value and (not self:IsEnabled() or InCombatLockdown() or #self:Rows() == 0) then return false end
    if self.previewMode == value or (not value and not self.previewMode) then return true end
    self.previewMode = value
    local overlay = ns.MoveOverlay
    local function SetStrata(frame, strata)
        if overlay and overlay.SetTargetStrata then overlay:SetTargetStrata(frame, strata)
        else frame:SetFrameStrata(strata) end
    end
    if value then
        self.savedStrata = overlay and overlay.GetTargetStrata and overlay:GetTargetStrata(self.frame)
            or self.frame:GetFrameStrata()
        self.savedLevel = self.frame:GetFrameLevel()
        self.frame:SetFrameLevel(200)
        SetStrata(self.frame, "FULLSCREEN_DIALOG")
    else
        if self.savedLevel then self.frame:SetFrameLevel(self.savedLevel) end
        if self.savedStrata then SetStrata(self.frame, self.savedStrata) end
        self.savedStrata, self.savedLevel = nil, nil
    end
    self:SyncCombatLock()
    self:ApplyAlpha()
    return true
end

function Definition:SetUnlocked(value)
    if value and (not self:IsEnabled() or InCombatLockdown() or #self:Rows() == 0) then return false end
    if self.isUnlocked == value or (not value and not self.isUnlocked) then return true end
    if not view.Unlock(self, value) then return false end
    self.isUnlocked = value
    self:SyncCombatLock()
    self:ApplyAlpha()
    return true
end

function Definition:SetAnchor(field, value)
    if field ~= "point" and field ~= "relativePoint" then return end
    self.db.profile[field] = view.AnchorNames[value] and value or defaults[field]
    view.Position(self, view.SaveOffsets(self, field))
end

function Definition:AnchorTarget()
    local key = self.db.profile.anchorTarget
    return ns.PlayerStatsAnchorGlobals[key] and key or defaults.anchorTarget
end

function Definition:GetDefaultX()
    return cards.GetDefaultX and cards:GetDefaultX() or defaults.x
end

function Definition:SetAnchorTarget(key)
    local previous = self:AnchorTarget()
    if not ns.PlayerStatsAnchorGlobals[key] or previous == key then return end
    if key == "screen" then return self:ResetPosition() end
    self:CancelRefresh("anchorRecheck")
    local profile = self.db.profile
    profile.anchorTarget = key
    if previous == "screen" then
        profile.point, profile.relativePoint = "TOPRIGHT", "TOPLEFT"
        profile.x, profile.y = -8, 0
    end
    view.Position(self)
end

function Definition:ResetPosition()
    self:CancelRefresh("anchorRecheck")
    self.db.profile.anchorTarget = defaults.anchorTarget
    self.db.profile.point, self.db.profile.relativePoint = defaults.point, defaults.relativePoint
    self.db.profile.x, self.db.profile.y = defaults.x, defaults.y
    view.Position(self)
end

function Definition:ResetDefaults()
    if InCombatLockdown() then return false end
    self.db:ResetProfile()
    if cards.DetectPreset then
        self:ChoosePreset("auto")
        return true
    end
    self.db.char.role = nil
    self:Rebuild()
    return true
end

ns.PlayerStats = ns.RegisterModule("PlayerStats", Definition)
ns:RegisterMoveProvider({
    name = "PlayerStats", reset = "ResetPosition",
    isMovable = function(module) return module and module:IsEnabled() and #module:Rows() > 0 end,
})
