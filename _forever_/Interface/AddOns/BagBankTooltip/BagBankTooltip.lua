local ADDON_NAME = ...

-- BagBankTooltip
-- 鼠标移动到物品上时，在 Tooltip 中分别显示当前背包与离线银行已存在的个数。

local DEFAULT_SETTINGS = {
    enabled = true,
    showZero = true,   -- 背包和银行均为 0 时是否仍然显示
    showTotal = false, -- 是否在末尾附加 (共 X)
}

local db
local charKey
local bankOpen = false
local bagDirty = true
local bankDirty = false
local bagCounts = {}
local pendingBankTimer = nil

local PREFIX = "|cff66ccff[BagBankTooltip]|r "

local function Print(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg))
    end
end

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) and true or false
end

local function ExtractItemID(link)
    if type(link) ~= "string" or IsSecret(link) then
        return nil
    end
    local id = link:match("item:(%d+)")
    return id and tonumber(id) or nil
end

local function GetContainerNumSlotsSafe(bagID)
    if C_Container and C_Container.GetContainerNumSlots then
        local ok, n = pcall(C_Container.GetContainerNumSlots, bagID)
        if ok and type(n) == "number" and not IsSecret(n) then
            return n
        end
    elseif _G.GetContainerNumSlots then
        local ok, n = pcall(_G.GetContainerNumSlots, bagID)
        if ok and type(n) == "number" and not IsSecret(n) then
            return n
        end
    end
    return 0
end

local function GetContainerItemIDAndCount(bagID, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bagID, slot)
        if not ok or type(info) ~= "table" then
            return nil, 0
        end
        local itemID = info.itemID
        if IsSecret(itemID) then
            itemID = nil
        end
        if type(itemID) ~= "number" then
            itemID = ExtractItemID(info.hyperlink)
        end
        if not itemID then
            return nil, 0
        end
        local count = info.stackCount
        if IsSecret(count) or type(count) ~= "number" or count < 1 then
            count = 1
        end
        return itemID, count
    elseif _G.GetContainerItemInfo then
        local ok, _, itemCount, _, _, _, _, itemLink, _, _, itemID = pcall(_G.GetContainerItemInfo, bagID, slot)
        if not ok then
            return nil, 0
        end
        if IsSecret(itemID) or type(itemID) ~= "number" then
            itemID = ExtractItemID(itemLink)
        end
        if not itemID then
            return nil, 0
        end
        if IsSecret(itemCount) or type(itemCount) ~= "number" or itemCount < 1 then
            itemCount = 1
        end
        return itemID, itemCount
    end
    return nil, 0
end

-------------------------------------------------------------------------------
-- 容器 ID 发现（兼容 WoW Forever 16001 / 12.x 角色银行标签与经典银行）
-------------------------------------------------------------------------------
local function GetBankBagIDs()
    local ids = {}
    local seen = {}
    local function add(bagID)
        if type(bagID) == "number" and not seen[bagID] then
            seen[bagID] = true
            ids[#ids + 1] = bagID
        end
    end

    -- 12.x / WoW Forever (16001)：角色银行使用 CharacterBankTab_1..9
    if Enum and Enum.BagIndex then
        for i = 1, 9 do
            local bagID = Enum.BagIndex["CharacterBankTab_" .. i]
            if bagID ~= nil then
                add(bagID)
            end
        end
    end

    -- 回退：无 CharacterBankTab_* 时使用传统 BANK_CONTAINER + BankBag_1..7
    if #ids == 0 then
        local keyringID = Enum and Enum.BagIndex and Enum.BagIndex.Keyring
        local mainBank = (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or _G.BANK_CONTAINER
        if type(mainBank) == "number" and mainBank ~= keyringID then
            add(mainBank)
        end
        if Enum and Enum.BagIndex then
            for i = 1, 7 do
                local bagID = Enum.BagIndex["BankBag_" .. i]
                if bagID ~= nil then
                    add(bagID)
                end
            end
            if Enum.BagIndex.Reagentbank ~= nil and Enum.BagIndex.Reagentbank ~= keyringID then
                add(Enum.BagIndex.Reagentbank)
            end
        else
            local bagSlots = _G.NUM_BAG_SLOTS or 4
            local bankBagSlots = _G.NUM_BANKBAGSLOTS or 7
            for bagID = bagSlots + 1, bagSlots + bankBagSlots do
                add(bagID)
            end
        end
    end

    return ids, seen
end

local function GetPlayerBagIDs()
    local _, bankBagSet = GetBankBagIDs()
    local ids = {}
    local seen = {}
    local function add(bagID)
        if type(bagID) == "number" and not seen[bagID] and not bankBagSet[bagID] then
            seen[bagID] = true
            ids[#ids + 1] = bagID
        end
    end

    local firstBag = (Enum and Enum.BagIndex and Enum.BagIndex.Backpack) or 0
    local lastBag = _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS or _G.NUM_BAG_SLOTS or 4
    for bagID = firstBag, lastBag do
        add(bagID)
    end

    if Enum and Enum.BagIndex then
        if Enum.BagIndex.ReagentBag ~= nil then
            add(Enum.BagIndex.ReagentBag)
        end
        if Enum.BagIndex.Keyring ~= nil then
            add(Enum.BagIndex.Keyring)
        end
    end

    return ids
end

local function IsWarbandOnlyBank()
    if C_PlayerInteractionManager
        and C_PlayerInteractionManager.IsInteractingWithNpcOfType
        and Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.AccountBanker
    then
        local ok, isAccount = pcall(
            C_PlayerInteractionManager.IsInteractingWithNpcOfType,
            Enum.PlayerInteractionType.AccountBanker
        )
        if ok and isAccount then
            return true
        end
    end
    return false
end

-------------------------------------------------------------------------------
-- 数据库初始化与访问
-------------------------------------------------------------------------------
local function InitDB()
    if type(_G.BagBankTooltipDB) ~= "table" then
        _G.BagBankTooltipDB = {}
    end
    db = _G.BagBankTooltipDB
    if type(db.settings) ~= "table" then
        db.settings = {}
    end
    for k, v in pairs(DEFAULT_SETTINGS) do
        if db.settings[k] == nil then
            db.settings[k] = v
        end
    end
    if type(db.chars) ~= "table" then
        db.chars = {}
    end
end

local function EnsureCharKey()
    if charKey then
        return charKey
    end
    local name = UnitName and UnitName("player")
    if not name or name == "" or name == _G.UNKNOWNOBJECT then
        return nil
    end
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName())
        or (GetRealmName and GetRealmName())
        or ""
    realm = tostring(realm):gsub("%s+", "")
    charKey = realm ~= "" and (name .. "-" .. realm) or name
    return charKey
end

local function GetCharData()
    if not db then
        InitDB()
    end
    local key = EnsureCharKey()
    if not key then
        return nil
    end
    local data = db.chars[key]
    if type(data) ~= "table" then
        data = {
            bank = {},
            bankSynced = false,
            bankUpdatedAt = 0,
            bankSlots = 0,
        }
        db.chars[key] = data
    end
    if type(data.bank) ~= "table" then
        data.bank = {}
    end
    return data
end

-------------------------------------------------------------------------------
-- 背包 & 银行扫描
-------------------------------------------------------------------------------
local function ScanBags()
    local counts = {}
    local bagIDs = GetPlayerBagIDs()
    for i = 1, #bagIDs do
        local bagID = bagIDs[i]
        local numSlots = GetContainerNumSlotsSafe(bagID)
        for slot = 1, numSlots do
            local itemID, stackCount = GetContainerItemIDAndCount(bagID, slot)
            if itemID then
                counts[itemID] = (counts[itemID] or 0) + stackCount
            end
        end
    end
    bagCounts = counts
    bagDirty = false
end

local function CountMapStats(map)
    local kinds, total = 0, 0
    if type(map) == "table" then
        for _, n in pairs(map) do
            if type(n) == "number" and n > 0 then
                kinds = kinds + 1
                total = total + n
            end
        end
    end
    return kinds, total
end

local function ScanBank(announceFirstSync)
    if not bankOpen or IsWarbandOnlyBank() then
        return false
    end
    local charData = GetCharData()
    if not charData then
        return false
    end

    local counts = {}
    local totalSlots = 0
    local bankIDs = GetBankBagIDs()
    for i = 1, #bankIDs do
        local bagID = bankIDs[i]
        local numSlots = GetContainerNumSlotsSafe(bagID)
        if numSlots > 0 then
            totalSlots = totalSlots + numSlots
            for slot = 1, numSlots do
                local itemID, stackCount = GetContainerItemIDAndCount(bagID, slot)
                if itemID then
                    counts[itemID] = (counts[itemID] or 0) + stackCount
                end
            end
        end
    end

    -- 防止在银行数据尚未异步加载完成（总格数为 0）时误覆盖已缓存的离线银行
    if totalSlots <= 0 then
        return false
    end

    local wasSynced = charData.bankSynced == true
    charData.bank = counts
    charData.bankSynced = true
    charData.bankUpdatedAt = time and time() or 0
    charData.bankSlots = totalSlots
    bankDirty = false

    if announceFirstSync and not wasSynced then
        local kinds, total = CountMapStats(counts)
        Print(string.format("已同步离线银行数据（共 %d 种 / %d 件物品）。", kinds, total))
    end
    return true
end

local function CancelPendingBankScan()
    if pendingBankTimer and pendingBankTimer.Cancel then
        pendingBankTimer:Cancel()
    end
    pendingBankTimer = nil
end

local function ScheduleBankScan(delay, announceFirstSync)
    if not bankOpen then
        return
    end
    CancelPendingBankScan()
    if C_Timer and C_Timer.NewTimer then
        pendingBankTimer = C_Timer.NewTimer(delay or 0.1, function()
            pendingBankTimer = nil
            if bankOpen then
                ScanBank(announceFirstSync)
            end
        end)
    else
        ScanBank(announceFirstSync)
    end
end

local function GetBagCount(itemID)
    if bagDirty then
        ScanBags()
    end
    return bagCounts[itemID] or 0
end

local function GetBankCount(itemID)
    if bankOpen and bankDirty then
        ScanBank(true)
    end
    local charData = GetCharData()
    if not charData or not charData.bankSynced then
        return nil, false
    end
    return charData.bank[itemID] or 0, true
end

-------------------------------------------------------------------------------
-- Tooltip 注入
-------------------------------------------------------------------------------
local function IsSupportedTooltip(tooltip)
    if not tooltip then
        return false
    end
    if tooltip.IsForbidden and tooltip:IsForbidden() then
        return false
    end
    if tooltip == _G.GameTooltip or tooltip == _G.ItemRefTooltip then
        return true
    end
    local name = tooltip.GetName and tooltip:GetName()
    if type(name) == "string" and (name:find("^NotGameTooltip") or name:find("^RSMap")) then
        return true
    end
    return false
end

local function FormatCount(n, colorHex)
    if n > 0 then
        return "|cff" .. colorHex .. tostring(n) .. "|r"
    end
    return "|cff8888880|r"
end

local function ClearTooltipFlag(self)
    self.__bbtAdded = nil
end

local function EnsureTooltipClearHooks(tooltip)
    if not tooltip or tooltip.__bbtClearHooked or not tooltip.HookScript then
        return
    end
    tooltip.__bbtClearHooked = true
    if tooltip:HasScript("OnTooltipCleared") then
        tooltip:HookScript("OnTooltipCleared", ClearTooltipFlag)
    end
    if tooltip:HasScript("OnHide") then
        tooltip:HookScript("OnHide", ClearTooltipFlag)
    end
end

local function AppendCountToTooltip(tooltip, itemID)
    if not db or not db.settings or not db.settings.enabled then
        return
    end
    if not itemID or IsSecret(itemID) or type(itemID) ~= "number" or itemID <= 0 then
        return
    end
    if not IsSupportedTooltip(tooltip) then
        return
    end

    local info = tooltip.processingInfo or tooltip.info
    if info and info.excludeLines then
        return
    end

    EnsureTooltipClearHooks(tooltip)

    -- 防止同一个 tooltip 重复添加
    if tooltip.__bbtAdded then
        return
    end

    local bagCount = GetBagCount(itemID)
    local bankCount, bankSynced = GetBankCount(itemID)

    if not db.settings.showZero and bagCount == 0 and (not bankSynced or bankCount == 0) then
        return
    end

    local bagText = "背包 " .. FormatCount(bagCount, "00ff96")
    local bankText
    if bankSynced then
        bankText = "离线银行 " .. FormatCount(bankCount, "ffd100")
    else
        bankText = "离线银行 |cff888888未同步|r"
    end

    local rightText = bagText .. "  |cff666666/|r  " .. bankText
    if db.settings.showTotal and bankSynced then
        local total = bagCount + bankCount
        if total > 0 then
            rightText = rightText .. "  |cffaaaaaa(共 " .. tostring(total) .. ")|r"
        end
    end

    tooltip.__bbtAdded = true
    tooltip:AddDoubleLine("|cff66ccff已有库存|r", rightText, 1, 1, 1, 1, 1, 1)
end

local function ResolveItemIDFromTooltip(tooltip, data)
    if type(data) == "table" then
        local id = data.id
        if type(id) == "number" and not IsSecret(id) and id > 0 then
            return id
        end
        local fromDataLink = ExtractItemID(data.hyperlink)
        if fromDataLink then
            return fromDataLink
        end
    end
    if tooltip and tooltip.GetItem then
        local ok, _, link = pcall(tooltip.GetItem, tooltip)
        if ok then
            return ExtractItemID(link)
        end
    end
    return nil
end

local tooltipHooked = false

local function HookTooltips()
    if tooltipHooked then
        return
    end
    tooltipHooked = true

    local knownTooltips = { _G.GameTooltip, _G.ItemRefTooltip }
    for i = 1, #knownTooltips do
        EnsureTooltipClearHooks(knownTooltips[i])
    end

    if _G.TooltipDataProcessor
        and _G.TooltipDataProcessor.AddTooltipPostCall
        and _G.Enum and _G.Enum.TooltipDataType and _G.Enum.TooltipDataType.Item
    then
        _G.TooltipDataProcessor.AddTooltipPostCall(_G.Enum.TooltipDataType.Item, function(tooltip, data)
            if not IsSupportedTooltip(tooltip) then
                return
            end
            local itemID = ResolveItemIDFromTooltip(tooltip, data)
            if itemID then
                pcall(AppendCountToTooltip, tooltip, itemID)
            end
        end)
    else
        for i = 1, #knownTooltips do
            local tt = knownTooltips[i]
            if tt and tt.HookScript and tt:HasScript("OnTooltipSetItem") then
                tt:HookScript("OnTooltipSetItem", function(self)
                    local itemID = ResolveItemIDFromTooltip(self, nil)
                    if itemID then
                        pcall(AppendCountToTooltip, self, itemID)
                        self:Show()
                    end
                end)
            end
        end
    end
end

-------------------------------------------------------------------------------
-- 事件监听
-------------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local EVENTS = {
    "ADDON_LOADED",
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "BAG_UPDATE",
    "BAG_UPDATE_DELAYED",
    "BAG_CONTAINER_UPDATE",
    "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED",
    "PLAYERBANKSLOTS_CHANGED",
    "BANK_TABS_CHANGED",
}

for i = 1, #EVENTS do
    pcall(eventFrame.RegisterEvent, eventFrame, EVENTS[i])
end

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            InitDB()
            HookTooltips()
        end

    elseif event == "PLAYER_LOGIN" then
        InitDB()
        EnsureCharKey()
        HookTooltips()
        bagDirty = true
        ScanBags()

        local charData = GetCharData()
        if charData and not charData.bankSynced then
            Print("尚未缓存当前角色的离线银行数据，请打开一次银行以完成同步（输入 /bbt 查看命令）。")
        end

    elseif event == "PLAYER_ENTERING_WORLD" then
        EnsureCharKey()
        bagDirty = true

    elseif event == "BAG_UPDATE" then
        bagDirty = true
        if bankOpen then
            bankDirty = true
            ScheduleBankScan(0.05, true)
        end

    elseif event == "BAG_UPDATE_DELAYED" then
        bagDirty = true
        if bankOpen then
            bankDirty = true
            CancelPendingBankScan()
            ScanBank(true)
        end

    elseif event == "BAG_CONTAINER_UPDATE" then
        bagDirty = true
        if bankOpen then
            bankDirty = true
            ScheduleBankScan(0.05, true)
        end

    elseif event == "BANKFRAME_OPENED" then
        if IsWarbandOnlyBank() then
            return
        end
        bankOpen = true
        bankDirty = true
        -- 银行数据在 BANKFRAME_OPENED 后会异步到达，分阶段重试确保捕获完整数据
        ScanBank(true)
        ScheduleBankScan(0.15, true)
        if C_Timer and C_Timer.After then
            C_Timer.After(0.6, function()
                if bankOpen then
                    ScanBank(true)
                end
            end)
        end

    elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "BANK_TABS_CHANGED" then
        if bankOpen then
            bankDirty = true
            ScheduleBankScan(0.1, true)
        end

    elseif event == "BANKFRAME_CLOSED" then
        CancelPendingBankScan()
        bankOpen = false
        bankDirty = false
    end
end)

-------------------------------------------------------------------------------
-- 斜杠命令 (/bbt /bagbanktooltip)
-------------------------------------------------------------------------------
local function PrintStatus()
    InitDB()
    ScanBags()
    local charData = GetCharData()
    local bagKinds, bagTotal = CountMapStats(bagCounts)
    Print("状态：" .. (db.settings.enabled and "|cff00ff96已启用|r" or "|cffff5555已禁用|r")
        .. " | 0数量显示：" .. (db.settings.showZero and "开" or "关")
        .. " | 显示总计：" .. (db.settings.showTotal and "开" or "关"))
    Print(string.format("当前背包：%d 种 / %d 件物品", bagKinds, bagTotal))
    if charData and charData.bankSynced then
        local bankKinds, bankTotal = CountMapStats(charData.bank)
        local timeStr = (charData.bankUpdatedAt and charData.bankUpdatedAt > 0 and date)
            and date("%Y-%m-%d %H:%M:%S", charData.bankUpdatedAt)
            or "未知"
        Print(string.format("离线银行：%d 种 / %d 件物品（同步时间：%s）", bankKinds, bankTotal, timeStr))
    else
        Print("离线银行：|cff888888尚未同步（请打开一次银行）|r")
    end
    Print("命令：/bbt toggle (开关) | /bbt zero (切换显示0数量) | /bbt total (切换显示总计) | /bbt scan (立即扫描) | /bbt reset (清空银行缓存)")
end

SLASH_BAGBANKTOOLTIP1 = "/bbt"
SLASH_BAGBANKTOOLTIP2 = "/bagbanktooltip"
SlashCmdList["BAGBANKTOOLTIP"] = function(msg)
    InitDB()
    local cmd = tostring(msg or ""):lower():match("^%s*(%S*)")
    if cmd == "toggle" then
        db.settings.enabled = not db.settings.enabled
        Print(db.settings.enabled and "已启用 Tooltip 库存提示。" or "已禁用 Tooltip 库存提示。")
    elseif cmd == "zero" then
        db.settings.showZero = not db.settings.showZero
        Print(db.settings.showZero and "数量为 0 时：显示。" or "数量为 0 时：隐藏。")
    elseif cmd == "total" then
        db.settings.showTotal = not db.settings.showTotal
        Print(db.settings.showTotal and "末尾总计：显示。" or "末尾总计：隐藏。")
    elseif cmd == "scan" then
        ScanBags()
        local bagKinds, bagTotal = CountMapStats(bagCounts)
        if bankOpen then
            local ok = ScanBank(false)
            if ok then
                local charData = GetCharData()
                local bankKinds, bankTotal = CountMapStats(charData and charData.bank)
                Print(string.format("扫描完成：背包 %d 种/%d 件，银行 %d 种/%d 件。", bagKinds, bagTotal, bankKinds, bankTotal))
            else
                Print(string.format("背包已扫描（%d 种/%d 件），银行数据尚未就绪。", bagKinds, bagTotal))
            end
        else
            Print(string.format("背包已扫描（%d 种/%d 件）。银行未打开，保留已有离线缓存。", bagKinds, bagTotal))
        end
    elseif cmd == "reset" then
        local charData = GetCharData()
        if charData then
            charData.bank = {}
            charData.bankSynced = false
            charData.bankUpdatedAt = 0
            charData.bankSlots = 0
        end
        Print("已清空当前角色的离线银行缓存，请重新打开一次银行同步。")
    else
        PrintStatus()
    end
end
