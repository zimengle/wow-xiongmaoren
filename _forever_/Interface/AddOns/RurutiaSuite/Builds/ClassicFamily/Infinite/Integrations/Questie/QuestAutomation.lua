local _, ns = ...
if not ns.Build.HasModule("QuestAutomation") then return end

local Integration = { addonName = "Questie", buttonText = "交接", textHitWidth = 32 }
ns.QuestAutomationTrackerIntegration = Integration

Integration.supportsRaidCollapse = ns.Build.GetID() == "classic-infinite"

local function WaitForRegen(module)
    if not module.runtimeActive or module.trackerResumeState == "combat" then return end
    module:RegisterEvent("PLAYER_REGEN_ENABLED", Integration.OnRegen)
    module.trackerResumeState = "combat"
end

function Integration.SyncRaid(module)
    local tracker, saved = module.raidTracker, module.db.char
    if not tracker or not (_G.InCombatLockdown and _G.IsInInstance) then return end
    if _G.IsLoggedIn and not _G.IsLoggedIn() then return end
    local inside, kind = _G.IsInInstance()
    local settings = module.db.profile
    -- Group membership and instance type overlap. Keep one restore decision
    -- until the last enabled condition ends, including across zone changes.
    local matches = (settings.collapseTrackerInRaids and inside and kind == "raid")
        or (settings.collapseTrackerInRaidGroup and _G.IsInRaid and _G.IsInRaid())
    local raid = matches and module.runtimeActive
    if not raid then module.raidHandled = nil end
    module.waitForTracker = nil
    if raid and module.raidHandled then return end
    if not raid and not saved.raidTrackerCollapsed then return end
    if _G.InCombatLockdown() then
        WaitForRegen(module)
        return
    end

    local db = _G.Questie and _G.Questie.db
    local profile, char = db and db.profile, db and db.char
    if not tracker.started or not (profile and profile.trackerEnabled) then
        module.waitForTracker = true
        return
    end
    if not char or type(char.isTrackerExpanded) ~= "boolean" then return end
    -- Leave Questie's own instance transitions alone. If enabled mid-raid,
    -- keep our restore marker until outside, in case Questie never claimed it.
    if inside and (profile.minimizeTrackerInInstances or profile.hideTrackerInInstances) then return end
    if raid then
        -- This guard survives roster/zone updates, but a fresh UI must decide again.
        if char.isTrackerExpanded then
            pcall(tracker.Collapse, tracker)
            if char.isTrackerExpanded ~= false then return end
            saved.raidTrackerCollapsed = true
        end
        module.raidHandled = true
    else
        if not char.isTrackerExpanded then pcall(tracker.Expand, tracker) end
        if char.isTrackerExpanded then saved.raidTrackerCollapsed = nil end
    end
end

local function Resume(module)
    if _G.InCombatLockdown() then
        WaitForRegen(module)
        return
    end
    -- Collapse/Expand can synchronously trigger several Update and visibility hooks.
    module.trackerResumeState = "queued"
    Integration.SyncRaid(module)
    module.trackerResumeState = nil
    if module.trackerRefreshPending then
        module.trackerRefreshPending = nil
        module:Refresh()
    end
end

function Integration.OnRegen(module)
    module:UnregisterEvent("PLAYER_REGEN_ENABLED")
    -- Let Questie's combat-end handler finish first, then read the current zone.
    module.trackerResumeState = "queued"
    module:RequestRefresh("raidTracker", Resume)
end

function Integration:ConfigureRaid(module)
    if not module.raidTracker then return end
    local settings = module.db.profile
    if settings.collapseTrackerInRaidGroup then
        module:RegisterEvent("GROUP_ROSTER_UPDATE", self.SyncRaid)
    else
        module:UnregisterEvent("GROUP_ROSTER_UPDATE")
    end
    -- Even group-only mode must recheck Questie's own instance settings on exit.
    if settings.collapseTrackerInRaids or settings.collapseTrackerInRaidGroup then
        module:RegisterEvent("ZONE_CHANGED_NEW_AREA", self.SyncRaid)
    else
        module:UnregisterEvent("ZONE_CHANGED_NEW_AREA")
    end
    self.SyncRaid(module)
end

function Integration:Unbind(module)
    self.SyncRaid(module)
    module.raidTracker, module.raidHandled = nil, nil
    module.waitForTracker, module.trackerRefreshPending = nil, nil
    module.trackerResumeState = nil
end

local function Refresh(module)
    if not module.runtimeActive then return end
    if module.raidTracker then
        if _G.InCombatLockdown and _G.InCombatLockdown() then
            module.trackerRefreshPending = true
            WaitForRegen(module)
            return
        end
        if module.trackerResumeState then
            module.trackerRefreshPending = true
            return
        end
        if module.waitForTracker and module.raidTracker.started then
            local db = _G.Questie and _G.Questie.db
            if db and db.profile and db.profile.trackerEnabled then
                module.waitForTracker = nil
                module:RequestRefresh("raidTracker", Resume)
            end
        end
    end
    module:Refresh()
end

local function OnTrackerUpdate(module)
    if not module.runtimeActive then return end
    if module.raidHandled and module.db.char.raidTrackerCollapsed then
        local db = _G.Questie and _G.Questie.db
        if db and db.char and db.char.isTrackerExpanded == true then
            -- The player took over. A later collapse belongs to them or Questie.
            module.db.char.raidTrackerCollapsed = nil
        end
    end
    Refresh(module)
end

function Integration:Bind(module)
    local loader = _G.QuestieLoader
    if not (loader and type(loader.ImportModule) == "function") then return end
    local ok, tracker = pcall(loader.ImportModule, loader, "QuestieTracker")
    if not ok or type(tracker) ~= "table" then return end
    -- Initialize yields while building the line pool. A secure hook introduces
    -- a non-yieldable C boundary in WoW Lua 5.1, so never wrap Initialize.
    -- Questie calls Update after initialization and whenever tracking changes.
    if type(tracker.Update) == "function" then
        module:HookSecureFunction(tracker, "Update", OnTrackerUpdate, "QuestAutomation:Questie:Update")
        if self.supportsRaidCollapse and type(tracker.Collapse) == "function"
            and type(tracker.Expand) == "function" then
            -- Discard the old persistent manual override, never the restore marker.
            module.db.char.raidTrackerManual = nil
            module.raidTracker = tracker
            self:ConfigureRaid(module)
        end
    end
end

function Integration:GetHeader(module)
    local base, header = _G.Questie_BaseFrame, _G.Questie_HeaderFrame
    if not (base and header) then return nil end
    for _, frame in ipairs({ base, header }) do
        module:HookFrameScript(frame, "OnShow", Refresh)
        module:HookFrameScript(frame, "OnHide", Refresh)
    end
    local questie = _G.Questie
    local profile = questie and questie.db and questie.db.profile
    if profile and profile.trackerEnabled == false then return nil end
    if base:IsVisible() and header:IsVisible() then return header end
end

function Integration:Place(button, header)
    -- Follow the title/counter width and align with its text, not the zone row.
    local label = header.trackedQuests and header.trackedQuests.label
    button:SetPoint("LEFT", label or header, "RIGHT", 7, 0)
end
