local _, ns = ...

if not (ns.Build and ns.Build.IsFamily and ns.Build.IsFamily("classic")
    and ns.Build.HasModule and ns.Build.HasModule("ExtraTools")) then return end

local buildId = ns.Build.GetID()

local Adapter = {
    family = "classic",
    buildId = buildId,
    features = {
        guildInviteMenu = buildId == "classic-infinite",
        editMode = false,
        detailsNumberFix = false,
        bigWigsDungeonNames = false,
        tinyInspect = false,
        minimapVolume = buildId == "classic-infinite",
        addonCompartment = false,
        minimapEventButton = buildId == "classic-infinite" or (buildId == "classic-titan"
            and type(_G.GetCurrentRegion) == "function" and _G.GetCurrentRegion() == 5),
        backpack = buildId == "classic-infinite",
        bagKeyring = buildId == "classic-infinite",
        endCaps = buildId == "classic-infinite",
        lfgTools = true,
        celestialBar = buildId == "classic-cata-legacy" or buildId == "classic-mists",
        fastLoot = buildId == "classic-infinite",
        lootSparkles = buildId == "classic-infinite",
        windowDrag = buildId == "classic-infinite",
        merchantExpansion = buildId == "classic-infinite",
        knownRecipeTint = buildId == "classic-infinite",
    },
}

function Adapter:GetMinimapEventButton()
    return self.features.minimapEventButton and _G.MinimapBackdrop
        and _G.MinimapBackdrop.ExternalEventURLButton or nil
end

function Adapter:GetLootSparkleCVar(name)
    local get = _G.C_CVar and _G.C_CVar.GetCVar or _G.GetCVar
    if type(get) ~= "function" then return nil end
    local ok, value = pcall(get, name)
    if ok and value ~= nil then return tostring(value) end
end

function Adapter:SetLootSparkleCVar(name, value)
    local set = _G.C_CVar and _G.C_CVar.SetCVar or _G.SetCVar
    if type(set) ~= "function" then return false end
    local ok = pcall(set, name, value)
    return ok and self:GetLootSparkleCVar(name) == tostring(value)
end


local function IsLoaded(name)
    local addons = _G.C_AddOns
    local callback = addons and addons.IsAddOnLoaded or _G.IsAddOnLoaded
    if type(callback) ~= "function" then return false end
    local ok, loaded = pcall(callback, name)
    return ok and loaded and true or false
end

local function GetMinimapVolumeIntegration()
    local integration = ns.ExtraToolsEllesmereMinimapIntegration
    return type(integration) == "table" and integration or nil
end

function Adapter:ActivateMinimapVolume(module)
    local integration = GetMinimapVolumeIntegration()
    if not integration or type(integration.Activate) ~= "function" then return false, false end
    return integration:Activate(module)
end

function Adapter:DeactivateMinimapVolume(module)
    local integration = GetMinimapVolumeIntegration()
    if not integration or type(integration.Deactivate) ~= "function" then return false end
    return integration:Deactivate(module)
end

function Adapter:ShouldRefreshMinimapVolumeForAddon(addonName)
    local integration = GetMinimapVolumeIntegration()
    return integration and type(integration.ShouldRefreshForAddon) == "function"
        and integration:ShouldRefreshForAddon(addonName) or false
end

function Adapter:IsInCombat()
    return type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() and true or false
end

function Adapter:IsAddOnLoaded(name)
    return IsLoaded(name)
end

function Adapter:GetLFGDefaultPosition()
    if self.buildId == "classic-infinite" and ns.InfiniteUsesNativeLayout then
        return -76, -220
    end
end

function Adapter:IsTopBarMicroMenuActive()
    local runtime = ns.Runtime
    local topBar = runtime and runtime.GetModule and runtime:GetModule("TopBar") or nil
    return topBar ~= nil and type(topBar.IsMicroMenuTakeoverActive) == "function"
        and topBar:IsMicroMenuTakeoverActive() == true
end

function Adapter:GetMicroMenuFrame()
    -- Forever owns decorative art on MicroMenu itself; it may be reparented
    -- independently of the legacy container by the action-bar layout.
    if buildId == "classic-infinite" then return _G.MicroMenu or _G.MicroMenuContainer end
    return _G.MicroMenuContainer or _G.MicroMenu
end

function Adapter:GetMicroMenuContentFrame()
    return _G.MicroMenu
end

function Adapter:CanSellJunk()
    if buildId == "classic-infinite" then
        local bags = _G.C_Container
        return bags and type(bags.GetContainerNumSlots) == "function"
            and type(bags.GetContainerItemInfo) == "function" and type(bags.GetContainerItemQuestInfo) == "function"
            and type(bags.UseContainerItem) == "function" or false
    end
    return _G.C_MerchantFrame and type(_G.C_MerchantFrame.SellAllJunkItems) == "function" or false
end

local function AtMerchant()
    local interaction = _G.C_PlayerInteractionManager
    local kind = _G.Enum and _G.Enum.PlayerInteractionType
    if interaction and interaction.IsInteractingWithNpcOfType and kind and kind.Merchant then
        return interaction.IsInteractingWithNpcOfType(kind.Merchant)
    end
    return _G.MerchantFrame and _G.MerchantFrame:IsShown()
end

local function IsSellableGrey(bags, bag, slot)
    local item = bags.GetContainerItemInfo(bag, slot)
    if not item or item.quality ~= 0 or item.hasNoValue ~= false or item.isLocked ~= false or item.hasLoot then
        return false
    end
    local quest = bags.GetContainerItemQuestInfo(bag, slot)
    if not quest or quest.isQuestItem or (quest.questID and quest.questID ~= 0) then return false end
    local purchase = bags.GetContainerItemPurchaseInfo and bags.GetContainerItemPurchaseInfo(bag, slot, false)
    return not (purchase and purchase.refundSeconds and purchase.refundSeconds > 0)
end

function Adapter:SellJunk(owner)
    if not self:CanSellJunk() then return nil end
    if buildId ~= "classic-infinite" then
        _G.C_MerchantFrame.SellAllJunkItems()
        return "sync"
    end
    if owner._junkSale or ns.ExtraToolsProviderRegistry:ExternalAutoSellsJunk() then return nil end

    local bags, bag, slot, soldAny = _G.C_Container, 0, nil, false
    local function finishSale()
        owner._junkSale = nil
        if type(owner.OnMerchantJunkSaleFinished) == "function" then
            owner:OnMerchantJunkSaleFinished(soldAny)
        end
    end
    local function sellNext()
        if ns.ExtraToolsProviderRegistry:ExternalAutoSellsJunk() or not AtMerchant() or self:IsInCombat()
            or (_G.GetCursorInfo and _G.GetCursorInfo()) then
            finishSale()
            return
        end
        while bag <= (_G.NUM_BAG_SLOTS or 4) do
            if slot == nil then
                slot = bags.GetContainerNumSlots(bag)
                if bag > 0 and bags.GetContainerNumFreeSlots then
                    local _, family = bags.GetContainerNumFreeSlots(bag)
                    if family and family ~= 0 then slot = 0 end
                end
            end
            while slot > 0 do
                local current = slot
                slot = slot - 1
                if IsSellableGrey(bags, bag, current) then
                    soldAny = true
                    owner._saleRequestedThisVisit = true
                    bags.UseContainerItem(bag, current)
                    if owner._junkSale == sellNext then owner:RequestRefresh("merchant-junk", sellNext, 0.15) end
                    return
                end
            end
            bag, slot = bag + 1, nil
        end
        finishSale()
    end
    owner._junkSale = sellNext
    owner:RequestRefresh("merchant-junk", sellNext, 0)
    return "async"
end

function Adapter:CanAutoRepair()
    return type(_G.CanMerchantRepair) == "function"
        and type(_G.GetRepairAllCost) == "function"
        and type(_G.RepairAllItems) == "function"
end

function Adapter:IsMerchantOpen()
    local interaction = _G.C_PlayerInteractionManager
    local kind = _G.Enum and _G.Enum.PlayerInteractionType
    if interaction and interaction.IsInteractingWithNpcOfType and kind and kind.Merchant then
        return interaction.IsInteractingWithNpcOfType(kind.Merchant) and true or false
    end
    if _G.MerchantFrame and type(_G.MerchantFrame.IsShown) == "function" then
        return _G.MerchantFrame:IsShown() and true or false
    end
    return true
end

function Adapter:GetRepairState()
    if not self:CanAutoRepair() then return false, 0, false, nil, false end
    local canMerchant = _G.CanMerchantRepair() and true or false
    local cost, canRepair = _G.GetRepairAllCost()
    local money = type(_G.GetMoney) == "function" and tonumber(_G.GetMoney()) or nil
    local canGuild = type(_G.IsInGuild) == "function" and _G.IsInGuild() == true
        and type(_G.CanGuildBankRepair) == "function" and _G.CanGuildBankRepair() == true
    return canMerchant, tonumber(cost) or 0, canRepair and true or false, money, canGuild
end

function Adapter:PerformRepair(useGuildBank)
    if not self:CanAutoRepair() then return false end
    _G.RepairAllItems(useGuildBank == true)
    return true
end

function Adapter:IsRepairRejectionError(errorType, message)
    if errorType ~= nil then
        if errorType == _G.LE_GAME_ERR_GUILD_NOT_ENOUGH_MONEY
            or errorType == _G.LE_GAME_ERR_GUILD_PERMISSIONS
            or errorType == _G.LE_GAME_ERR_NOT_ENOUGH_MONEY then
            return true
        end
    end
    if type(message) == "string" and message ~= "" then
        if message == _G.ERR_GUILD_NOT_ENOUGH_MONEY or message == _G.ERR_NOT_ENOUGH_MONEY then
            return true
        end
    end
    return false
end

function Adapter:FormatMoney(copper)
    copper = math.max(0, math.floor(tonumber(copper) or 0))
    local formatter = (_G.C_CurrencyInfo and _G.C_CurrencyInfo.GetCoinTextureString) or _G.GetCoinTextureString
    if type(formatter) == "function" then
        local ok, text = pcall(formatter, copper)
        if ok and type(text) == "string" and text ~= "" then return text end
    end
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local bronze = copper % 100
    if gold > 0 then return ("%d金%d银%d铜"):format(gold, silver, bronze) end
    if silver > 0 then return ("%d银%d铜"):format(silver, bronze) end
    return ("%d铜"):format(bronze)
end

function Adapter:IsLootApiSupported()
    return self.features.fastLoot == true
        and type(_G.GetNumLootItems) == "function"
        and type(_G.GetLootSlotInfo) == "function"
        and type(_G.LootSlot) == "function"
        and type(_G.GetCVarBool) == "function"
        and type(_G.IsModifiedClick) == "function"
end

function Adapter:GetNumLootItems()
    return _G.GetNumLootItems()
end

function Adapter:GetLootSlotInfo(slot)
    return _G.GetLootSlotInfo(slot)
end

function Adapter:GetLootSlotType(slot)
    if type(_G.GetLootSlotType) ~= "function" then return nil end
    local ok, slotType = pcall(_G.GetLootSlotType, slot)
    if ok then return slotType end
    return nil
end

local function IsSecretLootValue(value)
    local check = _G.issecretvalue
    return type(check) == "function" and check(value) == true
end

local function ReadLootMethod(query)
    if type(query) ~= "function" then return end
    local ok, method = pcall(query)
    if not ok or IsSecretLootValue(method) then return end
    if type(method) == "number" or (type(method) == "string" and method ~= "") then return method end
end

-- 只看分配方式，不依赖可能受限的 partyID/raidID。每批重新读取，避免沿用上次分配规则。
function Adapter:GetMasterLootThreshold()
    local grouped = false
    if type(_G.IsInGroup) == "function" then
        local okGroup, inGroup = pcall(_G.IsInGroup)
        if okGroup and not IsSecretLootValue(inGroup) then
            if inGroup == false then return nil end
            grouped = inGroup == true
        end
    end
    local partyInfo = _G.C_PartyInfo
    local method = ReadLootMethod(partyInfo and partyInfo.GetLootMethod) or ReadLootMethod(_G.GetLootMethod)
    -- 已组队但新旧接口均不可读时，绿装及以上暂交原生窗口，下一批自动恢复。
    if method == nil then return grouped and 2 or nil end
    local enum = _G.Enum and _G.Enum.LootMethod
    local masterEnum = enum and enum.Masterlooter
    local isMaster = (masterEnum ~= nil and method == masterEnum) or method == "master" or method == 2
    if not isMaster then return nil end
    if type(_G.GetLootThreshold) == "function" then
        local okThreshold, threshold = pcall(_G.GetLootThreshold)
        if okThreshold and type(threshold) == "number" and not IsSecretLootValue(threshold) then
            return threshold
        end
    end
    -- 团长分配已激活但门槛读取失败时保守按绿装门槛（2）放行给原生窗口手点。
    return 2
end

function Adapter:LootSlot(slot)
    return _G.LootSlot(slot)
end

function Adapter:GetTime()
    if type(_G.GetTime) == "function" then
        local ok, now = pcall(_G.GetTime)
        if ok and type(now) == "number" then return now end
    end
    return 0
end

function Adapter:IsLootStopError(errorType, message)
    if errorType ~= nil then
        local invFullCode = _G.LE_GAME_ERR_INV_FULL
        if invFullCode ~= nil and errorType == invFullCode then return true end
        if type(_G.GetGameMessageInfo) == "function" then
            local ok, errorName = pcall(_G.GetGameMessageInfo, errorType)
            if ok and errorName == "ERR_INV_FULL" then return true end
        end
    end
    if type(message) == "string" and message ~= "" then
        local invFullText = _G.ERR_INV_FULL
        if type(invFullText) == "string" and invFullText ~= "" and message == invFullText then
            return true
        end
    end
    return false
end

function Adapter:CanControlSystemAutoLoot()
    local cvarApi = _G.C_CVar
    local getter = (cvarApi and cvarApi.GetCVarBool) or _G.GetCVarBool
    local setter = (cvarApi and cvarApi.SetCVar) or _G.SetCVar
    return type(getter) == "function" and type(setter) == "function"
end

function Adapter:GetAutoLootState()
    local cvarApi = _G.C_CVar
    local getter = (cvarApi and cvarApi.GetCVarBool) or _G.GetCVarBool
    if type(getter) ~= "function" then return false end
    local ok, value = pcall(getter, "autoLootDefault")
    return ok and value == true or false
end

function Adapter:SetAutoLootState(enabled)
    local cvarApi = _G.C_CVar
    local setter = (cvarApi and cvarApi.SetCVar) or _G.SetCVar
    if type(setter) ~= "function" then return false, self:GetAutoLootState() end
    local wanted = enabled == true
    local ok = pcall(setter, "autoLootDefault", wanted and "1" or "0")
    local current = self:GetAutoLootState()
    return ok and current == wanted, current
end

-- 只读转发 Integrations 的判定结果：第三方插件名与运行态判断都不在本文件里。
function Adapter:GetFastLootConflict()
    local registry = ns.ExtraToolsProviderRegistry
    if type(registry) ~= "table" or type(registry.GetFastLootOwner) ~= "function" then return nil end
    return registry:GetFastLootOwner()
end

-- 与 Leatrix Plus 相同的窄防护：TSM 分解按钮显示但未就绪时不提交拾取；
-- 未安装 TSM 或无该按钮时返回 false，不影响快速拾取。
function Adapter:IsDestroyButtonBlocked()
    local button = _G.TSMDestroyBtn
    if type(button) ~= "table" and type(button) ~= "userdata" then return false end
    if type(button.IsShown) ~= "function" or type(button.GetButtonState) ~= "function" then return false end
    local okShown, shown = pcall(button.IsShown, button)
    if not okShown or shown ~= true then return false end
    local okState, state = pcall(button.GetButtonState, button)
    return okState and state == "DISABLED" or false
end

function Adapter:GetBackpackFrame()
    return _G.BagsBar or _G.MainMenuBarBackpackButton
end

function Adapter:GetEndCapFrames()
    local caps = _G.MainActionBar and _G.MainActionBar.EndCaps
    return caps and caps.LeftEndCap, caps and caps.RightEndCap
end

function Adapter:GetRootFrame()
    return _G.UIParent
end

function Adapter:GetTooltip()
    return _G.GameTooltip
end

function Adapter:IsShown(frame)
    return frame and type(frame.IsShown) == "function" and frame:IsShown() and true or false
end

function Adapter:Show(frame)
    return frame and type(frame.Show) == "function" and pcall(frame.Show, frame) or false
end

function Adapter:Hide(frame)
    return frame and type(frame.Hide) == "function" and pcall(frame.Hide, frame) or false
end

local function IsInPvPInstance()
    if type(_G.IsInInstance) == "function" then
        local ok, _, instanceType = pcall(_G.IsInInstance)
        if ok and (instanceType == "pvp" or instanceType == "arena") then return true end
    end
    -- The final player in a finished battleground can have index 0.
    if type(_G.UnitInBattleground) == "function" and _G.UnitInBattleground("player") then return true end
    local pvp = _G.C_PvP
    return pvp ~= nil and (
        (type(pvp.IsBattleground) == "function" and pvp.IsBattleground())
        or (type(pvp.IsArena) == "function" and pvp.IsArena())
    ) or false
end

local function IsLFGCategoryActive(category)
    if not category then return false end
    if type(_G.IsLFGModeActive) == "function" then
        return _G.IsLFGModeActive(category) == true
    end
    if type(_G.GetLFGMode) == "function" then
        local mode = _G.GetLFGMode(category)
        return mode == "lfgparty" or mode == "abandonedInDungeon"
    end
    return false
end

local function MatchmadeCategory()
    if IsInPvPInstance() then return nil, true end
    if type(_G.IsInGroup) ~= "function" or not _G.IsInGroup(_G.LE_PARTY_CATEGORY_INSTANCE or 2)
        or type(_G.IsPartyLFG) ~= "function" or not _G.IsPartyLFG() then
        return nil, false
    end
    local dungeon, raid = _G.LE_LFG_CATEGORY_LFD, _G.LE_LFG_CATEGORY_RF
    if IsLFGCategoryActive(dungeon) then return dungeon, false end
    if IsLFGCategoryActive(raid) then return raid, false end
    return nil, false
end

function Adapter:IsInInstanceParty()
    -- The second result also lets previews and move mode stay hidden in PvP.
    local category, inPvP = MatchmadeCategory()
    return category ~= nil, inPvP
end

function Adapter:Print(message)
    if type(ns.Print) == "function" then ns.Print(message) return end
    print("|cff00ff00<露露的副本助手>|r " .. tostring(message))
end

function Adapter:PerformLFGAction(action)
    local matched = MatchmadeCategory()
    if not matched then return false end
    if action == "leave" then
        local party = _G.C_PartyInfo
        local category = _G.LE_PARTY_CATEGORY_INSTANCE or 2
        if party and type(party.LeaveParty) == "function" then
            return pcall(party.LeaveParty, category)
        end
        if type(_G.LeaveParty) == "function" then return pcall(_G.LeaveParty, category) end
        if party and type(party.ConfirmLeaveParty) == "function" then
            return pcall(party.ConfirmLeaveParty, category)
        end
        return false
    end
    if action == "teleport" and type(_G.LFGTeleport) == "function" then
        local raid = matched == _G.LE_LFG_CATEGORY_RF
        if not raid and type(_G.IsInLFGDungeon) == "function" then
            local ok, inside = pcall(_G.IsInLFGDungeon)
            if ok then return pcall(_G.LFGTeleport, inside == true) end
        end
        if type(_G.IsInInstance) == "function" then
            local ok, inside, instanceType = pcall(_G.IsInInstance)
            if ok then return pcall(_G.LFGTeleport, inside == true and instanceType == (raid and "raid" or "party")) end
        end
    end
    return false
end

function Adapter:GetFontPath()
    if ns.Font and type(ns.Font.GetInterfaceFontPath) == "function" then
        return ns.Font:GetInterfaceFontPath()
    end
    return "Interface\\AddOns\\RurutiaSuite\\Media\\Fonts\\Rurutia.ttf"
end

function Adapter:GetFrameTopRightOffset(frame)
    local root = _G.UIParent
    if not frame or type(frame.GetRight) ~= "function" or type(frame.GetTop) ~= "function"
        or not root or type(root.GetRight) ~= "function" or type(root.GetTop) ~= "function" then return nil end
    local right, top, rootRight, rootTop = frame:GetRight(), frame:GetTop(), root:GetRight(), root:GetTop()
    if type(right) ~= "number" or type(top) ~= "number" or type(rootRight) ~= "number"
        or type(rootTop) ~= "number" then return nil end
    return right - rootRight, top - rootTop
end

function Adapter:GetFrameTopOffset(frame)
    local root = _G.UIParent
    if not frame or type(frame.GetCenter) ~= "function" or type(frame.GetTop) ~= "function"
        or not root or type(root.GetCenter) ~= "function" or type(root.GetTop) ~= "function" then return nil end
    local center, top = frame:GetCenter(), frame:GetTop()
    local rootCenter, rootTop = root:GetCenter(), root:GetTop()
    if type(center) ~= "number" or type(top) ~= "number" or type(rootCenter) ~= "number"
        or type(rootTop) ~= "number" then return nil end
    return center - rootCenter, top - rootTop
end

function Adapter:IsCelestialSupported()
    return self.features.celestialBar
end

function Adapter:GetAltPowerState(preview)
    if preview then
        return { value = 50, maximum = 100, title = "特殊能量条", tooltip = "预览模式" }
    end
    if type(_G.GetUnitPowerBarInfo) ~= "function" or type(_G.GetUnitPowerBarStrings) ~= "function"
        or type(_G.UnitPower) ~= "function" or type(_G.UnitPowerMax) ~= "function" then return nil end
    local ok, barId = pcall(_G.GetUnitPowerBarInfo, "player")
    if not ok or not barId then return nil, "retry" end
    local stringsOk, name, tooltip = pcall(_G.GetUnitPowerBarStrings, "player")
    if not stringsOk then name, tooltip = nil, nil end
    local maximum = _G.UnitPowerMax("player", _G.ALTERNATE_POWER_INDEX) or 0
    if maximum <= 0 then return nil, "retry" end
    return {
        value = _G.UnitPower("player", _G.ALTERNATE_POWER_INDEX) or 0,
        maximum = maximum,
        title = type(name) == "string" and name or "特殊能量条",
        tooltip = type(tooltip) == "string" and tooltip or nil,
    }
end

function Adapter:GetNativeAltPowerFrame()
    return _G.PlayerPowerBarAlt
end

function Adapter:RefreshNativeAltPower(frame)
    if type(_G.UnitPowerBarAlt_UpdateAll) ~= "function" then return false end
    return pcall(_G.UnitPowerBarAlt_UpdateAll, frame)
end

function Adapter:GetPlayerClassColor()
    if type(_G.UnitClass) ~= "function" then return nil end
    local _, class = _G.UnitClass("player")
    return _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[class] or nil
end

-- Read the client preference on demand; RS never stores a second default.
function Adapter:GetBagSortState()
    local api = _G.C_Container
    if not api or type(api.GetSortBagsRightToLeft) ~= "function"
        or type(api.SetSortBagsRightToLeft) ~= "function" then
        return false, false, "当前客户端不支持原生整理方向设置。"
    end
    local ok, value = pcall(api.GetSortBagsRightToLeft)
    if not ok or type(value) ~= "boolean" then return false, false, "无法读取原生整理方向。" end
    local combat = self:IsInCombat()
    return value, not combat, combat and "战斗结束后可修改。"
        or "同步客户端的跨背包整理方向；开启为反向，关闭为正向。修改后请再整理背包，不改变格子显示顺序。"
end

function Adapter:SetBagSortEnabled(value)
    local before, mutable, reason = self:GetBagSortState()
    if not mutable then return false, reason end
    value = value and true or false
    if before == value then return true end
    local api = _G.C_Container
    local written = pcall(api.SetSortBagsRightToLeft, value)
    if not written then return false, "原生整理方向写入失败。" end
    -- The client commits this preference asynchronously (verified on Forever).
    -- The settings owner runs this readback once after the client has settled.
    return true, nil, function()
        local readOK, after = pcall(api.GetSortBagsRightToLeft)
        if readOK and after == value then return true end
        if self:IsInCombat() then return false, "整理方向未确认，脱战后请重新检查。" end
        pcall(api.SetSortBagsRightToLeft, before)
        return false, "原生整理方向未能修改，已尝试恢复。"
    end
end

ns.ExtraToolsAdapter = Adapter
ns.ExtraToolsClassicAdapter = Adapter
