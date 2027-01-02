-- Rollback release 1.9.4: browser behavior restored from 1.9.1.
local addonName = ...
local addon = LFGEnhanced
local theme = addon.Theme and addon.Theme.colors
local filters = addon.Filters
local whisperInbox = addon.WhisperInbox
local requests = addon.Requests
local AUTO_MATCH_ENABLED = false

local DETAIL_SIZE = { width = 328, minimum = 180 }
local WHISPER_SIZE = { width = 438, minimum = 252, preferRight = true }
local WHISPER_MIN_HEIGHT, WHISPER_MAX_HEIGHT, WHISPER_GAP = 155, 306, 8
local WHISPER_LEFT_INSET, WHISPER_TOP_INSET, WHISPER_BOTTOM_INSET = 6, 5, 10
local DETAIL_TAB_GAP, DETAIL_SIDE_GAP = 56, 8
local PANE_GAP = 10
local BROWSE_SIZE = { width = 1000, height = 600 }
local BROWSE_MIN_SIZE = { width = 900, height = 450 }
local FOOTER_PADDING, WHISPER_BUTTON_HEIGHT = 8, 30
local FOOTER_HEIGHT = WHISPER_BUTTON_HEIGHT + FOOTER_PADDING * 2
local SEARCH_CONTROL_GAP = 10
local SEARCH_LANGUAGE_OPTIONS = {
    { key = "enUS", label = "English" },
    { key = "deDE", label = "German" },
    { key = "frFR", label = "French" },
    { key = "esES", label = "Spanish (Spain)" },
    { key = "esMX", label = "Spanish (Latin America)" },
    { key = "ptBR", label = "Portuguese (Brazil)" },
    { key = "itIT", label = "Italian" },
    { key = "ruRU", label = "Russian" },
    { key = "koKR", label = "Korean" },
    { key = "zhCN", label = "Chinese (Simplified)" },
    { key = "zhTW", label = "Chinese (Traditional)" },
}
local TEXT_FONT, HEADING_FONT = "LFGEnhancedTextFont", "LFGEnhancedHeadingFont"
local LISTING_HEADING_FONT = "LFGEnhancedListingHeadingFont"
local LISTING_ROW_FONT = "LFGEnhancedListingRowFont"
local LISTING_ACTIVITY_FONT = "LFGEnhancedListingActivityFont"
local roles = {
    { key = "TANK", label = "Tank", icon = "tank", exclusive = true },
    { key = "HEALER", label = "Healer", icon = "heal", exclusive = true },
    { key = "DAMAGER", label = "DPS", icon = "dps" },
}
local levelColumn = { key = "level", label = "Level", width = 50, hint = "Sort by the solo player's level or the group leader's level." }
local memberColumn = { key = "memberCount", label = "Members", width = 72, hint = "Group members" }
local roleColumn = { key = "role", label = "Role", width = 40, hint = "Sort players by role, then group players of the same role by class." }
local activityColumn = { key = "activity", label = "Activity", width = 64, hint = "Sort by the activity shown in each listing." }
local locationColumn = { key = "distance", label = "Location", width = 72, hint = "Sort by distance to the activity, nearest first. Unknown locations are shown last." }
local sectionLabels = {
    group = "Groups",
    player = "Players",
    whispers = "Whispers",
}

local browse, panel, settings, browseTooltip
local searchLanguages = {}
local selectedListing
local lastActiveListing
local nativeListings, nativeResultCount, listingsRestricted
local browseSnapshot
local SyncFinderSize
local refreshQueued = false
local Refresh, QueueRefresh, ShowWhisperResults, UpdateWhisperButton, LayoutBrowseControls

local function FeatureEnabled(key)
    return not addon.Options or not addon.Options.IsFeatureEnabled or addon.Options:IsFeatureEnabled(key)
end

local nativeListingReads = { entries = {}, dirty = {}, delistedTimes = {} }

-- Only our current, complete parsed record can reuse static row text. A row
-- reference or a native result ID alone is not proof that metadata is current.
function addon.CanReuseBrowseListingMetadata(entry)
    entry = filters.Readable(entry, "table")
    if not entry or filters.Readable(rawget(entry, "_nativeCacheSafe"), "boolean") ~= true then return false end
    local id = filters.Readable(rawget(entry, "id"), "number")
    return id ~= nil and not nativeListingReads.dirty[id] and nativeListingReads.entries[id] == entry
end

local function InvalidateNativeListings(resultID, reason)
    resultID = filters.Readable(resultID, "number")
    if resultID and (resultID <= 0 or resultID >= math.huge or resultID % 1 ~= 0) then resultID = nil end
    nativeListings = nil
    if resultID then
        -- A valid single-result notification affects only that result, even
        -- when it is absent or incomplete. The next authoritative ID scan
        -- reads uncached entries and removes absent ones without discarding peers.
        if nativeListingReads.entries[resultID] then nativeListingReads.dirty[resultID] = true end
    else
        nativeListingReads.entries, nativeListingReads.dirty = {}, {}
    end
end

local function InvalidateOwnListings()
    local changed = false
    for id, entry in pairs(nativeListingReads.entries) do
        if entry.hasSelf then
            InvalidateNativeListings(id, "group-left")
            changed = true
        end
    end
    if browseSnapshot then
        for _, entry in ipairs(browseSnapshot.listings) do
            if entry.hasSelf then
                browseSnapshot, nativeListings = nil, nil
                changed = true
                break
            end
        end
    end
    return changed
end

local function QueueNativeRefresh(reason)
    InvalidateNativeListings(nil, reason)
    QueueRefresh()
end

local function QueueSearchRefresh(kind)
    -- Local controls change which cached rows are displayed. Search lifecycle
    -- notifications still invalidate native data, including unknown kinds.
    if kind == "view" then
        if settings.hideDefeatedRaidBosses == true and panel and panel:IsVisible() then panel.UpdateClearFilters() end
        QueueRefresh()
    else
        QueueNativeRefresh("search-state")
    end
end

local function CreateLargerFont(name, source, height)
    local font = CreateFont(name)
    font:CopyFontObject(addon.Locale.Font(source))
    font:SetFontHeight(height or 14)
    return font
end

local function Label(parent, text, font)
    local label = parent:CreateFontString(nil, "ARTWORK", font or TEXT_FONT)
    label:SetText(text)
    local color = theme and ((font == HEADING_FONT or font == LISTING_HEADING_FONT) and theme.heading or theme.text)
    if color then label:SetTextColor(unpack(color)) end
    return label
end

local function HighlightTextOnHover(button, label, baseColor)
    button:HookScript("OnEnter", function()
        if theme and theme.heading then label:SetTextColor(unpack(theme.heading))
        else label:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB()) end
    end)
    button:HookScript("OnLeave", function()
        if theme and theme.buttonText then label:SetTextColor(unpack(theme.buttonText))
        else label:SetTextColor(baseColor:GetRGB()) end
    end)
end

local function Button(parent, text, width, height, onClick)
    local button = CreateFrame("Button", nil, parent, "UIMenuButtonStretchTemplate")
    button:SetSize(width, height)
    button.label = Label(button, text, HEADING_FONT)
    button.label:SetPoint("CENTER")
    button:SetScript("OnClick", onClick)
    HighlightTextOnHover(button, button.label, NORMAL_FONT_COLOR)
    return button
end

local function Tooltip(frame, title, details, delay, canShow)
    if addon.Gamepad then addon.Gamepad:RegisterControl(frame, type(title) == "function" and title() or title) end
    local timer
    local function Show(self)
        if canShow and not canShow(self) then
            return
        end
        browseTooltip:SetOwner(self, delay and "ANCHOR_CURSOR_RIGHT" or "ANCHOR_RIGHT")
        local text = details
        if type(details) == "function" then
            text = details()
        end
        local heading = type(title) == "function" and title() or title
        browseTooltip:SetText(heading or text, NORMAL_FONT_COLOR:GetRGB())
        if heading and text then
            browseTooltip:AddLine(text, 0.86, 0.86, 0.86, true)
        end
        browseTooltip:Show()
    end

    local function Hide(self)
        if timer then
            timer:Cancel()
            timer = nil
        end
        if browseTooltip:IsOwned(self) then
            browseTooltip:Hide()
        end
    end

    frame:SetScript("OnEnter", function(self)
        if canShow and not canShow(self) then return end
        if not delay then
            Show(self)
            return
        end
        Hide(self)
        timer = C_Timer.NewTimer(delay, function()
            timer = nil
            if self:IsVisible() and not browseTooltip:IsShown() then
                Show(self)
            end
        end)
    end)
    frame:SetScript("OnLeave", Hide)
    if delay then
        frame:HookScript("OnHide", Hide)
        frame:HookScript("OnClick", Hide)
    end
    return Hide, Show
end

local listingTooltipCursor = {}

local function StopListingTooltipCursor()
    listingTooltipCursor = {}
end

local function HideListingTooltip(row)
    if listingTooltipCursor.owner == row then StopListingTooltipCursor() end
    if browseTooltip and browseTooltip:IsOwned(row) then
        browseTooltip:Hide()
    end
end

local function ListingTooltipNumber(value)
    value = filters.Readable(value, "number")
    if value and value == value and value > -math.huge and value < math.huge then
        return value
    end
end

local function AnchorListingTooltipAtCursor()
    local ok, cursorX, cursorY
    if type(GetCursorPosition) == "function" then
        ok, cursorX, cursorY = pcall(GetCursorPosition)
    end
    cursorX = ok and ListingTooltipNumber(cursorX) or nil
    cursorY = ok and ListingTooltipNumber(cursorY) or nil
    local tooltipScale = ListingTooltipNumber(browseTooltip:GetEffectiveScale())
    local parentScale = ListingTooltipNumber(UIParent:GetEffectiveScale())
    if not cursorX or not cursorY or not tooltipScale or tooltipScale <= 0
        or not parentScale or parentScale <= 0 then
        return false
    end
    if listingTooltipCursor.x == cursorX and listingTooltipCursor.y == cursorY
        and listingTooltipCursor.tooltipScale == tooltipScale and listingTooltipCursor.parentScale == parentScale then return true end

    -- Cursor coordinates are physical pixels; this tooltip has its own scale.
    -- Anchor its bottom-left above and right of the cursor, with a small gap.
    local gap = 14 * parentScale
    browseTooltip:ClearAllPoints()
    browseTooltip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT",
        (cursorX + gap) / tooltipScale, (cursorY + gap) / tooltipScale)
    listingTooltipCursor.x, listingTooltipCursor.y = cursorX, cursorY
    listingTooltipCursor.tooltipScale, listingTooltipCursor.parentScale = tooltipScale, parentScale
    return true
end

local function UpdateListingTooltipCursor(self)
    local owner = listingTooltipCursor.owner
    if not owner then return end
    if self ~= browseTooltip or not self:IsShown() or not self:IsOwned(owner) then
        StopListingTooltipCursor()
        return
    end
    AnchorListingTooltipAtCursor()
end

local function PopulateListingHover(entry)
    local listed = filters.Readable(entry, "table")
    if not listed then return false end
    if filters.Readable(listed.isDelisted, "boolean") == true
        and filters.Readable(listed.isWhisper, "boolean") ~= true then
        browseTooltip:ClearLines()
        browseTooltip:SetText(addon.Locale.Text("Delisted"), 1, 0.2, 0.2)
        return true
    end
    return type(addon.PopulateListingTooltip) == "function" and addon.PopulateListingTooltip(browseTooltip, entry)
end

local function ShowListingTooltip(row, entry)
    if not browseTooltip then return false end
    if browseTooltip:IsShown() and not browseTooltip:IsOwned(row) then return false end
    StopListingTooltipCursor()
    browseTooltip:SetOwner(row, "ANCHOR_NONE")
    if not PopulateListingHover(entry) then
        HideListingTooltip(row)
        return false
    end
    if not AnchorListingTooltipAtCursor() then browseTooltip:SetOwner(row, "ANCHOR_RIGHT") end
    listingTooltipCursor.owner = row
    browseTooltip:Show()
    return true
end

local function RefreshListingTooltip(row, entry)
    if not browseTooltip or not browseTooltip:IsShown() or not browseTooltip:IsOwned(row)
        or not filters.Readable(entry, "table") then return false end
    -- A fresh result table for the same hovered listing must not reset its
    -- owner, delay or cursor anchor. Only replace the displayed details.
    if not PopulateListingHover(entry) then return false end
    -- Finalize native line sizing while the same owned tooltip stays visible.
    browseTooltip:Show()
    return true
end

-- BuildPanel is close to Lua 5.1's upvalue limit; share through the existing addon reference.
addon.ListingTooltip = { Show = ShowListingTooltip, Hide = HideListingTooltip, Refresh = RefreshListingTooltip,
    UpdateCursor = UpdateListingTooltipCursor, StopCursor = StopListingTooltipCursor }

local function ClassLabel(class)
    return class and LOCALIZED_CLASS_NAMES_MALE[class] or class
end

local function GetClasses()
    local classes = {}
    for _, class in ipairs(CLASS_SORT_ORDER) do
        classes[#classes + 1] = { key = class, label = ClassLabel(class) }
    end
    table.sort(classes, function(left, right)
        return left.label < right.label
    end)
    return classes
end

local ClassColor = addon.GroupRosterClassColor

local function RoleMarkup(role, size, isGroup)
    return addon.Appearance:RoleMarkup(role.icon, size, isGroup)
end

function addon.CreateRoleBadge(parent, size, classRoleLayout)
    return addon.Appearance:CreateRoleBadge(parent, size, true, classRoleLayout)
end

-- Only parsed native Browse entries opt in; other data sources bypass this cache.
local nativeGroupRoleCache = setmetatable({}, { __mode = "k" })

local function GroupRoles(entry)
    if not entry.isGroup then
        return {}
    end
    local cached = nativeGroupRoleCache[entry]
    if cached then return cached end

    local membersByRole = {}
    local unreported = entry.numMembers
    for _, role in ipairs(roles) do
        local members = {}
        for _, member in ipairs(entry.members) do
            if member.roles[role.key] then
                members[#members + 1] = member
            end
        end
        membersByRole[role.key] = members
        unreported = unreported - #members
    end
    unreported = math.max(0, unreported)

    local groupRoles = {}
    for _, role in ipairs(roles) do
        local members = membersByRole[role.key]
        local extra = math.min(unreported, math.max(0, (entry.roleCounts[role.key] or 0) - #members))
        unreported = unreported - extra
        local count = math.min(#members + extra, entry.numMembers - #groupRoles)
        for index = 1, count do
            local member = members[index]
            groupRoles[#groupRoles + 1] = { role = role, class = member and member.class }
        end
    end
    if cached == false then nativeGroupRoleCache[entry] = groupRoles end
    return groupRoles
end

local MemberDetails = addon.GroupRosterMemberDetails

local function GetActivityNames(entry, cache)
    local names = {}
    local capacity, knownCapacity, dungeonOnly = 0, #entry.activityIDs > 0, true
    for _, id in ipairs(entry.activityIDs) do
        if cache[id] == nil then
            local info = filters.Readable(C_LFGList.GetActivityInfoTable(id), "table")
            local short = info and filters.Readable(info.shortName, "string")
            local full = info and filters.Readable(info.fullName, "string")
            local size = info and filters.Readable(info.maxNumPlayers, "number")
            local category = info and filters.Readable(info.categoryID, "number")
            cache[id] = { name = short and short ~= "" and short or full and full ~= "" and full or false,
                capacity = size and size > 0 and size < math.huge and size % 1 == 0
                    and (category == 2 or category == 114) and size or nil, dungeon = category == 2 }
        end
        local activity = cache[id]
        if activity.name then
            names[#names + 1] = activity.name
        end
        if activity.capacity then capacity = math.max(capacity, activity.capacity) else knownCapacity = false end
        if not activity.dungeon then dungeonOnly = false end
    end
    -- Reuse this batch's existing metadata reads; never infer raid size from
    -- the current head count or perform activity queries while filtering.
    entry.fivePlayerActivity = entry.isGroup and knownCapacity and dungeonOnly and capacity == 5 or nil
    entry.tenPlayerActivity = entry.isGroup and knownCapacity and capacity == 10 or nil
    entry.twentyPlayerActivity = entry.isGroup and knownCapacity and capacity == 20 or nil
    return names
end

local function ChatRestricted()
    local fn = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if type(fn) ~= "function" then return false end
    local ok, value = pcall(fn)
    return not ok or filters.Readable(value, "boolean") ~= false
end

local function ReadActionBoolean(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return filters.Readable(value, "boolean") end
end

local function ActionChatRestriction()
    local fn = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if not fn then return false end
    return ReadActionBoolean(fn)
end

local function ActionsAvailable()
    return ReadActionBoolean(InCombatLockdown) == false and ActionChatRestriction() == false
end

local function ReadInviteMode(grouped)
    local allowed = ReadActionBoolean(C_PartyInfo and C_PartyInfo.CanInvite)
    if allowed == true then return "invite" end
    if allowed == false and grouped == true then return "suggest" end
end

local function CanSuggestInvite()
    local full = ReadActionBoolean(C_PartyInfo and C_PartyInfo.IsPartyFull)
    return full == false or full == true and ReadActionBoolean(UnitIsGroupLeader, "player") == true
end

local INVITE_DESCRIPTIONS = {
    invite = { title = INVITE or "Invite", localeTitle = "Invite", text = "Invite this player to your group. Also sends your recruitment whisper when enabled in Options." },
    suggest = { title = SUGGEST_INVITE or "Suggest Invite", localeTitle = "Suggest Invite", text = "Suggest this player to your group leader. Also sends your recruitment whisper when enabled in Options." },
}

local function InviteDescription(entry, state)
    return INVITE_DESCRIPTIONS[entry and not entry.isWhisper and state and state.inviteMode or "invite"]
        or INVITE_DESCRIPTIONS.invite
end

local function CanInvite(entry, state)
    if entry.isGroup ~= false then return false end
    if state then return state.canInvite == true or not entry.isWhisper and state.canSuggest == true end
    if not C_PartyInfo or type(C_PartyInfo.InviteUnit) ~= "function" then return false end
    local mode = ReadInviteMode(ReadActionBoolean(IsInGroup))
    return mode == "invite" or mode == "suggest" and not entry.isWhisper and CanSuggestInvite(), mode
end

-- A single current permission record is shared by the panes. Native result
-- refreshes reuse it; group/combat/restriction events invalidate it. Click
-- handlers above/below still read live permission and listing state.
local browseActionState, browseActionsDirty = nil, true
local actionRestrictionQueued = false
local function InvalidateBrowseActionState()
    browseActionsDirty = true
end

local function GetBrowseActionState()
    if not browseActionState or browseActionsDirty then
        local restricted = ActionChatRestriction()
        local available = not actionRestrictionQueued and ReadActionBoolean(InCombatLockdown) == false and restricted == false
        local grouped = ReadActionBoolean(IsInGroup, LE_PARTY_CATEGORY_HOME)
        local inviteMode = ReadInviteMode(ReadActionBoolean(IsInGroup))
        local nativeInvite = C_PartyInfo and type(C_PartyInfo.InviteUnit) == "function"
        local canInvite = nativeInvite and inviteMode == "invite" or false
        local canSuggest = nativeInvite and inviteMode == "suggest" and CanSuggestInvite() or false
        local previous = browseActionState
        if not previous or previous.available ~= available or previous.canInvite ~= canInvite
            or previous.canSuggest ~= canSuggest or previous.inviteMode ~= inviteMode
            or previous.grouped ~= grouped or previous.restricted ~= restricted then
            browseActionState = { available = available, canInvite = canInvite, canSuggest = canSuggest,
                inviteMode = inviteMode, grouped = grouped, restricted = restricted }
        end
        browseActionsDirty = false
    end
    return browseActionState
end
addon.GetBrowseActionState = GetBrowseActionState

local function UpdateBrowseActionState()
    if not panel or not panel:IsVisible() then return end
    local state = GetBrowseActionState()
    for _, pane in ipairs({ panel.groups, panel.players, panel.whispers }) do
        pane:UpdateActionState(state)
    end
end

function addon.RefreshBrowseActionState()
    InvalidateBrowseActionState()
    UpdateBrowseActionState()
end

local function WhisperRecipient(listed)
    if not listed then
        return nil
    end
    if listed.isWhisper then
        return whisperInbox:GetRecipient(listed.id)
    end
    return whisperInbox:ContactTarget(listed.name)
end

local function SameListingContact(listed, entry)
    local id = whisperInbox:ConversationID(listed.name)
    return id ~= nil and listed.isGroup == entry.isGroup
        and (not listed.partyGUID or not entry.partyGUID or listed.partyGUID == entry.partyGUID)
        and id == whisperInbox:ConversationID(entry.name)
end

local function ReadLiveContactListing(listed)
    if not listed or listed.hasSelf or not WhisperRecipient(listed) then
        return nil
    end
    if listed.isWhisper then
        return listed
    end
    local entry = filters.ReadListing(listed.id)
    if entry and SameListingContact(listed, entry) then
        if entry.isDelisted or entry.hasSelf then
            return nil, true
        end
        return entry
    end
end

local function ReadRequestListing(listed)
    local entry, stale = ReadLiveContactListing(listed)
    if entry and entry ~= listed then
        local previous = filters.Readable(listed.activityIDs, "table")
        local current = filters.Readable(entry.activityIDs, "table")
        local count = previous and #previous or 0
        local matching = count > 0 and current and #current == count
        if matching then
            for index = 1, count do
                local old = filters.Readable(previous[index], "number")
                local fresh = filters.Readable(current[index], "number")
                if not old or old <= 0 or old >= math.huge or old % 1 ~= 0 or old ~= fresh then
                    matching = false
                    break
                end
            end
        end
        if matching then
            entry.fivePlayerActivity = filters.Readable(listed.fivePlayerActivity, "boolean") == true or nil
            entry.tenPlayerActivity = filters.Readable(listed.tenPlayerActivity, "boolean") == true or nil
            entry.twentyPlayerActivity = filters.Readable(listed.twentyPlayerActivity, "boolean") == true or nil
        end
    end
    return entry, stale
end

local function ShowListingContact(mark)
    if mark and panel then
        local pane = mark.isGroup and panel.groups or panel.players
        pane:RefreshListingContact(mark)
    end
end

local function InviteListing(listed, inviteOnly)
    if addon.TutorialPracticeMode then return end
    if not listed or listed.isPreview or not ActionsAvailable() then
        return
    end

    local entry = ReadLiveContactListing(listed)
    if not entry then
        QueueNativeRefresh("click")
        return
    end
    local allowed, mode = CanInvite(entry)
    if allowed then
        local recruit = not inviteOnly and FeatureEnabled("inviteWhisper")
        local message, problem
        if recruit then
            -- Snapshot roles before the invite; never count the candidate as a
            -- current member or let an optional whisper cancel the native action.
            local prepared, text, reason = pcall(requests.BuildRecruitMessage, entry)
            if prepared then message, problem = text, reason
            else problem = "Couldn't prepare the recruitment whisper." end
        end
        local sent = C_PartyInfo.InviteUnit(WhisperRecipient(entry))
        if sent == false then return end
        if not entry.isWhisper then
            ShowListingContact(whisperInbox:RecordListingAction(entry, mode == "suggest" and "Suggest Invite" or "Invite"))
        end
        if recruit and (message or problem) then requests.SendRecruitWhisper(entry, message, problem) end
    end
end

local function SendWhisperReply(listed, message, isJoinRequest)
    if addon.TutorialPracticeMode then return false, addon.Locale.Text("Sending is disabled during the tutorial.") end
    if ChatRestricted() then
        return false, addon.Locale.Text("Whispers are restricted right now.")
    end
    local recipient = WhisperRecipient(listed)
    if not recipient then
        return false, addon.Locale.Text("No whisper recipient is available.")
    end
    local send = C_ChatInfo.SendChatMessage or SendChatMessage
    if not send then
        return false, addon.Locale.Text("Couldn't send the reply.")
    end
    if not listed.isWhisper then
        whisperInbox:MarkLFGTarget(recipient, listed, isJoinRequest)
    end
    local sent, result = pcall(send, message, "WHISPER", nil, recipient)
    if not sent or result == false then
        if not listed.isWhisper then
            whisperInbox:ClearLFGTarget(recipient)
        end
        return false, addon.Locale.Text("Couldn't send the reply.")
    end
    return true
end

requests.onSendWhisper = SendWhisperReply

local function ClickInviteRequest(listed)
    if addon.TutorialPracticeMode then return end
    if not ActionsAvailable() then
        return
    end
    local entry = ReadRequestListing(listed)
    if not entry or requests.GetState(entry) ~= "available" then
        requests.ShowUnavailable()
        QueueNativeRefresh("click")
        return
    end
    if requests.Start(entry) then
        ShowListingContact(whisperInbox:RecordListingAction(entry, "Request to join"))
    end
end

local function LayoutResults(body)
    if not body:IsVisible() then return end
    local width, height = body:GetSize()
    if width <= 0 or height <= 0 then
        return
    end
    local paneWidth = (width - PANE_GAP) / 2
    if not panel.resultsAnchored then
        panel.groups:SetPoint("TOPLEFT", body, "TOPLEFT")
        panel.players:SetPoint("TOPLEFT", panel.groups, "TOPRIGHT", PANE_GAP, 0)
        panel.resultsAnchored = true
    end
    local currentWidth, currentHeight = panel.groups:GetSize()
    if currentWidth ~= paneWidth or currentHeight ~= height then
        panel.groups:SetSize(paneWidth, height)
        panel.players:SetSize(paneWidth, height)
    end
end

local function GetConversationID(entry)
    return entry.conversationID or (entry.isWhisper and entry.id) or whisperInbox:ConversationID(entry.name)
end

local function UpdateDetails(entry, resetScroll)
    if entry then
        entry.conversationID = GetConversationID(entry)
    end
    selectedListing = entry
    panel.details:UpdateListing(FeatureEnabled("detailsPanel") and entry or nil, resetScroll)
    local id, name
    if entry then
        id, name = entry.id, entry.name
    end
    panel.groups:SetSelected(id, name)
    panel.players:SetSelected(id, name)
    panel.whispers:SetSelected(id, name)
    SyncFinderSize()
end

local function SelectListing(entry)
    local markedRead
    if entry and addon.Options:GetDetailsPanelMode() ~= "info" then
        local conversationID = GetConversationID(entry)
        if conversationID then
            markedRead = whisperInbox:MarkRead(conversationID)
        end
    end
    if markedRead and entry.isWhisper then
        entry.unread = 0
    end
    browseTooltip:Hide()
    UpdateDetails(entry, true)
    if markedRead then
        UpdateWhisperButton()
        QueueRefresh()
    end
end

local function UpdateSelectionSession(event, value)
    local homeGroupChanged = (event == "GROUP_JOINED" or event == "GROUP_LEFT")
        and filters.Readable(value, "number") == LE_PARTY_CATEGORY_HOME
    local listingCreated = false
    if event == "PLAYER_LOGIN" or event == "LFG_LIST_AVAILABILITY_UPDATE"
        or event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" or event == "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS"
        or event == "LFG_LIST_ENTRY_EXPIRED_TIMEOUT" or homeGroupChanged then
        local active = whisperInbox:HasActiveListing()
        listingCreated = event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" and active == true
            and (lastActiveListing == false or filters.Readable(value, "boolean") == true)
        if active ~= nil then lastActiveListing = active end
    end
    if panel and selectedListing and (homeGroupChanged or listingCreated) then
        SelectListing(nil)
    end
end

local function OpenListingChat(entry)
    local mode = addon.Options:GetDetailsPanelMode()
    if addon.TutorialPracticeMode and mode ~= "full" then return end
    local recipient = WhisperRecipient(entry)
    if not recipient then
        QueueNativeRefresh("click")
        return
    end
    if not entry.isWhisper then
        whisperInbox:MarkLFGTarget(recipient, entry)
    end
    if not entry.isWhisper or mode ~= "info" then SelectListing(entry) end
    if mode == "full" then
        panel.details:FocusReply()
    elseif recipient and not ChatRestricted() and ChatFrame_SendTell then
        ChatFrame_SendTell(recipient)
    end
end

local function ListingMenuEntry(context, allowMemberWhisper, allowWhisperReport)
    local entry = context.owner.entry
    -- Rows can be hidden, refreshed or recycled while a menu is open. Use the
    -- current snapshot only when it still belongs to the clicked contact.
    if not entry or not context.owner:IsVisible() or (entry.isDelisted and not (allowWhisperReport and entry.isWhisper))
        or (entry.hasSelf and not allowMemberWhisper) or not SameListingContact(context.entry, entry) then return end
    return entry
end

local function RequestFromListingMenu(context)
    local entry = ListingMenuEntry(context)
    if entry and entry.isGroup == true and not entry.isWhisper and not entry.isPreview then ClickInviteRequest(entry) end
end

local function InviteFromListingMenu(context)
    local entry = ListingMenuEntry(context)
    if entry then InviteListing(entry, context.inviteOnly) end
end

local function WhisperFromListingMenu(context)
    local entry = ListingMenuEntry(context, true)
    if entry and not ChatRestricted() then OpenListingChat(entry) end
end

local function ReportFromListingMenu(context)
    local entry = ListingMenuEntry(context, false, true)
    if not entry or entry.isWhisper ~= context.entry.isWhisper then return end
    if entry.isWhisper then
        if not addon.TutorialPracticeMode and not entry.isPreview then whisperInbox:Report(entry.id, entry.name) end
        return
    end
    entry = ReadLiveContactListing(entry)
    if entry then LFGBrowseUtil_ReportListing(entry.id, entry.name) end
end

local function ActivateListing(owner, clickedEntry)
    if addon.TutorialPracticeMode or not owner or not clickedEntry or not clickedEntry.id
        or clickedEntry.isWhisper or clickedEntry.isPreview then return end
    local entry = ListingMenuEntry({ owner = owner, entry = clickedEntry })
    if not entry or entry.id ~= clickedEntry.id or entry.isWhisper or entry.isPreview then return end
    if entry.isGroup == true then
        ClickInviteRequest(entry)
    elseif entry.isGroup == false then
        InviteListing(entry)
    end
end

local function HideListing(owner, clickedEntry)
    if addon.TutorialPracticeMode then return end
    local context = { owner = owner, entry = clickedEntry }
    local entry = ListingMenuEntry(context)
    if not entry or entry.id ~= context.entry.id or not filters.CanHideListing(entry) then return end
    -- One current header validates this posting; no roster, contact or action reads.
    local info = C_LFGList.GetSearchResultInfo(entry.id)
    if filters.HideListing(context.entry, info) then
        panel.UpdateClearFilters()
        Refresh()
    end
end

local function HideFromListingMenu(context)
    HideListing(context.owner, context.entry)
end

local function PopulateListingContextMenu(owner, root, onLeave)
    local entry = owner.entry
    local context = { owner = owner, entry = entry }
    local state = GetBrowseActionState()
    local canReport = not entry.isDelisted and not entry.hasSelf
    if entry.isWhisper then
        canReport = not addon.TutorialPracticeMode and not entry.isPreview and not entry.hasSelf
            and whisperInbox:CanReport(entry.id, entry.name)
    end
    local report = addon.Locale.MenuText(root:CreateButton(addon.Locale.Text("Report"), ReportFromListingMenu, context))
    report:SetEnabled(canReport)
    report:SetOnLeave(onLeave)
    if not entry.isWhisper then
        local hide = addon.Locale.MenuText(root:CreateButton(addon.Locale.Text("Hide Listing"), HideFromListingMenu, context))
        hide:SetEnabled(not addon.TutorialPracticeMode and filters.CanHideListing(entry))
        hide:SetOnLeave(onLeave)
    end
    local whisper = addon.Locale.MenuText(root:CreateButton(addon.Locale.Text("Whisper"), WhisperFromListingMenu, context))
    whisper:SetEnabled(not entry.isDelisted and state.restricted == false
        and (addon.Options:GetDetailsPanelMode() == "full" or ChatFrame_SendTell ~= nil) and WhisperRecipient(entry) ~= nil)
    whisper:SetOnLeave(onLeave)
    if entry.isGroup == false and not entry.isWhisper then
        local description = InviteDescription(entry, state)
        local title = addon.Locale.Text(description.localeTitle or description.title)
        local enabled = not entry.isDelisted and not entry.hasSelf and not entry.isPreview
            and state.available == true and CanInvite(entry, state) and WhisperRecipient(entry) ~= nil
        local invite = addon.Locale.MenuText(root:CreateButton(title, InviteFromListingMenu,
            { owner = owner, entry = entry, inviteOnly = true }))
        invite:SetEnabled(enabled)
        invite:SetOnLeave(onLeave)
        local withWhisper = addon.Locale.MenuText(root:CreateButton(title .. " + " .. addon.Locale.Text("Whisper"), InviteFromListingMenu, context))
        withWhisper:SetEnabled(enabled)
        withWhisper:SetOnLeave(onLeave)
    end
    if entry.isGroup and not entry.isWhisper then
        local request = addon.Locale.MenuText(root:CreateButton(addon.Locale.Text("Request to join"), RequestFromListingMenu, context))
        request:SetEnabled(not addon.TutorialPracticeMode and not entry.isPreview
            and state.available == true and requests.GetState(entry, state) == "available")
        request:SetOnLeave(onLeave)
    end
end

local function ShowListingContextMenu(owner, entry)
    if not entry or owner.entry ~= entry or not MenuUtil or not MenuUtil.CreateContextMenu then return false end
    if entry.isWhisper then
        local mode = addon.Options:GetDetailsPanelMode()
        if mode == "hidden" then SelectListing(entry) end
    end
    -- Native menus pool their controls. Build this small menu only on demand;
    -- opening it never selects/redraws a Browse row or rereads native results.
    local menu, closeTimer
    local gamepad = InputUtil.IsGamepadUIEnabled()
    local function CancelClose()
        if closeTimer then closeTimer:Cancel(); closeTimer = nil end
    end
    local function ScheduleClose()
        CancelClose()
        closeTimer = C_Timer.NewTimer(0.30, function()
            closeTimer = nil
            if menu and not menu:IsMouseOver() then menu:Close() end
        end)
    end
    local function OnLeave()
        if not menu or menu:IsMouseOver() then return end
        if gamepad then menu:Close(); return end
        ScheduleClose()
    end
    menu = MenuUtil.CreateContextMenu(owner, PopulateListingContextMenu, OnLeave)
    if menu then
        menu:SetScript("OnLeave", OnLeave)
        menu:SetClosedCallback(function()
            -- Child OnLeave callbacks can run while the pooled menu closes.
            menu = nil
            CancelClose()
        end)
        if not gamepad then
            -- Start inside the corner so the pointer can leave in any direction.
            InputUtil.AnchorRegionToCursor(menu, "BOTTOMLEFT")
            menu:AdjustPointsOffset(-4, -4)
            -- A quick departure before the first hover may not fire OnLeave.
            ScheduleClose()
        end
    end
    return true
end

local listingActions = { contextMenu = ShowListingContextMenu, openChat = OpenListingChat,
    inviteDescription = InviteDescription, hideListing = HideListing, activateListing = ActivateListing }

local function RefreshContactConversation(id, refreshedFromList, scrollToNewest)
    -- Message events update an explicitly opened conversation; they never
    -- choose a contact or open the panel.
    if addon.Options:GetDetailsPanelMode() ~= "full" or not id or not selectedListing then return end
    if selectedListing.conversationID == id
        and (not selectedListing.isWhisper or not refreshedFromList or scrollToNewest) then
        panel.details:RefreshConversation(scrollToNewest)
    end
end

local function SetWhisperWindowShown(shown, resetScroll)
    shown = shown and FeatureEnabled("whisperList") or false
    panel.whisperWindow:SetShown(shown)
    if not shown and selectedListing and selectedListing.isWhisper then
        SelectListing(nil)
    else
        SyncFinderSize()
    end
    if shown then
        Refresh(resetScroll or "whispers")
    end
end

local function GetListingSort(kind)
    return settings.listingSort[kind]
end

local function UseNewestWhisperSort(sort)
    if sort and sort.column then
        sort.column, sort.descending = nil, nil
        if panel and sort == GetListingSort("whispers") then
            panel.UpdateWhisperSortIndicators()
        end
    end
end

local function SortListings(entries, sort, defaultColumn, hideLevelColumn)
    local key = sort.column or defaultColumn
    if hideLevelColumn and key == "level" then key = defaultColumn end
    if not hideLevelColumn and key == "memberCount" then key = defaultColumn end
    if not key or #entries < 2 then
        return
    end
    -- Filtering preserves native entry order. When every activity is the same
    -- and tie-break order already increases, sorting cannot change the result.
    if key == "activity" and entries[1].activity == entries[#entries].activity then
        local previous = entries[1].order
        local ordered = type(previous) == "number"
        if ordered then
            for index = 2, #entries do
                local entry = entries[index]
                if entry.activity ~= entries[1].activity or type(entry.order) ~= "number" or not (entry.order > previous) then
                    ordered = false
                    break
                end
                previous = entry.order
            end
        end
        if ordered then return end
    end
    local descending = sort.column == key and sort.descending
    local distances
    if key == "distance" then
        distances = {}
        for _, entry in ipairs(entries) do
            -- Keep one numeric key per entry for this sort only. The
            -- comparator does no proximity work; unknown stays last.
            local area = not entry.isDelisted and (entry.leader and entry.leader.areaName or entry.areaName)
            if area then
                local proximity = addon.ActivityProximity:Get(area, entry.activityIDs, entry.activities or { entry.activity })
                local steps = proximity and proximity.zoneSteps
                if proximity and proximity.status == "otherContinent" then
                    distances[entry] = math.huge
                elseif proximity and (proximity.status == "near" or proximity.status == "nearby" or proximity.status == "far")
                    and type(steps) == "number" and steps >= 0 and steps < math.huge then
                    distances[entry] = proximity.atDungeon == true and -1 or steps
                end
            end
        end
    end
    table.sort(entries, function(left, right)
        local leftValue, rightValue
        if distances then
            leftValue, rightValue = distances[left], distances[right]
        else
            leftValue, rightValue = left[key], right[key]
        end
        if leftValue == rightValue then
            if key == "role" then
                local leftClass, rightClass = ClassLabel(left.class), ClassLabel(right.class)
                if leftClass and rightClass then
                    local comparison = strcmputf8i(leftClass, rightClass)
                    if comparison ~= 0 then
                        return comparison < 0
                    end
                elseif leftClass ~= rightClass then
                    return leftClass ~= nil
                end
            end
            return left.order < right.order
        elseif leftValue == nil then
            return false
        elseif rightValue == nil then
            return true
        end
        local comparison = key == "activity" and strcmputf8i(leftValue, rightValue) or leftValue - rightValue
        if comparison == 0 then
            return left.order < right.order
        elseif descending then
            return comparison > 0
        end
        return comparison < 0
    end)
end

local function RefreshSelection(entries, fromWhispers)
    if not selectedListing or (selectedListing.isWhisper == true) ~= fromWhispers then
        return
    end
    -- A new search can change result IDs. Only the selected result can
    -- close the panel, even if an older row has the same leader and party.
    local match
    for _, entry in ipairs(entries) do
        if entry.id == selectedListing.id then
            if fromWhispers or entry == selectedListing or SameListingContact(selectedListing, entry) then
                match = entry
                break
            end
        elseif not fromWhispers and not match and entry.isDelisted == false
            and (entry.name == selectedListing.name or entry.partyGUID and entry.partyGUID == selectedListing.partyGUID)
            and SameListingContact(selectedListing, entry) then
            match = entry
        end
    end
    if match then
        if not fromWhispers and match.isDelisted then
            UpdateDetails(nil, false)
        elseif fromWhispers or match ~= selectedListing then
            UpdateDetails(match, false)
        end
    elseif fromWhispers and not whisperInbox:GetRecipient(selectedListing.id) then
        UpdateDetails(nil, false)
    end
end

local function UpdateListings(matches, resetScroll, hiddenCounts)
    local groups, players = {}, {}
    for _, entry in ipairs(matches) do
        local entries = entry.isGroup and groups or players
        entries[#entries + 1] = entry
    end
    local hideGroupLevels = addon.BrowseCategory and filters.Readable(addon.BrowseCategory(), "number") == 114
    SortListings(groups, settings.listingSort.group, activityColumn.key, hideGroupLevels)
    SortListings(players, settings.listingSort.player, activityColumn.key)
    if panel.UpdateGroupSortIndicators then panel.UpdateGroupSortIndicators() end
    panel.UpdatePlayerSortIndicators()
    local revision = nil
    local revisionRead
    for index = 1, 2 do
        local pane = index == 1 and panel.groups or panel.players
        local entries = index == 1 and groups or players
        local hiddenCount = hiddenCounts and hiddenCounts[index] or 0
        local hideLevelColumn = index == 1 and hideGroupLevels == true or false
        local reset = resetScroll == true or resetScroll == (index == 1 and "group" or "player")
        local previous = pane.browsePresentedListings
        local candidate = not reset and previous and #previous == #entries
            and previous[1] == entries[1] and previous[#previous] == entries[#entries]
            and type(addon.CanReuseBrowseListingMetadata) == "function"
        local width, height, scale
        -- Changed batches take the normal pane path without guard-only reads.
        -- The first presentation seeds the comparison; later mismatches keep
        -- its geometry/revision until a candidate needs to validate them again.
        if candidate or not previous then
            if not revisionRead then
                revisionRead = true
                revision = addon.Appearance and addon.Appearance.GetListingRevision and addon.Appearance:GetListingRevision()
            end
            if revision ~= nil then
                if pane.GetSize then width, height = pane:GetSize() end
                scale = pane.GetEffectiveScale and pane:GetEffectiveScale()
                width, height, scale = filters.Readable(width, "number"), filters.Readable(height, "number"), filters.Readable(scale, "number")
            end
        end
        local unchanged = candidate and pane.browsePresentedHideLevelColumn == hideLevelColumn
            and pane.browsePresentedHiddenCount == hiddenCount
            and revision ~= nil and width and height and scale
            and width > 0 and width < math.huge and height > 0 and height < math.huge and scale > 0 and scale < math.huge
            and pane.browsePresentedRevision == revision
            and pane.browsePresentedWidth == width and pane.browsePresentedHeight == height
            and pane.browsePresentedScale == scale
        if unchanged then
            for position, entry in ipairs(entries) do
                if previous[position] ~= entry or not addon.CanReuseBrowseListingMetadata(entry)
                    or entry.isWhisper then unchanged = false; break end
            end
        end
        local owner = listingTooltipCursor and listingTooltipCursor.owner
        if unchanged and owner and owner.gamepadPane == pane and browseTooltip
            and browseTooltip:IsShown() and browseTooltip:IsOwned(owner) then unchanged = false end
        if not unchanged then
            pane:SetListings(entries, reset, nil, hiddenCount, hideLevelColumn)
            pane.browsePresentedListings = entries
            pane.browsePresentedHideLevelColumn = hideLevelColumn
            pane.browsePresentedHiddenCount = hiddenCount
            if candidate or not previous then
                pane.browsePresentedRevision = revision
                pane.browsePresentedWidth, pane.browsePresentedHeight, pane.browsePresentedScale = width, height, scale
            end
        elseif pane.RefreshLocations then
            pane:RefreshLocations()
        end
    end
end

local function DecorateBrowseListing(entry, activities)
    entry.activities = GetActivityNames(entry, activities)
    entry.activity = entry.activities[1]
    local level = entry.leader and entry.leader.level or entry.level
    entry.level = level and level > 0 and level or nil
    -- Validate the native total once per fresh owned snapshot. Sorting and
    -- visible cells reuse this scalar, even when named roster data is partial.
    if entry.isGroup then
        local count = filters.Readable(entry.numMembers, "number")
        entry.memberCount = count and count >= 1 and count < math.huge and count % 1 == 0 and count or nil
    end
    if not entry.isGroup and entry.roles then
        for index, role in ipairs(roles) do
            if entry.roles[role.key] then
                entry.role = index
                break
            end
        end
    end
    return entry
end

local function DelistedCopy(entry)
    if entry.isDelisted then return entry end
    local timing = nativeListingReads.delistedTimes[entry.id]
    if not timing or not SameListingContact(timing, entry) then
        timing = { name = entry.name, partyGUID = entry.partyGUID, isGroup = entry.isGroup, at = GetTime() }
        nativeListingReads.delistedTimes[entry.id] = timing
    end
    local copy = {}
    for key, value in pairs(entry) do copy[key] = value end
    copy.isDelisted = true
    copy._delistedAt = timing.at
    return copy
end

local function RefreshDetachedListing(id, checked)
    if not selectedListing or selectedListing.isWhisper or selectedListing.id ~= id
        or not panel or panel:IsVisible() or not panel.details:IsVisible() or ChatRestricted() then return end
    local info = checked and checked[id]
    if info == false then return end
    local entry = filters.ReadListing(id, info)
    if entry and entry.isDelisted and (SameListingContact(selectedListing, entry)
        or entry.partyGUID and entry.partyGUID == selectedListing.partyGUID) then
        UpdateDetails(nil, false)
        return
    end
    if entry and SameListingContact(selectedListing, entry) then
        entry.conversationID = selectedListing.conversationID
        selectedListing = DecorateBrowseListing(entry, {})
        panel.details:UpdateListing(entry, false)
    end
end

local function ReadBrowseResults()
    -- Blizzard keeps the displayed search batch between searches and updates
    -- delisted rows in place. Read that batch without changing its ID table.
    local batch = filters.Readable(browse and browse.results, "table")
    local results = batch
    if not results then
        local _, current = C_LFGList.GetFilteredSearchResults()
        results = filters.Readable(current, "table")
    end
    results = results or {}
    local clockBatch = batch or results
    if nativeListingReads.delistedBatch ~= clockBatch then
        nativeListingReads.delistedTimes = {}
        nativeListingReads.delistedBatch = clockBatch
    end
    local generation = (nativeListingReads.delistedGeneration or 0) + 1
    nativeListingReads.delistedGeneration = generation
    local matches, activities, current = {}, {}, {}
    local hidesChanged = false
    for _, id in ipairs(results) do
        id = filters.Readable(id, "number")
        if id and (id <= 0 or id >= math.huge or id % 1 ~= 0) then id = nil end
        local previous = id and nativeListingReads.entries[id]
        local cached = previous and not nativeListingReads.dirty[id] and previous
        local entry = cached
        if not entry and previous and previous.isDelisted then
            -- An inactive row keeps its last displayed roster. Check only the
            -- native header until it becomes active or changes identity.
            local info = filters.Readable(C_LFGList.GetSearchResultInfo(id), "table")
            if info then
                local guid = filters.Readable(info.partyGUID, "string")
                local same = guid and previous.partyGUID and guid == previous.partyGUID
                    or not guid and filters.Readable(info.leaderName, "string") == previous.name
                if same and filters.Readable(info.searchResultID, "number") == id
                    and filters.Readable(info.isDelisted, "boolean") == true then
                    entry, cached = previous, previous
                else
                    entry = filters.ReadListing(id, info)
                end
            end
        elseif not entry then
            entry = filters.ReadListing(id)
        end
        if entry and not cached and filters.ObserveHiddenListing(entry) then hidesChanged = true end
        if not cached and entry and entry.isDelisted and previous
            and (SameListingContact(previous, entry) or entry.partyGUID and entry.partyGUID == previous.partyGUID) then
            -- Keep the last displayed content/height if the delisted result no
            -- longer exposes a roster. Never mutate its older search snapshot.
            entry = DelistedCopy(previous)
            if entry == previous then cached = entry end
        end
        local timing = id and nativeListingReads.delistedTimes[id]
        if timing then
            if entry and (not entry.isDelisted or not SameListingContact(timing, entry)) then
                nativeListingReads.delistedTimes[id] = nil
            else
                timing.generation = generation
                if entry and not cached then entry._delistedAt = timing.at end
            end
        end
        -- Retry incomplete native metadata on the next result event even when
        -- that event names another listing. Never freeze a partial roster.
        if entry and entry._nativeCacheSafe == true and (entry.isDelisted == true or entry.isGroup ~= nil and entry.isDelisted == false
            and entry.leader and #entry.members == entry.numMembers) then current[id] = entry end
        if entry and entry.isGroup ~= nil then
            if not cached then
                DecorateBrowseListing(entry, activities)
                if entry.isGroup then nativeGroupRoleCache[entry] = false end
            elseif entry.order ~= #matches + 1 then
                -- An older search snapshot can still be displayed while a new
                -- one is pending. Preserve its native tie order.
                local previous = entry
                entry = {}
                for key, value in pairs(previous) do entry[key] = value end
                nativeGroupRoleCache[entry] = nativeGroupRoleCache[previous]
                current[id] = entry
            end
            entry.order = #matches + 1
            matches[#matches + 1] = entry
        end
    end
    for id, timing in pairs(nativeListingReads.delistedTimes) do
        if timing.generation ~= generation then nativeListingReads.delistedTimes[id] = nil end
    end
    -- The native displayed batch is authoritative. A fresh batch drops its old
    -- IDs, so inactive rows never accumulate across searches.
    nativeListingReads.entries, nativeListingReads.dirty = current, {}
    nativeListingReads.batch = batch
    if hidesChanged and panel and panel.UpdateClearFilters then panel.UpdateClearFilters() end
    return matches, #results
end


local function BrowseSearchStatus()
    if addon.HasBrowseSearchLanguages and not addon.HasBrowseSearchLanguages() then
        return addon.Locale.Text("Choose at least one search language.")
    end
    if settings.minLevel and settings.maxLevel and settings.minLevel > settings.maxLevel then
        return addon.Locale.Text("Minimum level must be at or below the maximum.")
    end
end

local function SyncAutoMatchRoles(context)
    local selected = addon.AutoMatch:GetRoleSelections(context)
    local changed = not panel.autoMatchContext or panel.autoMatchContext.ready ~= context.ready
    panel.autoMatchContext = context
    for _, setting in ipairs({ "roles", "openings", "playerRoles" }) do
        local current, wanted = settings[setting] or {}, selected[setting]
        for _, role in ipairs(roles) do
            if (current[role.key] == true) ~= (wanted[role.key] == true) then
                settings[setting] = wanted
                changed = true
                break
            end
        end
    end
    if changed then
        panel.UpdateGroupRoleFilters()
        panel.UpdatePlayerRoleFilter()
        panel.UpdateClearFilters()
    end
end

local function FilterResults(listings, total, status, resetScroll, usingSnapshot)
    local matches = {}
    local hiddenCounts = { 0, 0 }
    local autoContext
    local matchingSettings = settings
    if AUTO_MATCH_ENABLED and settings.autoMatch == true then
        autoContext = addon.AutoMatch:BuildContext(listings,
            browse.ActivityDropdown.selectedValues, addon.BrowseCategory())
        SyncAutoMatchRoles(autoContext)
        matchingSettings = addon.AutoMatch:FilterSettings(settings)
    end
    local searching = addon.IsBrowseSearching()
    local failed = addon.HasBrowseSearchFailure()
    local waiting = not failed and addon.IsBrowseRefreshQueued()
    local languageChanges = addon.HasBrowseLanguageChanges and addon.HasBrowseLanguageChanges()
    local hideDefeatedRaidBosses = settings.hideDefeatedRaidBosses == true and addon.BrowseCategory() == 114
    local raidBossHiddenCount = hideDefeatedRaidBosses and 0 or nil
    if not status then
        -- Local filters can hide a result that still reports a real delist.
        RefreshSelection(listings, false)
        local prepared = filters.Prepare(matchingSettings)
        local readRaidProgress = hideDefeatedRaidBosses and not usingSnapshot and not searching and not failed
            and addon.BrowseResultsCategory() == 114
        for _, entry in ipairs(listings) do
            if addon.MatchesBrowseActivity(entry) and filters.Matches(entry, matchingSettings, prepared)
                and (not autoContext or addon.AutoMatch:Matches(entry, autoContext)) then
                if filters.IsListingHidden(entry) then
                    local index = entry.isGroup and 1 or 2
                    hiddenCounts[index] = hiddenCounts[index] + 1
                elseif hideDefeatedRaidBosses and filters.HasDefeatedRaidBosses(entry, readRaidProgress) then
                    raidBossHiddenCount = raidBossHiddenCount + 1
                else
                    matches[#matches + 1] = entry
                end
            end
        end
        if #matches == 0 then
            if searching then
                status = addon.Locale.Text("Searching…")
            elseif languageChanges then
                status = addon.Locale.Text("Click Refresh to apply your selected languages.")
            elseif waiting then
                status = addon.Locale.Text("Waiting to refresh...")
            elseif failed and not usingSnapshot and total == 0 then
                status = addon.Locale.Text("Couldn't load listings. Click Refresh to try again.")
            elseif addon.NeedsBrowseRefresh() then
                status = addon.Locale.Text("No loaded listings match these dungeons.")
            elseif total == 0 then
                status = addon.Locale.Text("No listings found. Try another activity or refresh.")
            elseif ChatRestricted() then
                status = addon.Locale.Text("Matching details are unavailable during chat restrictions.")
            else
                status = addon.Locale.Text("No listings match your filters.")
            end
        end
    end
    panel.UpdateAutoMatch(autoContext)
    panel.groups:SetStatus(status)
    panel.players:SetStatus(status)
    local count = addon.Locale.Format(#matches == 1 and "%d listing" or "%d listings", #matches)
    if searching then
        count = count .. addon.Locale.Text(" · Searching…")
    elseif languageChanges then
        count = count .. addon.Locale.Text(" · Refresh to apply languages")
    elseif waiting then
        count = count .. addon.Locale.Text(" · Waiting to refresh")
    elseif (usingSnapshot and failed) or (addon.NeedsBrowseRefresh()) then
        count = count .. addon.Locale.Text(" · Loaded results only")
    end
    if autoContext and not autoContext.ready then count = count .. addon.Locale.Text(" · Auto match paused") end
    panel.resultCount:SetText(status and "" or count)
    if panel.displayedRaidBossHiddenCount ~= raidBossHiddenCount then
        local label = panel.raidBossFilterLabel
        if raidBossHiddenCount then
            label:SetText(addon.Locale.Format("Boss filter · %d hidden", raidBossHiddenCount))
        end
        label:SetShown(raidBossHiddenCount ~= nil)
        panel.displayedRaidBossHiddenCount = raidBossHiddenCount
    end
    UpdateListings(matches, resetScroll, hiddenCounts)
end

ShowWhisperResults = function(resetScroll, orderOnly)
    local entries
    entries = whisperInbox:GetEntries()
    if not orderOnly then
        RefreshSelection(entries, true)
    end
    SortListings(entries, GetListingSort("whispers"))
    if panel.whispers:SetListings(entries, resetScroll == true or resetScroll == "whispers",
        nil) then
        SyncFinderSize()
    end
    return entries
end

local function ClearWhisperList()
    whisperInbox:ClearList()
    UpdateWhisperButton()
    ShowWhisperResults("whispers")
end

local function DeleteWhisper(entry)
    local deleted
    deleted = whisperInbox:DeleteEntry(entry.id)
    if not deleted then
        return
    end
    local conversationID = entry.conversationID or entry.id
    panel.details:ForgetConversation(conversationID)
    if selectedListing and selectedListing.conversationID == conversationID then
        SelectListing(nil)
    end
    UpdateWhisperButton()
    ShowWhisperResults()
end

local function UpdateWhisperListings(listings, newWhisper)
    local before = whisperInbox:GetUnreadCount()
    local promoted, delisted = whisperInbox:UpdateListings(listings)
    if UpdateWhisperButton then
        UpdateWhisperButton(newWhisper or whisperInbox:GetUnreadCount() > before)
    end
    return promoted or delisted
end

local function ClearWhisperView(cleared)
    if selectedListing and selectedListing.isWhisper then
        SelectListing(nil)
    end
    for _, id in ipairs(cleared) do
        panel.details:ForgetConversation(id)
    end
    UpdateWhisperButton()
    if panel:IsVisible() and panel.whisperWindow:IsShown() then
        ShowWhisperResults("whispers")
    end
end

local function CanRemoveListing()
    return C_LFGList and C_LFGList.RemoveListing and LFGListingUtil_CanEditListing
        and LFGListingUtil_CanEditListing() == true
end

local function UpdateDelistButton()
    local shown = whisperInbox:HasActiveListing() == true
    panel.delistButton:SetShown(shown)
    panel.delistButton:SetEnabled(shown and CanRemoveListing() == true)
end

local function DelistListing()
    if whisperInbox:HasActiveListing() == true and CanRemoveListing() then
        addon.Appearance:PlayClickSound()
        whisperInbox:UpdateListingSession()
        C_LFGList.RemoveListing()
    end
end

local function UpdateWhisperListingSession()
    local cleared = whisperInbox:UpdateListingSession()
    if cleared and panel then
        ClearWhisperView(cleared)
    end
end

local function GetBrowseResults()
    local batch = filters.Readable(browse and browse.results, "table")
    if batch and batch ~= nativeListingReads.batch then
        -- Native handlers may publish the replacement batch later in the same
        -- event dispatch. Do not keep a cache read from the preceding table.
        InvalidateNativeListings(nil, "native-batch")
    end
    local restricted = ActionChatRestriction()
    if restricted ~= listingsRestricted then
        InvalidateNativeListings(nil, listingsRestricted == nil and "initial" or "restriction")
    end
    -- Native events invalidate the snapshot. Local sorting and filtering reuse it.
    local reloaded = not nativeListings or restricted ~= listingsRestricted
    if reloaded then
        nativeListings, nativeResultCount = ReadBrowseResults()
        listingsRestricted = restricted
    end
    if reloaded then
        local category = addon.BrowseResultsCategory()
        if category and not restricted and not addon.IsBrowseSearching() and not addon.HasBrowseSearchFailure() then
            browseSnapshot = { category = category, listings = nativeListings, count = nativeResultCount }
        end
        UpdateWhisperListings(nativeListings)
    end
    return nativeListings, nativeResultCount
end

-- Hidden Browse still feeds whisper profiles, but a result-update burst only
-- needs one cache rebuild. A whisper flushes pending data before classification.
local browseCacheRefreshQueued = false
local function FlushBrowseCacheRefresh()
    if not browseCacheRefreshQueued and nativeListings then return end
    browseCacheRefreshQueued = false
    if not nativeListings then GetBrowseResults() end
end

local function QueueBrowseCacheRefresh()
    -- Closed Browse only remembers that native results changed. Rebuild on
    -- opening or when a real whisper needs current classification metadata.
    browseCacheRefreshQueued = true
end

Refresh = function(resetScroll)
    if not panel or not panel:IsVisible() then
        return
    end
    local whisperOpen = panel.whisperWindow:IsShown()
    local status = BrowseSearchStatus()
    local listings, total
    if not status or whisperOpen then
        listings, total = GetBrowseResults()
    elseif not nativeListings then
        UpdateWhisperListings()
    end
    if resetScroll ~= "whispers" then
        local usingSnapshot = not ChatRestricted() and browseSnapshot
            and browseSnapshot.category == addon.BrowseCategory()
            and (addon.IsBrowseSearching() or addon.HasBrowseSearchFailure())
        local resultCategory = addon.BrowseResultsCategory()
        if usingSnapshot then
            listings, total = browseSnapshot.listings, browseSnapshot.count
        elseif resultCategory and resultCategory ~= addon.BrowseCategory() then
            listings, total = {}, 0
        end
        FilterResults(listings, total, status, resetScroll, usingSnapshot)
    end
    if whisperOpen then
        ShowWhisperResults(resetScroll)
    end
end

QueueRefresh = function()
    if refreshQueued or not panel or not panel:IsVisible() then
        return
    end
    refreshQueued = true
    C_Timer.After(0, function()
        refreshQueued = false
        Refresh()
    end)
end

local function SyncMinimapButton()
    local button = addon.Appearance.minimapButton
    if button then button:SetShown(FeatureEnabled("minimapButton")) end
end

addon.OnOptionsChanged = function(key)
    if key == "locationColumn" or key == "features" then
        local enabled = FeatureEnabled("locationColumn")
        local resetSort = false
        if settings and settings.listingSort and not enabled then
            for _, kind in ipairs({ "group", "player" }) do
                local sort = settings.listingSort[kind]
                if sort and sort.column == "distance" then
                    sort.column, sort.descending = nil, nil
                    resetSort = true
                end
            end
        end
        if panel then
            local redraw = key == "locationColumn" and not resetSort
            panel.groups:SetLocationEnabled(enabled, redraw)
            panel.players:SetLocationEnabled(enabled, redraw)
        end
        if key == "locationColumn" then
            if resetSort then Refresh() end
            return
        end
    end
    if key == "minimapButton" or key == "features" then
        SyncMinimapButton()
        if key == "minimapButton" then return end
    end
    if key == "raidComp" or key == "features" then
        if addon.RaidComp then addon.RaidComp:SyncFeature() end
        if key == "raidComp" then return end
    end
    -- Invite text is read when an action is used; typing in Options must not
    -- redraw listings or reset an open conversation on every keystroke.
    if key == "inviteTemplate" or key == "recruitTemplate" or key == "whisperLanguage"
        or key == "requestMessageRole"
        or key == "hideListingModifier" or key == "interfaceLanguage" or not panel then return end
    if key == "detachChat" then
        SyncFinderSize()
        if addon.Gamepad then addon.Gamepad:QueueRefresh() end
        return
    end
    if key == "features" then
        if not FeatureEnabled("whisperList") then panel.whisperWindow:Hide() end
        UpdateWhisperButton()
        LayoutBrowseControls(panel)
        SyncFinderSize()
        if addon.Gamepad then addon.Gamepad:QueueRefresh() end
    end
    if key == "colorblindMode" and panel.UpdateClassFilters then panel.UpdateClassFilters() end
    if key == "colorblindMode" and addon.WhoList then addon.WhoList:UpdateClassButtons() end
    Refresh()
    if selectedListing then UpdateDetails(selectedListing, false) end
end

local function ShowFilterSelection(button, selected)
    local muted = theme and theme.mutedColors
    if button.exclusionSlash then
        button.exclusionSlash:SetShown(selected == false)
    end
    if button.includeCheck then
        local colorblind = addon.Options:GetColorblindMode() == true
        if button.classIcon and button.classIconColorblind ~= colorblind then
            local size = button:GetWidth() - (colorblind and 2 or 6)
            button.classIcon:SetSize(size, size)
            button.classIconColorblind = colorblind
        end
        local checked = selected == true and colorblind
        button.includePlate:SetShown(checked)
        button.includeCheck:SetShown(checked)
    end
    if selected == true then
        if button.isClassFilter then
            if muted then
                button.border:SetColorTexture(unpack(theme.positive))
                button.fill:SetColorTexture(unpack(theme.positiveFill))
            else
                button.border:SetColorTexture(0.25, 0.90, 0.35, 1)
                button.fill:SetColorTexture(0.07, 0.23, 0.09, 1)
            end
        else
            if muted then
                button.border:SetColorTexture(unpack(theme.accent))
                button.fill:SetColorTexture(unpack(theme.accentFill))
            else
                button.border:SetColorTexture(0.96, 0.73, 0.37, 1)
                button.fill:SetColorTexture(0.52, 0.36, 0.195, 1)
            end
        end
    elseif selected == false then
        if muted then
            button.border:SetColorTexture(unpack(theme.negative))
            button.fill:SetColorTexture(unpack(theme.negativeFill))
        else
            button.border:SetColorTexture(0.89, 0.30, 0.23, 1)
            button.fill:SetColorTexture(0.46, 0.13, 0.10, 1)
        end
    else
        if theme and theme.inputBorder then button.border:SetColorTexture(unpack(theme.inputBorder))
        else button.border:SetColorTexture(0.54, 0.42, 0.29, 1) end
        if theme and theme.input then button.fill:SetColorTexture(unpack(theme.input))
        else button.fill:SetColorTexture(0.19, 0.155, 0.125, 1) end
    end
    if button.label then
        if muted then
            button.label:SetTextColor(unpack(selected and theme.buttonText or theme.text))
        elseif selected then
            button.label:SetTextColor(1, 0.98, 0.90)
        else
            button.label:SetTextColor(0.86, 0.83, 0.78)
        end
    end
end

local function MakeFilterButton(parent, width, height)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    if theme and theme.hover then hover:SetColorTexture(unpack(theme.hover))
    else hover:SetColorTexture(1, 0.79, 0.51, 0.28) end

    button.border = button:CreateTexture(nil, "BACKGROUND")
    button.border:SetAllPoints()
    button.fill = button:CreateTexture(nil, "BACKGROUND", nil, 1)
    button.fill:SetPoint("TOPLEFT", 1, -1)
    button.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    return button
end

local function MakeFilterSlash(button, textureName)
    local slash = button:CreateTexture(nil, "OVERLAY")
    -- Bake the diagonal's coverage into button space. A textured native Line
    -- still clips against a rotated rectangle and can leave stair-stepped edges.
    slash:SetTexture("Interface\\AddOns\\" .. addonName .. "\\" .. (textureName or "RoleSlashAA.tga"), "CLAMP", "CLAMP", "TRILINEAR")
    slash:SetAllPoints(button)
    slash:SetSnapToPixelGrid(false)
    slash:SetTexelSnappingBias(0)
    slash:Hide()
    return slash
end

local function UpdateRoleFilter(button, selected, enabled)
    button:SetEnabled(enabled)
    button:SetAlpha(enabled and 1 or 0.42)
    button.icon:SetDesaturated(not enabled)
    if enabled and theme and theme.mutedColors then addon.Appearance:StyleIcon(button.icon) end
    ShowFilterSelection(button, selected and true or nil)
    button.disabledSlash:SetShown(not enabled)
    if theme and theme.mutedColors then
        button.disabledSlash:SetVertexColor(unpack(selected and theme.accent or theme.muted))
    elseif selected then
        button.disabledSlash:SetVertexColor(0.96, 0.73, 0.37, 1)
    else
        button.disabledSlash:SetVertexColor(0.54, 0.42, 0.29, 1)
    end
end

local function DisableAutoMatchForRoleEdit()
    if settings.autoMatch == true then
        settings.autoMatch = false
        panel.UpdateAutoMatch()
    end
end

local function MakeRoleBar(parent, title, x, setting, hint, onChange)
    local buttonWidth, gap, iconSize = 52, 8, 24
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("LEFT", parent, "LEFT", x, 0)
    bar:SetHeight(32)
    local heading = Label(bar, addon.Locale.Text(title), HEADING_FONT)
    heading:SetPoint("LEFT")
    heading:SetJustifyH("LEFT")
    heading:SetWordWrap(false)
    local buttonX = math.ceil(heading:GetUnboundedStringWidth()) + 12

    local buttons = {}
    for index, role in ipairs(roles) do
        local button = MakeFilterButton(bar, buttonWidth, 32)
        if addon.Gamepad then addon.Gamepad:SetNavigationRow(button, "browse-role-filters", index + (setting == "openings" and #roles or 0)) end
        button:SetPoint("LEFT", bar, "LEFT", buttonX, 0)
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetSize(iconSize, iconSize)
        icon:SetPoint("CENTER")
        addon.Appearance:SetRoleGlyph(icon, role.icon)
        button.icon = icon
        buttonX = buttonX + buttonWidth + gap
        button.disabledSlash = MakeFilterSlash(button)
        button:SetScript("OnClick", function(self)
            if self:IsEnabled() then
                addon.Appearance:PlayClickSound()
                DisableAutoMatchForRoleEdit()
                settings[setting][role.key] = settings[setting][role.key] ~= true and true or nil
                onChange()
            end
        end)
        Tooltip(button, addon.Locale.Text(role.label), function()
            if settings.autoMatch == true then
                return addon.Locale.Text("Auto match uses the highlighted role choices for your party. Flexible roles occupy one seat. Changing a role filter turns Auto match off.")
            end
            return addon.Locale.Text(hint)
        end)
        buttons[role.key] = button
    end
    bar:SetWidth(buttonX - gap)
    return buttons, bar
end

local function MakeGroupRoleFilters(parent)
    local roleControls, openingControls
    local function UpdateRoleButtons()
        for _, role in ipairs(roles) do
            local key = role.key
            local hasRole = settings.roles[key] == true
            local needsRole = settings.openings[key] == true
            UpdateRoleFilter(roleControls[key], hasRole, not (role.exclusive and needsRole))
            UpdateRoleFilter(openingControls[key], needsRole, not (role.exclusive and hasRole))
        end
    end
    local function Changed()
        UpdateRoleButtons()
        panel.UpdateClearFilters()
        Refresh("group")
    end

    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("CENTER")
    local hasBar, needsBar
    roleControls, hasBar = MakeRoleBar(row, "Has", 0, "roles",
        "Show groups with every selected role. This filters groups only.", Changed)
    openingControls, needsBar = MakeRoleBar(row, "Needs", hasBar:GetWidth() + 20, "openings",
        "Show groups with an open spot for every selected role. This filters groups only.", Changed)
    parent.tutorialHas = { frame = hasBar, clicks = {} }
    parent.tutorialNeeds = { frame = needsBar, clicks = {} }
    for _, role in ipairs(roles) do
        parent.tutorialHas.clicks[#parent.tutorialHas.clicks + 1] = roleControls[role.key]
        parent.tutorialNeeds.clicks[#parent.tutorialNeeds.clicks + 1] = openingControls[role.key]
    end
    parent.gamepadControls = {}
    for _, collection in ipairs({ roleControls, openingControls }) do
        for _, role in ipairs(roles) do parent.gamepadControls[#parent.gamepadControls + 1] = collection[role.key] end
    end
    row:SetSize(hasBar:GetWidth() + 20 + needsBar:GetWidth(), 32)
    local function Layout(_, width)
        width = width or parent:GetWidth()
        if width > 0 then
            row:SetScale(math.min(1, math.max(1, width - 16) / row:GetWidth()))
        end
    end
    parent:SetScript("OnSizeChanged", Layout)
    Layout()
    panel.UpdateGroupRoleFilters = UpdateRoleButtons
    UpdateRoleButtons()
    return roleControls, openingControls
end

local function LayoutLevelRange(levelRow, available)
    local label = levelRow.label
    label:SetText(addon.Locale.Text("Level range"))
    local fullWidth = math.ceil(label:GetUnboundedStringWidth()) + 130
    local compact = not available or available < fullWidth
    local labelGap, fieldGap, separatorInset = 14, 32, 10
    if compact then
        label:SetText(addon.Locale.Text("Level"))
        labelGap, fieldGap, separatorInset = 10, 16, 4
    end
    levelRow:SetWidth(math.ceil(label:GetUnboundedStringWidth()) + labelGap + 84 + fieldGap)
    levelRow.minLevel:ClearAllPoints()
    levelRow.minLevel:SetPoint("LEFT", label, "RIGHT", labelGap, 0)
    levelRow.maxLevel:ClearAllPoints()
    levelRow.maxLevel:SetPoint("LEFT", levelRow.minLevel, "RIGHT", fieldGap, 0)
    levelRow.separator:ClearAllPoints()
    levelRow.separator:SetPoint("LEFT", levelRow.minLevel, "RIGHT", separatorInset, 0)
    levelRow.separator:SetPoint("RIGHT", levelRow.maxLevel, "LEFT", -separatorInset, 0)
end

local function MakeClassBar(tray, classes, onChange, clearButton, levelRow, classFilters)
    local buttonSize, gap = classFilters and 32 or 34, 4
    local stride = buttonSize + gap
    local bar = CreateFrame("Frame", nil, tray)
    local heading = Label(bar, addon.Locale.Text("Class Filter"), HEADING_FONT)
    heading:SetPoint("LEFT")

    local function UpdateBorder(button)
        local inset = PixelUtil.GetPixelToUIUnitFactor() / button:GetEffectiveScale()
        button.fill:SetPoint("TOPLEFT", inset, -inset)
        button.fill:SetPoint("BOTTOMRIGHT", -inset, inset)
    end

    local buttons = {}
    local locale = GetLocale and GetLocale() or "enUS"
    for index, class in ipairs(classes) do
        local button = MakeFilterButton(bar, buttonSize, buttonSize)
        if addon.Gamepad then addon.Gamepad:SetNavigationRow(button, classFilters and "who-classes" or "browse-classes", index) end
        button.border:SetSnapToPixelGrid(true)
        button.fill:SetSnapToPixelGrid(true)
        button:HookScript("OnShow", UpdateBorder)
        button:RegisterEvent("UI_SCALE_CHANGED")
        button:SetScript("OnEvent", UpdateBorder)
        UpdateBorder(button)
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetSize(buttonSize - 6, buttonSize - 6)
        icon:SetPoint("CENTER")
        icon:SetAtlas("groupfinder-icon-class-" .. class.key:lower(), false)
        if theme and theme.mutedColors then addon.Appearance:StyleIcon(icon) end
        button.classIcon, button.classIconColorblind = icon, false
        button.exclusionSlash = MakeFilterSlash(button, "ClassSlashAA.tga")
        if theme and theme.mutedColors then button.exclusionSlash:SetVertexColor(unpack(theme.negative))
        else button.exclusionSlash:SetVertexColor(0.89, 0.30, 0.23, 1) end
        button.isClassFilter = true
        local plate = button:CreateTexture(nil, "OVERLAY", nil, 1)
        plate:SetSize(14, 14)
        plate:SetPoint("BOTTOMRIGHT", -2, 2)
        if theme and theme.mutedColors then plate:SetColorTexture(unpack(theme.positiveFill))
        else plate:SetColorTexture(0.025, 0.07, 0.065, 1) end
        plate:Hide()
        local check = button:CreateTexture(nil, "OVERLAY", nil, 2)
        check:SetSize(18, 18)
        check:SetPoint("CENTER", plate, "CENTER")
        check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        check:SetDesaturated(true)
        if theme and theme.mutedColors then check:SetVertexColor(unpack(theme.positive)) end
        check:Hide()
        button.includePlate, button.includeCheck = plate, check
        button:SetScript("OnClick", function(self)
            if not classFilters then addon.Appearance:PlayClickSound() end
            local choices = classFilters or settings.classFilters
            local current = choices[class.key]
            local selected
            if current == nil then
                selected = true
            elseif current == true then
                selected = false
            end
            choices[class.key] = selected
            ShowFilterSelection(self, selected)
            onChange()
        end)
        local className = (locale == "enUS" or locale == "enGB") and class.label .. "s" or class.label
        local _, showTooltip = Tooltip(button, class.label, function()
            local selected = (classFilters or settings.classFilters)[class.key]
            return selected == true and addon.Locale.Format("Displaying %s", className)
                or selected == false and addon.Locale.Format("Hiding %s", className)
                or addon.Locale.Format("No filter for %s", className)
        end)
        button:HookScript("OnClick", function(self)
            if browseTooltip:IsOwned(self) and browseTooltip:IsShown() then
                showTooltip(self)
            end
        end)
        buttons[class.key] = button
    end

    local function Layout(_, width)
        if not width or width <= 0 then
            return
        end
        local buttonX = math.ceil(heading:GetUnboundedStringWidth()) + 12
        local rightSpace = clearButton and clearButton:GetWidth() + 20 or 0
        local classWidth = buttonX + #classes * stride - gap
        if levelRow then
            LayoutLevelRange(levelRow, width - 20 - classWidth - rightSpace - SEARCH_CONTROL_GAP)
            rightSpace = rightSpace + levelRow:GetWidth() + SEARCH_CONTROL_GAP
        end
        local available = math.max(buttonSize, width - 20 - buttonX - rightSpace)
        local columns = math.min(#classes, math.max(1, math.floor((available + gap) / stride)))
        local barHeight = math.ceil(#classes / columns) * stride - gap
        bar:SetSize(buttonX + columns * stride - gap, barHeight)
        bar:SetPoint("TOPLEFT", 10, -8)
        for index, class in ipairs(classes) do
            local slot = index - 1
            buttons[class.key]:SetPoint("TOPLEFT", buttonX + (slot % columns) * stride, -math.floor(slot / columns) * stride)
        end
        if levelRow then
            levelRow:ClearAllPoints()
            levelRow:SetPoint("TOPRIGHT", tray, "TOPRIGHT", -8,
                -8 - (buttonSize - levelRow:GetHeight()) / 2)
            if clearButton then
                clearButton:ClearAllPoints()
                clearButton:SetPoint("RIGHT", levelRow, "LEFT", -SEARCH_CONTROL_GAP, 0)
            end
        end
        local height = barHeight + 16
        if tray:GetHeight() ~= height then
            tray:SetHeight(height)
        end
    end
    tray:SetScript("OnSizeChanged", Layout)
    Layout(tray, tray:GetWidth())

    if not classFilters then
        tray.tutorialClasses = { frame = bar, clicks = {} }
        for _, class in ipairs(classes) do tray.tutorialClasses.clicks[#tray.tutorialClasses.clicks + 1] = buttons[class.key] end
    end
    return buttons
end

local function MakeLevelBox(parent, values, key, hint, onChange)
    local box = CreateFrame("EditBox", nil, parent, theme and theme.flat and "BackdropTemplate" or "InputBoxTemplate")
    if theme and theme.flat then
        box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        box:SetBackdropColor(unpack(theme.input))
        box:SetBackdropBorderColor(unpack(theme.inputBorder))
    end
    if theme and theme.text then box:SetTextColor(unpack(theme.text)) end
    box:SetSize(42, 31)
    box:SetFontObject(_G[TEXT_FONT])
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(3)
    box:SetTextInsets(4, 4, 0, 0)
    box:SetJustifyH("CENTER")
    box:SetScript("OnTextChanged", function(self, byUser)
        if byUser then
            local value = self:GetNumber()
            values[key] = value > 0 and value or nil
            onChange()
        end
    end)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    Tooltip(box, addon.Locale.Text(hint), addon.Locale.Text("Leave blank for no limit."))
    return box
end

local function MakeLevelRange(tray, values, onChange)
    local row = CreateFrame("Frame", nil, tray)
    row:SetHeight(31)
    row.label = Label(row, addon.Locale.Text("Level range"))
    row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.minLevel = MakeLevelBox(row, values, "minLevel", "Minimum level", onChange)
    row.maxLevel = MakeLevelBox(row, values, "maxLevel", "Maximum level", onChange)
    row.separator = row:CreateTexture(nil, "ARTWORK")
    row.separator:SetColorTexture(HIGHLIGHT_FONT_COLOR:GetRGB())
    row.separator:SetHeight(1)
    LayoutLevelRange(row, math.huge)
    return row
end

local function SelectedCount(selection)
    local count = 0
    for _, selected in pairs(selection) do
        if selected == true then
            count = count + 1
        end
    end
    return count
end

local function MakeColumnHeader(parent, text, width, isDropdown, isTitle)
    local button = CreateFrame(isDropdown and "DropdownButton" or "Button", nil, parent)
    button:SetSize(width, 22)
    local label = Label(button, text, isTitle and LISTING_HEADING_FONT or HEADING_FONT)
    label:SetPoint("LEFT", 0, 0)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("MIDDLE")
    label:SetWordWrap(false)
    if theme and theme.heading then label:SetTextColor(unpack(theme.heading))
    elseif not isTitle then label:SetTextColor(NORMAL_FONT_COLOR:GetRGB()) end
    local arrow = CreateFrame("Frame", nil, button)
    arrow:SetSize(14, 14)
    arrow:SetPoint("LEFT", label, "RIGHT", 3, 0)
    arrow:EnableMouse(false)
    -- One mirrored image avoids rasterizing the two arrowhead strokes apart.
    arrow.art = arrow:CreateTexture(nil, "OVERLAY")
    arrow.art:SetAllPoints()
    arrow.art:SetTexture("Interface\\AddOns\\" .. addonName .. "\\SortDirection.tga")
    if theme and theme.heading then arrow.art:SetVertexColor(unpack(theme.heading))
    else arrow.art:SetVertexColor(1, 0.82, 0, 1) end
    arrow.art:SetSnapToPixelGrid(false)
    arrow.art:SetTexelSnappingBias(0)
    function arrow:SetDescending(descending)
        if self.descending == descending then return end
        self.descending = descending
        self.art:SetTexCoord(0, 1, descending and 1 or 0, descending and 0 or 1)
    end
    arrow:Hide()
    return button, label, arrow
end

local function MakePlayerRoleFilter(parent)
    local heading = Label(parent, addon.Locale.Text("Filter Role"), HEADING_FONT)
    heading:SetPoint("LEFT", 8, 0)
    local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("LEFT", heading, "RIGHT", 8, 0)
    dropdown:SetSize(130, 28)
    dropdown.Text:SetFontObject(_G[HEADING_FONT])
    dropdown.Text:SetJustifyH("LEFT")
    dropdown.Text:SetJustifyV("MIDDLE")

    local function UpdateText()
        local count = SelectedCount(settings.playerRoles)
        local text = addon.Locale.Text("All roles")
        if count == 0 and settings.autoMatch == true then
            text = addon.Locale.Text(panel.autoMatchContext and panel.autoMatchContext.ready and "No open roles" or "Waiting for roles")
        elseif count == 1 then
            for _, role in ipairs(roles) do
                if settings.playerRoles[role.key] then
                    text = addon.Locale.Text(role.label)
                    break
                end
            end
        elseif count > 1 then
            text = addon.Locale.Format("Roles (%d)", count)
        end
        dropdown:OverrideText(text)
    end
    local function Changed()
        UpdateText()
        panel.UpdateClearFilters()
        Refresh("player")
    end
    dropdown:SetupMenu(function(_, menu)
        addon.Locale.MenuText(menu:CreateTitle(addon.Locale.Text("Player roles")))
        local allRoles = addon.Locale.MenuText(menu:CreateRadio(addon.Locale.Text("All roles"), function()
            return settings.autoMatch ~= true and SelectedCount(settings.playerRoles) == 0
        end, function()
            DisableAutoMatchForRoleEdit()
            settings.playerRoles = {}
            Changed()
        end))
        allRoles:SetResponse(MenuResponse.Refresh)
        menu:CreateDivider()
        for _, role in ipairs(roles) do
            addon.Locale.MenuText(menu:CreateCheckbox(addon.Locale.Text(role.label), function(key)
                return settings.playerRoles[key] == true
            end, function(key)
                DisableAutoMatchForRoleEdit()
                settings.playerRoles[key] = settings.playerRoles[key] ~= true and true or nil
                Changed()
            end, role.key))
        end
    end)
    Tooltip(dropdown, addon.Locale.Text("Player roles"), function()
        local selected = {}
        for _, role in ipairs(roles) do
            if settings.playerRoles[role.key] == true then
                selected[#selected + 1] = addon.Locale.Text(role.label)
            end
        end
        local selectionText = #selected == 0 and settings.autoMatch == true and addon.Locale.Text("No confirmed open roles. Hover Auto match for details.")
            or #selected == 0 and addon.Locale.Text("Show players of any role.")
            or addon.Locale.Format("Show players offering any of: %s.", table.concat(selected, ", "))
        return addon.Locale.Text("Filters the player list only.\n\n") .. selectionText
            .. (settings.autoMatch == true and addon.Locale.Text("\n\nChanging a role selection turns Auto match off.") or "")
    end)
    HighlightTextOnHover(dropdown, dropdown.Text, NORMAL_FONT_COLOR)
    panel.UpdatePlayerRoleFilter = function()
        UpdateText()
        dropdown:GenerateMenu()
    end
    panel.UpdatePlayerRoleFilterText = UpdateText
    UpdateText()
    parent.gamepadControls = { dropdown }
    parent.tutorialRole = { frame = dropdown, bounds = { heading, dropdown }, clicks = { dropdown } }
    if addon.Gamepad then
        addon.Gamepad:SetNavigationRow(dropdown, "browse-role-filters", #roles * 2 + 1)
    end
    return dropdown
end

local function MakePlaystyleFilter(frame)
    local activity, refresh = browse.ActivityDropdown, browse.RefreshButton
    local dropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("LEFT", activity, "RIGHT", SEARCH_CONTROL_GAP, 0)
    dropdown:SetSize(150, activity:GetHeight())
    dropdown:SetScale(activity:GetScale())
    dropdown.Text:SetFontObject(activity.Text:GetFontObject())
    dropdown.Text:SetJustifyH("LEFT")
    dropdown.Text:SetJustifyV("MIDDLE")
    local styles = filters.GetPlaystyles()
    -- Display language is independent of the native names used for matching.
    local styleLabels = { addon.Locale.Text("Learning"), addon.Locale.Text("Relaxed"),
        addon.Locale.Text("Competitive"), addon.Locale.Text("Carry offered") }
    local function UpdateText()
        styles = filters.GetPlaystyles()
        local count, selected = 0
        for _, style in ipairs(styles) do
            if filters.IsPlaystyleSelected(settings.playstyles, style.id) then
                count, selected = count + 1, styleLabels[style.id] or style.label
            end
        end
        local text = addon.Locale.Text("All playstyles")
        if count == 0 then text = addon.Locale.Text("No playstyles")
        elseif count == 1 then text = selected
        elseif count < #styles then text = addon.Locale.Format("Playstyles (%d)", count) end
        dropdown:OverrideText(text)
    end
    local function Changed()
        UpdateText()
        frame.UpdateClearFilters()
        Refresh(true)
    end
    dropdown:SetupMenu(function(_, menu)
        UpdateText()
        addon.Locale.MenuText(menu:CreateTitle(addon.Locale.Text("Playstyle")))
        local all = addon.Locale.MenuText(menu:CreateCheckbox(addon.Locale.Text("All playstyles"), function()
            return filters.AllPlaystylesSelected(settings.playstyles)
        end, function()
            local selected = not filters.AllPlaystylesSelected(settings.playstyles)
            settings.playstyles = {}
            for _, style in ipairs(styles) do settings.playstyles[style.id] = selected end
            Changed()
        end))
        all:SetResponse(MenuResponse.Refresh)
        menu:CreateDivider()
        for _, style in ipairs(styles) do
            local checkbox = addon.Locale.MenuText(menu:CreateCheckbox(styleLabels[style.id] or style.label, function(id)
                return filters.IsPlaystyleSelected(settings.playstyles, id)
            end, function(id)
                settings.playstyles[id] = not filters.IsPlaystyleSelected(settings.playstyles, id)
                Changed()
            end, style.id))
            checkbox:SetResponse(MenuResponse.Refresh)
        end
    end)
    Tooltip(dropdown, addon.Locale.Text("Playstyle"), addon.Locale.Text("Show groups and players matching any selected playstyle."))
    HighlightTextOnHover(dropdown, dropdown.Text, NORMAL_FONT_COLOR)
    frame.UpdatePlaystyleFilter = function()
        UpdateText()
        dropdown:GenerateMenu()
    end

    -- Measure the localized caption once. The compact button keeps the same icon inset.
    local search, caption = addon.CreateDarkPanelButton(frame, Label, addon.Locale.Text("Refresh"))
    search:Hide()
    search:SetPoint("LEFT", dropdown, "RIGHT", 9, 0)
    caption:ClearAllPoints()
    local labeledWidth = math.ceil(caption:GetUnboundedStringWidth()) + 40
    local icon = search:CreateTexture(nil, "ARTWORK", nil, 5)
    icon:SetTexture("Interface\\Buttons\\UI-RefreshButton")
    icon:SetSize(16, 16)
    search:GetPushedTexture():SetColorTexture(0, 0, 0, 0.35)
    local function ReleaseRefresh()
        icon:SetPoint("LEFT", search, "LEFT", 8, 0)
        caption:SetPoint("LEFT", search, "LEFT", 28, 0)
    end
    ReleaseRefresh()
    search:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" and self:IsEnabled() then
            icon:SetPoint("LEFT", self, "LEFT", 9, -1)
            caption:SetPoint("LEFT", self, "LEFT", 29, -1)
        end
    end)
    search:SetScript("OnMouseUp", ReleaseRefresh)
    search:HookScript("OnHide", ReleaseRefresh)
    search:HookScript("OnDisable", function()
        ReleaseRefresh()
        icon:SetAlpha(0.45)
    end)
    search:HookScript("OnEnable", function() icon:SetAlpha(1) end)
    addon.BrowseLanguageRefreshButton = search

    local refreshPoints = {}
    for index = 1, refresh:GetNumPoints() do refreshPoints[index] = { refresh:GetPoint(index) } end
    local moved
    local function RestoreRefresh()
        if not moved then return end
        moved = false
        refresh:ClearAllPoints()
        for _, point in ipairs(refreshPoints) do refresh:SetPoint(unpack(point)) end
    end
    frame.LayoutPlaystyleFilter = function()
        dropdown:SetHeight(activity:GetHeight())
        dropdown:SetScale(activity:GetScale())
        local rightControl = frame.delistButton:IsShown() and frame.delistButton or browse.OptionsButton
        local left, right = activity:GetRight(), rightControl:GetLeft()
        local available = left and right and (right - left - 2 * SEARCH_CONTROL_GAP - 9) / dropdown:GetScale()
        local expanded = available and available >= 150 + labeledWidth
        local buttonWidth = expanded and labeledWidth or 32
        search:SetScale(dropdown:GetScale())
        search:SetSize(buttonWidth, dropdown:GetHeight())
        caption:SetShown(expanded == true)
        dropdown:SetWidth(available and math.max(100, math.min(150, math.floor(available - buttonWidth))) or 150)
        if frame:IsVisible() then
            refresh:ClearAllPoints()
            refresh:SetPoint("LEFT", dropdown, "RIGHT", 9, 0)
            moved = true
        else
            RestoreRefresh()
        end
    end
    dropdown:HookScript("OnHide", RestoreRefresh)
    frame.delistButton:HookScript("OnShow", frame.LayoutPlaystyleFilter)
    frame.delistButton:HookScript("OnHide", frame.LayoutPlaystyleFilter)
    frame.playstyleDropdown = dropdown
    if addon.Gamepad then addon.Gamepad:SetNavigationRow(dropdown, "browse-search", 3) end
    UpdateText()
    return dropdown
end

local function GameLanguage()
    local locale = GetLocale()
    return locale == "enGB" and "enUS" or locale
end

local function InitializeSearchLanguages()
    local saved = filters.Readable(settings.searchLanguages, "table") or { [GameLanguage()] = true }
    local available = filters.Readable(C_LFGList.GetAvailableLanguageSearchFilter(), "table") or {}
    local defaults = filters.Readable(C_LFGList.GetDefaultLanguageSearchFilter(), "table") or {}
    local availableLanguages = {}
    for _, value in ipairs(available) do
        local locale = filters.Readable(value, "string")
        if locale then availableLanguages[locale] = true end
    end
    local selected = {}
    searchLanguages = {}
    local labelCounts = {}
    for _, language in ipairs(SEARCH_LANGUAGE_OPTIONS) do
        local label = _G["LFG_LIST_LANGUAGE_" .. language.key:upper()] or addon.Locale.Text(language.label)
        labelCounts[label] = (labelCounts[label] or 0) + 1
    end
    for _, language in ipairs(SEARCH_LANGUAGE_OPTIONS) do
        if availableLanguages[language.key] then
            local label = _G["LFG_LIST_LANGUAGE_" .. language.key:upper()] or addon.Locale.Text(language.label)
            searchLanguages[#searchLanguages + 1] = {
                key = language.key,
                label = labelCounts[label] > 1 and addon.Locale.Text(language.label) or label,
                required = filters.Readable(defaults[language.key], "boolean") == true,
            }
            selected[language.key] = filters.Readable(defaults[language.key], "boolean") == true
                or filters.Readable(saved[language.key], "boolean") == true
        end
    end
    settings.searchLanguages = selected
end

local function SearchLanguageFilter()
    local available = filters.Readable(C_LFGList.GetAvailableLanguageSearchFilter(), "table") or {}
    local defaults = filters.Readable(C_LFGList.GetDefaultLanguageSearchFilter(), "table") or {}
    local offered, filter, additional = {}, {}, false
    for _, key in ipairs(available) do
        key = filters.Readable(key, "string")
        if key then offered[key] = true end
    end
    for _, language in ipairs(SEARCH_LANGUAGE_OPTIONS) do
        local key = language.key
        local required = filters.Readable(defaults[key], "boolean") == true
        local selected = offered[key] and (required or settings.searchLanguages[key] == true)
        filter[key] = selected == true
        if selected and not required then additional = true end
    end
    -- Preserve the native request when only the game's defaults are selected.
    -- Extra offered languages use a WowLocale map, never a string or bitmask.
    return additional and filter or nil
end

local function MakeSearchLanguageDropdown(frame)
    local activity = browse.ActivityDropdown
    local dropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    dropdown:SetSize(activity:GetSize())
    dropdown:SetScale(activity:GetScale())
    dropdown.Text:SetFontObject(activity.Text:GetFontObject())
    dropdown.Text:SetJustifyH(activity.Text:GetJustifyH())
    dropdown.Text:SetJustifyV(activity.Text:GetJustifyV())
    dropdown:SetPoint("RIGHT", frame.whispersButton, "LEFT", -SEARCH_CONTROL_GAP, 0)
    local function UpdateText()
        local count = 0
        for _, language in ipairs(searchLanguages) do
            if settings.searchLanguages[language.key] == true then
                count = count + 1
            end
        end
        dropdown:OverrideText(addon.Locale.Format("Languages (%d)", count))
    end
    local function Changed()
        UpdateText()
        if addon.BrowseSearchLanguagesChanged then addon.BrowseSearchLanguagesChanged() end
    end
    dropdown:SetupMenu(function(_, menu)
        InitializeSearchLanguages()
        UpdateText()
        addon.Locale.MenuText(menu:CreateTitle(addon.Locale.Text("Search languages")))
        local all = addon.Locale.MenuText(menu:CreateButton(addon.Locale.Text("Select all"), function()
            for _, language in ipairs(searchLanguages) do
                settings.searchLanguages[language.key] = true
            end
            Changed()
        end))
        all:SetResponse(MenuResponse.Refresh)
        local reset = addon.Locale.MenuText(menu:CreateButton(addon.Locale.Text("Default languages"), function()
            settings.searchLanguages = {}
            for _, language in ipairs(searchLanguages) do
                settings.searchLanguages[language.key] = language.required
            end
            Changed()
        end))
        reset:SetResponse(MenuResponse.Refresh)
        menu:CreateDivider()
        for _, language in ipairs(searchLanguages) do
            local checkbox = addon.Locale.MenuText(menu:CreateCheckbox(language.label, function(locale)
                return settings.searchLanguages[locale] == true
            end, function(locale)
                settings.searchLanguages[locale] = settings.searchLanguages[locale] ~= true
                Changed()
            end, language.key))
            checkbox:SetEnabled(not language.required)
            if language.required then
                checkbox:SetTooltip(function(tooltip)
                    tooltip:SetText(addon.Locale.Text("Selected by the game's default language settings."))
                end)
            end
        end
    end)
    Tooltip(dropdown, addon.Locale.Text("Search languages"), function()
        local selected = {}
        for _, language in ipairs(searchLanguages) do
            if settings.searchLanguages[language.key] == true then
                selected[#selected + 1] = language.label
            end
        end
        return (#selected > 0 and table.concat(selected, ", ") .. "." or addon.Locale.Text("No languages selected."))
            .. addon.Locale.Text(" The game's default choices remain checked. Click Refresh to apply any additional selections.")
    end)
    dropdown:HookScript("OnShow", function()
        InitializeSearchLanguages()
        UpdateText()
    end)
    UpdateText()
    frame.languageDropdown = dropdown
    return dropdown
end

local function MakeSortButtons(container, kind)
    local buttons, arrows = {}, {}
    local function UpdateIndicators()
        local sort = GetListingSort(kind)
        for key, arrow in pairs(arrows) do
            local active = sort.column == key
            if arrow:IsShown() ~= active then arrow:SetShown(active) end
            if active then
                arrow:SetDescending(sort.descending == true)
            end
        end
    end

    local function MakeSortButton(column)
        local button, label, arrow = MakeColumnHeader(container, addon.Locale.Text(column.label), column.width)
        if column.key == locationColumn.key or column.key == memberColumn.key then
            local textWidth = math.ceil(label:GetUnboundedStringWidth())
            button:SetWidth(math.max(column.width, textWidth + 34))
            if column.key == memberColumn.key then button.memberCountTextWidth = textWidth end
        elseif column.key == roleColumn.key then
            button:SetWidth(math.max(column.width, math.ceil(label:GetUnboundedStringWidth()) + 10))
        end
        if column.key == roleColumn.key or column.key == locationColumn.key then
            label:ClearAllPoints()
            label:SetPoint("CENTER", button, "CENTER")
            label:SetJustifyH("CENTER")
        end
        buttons[column.key] = button
        arrows[column.key] = arrow
        button:SetScript("OnClick", function()
            addon.Appearance:PlayClickSound()
            local sort = GetListingSort(kind)
            if sort.column ~= column.key then
                sort.column, sort.descending = column.key, false
            elseif not sort.descending then
                sort.descending = true
            else
                sort.column, sort.descending = nil, nil
            end
            UpdateIndicators()
            Refresh(kind)
        end)
        Tooltip(button, addon.Locale.Text(column.label), addon.Locale.Text(column.hint))
        HighlightTextOnHover(button, label, NORMAL_FONT_COLOR)
    end
    MakeSortButton(levelColumn)
    if kind ~= "whispers" then MakeSortButton(locationColumn) end
    if kind == "player" then
        MakeSortButton(roleColumn)
        container.roleSortButton = buttons.role
        panel.UpdatePlayerSortIndicators = UpdateIndicators
    elseif kind == "group" then
        MakeSortButton(memberColumn)
        buttons.memberCount:Hide()
        local label = Label(container, "", LISTING_ACTIVITY_FONT)
        label:SetPoint("LEFT", buttons.memberCount, "RIGHT", 6, 0)
        container.bossFilterLabel = label
        label:SetTextColor(1, 0.25, 0.25)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        label:SetMaxLines(1)
        label:Hide()
        panel.raidBossFilterLabel = label
        panel.UpdateGroupSortIndicators = UpdateIndicators
    elseif kind == "whispers" then
        MakeSortButton(activityColumn)
        panel.UpdateWhisperSortIndicators = UpdateIndicators
    end
    UpdateIndicators()
    return buttons
end

local function MakeFilters(frame)
    local tray = CreateFrame("Frame", nil, frame)
    frame.tutorialFilterTray = tray
    tray:SetPoint("TOPLEFT", 8, -4)
    tray:SetPoint("TOPRIGHT", -8, -4)
    tray:SetHeight(50)
    local rule = tray:CreateTexture(nil, "BORDER")
    rule:SetPoint("BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", 0, 0)
    rule:SetHeight(1)
    if theme and theme.border then rule:SetColorTexture(unpack(theme.border))
    else rule:SetColorTexture(0.58, 0.46, 0.28, 0.45) end

    local classControls
    local minLevel, maxLevel, clear

    local function UpdateClearButton()
        local hasFilters = settings.autoMatch == true or SelectedCount(settings.roles) > 0
            or settings.minLevel ~= nil or settings.maxLevel ~= nil
            or SelectedCount(settings.openings) > 0 or next(settings.classFilters) ~= nil
            or SelectedCount(settings.playerRoles) > 0
            or not filters.AllPlaystylesSelected(settings.playstyles)
            or settings.hideDefeatedRaidBosses == true and addon.BrowseCategory() == 114
            or filters.HasHiddenListings()
        clear:SetShown(hasFilters)
    end
    frame.UpdateClearFilters = UpdateClearButton

    local function ChangeFilter()
        UpdateClearButton()
        Refresh(true)
    end

    local function UpdateClassFilters()
        for key, button in pairs(classControls) do
            ShowFilterSelection(button, settings.classFilters[key])
        end
    end
    frame.UpdateClassFilters = UpdateClassFilters

    local function UpdateControls()
        UpdateClearButton()
        frame.UpdateGroupRoleFilters()
        UpdateClassFilters()
        minLevel:SetText(settings.minLevel and tostring(settings.minLevel) or "")
        maxLevel:SetText(settings.maxLevel and tostring(settings.maxLevel) or "")
    end
    frame.UpdateFilterControls = UpdateControls

    clear = addon.CreateBurgundyPanelButton(tray, Label, addon.Locale.Text("Clear filters"), GameFontNormalSmall)
    clear:SetSize(101, 24)
    clear:SetScript("OnClick", function()
        addon.Appearance:PlayClickSound()
        settings.autoMatch = false
        settings.minLevel, settings.maxLevel = nil, nil
        settings.roles, settings.openings, settings.classFilters = {}, {}, {}
        settings.playerRoles = {}
        settings.playstyles = filters.NormalizePlaystyles(nil)
        settings.hideDefeatedRaidBosses = nil
        filters.ClearHiddenListings()
        frame.UpdatePlayerRoleFilter()
        frame.UpdatePlaystyleFilter()
        UpdateControls()
        Refresh(true)
    end)

    local levelRow = MakeLevelRange(tray, settings, ChangeFilter)
    frame.levelRange = levelRow
    minLevel, maxLevel = levelRow.minLevel, levelRow.maxLevel

    local classes = GetClasses()
    classControls = MakeClassBar(tray, classes, ChangeFilter, clear, levelRow)
    if addon.Gamepad then
        addon.Gamepad:SetNavigationRow(clear, "browse-classes", #classes + 1)
        addon.Gamepad:SetNavigationRow(minLevel, "browse-classes", #classes + 2)
        addon.Gamepad:SetNavigationRow(maxLevel, "browse-classes", #classes + 3)
    end

    UpdateControls()
    return tray
end

local function FinderSizeLimits(finder)
    local right, bottom = UIParent:GetRight(), UIParent:GetBottom()
    local top = finder:GetTop()
    local left = math.max(20, finder:GetLeft() or 0)
    local rootToFinder = UIParent:GetEffectiveScale() / finder:GetEffectiveScale()
    return right and math.floor(right * rootToFinder - left - 44),
        top and bottom and math.floor(top - bottom * rootToFinder - 16)
end

local function GetSidePanelPlacement(finder, width, size)
    local left, screenLeft, screenRight = finder:GetLeft(), UIParent:GetLeft(), UIParent:GetRight()
    if not left or not screenLeft or not screenRight then
        return false, size.width
    end

    local rootToFinder = UIParent:GetEffectiveScale() / finder:GetEffectiveScale()
    local leftRoom = left - screenLeft * rootToFinder - DETAIL_SIDE_GAP
    local rightRoom = screenRight * rootToFinder - left - DETAIL_TAB_GAP - width
    local rightMinimum = size.preferRight and size.minimum or size.width
    local onLeft = rightRoom < rightMinimum and leftRoom > rightRoom
    local room = onLeft and leftRoom or rightRoom
    return onLeft, math.max(size.minimum, math.min(size.width, math.floor(room)))
end

local function GetWhispersBelowHeight(finder, height)
    local top, screenBottom = finder:GetTop(), UIParent:GetBottom()
    if not top or not screenBottom then
        return
    end
    local scale = UIParent:GetEffectiveScale() / finder:GetEffectiveScale()
    local room = math.floor(top - screenBottom * scale - WHISPER_GAP - 12) - height
    if room >= WHISPER_MIN_HEIGHT then
        return math.min(room, WHISPER_MAX_HEIGHT)
    end
end

local function SizeWhisperWindow(frame, width, maxHeight)
    local padding = WHISPER_TOP_INSET + WHISPER_BOTTOM_INSET
    local fitted = frame.whispers:GetFittedHeight(width - WHISPER_LEFT_INSET, math.max(1, maxHeight - padding))
    local window = frame.whisperWindow
    local height = fitted + padding
    local currentWidth, currentHeight = window:GetSize()
    if currentWidth ~= width or currentHeight ~= height then
        window:SetSize(width, height)
    end
end

local function ConfigureFinderLayout(frame, finder, listing, who)
    local stockWidth, stockHeight = finder:GetSize()
    local whoWidth = 620
    local drawer, whisperWindow = frame.details, frame.whisperWindow
    local sideOnLeft, sideHasWhispers, sideHasDetails, sideInfoOnly
    local whisperAnchoredBelow
    local independentDetails = false
    local function SyncDetailsWindow(independent)
        if independentDetails ~= (independent == true) then
            independentDetails = independent == true
            drawer:SetDetached(independentDetails)
            sideOnLeft, sideHasDetails = nil, nil
        end
        local shown = FeatureEnabled("detailsPanel") and selectedListing ~= nil
            and (frame:IsVisible() or independentDetails)
        if drawer:IsShown() ~= (shown == true) then drawer:SetShown(shown == true) end
    end
    local function Dimension(value, fallback)
        value = filters.Readable(value, "number")
        return value and value > 0 and value < math.huge and value or fallback
    end
    local preferredWidth = Dimension(settings.browseWidth, BROWSE_SIZE.width)
    local preferredHeight = Dimension(settings.browseHeight, BROWSE_SIZE.height)
    local sizing, pendingStop, pendingReset
    local resetPosition = filters.Readable(settings.browseResetPosition, "table")
    local function PinTopLeft(position)
        local left = position and filters.Readable(position.left, "number") or finder:GetLeft()
        local top = position and filters.Readable(position.top, "number") or finder:GetTop()
        if left and top then
            finder:ClearAllPoints()
            finder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        end
    end
    -- A full settings reset carries only this position across its explicit
    -- reload. Consume it once when the native finder can actually be sized.
    function addon.GetBrowseResetPosition()
        local left, top = finder:GetLeft(), finder:GetTop()
        if left and top then return { left = left, top = top } end
    end

    local function SyncSize()
        local independent = addon.Options and addon.Options:GetDetachChat() and not settings.useStandardBrowse
        -- Resolve the docked bounds before the first detach, including after reload.
        local detaching = independent and not independentDetails and selectedListing ~= nil
        if not detaching then SyncDetailsWindow(independent and independentDetails) end
        if not finder:IsVisible() or finder:IsForbidden() then
            if detaching then SyncDetailsWindow(true) end
            return
        end

        local canSetSize = not InCombatLockdown()
        if canSetSize and resetPosition then
            PinTopLeft(resetPosition)
            resetPosition, settings.browseResetPosition = nil, nil
        end
        local currentWidth, currentHeight = finder:GetSize()
        local width, height = stockWidth, stockHeight
        local showWhispers = frame:IsVisible() and whisperWindow:IsShown()
        local showDetails = not independentDetails and frame:IsVisible() and FeatureEnabled("detailsPanel")
            and selectedListing ~= nil
        local onLeft, sideWidth, belowHeight, sideWhispers
        if listing:IsShown() and addon.CreateListing and addon.CreateListing.GetPreferredHeight then
            local _, maxHeight = FinderSizeLimits(finder)
            height = addon.CreateListing:GetPreferredHeight(stockHeight, maxHeight)
        elseif not listing:IsShown() and not settings.useStandardBrowse then
            if sizing then
                width, height = currentWidth, currentHeight
            else
                local maxWidth, maxHeight = FinderSizeLimits(finder)
                local isWho = who and who:IsShown() and not frame:IsVisible()
                local wantedWidth = isWho and whoWidth or math.max(BROWSE_MIN_SIZE.width, preferredWidth)
                local wantedHeight = math.max(BROWSE_MIN_SIZE.height, preferredHeight)
                width = math.max(stockWidth, math.min(wantedWidth, maxWidth or wantedWidth))
                height = math.max(stockHeight, math.min(wantedHeight, maxHeight or wantedHeight))
            end
        end
        if canSetSize then
            if width ~= currentWidth or height ~= currentHeight then
                finder:SetSize(width, height)
            end
        else
            width, height = currentWidth, currentHeight
        end
        if not listing:IsShown() and not settings.useStandardBrowse then
            if showWhispers then
                belowHeight = GetWhispersBelowHeight(finder, height)
            end
            sideWhispers = showWhispers and not belowHeight
            local sideSize = sideWhispers and WHISPER_SIZE or showDetails and DETAIL_SIZE
            if sideSize then
                onLeft, sideWidth = GetSidePanelPlacement(finder, width, sideSize)
            end
        end
        if belowHeight then
            if not whisperAnchoredBelow then
                whisperWindow:ClearAllPoints()
                whisperWindow:SetPoint("TOPLEFT", finder, "BOTTOMLEFT", 0, -WHISPER_GAP)
                whisperAnchoredBelow = true
                sideHasWhispers = nil
            end
            SizeWhisperWindow(frame, width, belowHeight)
        elseif whisperAnchoredBelow then
            whisperAnchoredBelow = false
        end
        if not sideWidth then
            if detaching then SyncDetailsWindow(true) end
            return
        end
        local infoOnly = drawer:IsInfoOnly()
        local reanchored = sideOnLeft ~= onLeft or sideHasWhispers ~= sideWhispers or sideHasDetails ~= showDetails or sideInfoOnly ~= infoOnly
        if reanchored then
            sideOnLeft, sideHasWhispers, sideHasDetails = onLeft, sideWhispers, showDetails
            sideInfoOnly = infoOnly
            local side, edge = onLeft and "RIGHT" or "LEFT", onLeft and "LEFT" or "RIGHT"
            local offset = onLeft and -DETAIL_SIDE_GAP or DETAIL_TAB_GAP
            local split = sideWhispers and showDetails
            if sideWhispers then
                whisperWindow:ClearAllPoints()
                whisperWindow:SetPoint("TOP" .. side, finder, "TOP" .. edge, offset, 0)
            end
            if showDetails then
                drawer:ClearAllPoints()
                drawer:SetPoint("TOP" .. side, finder, split and edge or "TOP" .. edge,
                    offset, split and -3 or 0)
                if not infoOnly then drawer:SetPoint("BOTTOM" .. side, finder, "BOTTOM" .. edge, offset, 0) end
            end
        end
        if showDetails then
            if drawer:GetWidth() ~= sideWidth then drawer:SetWidth(sideWidth) end
            drawer:SetLayoutHeight(sideWhispers and height / 2 - 3 or height, reanchored)
        end
        if detaching then SyncDetailsWindow(true) end
        if sideWhispers then
            local maxHeight = showDetails and not independentDetails and height / 2 - 3 or height
            SizeWhisperWindow(frame, sideWidth, maxHeight)
        end
    end

    local function SyncLayout()
        SyncSize()
    end

    -- One input-only corner. Native sizing drives the existing anchored panes;
    -- no artwork, polling, result refresh or per-pixel settings writes.
    local resize = CreateFrame("Frame", nil, frame)
    resize:SetPoint("BOTTOMRIGHT", finder, "BOTTOMRIGHT", 1, -1)
    resize:SetSize(16, 16)
    resize:SetFrameLevel(frame:GetFrameLevel() + 15)
    resize:EnableMouse(false)
    frame.resizeHandle = resize
    local ready, cursorShown, resizeBounds
    local function Prepare()
        if ready or InCombatLockdown() or finder:IsForbidden() then return end
        resizeBounds = { finder:GetResizeBounds() }
        finder:SetResizable(true)
        ready = true
    end
    local function ClearCursor()
        if cursorShown then SetCursor(nil); cursorShown = nil end
    end
    local function StopSizing()
        if not sizing then return false end
        if InCombatLockdown() then pendingStop = true; return false end
        sizing, pendingStop = nil, nil
        finder:StopMovingOrSizing()
        finder:SetResizeBounds(unpack(resizeBounds))
        preferredWidth, preferredHeight = finder:GetSize()
        settings.browseWidth, settings.browseHeight = preferredWidth, preferredHeight
        return true
    end
    frame.StopResizing = StopSizing
    function addon.ResetBrowseSize()
        if InCombatLockdown() then pendingReset = true; return end
        StopSizing()
        PinTopLeft()
        resetPosition, settings.browseResetPosition = nil, nil
        pendingReset = nil
        preferredWidth, preferredHeight = BROWSE_SIZE.width, BROWSE_SIZE.height
        settings.browseWidth, settings.browseHeight = nil, nil
        SyncLayout()
    end
    resize:SetScript("OnEnter", function()
        SetCursor("UI_RESIZE_CURSOR")
        cursorShown = true
    end)
    resize:SetScript("OnLeave", ClearCursor)
    resize:RegisterForDrag("LeftButton")
    resize:SetScript("OnDragStart", function(_, button)
        if (button and button ~= "LeftButton") or sizing or InCombatLockdown()
            or finder:IsForbidden() or not frame:IsVisible() then return end
        Prepare()
        if not ready then return end
        local maxWidth, maxHeight = FinderSizeLimits(finder)
        local minWidth = math.max(stockWidth, math.min(BROWSE_MIN_SIZE.width, maxWidth or BROWSE_MIN_SIZE.width))
        local minHeight = math.max(stockHeight, math.min(BROWSE_MIN_SIZE.height, maxHeight or BROWSE_MIN_SIZE.height))
        finder:SetResizeBounds(minWidth, minHeight, math.max(minWidth, maxWidth or minWidth),
            math.max(minHeight, maxHeight or minHeight))
        PinTopLeft()
        if addon.Gamepad then addon.Gamepad:UseMouse() end
        sizing = true
        finder:StartSizing("BOTTOMRIGHT", true)
    end)
    resize:SetScript("OnDragStop", function()
        if StopSizing() then SyncLayout() end
    end)
    resize:SetScript("OnHide", function() ClearCursor(); StopSizing() end)
    resize:RegisterEvent("PLAYER_REGEN_DISABLED")
    resize:RegisterEvent("PLAYER_REGEN_ENABLED")
    resize:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            resize:EnableMouse(false)
            ClearCursor()
            StopSizing()
        else
            Prepare()
            if pendingReset then addon.ResetBrowseSize()
            elseif pendingStop and StopSizing() then SyncLayout()
            elseif resetPosition then SyncLayout() end
            resize:EnableMouse(ready == true)
        end
    end)
    finder:HookScript("OnSizeChanged", function()
        if sizing then SyncSize() end
    end)
    Prepare()
    resize:EnableMouse(ready == true and not InCombatLockdown())
    finder:HookScript("OnShow", SyncLayout)
    finder:HookScript("OnHide", function() SyncDetailsWindow(independentDetails) end)
    listing:HookScript("OnShow", SyncLayout)
    listing:HookScript("OnHide", SyncLayout)
    if who then
        who:HookScript("OnShow", SyncLayout)
        who:HookScript("OnHide", SyncLayout)
    end
    function addon.UpdateCreateListingSize()
        if listing:IsShown() then SyncLayout() end
    end
    return SyncLayout
end

local function AttachElvUIHeaderLayout()
    if not panel or panel.elvuiHeaderHooked then return end
    local engine = ElvUI and ElvUI[1]
    local skins = engine and engine.private and engine.private.skins
    local blizzard = skins and skins.blizzard
    if not blizzard or not blizzard.enable or not blizzard.lfg
        or type(engine.GetModule) ~= "function" then return end
    skins = engine:GetModule("Skins", true)
    if not skins or type(skins.Blizzard_GroupFinder_VanillaStyle) ~= "function"
        or type(skins.HandleDropDownBox) ~= "function" then return end
    local cog, delist, refresh = browse.OptionsButton, panel.delistButton, browse.RefreshButton
    local function PositionButtons()
        local changed = false
        if not cog:IsShown() then cog:Show() end
        if not panel.elvuiPlaystyleSkinned then
            skins:HandleDropDownBox(panel.playstyleDropdown, 150)
            panel.elvuiPlaystyleSkinned = true
            changed = true
        end
        local point, relative, relativePoint, x, y = delist:GetPoint()
        if delist:GetNumPoints() ~= 1 or point ~= "LEFT" or relative ~= cog
            or relativePoint ~= "RIGHT" or x ~= SEARCH_CONTROL_GAP or y ~= -2 then
            delist:ClearAllPoints()
            delist:SetPoint("LEFT", cog, "RIGHT", SEARCH_CONTROL_GAP, -2)
            changed = true
        end
        -- Skinning also moves Refresh. Reuse our existing placement after it
        -- runs, without changing ElvUI's cog anchor or repeating stable work.
        point, relative, relativePoint, x, y = refresh:GetPoint()
        if changed or point ~= "LEFT" or relative ~= panel.playstyleDropdown
            or relativePoint ~= "RIGHT" or x ~= 9 or y ~= 0 then
            panel.LayoutPlaystyleFilter()
        end
    end
    panel.elvuiHeaderHooked = true
    hooksecurefunc(skins, "Blizzard_GroupFinder_VanillaStyle", PositionButtons)
    if skins.Initialized then PositionButtons() end
end

local function InitializeClassicUIWindow()
    local ui = ClassicUIForeverAPI
    local command = SlashCmdList and SlashCmdList.FOREVERCLASSICUI
    if not ui or type(ui.IsOn) ~= "function" or type(command) ~= "function" then return end
    local db = filters.Readable(LFGEnhancedAccountDB, "table")
    if db and db.classicWindowDefaultSet then return end
    local enabled = ui.IsOn("groupFinder")
    if type(enabled) ~= "boolean" then return end
    -- ClassicUI exposes its setting through /fcui, not a settings setter API.
    -- Use that normal toggle before login paints its fixed-size LFG layout.
    if enabled then command("groupFinder off") end
    if ui.IsOn("groupFinder") ~= false then return end
    if not db then db = {}; LFGEnhancedAccountDB = db end
    db.classicWindowDefaultSet = true
end

local pendingEllesmereSkinDefault
local function InitializeEllesmereUIWindow()
    local ui = EllesmereUI
    local config = filters.Readable(EllesmereUIDB, "table")
    if not ui or ui.IS_FOREVER ~= true or EUI_CLIENT_BLOCKED or not config
        or not (C_AddOns and C_AddOns.IsAddOnLoaded) then return end

    local db = filters.Readable(LFGEnhancedAccountDB, "table")
    local skin = not (db and db.ellesmereSkinDefaultSet) and type(ui.GetBlizzWindowStyle) == "function"
        and C_AddOns.IsAddOnLoaded("EllesmereUIBlizzardSkin")
    local finder = not (db and db.ellesmereFinderDefaultSet) and C_AddOns.IsAddOnLoaded("EllesmereUIGroupFinder")
    if not skin and not finder then return end
    if not db then db = {}; LFGEnhancedAccountDB = db end

    -- Match the two EllesmereUI controls for the Forever finder only.
    if skin then
        if config.reskinLFGMenu ~= false then config.reskinLFGMenu = false end
        pendingEllesmereSkinDefault = config
        db.ellesmereSkinDefaultSet = true
    end
    if finder then
        local groupFinder = filters.Readable(config.groupFinder, "table")
        if groupFinder and groupFinder.foreverEnabled == true then groupFinder.foreverEnabled = false end
        db.ellesmereFinderDefaultSet = true
    end
end

local function AttachUIIntegrations(event, name)
    AttachElvUIHeaderLayout()
    if event == "ADDON_LOADED" and name == addonName then
        InitializeClassicUIWindow()
        InitializeEllesmereUIWindow()
    end
    if event ~= "PLAYER_LOGIN" then return end
    if pendingEllesmereSkinDefault then
        -- EllesmereUI can restore the active look during this first login.
        if pendingEllesmereSkinDefault == EllesmereUIDB and pendingEllesmereSkinDefault.reskinLFGMenu ~= false then
            pendingEllesmereSkinDefault.reskinLFGMenu = false
        end
        pendingEllesmereSkinDefault = nil
    end
    local ui = DaylightUI
    if not ui or type(ui.Get) ~= "function" or type(ui.Set) ~= "function"
        or type(ui.On) ~= "function" then return end
    local function SetWindowDefault()
        local db = filters.Readable(LFGEnhancedAccountDB, "table")
        if db and db.daylightWindowDefaultSet then return end
        local enabled = ui:Get("GroupFinder", "enabled")
        if type(enabled) ~= "boolean" then return end
        -- This is the same setting as DaylightUI's "Use the game's own window"
        -- button. Apply once, then leave later manual choices alone.
        if enabled and not ui:Set("GroupFinder", "enabled", false) then return end
        if not db then db = {}; LFGEnhancedAccountDB = db end
        db.daylightWindowDefaultSet = true
    end
    if ui.loggedIn then SetWindowDefault() else ui.On("Login", SetWindowDefault) end
end

LayoutBrowseControls = function(frame)
    local dropdown = frame.languageDropdown
    dropdown:ClearAllPoints()
    if FeatureEnabled("whisperList") then
        dropdown:SetPoint("RIGHT", frame.whispersButton, "LEFT", -SEARCH_CONTROL_GAP, 0)
    else
        dropdown:SetPoint("RIGHT", frame, "BOTTOMRIGHT", -FOOTER_PADDING, FOOTER_HEIGHT / 2)
    end
    dropdown:SetSize(browse.ActivityDropdown:GetSize())
    dropdown:SetScale(browse.ActivityDropdown:GetScale())
    if frame.LayoutPlaystyleFilter then frame.LayoutPlaystyleFilter() end
end

local function MakeWhispersButtonGlow(button)
    -- One continuous rounded outline avoids seams between edge and corner fades.
    local texture = button:CreateTexture(nil, "BACKGROUND", nil, -1)
    texture:SetPoint("TOPLEFT", button, "TOPLEFT", -8, 8)
    texture:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 8, -8)
    texture:SetTexture("Interface\\AddOns\\" .. addonName .. "\\WhispersGlow.tga")
    texture:SetBlendMode("BLEND")
    if theme and theme.accent then texture:SetVertexColor(unpack(theme.accent))
    else texture:SetVertexColor(1, 0.70, 0.21) end
    texture:SetSnapToPixelGrid(false)
    texture:SetTexelSnappingBias(0)
    texture:Hide()

    local pulse = texture:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetOrder(1)
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(2)
    fade:SetSmoothing("IN_OUT")

    local unread = false
    local function Stop()
        pulse:Stop()
        texture:SetAlpha(1)
        texture:Hide()
    end
    local function Refresh(restart)
        if not unread or not button:IsVisible() then
            Stop()
            return
        end
        texture:Show()
        if restart then pulse:Stop() end
        if not pulse:IsPlaying() then
            texture:SetAlpha(1)
            pulse:Play()
        end
    end
    button:HookScript("OnShow", function() Refresh() end)
    button:HookScript("OnHide", Stop)

    local glow = {}
    function glow:SetUnread(value, newMessage)
        unread = value == true
        Refresh(newMessage)
    end
    return glow
end

-- Dock the Raid Comp launcher on the LFG Forever side rail when that addon is
-- present. LFG Forever builds its own LFGForeverFrame with a rail of four
-- LargeSideTabButtonTemplate tabs, while Blizzard's LFGParentFrame is closed as
-- soon as its launcher is clicked. Its addon table is private (there is no
-- _G.LFGForever to hook), but the frame itself is a global created lazily on
-- first open, so watch for it and append our tab below BetterTab.
function addon.AttachRaidCompToLFGForever(raidButton)
    if not raidButton then return end
    local function TryAttach()
        local lfgf = _G.LFGForeverFrame
        if not lfgf or not lfgf.BetterTab then return false end
        if raidButton:GetParent() == lfgf then return true end
        raidButton:SetParent(lfgf)
        raidButton:ClearAllPoints()
        raidButton:SetPoint("TOPLEFT", lfgf.BetterTab, "BOTTOMLEFT", 0, -2)
        if raidButton.Icon then
            raidButton.Icon:SetSize(30, 30)
            raidButton.Icon:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875)
        end
        raidButton:SetFrameLevel(lfgf.BetterTab:GetFrameLevel())
        return true
    end
    raidButton.AttachToLFGForever = TryAttach
    if TryAttach() then return end
    raidButton:SetScript("OnUpdate", function(self)
        if self.AttachToLFGForever() then
            self:SetScript("OnUpdate", nil)
        end
    end)
end

local function BuildPanel()
    -- Reuse the existing addon upvalue: this constructor is at Lua 5.1's limit.
    local colors = addon.Theme and addon.Theme.colors
    -- Cover the results and footer with an addon-owned child. Blizzard still
    -- owns the parent, tab state, original rows, and search controls.
    local frame = CreateFrame("Frame", nil, browse)
    panel = frame
    frame:Hide()
    CreateLargerFont(TEXT_FONT, GameFontHighlight)
    CreateLargerFont(HEADING_FONT, GameFontNormal)
    if colors and colors.heading then
        CreateLargerFont(LISTING_HEADING_FONT, GameFontNormal):SetTextColor(unpack(colors.heading))
    else
        CreateLargerFont(LISTING_HEADING_FONT, GameFontNormal):SetTextColor(0.95, 0.77, 0.44)
    end
    CreateLargerFont(LISTING_ROW_FONT, GameFontHighlight, 16)
    CreateLargerFont(LISTING_ACTIVITY_FONT, GameFontHighlight, 12)
    browseTooltip = CreateFrame("GameTooltip", "LFGEnhancedBrowseTooltip", UIParent, "GameTooltipTemplate")
    browseTooltip:SetFrameStrata("TOOLTIP")
    browseTooltip:SetClampedToScreen(true)
    browseTooltip:SetScale(1.08)
    -- Native tooltip art is translucent and its style resets on hide. Keep a
    -- solid backing under its center; anchors handle sizing without updates.
    local tooltipBackground = browseTooltip:CreateTexture(nil, "BACKGROUND", nil, -8)
    tooltipBackground:SetAllPoints(browseTooltip.NineSlice.Center)
    tooltipBackground:SetColorTexture(0, 0, 0, 1)
    browseTooltip:HookScript("OnUpdate", addon.ListingTooltip.UpdateCursor)
    browseTooltip:HookScript("OnHide", addon.ListingTooltip.StopCursor)
    browseTooltip:Hide()
    frame:SetPoint("TOPLEFT", browse, "TOPLEFT", 4, -82)
    frame:SetPoint("BOTTOMRIGHT", browse, "BOTTOMRIGHT", -4, 7)
    frame:SetFrameLevel(browse:GetFrameLevel() + 10)

    -- Split one continuous gradient around the native search controls so the
    -- lower slice still masks Blizzard's results beneath our class filters.
    local headerBackground = CreateFrame("Frame", nil, browse)
    headerBackground:SetFrameLevel(browse:GetFrameLevel())
    headerBackground:EnableMouse(false)
    headerBackground:SetPoint("TOPLEFT", browse, "TOPLEFT", 4, -21)
    headerBackground:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 0)
    local headerFill = headerBackground:CreateTexture(nil, "OVERLAY", nil, 7)
    headerFill:SetAllPoints()
    headerFill:SetColorTexture(1, 1, 1, 1)
    headerBackground:Hide()

    frame:EnableMouse(true)
    frame:HookScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then
            addon.RetryBrowseSearch()
        end
    end)
    local backing = frame:CreateTexture(nil, "BACKGROUND")
    if colors and colors.window then backing:SetColorTexture(unpack(colors.window))
    else backing:SetColorTexture(0.10, 0.081, 0.067, 1) end
    local background = frame:CreateTexture(nil, "BORDER")
    if colors and colors.flat then
        background:SetColorTexture(unpack(colors.window))
    else
        background:SetAtlas("groupfinder-background", false)
        if not (colors and colors.classic) then background:SetAlpha(0.42) end
        if colors and colors.artTint then background:SetVertexColor(unpack(colors.artTint)) end
    end

    local body = CreateFrame("Frame", nil, frame)
    frame.body = body

    local function CreatePane(kind, parent, onClose)
        return addon.CreateListingPane(parent, {
            title = addon.Locale.Text(sectionLabels[kind]),
            label = Label,
            rowFont = kind ~= "whispers" and LISTING_ROW_FONT or nil,
            activityFont = kind ~= "whispers" and LISTING_ACTIVITY_FONT or nil,
            canReuseMetadata = kind ~= "whispers" and addon.CanReuseBrowseListingMetadata or nil,
            getActionState = addon.GetBrowseActionState,
            getAppearanceRevision = addon.Appearance and function() return addon.Appearance:GetListingRevision() end or nil,
            createSortButtons = function(header) return MakeSortButtons(header, kind) end,
            createFilters = kind == "group" and MakeGroupRoleFilters or kind == "player" and MakePlayerRoleFilter or nil,
            classColor = ClassColor,
            classLabel = kind == "whispers" and ClassLabel or nil,
            leftInset = kind == "whispers" and WHISPER_LEFT_INSET or nil,
            roles = roles,
            groupRoles = (kind == "group" or kind == "whispers") and GroupRoles or nil,
            onSelect = function(entry)
                if kind == "whispers" and addon.Options:GetDetailsPanelMode() ~= "full" then
                    OpenListingChat(entry)
                else
                    SelectListing(entry)
                end
                addon.RetryBrowseSearch()
                if addon.Tutorial then addon.Tutorial:OnListingSelected(entry) end
            end,
            onContextMenu = listingActions.contextMenu,
            onHideListing = kind ~= "whispers" and listingActions.hideListing or nil,
            onListingAction = kind ~= "whispers" and listingActions.activateListing or nil,
            onClose = onClose,
            onClear = kind == "whispers" and ClearWhisperList or nil,
            onDelete = kind == "whispers" and DeleteWhisper or nil,
            onInvite = kind ~= "group" and InviteListing or nil,
            onRequest = kind == "group" and ClickInviteRequest or nil,
            requestState = kind == "group" and requests.GetState or nil,
            locationEnabled = kind ~= "whispers" and FeatureEnabled("locationColumn"),
            onWhisper = kind == "whispers" and listingActions.openChat or nil,
            actionsAvailable = ActionsAvailable,
            canInvite = CanInvite,
            inviteDescription = listingActions.inviteDescription,
            tooltip = Tooltip,
            showListingTooltip = kind ~= "whispers" and addon.ListingTooltip.Show or nil,
            hideListingTooltip = kind ~= "whispers" and addon.ListingTooltip.Hide or nil,
            refreshListingTooltip = kind ~= "whispers" and addon.ListingTooltip.Refresh or nil,
        })
    end
    frame.groups = CreatePane("group", body)
    frame.players = CreatePane("player", body)
    frame.whisperWindow = addon.CreateBrowseSidePanel(frame)
    frame.whisperWindow:Hide()
    frame.whispers = CreatePane("whispers", frame.whisperWindow, function()
        SetWhisperWindowShown(false)
    end)
    frame.whispers:SetPoint("TOPLEFT", WHISPER_LEFT_INSET, -WHISPER_TOP_INSET)
    frame.whispers:SetPoint("BOTTOMRIGHT", 0, WHISPER_BOTTOM_INSET)
    frame.whispers:SetStatus(addon.Locale.Text("No LFG whispers yet."))
    frame.details = addon.CreateListingDetails(frame, {
        width = DETAIL_SIZE.width,
        label = Label,
        memberDetails = MemberDetails,
        tooltip = browseTooltip,
        classColor = ClassColor,
        onClose = function() SelectListing(nil) end,
        onReply = SendWhisperReply,
        getLocationChecks = function(entry)
            return addon.RosterWho
        end,
        getMessages = function(entry)
            return whisperInbox:GetMessages(entry.conversationID, not entry.isWhisper)
        end,
    })
    frame.resultCount = Label(frame, "")
    frame.resultCount:SetPoint("LEFT", frame, "BOTTOMLEFT", 12, FOOTER_HEIGHT / 2)
    frame.resultCount:SetJustifyH("LEFT")
    frame.resultCount:SetWordWrap(false)
    frame.resultCount:SetMaxLines(1)
    local footerRule = frame:CreateTexture(nil, "BORDER")
    footerRule:SetPoint("BOTTOMLEFT", FOOTER_PADDING, FOOTER_HEIGHT)
    footerRule:SetPoint("BOTTOMRIGHT", -FOOTER_PADDING, FOOTER_HEIGHT)
    footerRule:SetHeight(1)
    if colors and colors.border then footerRule:SetColorTexture(unpack(colors.border))
    else footerRule:SetColorTexture(0.90, 0.74, 0.46, 0.22) end
    local whispers = addon.CreateWhisperPanelButton(frame, Label)
    whispers:SetSize(132, WHISPER_BUTTON_HEIGHT)
    whispers:SetScript("OnClick", function()
        addon.Appearance:PlayClickSound()
        SetWhisperWindowShown(not frame.whisperWindow:IsShown())
    end)
    whispers:SetPoint("BOTTOMRIGHT", -FOOTER_PADDING, FOOTER_PADDING)
    frame.whispersButton = whispers

    local optionsButton = addon.CreateDarkPanelButton(frame, Label, addon.Locale.Text("Settings"))
    optionsButton.label:SetFontObject(addon.Locale.Font(GameFontNormal))
    frame.tutorialOptionsButton = optionsButton
    optionsButton:SetSize(90, 28)
    optionsButton:SetScript("OnClick", function()
        addon.Appearance:PlayClickSound()
        addon.Options:Toggle()
    end)

    local delist = addon.CreateBurgundyPanelButton(frame, Label, addon.Locale.Text("Delist"), _G[HEADING_FONT])
    delist:SetSize(82, 28)
    delist:SetScript("OnClick", DelistListing)
    delist:SetPoint("RIGHT", browse.OptionsButton, "LEFT", -SEARCH_CONTROL_GAP, -2)
    frame.delistButton = delist
    MakePlaystyleFilter(frame)
    MakeSearchLanguageDropdown(frame)
    optionsButton:SetPoint("RIGHT", frame.languageDropdown, "LEFT", -SEARCH_CONTROL_GAP, 0)
    local raidButton = CreateFrame("Frame", nil, LFGParentFrame, "LargeSideTabButtonTemplate")
    addon.RaidComp.AttachLauncherPlacement(LFGParentFrame, raidButton)
    raidButton:SetFrameLevel(LFGParentFrame.WhoListingTab:GetFrameLevel())
    addon.AttachRaidCompToLFGForever(raidButton)
    raidButton:EnableMouse(true)
    do
        local title = addon.Locale.Text("Raid Comp")
        local description = addon.Locale.Text("Arrange your groups and check buff coverage.")
        local settingsHint = addon.Locale.Text("Disable / Enable in Settings")
        raidButton.tooltipText = title .. "\n" .. description .. "\n|cffa6a6a6" .. settingsHint .. "|r"
        function raidButton:GetTooltipTextSetupFunction()
            return self.SetupTooltipText
        end
        function raidButton.SetupTooltipText(tooltip)
            tooltip:SetText(title)
            tooltip:AddLine(description, 1, 1, 1, true)
            tooltip:AddLine(settingsHint, 0.65, 0.65, 0.65, true)
            return true
        end
    end
    raidButton.iconTexture = "Interface\\Icons\\INV_Misc_GroupNeedMore"
    raidButton.Icon:SetTexture(raidButton.iconTexture)
    raidButton:SetFillToInterior(true)
    raidButton:SetChecked(false)
    -- The template binds OnMouseUp at creation. Bind the owned tab's script
    -- directly to use our click sound in place of the native tab sound.
    raidButton:SetScript("OnMouseUp", function(self, button, upInside)
        if button ~= "LeftButton" then return end
        self.Icon:SetPoint("CENTER", self:GetFinalIconAnchorOffsets())
        if upInside then
            addon.Appearance:PlayClickSound()
            addon.RaidComp:Toggle(raidButton:GetParent())
        end
    end)
    if addon.Gamepad then addon.Gamepad:RegisterControl(raidButton, raidButton.tooltipText) end
    frame.raidButton = raidButton
    if addon.Gamepad then
        addon.Gamepad:SetNavigationRow(optionsButton, "browse-footer", 1)
        addon.Gamepad:SetNavigationRow(frame.languageDropdown, "browse-footer", 2)
        addon.Gamepad:SetNavigationRow(whispers, "browse-footer", 3)
    end

    local autoMatch
    if AUTO_MATCH_ENABLED then
        autoMatch = CreateFrame("Button", nil, frame)
        autoMatch:SetSize(126, 28)
        autoMatch:SetPoint("RIGHT", optionsButton, "LEFT", -SEARCH_CONTROL_GAP, 0)
        local autoCheck = CreateFrame("CheckButton", nil, autoMatch, "UICheckButtonTemplate")
        autoCheck:SetSize(26, 26)
        autoCheck:SetPoint("LEFT")
        local autoLabel = Label(autoMatch, addon.Locale.Text("Auto match"))
        autoLabel:SetPoint("LEFT", autoCheck, "RIGHT", 2, 0)
        autoLabel:SetJustifyV("MIDDLE")
        frame.UpdateAutoMatch = function(context)
            autoCheck:SetChecked(settings.autoMatch == true)
            if colors and colors.mutedColors then
                autoLabel:SetTextColor(unpack(settings.autoMatch == true and context and not context.ready
                    and colors.muted or colors.accent))
            elseif settings.autoMatch == true and context and not context.ready then
                autoLabel:SetTextColor(0.76, 0.70, 0.58)
            else
                autoLabel:SetTextColor(1, 0.82, 0)
            end
            if frame.UpdatePlayerRoleFilterText then frame.UpdatePlayerRoleFilterText() end
        end
        local function ToggleAutoMatch()
            if not AUTO_MATCH_ENABLED then return end
            settings.autoMatch = settings.autoMatch ~= true
            if not settings.autoMatch then
                settings.roles, settings.openings, settings.playerRoles = {}, {}, {}
                frame.autoMatchContext = nil
                frame.UpdateGroupRoleFilters()
                frame.UpdatePlayerRoleFilter()
            end
            frame.UpdateAutoMatch()
            frame.UpdateClearFilters()
            Refresh(true)
        end
        autoMatch:SetScript("OnClick", ToggleAutoMatch)
        autoCheck:SetScript("OnClick", ToggleAutoMatch)
        local showPartyTooltip, hidePartyTooltip = addon.CreateAutoMatchTooltip(autoMatch, function()
            local listings = nativeListings or (browseSnapshot and browseSnapshot.listings) or {}
            return addon.AutoMatch:BuildContext(listings, browse.ActivityDropdown.selectedValues, 2)
        end)
        for _, control in ipairs({ autoMatch, autoCheck }) do
            control:SetScript("OnEnter", function() browseTooltip:Hide(); showPartyTooltip() end)
            control:SetScript("OnLeave", hidePartyTooltip)
        end
        frame.autoMatchButton = autoMatch
        frame.UpdateAutoMatch()
    else
        frame.UpdateAutoMatch = function() end
    end

    local glow = MakeWhispersButtonGlow(whispers)
    UpdateWhisperButton = function(newWhisper)
        local unread = whisperInbox:GetUnreadCount()
        local flash = newWhisper
        whispers.label:SetText(unread > 0 and addon.Locale.Format("Whispers (%d)", unread) or addon.Locale.Text("Whispers"))
        local enabled = FeatureEnabled("whisperList")
        whispers:SetShown(enabled)
        glow:SetUnread(enabled and unread > 0, enabled and flash)
    end
    UpdateWhisperButton()
    local tray = MakeFilters(frame)
    local filterFill = frame:CreateTexture(nil, "BORDER", nil, 1)
    filterFill:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    filterFill:SetPoint("BOTTOMRIGHT", tray, "BOTTOMRIGHT", 8, 0)
    if colors and colors.classic then
        headerFill:SetAtlas("groupfinder-Stat-StoneBG", false)
        filterFill:SetAtlas("groupfinder-Stat-StoneBG", false)
    else
        filterFill:SetColorTexture(1, 1, 1, 1)
        local topR, topG, topB = 0.24, 0.195, 0.14
        local bottomR, bottomG, bottomB = 0.14, 0.11, 0.08
        if colors and colors.headerTop then topR, topG, topB = unpack(colors.headerTop) end
        if colors and colors.headerBottom then bottomR, bottomG, bottomB = unpack(colors.headerBottom) end
        local function UpdateHeaderGradient()
            local headerHeight = headerBackground:GetHeight()
            local progress = headerHeight / (headerHeight + tray:GetHeight() + 4)
            local seam = CreateColor(topR + (bottomR - topR) * progress,
                topG + (bottomG - topG) * progress, topB + (bottomB - topB) * progress, 1)
            headerFill:SetGradient("VERTICAL", seam, CreateColor(topR, topG, topB, 1))
            filterFill:SetGradient("VERTICAL", CreateColor(bottomR, bottomG, bottomB, 1), seam)
        end
        tray:HookScript("OnSizeChanged", UpdateHeaderGradient)
        UpdateHeaderGradient()
    end
    backing:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", -8, 0)
    backing:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    background:SetAllPoints(backing)
    frame.resultCount:SetPoint("RIGHT", optionsButton, "LEFT", -SEARCH_CONTROL_GAP, 0)
    UpdateDelistButton()
    body:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", -2, -7)
    body:SetPoint("TOPRIGHT", tray, "BOTTOMRIGHT", 2, -7)
    body:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 6, FOOTER_HEIGHT + 2)
    SyncFinderSize = ConfigureFinderLayout(frame, LFGParentFrame, LFGListingFrame, LFGWhoListFrame)
    addon.AttachFinderDragging(LFGParentFrame)
    body:SetScript("OnSizeChanged", LayoutResults)
    local controlsWidth = frame:GetWidth()
    frame:SetScript("OnSizeChanged", function(self, width)
        if width ~= controlsWidth then
            controlsWidth = width
            if self:IsVisible() then LayoutBrowseControls(self) end
        end
    end)
    LayoutBrowseControls(frame)
    frame:SetScript("OnShow", function()
        addon.RefreshBrowseActionState()
        if addon.SyncBrowseSearchButton then addon.SyncBrowseSearchButton() end
        if settings.hideDefeatedRaidBosses == true then frame.UpdateClearFilters() end
        headerBackground:Show()
        UpdateDelistButton()
        SyncFinderSize()
        LayoutBrowseControls(frame)
        LayoutResults(body)
        QueueNativeRefresh("show")
    end)
    frame:SetScript("OnHide", function()
        frame:StopResizing()
        if addon.SyncBrowseSearchButton then addon.SyncBrowseSearchButton() end
        headerBackground:Hide()
        browseSnapshot = nil
        QueueNativeRefresh("hide")
        browseTooltip:Hide()
        SyncFinderSize()
    end)
    frame:SetShown(not settings.useStandardBrowse)
    if addon.Gamepad then
        local function CloseFinder() if not InCombatLockdown() then HideUIPanel(LFGParentFrame) end end
        local root = addon.Gamepad:RegisterRoot(frame, "Group Finder", 20, CloseFinder, browse.CategoryDropdown)
        frame.gamepadRoot = root
        root.isNavigationRoot = true
        root.nativePanel = true
        frame.groups.gamepadRoot.navigationRoot = root
        frame.players.gamepadRoot.navigationRoot = root
        local activityControl = browse.ActivityDropdown
        root.extra = { browse.CategoryDropdown, activityControl, browse.OptionsButton, browse.RefreshButton }
        for _, child in ipairs({ LFGParentFrame:GetChildren() }) do
            if child:IsObjectType("Button") then root.extra[#root.extra + 1] = child end
        end
        local eye, close = LFGParentFramePortrait, LFGParentFrameCloseButton
        if eye and close then
            -- These share the visible caption despite their different centers.
            addon.Gamepad:RegisterControl(eye, "Looking for Group")
            addon.Gamepad:RegisterControl(close, "Close Group Finder", { nativePanelClose = true })
            addon.Gamepad:SetNavigationRow(eye, "finder-caption", 1)
            addon.Gamepad:SetNavigationRow(close, "finder-caption", 2)
            addon.Gamepad:SetNavigationRoute(eye, "right", close)
            addon.Gamepad:SetNavigationRoute(close, "left", eye)
        end
        local create = addon.Gamepad:RegisterRoot(LFGListingFrame, "Create listing", 20, CloseFinder, nil,
            function() return not settings.useStandardBrowse end)
        create.extra = root.extra
        create.nativePanel = true
        create.managedInput = true
        create.initial = function() return addon.CreateListing and addon.CreateListing:GetInitialFocus() end
        create.navigationRows = function() return addon.CreateListing and addon.CreateListing:GetNavigationRows() or {} end
        addon.Gamepad:RegisterNativeForm(LFGListingFrame)
        local note = LFGListingFrame.ActivityView and LFGListingFrame.ActivityView.Comment
        if note and note.EditBox then addon.Gamepad:RegisterControl(note.EditBox, "Public note", { nativeText = true, insertText = true }) end
        if LFGParentFrame.ListingTab and LFGParentFrame.BrowsingTab and LFGParentFrame.WhoListingTab and LFGWhoListFrame then
            local whoPage = addon.Gamepad:RegisterRoot(LFGWhoListFrame, "Who", 20, nil, nil,
                function() return not settings.useStandardBrowse end)
            whoPage.managedInput, whoPage.nativePanel = true, true
            whoPage.extra = { eye, close }
            addon.Gamepad:RegisterNativeForm(LFGWhoListFrame)
            LFGWhoListFrame:HookScript("OnShow", function()
                addon.Gamepad:RegisterNativeForm(LFGWhoListFrame)
                addon.Gamepad:QueueRefresh()
            end)
            addon.Gamepad:RegisterSidebar(
                { LFGParentFrame.ListingTab, LFGParentFrame.BrowsingTab, LFGParentFrame.WhoListingTab },
                { { root = create, tab = LFGParentFrame.ListingTab },
                  { root = root, tab = LFGParentFrame.BrowsingTab },
                  { root = whoPage, tab = LFGParentFrame.WhoListingTab } })
            LFGWhoListFrame:HookScript("OnShow", function() addon.Gamepad:UpdateSidebar() end)
        end
        addon.Gamepad:RegisterControl(browse.CategoryDropdown, "Category")
        addon.Gamepad:RegisterControl(activityControl, "Activities")
        addon.Gamepad:RegisterControl(browse.OptionsButton, "Group Finder settings")
        addon.Gamepad:SetNavigationRow(browse.CategoryDropdown, "browse-search", 1)
        addon.Gamepad:SetNavigationRow(activityControl, "browse-search", 2)
        addon.Gamepad:SetNavigationRow(browse.RefreshButton, "browse-search", 4)
        addon.Gamepad:SetNavigationRow(delist, "browse-search", 5)
        addon.Gamepad:SetNavigationRow(browse.OptionsButton, "browse-search", 6)
    end
    SyncFinderSize()
end


-- The title handle owns only its mouse input; Blizzard keeps panel lifecycle.
do
    local handles = setmetatable({}, { __mode = "k" })
    function addon.AttachFinderDragging(finder)
        if not finder then return end
        if handles[finder] then return handles[finder] end
        local handle = CreateFrame("Frame", nil, finder)
        handles[finder] = handle
        handle:SetPoint("TOPLEFT", finder, "TOPLEFT", 76, -4)
        handle:SetPoint("TOPRIGHT", finder, "TOPRIGHT", -42, -4)
        handle:SetHeight(24)
        handle:SetFrameLevel((addon.Filters.Readable(finder:GetFrameLevel(), "number") or 1) + 15)
        handle:RegisterForDrag("LeftButton")
        handle:EnableMouse(false)
        local ready, moving, pendingStop
        local function Prepare()
            if ready or InCombatLockdown() or (finder.IsForbidden and finder:IsForbidden()) then return end
            finder:SetMovable(true)
            finder:SetClampedToScreen(true)
            ready = true
        end
        local function Stop()
            if not moving then return end
            if InCombatLockdown() then pendingStop = true; return end
            finder:StopMovingOrSizing()
            moving, pendingStop = false, false
        end
        handle:SetScript("OnDragStart", function(_, button)
            if (button and button ~= "LeftButton") or InCombatLockdown() then return end
            Prepare()
            if not ready or moving then return end
            if addon.Gamepad then addon.Gamepad:UseMouse() end
            finder:StartMoving()
            moving = true
        end)
        handle:SetScript("OnDragStop", Stop)
        handle:SetScript("OnHide", Stop)
        handle:RegisterEvent("PLAYER_REGEN_DISABLED")
        handle:RegisterEvent("PLAYER_REGEN_ENABLED")
        handle:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then
                handle:EnableMouse(false)
                Stop()
            else
                Prepare()
                if pendingStop then Stop() end
                handle:EnableMouse(ready == true)
            end
        end)
        if addon.Gamepad then addon.Gamepad:RegisterControl(handle, "Move Group Finder", { skip = true }) end
        Prepare()
        handle:EnableMouse(ready == true and not InCombatLockdown())
        return handle
    end
end

local tutorialTargets = {}
local function VisibleTutorialControl(preferred, fallback)
    if preferred and preferred:IsVisible() then return preferred end
    if fallback and fallback:IsVisible() then return fallback end
end
function addon.GetTutorialRowTargets()
    if not panel or not panel.IsVisible or not panel:IsVisible() then return {} end
    local panes = { panel.groups, panel.players }
    for index = 1, 2 do
        local pane = panes[index]
        if pane and pane.IsVisible and pane:IsVisible() and pane.GetTutorialTargets then
            local targets = pane:GetTutorialTargets()
            if targets.row and targets.row.frame and targets.row.frame.entry then return targets end
        end
    end
    return {}
end
function addon.GetTutorialContext()
    local finder = LFGParentFrame
    local nativeBrowse = LFGBrowseFrame
    local targets = tutorialTargets
    targets.listingTab = finder and VisibleTutorialControl(finder.ListingTab, finder.Tab1)
    targets.browseTab = finder and VisibleTutorialControl(finder.BrowsingTab, finder.Tab2)
    targets.whoTab = finder and VisibleTutorialControl(finder.WhoListingTab, finder.Tab3)
    targets.browseCategory = nativeBrowse and nativeBrowse.CategoryDropdown
    local activity = nativeBrowse and nativeBrowse.ActivityDropdown
    targets.activities = VisibleTutorialControl(activity)
    targets.refresh = VisibleTutorialControl(addon.BrowseLanguageRefreshButton, nativeBrowse and nativeBrowse.RefreshButton)
    targets.optionsSettings = addon.Options and addon.Options.GetTutorialFrame and addon.Options:GetTutorialFrame()
    if panel then
        targets.playstyle = panel.playstyleDropdown
        targets.classes = panel.tutorialFilterTray and panel.tutorialFilterTray.tutorialClasses
        local levels = panel.levelRange
        targets.levels = levels and { frame = levels, clicks = { levels.minLevel, levels.maxLevel } }
        local groupFilters = panel.groups and panel.groups.filterBar
        local playerFilters = panel.players and panel.players.filterBar
        targets.hasRoles = groupFilters and groupFilters.tutorialHas
        targets.needsRoles = groupFilters and groupFilters.tutorialNeeds
        targets.playerRole = playerFilters and playerFilters.tutorialRole
        targets.whispers = panel.whispersButton
        targets.whisperList = panel.whisperWindow
        targets.options = panel.tutorialOptionsButton
        panel.tutorialTargets = targets
    end
    local listingBack = addon.CreateListing and addon.CreateListing.GetTutorialBackButton
        and addon.CreateListing:GetTutorialBackButton()
    return { finder = finder, browse = nativeBrowse, listing = LFGListingFrame, listingBack = listingBack, panel = panel,
        options = targets.optionsSettings, rowTargets = addon.GetTutorialRowTargets(), targets = targets }
end

local function Attach()
    if panel or not LFGBrowseFrame or not LFGParentFrame or not LFGListingFrame then
        return
    end
    browse = LFGBrowseFrame
    for _, page in ipairs({ browse, LFGListingFrame, LFGWhoListFrame }) do
        page:SetTitle("LFG - How It Should Be")
    end
    if not addon.tutorialFinderObserved and type(addon.IsTutorialEnabled) == "function" and addon.IsTutorialEnabled() == true then
        addon.tutorialFinderObserved = true
        LFGParentFrame:HookScript("OnShow", function()
            if type(addon.IsTutorialEnabled) == "function" and addon.IsTutorialEnabled() == true
                and addon.Tutorial and type(addon.Tutorial.OnFinderShown) == "function" then addon.Tutorial:OnFinderShown() end
        end)
    end
    LFGEnhancedCharacterDB = LFGEnhancedCharacterDB or {}
    settings = LFGEnhancedCharacterDB
    settings.useStandardBrowse = nil
    settings.searchLanguageMode = nil
    settings.mergedResultsTrial = nil
    settings.kind = nil
    settings.classFilters = settings.classFilters or settings.groupClasses or {}
    settings.classes, settings.groupClasses = nil, nil
    settings.roles = settings.roles or {}
    settings.openings = settings.openings or {}
    settings.playerRoles = settings.playerRoles or {}
    if not AUTO_MATCH_ENABLED and settings.autoMatch == true then
        settings.roles, settings.openings, settings.playerRoles = {}, {}, {}
    end
    settings.autoMatch = AUTO_MATCH_ENABLED and settings.autoMatch == true
    settings.playstyles = filters.NormalizePlaystyles(settings.playstyles)
    InitializeSearchLanguages()
    for _, role in ipairs(roles) do
        local key = role.key
        if role.exclusive and settings.roles[key] == true and settings.openings[key] == true then
            settings.openings[key] = nil
        end
    end
    settings.listingSort = settings.listingSort or {}
    local listingSort = settings.listingSort
    local showLocation = FeatureEnabled("locationColumn")
    for _, kind in ipairs({ "group", "player" }) do
        local sort = listingSort[kind]
        if not sort or (kind == "group" and sort.column == activityColumn.key) or (not showLocation and sort.column == "distance") then
            listingSort[kind] = {}
        end
    end
    listingSort.whispers = listingSort.whispers or {}
    settings.activitySortDefaultSet = nil
    settings.sortColumn, settings.sortDescending = nil, nil

    local function ActivityMenuEnabled()
        return panel ~= nil and panel:IsShown() and not settings.useStandardBrowse
    end
    if addon.AttachActivityLevelLabels then
        addon.AttachActivityLevelLabels(browse.ActivityDropdown, ActivityMenuEnabled)
        addon.AttachActivityLevelLabels(browse.CategoryDropdown, ActivityMenuEnabled, "category")
    end
    BuildPanel()
    if addon.WhoList and LFGWhoListFrame then
        addon.WhoList:Attach(LFGWhoListFrame, GetClasses, MakeClassBar, MakeLevelRange, ShowFilterSelection, MakeColumnHeader)
    end
    if addon.AttachBrowseDropdownCaptions then addon.AttachBrowseDropdownCaptions(browse, ActivityMenuEnabled) end
    addon.AttachAutoSearch(browse, QueueSearchRefresh, function()
        return panel:IsVisible()
    end, SearchLanguageFilter)
    if addon.Gamepad and addon.BrowseLanguageRefreshButton then
        addon.Gamepad:RegisterControl(addon.BrowseLanguageRefreshButton, "Refresh listings")
        addon.Gamepad:SetNavigationRow(addon.BrowseLanguageRefreshButton, "browse-search", 4)
        -- The enhanced Refresh belongs to the Browse panel.
        local extra = panel.gamepadRoot.extra
        extra[#extra + 1] = addon.BrowseLanguageRefreshButton
    end
    local function AllLevelRanges()
        return GetCVarBool("disableSuggestedLevelActivityFilter")
    end
    local function ToggleLevelRanges()
        SetCVar("disableSuggestedLevelActivityFilter", not AllLevelRanges())
    end
    local function PickLevelRange(button, mouseButton)
        local description = button:GetElementDescription()
        PlaySound(description:GetSoundKit())
        description:Pick(MenuInputContext.MouseButton, mouseButton)
    end
    local function EnterLevelRange(button) button.highlight:Show() end
    local function LeaveLevelRange(button) button.highlight:Hide() end
    local function InitializeLevelRange(button)
        MenuVariants.CreateHighlight(button)
        button.OnEnter, button.OnLeave = EnterLevelRange, LeaveLevelRange
        button:SetScript("OnClick", PickLevelRange)
    end
    local function LevelRangeFactory(factory)
        -- Native checkbox/radio rows share Button. Keep this added control out
        -- of that pool, preserving the checkbox's native art/final initializer.
        factory("CheckButton", InitializeLevelRange)
    end
    Menu.ModifyMenu("MENU_LFG_BROWSE_ACTIVITY", function(owner, root)
        if owner ~= browse.ActivityDropdown or settings.useStandardBrowse then return end
        local category = filters.Readable(browse.CategoryDropdown:GetValue(), "number")
        if category == 114 then
            root:CreateDivider()
            local checkbox = addon.Locale.MenuText(root:CreateCheckbox(
                addon.Locale.Text("Hide groups with defeated bosses"),
                function() return settings.hideDefeatedRaidBosses == true end,
                function()
                    settings.hideDefeatedRaidBosses = settings.hideDefeatedRaidBosses ~= true or nil
                    panel.UpdateClearFilters()
                    Refresh("group")
                end))
            checkbox:SetSelectionIgnored()
            checkbox:SetResponse(MenuResponse.Refresh)
            return
        end
        if category ~= 2 then return end
        root:CreateDivider()
        local checkbox = addon.Locale.MenuText(root:CreateCheckbox(addon.Locale.Text("Show all level ranges"), AllLevelRanges, ToggleLevelRanges))
        checkbox:SetElementFactory(LevelRangeFactory)
        checkbox:SetSelectionIgnored()
        -- The native CVar event rebuilds the filters; close this old menu.
        checkbox:SetResponse(MenuResponse.CloseAll)
    end)
    -- Keep the shared menu tag; level ranges now live in the Activity dropdown.
    browse.OptionsButton:SetupMenu(function(owner, root)
        root:SetTag("MENU_LFG_LISTING_SETTINGS")
        if owner == browse.OptionsButton then
            if addon.Gamepad then root:CreateButton("Controller settings", function() addon.Gamepad:ShowSettings() end) end
        end
    end)
    if browse.SearchingSpinner then
        browse.SearchingSpinner:HookScript("OnShow", function() QueueNativeRefresh("spinner") end)
        -- Hiding the spinner updates status; search start/results already mark
        -- the native batch dirty. Do not turn a known-ID update into a full read.
        browse.SearchingSpinner:HookScript("OnHide", QueueRefresh)
    end
end

local function OpenLFGWindow()
    if InCombatLockdown() then
        print("LFG - How It Should Be: open LFG after combat ends.")
        return false
    end
    if type(LFGVanilla_ShowFrame) ~= "function" then
        if type(GroupFinderVanillaStyle_LoadUI) == "function" then
            pcall(GroupFinderVanillaStyle_LoadUI)
        elseif C_AddOns and type(C_AddOns.LoadAddOn) == "function" then
            pcall(C_AddOns.LoadAddOn, "Blizzard_GroupFinder_VanillaStyle")
        end
    end
    if type(LFGVanilla_ShowFrame) ~= "function" then
        print("LFG - How It Should Be: couldn't load Group Finder.")
        return false
    end
    LFGEnhancedCharacterDB = LFGEnhancedCharacterDB or {}
    LFGEnhancedCharacterDB.useStandardBrowse = false
    Attach()
    if not panel then
        print("LFG - How It Should Be: Group Finder is not available yet.")
        return false
    end
    LFGVanilla_ShowFrame(LFGPARENT_BROWSING_TAB_INDEX or 2)
    panel:Show()
    return true
end

BINDING_HEADER_LFGHOWITSHOULDBE = "LFG - How It Should Be"
BINDING_NAME_LFGHOWITSHOULDBE_TOGGLE = "Open LFG - How It Should Be"

function addon.ToggleGroupFinder()
    if InCombatLockdown() then return end
    if LFGParentFrame and LFGParentFrame:IsShown() then HideUIPanel(LFGParentFrame)
    else OpenLFGWindow() end
end

local function InitializeWindowBinding()
    if InCombatLockdown() then return end
    local bindingSet = GetCurrentBindingSet()
    local profile = bindingSet == 1 and "account" or bindingSet == 2 and UnitGUID("player")
    if not profile then return end
    local db = filters.Readable(LFGEnhancedAccountDB, "table")
    if not db then db = {}; LFGEnhancedAccountDB = db end
    local handled = filters.Readable(db.windowBindingDefaults, "table")
    if not handled then handled = {}; db.windowBindingDefaults = handled end
    local previous = handled[profile]
    if previous == 2 then return end
    -- Revision 2 permits native LFG, but preserves a previously handled unbind.
    if not GetBindingKey("LFGHOWITSHOULDBE_TOGGLE") then
        local action = GetBindingAction("I")
        if action == "TOGGLEGROUPFINDER" or (not previous and action == "") then
            if not SetBinding("I", "LFGHOWITSHOULDBE_TOGGLE") then return end
            SaveBindings(bindingSet)
        end
    end
    handled[profile] = 2
end

function addon.ReplayTutorial()
    if type(addon.IsTutorialEnabled) ~= "function" or addon.IsTutorialEnabled() ~= true then return false end
    if not addon.Tutorial or type(addon.Tutorial.Start) ~= "function" then return false end
    if InCombatLockdown() then
        print("LFG - How It Should Be: start the tutorial after combat ends.")
        return false
    end
    if not LFGParentFrame or not LFGParentFrame:IsVisible() then
        if not OpenLFGWindow() then return false end
    end
    if addon.Tutorial then return addon.Tutorial:Start(true) end
    return false
end

local tutorialOpenedOptions, tutorialRememberedEntry
local function CloseTutorialMenu()
    local manager = Menu and Menu.GetManager and Menu.GetManager()
    local menu = manager and manager.GetOpenMenu and manager:GetOpenMenu()
    local owner = menu and menu.GetOwnerRegion and menu:GetOwnerRegion()
    local options = addon.Options and addon.Options.GetTutorialFrame and addon.Options:GetTutorialFrame()
    for _ = 1, 30 do
        if not owner then return end
        if owner == LFGParentFrame or owner == panel or owner == options then
            if manager.CloseMenu then manager:CloseMenu(menu) end
            return
        end
        owner = owner.GetParent and owner:GetParent()
    end
end
local function TutorialRealListing(entry)
    if not entry then return nil end
    if entry.isWhisper then
        entry = entry.groupListing
        if not entry or entry.isGroup ~= true then return nil end
    end
    return not entry.isWhisper and entry or nil
end
function addon.CloseTutorialPanels(forNavigation)
    if type(addon.IsTutorialEnabled) ~= "function" or addon.IsTutorialEnabled() ~= true then return false end
    local frame = tutorialOpenedOptions
    tutorialOpenedOptions = nil
    -- Next/Back explicitly restore the step's UI, even if Options was opened
    -- manually. Ending the tour only cleans up a window the guide opened.
    if forNavigation and addon.Options and addon.Options.GetTutorialFrame then
        frame = addon.Options:GetTutorialFrame() or frame
    end
    if frame and frame.Hide then frame:Hide() end
    if not forNavigation then tutorialRememberedEntry = nil end
end

-- Called synchronously when starting or stepping through the tour. Open UI only:
-- never reuse a row click, which also asks the browser to retry its search.
function addon.PrepareTutorialStep(id, key)
    if type(addon.IsTutorialEnabled) ~= "function" or addon.IsTutorialEnabled() ~= true then return false end
    if InCombatLockdown() then return false, addon.Locale.Text("Continue the tutorial after combat ends.") end
    CloseTutorialMenu()
    local optionsStep = key == "optionsSettings" or key:match("^options%.")
    if not optionsStep then addon.CloseTutorialPanels(true) end
    if not LFGParentFrame or not panel then return false, addon.Locale.Text("Open Group Finder to continue.") end
    local detailsStep = key:match("^details%.")
    local whispersStep = key == "whispers" or key == "whisperList"
    local realEntry = TutorialRealListing(selectedListing)
    if realEntry then tutorialRememberedEntry = realEntry end
    -- Clear only the visible selection. Do this before hiding Whispers so its
    -- usual close handler cannot enter SelectListing or change any read state.
    if not detailsStep or (selectedListing and selectedListing.isWhisper) then
        if selectedListing or panel.details:IsShown() then UpdateDetails(nil, false) end
    end
    if not whispersStep and panel.whisperWindow:IsShown() then SetWhisperWindowShown(false) end
    local listingStep = key == "listingTab" or key:match("^listing%.")
    local page = listingStep and LFGListingFrame or LFGBrowseFrame
    if not page or not page:IsVisible() then
        if type(LFGVanilla_ShowFrame) ~= "function" then return false, addon.Locale.Text("Open the highlighted Group Finder tab to continue.") end
        -- Blizzard's public page-navigation route preserves its own tab state.
        -- Do not use SearchActiveEntry or simulated input for page navigation.
        LFGVanilla_ShowFrame(listingStep and (LFGPARENT_LISTING_TAB_INDEX or 1)
            or (LFGPARENT_BROWSING_TAB_INDEX or 2))
    end
    if listingStep then
        if (id == "listingBasics" or id == "listingCategory")
            and addon.CreateListing and addon.CreateListing.ResetTutorialCategory then
            addon.CreateListing:ResetTutorialCategory()
        end
        return true
    end
    if not panel:IsVisible() and key ~= "finder" and key ~= "browseTab" and key ~= "browseCategory"
        and key ~= "activities" and key ~= "refresh" and not optionsStep then
        return false, addon.Locale.Text("Open Browse to view the enhanced browser controls.")
    end
    local section = (key == "hasRoles" or key == "needsRoles" or key:match("^groups%.")) and panel.groups
        or (key == "playerRole" or key:match("^players%.")) and panel.players
    if section and section.ExpandForTutorial then section:ExpandForTutorial() end
    if id == "browseFilters" or id == "sortListings" then
        for _, pane in ipairs({ panel.groups, panel.players }) do
            if pane.ExpandForTutorial then pane:ExpandForTutorial() end
        end
    end
    if key:match("^row%.") then
        local panes = { panel.groups, panel.players }
        for index = 1, 2 do
            local pane = panes[index]
            if pane and pane.ExpandForTutorial then pane:ExpandForTutorial() end
        end
        -- Keep the row step closed; the following details step opens its panel.
        return true
    elseif detailsStep then
        if not FeatureEnabled("detailsPanel") then return false, addon.Locale.Text("Enable Group Details in Options to view this panel.") end
        if not panel.details:IsVisible() then
            local entry = TutorialRealListing(selectedListing) or tutorialRememberedEntry
            if not entry then
                local target = addon.GetTutorialRowTargets().row
                local row = target and target.frame
                entry = row and row.entry
            end
            if not entry then return false, addon.Locale.Text("No real listing is visible yet. Refresh when you want results, then select a group or player.") end
            UpdateDetails(entry, false)
            tutorialRememberedEntry = entry
        end
    elseif whispersStep then
        if not FeatureEnabled("whisperList") then return false, addon.Locale.Text("Enable Whispers in Options to view the conversation list.") end
        if not panel.whisperWindow:IsShown() then SetWhisperWindowShown(true) end
    elseif optionsStep then
        local before = addon.Options.GetTutorialFrame and addon.Options:GetTutorialFrame()
        local alreadyVisible = before and before:IsVisible()
        if addon.Options.ShowTutorialSection then addon.Options:ShowTutorialSection(id)
        else addon.Options:Show() end
        if not alreadyVisible and addon.Options.GetTutorialFrame then
            tutorialOpenedOptions = addon.Options:GetTutorialFrame()
        end
    end
    return true
end


local events = CreateFrame("Frame")
for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "LFG_LIST_SEARCH_RESULTS_RECEIVED",
    "LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULT_UPDATED", "LFG_LIST_UPDATE_SEARCH_RESULTS", "REPORT_PLAYER_RESULT",
    "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
    "LFG_LIST_AVAILABILITY_UPDATE", "LFG_LIST_ACTIVE_ENTRY_UPDATE", "GROUP_JOINED", "GROUP_LEFT",
    "ADDON_RESTRICTION_STATE_CHANGED",
    "LFG_LIST_ROLE_UPDATE", "PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM", "UNIT_CONNECTION",
    "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS", "LFG_LIST_ENTRY_EXPIRED_TIMEOUT",
}) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_WHISPER" then
        FlushBrowseCacheRefresh()
        local stored, qualified = whisperInbox:HandleWhisper(...)
        if stored then
            local changed = UpdateWhisperListings(nil, qualified)
            if qualified then
                local liveSettings = settings or LFGEnhancedCharacterDB
                local sort = liveSettings and liveSettings.listingSort and liveSettings.listingSort.whispers
                UseNewestWhisperSort(sort)
            end
            if (qualified or changed) and panel and (panel:IsVisible() or selectedListing and panel.details:IsVisible()) then
                local showingWhispers = panel:IsVisible() and panel.whisperWindow:IsShown()
                if showingWhispers then
                    ShowWhisperResults(qualified and "whispers" or nil)
                end
                local _, sender = ...
                RefreshContactConversation(whisperInbox:ConversationID(sender), showingWhispers)
            end
        end
        return
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
        FlushBrowseCacheRefresh()
        local stored, id, message, cleaned, changed, qualified, mark = whisperInbox:HandleOutgoingWhisper(...)
        if stored and panel then
            ShowListingContact(mark)
            local fromReplyBox = panel.details:ConfirmReply(id, message, cleaned)
            if qualified then
                local liveSettings = settings or LFGEnhancedCharacterDB
                local sort = liveSettings and liveSettings.listingSort and liveSettings.listingSort.whispers
                UseNewestWhisperSort(sort)
            end
            if (panel:IsVisible() or selectedListing and panel.details:IsVisible()) then
                local redrawWhispers = changed and panel:IsVisible() and panel.whisperWindow:IsShown()
                if redrawWhispers then
                    ShowWhisperResults()
                end
                RefreshContactConversation(id, redrawWhispers, fromReplyBox)
            end
        end
        return
    end
    local name = ...
    UpdateSelectionSession(event, name)
    if event == "PLAYER_LOGIN" or event == "LFG_LIST_AVAILABILITY_UPDATE" or event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
        whisperInbox:InvalidateActivityCatalog()
    end
    local listingChanged = event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" or event == "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS"
        or event == "LFG_LIST_ENTRY_EXPIRED_TIMEOUT" or (event == "GROUP_LEFT" and name == LE_PARTY_CATEGORY_HOME)
        or (event == "PLAYER_ENTERING_WORLD" and (name or select(2, ...)))
    if listingChanged then
        UpdateWhisperListingSession()
    end
    if panel and (listingChanged or event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LEADER_CHANGED") then
        UpdateDelistButton()
    end
    if event == "ADDON_RESTRICTION_STATE_CHANGED" then
        -- The event can arrive before Blizzard exposes the settled state.
        -- Disable immediately and read once after dispatch, coalescing bursts.
        if actionRestrictionQueued then return end
        actionRestrictionQueued = true
        InvalidateBrowseActionState()
        UpdateBrowseActionState()
        C_Timer.After(0, function()
            actionRestrictionQueued = false
            InvalidateBrowseActionState()
            local state = GetBrowseActionState()
            -- A real readability transition needs a fresh authoritative batch.
            if state.restricted ~= listingsRestricted then
                InvalidateNativeListings(nil, "restriction")
                if panel and panel:IsVisible() then QueueRefresh() else QueueBrowseCacheRefresh() end
            end
            UpdateBrowseActionState()
        end)
        return
    end
    local actionOnly = event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LEADER_CHANGED"
        or event == "GROUP_JOINED" or event == "GROUP_LEFT"
        or event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED"
    if actionOnly then
        if event == "GROUP_LEFT" and filters.Readable(name, "number") == LE_PARTY_CATEGORY_HOME
            and InvalidateOwnListings() then
            -- Membership affects cached hasSelf/roster data as well as buttons.
            -- Re-read only our former listing; peers retain their parsed records.
            if panel and panel:IsVisible() then QueueRefresh() else QueueBrowseCacheRefresh() end
        end
        InvalidateBrowseActionState()
        UpdateBrowseActionState()
        if event == "PLAYER_REGEN_ENABLED" and SyncFinderSize then SyncFinderSize() end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LOGIN" then
        InvalidateBrowseActionState()
        UpdateBrowseActionState()
    end
    local partyRolesChanged = event == "LFG_LIST_ROLE_UPDATE" or event == "PLAYER_ROLES_ASSIGNED"
        or event == "ROLE_CHANGED_INFORM" or event == "UNIT_CONNECTION"
    if partyRolesChanged then
        if settings and settings.autoMatch == true then QueueRefresh() end
        return
    end
    if event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
        local _, checked = whisperInbox:UpdateGroupStatus(name)
        local changedID = filters.Readable(name, "number")
        RefreshDetachedListing(changedID, checked)
        if browseSnapshot and changedID and not ChatRestricted() then
            for index, entry in ipairs(browseSnapshot.listings) do
                if entry.id == changedID then
                    -- Reuse only the header read during this same dispatch.
                    -- A false sentinel is a completed unavailable read too.
                    local info
                    if checked and checked[changedID] ~= nil then
                        info = checked[changedID]
                    else
                        info = filters.Readable(C_LFGList.GetSearchResultInfo(changedID), "table")
                    end
                    if filters.ObserveHiddenListing(info) and panel and panel.UpdateClearFilters then panel.UpdateClearFilters() end
                    if info and filters.Readable(info.isDelisted, "boolean") == true then
                        browseSnapshot.listings[index] = DelistedCopy(entry)
                    end
                    break
                end
            end
        end
    elseif event == "REPORT_PLAYER_RESULT" then
        browseSnapshot = nil
    end
    if event == "ADDON_LOADED" and name == addonName then
        addon.Locale.Initialize()
        if addon.Theme and not addon.Theme.IsInitialized() then addon.Theme:Initialize(addon.Options:GetTheme()) end
        whisperInbox:Initialize()
        if addon.RaidComp then addon.RaidComp:SyncFeature() end
        AttachUIIntegrations(event, name)
    elseif event == "PLAYER_LOGIN" or
        (event == "ADDON_LOADED" and name == "Blizzard_GroupFinder_VanillaStyle") then
        if event == "PLAYER_LOGIN" then
            InitializeWindowBinding()
            if panel and panel.raidButton and panel.raidButton.AttachToLFGForever then
                panel.raidButton.AttachToLFGForever()
            end
            -- Collectors scan at login, including buttons that start hidden.
            addon.Appearance:CreateMinimapButton(addon.ToggleGroupFinder, function() addon.Options:Toggle() end)
            SyncMinimapButton()
            local getMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
            local version = getMetadata(addonName, "Version")
            print(addon.Locale.Format("|cff80b380LFG - How It Should Be by Always_Fourth|r |cffffffffv%s. Check CurseForge for daily updates.|r", version))
        end
        Attach()
        AttachUIIntegrations(event, name)
    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        if panel and panel:IsVisible() then
            C_Timer.After(0, function()
                if panel:IsVisible() then
                    SyncFinderSize()
                    LayoutResults(panel.body)
                end
            end)
        end
    elseif event ~= "ADDON_LOADED" then
        -- Combat changes action availability, not the cached LFG listings.
        -- GetBrowseResults still reloads if chat-data restrictions change.
        if event ~= "PLAYER_REGEN_DISABLED" and event ~= "PLAYER_REGEN_ENABLED" then
            InvalidateNativeListings(event == "LFG_LIST_SEARCH_RESULT_UPDATED" and name or nil, event)
        end
        if event == "PLAYER_REGEN_ENABLED" and SyncFinderSize then
            SyncFinderSize()
        end
        if panel and panel:IsVisible() then
            QueueRefresh()
        elseif (event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" or event == "LFG_LIST_SEARCH_RESULT_UPDATED"
            or event == "LFG_LIST_UPDATE_SEARCH_RESULTS") and C_LFGList and C_LFGList.GetFilteredSearchResults then
            if event ~= "LFG_LIST_SEARCH_RESULT_UPDATED" then whisperInbox:UpdateGroupStatus() end
            QueueBrowseCacheRefresh()
        end
    end
end)


SLASH_LFGHOWITSHOULDBEOPEN1 = "/lfgh"
SlashCmdList.LFGHOWITSHOULDBEOPEN = OpenLFGWindow

