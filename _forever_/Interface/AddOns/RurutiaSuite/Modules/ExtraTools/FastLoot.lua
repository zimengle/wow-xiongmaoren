-- 文件职责：ExtraTools 私有快速拾取服务。只提前发起游戏已经允许的自动拾取，
-- 不接管拾取窗口、不确认绑定、不改动任何 CVar，也不修改第三方插件状态。
local _, ns = ...

local adapter = ns.ExtraToolsAdapter
-- Retain this service only on clients whose adapter exposes the capability.
-- Isolated service hosts may supply the adapter later; production TOCs load it first.
if adapter and not (adapter.features and adapter.features.fastLoot) then return end

if not (ns.Build and ns.Build.HasModule and ns.Build.HasModule("ExtraTools")) then return end

local FastLoot = {}
ns.ExtraToolsFastLoot = FastLoot

-- 原生证据：wow-ui-source forever 1.60.1 (70ef1b2fd78061a73f886c4a1e79dc5b5cff6d5e)
-- LootDocumentation.lua:229-234 声明 LOOT_READY(autoloot) 与 LOOT_OPENED(autoLoot, isFromItem)
-- 均为同步事件；LootFrame.lua:235-236 以 GetNumLootItems/GetLootSlotInfo 构建拾取列表。
local AUTO_LOOT_CVAR_DEFAULT = "autoLootDefault"
local AUTO_LOOT_TOGGLE_KEY = "AUTOLOOTTOGGLE"

-- 第三方快速拾取所有权只在 Integrations 判定；本服务只消费判定结果，
-- 不读也不写第三方的 SavedVariables，也不 hook 对方函数。
-- Leatrix Plus 的运行配置是 local，SavedVariables 不能代表当下是否在跑，
-- 因此 Integrations 采用“插件已加载即保守暂停”，并如实给出需要重载的提示。
local DEFAULT_CONFLICT_ACTION = "关闭该插件的快速拾取功能后重载界面，再核对这里的状态。"

-- 单窗口保护阈值：保留正常分批掉落（staged drops），同时阻断满包、唯一上限、
-- 拾取绑定或服务端持续拒收触发的 LOOT_READY/OPENED 无限重发循环。
local MAX_WINDOW_LOOT_SLOTS = 64
local MAX_STALLED_RETRIES = 1
local STALL_COOLDOWN_SECONDS = 0.20

local session = {
    id = 0,
    lootOpen = false,
    nativeOnly = false,
    blocked = false,
    busy = false,
    slotCalls = 0,
    stalledPasses = 0,
    lastSubmitAt = nil,
    progress = false,
    watchingWindow = false,
}

local function GetAdapter()
    return ns.ExtraToolsAdapter
end

local function GetProfile()
    local module = FastLoot.module
    return module and module:GetProfile() or nil
end

local function IsFeatureEnabled()
    local adapter = GetAdapter()
    return adapter ~= nil and adapter.features ~= nil and adapter.features.fastLoot == true
end

local function IsLootApiSupported()
    local adapter = GetAdapter()
    return adapter ~= nil and type(adapter.IsLootApiSupported) == "function"
        and adapter:IsLootApiSupported() == true
end

local function GetConflict()
    if not IsFeatureEnabled() then return nil end
    local adapter = GetAdapter()
    if type(adapter.GetFastLootConflict) ~= "function" then return nil end
    local conflict = adapter:GetFastLootConflict()
    if type(conflict) ~= "table" then return nil end
    local label = conflict.label or conflict.addon or conflict.id or "第三方插件"
    return {
        id = conflict.id,
        addon = conflict.addon or label,
        label = label,
        action = conflict.action or DEFAULT_CONFLICT_ACTION,
    }
end

local function IsUserEnabled()
    local profile = GetProfile()
    return profile ~= nil and profile.fastLoot == true
end

local function SetWindowWatch(active)
    local module = FastLoot.module
    if active then
        if session.watchingWindow then return end
        if not (module and module.runtimeActive == true) then return end
        session.watchingWindow = true
        if type(module.RegisterEvent) == "function" and type(module.LOOT_SLOT_CLEARED) == "function" then
            module:RegisterEvent("LOOT_SLOT_CLEARED", module.LOOT_SLOT_CLEARED)
        end
        if type(module.SetUIErrorMessageWatch) == "function" then
            module:SetUIErrorMessageWatch("fastLoot", true)
        end
    else
        if not session.watchingWindow then return end
        session.watchingWindow = false
        if module then
            if type(module.UnregisterEvent) == "function" then
                module:UnregisterEvent("LOOT_SLOT_CLEARED")
            end
            if type(module.SetUIErrorMessageWatch) == "function" then
                module:SetUIErrorMessageWatch("fastLoot", false)
            end
        end
    end
end

-- 模块停用、profile 切换、功能关闭或拾取窗口结束时必须释放会话状态与动态监听，
-- 否则残留状态会影响下一轮拾取或遗留事件订阅。
local function ClearSession()
    SetWindowWatch(false)
    session.id = session.id + 1
    session.lootOpen = false
    session.nativeOnly = false
    session.blocked = false
    session.busy = false
    session.slotCalls = 0
    session.stalledPasses = 0
    session.lastSubmitAt = nil
    session.progress = false
end

local function EnsureWindowOpen(watchErrors)
    if not session.lootOpen then
        session.id = session.id + 1
        session.lootOpen = true
        session.nativeOnly = false
        session.blocked = false
        session.busy = false
        session.slotCalls = 0
        session.stalledPasses = 0
        session.lastSubmitAt = nil
        session.progress = false
    end
    if watchErrors and not session.nativeOnly and not session.blocked then
        SetWindowWatch(true)
    end
end

local function HaltWindow()
    session.blocked = true
    SetWindowWatch(false)
end

local function GetNow(adapter)
    if adapter and type(adapter.GetTime) == "function" then
        local ok, now = pcall(adapter.GetTime, adapter)
        if ok and type(now) == "number" then return now end
    end
    if type(_G.GetTime) == "function" then
        local ok, now = pcall(_G.GetTime)
        if ok and type(now) == "number" then return now end
    end
    return 0
end

function FastLoot:GetConflictInfo()
    local conflict = GetConflict()
    if not conflict then return nil end
    return { id = conflict.id, addon = conflict.addon, label = conflict.label, action = conflict.action }
end

function FastLoot:GetStatus()
    local profile = GetProfile()
    local status = {
        supported = IsFeatureEnabled() and IsLootApiSupported(),
        enabled = profile ~= nil and profile.fastLoot == true,
        active = false,
        reason = "ok",
        addon = nil,
        label = nil,
        message = nil,
    }
    if not IsFeatureEnabled() then
        status.reason = "unsupported"
        status.message = "当前客户端不支持快速拾取。"
        return status
    end
    if not IsLootApiSupported() then
        status.reason = "unsupported"
        status.message = "当前客户端暂不支持快速拾取。"
        return status
    end
    if not status.enabled then
        status.reason = "disabled"
        return status
    end
    local conflict = GetConflict()
    if conflict then
        status.reason = "conflict"
        status.id = conflict.id
        status.addon = conflict.addon
        status.label = conflict.label
        status.message = "检测到" .. conflict.label .. "，快速拾取已暂停；" .. conflict.action
        return status
    end
    status.active = true
    return status
end

function FastLoot:ShouldHandleLoot()
    if not (FastLoot.module ~= nil and FastLoot.module.runtimeActive == true) then return false end
    return IsFeatureEnabled() and IsLootApiSupported() and IsUserEnabled() and GetConflict() == nil
end

function FastLoot:Bind(module)
    FastLoot.module = module
    ClearSession()
    self:Sync()
    return true
end

function FastLoot:Sync()
    if not self:ShouldHandleLoot() then ClearSession() end
    return true
end

-- profile 切换必须丢弃旧 profile 认领的批次：开关在两个 profile 里都为 true 时，
-- Sync 不会清理，残留的 handledSession 会挡住新 profile 的拾取窗口。
function FastLoot:OnProfileChanged()
    ClearSession()
    return self:Sync()
end

function FastLoot:Reset()
    local profile = GetProfile()
    if profile then profile.fastLoot = true end
    ClearSession()
    self:Sync()
    return true
end

function FastLoot:Detach()
    ClearSession()
    FastLoot.module = nil
    return true
end

function FastLoot:IsAutoLootActive(flag)
    if type(flag) == "boolean" then return flag end
    local adapter = GetAdapter()
    local store = adapter and adapter.GetAutoLootState
    local defaultOn = nil
    if type(store) == "function" then
        local ok, value = pcall(store, adapter)
        if ok and type(value) == "boolean" then defaultOn = value end
    end
    if defaultOn == nil then
        local getCVar = _G.GetCVarBool
        if type(getCVar) == "function" then
            local ok, value = pcall(getCVar, AUTO_LOOT_CVAR_DEFAULT)
            if ok and type(value) == "boolean" then defaultOn = value end
        end
    end
    if defaultOn == nil then return false end
    local modifierClick = _G.IsModifiedClick
    local toggled = false
    if type(modifierClick) == "function" then
        local ok, value = pcall(modifierClick, AUTO_LOOT_TOGGLE_KEY)
        toggled = ok and value == true
    end
    -- 与原生一致：CVar 与实际修饰键状态异或；修饰键按用户当前绑定判断，不硬编码 Shift。
    return (defaultOn ~= toggled) and true or false
end

function FastLoot:IsLootSessionValid(token)
    local module = FastLoot.module
    if not (module and module.runtimeActive) then return false end
    if session.id ~= token then return false end
    if not self:ShouldHandleLoot() then return false end
    if not session.lootOpen or session.nativeOnly or session.blocked then return false end
    return true
end

function FastLoot:OnLootSlotCleared()
    if not session.lootOpen or session.nativeOnly or session.blocked then return end
    session.progress = true
    session.stalledPasses = 0
end

function FastLoot:OnUIErrorMessage(errorType, message)
    if not session.lootOpen or session.blocked then return end
    local adapter = GetAdapter()
    if adapter and type(adapter.IsLootStopError) == "function"
        and adapter:IsLootStopError(errorType, message) == true then
        HaltWindow()
    end
end

function FastLoot:OnLootReady(flag)
    local module = FastLoot.module
    if not (module and module.runtimeActive) then return end
    if not self:ShouldHandleLoot() then return end
    if session.busy or session.nativeOnly or session.blocked then return end

    local autoLoot = self:IsAutoLootActive(flag)
    local adapter = GetAdapter()
    local okCount, count = pcall(adapter.GetNumLootItems, adapter)
    if not okCount or type(count) ~= "number" or count <= 0 then return end

    -- 原生事件已给出可靠的 autoLoot 布尔，优先采用；缺失时才回落到 CVar 与修饰键异或。
    if not autoLoot then
        -- 本轮不是自动拾取，保留原生手选窗口，也不认领这一批。
        return
    end

    EnsureWindowOpen(true)
    self:TrySubmitBatch(adapter, count)
end

function FastLoot:OnLootOpened(flag, isFromItem)
    local module = FastLoot.module
    if not (module and module.runtimeActive) then return end
    if not self:ShouldHandleLoot() then return end

    -- 打开容器类物品有原生窗口流程，整窗交还原生并拦截后续 LOOT_READY。
    if isFromItem == true then
        EnsureWindowOpen(false)
        session.nativeOnly = true
        SetWindowWatch(false)
        return
    end

    if session.busy or session.nativeOnly or session.blocked then return end
    if not self:IsAutoLootActive(flag) then return end

    local adapter = GetAdapter()
    local okCount, count = pcall(adapter.GetNumLootItems, adapter)
    if not okCount or type(count) ~= "number" or count <= 0 then return end

    EnsureWindowOpen(true)
    self:TrySubmitBatch(adapter, count)
end

function FastLoot:OnLootClosed()
    ClearSession()
end

function FastLoot:TrySubmitBatch(adapter, count)
    if session.slotCalls >= MAX_WINDOW_LOOT_SLOTS then
        HaltWindow()
        return
    end

    -- 同 LTP：分解按钮处于可点但未就绪的状态时不动这一批，也不消耗重试预算，
    -- 让原生的 LOOT_OPENED 有机会在按钮恢复后再处理。
    if type(adapter.IsDestroyButtonBlocked) == "function"
        and adapter:IsDestroyButtonBlocked() == true then
        return
    end

    local now = GetNow(adapter)
    if session.lastSubmitAt ~= nil and not session.progress then
        if session.stalledPasses > MAX_STALLED_RETRIES then
            HaltWindow()
            return
        end
        if (now - session.lastSubmitAt) < STALL_COOLDOWN_SECONDS then
            return
        end
    end

    self:LootBatch(adapter, count, now)
end

local function IsSecretValue(value)
    local check = _G.issecretvalue
    return type(check) == "function" and check(value) == true
end

-- 团长分配模式下跳过达到分配门槛的物品槽，交由原生 LootFrame 手点：
-- 直接调用 LootSlot 会绕过 LootFrame.selectedSlot/selectedLootFrame 写入，
-- 导致分配菜单缺少选中槽位（首开中断卡成 10x10 十字框）或误用上一具尸体的旧槽位。
local function ShouldDeferMasterLootSlot(adapter, slot, masterLootThreshold, currencyID, quality, isCoin)
    if masterLootThreshold == nil then return false end
    local slotType = nil
    if type(adapter.GetLootSlotType) == "function" then
        local okType, value = pcall(adapter.GetLootSlotType, adapter, slot)
        if okType and not IsSecretValue(value) then
            slotType = value
        end
    end
    local slotEnum = _G.Enum and _G.Enum.LootSlotType
    if slotType == (slotEnum and slotEnum.Money or 2) or slotType == (slotEnum and slotEnum.Currency or 3) then
        return false
    end
    -- None 或未知类型不能当成货币放行，仍按槽位详情判断。
    if slotType ~= (slotEnum and slotEnum.Item or 1) then
        if not IsSecretValue(isCoin) and isCoin == true then return false end
        if type(currencyID) == "number" and not IsSecretValue(currencyID) and currencyID > 0 then
            return false
        end
    end
    if type(quality) ~= "number" or IsSecretValue(quality) then return true end
    return quality >= masterLootThreshold
end

-- 每次只处理“当前可见”的这一批：从数量快照倒序遍历到最后一件。
-- 受窗口级硬上限、同步重入锁、无进展冷却/重试上限以及 ERR_INV_FULL 熔断保护。
function FastLoot:LootBatch(adapter, count, now)
    local token = session.id
    session.busy = true
    session.progress = false

    local masterLootThreshold = nil
    if type(adapter.GetMasterLootThreshold) == "function" then
        local okThreshold, value = pcall(adapter.GetMasterLootThreshold, adapter)
        if okThreshold and type(value) == "number" then
            masterLootThreshold = value
        end
    end

    -- 倒序遍历：槽位在拾取后由原生向上重排，倒序不会跳过后续槽位。
    local submitted = 0
    local index
    for index = count, 1, -1 do
        if not self:IsLootSessionValid(token) then break end
        if session.slotCalls >= MAX_WINDOW_LOOT_SLOTS then
            HaltWindow()
            break
        end
        local okInfo, _, _, _, currencyID, quality, locked, _, _, _, isCoin = pcall(adapter.GetLootSlotInfo, adapter, index)
        -- 锁定、已分配给其他玩家或处于团长分配门槛以上的物品交给原生窗口和分配流程处理。
        if okInfo and locked ~= true
            and not ShouldDeferMasterLootSlot(adapter, index, masterLootThreshold, currencyID, quality, isCoin) then
            session.slotCalls = session.slotCalls + 1
            submitted = submitted + 1
            -- LootSlot 为受保护调用，失败或空槽只跳过，不重试、不关闭窗口。
            pcall(adapter.LootSlot, adapter, index)
        end
    end

    if session.id ~= token then return end
    session.busy = false
    if submitted <= 0 or session.blocked or session.nativeOnly then return end

    if session.slotCalls >= MAX_WINDOW_LOOT_SLOTS then
        HaltWindow()
        return
    end

    session.lastSubmitAt = now or GetNow(adapter)
    local okAfter, afterCount = pcall(adapter.GetNumLootItems, adapter)
    if session.progress or (okAfter and type(afterCount) == "number" and afterCount < count) then
        session.progress = true
        session.stalledPasses = 0
    else
        session.stalledPasses = session.stalledPasses + 1
        if session.stalledPasses > MAX_STALLED_RETRIES then
            HaltWindow()
        end
    end
end
