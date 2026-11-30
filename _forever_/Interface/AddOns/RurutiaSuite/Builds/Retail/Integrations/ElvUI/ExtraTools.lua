local _, ns = ...
if ns.Build and ns.Build.SupportsIntegration and not ns.Build.SupportsIntegration("elvui") then return end

if not (ns.Build and ns.Build.IsFamily and ns.Build.IsFamily("retail")
    and ns.Build.HasModule and ns.Build.HasModule("ExtraTools")) then return end

local Registry = ns.ExtraToolsProviderRegistry
if type(Registry) ~= "table" then error("ExtraTools Providers.lua must load before ElvUI integration", 2) end

local function IsLoaded()
    local addons = _G.C_AddOns
    local callback = addons and addons.IsAddOnLoaded or _G.IsAddOnLoaded
    return type(callback) == "function" and callback("ElvUI") and true or false
end

local function GetCore()
    return type(_G.ElvUI) == "table" and _G.ElvUI[1] or nil
end

Registry:Register({
    id = "elvui",
    priority = 20,
    addonNames = { ElvUI = true },
    autoRepairAddon = "ElvUI",
    autoRepairLabel = "ElvUI",
    IsAutoRepairOwner = function()
        local core = GetCore()
        local general = core and core.db and core.db.general
        local mode = type(general) == "table" and general.autoRepair or nil
        if type(mode) ~= "string" or mode == "" or mode == "NONE" or not IsLoaded() then return false end
        if type(core.GetModule) ~= "function" then return false end
        local ok, misc = pcall(core.GetModule, core, "Misc", true)
        if not ok or type(misc) ~= "table" then return false end
        if type(misc.IsEventRegistered) == "function" then
            local regOk, registered = pcall(misc.IsEventRegistered, misc, "MERCHANT_SHOW")
            return regOk and registered == true
        end
        if misc.Initialized ~= true or type(misc.IsEnabled) ~= "function" then return false end
        local enOk, enabled = pcall(misc.IsEnabled, misc)
        return enOk and enabled == true
    end,
})
