local _, ns = ...

if not (ns.Build and ns.Build.HasModule and ns.Build.HasModule("ExtraTools")) then return end

local Registry = ns.ExtraToolsProviderRegistry
if type(Registry) ~= "table" then error("ExtraTools Providers.lua must load before Polestar integration", 2) end

local function IsLoaded(name)
    local addons = _G.C_AddOns
    local callback = addons and addons.IsAddOnLoaded or _G.IsAddOnLoaded
    if type(callback) ~= "function" then return false end
    local ok, loaded = pcall(callback, name)
    if not ok then return false end
    if type(loaded) == "table" then return loaded[1] and true or false end
    return loaded and true or false
end

-- 读取北极星实际运行开关（qol.autoRepair），而非仅凭插件加载静态避让。
-- 北极星检测到 EllesmereUIQoL 时默认将 qol.autoRepair 置为 false，
-- 此处只认实时返回值，玩家手动开启即避让、关闭即放行。
Registry:Register({
    id = "polestar-merchant",
    priority = 25,
    addonNames = { Polestar = true },
    autoRepairAddon = "Polestar",
    autoRepairLabel = "北极星",
    IsAutoRepairOwner = function()
        local api = _G.Polestar
        if type(api) ~= "table" or type(api.Get) ~= "function" then return false end
        if not IsLoaded("Polestar") then return false end
        local ok, enabled = pcall(api.Get, "qol.autoRepair")
        return ok and enabled == true
    end,
    GetAutoLootSource = function()
        local api = _G.Polestar
        if type(api) ~= "table" or type(api.Get) ~= "function" then return nil end
        if not IsLoaded("Polestar") then return nil end
        local ok, enabled = pcall(api.Get, "qol.fastLoot")
        return {
            id = "polestar",
            addon = "Polestar",
            label = "北极星",
            state = ok and (enabled == true and "on" or "off") or "unknown",
            bypassesSystem = false,
            canDisable = type(api.Set) == "function",
            path = "/pole → 便利功能 → 游戏 → 快速自动拾取",
        }
    end,
    DisableAutoLootSource = function()
        local api = _G.Polestar
        if type(api) ~= "table" or type(api.Set) ~= "function" or type(api.Get) ~= "function" then
            return false
        end
        if not IsLoaded("Polestar") then return false end
        local ok = pcall(api.Set, "qol.fastLoot", false)
        if not ok then return false end
        local readOk, enabled = pcall(api.Get, "qol.fastLoot")
        return readOk and enabled ~= true
    end,
})
