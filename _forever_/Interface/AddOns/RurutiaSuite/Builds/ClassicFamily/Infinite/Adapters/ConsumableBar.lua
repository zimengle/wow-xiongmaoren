local _, ns = ...
if ns.Build.GetID() ~= "classic-infinite" then return end

local Adapter = ns.ConsumableBarAdapterBase.New("forever", "无限（Forever）")
Adapter.supportsCategoryEffects = true
Adapter.defaultMenuItemsPerLine = 10

function Adapter:GetPotionAlignment(anchor, bar)
    return ns.ConsumableBarAnchorResolver:GetPotionAlignment(anchor, bar)
end

local function Read(query, ...)
    if type(query) ~= "function" then return end
    local ok, a, b, c, d, e, f, g, h, i, j = pcall(query, ...)
    if ok then return a, b, c, d, e, f, g, h, i, j end
end

function Adapter:IsSecret(value)
    return type(issecretvalue) == "function" and issecretvalue(value)
end

function Adapter:PlainNumber(value)
    if not self:IsSecret(value) and type(value) == "number" then return value end
end

local COPPER = " |TInterface\\MoneyFrame\\UI-CopperIcon:12:12:0:0|t"
local SILVER = " |TInterface\\MoneyFrame\\UI-SilverIcon:12:12:0:0|t "
local GOLD = " |TInterface\\MoneyFrame\\UI-GoldIcon:12:12:0:0|t "
local SILVER_FORMAT = "%d" .. SILVER .. "%02d" .. COPPER
local GOLD_FORMAT = "%d" .. GOLD .. "%02d" .. SILVER .. "%02d" .. COPPER

local function AddPrice(tooltip, label, amount)
    if not amount or amount < 1 then return end
    local money
    if amount >= 10000 then
        money = GOLD_FORMAT:format(math.floor(amount / 10000), math.floor(amount / 100) % 100, amount % 100)
    elseif amount >= 100 then
        money = SILVER_FORMAT:format(math.floor(amount / 100), amount % 100)
    else
        money = math.floor(amount) .. COPPER
    end
    tooltip:AddDoubleLine(label, money, 1, 0.82, 0, 1, 1, 1)
end

local function CaptureSellPrice(tooltip, line)
    if Adapter:IsSecret(line.type) or line.type ~= Enum.TooltipDataLineType.SellPrice then return end
    local price = Adapter:PlainNumber(line.price)
    if not price or price <= 0 or Adapter:IsSecret(line.maxPrice) or (line.maxPrice or 0) > 0 then return end
    tooltip:GetProcessingTooltipInfo().vendorPrice = price
    return true
end

-- This per-item callback runs before global item post-calls append IDs.
local function AddItemPrices(tooltip)
    local info = tooltip:GetProcessingTooltipInfo()
    AddPrice(tooltip, "商人", info.vendorPrice)
    AddPrice(tooltip, "拍卖", info.auctionPrice)
    info.vendorPrice = nil
end

function Adapter:SetItemLink(tooltip, itemID)
    local api = _G.Auctionator and _G.Auctionator.API
    local v1 = api and api.v1
    local price = v1 and self:PlainNumber(Read(v1.GetAuctionPriceByItemID, "RurutiaSuite", itemID))
    local link = "item:" .. itemID
    if CreateBaseTooltipInfo and tooltip.ProcessInfo and tooltip.GetProcessingTooltipInfo
        and Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.SellPrice then
        local info = CreateBaseTooltipInfo("GetHyperlink", link)
        info.linePreCall = CaptureSellPrice
        info.tooltipPostCall = AddItemPrices
        info.auctionPrice = price
        if tooltip:ProcessInfo(info) then return end
    end
    tooltip:SetHyperlink(link)
    AddPrice(tooltip, "拍卖", price)
end

function Adapter:ShouldAurasBeSecret()
    local check = C_Secrets and C_Secrets.ShouldAurasBeSecret
    if type(check) ~= "function" then return false end
    local value = Read(check)
    return self:IsSecret(value) or value ~= false
end

function Adapter:GetHelpfulAura(index)
    local query = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    local id, expiration
    if type(query) == "function" then
        local ok, aura = pcall(query, "player", index, "HELPFUL")
        if not ok or self:IsSecret(aura) then return nil, nil, "unknown" end
        if aura == nil then return nil, nil, "end" end
        if type(aura) ~= "table" then return nil, nil, "unknown" end
        id, expiration = aura.spellId, aura.expirationTime
    elseif type(UnitAura) == "function" then
        local ok, name, _, _, _, _, time, _, _, _, spellID = pcall(UnitAura, "player", index, "HELPFUL")
        if not ok or self:IsSecret(name) then return nil, nil, "unknown" end
        if name == nil then return nil, nil, "end" end
        id, expiration = spellID, time
    end
    id = self:PlainNumber(id)
    return self:PlainNumber(expiration), id, id and "aura" or "unknown"
end

function Adapter:GetCarriedCount(itemID, charges)
    local count = Read(C_Item and C_Item.GetItemCount, itemID, false, charges == true, false, false)
    if not self:IsSecret(count) and count == nil then
        count = Read(GetItemCount, itemID, false, charges == true)
    end
    return self:PlainNumber(count)
end

function Adapter:GetItemCount(itemID, charges)
    return self:GetCarriedCount(itemID, charges) or 0
end

local function HasCarriedItem(self, itemIDs, eligible)
    local bags = C_Container
    if bags and type(bags.GetContainerNumSlots) == "function" and type(bags.GetContainerItemID) == "function" then
        local lastBag = math.max(NUM_TOTAL_EQUIPPED_BAG_SLOTS or 0, NUM_BAG_SLOTS or 4)
        for bag = 0, lastBag do
            local slots = self:PlainNumber(Read(bags.GetContainerNumSlots, bag)) or 0
            for slot = 1, slots do
                local id = self:PlainNumber(Read(bags.GetContainerItemID, bag, slot))
                if id and itemIDs[id] and eligible(id) then return true end
            end
        end
    else
        for id in pairs(itemIDs) do
            if (self:GetCarriedCount(id) or 0) > 0 and eligible(id) then return true end
        end
    end
    return false
end

function Adapter:HasCarriedFood(itemIDs)
    local level = self:PlainNumber(Read(UnitLevel, "player")) or 0
    return HasCarriedItem(self, itemIDs, function(id) return itemIDs[id] <= level end)
end

function Adapter:HasCarriedPoison(itemIDs)
    local usable = C_Item and C_Item.IsUsableItem or IsUsableItem
    return HasCarriedItem(self, itemIDs, function(id)
        if type(usable) ~= "function" then return true end
        local value = Read(usable, id)
        return not self:IsSecret(value) and value == true
    end)
end

function Adapter:GetActiveTalentGroup()
    local group = self:PlainNumber(Read(C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup))
    if not group or group < 1 then group = self:PlainNumber(Read(GetActiveTalentGroup)) end
    if group and group >= 1 then return group end
    -- Clients without a talent-group API have a single binding namespace.
    if not (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup) and not GetActiveTalentGroup then return 1 end
end

function Adapter:IsRogue()
    local _, class = Read(UnitClass, "player")
    return not self:IsSecret(class) and class == "ROGUE"
end

function Adapter:SupportsTalentGroupEvent()
    local check = C_EventUtils and C_EventUtils.IsEventValid
    if type(check) ~= "function" then return true end
    local value = Read(check, "ACTIVE_TALENT_GROUP_CHANGED")
    return not self:IsSecret(value) and value == true
end

function Adapter:GetEquippedWeapon(slot)
    local ok, itemID = pcall(GetInventoryItemID, "player", slot)
    if not ok or self:IsSecret(itemID) then return end
    if itemID == nil then return false end
    itemID = self:PlainNumber(itemID)
    if not itemID then return end
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local _, _, _, _, _, class = Read(instant, itemID)
    class = self:PlainNumber(class)
    if class and class ~= 2 then return false end -- Weapon class; exclude shields and held items.
    if slot == 17 and not class then return end
    local guid
    if ItemLocation and C_Item and type(C_Item.GetItemGUID) == "function" then
        guid = Read(C_Item.GetItemGUID, ItemLocation:CreateFromEquipmentSlot(slot))
    end
    if not self:IsSecret(guid) and type(guid) == "string" then return guid end
    return itemID
end

function Adapter:GetItemSpell(itemID)
    local name, id = Read(C_Item and C_Item.GetItemSpell, itemID)
    if not self:IsSecret(name) and not self:IsSecret(id) and name == nil and id == nil then
        name, id = Read(GetItemSpell, itemID)
    end
    if self:IsSecret(name) then name = nil end
    return name, self:PlainNumber(id)
end

function Adapter:GetItemName(itemID)
    local name = Read(C_Item and C_Item.GetItemInfo, itemID)
    if not self:IsSecret(name) and name == nil then name = Read(GetItemInfo, itemID) end
    if not self:IsSecret(name) and type(name) == "string" then return name end
end

function Adapter:GetInventoryItemID(slot)
    return self:PlainNumber(Read(GetInventoryItemID, "player", slot))
end

function Adapter:GetInventoryItemTexture(slot)
    return self:PlainNumber(Read(GetInventoryItemTexture, "player", slot))
end

function Adapter:GetItemIcon(itemID)
    local icon = self:PlainNumber(Read(C_Item and C_Item.GetItemIconByID, itemID))
    if icon then return icon end
    icon = self:PlainNumber(Read(GetItemIcon, itemID))
    if icon then return icon end
    local _, _, _, _, _, _, _, _, _, resolved = Read(GetItemInfo, itemID)
    return self:PlainNumber(resolved)
end

local function PlainCooldown(self, start, duration, enabled)
    if self:IsSecret(enabled) then return end
    return self:PlainNumber(start), self:PlainNumber(duration), enabled == false and 0 or enabled
end

function Adapter:GetInventoryCooldown(slot)
    return PlainCooldown(self, Read(GetInventoryItemCooldown, "player", slot))
end

function Adapter:GetItemCooldown(itemID)
    local query = C_Item and C_Item.GetItemCooldown or C_Container and C_Container.GetItemCooldown or GetItemCooldown
    return PlainCooldown(self, Read(query, itemID))
end

function Adapter:GetWeaponEnchantEvent()
    local event = "WEAPON_ENCHANT_CHANGED"
    local valid = Read(C_EventUtils and C_EventUtils.IsEventValid, event)
    if not self:IsSecret(valid) and valid == true then return event end
    return "UNIT_INVENTORY_CHANGED"
end

function Adapter:GetWeaponSlotEvent()
    local event = "WEAPON_SLOT_CHANGED"
    local valid = Read(C_EventUtils and C_EventUtils.IsEventValid, event)
    if not self:IsSecret(valid) and valid == true then return event end
end

local function EnchantRecord(self, id, milliseconds, icon)
    local time = self:PlainNumber(milliseconds)
    if time and time <= 0 then return false end
    return {id = self:PlainNumber(id), seconds = time and time / 1000, icon = self:PlainNumber(icon)}
end

-- Each channel is a record, false (confirmed absent), or nil (unreadable).
-- Forever can put poisons and temporary oils/stones on the same weapon.
function Adapter:ReadWeaponEnchantments(slot)
    local query = C_Item and C_Item.GetWeaponEnchantInfo
    if type(query) == "function" then
        local types, slots = Enum and Enum.ItemEnchantType, Enum and Enum.WeaponSlot
        local temporaryType = types and types.Temporary or 2
        local imbueType = types and types.Imbue
        local weaponSlot = slots and (slot == 16 and slots.MainHand or slots.OffHand) or slot - 16
        local list = Read(query, weaponSlot)
        if self:IsSecret(list) or type(list) ~= "table" then return nil, nil, imbueType ~= nil end
        local temporary, imbue, sawTemporary, sawImbue, unknown
        for _, entry in ipairs(list) do
            if self:IsSecret(entry) or type(entry) ~= "table" then
                unknown = true
            else
                local kind = self:PlainNumber(entry.enchantType)
                if kind == nil then
                    unknown = true
                elseif kind == temporaryType or kind == imbueType then
                    local record, present = nil, entry.hasEnchant
                    if not self:IsSecret(present) and type(present) == "boolean" then
                        record = false
                        if present then record = EnchantRecord(self, entry.enchantID, entry.timeLeft, entry.enchantIconID) end
                    end
                    if kind == temporaryType then temporary, sawTemporary = record, true
                    else imbue, sawImbue = record, true end
                end
            end
        end
        if not unknown and not sawTemporary then temporary = false end
        if imbueType and not unknown and not sawImbue then imbue = false end
        return temporary, imbue, imbueType ~= nil
    end
    local main, mainTime, _, mainID, off, offTime, _, offID = Read(GetWeaponEnchantInfo)
    local present, id, milliseconds
    if slot == 16 then present, id, milliseconds = main, mainID, mainTime
    else present, id, milliseconds = off, offID, offTime end
    if self:IsSecret(present) or type(present) ~= "boolean" then return end
    if not present then return false end
    return EnchantRecord(self, id, milliseconds)
end

function Adapter:ReadCategoryEnchant(slot, category)
    local temporary, imbue, separate = self:ReadWeaponEnchantments(slot)
    if separate and (category == "poison" or category == "imbue") then return imbue end
    return temporary
end

-- Prefer current structured tooltip data. Only called out of combat for a new
-- temporary enchant identity when its icon alone could not classify it.
function Adapter:GetWeaponTooltipLines(slot)
    local tooltip = Read(C_TooltipInfo and C_TooltipInfo.GetInventoryItem, "player", slot)
    if self:IsSecret(tooltip) or type(tooltip) ~= "table" then return end
    local lines = tooltip.lines
    if self:IsSecret(lines) or type(lines) ~= "table" then return end
    return lines
end


-- Native display owns only the remaining-duration label. Never read the
-- native aura's identity, duration, text or visibility from Lua.
local NATIVE_CAT_ITEM, NATIVE_CAT_AURA = 277493, 1302303
local NATIVE_CATEGORIES = {"flask", "elixir"}
local CAT_FILTER = {[NATIVE_CAT_AURA] = true}

local function NativeTextOptions()
    local rounding = Enum and Enum.NumericRuleFormatRounding
    local bindingProperty = Enum and Enum.DurationTextBindingProperty
    if not (rounding and bindingProperty and C_StringUtil and C_StringUtil.CreateNumericRuleFormatter
        and C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor
        and AuraContainerSortMethod and AuraContainerSortMethod.ExpirationOnly) then return end
    local formatter = C_StringUtil.CreateNumericRuleFormatter()
    formatter:SetBreakpoints({
        {threshold=0, step=1, rounding=rounding.Nearest, format="%d"},
        {threshold=60, format="%dm", components={{div=60, step=1, rounding=rounding.Nearest}}},
        {threshold=3600, format="%dh", components={{div=3600, step=1, rounding=rounding.Nearest}}},
    })
    local color = C_CurveUtil.CreateColorCurve()
    color:AddPoint(0, CreateColor(0, 1, 0, 1))
    color:AddPoint(1, CreateColor(0, 1, 0, 1))
    return {textFormatter=formatter, textColor={curve=color, property=bindingProperty.RemainingDuration}}
end

local function NativeContainerCleanup(container)
    -- Frame ownership also releases the engine-side event registrations.
    pcall(container.SetEnabled, container, false)
    pcall(container.Hide, container)
end

local function DetachNativeText(module, state)
    if not state then return end
    for _, slot in pairs(state.slots) do
        if slot.button then slot.button._rsNativeBuffText = nil end
    end
    if state.owned then
        module:ReleaseFrame(state.container)
        state.owned, state.shown = false, false
    end
end

function Adapter:DisableNativeAuraTexts(module)
    for _, state in pairs(module.nativeAuraTexts or {}) do DetachNativeText(module, state) end
    module.nativeAuraItemFilters = nil
end

local function EnsureNativeContainer(module, key, parent)
    local states = module.nativeAuraTexts
    if not states then states = {}; module.nativeAuraTexts = states end
    local state = states[key]
    if not parent then
        DetachNativeText(module, state)
        return
    end
    if not state then
        state = {slots={}}
        states[key] = state
        local container = module:CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate",
            NativeContainerCleanup, "ConsumableBar native aura text " .. key)
        state.container, state.owned = container, true
        container:EnableMouse(false)
        container:SetEnabled(false)
        container:SetUnit("player")
    elseif not state.owned then
        module:OwnFrame(state.container, NativeContainerCleanup, "ConsumableBar native aura text " .. key)
        state.owned = true
    end
    local container = state.container
    if state.parent ~= parent then
        container:SetParent(parent)
        container:ClearAllPoints()
        container:SetAllPoints(parent)
        state.parent = parent
    end
    local level = parent:GetFrameLevel()
    if state.level ~= level then
        container:SetFrameLevel(level + 5)
        state.level = level
    end
    return state
end

local function BindNativeSlot(module, state, key, button, filter, font)
    local slot = state.slots[key]
    local container = state.container
    if not button or not filter or not next(filter) then
        if slot and slot.enabled then
            container:SetAuraSlotEnabled(key, false)
            slot.enabled = false
            if slot.button then slot.button._rsNativeBuffText = nil end
        end
        return
    end
    if not slot then
        slot = {}
        state.slots[key] = slot
        local added = container:AddAuraSlot(key, "HELPFUL", {
            candidateFilters={includeSpellIDs=filter},
            sortMethod=AuraContainerSortMethod.ExpirationOnly,
            initializeFrame=function(auraButton)
                auraButton:EnableMouse(false)
                local text = auraButton:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                text:SetPoint("CENTER", button.icon, "CENTER", 1, 0)
                text:SetJustifyH("CENTER")
                text:SetTextColor(0, 1, 0)
                text:SetShadowOffset(0, 0)
                text:SetFont(font, 12, "OUTLINE")
                auraButton:SetDurationText(text, module.nativeAuraTextOptions)
                slot.text = text
            end,
        })
        assert(added and slot.text, "ConsumableBar native slot unavailable")
        slot.button, slot.filter, slot.font, slot.enabled = button, filter, font, true
    else
        if slot.button ~= button then
            if slot.button then slot.button._rsNativeBuffText = nil end
            slot.text:ClearAllPoints()
            slot.text:SetPoint("CENTER", button.icon, "CENTER", 1, 0)
            slot.button = button
        end
        if slot.filter ~= filter then
            container:SetAuraSlotCandidateFilters(key, {includeSpellIDs=filter})
            slot.filter = filter
        end
        if slot.font ~= font then
            slot.text:SetFont(font, 12, "OUTLINE")
            slot.font = font
        end
        if not slot.enabled then
            container:SetAuraSlotEnabled(key, true)
            slot.enabled = true
        end
    end
    button._rsNativeBuffText = true
end

local function ShowNativeContainer(state)
    if not state.shown then
        state.container:SetEnabled(true)
        state.container:Show()
        state.shown = true
    end
end

local function ItemFilter(module, item)
    if not item then return end
    module.nativeAuraItemFilters = module.nativeAuraItemFilters or {}
    local cached = module.nativeAuraItemFilters[item]
    if cached ~= nil then return cached or nil end
    local filter = {}
    if item.buffID then filter[item.buffID] = true end
    for _, id in ipairs(item.buffIDs or {}) do filter[id] = true end
    module.nativeAuraItemFilters[item] = next(filter) and filter or false
    return module.nativeAuraItemFilters[item] or nil
end

local function SyncNativeSingle(module, key, button, filter, font)
    local state = EnsureNativeContainer(module, key, button and filter and next(filter) and button)
    if not state then return end
    BindNativeSlot(module, state, "duration", button, filter, font)
    ShowNativeContainer(state)
end

local function SyncNativeMenu(module, key, entry, font)
    local state
    if entry and entry.toggle.customInfo then
        for _, button in ipairs(entry.buttons) do
            if ItemFilter(module, button.customInfo) then
                state = EnsureNativeContainer(module, key, entry.menu)
                break
            end
        end
    end
    if not state then
        DetachNativeText(module, module.nativeAuraTexts and module.nativeAuraTexts[key])
        return
    end
    -- One engine container per menu; slots grow only with the existing
    -- physical button pool and never with elapsed time or aura instances.
    for index, button in ipairs(entry.buttons) do
        BindNativeSlot(module, state, tostring(index), button, ItemFilter(module, button.customInfo), font)
    end
    ShowNativeContainer(state)
end

function Adapter:SyncNativeAuraTexts(module, font)
    if self:IsInCombat() or module.nativeAuraUnavailable or not module:CanRun() then return end
    if module.previewMode or not module:ShouldRunLive() then
        self:DisableNativeAuraTexts(module)
        return
    end
    local other = module.groupFrames and module.groupFrames.other
    local menus = other and other.flyouts
    if not module.nativeAuraTextOptions then
        local ok, options = pcall(NativeTextOptions)
        if not ok or not options then module.nativeAuraUnavailable = true; return end
        module.nativeAuraTextOptions = options
    end
    local ok = pcall(function()
        for _, key in ipairs(NATIVE_CATEGORIES) do
            local entry = menus and menus[key]
            local toggle = entry and entry.toggle
            SyncNativeSingle(module, key, toggle and toggle.customInfo and toggle,
                module.categoryBuffIDs[key], font)
            SyncNativeMenu(module, key .. "Menu", entry, font)
        end
        local entry = menus and menus.scroll
        local toggle = entry and entry.toggle
        local info = toggle and toggle.customInfo
        local nativeScroll
        if info then
            local remembered = module:GetRememberedItemID("scroll")
            local selected = not remembered and not self:ShouldAurasBeSecret()
                and module:GetActiveCategoryItem(info.choices, "scroll")
            -- Preserve the existing weapon-enchant timer for every other
            -- scroll. Never guess which secret aura expires before an enchant.
            if remembered == NATIVE_CAT_ITEM or selected and selected.itemID == NATIVE_CAT_ITEM then
                nativeScroll = toggle
            end
        end
        SyncNativeSingle(module, "scroll", nativeScroll, CAT_FILTER, font)
        local cat
        for _, choice in ipairs(entry and entry.buttons or {}) do
            local info = choice.customInfo
            if info and info.itemID == NATIVE_CAT_ITEM and info.buffID == NATIVE_CAT_AURA then
                cat = choice
                break
            end
        end
        SyncNativeSingle(module, "cat", cat, CAT_FILTER, font)
    end)
    if not ok then
        -- Do not leave duplicate/stale text if the native setup is unavailable.
        self:DisableNativeAuraTexts(module)
        module.nativeAuraUnavailable = true
    end
end

ns.ConsumableBarAdapter = Adapter
