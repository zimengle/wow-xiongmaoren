local addonName, ns = ...

ns = ns or {}
ns.addonName = addonName or "RurutiaSuite_Setup"
local getMetadata = _G.C_AddOns and _G.C_AddOns.GetAddOnMetadata or _G.GetAddOnMetadata
local ok, version
if type(getMetadata) == "function" then
    ok, version = pcall(getMetadata, ns.addonName, "Version")
end
ns.version = ok and type(version) == "string" and version ~= "" and version
    or ns.version or "0.0.0"
ns.EXTENSION_API_VERSION = 1

_G.RurutiaSuiteSetup = ns
