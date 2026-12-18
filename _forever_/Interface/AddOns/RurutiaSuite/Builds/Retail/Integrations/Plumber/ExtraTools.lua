local _, ns = ...

if not (ns.Build and ns.Build.IsFamily and ns.Build.IsFamily("retail")
    and ns.Build.HasModule and ns.Build.HasModule("ExtraTools")) then return end

local Registry = ns.ExtraToolsProviderRegistry
if type(Registry) ~= "table" then error("ExtraTools Providers.lua must load before Plumber integration", 2) end

local function IsLoaded()
    local addons = _G.C_AddOns
    local callback = addons and addons.IsAddOnLoaded or _G.IsAddOnLoaded
    if type(callback) ~= "function" then return false end
    local ok, loaded = pcall(callback, "Plumber")
    if not ok then return false end
    if type(loaded) == "table" then return loaded[1] and true or false end
    return loaded and true or false
end

-- Plumber 的 FastLoot 与 LootUI 均遵循暴雪 autoLootDefault 判定，不绕过系统自动拾取；
-- 此处仅提供只读状态与设置路径提示，不修改 PlumberDB。
Registry:Register({
    id = "plumber",
    priority = 30,
    addonNames = { Plumber = true },
    GetAutoLootSource = function()
        local db = _G.PlumberDB
        if type(db) ~= "table" and not IsLoaded() then return nil end
        if not IsLoaded() then return nil end
        local state = "unknown"
        if type(db) == "table" then
            state = (db.FastLoot == true or db.LootUI == true) and "on" or "off"
        end
        return {
            id = "plumber",
            addon = "Plumber",
            label = "Plumber",
            state = state,
            bypassesSystem = false,
            canDisable = false,
            path = "/plumber → 拾取窗口 / 快速拾取",
        }
    end,
})
