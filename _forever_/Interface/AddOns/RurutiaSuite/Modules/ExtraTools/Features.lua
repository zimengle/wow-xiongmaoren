-- Independent Runtime/Assembly owners; ExtraTools only retains legacy storage.
local _, ns = ...
if not ns.EnhancementMethods then return end
local Methods, Adapter, View = ns.EnhancementMethods, ns.ExtraToolsAdapter, ns.ExtraToolsView
local Providers = ns.ExtraToolsProviderRegistry
local function Combat() return Adapter:IsInCombat() end
local common = {
    "GetProfile", "GetBlizzardUIDB", "GetLFGToolsDB", "GetCelestialBarDB",
    "GetUpdateBlockerDB", "GetFastLootDB", "Notify",
}
local function CopyMethods(definition, names)
    for _, name in ipairs(names) do definition[name] = assert(Methods[name], name) end
end
local function Register(name, names, definition, legacySection)
    definition.defaultEnabled = true
    CopyMethods(definition, common)
    CopyMethods(definition, names)
    function definition:MigrateSwitch()
        local profile = self:GetProfile()
        profile.featureOwnersV1 = profile.featureOwnersV1 or {}
        if profile.featureOwnersV1[name] then return end
        local legacy = profile.enabled ~= false
        if ns.Assembly.IsModuleEnabled then legacy = legacy and ns.Assembly:IsModuleEnabled("ExtraTools") end
        local section = legacySection and profile[legacySection]
        if section and section.enabled == false then legacy = false end
        if ns.Assembly.SyncModuleConfigured then ns.Assembly:SyncModuleConfigured(name, legacy) end
        if section then section.enabled = true end
        profile.featureOwnersV1[name] = true
    end
    function definition:Initialize()
        self.db, self.adapter = ns.ExtraTools.db, Adapter
        self.runtimeActive, self.isUnlocked = false, false
        self._visibility, self._hiddenBigWigsRegions = {}, {}
        self._celestialRetryAttempt, self._minimapVolumeRetryAttempt = 0, 0
        self:MigrateSwitch()
    end
    function definition:SetEnabled(value)
        if Combat() then return false, "combat" end
        return ns.Assembly:SetModuleEnabled(name, value == true)
    end
    function definition:SetBoolean(section, key, value)
        if Combat() then return false, "combat" end
        local profile = self:GetProfile()
        if not profile then return false end
        local target = profile
        if section then
            if type(profile[section]) ~= "table" then profile[section] = {} end
            target = profile[section]
        end
        if Adapter.family == "classic" and Adapter.buildId ~= "classic-infinite" and section == "blizzardUI" and key == "hideMicroMenu" then
            self:GetBlizzardUIDB()
            target.microMenuManualChoice = true
        end
        target[key] = value == true
        return self:Reconfigure()
    end
    function definition:Reconfigure()
        if Combat() then return false, "combat" end
        if not self:IsEnabled() then return true end
        local ok, reason = ns.Runtime:DisableModule(self)
        if not ok then return false, reason end
        return ns.Runtime:EnableModule(self)
    end
    function definition:ProfileChanged()
        self.db = ns.ExtraTools.db
        self:MigrateSwitch()
        if self == ns.BlizzardEnhancements and ns.SyncGuildInviteMenu then ns.SyncGuildInviteMenu(self) end
        if self.OnFastLootProfileChanged then self:OnFastLootProfileChanged() end
    end
    definition.GetDiagnostics = function(self) return ns.Runtime:GetDiagnostics(name) end
    local module = ns.RegisterModule(name, definition)
    ns[name] = module
    return module
end

Register("BlizzardEnhancements", {
    "IsExternalMicroMenuConfiguredHidden", "IsRSMicroMenuEnabled", "IsExternalMicroMenuAutoHidden",
    "ShouldHideBlizzardMicroMenu", "ShouldForceShowBlizzardMicroMenu",
    "ShouldHideBlizzardBackpackButton", "ShouldForceShowBlizzardBackpackButton",
    "GetBackpackTemporaryShown", "SetBackpackTemporaryShown", "IsBlizzardBackpackBarShown",
    "OpenBackpackOptionSettings", "_SetTrackedFrameShown", "_TryVisibilityRestore",
    "RetryVisibilityRestores", "_ReleaseVisibilityState", "_CreateVisibilityState",
    "_ApplyFrameVisibility", "ApplyBlizzardMicroMenuVisibility", "ApplyBlizzardEndCapsVisibility",
    "RefreshPTRFeedbackVisibility", "ApplyBlizzardBackpackButtonVisibility",
    "_RestoreVisibility", "ApplyAddonCompartmentVisibility", "ApplyMinimapEventButtonVisibility", "GetLayoutString",
    "OnImportDialogShown", "ApplyEditModeState",
    "ApplyLootSparkles", "RestoreLootSparkles", "OnLootSparkleCVar",
}, {
    ResetBlizzardDefaults = function(self)
        if Combat() then return false, "combat" end
        -- Only the Forever page exposes this action. Leave CVar restore data,
        -- migration flags and other ExtraTools pages intact.
        local db = self:GetBlizzardUIDB()
        db.guildInviteMenu, db.lootSparkles, db.unlockWindowDrag = true, true, true
        db.merchantExpansion, db.merchantSearch, db.knownRecipeTint = true, true, true
        db.hideBackpackButton, db.hideGryphons, db.hideMinimapEventButton = true, true, true
        if ns.ExtraToolsPTRFeedback and ns.ExtraToolsPTRFeedback.IsAvailable() then db.hidePTRFeedback = true end
        return self:Reconfigure()
    end,
    Apply = function(self, event, addonName)
        if not self.runtimeActive then return false end
        self:ApplyBlizzardMicroMenuVisibility()
        self:ApplyBlizzardBackpackButtonVisibility()
        self:RefreshPTRFeedbackVisibility(event, addonName)
        self:ApplyAddonCompartmentVisibility()
        self:ApplyMinimapEventButtonVisibility()
        self:ApplyEditModeState()
        self:ApplyLootSparkles()
        if ns.SyncGuildInviteMenu then ns.SyncGuildInviteMenu(self) end
        if ns.ExtraToolsBagWindowOption then ns.ExtraToolsBagWindowOption:Ensure(self) end
        if ns.ExtraToolsWindowDrag then ns.ExtraToolsWindowDrag:Sync(self) end
        if ns.ExtraToolsMerchantExpansion then ns.ExtraToolsMerchantExpansion:Sync(self) end
        if ns.ExtraToolsKnownRecipe then ns.ExtraToolsKnownRecipe:Sync(self) end
    end,
    Enable = function(self)
        self.runtimeActive = true
        self:RegisterEvent("ADDON_LOADED", self.Apply)
        self:RegisterEvent("PLAYER_ENTERING_WORLD", self.Apply)
        self:RegisterEvent("PLAYER_REGEN_ENABLED", self.Apply)
        if Adapter.features.lootSparkles and self:GetBlizzardUIDB().lootSparkles then
            self:RegisterEvent("CVAR_UPDATE", self.OnLootSparkleCVar)
        end
        self:Apply()
        if ns.ExtraToolsBagWindowOption then ns.ExtraToolsBagWindowOption:Attach(self) end
    end,
    Disable = function(self)
        self._bagSortPending = nil
        self.runtimeActive = false
        if ns.SyncGuildInviteMenu then ns.SyncGuildInviteMenu(self) end
        if ns.ExtraToolsKnownRecipe then ns.ExtraToolsKnownRecipe:Shutdown() end
        if ns.ExtraToolsWindowDrag then ns.ExtraToolsWindowDrag:Shutdown() end
        if ns.ExtraToolsMerchantExpansion then ns.ExtraToolsMerchantExpansion:Shutdown() end
        self:RestoreLootSparkles()
        if ns.ExtraToolsBagWindowOption then ns.ExtraToolsBagWindowOption:Detach() end
        self:_RestoreVisibility()
        if Adapter.features.editMode then View:HideRetailUI(self) end
        self._importHook, self._ptrFeedbackReporter = nil, nil
    end,
})

local function LoggedIn()
    return type(_G.IsLoggedIn) == "function" and _G.IsLoggedIn()
end

local function ShouldHideMeetingHornFloating(self)
    local mh = ns.MeetingHornIntegration
    return mh and type(mh.SupportsFloatingFrameHide) == "function"
        and mh:SupportsFloatingFrameHide()
        and self:GetProfile().meetingHornHideFloating == true
end

local function NeedsRegenEvent(self)
    local p = self:GetProfile()
    return ns.EllesmereTargetType ~= nil or ns.EllesmereKeyringOption ~= nil
        or (ns.QuestieUpdateBlocker ~= nil and p.questieUpdateBlocker == true)
        or self._meetingHornHidePending == true
end

local function StopMeetingHornWait(self)
    self:CancelRefresh("meetingHornReady")
    self._meetingHornWaiting = nil
    if self._meetingHornOwnLoad then self:UnregisterEvent("ADDON_LOADED") end
    if self._meetingHornOwnWorld then self:UnregisterEvent("PLAYER_ENTERING_WORLD") end
    self._meetingHornOwnLoad, self._meetingHornOwnWorld = nil, nil
end

local function RetryMeetingHorn(self)
    self:ApplyMeetingHornHide("ready")
end

local function WaitForMeetingHorn(self, phase)
    self._meetingHornWaiting = phase
    if phase == "ready" or phase == "ready-world" then
        -- AceAddon can finish initializing later in the same event dispatch.
        self:RequestRefresh("meetingHornReady", RetryMeetingHorn, 0)
    end
    if phase == "login" or phase == "load" then
        if not self._watchAddon then
            self._meetingHornOwnLoad = true
            self:RegisterEvent("ADDON_LOADED", self.Apply)
        end
    elseif self._meetingHornOwnLoad then
        self:UnregisterEvent("ADDON_LOADED")
        self._meetingHornOwnLoad = nil
    end
    if phase == "login" or phase == "ready-world" or phase == "world" then
        if not self._watchWorld then
            self._meetingHornOwnWorld = true
            self:RegisterEvent("PLAYER_ENTERING_WORLD", self.Apply)
        end
    elseif self._meetingHornOwnWorld then
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        self._meetingHornOwnWorld = nil
    end
end

local function ApplyMeetingHornHide(self, event)
    if not (self.runtimeActive and ShouldHideMeetingHornFloating(self)) then
        self._meetingHornHidePending = nil
        return false
    end
    local _, reason = ns.MeetingHornIntegration:HideFloatingFrame()
    local phase = self._meetingHornWaiting
    if reason == "not-ready" and event == "ADDON_LOADED" then
        WaitForMeetingHorn(self, phase == "login" and "ready-world" or "ready")
    elseif reason == "not-ready" and event == "ready" then
        if phase == "ready-world" then WaitForMeetingHorn(self, "world")
        else StopMeetingHornWait(self) end
    elseif reason == "not-ready" and event == "PLAYER_ENTERING_WORLD" then
        if phase == "ready-world" then WaitForMeetingHorn(self, "ready")
        elseif ns.MeetingHornIntegration:CanLoadLater() then WaitForMeetingHorn(self, "load")
        else StopMeetingHornWait(self) end
    elseif reason == "not-ready" then
        WaitForMeetingHorn(self, event or "login")
    elseif phase then
        StopMeetingHornWait(self)
    end
    if reason == "combat" then
        self._meetingHornHidePending = true
        self:RegisterEvent("PLAYER_REGEN_ENABLED", self.PLAYER_REGEN_ENABLED)
        return false
    end
    self._meetingHornHidePending = nil
    return true
end

Register("PluginEnhancements", {
    "GetMeetingStoneShown", "ApplyMeetingStoneChoice", "SetMeetingStoneShown",
    "IsTinyInspectRiskyGroupState", "UpdateTinyInspectYellowSpamFix",
    "ApplyDetailsNumberFix", "RestoreDetailsNumberFix", "SetupDetailsNumberFixHook",
    "HideBWHideDungeonNames", "RestoreBWHideDungeonNames", "CancelMinimapVolumeRetry",
    "ApplyMinimapVolumeState", "IsExternalUpdateText", "ShouldBlockExternalUpdatePopup", "ApplyExternalUpdateBlockers",
}, {
    ApplyMeetingHornHide = ApplyMeetingHornHide,
    GetPendingReloadReason = function()
        if ns.IsEllesmereWowSimsSkinApplied and ns.IsEllesmereWowSimsSkinApplied() then
            return "WowSims 按钮将在重载后恢复。"
        end
    end,
    Apply = function(self, event, addonName)
        if not self.runtimeActive then return false end
        if self._meetingHornWaiting then
            local onlyHorn = (event == "ADDON_LOADED" and self._meetingHornOwnLoad)
                or (event == "PLAYER_ENTERING_WORLD" and self._meetingHornOwnWorld)
            local phase = self._meetingHornWaiting
            if (event == "PLAYER_ENTERING_WORLD" and phase ~= "load" and phase ~= "ready")
                or (event == "ADDON_LOADED" and addonName == "MeetingHorn" and (phase == "login" or phase == "load")) then
                ApplyMeetingHornHide(self, event)
            end
            if onlyHorn then return end
        end
        local p = self:GetProfile()
        if Adapter.family == "retail" then
            if p.tinyInspectYellowSpamFix then self:UpdateTinyInspectYellowSpamFix() end
            if p.detailsNumberFix then self:SetupDetailsNumberFixHook() else self:RestoreDetailsNumberFix() end
            if p.bwHideDungeonNames then self:HideBWHideDungeonNames() else self:RestoreBWHideDungeonNames() end
            if self._meetingStonePending then self:ApplyMeetingStoneChoice() end
        else self:ApplyExternalUpdateBlockers() end
        if ns.QuestieUpdateBlocker then ns.QuestieUpdateBlocker:Sync(self) end
        if ns.CompactBisTooltip and (event ~= "ADDON_LOADED" or addonName == ns.CompactBisTooltip.addonName) then
            ns.CompactBisTooltip:Sync(self)
        end
        if Adapter.features.minimapVolume then self:ApplyMinimapVolumeState() end
        if ns.EllesmereKeyringOption then ns.EllesmereKeyringOption:Sync(self) end
        if ns.EllesmereStatFonts then ns.EllesmereStatFonts:Sync(self) end
        if ns.EllesmereDualSpec and (event ~= "ADDON_LOADED" or addonName == "EllesmereUIDataBars") then
            if event == "PLAYER_ENTERING_WORLD" then ns.EllesmereDualSpec:Invalidate() end
            ns.EllesmereDualSpec:Sync(self)
        end
        if ns.EllesmerePartyPetText then ns.EllesmerePartyPetText:Sync(self) end
        if ns.EllesmereTargetType and (event ~= "ADDON_LOADED" or addonName == "EllesmereUIUnitFrames") then
            ns.EllesmereTargetType:Sync(self)
        end
        if ns.EllesmereTrainAll then ns.EllesmereTrainAll:Sync(self) end
        if ns.EllesmereTimerIntegration then ns.EllesmereTimerIntegration:Apply(self) end
    end,
    PLAYER_LOGOUT = function(self)
        if ns.CompactBisTooltip then ns.CompactBisTooltip:Restore() end
        if ns.EllesmereTimerIntegration then ns.EllesmereTimerIntegration:Detach(self, false) end
    end,
    PLAYER_REGEN_ENABLED = function(self)
        if self._meetingHornHidePending then
            ApplyMeetingHornHide(self)
            if not self._meetingHornHidePending and not NeedsRegenEvent(self) then
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            end
        end
        if ns.EllesmereTargetType then ns.EllesmereTargetType:Sync(self) end
        if ns.EllesmereDualSpec then ns.EllesmereDualSpec:Sync(self) end
        if ns.QuestieUpdateBlocker then ns.QuestieUpdateBlocker:Sync(self) end
        if ns.EllesmereKeyringOption then ns.EllesmereKeyringOption:Sync(self) end
        return self:ApplyMeetingStoneChoice()
    end,
    PLAYER_LOGIN = function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        self._loginApplied = true
        if ns.RegisterEllesmereWowSimsSkin then ns.RegisterEllesmereWowSimsSkin(self) end
        ApplyMeetingHornHide(self)
        if ns.EnableMailLoggerWhisper then
            if self.runtimeActive and self:GetProfile().mailLoggerLoginWhisper then ns.EnableMailLoggerWhisper() end
            return
        end
        if Adapter.family == "retail" then
            self:Schedule(2, function() Adapter:AllowOutOfDateAddons() end, "Plugin enhancements login preference")
        end
    end,
    Enable = function(self)
        self.runtimeActive = true
        local p = self:GetProfile()
        -- WowSimsExporter creates its button during addon initialization, before PLAYER_LOGIN.
        local registerWowSims = ns.RegisterEllesmereWowSimsSkin
        local waitForWowSims = registerWowSims and not registerWowSims(self) and not LoggedIn()
        local waitForMeetingHorn = ShouldHideMeetingHornFloating(self) and not LoggedIn()
        if not self._loginApplied and (waitForWowSims or Adapter.family == "retail" or waitForMeetingHorn or
            (ns.EnableMailLoggerWhisper and p.mailLoggerLoginWhisper and not LoggedIn())) then
            self:RegisterEvent("PLAYER_LOGIN", self.PLAYER_LOGIN)
        end
        if ns.EllesmereTrainAll then
            self:RegisterEvent("TRAINER_SHOW", function(owner) ns.EllesmereTrainAll:Sync(owner) end)
        end
        local compactBis = ns.CompactBisTooltip and p.compactBisTooltip
        if compactBis or (ns.EllesmereTimerIntegration and p.ellesmereTimerCompact ~= false) then
            self:RegisterEvent("PLAYER_LOGOUT", self.PLAYER_LOGOUT)
        end
        local wanted = Adapter.family == "retail" and
            (p.tinyInspectYellowSpamFix or p.detailsNumberFix or p.bwHideDungeonNames or p.ellesmereMinimapVolume or p.ellesmereTimerCompact)
            or Adapter.family ~= "retail" and self:GetUpdateBlockerDB().enabled
            or compactBis or (ns.QuestieUpdateBlocker and p.questieUpdateBlocker)
            or Adapter.features.minimapVolume and p.ellesmereMinimapVolume
        if ns.EllesmereTargetType or ns.EllesmereDualSpec or ns.EllesmereKeyringOption or (ns.QuestieUpdateBlocker and p.questieUpdateBlocker) then
            self:RegisterEvent("PLAYER_REGEN_ENABLED", self.PLAYER_REGEN_ENABLED)
        end
        self._watchAddon = wanted or ns.EllesmereKeyringOption or ns.EllesmerePartyPetText or ns.EllesmereTargetType or ns.EllesmereDualSpec
        self._watchWorld = self._watchAddon or (ns.EllesmereStatFonts and p.ellesmereStatFont ~= "follow")
        if self._watchAddon then self:RegisterEvent("ADDON_LOADED", self.Apply) end
        if self._watchWorld then self:RegisterEvent("PLAYER_ENTERING_WORLD", self.Apply) end
        if Adapter.features.tinyInspect and p.tinyInspectYellowSpamFix then
            self:RegisterEvent("GROUP_ROSTER_UPDATE", self.UpdateTinyInspectYellowSpamFix)
        end
        self:Apply()
        -- Reconfiguration rebuilds Runtime subscriptions. Resume only an
        -- unfinished login action, never hide a bar the user reopened.
        local resume = self._meetingHornResume
        self._meetingHornResume = nil
        if resume and ShouldHideMeetingHornFloating(self) then
            ApplyMeetingHornHide(self, type(resume) == "string" and resume or nil)
        end
    end,
    Disable = function(self)
        if ns.CompactBisTooltip then ns.CompactBisTooltip:Restore() end
        self._meetingHornResume = self._meetingHornWaiting or self._meetingHornHidePending
        self.runtimeActive, self._meetingStonePending, self._bagSortPending, self._meetingHornHidePending = false, nil, nil, nil
        self._meetingHornWaiting, self._meetingHornOwnLoad, self._meetingHornOwnWorld = nil, nil, nil
        self._watchAddon, self._watchWorld = nil, nil
        self:CancelMinimapVolumeRetry()
        if ns.EllesmereStatFonts then ns.EllesmereStatFonts:Detach(self) end
        if ns.EllesmereDualSpec then ns.EllesmereDualSpec:Detach() end
        if ns.EllesmerePartyPetText then ns.EllesmerePartyPetText:Detach(self) end
        if ns.EllesmereTargetType then ns.EllesmereTargetType:Detach(self) end
        if ns.EllesmereTrainAll then ns.EllesmereTrainAll:Detach(self) end
        if ns.EllesmereTimerIntegration then ns.EllesmereTimerIntegration:Detach(self) end
        if Adapter.features.minimapVolume then Adapter:DeactivateMinimapVolume(self) end
        self:RestoreDetailsNumberFix()
        self:RestoreBWHideDungeonNames()
        Providers:RestoreUpdateBlockers(self)
        if ns.QuestieUpdateBlocker then ns.QuestieUpdateBlocker:Detach() end
        self._detailsHook, self._bigWigsHook = nil, nil
    end,
})

local OWN_ENCHANT_POPUP = "REPLACE_ENCHANT"

local function ConfirmOwnEnchant(self, which)
    if which ~= OWN_ENCHANT_POPUP or self:GetProfile().autoConfirmOwnEnchant ~= true then return end

    for index = 1, 4 do
        local popup = _G["StaticPopup" .. index]
        if popup and popup.which == OWN_ENCHANT_POPUP and popup:IsVisible() then
            local dialog = _G.StaticPopupDialogs and _G.StaticPopupDialogs[OWN_ENCHANT_POPUP]
            local accept = dialog and dialog.OnAccept
            local confirmed
            if type(accept) == "function" then
                -- Mirror the native accept callback. A truthy result keeps the popup open.
                local ok, keepOpen = pcall(accept, popup, popup.data, popup.data2)
                confirmed = ok and not keepOpen
            elseif accept == nil and _G.C_Item and type(_G.C_Item.ReplaceEnchant) == "function" then
                local ok, result = pcall(_G.C_Item.ReplaceEnchant)
                confirmed = ok and result ~= false
            end
            if confirmed and popup.which == OWN_ENCHANT_POPUP and popup:IsVisible() then
                popup:Hide()
            end
            return
        end
    end
end

Register("LootTools", {
    "IsFastLootAvailable", "GetFastLootStatus", "OnFastLootProfileChanged", "ResetFastLootDefaults",
    "CanControlSystemAutoLoot", "GetSystemAutoLoot", "SetSystemAutoLoot",
    "GetAutoLootSources", "GetBypassingAutoLootSources", "GetActiveExternalAutoLootSources",
    "EnforceFastLootTakeover", "DisableBypassingAutoLootSources",
    "GetAutoLootTooltip", "GetAutoLootConflictText",
    "GetAutoRepairOwner", "CancelAutoRepairWatch", "OnRepairErrorMessage", "OnRepairPlayerMoney",
    "OnMerchantJunkSaleFinished", "StartAutoRepair",
    "SetUIErrorMessageWatch", "SyncUIErrorMessageWatch", "OnSharedUIErrorMessage",
    "MERCHANT_SHOW", "MERCHANT_CLOSED", "LOOT_READY", "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_CLOSED",
}, {
    Apply = function(self, event, addonName)
        if not self.runtimeActive then return false end
        if event == "ADDON_LOADED" and type(addonName) == "string"
            and not Providers:ShouldRefreshForAddon(addonName) then
            return false
        end
        local service = ns.ExtraToolsFastLoot
        if service then service:Sync() end
        local active = service and service:ShouldHandleLoot()
        for _, lootEvent in ipairs({"LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED"}) do
            if active then self:RegisterEvent(lootEvent, self[lootEvent]) else self:UnregisterEvent(lootEvent) end
        end
        if active then
            self:EnforceFastLootTakeover()
            if type(_G.IsLoggedIn) == "function" and not _G.IsLoggedIn() then
                self:RegisterEvent("PLAYER_LOGIN", self.PLAYER_LOGIN)
            else
                self:UnregisterEvent("PLAYER_LOGIN")
            end
        else
            self:UnregisterEvent("PLAYER_LOGIN")
        end
    end,
    PLAYER_LOGIN = function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        if not self.runtimeActive then return false end
        return self:EnforceFastLootTakeover()
    end,
    SyncFastLoot = function(self) return self:Reconfigure() end,
    Enable = function(self)
        self.runtimeActive = true
        local p = self:GetProfile()
        if Adapter.buildId == "classic-infinite" and p.autoConfirmOwnEnchant == true
            and type(_G.StaticPopup_Show) == "function" then
            self:HookSecureFunction("StaticPopup_Show", ConfirmOwnEnchant)
        end
        local wantSell = p.autoSellJunk and Adapter:CanSellJunk()
        local wantRepair = p.autoRepair and type(Adapter.CanAutoRepair) == "function" and Adapter:CanAutoRepair()
        if wantSell or wantRepair then
            self:RegisterEvent("MERCHANT_SHOW", self.MERCHANT_SHOW)
            if wantRepair or (wantSell and Adapter.buildId == "classic-infinite") then
                self:RegisterEvent("MERCHANT_CLOSED", self.MERCHANT_CLOSED)
            end
        end
        local service = ns.ExtraToolsFastLoot
        if service then service:Bind(self) end
        if Adapter.features.fastLoot and p.fastLoot then self:RegisterEvent("ADDON_LOADED", self.Apply) end
        self:Apply()
    end,
    Disable = function(self)
        self.runtimeActive = false
        self:MERCHANT_CLOSED()
        if ns.ExtraToolsFastLoot then ns.ExtraToolsFastLoot:Detach() end
        self._uiErrorWatchers = nil
    end,
})

Register("LFGTools", {
    "IsLFGToolsEnabled", "GetActiveLFGToolsPosition", "SetActiveLFGToolsPosition",
    "UpdateLFGTools", "QueueUpdateLFGTools", "ResetLFGToolsDefaults", "ResetLFGToolsPosition", "SetLFGToolsPreview",
}, {
    Apply = function(self) return self:UpdateLFGTools() end,
    RunLFGAction = function(self, action)
        if not self.runtimeActive or not self:IsLFGToolsEnabled() then return false end
        return Methods.RunLFGAction(self, action)
    end,
    Enable = function(self)
        if not Adapter.features.lfgTools then return end
        self.runtimeActive = true
        for _, event in ipairs({"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE", "LFG_UPDATE", "ADDON_LOADED"}) do
            self:RegisterEvent(event, self.QueueUpdateLFGTools)
        end
        self:UpdateLFGTools()
    end,
    Disable = function(self)
        self.runtimeActive, self.isUnlocked, self.lfgToolsPreviewMode = false, false, false
        self.lfgButtonsOwned = false
        View:ReleaseLFGOwnership(self)
    end,
    SetUnlocked = function(self, value)
        if not self.runtimeActive then return not value and not self.isUnlocked end
        if Combat() then return false end
        self.isUnlocked = value == true
        -- UpdateLFGTools reports visibility, not whether the move state changed.
        self:UpdateLFGTools()
        return true
    end,
}, "lfgTools")

local function OnCelestialFontChanged(owner, _, role)
    if role == "celestialBar" and owner.runtimeActive then View:ApplyCelestialFont(owner) end
end

Register("CelestialBar", {
    "IsCelestialBarSupported", "IsCelestialBarEnabled", "ShouldOwnNativeAltPowerBar", "RefreshCelestialBar",
    "QueueApplyCelestialBarPosition", "CancelCelestialRetries", "ScheduleCelestialRetry",
    "ResetCelestialBarDefaults", "ResetCelestialBarPosition", "SetCelestialBarPreview",
}, {
    Apply = function(self) return self:RefreshCelestialBar() end,
    OnPower = function(self, event, unit, powerType)
        if unit ~= "player" then return end
        if (event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER") and powerType ~= "ALTERNATE" then return end
        self:QueueApplyCelestialBarPosition()
    end,
    Enable = function(self)
        if not Adapter.features.celestialBar or not Adapter:IsCelestialSupported() then return end
        self.runtimeActive = true
        if ns.Font and type(ns.Font.Subscribe) == "function" then
            self.fontSubscription = ns.Font
            ns.Font:Subscribe(self, OnCelestialFontChanged)
        end
        for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UPDATE_EXTRA_ACTIONBAR"}) do
            self:RegisterEvent(event, event:match("^UNIT_") and self.OnPower or self.QueueApplyCelestialBarPosition)
        end
        self:RefreshCelestialBar()
    end,
    Disable = function(self)
        self.runtimeActive, self.isUnlocked, self.celestialPreviewMode = false, false, false
        if not Adapter.features.celestialBar then return end
        if self.fontSubscription then self.fontSubscription:Unsubscribe(self) end
        self.fontSubscription = nil
        self:CancelCelestialRetries()
        self._celestialApplyHandle = nil
        View:HideCelestial(self)
        View:RestoreNativeAltPower(self)
    end,
    SetUnlocked = function(self, value)
        if not self.runtimeActive then return not value and not self.isUnlocked end
        if Combat() then return false end
        self.isUnlocked = value == true
        self:RefreshCelestialBar()
        if self.isUnlocked then
            local profile = self:GetCelestialBarDB()
            View:EnsureCelestialMover(self, profile):Show()
            View:PositionCelestialBar(self, profile)
        elseif self.celestialMover then
            if self.celestialMoveOverlay then self.celestialMoveOverlay:Hide() end
            self.celestialMover:Hide()
            View:PositionCelestialBar(self, self:GetCelestialBarDB())
        end
        return true
    end,
}, "celestialBar")
