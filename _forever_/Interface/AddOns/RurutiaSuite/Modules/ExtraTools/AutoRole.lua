local _, ns = ...
local Adapter = ns.InfiniteAutoRoleAdapter
if not Adapter then return end

local talentRole = ns.InfiniteTalentRole
local EXTERNAL_SYNC_WINDOW = 1.0
local Definition = {}

function Definition:CancelEvaluation()
    self:CancelRefresh("role")
    self:CancelRefresh("roleRecheck")
    self.deferredWrite = nil
end

function Definition:ClearExternalSync()
    self.externalDeferred = nil
    self.selectedRole, self.selectedAt = nil, nil
    self.externalSyncAt, self.manualBeforeSync, self.externalSyncUsed = nil, nil, nil
    self.recentOverrideRole, self.recentOverrideAt, self.recentOverrideHadManual = nil, nil, nil
end

function Definition:LeaveGroup()
    self.grouped, self.observedRole, self.expectedRole = nil, nil, nil
    self:ClearExternalSync()
    self:CancelEvaluation()
end

function Definition:IsExternalAutoConflict(role, desired)
    if not role or role == "NONE" or not Adapter.ConflictingExternalRole then return false end
    local target = desired
    if not target then target = Adapter.DesiredRole() end
    if not target or role == target then return false end
    return Adapter.ConflictingExternalRole(target) == role
end

function Definition:NoteExternalSync()
    -- A sync blocked by combat is the only reason the external tool listens
    -- for combat end. Never create a fresh grace period on ordinary pulls.
    if Adapter.Locked() then
        if not self.manualOverride and Adapter.ExternalWritePending() then
            self.externalDeferred = true
        end
        return false
    end
    local now = Adapter.Now and Adapter.Now() or 0
    if self.manualOverride and not self.recentOverrideHadManual
        and self.recentOverrideRole and self.recentOverrideAt ~= nil
        and (now - self.recentOverrideAt) >= 0
        and (now - self.recentOverrideAt) <= EXTERNAL_SYNC_WINDOW
        and self:IsExternalAutoConflict(self.recentOverrideRole) then
        self.manualOverride = nil
        self.recentOverrideRole, self.recentOverrideAt, self.recentOverrideHadManual = nil, nil, nil
        self.externalSyncAt = now
        self.manualBeforeSync = false
        self.externalSyncUsed = true
        self:QueueEvaluation()
        return true
    end
    self.externalSyncAt = now
    self.manualBeforeSync = self.manualOverride == true
    self.externalSyncUsed = nil
    return false
end

local function ConfirmSelection(self, current)
    if self.selectedRole ~= current or Adapter.Now() - self.selectedAt > EXTERNAL_SYNC_WINDOW then return end
    self:CancelEvaluation()
    self:ClearExternalSync()
    -- The selection applies to the talents in effect now. An earlier spec
    -- change must not be rediscovered on the next delayed notification.
    local _, fingerprint = Adapter.DesiredRole()
    self.fingerprint = fingerprint
    self.manualOverride, self.observedRole = true, current
    self.expectedRole, self.deferredWrite = nil, nil
    return true
end

local function OnRoleRequest(self, unit, role)
    if not self.grouped or self.writingRole or talentRole.IsSecret(unit) or unit ~= "player"
        or talentRole.IsSecret(role) or type(role) ~= "string" then return end
    self:CancelEvaluation()
    self.selectedRole, self.selectedAt = role, Adapter.Now()
    ConfirmSelection(self, Adapter.CurrentRole())
end

local function WatchRoleRequests(self)
    -- BigWigs captures UnitSetRole locally when it loads. Only attach after
    -- that capture, so a later direct call has priority over its delayed echo.
    if not self.roleHook and Adapter.ExternalLoaded() and UnitSetRole and ns.Runtime:CanHookSecureFunction() then
        self.roleHook = self:HookSecureFunction("UnitSetRole", OnRoleRequest)
    end
end

function Definition:ObserveRole(desired, fromEvent, fingerprint)
    local current = Adapter.CurrentRole()
    if not current then return end
    if ConfirmSelection(self, current) then return current end
    if current == self.expectedRole then
        self.expectedRole = nil
        self.recentOverrideRole, self.recentOverrideAt, self.recentOverrideHadManual = nil, nil, nil
    elseif self.observedRole and current ~= self.observedRole then
        self.expectedRole = nil
        local now = Adapter.Now and Adapter.Now() or 0
        local inSyncWindow = self.externalSyncAt ~= nil
            and (now - self.externalSyncAt) >= 0
            and (now - self.externalSyncAt) <= EXTERNAL_SYNC_WINDOW
            and not self.manualBeforeSync
            and not self.externalSyncUsed
        if inSyncWindow and self:IsExternalAutoConflict(current, desired) then
            self.externalSyncUsed = true
            self.observedRole = current
            if fromEvent then self:QueueEvaluation() end
            return current
        end
        -- A role event can be the only evidence of a manual selection (no
        -- external tool, or a caller using a cached API). Bind it to the
        -- current spec before a pending recheck compares against the old one.
        if not fingerprint then
            local _, currentFingerprint = Adapter.DesiredRole()
            fingerprint = currentFingerprint
        end
        self.fingerprint = fingerprint
        local hadManual = self.manualOverride == true
        self.manualOverride = true
        self.deferredWrite = nil
        self.recentOverrideRole = current
        self.recentOverrideAt = now
        self.recentOverrideHadManual = hadManual
    end
    self.observedRole = current
    return current
end

function Definition:Evaluate(isRecheck)
    self.deferredWrite = nil
    if Adapter.Grouped() ~= true or Adapter.StandaloneOwnsRole() then return end
    local role, fingerprint = Adapter.DesiredRole()
    local current = self:ObserveRole(role, false, fingerprint)
    if self.selectedRole then
        if Adapter.Now() - self.selectedAt <= EXTERNAL_SYNC_WINDOW then return end
        self.selectedRole, self.selectedAt = nil, nil
    end
    if fingerprint then
        local changed, observed = talentRole.CompareFingerprints(self.fingerprint, fingerprint)
        -- A spec event can report transitional points. Preserve a manual choice
        -- until the delayed read confirms the change.
        if changed and isRecheck then self.manualOverride = nil end
        if not self.manualOverride or not changed then self.fingerprint = observed end
    end
    -- A matching read (or our own successful write) can precede the server's
    -- acknowledgement of BigWigs' write. ObserveRole consumes one conflict
    -- or lets the original window expire without extending it.
    if self.manualOverride or not role or role == current or role == self.expectedRole then return end
    if Adapter.Locked() then
        self.deferredWrite = true
        return
    end
    if not current then return end

    -- Mark the expected value before calling the API, which can dispatch role
    -- events synchronously. Later payloads are compared using the live player role.
    self.expectedRole = role
    self.writingRole = true
    local written = Adapter.WriteRole(role)
    self.writingRole = nil
    if written then
        if Adapter.CurrentRole() == role then
            self.observedRole, self.expectedRole = role, nil
        end
    else
        self.expectedRole = nil
    end
end

function Definition:RefreshRole()
    self:Evaluate(false)
end

function Definition:RecheckRole()
    -- A successful asynchronous write gets until the recheck to be observed.
    self:ObserveRole(nil, false)
    self.expectedRole = nil
    self:Evaluate(true)
end

function Definition:QueueEvaluation()
    self:RequestRefresh("role", self.RefreshRole, 0.05)
    self:CancelRefresh("roleRecheck")
    self:RequestRefresh("roleRecheck", self.RecheckRole, talentRole.recheckDelay)
end

function Definition:OnGroupEvent(event)
    local grouped = Adapter.Grouped()
    if grouped == false then
        self:LeaveGroup()
    elseif grouped == true and (not self.grouped or event == "PLAYER_ENTERING_WORLD") then
        if not self.grouped then self.observedRole = Adapter.CurrentRole() end
        self.grouped = true
        if not self:NoteExternalSync() then
            self:QueueEvaluation()
        end
    end
end

function Definition:OnExternalSyncEvent(event)
    local grouped = Adapter.Grouped()
    if grouped == false then
        self:LeaveGroup()
        return
    end
    if grouped ~= true then return end
    if not self.grouped then
        self.observedRole = Adapter.CurrentRole()
        self.grouped = true
        if not self:NoteExternalSync() then
            self:QueueEvaluation()
        end
        return
    end
    if not self:NoteExternalSync() and event == "GROUP_FORMED" then
        self:QueueEvaluation()
    end
end

function Definition:OnTalentEvent(event, unit)
    if event == "PLAYER_SPECIALIZATION_CHANGED" and (talentRole.IsSecret(unit) or unit ~= "player") then return end
    if Adapter.Grouped() == true then
        if not self.grouped then
            self:OnGroupEvent(event)
        else
            if not self:NoteExternalSync() then
                self:QueueEvaluation()
            end
        end
    end
end

function Definition:OnRoleEvent()
    if self.grouped and Adapter.Grouped() == true then self:ObserveRole(nil, true) end
end

function Definition:OnCombatEnd()
    if not self.grouped or Adapter.Grouped() ~= true then return end
    local pending = self.externalDeferred
    self.externalDeferred = nil
    local recovered = pending and self:NoteExternalSync()
    if self.deferredWrite and not recovered then self:Evaluate(false) end
end

function Definition:OnAddonLoaded(_, addon)
    if talentRole.IsSecret(addon) then return end
    if addon == "BigWigs" then WatchRoleRequests(self) end
    if addon ~= "ForeverAutoRole" then return end
    if self.roleHook then self:RemoveHook(self.roleHook); self.roleHook = nil end
    self:LeaveGroup()
    self:UnregisterAllEvents()
end

function Definition:Enable()
    if Adapter.StandaloneOwnsRole() then return end
    WatchRoleRequests(self)
    self:RegisterEvent("ADDON_LOADED", self.OnAddonLoaded)
    self:RegisterEvent("GROUP_ROSTER_UPDATE", self.OnGroupEvent)
    self:RegisterEvent("PLAYER_ENTERING_WORLD", self.OnGroupEvent)
    self:RegisterEvent("GROUP_FORMED", self.OnExternalSyncEvent)
    self:RegisterEvent("GROUP_LEFT", self.OnExternalSyncEvent)
    self:RegisterEvent("PLAYER_LOGIN", self.OnExternalSyncEvent)
    self:RegisterEvent("PLAYER_REGEN_ENABLED", self.OnCombatEnd)
    self:RegisterEvent("ROLE_CHANGED_INFORM", self.OnRoleEvent)
    self:RegisterEvent("PLAYER_ROLES_ASSIGNED", self.OnRoleEvent)
    for event in pairs(talentRole.talentEvents) do self:RegisterEvent(event, self.OnTalentEvent) end
    self:OnGroupEvent("PLAYER_ENTERING_WORLD")
end

function Definition:Disable()
    self.roleHook = nil
    self:LeaveGroup()
    self.manualOverride, self.fingerprint = nil, nil
end

ns.AutoRole = ns.RegisterModule("AutoRole", Definition)
