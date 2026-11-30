local _, ns = ...

if not (ns.Build and ns.Build.HasModule and ns.Build.HasModule("ExtraTools")) then return end

local Registry = ns.ExtraToolsProviderRegistry
if type(Registry) ~= "table" then error("ExtraTools Providers.lua must load before EllesmereUI auto-repair integration", 2) end

local function IsQoLLoaded()
    local addons = _G.C_AddOns
    local callback = addons and addons.IsAddOnLoaded or _G.IsAddOnLoaded
    if type(callback) ~= "function" then return false end
    local ok, loaded = pcall(callback, "EllesmereUIQoL")
    if not ok then return false end
    if type(loaded) == "table" then return loaded[1] and true or false end
    return loaded and true or false
end

-- 跨全客户端共享的 EllesmereUIQoL 自动修理与快速拾取探针：
-- 只读取运行期商户事件处理器、EllesmereUIDB 及 _applyQuickLoot，不触碰界面皮肤或布局。
Registry:Register({
    id = "ellesmereui-repair",
    priority = 20,
    addonNames = { EllesmereUIQoL = true },
    autoRepairAddon = "EllesmereUIQoL",
    autoRepairLabel = "EllesmereUI",
    IsAutoRepairOwner = function()
        local merchant = _G.EUI_MerchantHandler
        local db = _G.EllesmereUIDB
        return merchant ~= nil and type(merchant.IsEventRegistered) == "function"
            and merchant:IsEventRegistered("MERCHANT_SHOW") == true
            and type(db) == "table" and db.autoRepair ~= false
    end,
    GetAutoLootSource = function()
        local ui = _G.EllesmereUI
        local db = _G.EllesmereUIDB
        if type(ui) ~= "table" and type(db) ~= "table" then return nil end
        local hasApply = type(ui) == "table" and type(ui._applyQuickLoot) == "function"
        if not hasApply and not IsQoLLoaded() then return nil end
        local state = "unknown"
        if type(db) == "table" then
            state = db.quickLoot == true and "on" or "off"
        end
        return {
            id = "ellesmereui",
            addon = "EllesmereUIQoL",
            label = "EllesmereUI",
            state = state,
            bypassesSystem = true,
            canDisable = type(db) == "table" and hasApply,
            path = "/eui → 体验优化 → 快速拾取",
        }
    end,
    DisableAutoLootSource = function()
        local ui = _G.EllesmereUI
        local db = _G.EllesmereUIDB
        if type(db) ~= "table" or type(ui) ~= "table" or type(ui._applyQuickLoot) ~= "function" then
            return false
        end
        db.quickLoot = false
        local ok = pcall(ui._applyQuickLoot)
        return ok and db.quickLoot == false
    end,
})
