local addon = LFGEnhanced
local Share = addon.RaidCompShare
local Data, Plan = addon.RaidCompData, addon.RaidCompPlan
local Readable = addon.Filters.Readable
local UI = {}
addon.RaidComp = UI

function UI:IsEnabled()
    local options = addon.Options
    return not options or not options.IsFeatureEnabled or options:IsFeatureEnabled("raidComp")
end

function UI:SyncFeature()
    local enabled = self:IsEnabled()
    if self.featureEnabled == enabled then return end
    self.featureEnabled = enabled
    if not enabled and self.frame then self.frame:Hide() end
    if self.launcher then self.launcher:SetShown(enabled) end
    if Share and Share.SetEnabled then Share:SetEnabled(enabled) end
    if addon.RaidCompChat and addon.RaidCompChat.SetEnabled then addon.RaidCompChat:SetEnabled(enabled) end
    if self.launcher and addon.Gamepad then addon.Gamepad:QueueRefresh() end
end

local WIDTH, HEIGHT, GRID_WIDTH, CARD_WIDTH = 1000, 780, 258, 126
local COVERAGE_LABEL_INSET, COVERAGE_LABEL_WIDTH = 28, 134
local COVERAGE_CHECK_INSET, COVERAGE_WARNING_SIZE, COVERAGE_WARNING_GAP = 193, 16, 3
local buildGroups = {
    { label = "Tank", countKey = "TANK", leftClasses = { WARRIOR = true, PALADIN = true },
        specs = { "warrior_protection", "paladin_protection", "druid_feral_tank" } },
    { label = "Healer", countKey = "HEALER", leftClasses = { DRUID = true, PRIEST = true },
        specs = { "druid_restoration", "priest_holy", "shaman_restoration", "paladin_holy", "priest_discipline" } },
    { label = "Ranged", countKey = "RANGED", specs = { "hunter_marksmanship", "hunter_beast_mastery", "mage_arcane", "mage_fire", "mage_frost",
        "warlock_affliction", "warlock_demonology", "warlock_destruction", "shaman_elemental", "priest_shadow", "druid_balance" },
        leftClasses = { HUNTER = true, MAGE = true, DRUID = true } },
    { label = "Melee", countKey = "MELEE", specs = { "rogue_combat", "rogue_assassination", "rogue_subtlety", "warrior_fury", "warrior_arms",
        "hunter_survival", "shaman_enhancement", "druid_feral", "paladin_retribution" },
        leftClasses = { ROGUE = true, WARRIOR = true } },
}
local countFields = {
    { key = "TANK", text = "Tanks: %d", x = 6, y = 28 },
    { key = "HEALER", text = "Healers: %d", x = 6, y = 48 },
    { key = "DAMAGER", text = "DPS: %d", x = 6, y = 68 },
    { key = "UNKNOWN", text = "Unassigned: %d", x = 132, y = 68 },
    { key = "RANGED", text = "Ranged: %d", x = 132, y = 28 },
    { key = "MELEE", text = "Melee: %d", x = 132, y = 48 },
}
local coverageGroups = {
    { id = "raid_buffs", label = "Raid Buffs", column = 1, rows = {
        { "intellect", "Intellect" }, { "stamina", "Stamina" },
        { "spirit", "Spirit" }, { "flat_stats", "Flat stats" },
        { "critical_strike", "Crit +3%" }, { "ranged_attack_power", "Ranged AP" },
        { "melee_attack_power", "Melee AP" }, { "blessing_might", "Blessing AP" },
        { "percent_stats", "Stats +10%" }, { "mana_restoration", "MP5" },
    } },
    { id = "raid_totems", label = "Raid Totems", column = 1, rows = {
        { "windfury", "Windfury" }, { "flametongue", "Flametongue" },
        { "grace_of_air", "Agility" }, { "strength_of_earth", "Strength" },
    } },
    { id = "party_totems", label = "Party Totems", column = 1, rows = {
        { "mana_tide", "Mana Tide" }, { "mana_spring", "Mana Spring" },
        { "healing_stream", "Healing Stream" }, { "windwall", "Ranged protection" },
        { "stoneskin", "Physical protection" },
        { "grounding", "Spell redirect" }, { "tremor", "Fear removal" },
    } },
    { id = "resistance", label = "Resistance", column = 1, rows = {
        { "shadow_resistance", "Shadow resist" },
        { "nature_resistance", "Nature resist" }, { "resistance_auras", "Aura resists" },
        { "resistance_totems", "Resistance totems" },
    } },
    { id = "party_buffs", label = "Party Buffs", column = 2, rows = {
        { "party_spirit", "Party Spirit" }, { "party_health_return", "Shadow healing" },
        { "party_stamina", "Party Stamina" }, { "party_auras", "Paladin auras" },
    } },
    { id = "utility", label = "Utility", column = 2, rows = {
        { "power_infusion", "Spell & heal boost" }, { "innervate", "Innervate" },
        { "magic_utility", "Amp/Damp Magic" }, { "combat_resurrection", "Battle res" },
    } },
    { id = "debuffs", label = "Debuffs", column = 2, rows = {
        { "major_armor", "Major armor" }, { "minor_armor", "Minor armor" },
        { "magic_damage", "Magic vulnerability" }, { "judgement_crusader", "Holy vulnerability" },
        { "attack_power_reduction", "Lower enemy AP" }, { "attack_speed_reduction", "Attack slow" },
        { "casting_speed_reduction", "Cast slow" }, { "healing_reduction", "Healing reduction" },
        { "hit_reduction", "Enemy hit reduction" }, { "judgement_light", "Judgement: heal" },
        { "judgement_wisdom", "Judgement: mana" },
    } },
    { id = "dispels", label = "Dispels", column = 2, rows = {
        { "offensive_magic", "Magic purge" },
        { "frenzy", "Frenzy removal" }, { "defensive_magic", "Magic cleanse" },
        { "curse", "Curse cleanse" }, { "disease", "Disease cleanse" },
        { "poison", "Poison cleanse" },
    } },
}
local background = { .12, .095, .073, 1 }
local border = { .40, .32, .20, 1 }
local textColor = { .94, .88, .75, 1 }
local mutedColor = { .61, .58, .51, 1 }
local headingColor = { 1, .82, .30, 1 }
local backdrop = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 } }
local tileBackdrop = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8,
    insets = { left = 2, right = 2, top = 2, bottom = 2 } }
local buildBackdrop = { edgeFile = "Interface\\AddOns\\LFG - How It Should Be\\RaidCompBorder.tga", edgeSize = 8 }
local coverageStyles = {
    present = { background = { .07, .115, .075, 1 }, border = { .30, .48, .32, 1 } },
    missing = { background = { .045, .045, .045, 1 }, border = { .24, .24, .24, 1 } },
}
local tooltipOwner

local function T(text) return addon.Locale.Text(text) end
local function F(text, ...) return addon.Locale.Format(text, ...) end
local function Color(key, fallback) return addon.Theme.colors[key] or fallback end
local function Label(parent, text, font)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(font and addon.Locale.Font(font) or UI.fonts.body)
    label:SetText(text or "")
    label:SetTextColor(unpack(Color("text", textColor)))
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end
local function Panel(parent, color)
    local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    panel:SetBackdrop(backdrop)
    panel:SetBackdropColor(unpack(color or Color("card", background)))
    panel:SetBackdropBorderColor(unpack(Color("border", border)))
    return panel
end
local function Button(parent, text, width)
    local button, _, _, skin = addon.CreateDarkPanelButton(parent, Label, text)
    button.label:SetFontObject(UI.fonts.body)
    button:SetSize(width, 26)
    return button, skin
end
local function BuildTile(parent, useShadow)
    local tile, skin = Button(parent, "", 120)
    tile.hover = skin.highlight
    tile.hover:ClearAllPoints(); tile.hover:SetAllPoints(tile)
    tile:SetHeight(26)
    if useShadow then
        tile:SetBackdrop({})
        tile.shadow = tile:CreateTexture(nil, "BACKGROUND", nil, -1)
        tile.shadow:SetTexture("Interface\\AddOns\\LFG - How It Should Be\\WhispersGlow.tga")
        tile.shadow:SetTexCoord(0, 1, 0, 1)
        tile.shadow:SetVertexColor(0, 0, 0, 1)
        tile.shadow:SetSnapToPixelGrid(false); tile.shadow:SetTexelSnappingBias(0)
        tile.shadow:SetPoint("TOPLEFT", tile, "TOPLEFT", -6, 6)
        tile.shadow:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", 6, -6)
    else
        local color = Color("border", border)
        tile:SetBackdrop(buildBackdrop)
        tile:SetBackdropBorderColor(color[1] * .70, color[2] * .70, color[3] * .70, color[4])
    end
    tile.iconBorder = tile:CreateTexture(nil, "ARTWORK", nil, -1)
    tile.iconBorder:SetSize(26, 26); tile.iconBorder:SetPoint("LEFT", 0, 0)
    tile.iconBorder:SetColorTexture(.44, .44, .44, 1)
    tile.icon = tile:CreateTexture(nil, "ARTWORK")
    tile.icon:SetSize(24, 24); tile.icon:SetPoint("LEFT", 1, 0)
    tile.label:SetFontObject(UI.fonts.small)
    tile.label:ClearAllPoints(); tile.label:SetPoint("LEFT", 27, 0); tile.label:SetSize(90, 22)
    tile.label:SetJustifyH("LEFT")
    return tile
end
local function Tooltip(owner, title, lines)
    tooltipOwner = owner
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, .82, .30)
    for _, line in ipairs(lines) do GameTooltip:AddLine(line, .85, .85, .85, true) end
    GameTooltip:Show()
end
local function Leave()
    if tooltipOwner and GameTooltip:IsOwned(tooltipOwner) then GameTooltip:Hide() end
    tooltipOwner = nil
    if UI.abilityTooltip then UI.abilityTooltip:Hide() end
end
local function ClassName(class)
    return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class or T("Unknown")
end
local function Icon(texture, class, specID)
    local spec = specID and Data.specs[specID]
    if spec and spec.icon then
        texture:SetTexture(spec.icon)
        -- Trim the icon artwork inside BuildTile's outline.
        texture:SetTexCoord(.08, .92, .08, .92)
        texture:Show()
        return
    end
    local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if coords then
        texture:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
        texture:SetTexCoord(unpack(coords))
        texture:Show()
    else texture:Hide() end
end
local function BuildName(class, specID, name)
    local spec = specID and Data.specs[specID]
    return name or spec and T(spec.label) or class and ClassName(class) or ""
end
local function SetBuildTile(tile, class, specID, name)
    tile.label:SetText(BuildName(class, specID, name))
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color then tile.label:SetTextColor(color.r, color.g, color.b)
    else tile.label:SetTextColor(unpack(Color("muted", mutedColor))) end
    Icon(tile.icon, class, specID)
    local shown = tile.icon:IsShown()
    if tile.iconBorder:IsShown() ~= shown then tile.iconBorder:SetShown(shown) end
end
local function PositionDrag(ghost, _, x, y)
    local drag = UI.drag
    if not drag then return end
    if not x then x, y = GetCursorPosition() end
    local scale = ghost:GetEffectiveScale()
    ghost:ClearAllPoints()
    ghost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale + drag.offsetX, y / scale + drag.offsetY)
end
local function SaveTable()
    if canaccessvalue and not canaccessvalue(LFGEnhancedAccountDB) then return end
    if LFGEnhancedAccountDB == nil then LFGEnhancedAccountDB = {} end
    return Readable(LFGEnhancedAccountDB, "table")
end

function UI:SavePlan()
    if self.preview then return false end
    self.planRevision = (self.planRevision or 0) + 1
    local saved = SaveTable()
    if saved then saved.raidPlanner = { version = 1, slots = self.plan:Serialize() } end
end

local IMPORT_POPUP = "LFGEnhancedRaidCompImport"
local WHISPER_POPUP = "LFGEnhancedRaidCompWhisper"
local function SharingMessage(key, ...)
    print("|cffffd100LFG - How It Should Be:|r " .. F(key, ...))
end

function UI:CancelImport()
    if not self.importConfirmation then return end
    self.importConfirmation = nil
    StaticPopup_Hide(IMPORT_POPUP)
end

function UI:CancelWhisperShare()
    if not self.whisperConfirmation then return end
    self.whisperConfirmation, self.whisperPopup = nil, nil
    StaticPopup_Hide(WHISPER_POPUP)
end

function UI:CloseShareMenu()
    local menu = self.shareMenu
    if not menu then return end
    self.shareMenu = nil
    menu:Close()
end

function UI:UpdateSharingControls()
    if not self.shareButton or not self.frame:IsShown() then return end
    local preview, sending = self.preview ~= nil, Share:IsSending()
    local proposal
    if preview then
        if Share:GetSharedLink(self.preview) then proposal = self.preview end
    else proposal = Share:GetPending() end
    local previewChanged = self.sharePreview ~= preview
    if self.shareSending ~= sending or previewChanged then
        self.shareSending = sending
        self.shareButton:SetEnabled(preview or not sending)
        self.shareButton.label:SetText(T(preview and "My comp" or sending and "Sharing..." or "Share"))
    end
    if self.sharePending ~= proposal or previewChanged then
        self.sharePending = proposal
        self.importButton:SetEnabled(proposal ~= nil)
        self.importButton.label:SetText(proposal and not preview and F("Import (%d)", 1) or T("Import"))
    end
    if previewChanged then
        self.sharePreview = preview
        self.title:SetText(T(preview and "Shared composition" or "Raid Composition"))
        self.clearButton:SetEnabled(not preview)
    end
    if self.importConfirmation and self.importConfirmation.proposal ~= proposal then self:CancelImport() end
end

function UI:ShareComposition(channel, target)
    if not Share or not self.plan or self.preview or not self.frame or not self.frame:IsShown() then return false end
    self:CancelRename(); self:CancelDrag()
    -- Send creates its own synchronous snapshot before any queued chunks.
    local ok, reason = Share:Send(self.plan.slots, channel, target)
    if not ok then SharingMessage(reason) end
    return ok
end

function UI:AcceptWhisperShare(data, target)
    if not data or data ~= self.whisperConfirmation then return false end
    self:CancelWhisperShare()
    if self.preview or not self.frame:IsShown() or data.plan ~= self.plan or data.revision ~= (self.planRevision or 0) then
        SharingMessage("Your composition changed. Please share again.")
        return false
    end
    return self:ShareComposition("WHISPER", target)
end

function UI:PromptWhisperShare()
    if not Share or self.preview or not self.plan or not self.frame or not self.frame:IsShown() then return false end
    if not StaticPopupDialogs or not StaticPopup_Show then
        SharingMessage("Composition sharing is unavailable."); return false
    end
    self:CloseShareMenu(); self:CancelImport(); self:CancelRename(); self:CancelDrag(); self:CancelWhisperShare()
    local data = { plan = self.plan, revision = self.planRevision or 0 }
    self.whisperConfirmation = data
    if not StaticPopup_Show(WHISPER_POPUP, nil, nil, data) then
        self.whisperConfirmation = nil
        SharingMessage("Composition sharing is unavailable.")
        return false
    end
    return true
end

function UI:ShowShareMenu(owner)
    if not Share or self.preview or not self.plan or not self.frame or not self.frame:IsShown() then return false end
    if not MenuUtil or not MenuUtil.CreateContextMenu then
        SharingMessage("Composition sharing is unavailable."); return false
    end
    self:CloseShareMenu(); self:CancelWhisperShare()
    local plan, revision = self.plan, self.planRevision or 0
    local function Choose(channel)
        if self.preview or not self.frame:IsShown() or self.plan ~= plan or (self.planRevision or 0) ~= revision then return end
        if channel == "WHISPER" then self:PromptWhisperShare()
        else self:ShareComposition(channel) end
    end
    local menu = MenuUtil.CreateContextMenu(owner or self.frame, function(_, root)
        for _, destination in ipairs({ { "Party", "PARTY" }, { "Raid", "RAID" }, { "Guild", "GUILD" }, { "Whisper", "WHISPER" } }) do
            local channel = destination[2]
            local option = addon.Locale.MenuText(root:CreateButton(T(destination[1]), function() Choose(channel) end))
            option:SetEnabled(channel == "WHISPER" or Share:CanSend(channel))
        end
    end)
    if not menu then return false end
    self.shareMenu = menu
    menu:SetClosedCallback(function() if self.shareMenu == menu then self.shareMenu = nil end end)
    return true
end

function UI:AcceptImport(data)
    if not data or data ~= self.importConfirmation then return false end
    self.importConfirmation = nil
    if not self.frame:IsShown() or data.plan ~= self.plan or data.revision ~= (self.planRevision or 0) then
        SharingMessage("Your composition changed. Please import again.")
        return false
    end
    local slots, reason
    if data.preview then slots, reason = Share:TakeSnapshot(data.proposal)
    else slots, reason = Share:TakePending(data.proposal) end
    if not slots then SharingMessage(reason); return false end
    self:CancelRename(); self:CancelDrag()
    self:ClosePreview(true)
    self.plan = Plan.New(slots)
    self:SavePlan(); self:Refresh()
    SharingMessage("Composition imported.")
    return true
end

function UI:RequestImport()
    if not self.frame or not self.frame:IsShown() then return false end
    local proposal = Share and (self.preview or Share:GetPending())
    if not proposal then SharingMessage("No shared composition to import."); return false end
    if not StaticPopupDialogs or not StaticPopup_Show then
        SharingMessage("Composition sharing is unavailable."); return false
    end
    self:CloseShareMenu(); self:CancelWhisperShare(); self:CancelRename(); self:CancelDrag(); self:CancelImport()
    local data = { proposal = proposal, plan = self.plan, revision = self.planRevision or 0, preview = self.preview ~= nil }
    self.importConfirmation = data
    local dialog = StaticPopup_Show(IMPORT_POPUP, proposal.sender, proposal.count, data)
    if not dialog then
        self.importConfirmation = nil
        SharingMessage("Composition sharing is unavailable.")
        return false
    end
    return true
end

function UI:ShowShared(snapshot)
    if not Share or not self:IsEnabled() then return false end
    local slots, reason = Share:ViewSnapshot(snapshot)
    if not slots then SharingMessage(reason); return false end
    self:Build()
    self:CloseShareMenu(); self:CancelWhisperShare(); self:CancelImport(); self:CancelRename(); self:CancelDrag(); self:HoverRename(nil); self:StopMoving(); Leave()
    if not self.preview then self.ownPlan = self.plan end
    self.preview, self.plan = snapshot, Plan.New(slots)
    local shown = self.frame:IsShown()
    self:Show(LFGParentFrame)
    if shown then self:Refresh(); self:UpdateSharingControls() end
    return true
end

function UI:ClosePreview(skipRefresh)
    if not self.preview then return false end
    self:CancelImport(); self:CancelRename(); self:CancelDrag(); self:HoverRename(nil); Leave()
    self.plan, self.ownPlan, self.preview = self.ownPlan, nil, nil
    self:UpdateSharingControls()
    if not skipRefresh then self:Refresh() end
    return true
end

function UI:HandleSharedLink(link, button)
    if self.featureEnabled == false or button ~= "LeftButton" or not Share
        or type(Share.FindSharedLink) ~= "function" then return false end
    local snapshot, ours
    if addon.RaidCompChat then snapshot, ours = addon.RaidCompChat:FindLink(link)
    else snapshot, ours = Share:FindSharedLink(link) end
    if not ours then return false end
    if not snapshot then SharingMessage("Shared composition is no longer available."); return false end
    return self:ShowShared(snapshot)
end

function UI:ClearComposition()
    if self.preview or not self.plan then return false end
    self:CancelRename()
    if not self.plan:Clear() then return false end
    self:SavePlan(); self:Refresh()
    return true
end

if Share then
    Share.OnChanged = function() UI:UpdateSharingControls() end
    Share.OnMessage = SharingMessage
    Share.OnShared = function(snapshot, own)
        if addon.RaidCompChat then addon.RaidCompChat:OnShared(snapshot, own); return end
        local link = Share:GetSharedLink(snapshot)
        if not link then
            if own then SharingMessage("Composition sent to your group.")
            else SharingMessage("%s shared a raid composition. Open Raid Comp to import it.", snapshot.sender) end
            return
        end
        local clickable = "|cffffd100|H" .. link .. "|h[" .. T("Click") .. "]|h|r"
        SharingMessage("%s: Here is the raid comp %s", snapshot.sender, clickable)
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("SetItemRef", function(_, link, _, button) UI:HandleSharedLink(link, button) end, UI)
    end
end

function UI:HoverRename(slot)
    if slot and (self.preview or not slot.member or self.drag or self.moving) then slot = nil end
    if self.renameHoverSlot == slot then return end
    local previous = self.renameHoverSlot
    self.renameHoverSlot = slot
    if previous then previous.renameButton:Hide() end
    if slot then slot.renameButton:Show() end
end

function UI:CancelRename()
    local target = self.renameTarget
    if not target then return end
    self.renameTarget = nil
    self.slots[target.index].label:Show()
    self.renameEdit:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    self.renameEdit:ClearFocus()
    self.renameEdit:Hide()
end

function UI:RenameMember(index, name, expected)
    if self.preview then return false end
    if not self.frame or not self.frame:IsShown() or self.drag or self.moving then return false end
    local value = self.plan.slots[index]
    if not value or expected and value ~= expected or not self.plan:Rename(index, name) then return false end
    self:SavePlan()
    local slot, renamed = self.slots[index], self.plan.slots[index]
    local member = slot and slot.member
    if member and member.class == renamed.class and member.spec == renamed.spec then
        member.name = renamed.name
        slot.label:SetText(BuildName(member.class, member.spec, member.name))
    else self:Refresh() end
    return true
end

function UI:BeginRename(index)
    if self.preview then return false end
    if not self.frame or not self.frame:IsShown() or self.drag or self.moving then return false end
    local value = self.plan.slots[index]
    if not value then return false end
    self:CancelRename(); Leave()
    local slot, edit = self.slots[index], self.renameEdit
    self.renameTarget = { index = index, value = value,
        text = BuildName(value.class, value.spec, value.name) }
    edit:ClearAllPoints(); edit:SetPoint("LEFT", slot.label, "LEFT")
    edit:SetFrameLevel(slot:GetFrameLevel() + 2)
    edit:SetText(self.renameTarget.text)
    edit:SetTextColor(slot.label:GetTextColor())
    slot.label:Hide(); edit:Show(); edit:HighlightText(); edit:SetFocus()
    edit:RegisterEvent("GLOBAL_MOUSE_DOWN")
    return true
end

function UI:CancelDrag()
    local press = self.buildPress
    self.buildPress = nil
    if press then press.button.dragged = true end
    self.drag = nil
    if self.ghost then
        self.ghost:UnregisterEvent("GLOBAL_MOUSE_UP")
        self.ghost:SetScript("OnUpdate", nil); self.ghost:Hide()
    end
end

function UI:StopMoving()
    if not self.moving then return end
    self.frame:StopMovingOrSizing()
    self.moving, self.moved = nil, true
end

function UI:BeginDrag(specID, fromIndex, source)
    if self.preview then return end
    if not self.frame or not self.frame:IsShown() or self.moving then return end
    local value = fromIndex and self.plan.slots[fromIndex]
    local spec = specID and Data.specs[specID]
    if not value and not spec then return end
    self:HoverRename(nil)
    self:CancelRename()
    self:CancelDrag()
    self.drag = { spec = spec and spec.id, from = fromIndex, offsetX = 0, offsetY = 0 }
    Leave()
    SetBuildTile(self.ghost, value and value.class or spec.class, value and value.spec or spec and spec.id, value and value.name)
    self.ghost:SetScale(self.frame:GetEffectiveScale() / UIParent:GetEffectiveScale())
    local x, y = GetCursorPosition()
    if source then
        local centerX, centerY = source:GetCenter()
        local sourceScale, ghostScale = source:GetEffectiveScale(), self.ghost:GetEffectiveScale()
        self.drag.offsetX = (centerX * sourceScale - x) / ghostScale
        self.drag.offsetY = (centerY * sourceScale - y) / ghostScale
    end
    PositionDrag(self.ghost, nil, x, y)
    self.ghost:Show()
    self.ghost:SetScript("OnUpdate", PositionDrag)
    self.ghost:RegisterEvent("GLOBAL_MOUSE_UP")
end

function UI:FinishDrag(targetIndex)
    if self.preview then return end
    local drag = self.drag
    self:CancelDrag()
    if not drag or not self.frame or not self.frame:IsShown() then return end
    if not targetIndex then
        for index, slot in ipairs(self.slots) do
            if slot:IsMouseOver() then targetIndex = index; break end
        end
    end
    local changed = targetIndex and (drag.from and self.plan:Move(drag.from, targetIndex)
        or not drag.from and self.plan:Set(targetIndex, drag.spec))
    if changed then self:SavePlan(); self:Refresh() end
end

function UI:SelectSpec(specID)
    if self.preview then return end
    local spec = Data.specs[specID]
    if not spec then return end
    self.selectedSpec = specID
    self:RefreshPalette()
end

function UI:Place(index)
    if self.preview then return false end
    if self.frame and self.frame:IsShown() and self.selectedSpec and self.plan:Set(index, self.selectedSpec) then
        self:SavePlan(); self:Refresh()
    end
end

function UI:AddSpec(specID)
    if self.preview then return false end
    if not self.frame or not self.frame:IsShown() or self.drag or self.moving then return false end
    for index = 1, 40 do
        if not self.plan.slots[index] then
            if not self.plan:Set(index, specID) then return false end
            self:SavePlan(); self:Refresh()
            return true
        end
    end
    return false
end

function UI:SlotTooltip(slot)
    local member = slot.member
    if not member then
        Tooltip(slot, T("Group slot"), { T(self.preview and "Shared compositions are read-only. Import to edit."
            or "Drag a build here, or click a build to fill the first open slot.") })
        return
    end
    local spec = member.spec and Data.specs[member.spec]
    local hint = T(self.preview and "Shared compositions are read-only. Import to edit." or "Drag to move or swap.")
    Tooltip(slot, spec and T(spec.label) .. " - " .. ClassName(member.class) or ClassName(member.class),
        member.name and { member.name, hint } or { hint })
end

function UI:CoverageTooltip(button)
    Leave()
    self.abilityTooltip:Show(button, button.row, button.state == "present")
end

function UI:RefreshPalette()
    if not self.frame then return end
    local selected = not self.preview and self.specButtonByID[self.selectedSpec] or nil
    if selected == self.selectedSpecButton then return end
    local previous = self.selectedSpecButton
    if previous then
        previous.selectedMark:Hide()
    end
    if selected then
        selected.selectedMark:Show()
    end
    self.selectedSpecButton = selected
end

local function LayoutCoverageWarning(button, count)
    local labelWidth = COVERAGE_LABEL_WIDTH
    if count > 0 then
        local right = COVERAGE_CHECK_INSET
        if count > 1 then right = right - 1 - math.ceil(button.providerLabel:GetUnboundedStringWidth()) end
        labelWidth = math.min(labelWidth, right - COVERAGE_LABEL_INSET - COVERAGE_WARNING_SIZE - 2 * COVERAGE_WARNING_GAP)
        local nameWidth = math.ceil(button.label:GetUnboundedStringWidth())
        local offset = math.min(nameWidth, labelWidth) + COVERAGE_WARNING_GAP
        if button.warningOffset ~= offset then
            button.warning:SetPoint("LEFT", button.label, "LEFT", offset, 0)
            button.warningOffset = offset
        end
    end
    if button.label:GetWidth() ~= labelWidth then button.label:SetWidth(labelWidth) end
end

function UI:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    local target = self.renameTarget
    if target and self.plan.slots[target.index] ~= target.value then self:CancelRename() end
    self.members = self.plan:Members()
    local visual = {}
    local counts = self.compositionCounts
    counts.TOTAL, counts.TANK, counts.HEALER, counts.RANGED, counts.MELEE, counts.UNKNOWN = #self.members, 0, 0, 0, 0, 0
    for _, member in ipairs(self.members) do
        visual[member.index] = member
        local key = self.specCategories[member.spec] or "UNKNOWN"
        counts[key] = counts[key] + 1
    end
    counts.DAMAGER = counts.RANGED + counts.MELEE
    for _, field in ipairs(countFields) do
        local label, value = self.countLabels[field.key], counts[field.key]
        if label.value ~= value then
            label.value = value; label:SetText(F(field.text, value))
            if field.key == "UNKNOWN" then label:SetShown(value > 0) end
        end
    end
    for index = 1, 40 do
        local slot, member = self.slots[index], visual[index]
        slot.member = member
        SetBuildTile(slot, member and member.class, member and member.spec, member and member.name)
    end
    if self.renameHoverSlot and not self.renameHoverSlot.member then self:HoverRename(nil) end
    self.analysis = Data.Analyze(self.members)
    for _, button in ipairs(self.coverageRows) do
        local value = self.analysis.coverage[button.row.id]
        local count = value.known + value.possible
        local state = count > 0 and "present" or "missing"
        if count ~= button.providerCount then
            if count > 1 then button.providerLabel:SetText("x" .. count) end
            button.providerLabel:SetShown(count > 1)
            if button.warning then LayoutCoverageWarning(button, count) end
            button.providerCount = count
        end
        if state ~= button.state then
            local style = coverageStyles[state]
            button:SetBackdropColor(unpack(style.background))
            button:SetBackdropBorderColor(unpack(style.border))
            button.icon:SetDesaturated(state == "missing")
            button.icon:SetAlpha(state == "present" and 1 or .5)
            button.badge:SetShown(state == "present")
            if button.warning then button.warning:SetShown(state == "present") end
            button.label:SetTextColor(unpack(Color(state == "present" and "text" or "muted",
                state == "present" and textColor or mutedColor)))
            button.state = state
        end
    end
    self.summary:SetText(F("%d / 40 members", #self.members))
    self:RefreshPalette()
end

function UI:Build()
    if self.frame then return end
    self.fonts = {}
    for _, settings in ipairs({ { "body", GameFontHighlightSmall, 13 }, { "small", GameFontHighlightSmall, 12 },
        { "heading", GameFontNormal, 14 }, { "title", GameFontNormalLarge, 16 } }) do
        local font = CreateFont("LFGEnhancedRaidComp" .. settings[1] .. "Font")
        font:CopyFontObject(addon.Locale.Font(settings[2])); font:SetFontHeight(settings[3])
        self.fonts[settings[1]] = font
    end
    self.abilityTooltip = addon.RaidCompTooltip.Create(self.fonts)
    local database = Readable(LFGEnhancedAccountDB, "table")
    local saved = database and Readable(database.raidPlanner, "table")
    self.plan = Plan.New(saved and Readable(saved.version, "number") == 1 and saved.slots)
    local frame = Panel(UIParent, Color("window", background))
    self.frame = frame
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetFrameLevel(20)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:Hide()
    _G.LFGEnhancedRaidCompFrame = frame
    UISpecialFrames[#UISpecialFrames + 1] = "LFGEnhancedRaidCompFrame"

    local titlebar = Panel(frame, Color("headerBottom", { .075, .05, .025, 1 }))
    self.titlebar = titlebar
    titlebar:SetPoint("TOPLEFT", 5, -5); titlebar:SetPoint("TOPRIGHT", -5, -5); titlebar:SetHeight(31)
    titlebar:EnableMouse(true); titlebar:RegisterForDrag("LeftButton")
    titlebar:SetScript("OnDragStart", function(_, button)
        if button ~= "LeftButton" or self.drag or self.moving or not frame:IsShown() then return end
        self:CancelRename(); self:HoverRename(nil); frame:StartMoving(); self.moving = true
    end)
    titlebar:SetScript("OnDragStop", function() self:StopMoving() end)
    local brand = Label(titlebar, T("LFG - How It Should Be"), self.fonts.body)
    brand:SetPoint("LEFT", 12, 0); brand:SetWidth(360)
    brand:SetTextColor(unpack(Color("heading", headingColor)))
    local title = Label(titlebar, T("Raid Composition"), self.fonts.title)
    self.title = title
    title:SetPoint("CENTER"); title:SetTextColor(unpack(Color("heading", headingColor)))
    local close = addon.CreateClosePanelButton(frame, Label)
    close:SetFrameLevel(titlebar:GetFrameLevel() + 1)
    close:SetPoint("TOPRIGHT", -6, -7)
    close:SetScript("OnClick", function()
        addon.Appearance:PlayClickSound()
        frame:Hide()
    end)
    if Share then
        self.shareButton = Button(frame, T("Share"), 136)
        self.shareButton:SetHeight(22)
        self.shareButton:SetPoint("TOPRIGHT", -52, -10)
        self.importButton = Button(frame, T("Import"), 112)
        self.importButton:SetHeight(22)
        self.importButton:SetPoint("TOPRIGHT", -196, -10)
        self.shareButton:SetFrameLevel(titlebar:GetFrameLevel() + 1)
        self.importButton:SetFrameLevel(titlebar:GetFrameLevel() + 1)
        self.importButton:SetEnabled(false)
        if self.importButton.SetMotionScriptsWhileDisabled then self.importButton:SetMotionScriptsWhileDisabled(true) end
        self.shareButton:SetScript("OnClick", function(button)
            if self.preview then
                addon.Appearance:PlayClickSound()
                self:ClosePreview()
            else
                self:ShowShareMenu(button)
            end
        end)
        -- The native confirmation dialog supplies the Import sound.
        self.importButton:SetScript("OnClick", function() self:RequestImport() end)
        self.shareButton:SetScript("OnEnter", function(button)
            Tooltip(button, T(self.preview and "My comp" or "Share"), {
                T(self.preview and "Return to your composition." or "Choose where to share this composition.") })
        end)
        self.importButton:SetScript("OnEnter", function(button)
            local proposal = self.preview or Share:GetPending()
            Tooltip(button, T("Import"), proposal and {
                F("Shared by %s (%d members).", proposal.sender, proposal.count),
                T("You will be asked before replacing your composition."),
            } or { T("A group member must share a composition first.") })
        end)
        self.shareButton:SetScript("OnLeave", Leave)
        self.importButton:SetScript("OnLeave", Leave)
        if StaticPopupDialogs then
            local function EndImport(_, data)
                if self.importConfirmation == data then self.importConfirmation = nil end
            end
            StaticPopupDialogs[IMPORT_POPUP] = {
                text = T("Import %s's composition (%d members)?\n\nThis replaces your current composition."),
                button1 = T("Import"), button2 = T("Cancel"),
                OnAccept = function(_, data) self:AcceptImport(data) end,
                OnCancel = EndImport, OnHide = EndImport,
                timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
            }
            local function EndWhisper(popup, data)
                if self.whisperConfirmation == data then self.whisperConfirmation = nil end
                if self.whisperPopup == popup then self.whisperPopup = nil end
            end
            StaticPopupDialogs[WHISPER_POPUP] = {
                text = T("Whisper to player") .. "\n" .. T("Player name"),
                button1 = T("Send"), button2 = T("Cancel"), hasEditBox = true,
                OnShow = function(popup)
                    self.whisperPopup = popup
                    local edit = popup:GetEditBox()
                    edit:SetMaxLetters(100); edit:SetText(""); edit:SetFocus()
                end,
                OnAccept = function(popup, data) self:AcceptWhisperShare(data, popup:GetEditBox():GetText()) end,
                OnCancel = EndWhisper, OnHide = EndWhisper,
                EditBoxOnEnterPressed = function(edit, data)
                    local popup = self.whisperPopup
                    if popup and popup:GetEditBox() == edit then self:AcceptWhisperShare(data, edit:GetText()) end
                end,
                EditBoxOnEscapePressed = function() self:CancelWhisperShare() end,
                timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
            }
        end
        self:UpdateSharingControls()
    end
    self.clearButton = Button(frame, T("Clear plan"), 96); self.clearButton:SetPoint("TOPLEFT", 429, -40)
    self.clearButton:SetScript("OnClick", function()
        addon.Appearance:PlayClickSound()
        self:ClearComposition()
    end)

    local edit = CreateFrame("EditBox", nil, frame, "BackdropTemplate")
    self.renameEdit = edit
    edit:SetSize(72, 22); edit:SetFontObject(self.fonts.small)
    edit:SetAutoFocus(false); edit:SetMaxLetters(40)
    edit:SetBackdrop(tileBackdrop); edit:SetBackdropColor(.025, .025, .025, 1)
    edit:SetBackdropBorderColor(unpack(Color("border", border)))
    edit:SetScript("OnEnterPressed", function()
        local target = self.renameTarget
        if target and edit:GetText() ~= target.text then
            self:RenameMember(target.index, edit:GetText(), target.value)
        end
        self:CancelRename()
    end)
    edit:SetScript("OnEscapePressed", function() self:CancelRename() end)
    edit:SetScript("OnEditFocusLost", function() self:CancelRename() end)
    edit:SetScript("OnHide", function() self:CancelRename() end)
    edit:SetScript("OnEvent", function()
        if not edit:IsMouseOver() then self:CancelRename() end
    end)
    edit:Hide()

    self.rosterTitle = Label(frame, T("Raid groups"), self.fonts.heading)
    self.rosterTitle:SetPoint("TOPLEFT", 267, -46); self.rosterTitle:SetWidth(150)
    self.rosterTitle:SetTextColor(unpack(Color("heading", headingColor)))
    self.paletteTitle = Label(frame, T("Builds"), self.fonts.heading)
    self.paletteTitle:SetPoint("TOPLEFT", 8, -46); self.paletteTitle:SetWidth(248)
    self.paletteTitle:SetTextColor(unpack(Color("heading", headingColor)))
    self.slots, self.groupHeadings, self.groupCards = {}, {}, {}
    for group = 1, 8 do
        local card = Panel(frame)
        self.groupCards[group] = card
        card:SetSize(CARD_WIDTH, 164)
        card:SetPoint("TOPLEFT", 267 + ((group - 1) % 2) * 132, -68 - math.floor((group - 1) / 2) * 168)
        local header = card:CreateTexture(nil, "ARTWORK")
        header:SetPoint("TOPLEFT", 4, -3); header:SetPoint("TOPRIGHT", -4, -3); header:SetHeight(18)
        header:SetColorTexture(unpack(Color("headerBottom", { .07, .05, .03, 1 })))
        local heading = Label(card, F("Group %d", group), self.fonts.heading)
        heading:SetPoint("TOPLEFT", 5, -3); heading:SetSize(CARD_WIDTH - 10, 18)
        heading:SetJustifyH("CENTER"); heading:SetJustifyV("MIDDLE")
        heading:SetTextColor(unpack(Color("heading", headingColor)))
        self.groupHeadings[group] = heading
        for position = 1, 5 do
            local index = (group - 1) * 5 + position
            local slot = BuildTile(card, true)
            slot.label:SetWidth(72)
            slot:SetPoint("TOPLEFT", 3, -23 - (position - 1) * 28)
            slot:RegisterForClicks("LeftButtonUp", "RightButtonUp"); slot:RegisterForDrag("LeftButton")
            SetBuildTile(slot)
            slot:SetScript("OnClick", function(_, button)
                if self.preview then return end
                if slot.dragged then slot.dragged = nil; return end
                if self.drag then return end
                if button == "RightButton" then
                    self:CancelRename()
                    if self.plan:Remove(index) then
                        addon.Appearance:PlayClickSound()
                        self:SavePlan()
                        self:Refresh()
                    end
                end
            end)
            slot:SetScript("OnMouseDown", function(_, button)
                if self.preview then return end
                slot.dragged = nil
                if button == "LeftButton" and slot.member then self:BeginDrag(nil, index, slot) end
            end)
            slot:SetScript("OnMouseUp", function(_, button)
                if button == "LeftButton" and self.drag and self.drag.from == index then self:FinishDrag() end
            end)
            slot:SetScript("OnDragStart", function()
                if self.preview then return end
                slot.dragged = true
                if not self.drag or self.drag.from ~= index then self:BeginDrag(nil, index, slot) end
            end)
            slot:SetScript("OnDragStop", function() self:FinishDrag() end)
            local function LeaveSlot()
                Leave()
                if not slot:IsMouseOver() then self:HoverRename(nil) end
            end
            slot:SetScript("OnEnter", function() self:HoverRename(slot); self:SlotTooltip(slot) end)
            slot:SetScript("OnLeave", LeaveSlot)
            local rename = CreateFrame("Button", nil, slot)
            slot.renameButton = rename
            rename:SetSize(18, 26); rename:SetPoint("RIGHT", 0, 0)
            rename:SetFrameLevel(slot:GetFrameLevel() + 1)
            local pencil = "Interface\\AddOns\\LFG - How It Should Be\\RaidCompPencil.tga"
            rename:SetNormalTexture(pencil)
            rename:SetHighlightTexture(pencil, "BLEND")
            local normal, highlight = rename:GetNormalTexture(), rename:GetHighlightTexture()
            for _, texture in ipairs({ normal, highlight }) do
                texture:ClearAllPoints(); texture:SetPoint("CENTER"); texture:SetSize(16, 16)
            end
            highlight:SetVertexColor(1, .82, .30)
            rename:RegisterForClicks("LeftButtonUp")
            rename:SetAlpha(.55)
            rename:SetScript("OnClick", function()
                if self:BeginRename(index) then addon.Appearance:PlayClickSound() end
            end)
            rename:SetScript("OnEnter", function()
                self:HoverRename(slot)
                Tooltip(rename, T("Rename member"), { T("Leave blank to use the build name.") })
            end)
            rename:SetScript("OnLeave", LeaveSlot); rename:Hide()
            self.slots[index] = slot
        end
    end

    local settingsLink = CreateFrame("Button", nil, frame)
    self.settingsLink = settingsLink
    settingsLink:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 267, 16)
    settingsLink:SetSize(GRID_WIDTH, 18)
    local arrowSize, arrowGap = 12, 5
    local linkLabel = Label(settingsLink, T("Disable Raid Comp in Settings"), self.fonts.small)
    linkLabel:SetWidth(math.min(GRID_WIDTH - arrowSize - arrowGap, math.ceil(linkLabel:GetUnboundedStringWidth()) + 4))
    linkLabel:SetPoint("CENTER", settingsLink, "CENTER", (arrowSize + arrowGap) / 2, 0)
    linkLabel:SetJustifyH("CENTER")
    linkLabel:SetJustifyV("MIDDLE")
    local linkArrow = settingsLink:CreateTexture(nil, "ARTWORK")
    linkArrow:SetTexture("Interface\\AddOns\\LFG - How It Should Be\\SortDirection.tga")
    linkArrow:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
    linkArrow:SetSize(arrowSize, arrowSize)
    linkArrow:SetPoint("RIGHT", linkLabel, "LEFT", -arrowGap, 0)
    local function PaintLink(hovered)
        local color = hovered and Color("heading", headingColor) or Color("muted", { .80, .74, .63, 1 })
        linkLabel:SetTextColor(unpack(color))
        linkArrow:SetVertexColor(unpack(color))
    end
    PaintLink(false)
    settingsLink:SetScript("OnEnter", function() PaintLink(true) end)
    settingsLink:SetScript("OnLeave", function() PaintLink(false) end)
    settingsLink:SetScript("OnClick", function()
        addon.Appearance:PlayClickSound()
        addon.Options:Show("features")
    end)

    self.palette = Panel(frame, Color("panel", { .075, .06, .045, 1 }))
    self.palette:SetSize(254, 594); self.palette:SetPoint("TOPLEFT", 5, -68)
    self.countPanel = CreateFrame("Frame", nil, frame)
    self.countPanel:SetSize(254, 104); self.countPanel:SetPoint("TOPLEFT", 5, -668)
    self.summary = Label(self.countPanel, "")
    self.summary:SetPoint("TOPLEFT", 6, -6); self.summary:SetSize(242, 18); self.summary:SetJustifyH("CENTER")
    self.countLabels, self.compositionCounts = {}, {}
    for _, field in ipairs(countFields) do
        local label = Label(self.countPanel, "")
        label:SetPoint("TOPLEFT", field.x, -field.y); label:SetSize(116, 18)
        label:SetJustifyH("CENTER")
        self.countLabels[field.key] = label
    end
    local instruction = Label(self.palette, T("Click a build or drag it into a group."), self.fonts.small)
    instruction:SetPoint("TOPLEFT", 6, -6); instruction:SetSize(242, 24); instruction:SetWordWrap(true)
    instruction:SetTextColor(unpack(Color("muted", mutedColor)))
    self.paletteGroups, self.specButtons, self.specButtonByID, self.specCategories = {}, {}, {}, {}
    local paletteY = 34
    for _, group in ipairs(buildGroups) do
        local card = Panel(self.palette)
        local columnRows = { 0, 0 }
        for _, specID in ipairs(group.specs) do
            local column = group.leftClasses[Data.specs[specID].class] and 1 or 2
            columnRows[column] = columnRows[column] + 1
        end
        local cardHeight = 22 + math.max(columnRows[1], columnRows[2]) * 28
        card:SetSize(254, cardHeight); card:SetPoint("TOPLEFT", 0, -paletteY)
        card.role, card.specIDs = group.label, group.specs
        self.paletteGroups[#self.paletteGroups + 1] = card
        local heading = Label(card, T(group.label), self.fonts.heading)
        card.label = heading
        heading:SetPoint("TOPLEFT", 6, -4); heading:SetWidth(242); heading:SetTextColor(unpack(Color("heading", headingColor)))
        columnRows[1], columnRows[2] = 0, 0
        for _, specID in ipairs(group.specs) do
            local spec = Data.specs[specID]
            self.specCategories[specID] = group.countKey
            local column = group.leftClasses[spec.class] and 1 or 2
            local chip = BuildTile(card)
            chip:SetPoint("TOPLEFT", 4 + (column - 1) * 126, -22 - columnRows[column] * 28)
            columnRows[column] = columnRows[column] + 1
            chip.spec = spec
            SetBuildTile(chip, spec.class, spec.id)
            chip.selectedMark = chip:CreateTexture(nil, "OVERLAY")
            chip.selectedMark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            chip.selectedMark:SetSize(12, 12); chip.selectedMark:SetPoint("BOTTOMLEFT", 12, 1); chip.selectedMark:Hide()
            chip:RegisterForDrag("LeftButton")
            chip:SetScript("OnMouseDown", function(_, button)
                if self.preview then return end
                if button ~= "LeftButton" then return end
                if self.drag or self.buildPress then self:CancelDrag() end
                chip.dragged = nil
                self:CancelRename()
                local x, y = GetCursorPosition()
                self.buildPress = { button = chip, x = x, y = y }
                self:SelectSpec(spec.id)
            end)
            chip:SetScript("OnMouseUp", function(_, button)
                if button ~= "LeftButton" then return end
                local press = self.buildPress
                if press and press.button == chip then
                    self.buildPress = nil
                    local x, y = GetCursorPosition()
                    -- Treat even a one-pixel move as a drag, below the native
                    -- preview threshold. Half a pixel tolerates cursor rounding.
                    if math.abs(x - press.x) > .5 or math.abs(y - press.y) > .5 then chip.dragged = true end
                end
                if self.drag and not self.drag.from and self.drag.spec == spec.id then
                    self:FinishDrag()
                end
            end)
            chip:SetScript("OnClick", function()
                if self.preview then return end
                if chip.dragged then chip.dragged = nil; return end
                if self.drag and not self.drag.from and self.drag.spec == spec.id then self:CancelDrag() end
                addon.Appearance:PlayClickSound()
                self:SelectSpec(spec.id)
                self:AddSpec(spec.id)
            end)
            chip:SetScript("OnDragStart", function()
                if self.preview then return end
                chip.dragged = true; self:SelectSpec(spec.id)
                if not self.drag or self.drag.from or self.drag.spec ~= spec.id then self:BeginDrag(spec.id) end
            end)
            chip:SetScript("OnDragStop", function() self:FinishDrag() end)
            chip:SetScript("OnEnter", function()
                Tooltip(chip, T(spec.label) .. " - " .. ClassName(spec.class),
                    { T(self.preview and "Shared compositions are read-only. Import to edit."
                        or "Click to add to the first open slot, or drag into a specific slot.") })
            end)
            chip:SetScript("OnLeave", Leave)
            self.specButtons[#self.specButtons + 1] = chip
            self.specButtonByID[specID] = chip
        end
        paletteY = paletteY + cardHeight + 6
    end

    local coverage = Panel(frame, Color("panel", { .075, .06, .045, 1 }))
    self.coveragePanel = coverage
    coverage:SetPoint("TOPLEFT", 533, -40); coverage:SetSize(462, HEIGHT - 50)
    self.coverageRows, self.coverageCards, self.coverageHeadings = {}, {}, {}
    local columnY = { 5, 5 }
    for _, group in ipairs(coverageGroups) do
        local card = Panel(coverage)
        local height = 28 + #group.rows * 23
        card.group = group
        card:SetSize(223, height); card:SetPoint("TOPLEFT", 5 + (group.column - 1) * 229, -columnY[group.column])
        self.coverageCards[#self.coverageCards + 1] = card
        local heading = Label(card, T(group.label), self.fonts.title)
        heading:SetPoint("TOPLEFT", 5, -3); heading:SetSize(213, 20)
        heading:SetTextColor(unpack(Color("heading", headingColor)))
        self.coverageHeadings[#self.coverageHeadings + 1] = heading
        for index, entry in ipairs(group.rows) do
            local row = Data.rows[entry[1]]
            local button = CreateFrame("Button", nil, card, "BackdropTemplate")
            button:SetSize(213, 22)
            button:SetPoint("TOPLEFT", 5, -26 - (index - 1) * 23)
            button:SetBackdrop(tileBackdrop)
            button.row, button.shortLabel = row, T(entry[2])
            button.icon = button:CreateTexture(nil, "ARTWORK")
            button.icon:SetPoint("TOPLEFT", 3, -1); button.icon:SetSize(20, 20)
            button.icon:SetTexture(row.sources[1].icon); button.icon:SetTexCoord(.08, .92, .08, .92)
            button.label = Label(button, button.shortLabel)
            button.label:SetPoint("LEFT", COVERAGE_LABEL_INSET, 0); button.label:SetWidth(COVERAGE_LABEL_WIDTH)
            if row.coverageWarning then
                button.warning = button:CreateTexture(nil, "OVERLAY")
                button.warning:SetAtlas("transmog-icon-warning-small", false)
                button.warning:SetSize(COVERAGE_WARNING_SIZE, COVERAGE_WARNING_SIZE)
                button.warning:Hide()
            end
            button.badge = button:CreateTexture(nil, "ARTWORK")
            button.badge:SetPoint("TOPLEFT", COVERAGE_CHECK_INSET, -3); button.badge:SetSize(16, 16)
            button.badge:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            button.badge:SetVertexColor(.35, 1, .35)
            button.providerLabel = Label(button, "", self.fonts.small)
            button.providerLabel:SetPoint("RIGHT", button.badge, "LEFT", -1, 0)
            button.providerLabel:SetSize(26, 16); button.providerLabel:SetJustifyH("RIGHT")
            button.providerLabel:Hide()
            button:SetScript("OnEnter", function() self:CoverageTooltip(button) end)
            button:SetScript("OnLeave", function() self.abilityTooltip:LeaveOwner(button) end)
            self.coverageRows[#self.coverageRows + 1] = button
        end
        columnY[group.column] = columnY[group.column] + height + 6
    end
    self.ghost = BuildTile(UIParent)
    self.ghost:SetAlpha(.8)
    self.ghost:SetFrameStrata("TOOLTIP"); self.ghost:EnableMouse(false); self.ghost:Hide()
    self.ghost:SetScript("OnEvent", function(_, _, button)
        if button == "LeftButton" and self.drag then self:FinishDrag() end
    end)
    frame:SetScript("OnShow", function() self:Refresh(); self:UpdateSharingControls() end)
    frame:SetScript("OnHide", function()
        self:ClosePreview(true)
        self:CloseShareMenu(); self:CancelWhisperShare(); self:CancelImport(); self:StopMoving(); self:CancelRename(); self:CancelDrag(); self:HoverRename(nil); Leave()
    end)
end

function UI.AttachLauncherPlacement(finder, tab)
    local who, gap = finder.WhoListingTab, 2
    local offset, queued = gap, false
    UI.launcher = tab
    tab:SetShown(UI:IsEnabled())
    tab:SetPoint("TOPLEFT", who, "BOTTOMLEFT", 0, -offset)

    local function ScreenBounds(frame)
        local left, bottom, width, height = frame:GetRect()
        local scale = Readable(frame:GetEffectiveScale(), "number")
        left, bottom = Readable(left, "number"), Readable(bottom, "number")
        width, height = Readable(width, "number"), Readable(height, "number")
        if not (left and bottom and width and height and width > 0 and height > 0 and scale and scale > 0) then return end
        return left * scale, bottom * scale, (left + width) * scale, (bottom + height) * scale
    end

    local function Place()
        queued = false
        if not finder:IsVisible() or not tab:IsVisible() then return end
        local point, relative, relativePoint, x, y = tab:GetPoint()
        -- A skin that manages the whole rail can replace our anchor.
        if tab:GetNumPoints() ~= 1 or point ~= "TOPLEFT" or relative ~= who
            or relativePoint ~= "BOTTOMLEFT" or x ~= 0 or y ~= -offset then return end

        local left, belowWho = ScreenBounds(who)
        local _, _, finderRight = ScreenBounds(finder)
        local _, screenBottom = ScreenBounds(UIParent)
        local scale = tab:GetEffectiveScale()
        local width, height = tab:GetSize()
        if not (left and finderRight and screenBottom and scale > 0 and width > 0 and height > 0) then return end
        local railLeft, right = math.max(left, finderRight), left + width * scale
        if railLeft >= right then return end
        local firstTop = belowWho - gap * scale
        local occupied = {}
        for _, child in ipairs({ finder:GetChildren() }) do
            child = Readable(child)
            if child and child ~= tab and not child:IsForbidden()
                and Readable(child:IsVisible(), "boolean") == true then
                local l, b, r, t = ScreenBounds(child)
                if l and l < right and r > railLeft and b < firstTop and t > screenBottom then
                    occupied[#occupied + 1] = { bottom = b, top = t }
                end
            end
        end

        local pitch, screenHeight = height + gap, height * scale
        local lastSlot = math.floor((firstTop - screenBottom - screenHeight) / (pitch * scale))
        for slot = 0, lastSlot do
            local top = firstTop - slot * pitch * scale
            local blocked = false
            for _, bounds in ipairs(occupied) do
                if bounds.bottom < top and bounds.top > top - screenHeight then
                    blocked = true
                    break
                end
            end
            if not blocked then
                local nextOffset = gap + slot * pitch
                if nextOffset ~= offset then
                    offset = nextOffset
                    tab:ClearAllPoints()
                    tab:SetPoint("TOPLEFT", who, "BOTTOMLEFT", 0, -offset)
                end
                return
            end
        end
    end

    local function OnShow()
        if queued or not tab:IsVisible() then return end
        queued = true
        -- Let other OnShow handlers finish arranging their tabs first.
        C_Timer.After(0, Place)
    end
    finder:HookScript("OnShow", OnShow)
    tab:HookScript("OnShow", OnShow)
    OnShow()
end

function UI:Show(anchor)
    if not self:IsEnabled() then return end
    self:Build()
    local frame = self.frame
    if frame:IsShown() then return end
    local scale = math.min(1, (UIParent:GetWidth() - 20) / WIDTH, (UIParent:GetHeight() - 20) / HEIGHT)
    frame:SetScale(scale)
    if not self.moved then
        frame:ClearAllPoints()
        local parentScale = UIParent:GetEffectiveScale()
        local right = anchor and anchor:IsVisible() and anchor:GetRight()
        local left = right and anchor:GetLeft()
        local anchorScale = right and anchor:GetEffectiveScale() / parentScale
        if right and right * anchorScale + WIDTH * scale + 8 <= UIParent:GetWidth() then
            frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8 / scale, 0)
        elseif left and left * anchorScale >= WIDTH * scale + 8 then
            frame:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -8 / scale, 0)
        else frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0) end
    end
    frame:Show()
end

function UI:Toggle(anchor)
    if self.frame and self.frame:IsShown() then self.frame:Hide() else self:Show(anchor) end
end

SLASH_LFGHOWITSHOULDBERAID1 = "/lfgraid"
SlashCmdList.LFGHOWITSHOULDBERAID = function() UI:Toggle() end
