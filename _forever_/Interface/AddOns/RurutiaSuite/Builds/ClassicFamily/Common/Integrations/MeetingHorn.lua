local _, ns = ...
if not ns.Build.IsFamily("classic") then return end

-- Query the installed addon's registry only when needed. RS does not
-- embed Ace3, create an addon, or retain the third-party object.
local Integration = {}

local function IsSecret(value)
    local probe = _G.issecretvalue
    if type(probe) ~= "function" then return false end
    local ok, secret = pcall(probe, value)
    return not ok or secret == true
end

local function IsInCombat()
    local locked = _G.InCombatLockdown
    if type(locked) ~= "function" then return false end
    local ok, result = pcall(locked)
    if not ok or IsSecret(result) then return true end
    return result == true
end

local function IsTrueFlag(frame, method)
    local fn = frame and frame[method]
    if type(fn) ~= "function" then return false end
    local ok, value = pcall(fn, frame)
    if not ok or IsSecret(value) then return true end
    return value == true
end

function Integration:GetAddon(name)
    if name ~= "MeetingHorn" then return nil end
    local stub = _G.LibStub
    if stub == nil or IsSecret(stub) then return nil end
    local ok, registry = pcall(stub, "AceAddon-3.0", true)
    if not ok or IsSecret(registry) or type(registry) ~= "table" or type(registry.GetAddon) ~= "function" then
        return nil
    end
    local found, addon = pcall(registry.GetAddon, registry, name, true)
    if found and not IsSecret(addon) and type(addon) == "table" then return addon end
    return nil
end

function Integration:SupportsFloatingFrameHide()
    local buildId = ns.Build and ns.Build.GetID and ns.Build.GetID()
    return buildId == "classic-infinite" or buildId == "classic-titan"
end

function Integration:CanLoadLater()
    local demand = C_AddOns and C_AddOns.IsAddOnLoadOnDemand or IsAddOnLoadOnDemand
    if type(demand) ~= "function" then return false end
    local ok, lod = pcall(demand, "MeetingHorn")
    if not ok or IsSecret(lod) or not lod then return false end
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if type(loaded) ~= "function" then return false end
    local known, active = pcall(loaded, "MeetingHorn")
    return known and not IsSecret(active) and not active
end

-- Hide MeetingHorn 4.x's floating bar and persist floatingFrame = false so the
-- setting stays in sync with MeetingHorn's own options UI. Older 3.x builds
-- use options.databroker without floatingFrame and are left untouched.
-- Never touches third-party frames during combat lockdown or if forbidden/protected.
function Integration:HideFloatingFrame()
    if not self:SupportsFloatingFrameHide() then return false end
    if IsInCombat() then return false, "combat" end
    local addon = self:GetAddon("MeetingHorn")
    local db = addon and not IsSecret(addon.db) and type(addon.db) == "table" and addon.db or nil
    local profile = db and not IsSecret(db.profile) and type(db.profile) == "table" and db.profile or nil
    local options = profile and not IsSecret(profile.options) and type(profile.options) == "table" and profile.options or nil
    local frame = _G.MeetingHornHeroicFloatingFrame
    if IsSecret(frame) then return false end
    local floatingOpt
    if options then floatingOpt = options.floatingFrame end
    if IsSecret(floatingOpt) then return false end
    if not frame and type(floatingOpt) ~= "boolean" then
        if not options then return false, "not-ready" end
        return false
    end

    local changed = false
    if frame then
        if IsTrueFlag(frame, "IsForbidden") or IsTrueFlag(frame, "IsProtected") then return false end
        local ok, shown = pcall(frame.IsShown, frame)
        if not ok or IsSecret(shown) then return false end
        if shown then
            local hide = frame.SetShown or frame.Hide
            if type(hide) ~= "function" or not pcall(hide, frame, false) then return false end
            ok, shown = pcall(frame.IsShown, frame)
            if not ok or IsSecret(shown) or shown then return false end
            changed = true
        end
    end
    if options and floatingOpt ~= false then
        options.floatingFrame = false
        changed = true
    end
    return changed
end
ns.MeetingHornIntegration = Integration
