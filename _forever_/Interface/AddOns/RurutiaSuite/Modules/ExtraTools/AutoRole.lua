local _, ns = ...
local Adapter = ns.InfiniteAutoRoleAdapter
if not Adapter then return end

local talentRole = ns.InfiniteTalentRole
local Definition = {}

function Definition:CancelEvaluation()
    self:CancelRefresh("role")
    self:CancelRefresh("roleRecheck")
    self.deferredWrite = nil
end

function Definition:LeaveGroup()
    self.grouped, self.observedRole, self.expectedRole = nil, nil, nil
    self:CancelEvaluation()
end

function Definition:ObserveRole()
    local current = Adapter.CurrentRole()
    if not current then return end
    if current == self.expectedRole then
        self.expectedRole = nil
    elseif self.observedRole and current ~= self.observedRole then
        self.expectedRole = nil
        self.manualOverride = true
        self.deferredWrite = nil
    end
    self.observedRole = current
    return current
end

function Definition:Evaluate(isRecheck)
    self.deferredWrite = nil
    if Adapter.Grouped() ~= true or Adapter.StandaloneOwnsRole() then return end
    local role, fingerprint = Adapter.DesiredRole()
    local current = self:ObserveRole()
    if fingerprint then
        local changed, observed = talentRole.CompareFingerprints(self.fingerprint, fingerprint)
        -- A spec event can report transitional points. Preserve a manual choice
        -- until the delayed read confirms the change.
        if changed and isRecheck then self.manualOverride = nil end
        if not self.manualOverride or not changed then self.fingerprint = observed end
    end
    if self.manualOverride or not role or role == current or role == self.expectedRole then return end
    if Adapter.Locked() then
        self.deferredWrite = true
        return
    end
    if not current then return end

    -- Mark the expected value before calling the API, which can dispatch role
    -- events synchronously. Later payloads are compared using the live player role.
    self.expectedRole = role
    if Adapter.WriteRole(role) then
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
    self:ObserveRole()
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
        self:QueueEvaluation()
    end
end

function Definition:OnTalentEvent(event, unit)
    if event == "PLAYER_SPECIALIZATION_CHANGED" and (talentRole.IsSecret(unit) or unit ~= "player") then return end
    if Adapter.Grouped() == true then
        if not self.grouped then
            self:OnGroupEvent(event)
        else
            self:QueueEvaluation()
        end
    end
end

function Definition:OnRoleEvent()
    if self.grouped and Adapter.Grouped() == true then self:ObserveRole() end
end

function Definition:OnCombatEnd()
    if self.deferredWrite then self:Evaluate(false) end
end

function Definition:OnAddonLoaded(_, addon)
    if talentRole.IsSecret(addon) or addon ~= "ForeverAutoRole" then return end
    self:LeaveGroup()
    self:UnregisterAllEvents()
end

function Definition:Enable()
    if Adapter.StandaloneOwnsRole() then return end
    self:RegisterEvent("ADDON_LOADED", self.OnAddonLoaded)
    self:RegisterEvent("GROUP_ROSTER_UPDATE", self.OnGroupEvent)
    self:RegisterEvent("PLAYER_ENTERING_WORLD", self.OnGroupEvent)
    self:RegisterEvent("PLAYER_REGEN_ENABLED", self.OnCombatEnd)
    self:RegisterEvent("ROLE_CHANGED_INFORM", self.OnRoleEvent)
    self:RegisterEvent("PLAYER_ROLES_ASSIGNED", self.OnRoleEvent)
    for event in pairs(talentRole.talentEvents) do self:RegisterEvent(event, self.OnTalentEvent) end
    self:OnGroupEvent("PLAYER_ENTERING_WORLD")
end

function Definition:Disable()
    self:LeaveGroup()
    self.manualOverride, self.fingerprint = nil, nil
end

ns.AutoRole = ns.RegisterModule("AutoRole", Definition)
