-- 文件职责：消耗品启停、刷新和资源所有权；禁用释放运行索引与字体订阅。
local _, ns = ...

if not (ns.Build and ns.Build.HasModule and ns.Build.HasModule("ConsumableBar")) then return end

local Definition = ns.ConsumableBarDefinition
if type(Definition) ~= "table" or not ns.ConsumableBarButtons
    or not ns.ConsumableBarCooldown or not ns.ConsumableBarBuff then
    error("ConsumableBar Definition, Buttons, Cooldown, and Buff must load before Core.lua", 2)
end

local Adapter = Definition.ADAPTER
local Data = Definition.DATA

local function Call(target, method, ...)
    local callback = target and target[method]
    if type(callback) == "function" then return callback(target, ...) end
    return nil
end

local function HideFrame(frame)
    Call(frame, "Hide")
end

function Definition:GetOilScanner()
    if not self.oilScanner then
        self.oilScanner = self:CreateFrame("GameTooltip", "RSConsumableOilScanner", _G.UIParent,
            "GameTooltipTemplate", HideFrame, "ConsumableBar oil charges")
    end
    return self.oilScanner
end

-- Settings can inspect items with the runtime module disabled. This one UI
-- frame therefore outlives runtime resource bags, like the settings controls.
-- It avoids hooks on public GameTooltip; arbitrary hooks on all tooltips are
-- outside this boundary. Keep native rendering for full item information.
local itemTooltip
local TOOLTIP_BACKGROUND = { bgFile = "Interface\\Buttons\\WHITE8X8" }
local TOOLTIP_BORDER = { 0, 0, 0, 1 }

local function GetTooltipFont(region, fallback)
    local path, size, flags = Call(region, "GetFont")
    if path and size then return path, size, flags end
    return Call(fallback, "GetFont")
end

local function StyleItemTooltip(tooltip)
    -- GameTooltipTemplate does not guarantee the standalone frame's strata.
    -- Explicitly stay above unit frames, including third-party player frames.
    Call(tooltip, "SetFrameStrata", "TOOLTIP")
    -- Read presentation only; never run public tooltip hooks or change its data.
    local effectiveScale = Call(_G.GameTooltip, "GetEffectiveScale")
    local parentScale = Call(Call(tooltip, "GetParent"), "GetEffectiveScale")
    local scale = effectiveScale and parentScale and parentScale > 0 and effectiveScale / parentScale
    Call(tooltip, "SetScale", scale or Call(_G.GameTooltip, "GetScale") or 1)
    Call(tooltip.NineSlice, "Hide")
    Call(tooltip, "SetBackdrop", TOOLTIP_BACKGROUND)
    Call(tooltip, "SetBackdropColor", 0, 0, 0, 0.95)
    local border = ns.UI and ns.UI.PixelBorder
    if border then
        tooltip.rsPixelBorder = tooltip.rsPixelBorder or border:Ensure(tooltip)
        border:Update(tooltip.rsPixelBorder, TOOLTIP_BORDER, true)
    end
    local bodyFont, bodySize, bodyFlags = GetTooltipFont(_G.GameTooltipTextLeft2, _G.GameTooltipText)
    local titleFont, titleSize, titleFlags = GetTooltipFont(_G.GameTooltipTextLeft1, _G.GameTooltipHeaderText)
    local customFont = ns.Font and ns.Font.GetName and ns.Font:GetName("tooltip") ~= "默认"
        and ns.Font:GetPath("tooltip") or nil
    bodyFont = customFont or bodyFont or Adapter:GetSystemFontPath()
    titleFont = customFont or titleFont or bodyFont
    local name = Call(tooltip, "GetName") or "RSConsumableBarTooltip"
    for index = 1, Call(tooltip, "NumLines") or 0 do
        local title = index == 1
        local size = title and (titleSize or 18) or (bodySize or 16)
        local flags = (title and titleFlags or bodyFlags) or ""
        local left, right = _G[name .. "TextLeft" .. index], _G[name .. "TextRight" .. index]
        local isWeaponHint = index == tooltip.weaponHintLine or index == tooltip.offHandHintLine
        local leftSize = isWeaponHint and size + 2 or size
        Call(left, "SetFont", index == 1 and titleFont or bodyFont, leftSize, flags)
        Call(right, "SetFont", bodyFont, size, flags)
    end
end

local function TooltipShown(tooltip)
    StyleItemTooltip(tooltip)
    tooltip:RegisterEvent("PLAYER_REGEN_DISABLED")
end

local function TooltipHidden(tooltip)
    tooltip.weaponHintLine = nil
    tooltip.offHandHintLine = nil
    tooltip:UnregisterEvent("PLAYER_REGEN_DISABLED")
end

local function TooltipEvent(tooltip, event)
    if event == "PLAYER_REGEN_DISABLED" then tooltip:Hide() end
end

local function GetItemTooltip(create)
    if not itemTooltip and create then
        itemTooltip = _G.CreateFrame("GameTooltip", "RSConsumableBarTooltip", Adapter:GetRootFrame(), "GameTooltipTemplate,BackdropTemplate")
        Call(itemTooltip, "EnableMouse", false)
        itemTooltip:HookScript("OnShow", TooltipShown)
        -- Preserve the native template's OnHide cleanup.
        itemTooltip:HookScript("OnHide", TooltipHidden)
        itemTooltip:HookScript("OnEvent", TooltipEvent)
    end
    return itemTooltip
end
Adapter.tooltipProvider = GetItemTooltip
Adapter.tooltipStyleProvider = StyleItemTooltip

local function SetTextIfChanged(region, value)
    if not region or region._rsText == value then return end
    region._rsText = value
    Call(region, "SetText", value)
end

local function SetFontIfChanged(region, path, size, flags)
    if not region then return end
    local signature = tostring(path) .. ":" .. tostring(size) .. ":" .. tostring(flags)
    if region._rsFont == signature then return end
    region._rsFont = signature
    Call(region, "SetFont", path, size, flags)
end

local function OnSecureRefresh(module)
    module.secureRefreshHandle = nil
    module:UpdateBar()
end

local function OnVisualRefresh(module)
    module.visualRefreshHandle = nil
    module:RefreshVisuals()
end

local function OnCombatStart(module)
    module:PLAYER_REGEN_DISABLED()
end

local function OnWeaponInventory(module, event, unit)
    if event == "UNIT_INVENTORY_CHANGED" and (Adapter:IsSecret(unit) or unit ~= "player") then return end
    module.weaponEnchantsDirty = true
    module:QueueVisualRefresh()
end

local function OnEquipment(module, _, slot)
    if not Adapter:IsSecret(slot) and (slot == 16 or slot == 17) then
        module:InvalidateWeaponSlot(slot)
        module.weaponEnchantsDirty = true
        module:QueueVisualRefresh()
    end
    module:QueueSecureRefresh()
end

local function OnTalentGroup(module)
    module:ClearPendingCategoryUse()
    if not Adapter:IsInCombat() then module:UpdateBar() else module:QueueSecureRefresh() end
end

local function OnPlayerRegen(module)
    module:PLAYER_REGEN_ENABLED()
end

local function CloseOpenCategoryMenus(module)
    if Adapter:IsInCombat() then return end
    for _, frame in pairs(module.groupFrames) do
        module:CloseCategoryMenus(frame)
        if frame.preview then module:CloseCategoryMenus(frame.preview) end
    end
end

local function OnOverlayShown(module, frame)
    if frame:IsVisible() then CloseOpenCategoryMenus(module) end
end

local function WatchOverlayWindow(module, frame)
    if not (frame and frame.HookScript and frame.IsVisible) or module.overlayWindows[frame] then return end
    module:HookFrameScript(frame, "OnShow", OnOverlayShown)
    module.overlayWindows[frame] = true
    OnOverlayShown(module, frame)
end

local function OnOverlayAddonLoaded(module, _, name)
    if Adapter:IsOverlayAddon(name) then
        Adapter:VisitOverlayWindows(WatchOverlayWindow, module)
    end
end

local function OnSuiteSettingsOpened(module)
    local frame = _G.RurutiaSuiteMainWindow
    if frame then OnOverlayShown(module, frame) end
end

local function OnEnteringWorld(module)
    if module.overlayWindows then Adapter:VisitOverlayWindows(WatchOverlayWindow, module) end
    if Adapter.supportsCategoryEffects then module.weaponEnchantsDirty = true end
    module:RefreshFoodBuffState()
end

local function OnUnitAura(module, _, unit)
    module:UNIT_AURA(nil, unit)
end

local function OnSecureEvent(module)
    module:QueueSecureRefresh()
end

local function OnBagsChanged(module)
    module:ConfirmCategoryUse()
    module.itemEffectChoicesDirty = true
    module:QueueSecureRefresh()
    if Adapter:IsInCombat() and module.activeItemEffects and next(module.activeItemEffects) then
        module:QueueVisualRefresh()
    end
end

local function OnVisualEvent(module)
    module:QueueVisualRefresh()
end

local function SyncRootSwitch(module, unavailable)
    if not ns.Assembly then return end
    if unavailable then return end
    if type(ns.Assembly.SyncModuleConfigured) == "function" then
        ns.Assembly:SyncModuleConfigured("ConsumableBar", module.db.profile.enabled ~= false)
    end
end

local function OnFontChanged(module, _, role)
    if role == "tooltip" then
        if itemTooltip and Call(itemTooltip, "IsShown") then StyleItemTooltip(itemTooltip) end
        return
    end
    if role ~= "consumableBar" or module:GetState() ~= "enabled" then return end
    module:ApplyFonts()
    module:ApplySharedFont()
    module:RefreshSettings()
end

function Definition:Initialize()
    self.available = Adapter:IsAvailable()
    self.previewMode = false
    self.isUnlocked = false
    self.needsSecureRefresh = false
    self.secureRefreshHandle = nil
    self.visualRefreshHandle = nil
    self.visualDriverOwned = false
    self.visualDriverRemaining = nil
    self.nextCooldownRefresh = nil
    self.nextBuffTextRefresh = nil
    self.groupFrames = {}
    self.groupsOwned = false
    self.visibleByGroup = {}
    self.positionRetryHandles = {}
    self.positionRetryCallbacks = {}
    self.foodBuffExpirations = {}
    self.itemIconCache = {}
    self.itemLevelCache = {}
    self.itemIDScratch = {}
    self.sharedCooldownCache = {}
    self.cooldownCacheGeneration = 0
    self.emptyItems = {}
    self:MigrateProfile()
    SyncRootSwitch(self, not self.available)
    if ns.ConsumableBarSettings and type(ns.ConsumableBarSettings.Register) == "function" then
        ns.ConsumableBarSettings:Register(self)
    end
end

function Definition:ProfileChanged()
    self:MigrateProfile()
    SyncRootSwitch(self, not self.available)
    if self.settingsVisible then
        self:EnsureData(true)
        self:ApplySharedFont()
    end
end

local function RootEnabled()
    return not ns.Assembly or not ns.Assembly.IsModuleEnabled
        or ns.Assembly:IsModuleEnabled("ConsumableBar")
end

function Definition:ShouldRunLive()
    local root, enabled = RootEnabled(), self:GetProfile().enabled == true
    if not root or not enabled then return false end
    local session = self.previewSession
    if not session then return true end
    if session.intent ~= nil or root ~= session.root or enabled ~= session.enabled then
        return session.intent ~= false
    end
    return session.wasEnabled
end

function Definition:CanRun()
    -- Saved intent is not runtime ownership (the assembly switch may be off).
    local state = self:GetState()
    if state ~= "enabled" and state ~= "enabling" then return false end
    local profile = self:GetProfile()
    return self.available and (self.previewMode or self.isUnlocked or profile and profile.enabled)
end

function Definition:RegisterRuntimeEvents()
    self:RegisterEvent("PLAYER_REGEN_ENABLED", OnPlayerRegen)
    self:SyncCombatStartEvent()
    self:RegisterEvent("PLAYER_ENTERING_WORLD", OnEnteringWorld)
    self:RegisterEvent("UNIT_AURA", OnUnitAura)
    self:RegisterEvent("BAG_UPDATE_DELAYED", OnBagsChanged)
    for _, group in ipairs(Data.groups) do
        if group.categoryMenus then
            self.overlayWindows = {}
            Adapter:VisitOverlayWindows(WatchOverlayWindow, self)
            self:RegisterEvent("ADDON_LOADED", OnOverlayAddonLoaded)
            if ns.UISystem and type(ns.UISystem.OpenMain) == "function" then
                self:HookSecureFunction(ns.UISystem, "OpenMain", OnSuiteSettingsOpened)
            end
            break
        end
    end
    if self.DATA.hasBandages then self:RegisterEvent("SKILL_LINES_CHANGED", OnSecureEvent) end
    self:RegisterEvent("SPELLS_CHANGED", OnSecureEvent)
    self:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN", OnVisualEvent)
    self:RegisterEvent("BAG_UPDATE_COOLDOWN", OnVisualEvent)
    self:RegisterEvent("SPELL_UPDATE_COOLDOWN", OnVisualEvent)
    self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", Adapter.supportsCategoryEffects and OnEquipment or OnSecureEvent)
    if Adapter.supportsCategoryEffects then
        self:RegisterEvent(Adapter:GetWeaponEnchantEvent(), OnWeaponInventory)
        if Adapter:SupportsTalentGroupEvent() then self:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", OnTalentGroup) end
    end
end

function Definition:SyncCombatStartEvent()
    local needed = self.previewMode == true
    if needed == self.listeningCombatStart then return end
    self.listeningCombatStart = needed
    if needed then self:RegisterEvent("PLAYER_REGEN_DISABLED", OnCombatStart)
    else self:UnregisterEvent("PLAYER_REGEN_DISABLED") end
end

local function StartRuntime(self)
    if not self:EnsureData() then error("ConsumableBar data is unavailable", 2) end
    if ns.Font and type(ns.Font.Subscribe) == "function" then
        self.fontSubscription = ns.Font
        ns.Font:Subscribe(self, OnFontChanged)
    end
    self:RegisterRuntimeEvents()
    if self.oilScanner then
        self:OwnFrame(self.oilScanner, HideFrame, "ConsumableBar oil charges")
    end
    self:CreateGroups()
    self:QueuePositionRetry()
    if Adapter.supportsCategoryEffects then self.isRogue, self.weaponEnchantsDirty = Adapter:IsRogue(), true end
    self:RefreshFoodBuffState()
    self:UpdateBar()
    self:ApplySharedFont()
    self:ApplyFonts()
end

function Definition:Enable()
    if not self:CanRun() then return end
    local ok, reason = pcall(StartRuntime, self)
    if not ok then
        -- 外部 Font 订阅不在 Runtime 资源袋中，失败也必须成对退订。
        Definition.Disable(self)
        error(reason, 0)
    end
end

function Definition:Disable()
    if Adapter.DisableNativeAuraTexts then Adapter:DisableNativeAuraTexts(self) end
    CloseOpenCategoryMenus(self)
    self.overlayWindows = nil
    self:PruneSavedDefaults()
    Adapter:HideTooltip()
    self.previewMode = false
    self.previewSession = nil
    self.groupsOwned = false
    local font = self.fontSubscription
    self.fontSubscription = nil
    if font and type(font.Unsubscribe) == "function" then font:Unsubscribe(self) end
    self.needsSecureRefresh = false
    self.secureRefreshHandle = nil
    self.visualRefreshHandle = nil
    self.visualDriverOwned = false
    self.visualDriverRemaining = nil
    self.nextCooldownRefresh = nil
    self.nextBuffTextRefresh = nil
    self.itemEffectsDirty, self.nextItemEffectExpiry = nil, nil
    self.activeItemEffects, self.itemEffectScratch = nil, nil
    self.itemEffectChoicesDirty, self.itemEffectRepresentatives, self.itemEffectPriorities = nil, nil, nil
    self.categoryScratch, self.previewCategoryScratch = nil, nil
    self.listeningCombatStart = nil
    if Adapter.supportsCategoryEffects then
        self.categoryAurasDirty, self.weaponEnchantsDirty, self.categoryAuraScratch = nil, nil, nil
        self:ClearPendingCategoryUse()
    end
    self.isUnlocked = false
    local _, frame
    for _, frame in pairs(self.groupFrames or {}) do HideFrame(frame); HideFrame(frame.preview) end
    self:ReleaseIndexes()
end

function Definition:PLAYER_REGEN_DISABLED()
    Adapter:HideTooltip()
    if not self.previewMode then return end
    -- Only the independent, unprotected view is touched during combat.
    -- Keep preview intent so regen can restore it without changing saved switches.
    for _, frame in pairs(self.groupFrames or {}) do
        if frame.preview then
            HideFrame(frame.preview)
            HideFrame(frame.preview.dragOverlay)
            for _, entry in pairs(frame.preview.flyouts or {}) do HideFrame(entry.menu) end
        end
        HideFrame(frame.dragOverlay)
    end
    Adapter:HideTooltip()
    self.needsSecureRefresh = true
end

function Definition:PLAYER_REGEN_ENABLED()
    CloseOpenCategoryMenus(self)
    if Adapter.supportsCategoryEffects then
        self.categoryAurasDirty, self.weaponEnchantsDirty = true, true
    end
    if self.needsSecureRefresh then
        self.needsSecureRefresh = false
        self:QueueSecureRefresh()
    else
        self:QueueVisualRefresh()
    end
end

function Definition:UNIT_AURA(_, unit)
    if Adapter.supportsCategoryEffects and Adapter:IsSecret(unit) then return end
    if unit == "player" then self:RefreshFoodBuffState() end
end

function Definition:QueueSecureRefresh()
    if not self:CanRun() then return false end
    if Adapter:IsInCombat() then
        self.needsSecureRefresh = true
        return false
    end
    if self.secureRefreshHandle then return self.secureRefreshHandle end
    self.secureRefreshHandle = self:RequestRefresh(
        "consumable-bar-secure",
        OnSecureRefresh,
        0.05
    )
    return self.secureRefreshHandle
end

function Definition:QueueVisualRefresh()
    if not self:CanRun() then return false end
    if self.visualRefreshHandle then return self.visualRefreshHandle end
    self.visualRefreshHandle = self:RequestRefresh(
        "consumable-bar-visual",
        OnVisualRefresh,
        0.05
    )
    return self.visualRefreshHandle
end

function Definition:ToggleEnabled(value)
    if not self.available then return false end
    value = value and true or false
    self:GetProfile().enabled = value
    if self.previewSession then self.previewSession.intent = value end
    if type(ns.Assembly) == "table" and type(ns.Assembly.SetModuleEnabled) == "function" then
        ns.Assembly:SetModuleEnabled("ConsumableBar", value)
    end
    return value
end

function Definition:ToggleOwnedOnly(value)
    self:GetProfile().ownedOnly = value and true or false
    self:QueueSecureRefresh()
end

function Definition:ToggleCooldownDesaturate(value)
    self:GetProfile().cooldownDesaturate = value and true or false
    self:QueueVisualRefresh()
end

function Definition:GetRememberedItemID(category, hand)
    if not self:GetProfile().rememberLastUse then return end
    local group = Adapter:GetActiveTalentGroup()
    local char = self.db.char
    local byTalent = group and char and char.lastCategoryUse and char.lastCategoryUse[group]
    local saved = byTalent and byTalent[category]
    if hand then return type(saved) == "table" and saved[hand] or nil end
    if type(saved) == "number" then return saved end
end

function Definition:ClearPendingCategoryUse()
    if not self.pendingCategoryUse then return end
    self.pendingCategoryUse = nil
    if self.categoryUseTimer then
        self:CancelSchedule(self.categoryUseTimer)
        self.categoryUseTimer = nil
    end
    self:UnregisterEvent("UNIT_SPELLCAST_SENT")
    self:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
end

local function OnCategoryCastSent(module, _, unit, _, castGUID, spellID)
    if Adapter:IsSecret(unit) or Adapter:IsSecret(castGUID) or Adapter:IsSecret(spellID) then return end
    local pending = module.pendingCategoryUse
    if pending and unit == "player" and spellID == pending.spellID and type(castGUID) == "string" and not pending.castGUID then
        pending.castGUID = castGUID
    end
end

local function OnCategoryCastSucceeded(module, _, unit, castGUID, spellID)
    if Adapter:IsSecret(unit) or Adapter:IsSecret(castGUID) or Adapter:IsSecret(spellID) then return end
    local pending = module.pendingCategoryUse
    if pending and unit == "player" and spellID == pending.spellID and pending.castGUID and pending.castGUID == castGUID then
        pending.succeeded = true
        module:ConfirmCategoryUse()
    end
end

function Definition:BeginCategoryUse(category, itemID, hand)
    self:ClearPendingCategoryUse()
    if not self:CanRun() or self.previewMode or not self:GetProfile().rememberLastUse then return end
    local group = Adapter:GetActiveTalentGroup()
    local _, spellID = Adapter:GetItemSpell(itemID)
    local count = Adapter:GetCarriedCount(itemID, hand ~= nil)
    if not (group and spellID and count and count > 0) then return end
    local pending = {category = category, group = group, itemID = itemID, spellID = spellID, count = count, hand = hand}
    if hand then
        pending.slot = hand == "main" and 16 or 17
        pending.weapon = Adapter:GetEquippedWeapon(pending.slot)
        if not pending.weapon then return end
        local enchant = Adapter:ReadCategoryEnchant(pending.slot, category)
        if enchant == nil then return end
        pending.enchant = enchant
        pending.expiration = enchant and enchant.seconds and (Adapter:GetTime() + enchant.seconds)
    end
    self.pendingCategoryUse = pending
    self:RegisterEvent("UNIT_SPELLCAST_SENT", OnCategoryCastSent)
    self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", OnCategoryCastSucceeded)
    self.categoryUseTimer = self:Schedule(8, self.ClearPendingCategoryUse, "ConsumableBar category use confirmation")
end

function Definition:ConfirmCategoryUse()
    local pending = self.pendingCategoryUse
    if not pending or not pending.succeeded then return end
    if not self:GetProfile().rememberLastUse or pending.group ~= Adapter:GetActiveTalentGroup() then
        self:ClearPendingCategoryUse()
        return
    end
    local count = Adapter:GetCarriedCount(pending.itemID, pending.slot ~= nil)
    if not count or count >= pending.count then return end
    if pending.slot then
        if Adapter:GetEquippedWeapon(pending.slot) ~= pending.weapon then return end
        local enchant = Adapter:ReadCategoryEnchant(pending.slot, pending.category)
        if not enchant then return end
        local previous = pending.enchant
        local changed = previous == false or (enchant.id and previous.id and enchant.id ~= previous.id)
            or (enchant.seconds and pending.expiration and Adapter:GetTime() + enchant.seconds > pending.expiration + 0.2)
        if not changed then return end
        local snapshot, state = self:GetEnchantSnapshot(pending.slot, pending.category)
        if snapshot and state.weapon == pending.weapon and snapshot.id == enchant.id and snapshot.present then
            snapshot.category = pending.category
            snapshot.itemID = pending.itemID
            local confirmedItem = self.categoryItemIDs and self.categoryItemIDs[pending.category]
                and self.categoryItemIDs[pending.category][pending.itemID]
            if confirmedItem and confirmedItem.poisonFamily then snapshot.poisonFamily = confirmedItem.poisonFamily end
        end
    end
    local char = self.db.char
    char.lastCategoryUse = char.lastCategoryUse or {}
    local byTalent = char.lastCategoryUse[pending.group] or {}
    char.lastCategoryUse[pending.group] = byTalent
    if pending.hand then
        local hands = byTalent[pending.category] or {}
        hands[pending.hand] = pending.itemID
        byTalent[pending.category] = hands
    else
        byTalent[pending.category] = pending.itemID
    end
    self:ClearPendingCategoryUse()
    self:QueueSecureRefresh()
    if Adapter:IsInCombat() then
        self.itemEffectChoicesDirty = true
        self:QueueVisualRefresh()
    end
end

function Definition:SetPreviewMode(enabled, button)
    if not self.available or Adapter:IsInCombat() then return false end
    if enabled and not self.previewMode then
        self.previewSession = {
            wasEnabled = self:GetState() == "enabled",
            root = RootEnabled(), enabled = self:GetProfile().enabled == true,
        }
    end
    local restoreLive = self:ShouldRunLive()
    Adapter:HideTooltip()
    self.categoryPreviewTransition = true
    self.previewMode = enabled and true or false
    if button and type(button.SetText) == "function" then
        button:SetText(self.previewMode and "取消预览" or "预览模式")
    end
    if self.previewMode then
        if self:GetState() ~= "enabled" then
            local ok = ns.Runtime:EnableModule(self)
            if not ok then
                self.previewMode = false
                self.previewSession = nil
                self.categoryPreviewTransition = nil
                return false
            end
        else
            self:SyncCombatStartEvent()
            self:CreateGroups()
            self:UpdateBar()
        end
    elseif not restoreLive and not self.isUnlocked then
        ns.Runtime:DisableModule(self)
    else
        self:SyncCombatStartEvent()
        self:UpdateBar()
        if not self.isUnlocked then self.previewSession = nil end
    end
    return self.previewMode
end

function Definition:RetryGroupPosition(groupKey)
    if Adapter:IsInCombat() then self.needsSecureRefresh = true; return end
    for _, group in ipairs(Data.groups or {}) do
        if group.key == groupKey then
            local frame = self.groupFrames[group.key]
            local profile = self:GetProfile()
            local positions = profile.positions
            if frame and (not positions or not positions[group.key] or (group.playerAnchor and positions.otherPlayer)) then
                if self.previewMode then
                    if frame.preview then self:ApplyGroupPosition(frame.preview, group) end
                else
                    self:ApplyGroupPosition(frame, group)
                end
            end
            return
        end
    end
end

function Definition:RetryAllGroupPositions()
    local groupIndex
    for groupIndex = 1, #(Data.groups or {}) do
        self:RetryGroupPosition(Data.groups[groupIndex].key)
    end
end

function Definition:QueuePositionRetry()
    local callbacks = self.positionRetryCallbacks
    local delays = { 0.2, 1, 3 }
    local handles = self.positionRetryHandles
    local index
    for index = 1, #delays do
        if not callbacks[index] then
            callbacks[index] = function(module) module:RetryAllGroupPositions() end
        end
        handles[index] = self:Schedule(
            delays[index],
            callbacks[index],
            "ConsumableBar shared position retry"
        )
    end
end

local function RefreshEffects(self)
    local weaponCategoriesChanged
    if self.categoryAurasDirty then
        self.categoryAurasDirty = nil
        self:RefreshCategoryAuras()
        self.itemEffectsDirty = true
    end
    if self.weaponEnchantsDirty then
        self.weaponEnchantsDirty = nil
        weaponCategoriesChanged = self:RefreshWeaponEnchants()
        self:ConfirmCategoryUse()
        self.itemEffectsDirty = true
    end
    return self:RefreshActiveItemEffects(), weaponCategoriesChanged
end

function Definition:UpdateBar()
    self.secureRefreshHandle = nil
    if Adapter:IsInCombat() then
        self.needsSecureRefresh = true
        return false
    end
    if not self:CanRun() then
        CloseOpenCategoryMenus(self)
        for _, frame in pairs(self.groupFrames or {}) do HideFrame(frame) end
        if Adapter.DisableNativeAuraTexts then Adapter:DisableNativeAuraTexts(self) end
        self:StopVisualDriver()
        return false
    end
    self.needsSecureRefresh = false
    RefreshEffects(self)
    self:RefreshItemEffectChoices()
    self:CreateGroups()
    local liveEnabled = self:ShouldRunLive()
    for _, group in ipairs(Data.groups or {}) do
        local frame = self.groupFrames[group.key]
        if frame then
            if self.previewMode then
                -- Overlay only: keep live protected geometry, visibility, bindings and menus intact.
                self:LayoutPreviewGroup(frame, group, self:GetVisibleItems(group, true))
                HideFrame(frame.dragOverlay)
            else
                local items = self.emptyItems
                if liveEnabled and self:IsGroupEnabled(group) then
                    items = self:GetVisibleItems(group, false)
                end
                self:LayoutGroup(frame, group, items)
                self:ApplyGroupPosition(frame, group)
                if #items > 0 or self.isUnlocked then Call(frame, "Show") else HideFrame(frame) end
                if frame.preview then
                    self:CloseCategoryMenus(frame.preview)
                    HideFrame(frame.preview)
                    HideFrame(frame.preview.dragOverlay)
                end
            end
        end
    end
    self.categoryPreviewTransition = nil
    if Adapter.SyncNativeAuraTexts then Adapter:SyncNativeAuraTexts(self, self:ResolveFontPath()) end
    self:RefreshVisuals()
    if self.isUnlocked then
        for _, group in ipairs(Data.groups or {}) do
            local frame = self.groupFrames[group.key]
            local target = self.previewMode and frame.preview or frame
            if target then Call(self:CreateMoveOverlay(target, group), "Show") end
        end
    end
    self:UpdateDragOverlay()
    return true
end

function Definition:RefreshVisuals()
    self.visualRefreshHandle = nil
    if not self:CanRun() then return false end
    if self.previewMode and not self:ShouldRunLive() then self:StopVisualDriver(); return false end
    local itemEffectsChanged, weaponCategoriesChanged = RefreshEffects(self)
    if itemEffectsChanged then self.itemEffectChoicesDirty = true end
    if itemEffectsChanged or weaponCategoriesChanged then self:QueueSecureRefresh() end
    if self.itemEffectChoicesDirty then self:RefreshItemEffectChoices() end
    self.cooldownCacheGeneration = self.cooldownCacheGeneration + 1
    local generation = self.cooldownCacheGeneration
    local hasActiveCooldown = false
    local font = self:ResolveFontPath()
    local _, frame
    for _, frame in pairs(self.groupFrames or {}) do
        local index
        for index, button in self:IterateDisplayButtons(frame) do
            local info = button.customInfo
            if info then
                local displayInfo = info
                local buffTime, offBuffTime, dualBuff = "", "", false
                local hasItemEffect
                local owned = self:HasOwnedItem(info)
                if info.kind == "categoryMenu" then
                    local activeItem = self:GetActiveCategoryItem(info.choices, info.category)
                    if activeItem then
                        hasItemEffect = true
                        buffTime = self:GetBuffTimeText(activeItem)
                        -- Keep the icon consistent with a remembered action that combat prevents rebinding.
                        if not button.rememberedLeft or button.rememberedLeft == self:GetPrimaryItemID(activeItem) then
                            displayInfo = activeItem
                        end
                    elseif Adapter.supportsCategoryEffects then
                        local noChoices = #info.choices == 0
                        buffTime, offBuffTime, dualBuff = self:GetCategoryEffect(info.category, noChoices)
                        if not self.previewMode and noChoices and buffTime == "" and offBuffTime == "" then
                            self:QueueSecureRefresh()
                        end
                    end
                elseif Adapter.supportsCategoryEffects and info.kind == "weaponConsumable" then
                    buffTime, offBuffTime, dualBuff = self:GetWeaponItemEffect(info)
                elseif owned or self:IsZeroStockEffectItem(info) then
                    buffTime = self:GetBuffTimeText(info)
                    hasItemEffect = buffTime ~= "" or self:GetItemEffectExpiration(info) ~= nil
                end
                local icon = self:GetInfoIcon(displayInfo)
                if button._rsIcon ~= icon then
                    button._rsIcon = icon
                    Call(button.icon, "SetTexture", icon)
                end
                SetTextIfChanged(button.slotText, info.slot and (info.name or "") or "")
                dualBuff = dualBuff == true
                if button._rsDualBuffText ~= dualBuff then
                    button._rsDualBuffText = dualBuff
                    Call(button.buffText, "ClearAllPoints")
                    if dualBuff then
                        Call(button.buffText, "SetPoint", "TOP", button.icon, "TOP", 0, -1)
                    else
                        Call(button.buffText, "SetPoint", "CENTER", button.icon, "CENTER", 1, 0)
                    end
                end
                SetFontIfChanged(button.buffText, font, dualBuff and 10 or 12, "OUTLINE")
                -- A native slot is the sole owner of its text. Preserve the
                -- old Lua aura data for item choice, stock and secure actions.
                local legacyBuffTime = button._rsNativeBuffText and "" or buffTime
                SetTextIfChanged(button.buffText, legacyBuffTime)
                Call(button.buffText, "SetShown", legacyBuffTime ~= "")
                if button.offBuffText then
                    SetFontIfChanged(button.offBuffText, font, 10, "OUTLINE")
                    SetTextIfChanged(button.offBuffText, offBuffTime)
                    Call(button.offBuffText, "SetShown", offBuffTime ~= "")
                end
                SetFontIfChanged(button.countText, font, displayInfo.kind == "food" and 12 or 11, "OUTLINE")
                local count = self:GetDisplayItemID(displayInfo)
                count = count and Adapter:GetItemCount(count, false) or 0
                local showCount = not displayInfo.slot and displayInfo.kind ~= "categoryMenu"
                local zeroCount = showCount and count == 0 and hasItemEffect == true
                SetTextIfChanged(button.countText, showCount and (count > 0 or zeroCount) and tostring(count) or "")
                if button._rsZeroCount ~= zeroCount then
                    button._rsZeroCount = zeroCount
                    local shade = zeroCount and 0.7 or 1
                    Call(button.countText, "SetTextColor", shade, shade, shade)
                end

                local visualOwned = info.kind == "categoryMenu" or owned
                local start, duration, _, cooldownActive =
                    self:GetSharedCooldown(info, self.sharedCooldownCache, generation)
                if cooldownActive then
                    hasActiveCooldown = true
                    if button._rsCooldownStart ~= start or button._rsCooldownDuration ~= duration then
                        button._rsCooldownStart = start
                        button._rsCooldownDuration = duration
                        Call(button.cooldown, "SetCooldown", start, duration)
                        -- The native countdown label may be created or reset by SetCooldown.
                        self:ApplyCooldownFont(button.cooldown, font, self:GetCooldownFontSize())
                    end
                    self:ScheduleCooldownRefresh(start, duration)
                else
                    if button._rsCooldownStart ~= nil then
                        self:ClearCooldown(button.cooldown)
                        button._rsCooldownStart = nil
                        button._rsCooldownDuration = nil
                    end
                end
                local slotShown = not info.slot or not cooldownActive
                if button._rsSlotShown ~= slotShown then
                    button._rsSlotShown = slotShown
                    Call(button.slotText, "SetShown", slotShown)
                end
                local cooldownFade = cooldownActive and self:GetProfile().cooldownDesaturate
                local visualState = not visualOwned and "missing"
                    or cooldownFade and "cooldown" or "ready"
                if button._rsVisualState ~= visualState then
                    button._rsVisualState = visualState
                    Call(button.icon, "SetDesaturated", visualState ~= "ready")
                    if visualState == "missing" then
                        Call(button.icon, "SetVertexColor", 0.45, 0.45, 0.45)
                    elseif visualState == "cooldown" then
                        Call(button.icon, "SetVertexColor", 0.65, 0.65, 0.65)
                    else
                        Call(button.icon, "SetVertexColor", 1, 1, 1)
                    end
                end
            end
        end
    end
    if not hasActiveCooldown then self.nextCooldownRefresh = nil end
    local hasActiveBuff = self:HasActiveFoodBuff()
    if hasActiveBuff then self:ScheduleNextFoodBuffTextRefresh() end
    local needsDriver = hasActiveCooldown or hasActiveBuff
    if needsDriver then self:EnsureVisualDriver() else self:StopVisualDriver() end
    return needsDriver
end

function Definition:OpenSettings()
    return ns.UI and type(ns.UI.OpenMain) == "function" and ns.UI:OpenMain("consumableBar") or false
end

local function WeaponHandHints(keySuffix)
    local color = ns:GetThemeColorCode(false)
    local separator = keySuffix .. "：|r" .. color
    return "|cffffffff左" .. separator .. "主手|r", "|cffffffff右" .. separator .. "副手|r"
end

local function BombCastHints()
    local color = ns:GetThemeColorCode(false)
    local separator = "键：|r" .. color
    return "|cffffffff左" .. separator .. "正常施放|r", "|cffffffff右" .. separator .. "脚下施放|r"
end

local function AddWeaponHandLines(tooltip)
    local left, right = WeaponHandHints("")
    tooltip:AddLine(left)
    tooltip.weaponHintLine = tooltip:NumLines()
    tooltip:AddLine(right)
    tooltip.offHandHintLine = tooltip:NumLines()
end

function Definition:ShowTooltip(button, previewContent)
    local info = button and button.customInfo
    if not info then return false end
    if button.isPreview and not previewContent then
        local displayed
        if info.poisonFamily or info.kind == "equipment" then
            displayed = Adapter:ShowItemTooltip(button, info, self:GetDisplayItemID(info))
            if displayed and info.poisonFamily then
                AddWeaponHandLines(Adapter:GetTooltip())
            end
        end
        if not displayed then displayed = self:ShowTooltip(button, true) end
        if displayed then
            local tooltip = Adapter:GetTooltip()
            Call(tooltip, "AddLine", "仅预览，不可使用", 0.6, 0.8, 1)
            Adapter:PresentTooltip(tooltip)
        end
        return displayed
    end
    if info.kind == "categoryMenu" or info.poisonFamily then
        local title = info.poisonFamily and (info.name or "毒药") or info.name .. "类"
        local displayed = Adapter:ShowTooltip(button, "|cffffffff" .. title .. "|r")
        if displayed and (info.poisonFamily or info.category == "weapon" or info.category == "poison") then
            local tooltip = Adapter:GetTooltip()
            AddWeaponHandLines(tooltip)
            Adapter:PresentTooltip(tooltip)
        end
        if displayed and Adapter.supportsCategoryEffects and not button.isPreview and info.kind == "categoryMenu" then
            self:AddRememberedCategoryTooltip(button)
        end
        return displayed
    end
    local left, right = info.clicks and info.clicks.left, info.clicks and info.clicks.right
    if not info.splitActionTooltip and (button.isCategoryItem or (not info.conjureSpellID and left and left.type == "item"
        and (not right or (right.type == "item" and right.id == left.id)))) then
        local displayed, tooltip = Adapter:ShowItemTooltip(button, info, self:GetDisplayItemID(info))
        if displayed and info.kind == "weaponConsumable" then
            local leftHint, rightHint = WeaponHandHints("键")
            Call(tooltip, "AddLine", leftHint .. "　" .. rightHint, 1, 1, 1)
            tooltip.weaponHintLine = tooltip:NumLines()
            Adapter:PresentTooltip(tooltip)
        elseif displayed and info.selfUseOnRightClick and not button.isPreview and button:GetAttribute("type2") then
            Call(tooltip, "AddLine", "右键：对自己使用", 1, 1, 1)
            Adapter:PresentTooltip(tooltip)
        elseif displayed and info.kind == "bomb" and info.groundTargeted then
            local leftHint, rightHint = BombCastHints()
            Call(tooltip, "AddLine", leftHint .. "　" .. rightHint, 1, 1, 1)
            tooltip.weaponHintLine = tooltip:NumLines()
            Adapter:PresentTooltip(tooltip)
        end
        return displayed
    end
    local text = ""
    if info.kind == "equipment" then
        return Adapter:ShowTooltip(button, "|cffffffff" .. (info.name or "") .. "|r")
    end
    local leftName = self:GetClickName(
        info.clicks and info.clicks.left,
        self:GetClickFallbackName(info, "left")
    )
    local rightName = self:GetClickName(
        info.clicks and info.clicks.right,
        self:GetClickFallbackName(info, "right")
    )
    if info.conjureSpellID then rightName = "制造" .. info.name end
    local colors = rawget(info, "clickColors")
    local leftColor = colors and colors.left or info.color or "04f192"
    local rightColor = colors and colors.right or info.color or "04f192"
    if leftName then text = "|cffffffff左：|r|cff" .. leftColor .. leftName .. "|r" end
    if rightName and (rightName ~= leftName or (left and right and left.id ~= right.id)) then
        text = text .. (text ~= "" and "\n" or "") .. "|cffffffff右：|r|cff" .. rightColor .. rightName .. "|r"
    end
    return Adapter:ShowTooltip(button, text)
end

ns.RegisterModule("ConsumableBar", Definition)
