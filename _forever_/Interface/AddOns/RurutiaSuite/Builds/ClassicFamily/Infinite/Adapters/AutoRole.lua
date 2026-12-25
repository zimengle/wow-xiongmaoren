local _, ns = ...
if not ns.Build.Is("classic-infinite") then return end

local talentRole = ns.InfiniteTalentRole
local secret = talentRole.IsSecret
local Adapter = {}
local readableRoles = { NONE = true, TANK = true, HEALER = true, DAMAGER = true }

function Adapter.StandaloneOwnsRole()
    local query = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if not query then return false end
    local loaded = query("ForeverAutoRole")
    return secret(loaded) or (loaded ~= false and loaded ~= nil)
end

function Adapter.Grouped()
    if not IsInGroup then return false end
    local grouped = IsInGroup()
    if not secret(grouped) and type(grouped) == "boolean" then return grouped end
end

function Adapter.Locked()
    if not InCombatLockdown then return true end
    local locked = InCombatLockdown()
    -- Older clients return nil outside combat.
    return secret(locked) or (locked ~= false and locked ~= nil)
end

function Adapter.CurrentRole()
    if not UnitGroupRolesAssigned then return end
    local role = UnitGroupRolesAssigned("player")
    if secret(role) or type(role) ~= "string" then return end
    if role == "" then return "NONE" end
    if readableRoles[role] then return role end
end

function Adapter.WriteRole(role)
    if not UnitSetRole then return false end
    local ok, result = pcall(UnitSetRole, "player", role)
    return ok and not secret(result) and result ~= false
end

function Adapter.Now()
    local now = GetTime and GetTime()
    if not secret(now) and type(now) == "number" then return now end
    return 0
end

function Adapter.ExternalLoaded()
    local query = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if not query then return false end
    local loaded = query("BigWigs")
    return not secret(loaded) and loaded ~= false and loaded ~= nil
end

function Adapter.ConflictingExternalRole(desired)
    if not desired or not Adapter.ExternalLoaded() then return nil end
    local stub = LibStub
    if secret(stub) or (type(stub) ~= "table" and type(stub) ~= "function") then return nil end
    local okLib, lib = pcall(stub, "LibSpecialization", true)
    if not okLib or secret(lib) or type(lib) ~= "table" then return nil end
    local getSpec = lib.MySpecialization
    if secret(getSpec) or type(getSpec) ~= "function" then return nil end
    local okRole, _, externalRole = pcall(getSpec)
    if not okRole or secret(externalRole) or type(externalRole) ~= "string" then return nil end
    if readableRoles[externalRole] and externalRole ~= "NONE" and externalRole ~= desired then
        return externalRole
    end
end

function Adapter.ExternalWritePending()
    -- BigWigs AutoRole only defers a mismatched role in a home group.
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup then
        local instance = IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
        if secret(instance) or instance then return false end
    end
    if UnitLevel then
        local level = UnitLevel("player")
        if secret(level) or (type(level) == "number" and level <= 30) then return false end
    end
    return Adapter.ConflictingExternalRole(Adapter.CurrentRole()) ~= nil
end

function Adapter.DesiredRole()
    if not UnitClass then return end
    local _, class = UnitClass("player")
    if not secret(class) and type(class) == "string" then return talentRole.GroupRole(class) end
end

ns.InfiniteAutoRoleAdapter = Adapter
