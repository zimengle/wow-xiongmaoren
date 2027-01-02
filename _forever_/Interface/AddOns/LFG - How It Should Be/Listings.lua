local addonName = ...
local addon = LFGEnhanced
local theme = addon.Theme and addon.Theme.colors

local HEADER_HEIGHT = 30
local FILTER_BAR_HEIGHT = 42
local STACKED_HEADER_HEIGHT = 54
local BROWSE_SORT_BUTTON_HEIGHT = 22
local BROWSE_ROW_HEIGHT_RESERVE = 18
local BROWSE_WHEEL_DISTANCE, BROWSE_WHEEL_SPEED = 64, 22
local SORT_BUTTON_HEIGHT = 26
local SORT_RIGHT_INSET = 6
local CLOSE_SIZE, CLOSE_RIGHT_INSET = 26, 2
local CLEAR_WIDTH, CLEAR_GAP = 62, 4
local ROW_LEFT_INSET = 8
local COMPACT_HEIGHT = 58
local MIN_WIDE_HEIGHT, MAX_WIDE_HEIGHT, PREFERRED_ROWS = 39, 46, 6
local BROWSE_TEXT_HEIGHT, BROWSE_ACTIVITY_HEIGHT, BROWSE_ROLE_ICON_SIZE = 18, 15, 22
local NOTE_LINE_SPACE, NOTE_LINE_HEIGHT = 18, 15
local WHISPER_ROW_HEIGHT, COMPACT_WHISPER_HEIGHT, WHISPER_WIDE_MINIMUM = 58, 78, 560
local ROLE_ICON_SIZE = 20
local SOLO_ROLE_SPACING = BROWSE_ROLE_ICON_SIZE + 2
local SOLO_ROLE_WIDTH = {
    original = 2 * 38 + BROWSE_ROLE_ICON_SIZE,
    compact = 2 * SOLO_ROLE_SPACING + BROWSE_ROLE_ICON_SIZE,
}
local SOLO_ROLE_ANCHORS = { "LEFT", "CENTER", "RIGHT" }
local CLASS_WIDTH = 88
local MAX_GROUP_ROLE_ICONS = 5
local LARGE_GROUP_ROLE_ICON_SIZE, LARGE_GROUP_ROLE_GAP, MAX_LARGE_GROUP_ROLE_ICONS = 16, 2, 10
local COLORBLIND_BROWSE_BADGE = { classSize = 28, roleSize = 20, gap = 2, height = 50 }
local COLORBLIND_DENSE_BADGE = { classSize = 24, roleSize = 17, gap = 2, height = 43 }
local SUMMARY_ROLE_SPACING = 36
local BROWSE_ROLE_WIDTH = MAX_GROUP_ROLE_ICONS * BROWSE_ROLE_ICON_SIZE + 12
local DELISTED_WIDTH = 60
local DELISTED_ALPHA, DELISTED_FADE_SECONDS = 0.15, 2
local CONTACT_WIDTH = 48
local CONTACT_BUTTON_SIZE = 19
local DELETE_BUTTON_WIDTH, DELETE_BUTTON_HEIGHT, DELETE_ICON_SIZE = 23, 20, 16
local BROWSE_ACTION_INSET = 8
local WHISPER_ACTION_GAP = 6
local WHISPER_CONTACT_WIDTH = BROWSE_ACTION_INSET + DELETE_BUTTON_WIDTH + WHISPER_ACTION_GAP + CONTACT_BUTTON_SIZE
local DELETE_WHISPER_TEXTURE = "Interface\\AddOns\\" .. addonName .. "\\DeleteWhisper.tga"
local NOTE_ICON_WIDTH, NOTE_ICON_HEIGHT, NOTE_ICON_GAP = 14, 12, 6
local BROWSE_CONTACT_WIDTH = CONTACT_BUTTON_SIZE + BROWSE_ACTION_INSET + 2
local CONTACT_ICON_SIZE, INVITE_ICON_SIZE, WHISPER_INVITE_ICON_SIZE = 16, 14, 12
local NAME_CLASS_ICON_SIZE, NAME_CLASS_ICON_GAP = COLORBLIND_BROWSE_BADGE.classSize, 4
local COLORBLIND_NAME_INSET = (NAME_CLASS_ICON_SIZE - BROWSE_TEXT_HEIGHT) / 2 + 1
local NEW_PLAYER_FRIENDLY_ICON_SIZE, NAME_ICON_GAP = 16, 4
local BROWSE_ACTION_GAP = 4
local SCROLL_WIDTH, SCROLL_GAP = 12, 2
local LIST_TOP_GAP, EMPTY_BODY_HEIGHT = 2, 36
local WIDE_MINIMUM = 362
local HEADING_FONT = "LFGEnhancedHeadingFont"
local LISTING_HEADING_FONT = "LFGEnhancedListingHeadingFont"
local LISTING_TOOLTIP_DELAY = 0.5
local UNKNOWN_ROW_PROXIMITY = { status = "unknown" }
local LOCATION_RETRY_SECONDS = 10

local function ColorblindMode()
    return addon.Appearance and addon.Appearance:IsColorblind() == true or false
end

local function CountVisibleRows(height, rowHeight)
    return math.max(0, math.floor((height + 0.01) / rowHeight))
end

local function PlaceLabel(label, x, y, width)
    label:SetPoint("TOPLEFT", x, y)
    label:SetWidth(math.max(1, width))
end

local function MakeCell(label, row, font)
    local cell = label(row, "", font)
    cell:SetJustifyH("LEFT")
    cell:SetWordWrap(false)
    cell:SetMaxLines(1)
    return cell
end

local function AddContactFeedback(button, icon, scale)
    return addon.Appearance:AddContactFeedback(button, icon, scale)
end

local function CanOpenListing(row)
    return row.entry and row.entry.name and row.entry.name ~= ""
        and (row.isWhisper or not row.entry.isDelisted)
end

local function CanHoverListing(row)
    return not row.isWhisper and row.entry and (row.entry.isDelisted == true or CanOpenListing(row))
end

local function MakeInvite(options, row, canShowTooltip)
    local action = options.onInvite
    local button = CreateFrame("Button", nil, row)
    button:SetSize(CONTACT_BUTTON_SIZE, CONTACT_BUTTON_SIZE)
    button:SetPoint("TOPRIGHT", -BROWSE_ACTION_INSET, -4)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", function()
        local entry = row.entry
        if entry then
            addon.Appearance:PlayClickSound()
            action(entry)
        end
    end)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER")
    local iconSize = options.classLabel and WHISPER_INVITE_ICON_SIZE or INVITE_ICON_SIZE
    icon:SetSize(iconSize, iconSize)
    icon:SetAtlas("common-button-list-plus", false)
    button.icon = icon
    if options.tooltip then
        button:SetMotionScriptsWhileDisabled(true)
        local function Title()
            local description = row.inviteDescription
            return addon.Locale.Text(description and (description.localeTitle or description.title) or "Invite")
        end
        local function Description()
            return addon.Locale.Text(row.inviteDescription and row.inviteDescription.text
                or "Invite this player to your group. Also sends your recruitment whisper when enabled in Options.")
        end
        button.hideTooltip, button.refreshTooltip = options.tooltip(button, Title, Description, nil, canShowTooltip)
    end
    AddContactFeedback(button, icon, CONTACT_BUTTON_SIZE / 23)
    return button
end

-- Shared with the details chat's group-message button; no message preparation
-- or native data reads are needed just to show this help text.
local REQUEST_TOOLTIP = { title = "Request to join", text = "Send your custom invite whisper to this group." }
addon.RequestWhisperTooltip = REQUEST_TOOLTIP
local REQUEST_DISPLAY = {
    available = { tooltip = REQUEST_TOOLTIP.text },
    grouped = { disabled = true, tooltip = "Unavailable when in a group." },
    unavailable = { disabled = true, tooltip = "This listing is unavailable for an invite whisper." },
}

local function MakeRequestButton(options, row, canShowTooltip)
    local button = CreateFrame("Button", nil, row)
    button:SetSize(CONTACT_BUTTON_SIZE, CONTACT_BUTTON_SIZE)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", function(self)
        if row.entry then
            addon.Appearance:PlayClickSound()
            options.onRequest(row.entry, self)
        end
    end)
    local icon = addon.Appearance:CreateJoinRequestIcon(button, CONTACT_ICON_SIZE)
    button.icon = icon

    if options.tooltip then
        button:SetMotionScriptsWhileDisabled(true)
        local function DescribeRequest()
            local display = REQUEST_DISPLAY[row.requestState]
            return display and addon.Locale.Text(display.tooltip)
        end
        local function Title() return addon.Locale.Text(REQUEST_TOOLTIP.title) end
        local hideTooltip, refreshTooltip = options.tooltip(button, Title, DescribeRequest, nil, canShowTooltip)
        button.hideTooltip, button.refreshTooltip = hideTooltip, refreshTooltip
        button:HookScript("OnHide", hideTooltip)
        button:HookScript("OnClick", hideTooltip)
    end
    AddContactFeedback(button, icon, CONTACT_BUTTON_SIZE / 23)
    button:Hide()
    return button
end

local function MakeDeleteWhisper(options, row)
    local button = CreateFrame("Button", nil, row)
    button:SetSize(DELETE_BUTTON_WIDTH, DELETE_BUTTON_HEIGHT)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", function()
        if row.entry then
            addon.Appearance:PlayClickSound()
            options.onDelete(row.entry)
        end
    end)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(DELETE_ICON_SIZE, DELETE_ICON_SIZE)
    icon:SetPoint("CENTER")
    icon:SetTexture(DELETE_WHISPER_TEXTURE, "CLAMP", "CLAMP", "TRILINEAR")
    icon:SetSnapToPixelGrid(false)
    icon:SetTexelSnappingBias(0)
    button.icon = icon
    if options.tooltip then
        options.tooltip(button, addon.Locale.Text("Delete whisper"), addon.Locale.Text("Remove this conversation and its saved messages."))
    end
    AddContactFeedback(button, icon)
    return button
end

local function ListingTooltipTarget(entry)
    local Readable = addon.Filters.Readable
    entry = Readable(entry, "table")
    if not entry then return end
    local lane = Readable(entry.isGroup, "boolean")
    if lane == nil then return end
    local leader = Readable(entry.leader, "table")
    local name = Readable(entry.name, "string") or leader and Readable(leader.name, "string")
    name = name and name:match("^%s*(.-)%s*$"):gsub("%s+", " "):lower()
    local guid = Readable(entry.partyGUID, "string")
    local id = Readable(entry.id, "number")
    return { lane = lane, guid = guid ~= "" and guid or nil, name = name ~= "" and name or nil, id = id }
end

local function SameListingTooltipTarget(first, second)
    if not first or not second or first.lane ~= second.lane then return false end
    if first.guid and second.guid then return first.guid == second.guid end
    if first.name and second.name then return first.name == second.name end
    return first.id ~= nil and first.id == second.id
end

local function ListingMouseTargets(row)
    local Readable = addon.Filters.Readable
    local function Number(value)
        value = Readable(value, "number")
        if value and value == value and value > -math.huge and value < math.huge then return value end
    end
    if not row:IsVisible() or not row.IsMouseOver or Readable(row:IsMouseOver(), "boolean") ~= true
        or not GetMouseFoci or not GetCursorPosition then return false end
    local cursorOK, x, y = pcall(GetCursorPosition)
    x, y = Number(x), Number(y)
    if not cursorOK or not x or not y then return false end
    local frame = row
    for _ = 1, 30 do
        if not frame then break end
        local clips = frame == row or frame == UIParent
            or frame.DoesClipChildren and Readable(frame:DoesClipChildren(), "boolean") == true
            or frame.IsObjectType and Readable(frame:IsObjectType("ScrollFrame"), "boolean") == true
        if clips then
            local left, right = Number(frame:GetLeft()), Number(frame:GetRight())
            local top, bottom = Number(frame:GetTop()), Number(frame:GetBottom())
            local scale = Number(frame:GetEffectiveScale())
            if not left or not right or not top or not bottom or not scale or scale <= 0
                or not (x > left * scale and x < right * scale and y > bottom * scale and y < top * scale) then
                return false
            end
        end
        if frame == UIParent then break end
        frame = frame.GetParent and frame:GetParent()
    end
    local fociOK, values = pcall(GetMouseFoci)
    local foci = fociOK and Readable(values, "table")
    if not foci then return false end
    local found = false
    for _, value in ipairs(foci or {}) do
        local focus = Readable(value)
        if not focus then return false end
        if focus == row then
            found = true
        else
            -- Child controls keep their own help; unrelated overlays also win.
            local ancestor, related = row, false
            for _ = 1, 30 do
                ancestor = ancestor.GetParent and ancestor:GetParent()
                if not ancestor then break end
                if ancestor == focus then related = true; break end
            end
            if not related and row.entry and row.entry.isDelisted == true then
                ancestor = focus
                for _ = 1, 30 do
                    ancestor = ancestor.GetParent and ancestor:GetParent()
                    if not ancestor then break end
                    if ancestor == row then related, found = true, true; break end
                end
            end
            if not related then return false end
        end
    end
    return found
end

local function HideListingTooltip(options, row, includeChildren)
    row.listingTooltipVersion = (row.listingTooltipVersion or 0) + 1
    if row.listingTooltipTimer then row.listingTooltipTimer:Cancel(); row.listingTooltipTimer = nil end
    row.listingTooltipNeedsHover, row.listingTooltipNeedsRefresh = nil, nil
    if options.hideListingTooltip then options.hideListingTooltip(row) end
    if includeChildren then
        if row.invite and row.invite.hideTooltip then row.invite.hideTooltip(row.invite) end
        if row.request and row.request.hideTooltip then row.request.hideTooltip(row.request) end
        if row.newPlayerFriendlyIcon then addon.Appearance:HideNewPlayerFriendlyTooltip(row.newPlayerFriendlyIcon) end
    end
end

local function ScheduleListingTooltip(options, row)
    local canHover = options.showListingTooltip and CanHoverListing(row) and ListingMouseTargets(row)
    local inactive = row.entry and row.entry.isDelisted == true
    if canHover and inactive then
        if row.listingTooltipTimer then return end
        if options.refreshListingTooltip and options.refreshListingTooltip(row, row.entry) then return end
    end
    HideListingTooltip(options, row)
    local target = row.listingTooltipTarget
    if not canHover
        or not C_Timer or not C_Timer.NewTimer then return end
    local version = row.listingTooltipVersion
    row.listingTooltipTimer = C_Timer.NewTimer(LISTING_TOOLTIP_DELAY, function()
        if version ~= row.listingTooltipVersion then return end
        row.listingTooltipTimer = nil
        if CanHoverListing(row) and (row.entry.isDelisted == true) == inactive
            and SameListingTooltipTarget(target, row.listingTooltipTarget) and ListingMouseTargets(row) then
            options.showListingTooltip(row, row.entry)
        end
    end)
end

local function MakeListingRow(options, body)
    local row = CreateFrame("Button", nil, body)
    local function CanShowTooltip() return CanOpenListing(row) end
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    function row:OpenContextMenu()
        if CanOpenListing(self) and options.onContextMenu then
            return options.onContextMenu(self, self.entry) == true
        end
        return false
    end
    function row:ActivateListing()
        if options.onListingAction and self:IsVisible() and CanOpenListing(self) then
            return options.onListingAction(self, self.entry)
        end
    end
    local function SelectRow(_, button)
        if button == "RightButton" then
            row:OpenContextMenu()
        elseif button == "LeftButton" and options.onListingAction and IsShiftKeyDown()
            and not IsControlKeyDown() and not IsAltKeyDown() then
            row:ActivateListing()
        elseif button == "LeftButton" and options.onHideListing and addon.Options:IsHideListingClick(button) then
            options.onHideListing(row, row.entry)
        elseif CanOpenListing(row) then
            options.onSelect(row.entry)
        end
    end
    row:SetScript("OnClick", SelectRow)
    row:Hide()

    local fill = row:CreateTexture(nil, "BACKGROUND")
    local function PlayRowClick(_, button)
        -- The native menu plays its own sound for right-clicks.
        if button == "LeftButton" and CanOpenListing(row) then addon.Appearance:PlayClickSound() end
    end
    row:SetScript("PreClick", PlayRowClick)
    fill:SetAllPoints()
    local isWhisper = options.classLabel ~= nil
    local leftInset = options.leftInset
    local rowLeft = leftInset and 1 - leftInset or 0
    local rowRight = leftInset and SCROLL_WIDTH - 1 or 0
    if isWhisper then
        fill:ClearAllPoints()
        fill:SetPoint("TOPLEFT", rowLeft, -2)
        fill:SetPoint("BOTTOMRIGHT", rowRight, 2)
        if theme and theme.rowTint then fill:SetColorTexture(theme.rowTint[1], theme.rowTint[2], theme.rowTint[3], 0.036)
        else fill:SetColorTexture(0.94, 0.87, 0.75, 0.036) end
    elseif theme and theme.classic then
        -- Only striped rows need row.fill during recycling.
        fill:ClearAllPoints()
        fill:SetPoint("TOPLEFT", 3, -2)
        fill:SetPoint("BOTTOMRIGHT", -3, 0)
        fill:SetAtlas("groupfinder-highlightbar", false)
    else
        row.fill = fill
    end
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(fill)
    if theme and theme.classic then
        hover:SetAtlas("groupfinder-highlightbar-blue", false)
        hover:SetBlendMode("ADD")
    elseif theme and theme.hover then hover:SetColorTexture(unpack(theme.hover))
    else hover:SetColorTexture(1, 0.79, 0.51, isWhisper and 0.09 or 0.23) end
    if isWhisper then
        row.hover = hover
        row.selection = CreateFrame("Frame", nil, row, "BackdropTemplate")
        row.selection:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        if theme and theme.selection then row.selection:SetBackdropBorderColor(unpack(theme.selection))
        else row.selection:SetBackdropBorderColor(0.85, 0.65, 0.36, 0.96) end
        row.selection:SetPoint("TOPLEFT", fill, "TOPLEFT")
        row.selection:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", rowRight, 2)
    else
        row.selection = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        if theme and theme.classic then
            row.selection:SetAtlas("groupfinder-highlightbar-yellow", false)
            row.selection:SetBlendMode("ADD")
        elseif theme and theme.selection then row.selection:SetColorTexture(unpack(theme.selection))
        else row.selection:SetColorTexture(0.83, 0.57, 0.30, 0.38) end
        row.marker = row:CreateTexture(nil, "ARTWORK")
        row.marker:SetPoint("TOPLEFT")
        row.marker:SetPoint("BOTTOMLEFT")
        row.marker:SetWidth(2)
        if theme and theme.heading then row.marker:SetColorTexture(unpack(theme.heading))
        else row.marker:SetColorTexture(0.97, 0.73, 0.38, 1) end
        row.marker:Hide()
        row.selection:SetAllPoints(fill)
    end
    row.selection:Hide()
    local rule = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    rule:SetPoint("BOTTOMLEFT", rowLeft, 0)
    rule:SetPoint("BOTTOMRIGHT", rowRight, 0)
    if leftInset then
        row.separator, row.separatorRight = rule, rowRight
    end
    rule:SetHeight(1)
    if theme and theme.rowRule then rule:SetColorTexture(unpack(theme.rowRule))
    else rule:SetColorTexture(0.91, 0.77, 0.50, isWhisper and 0.26 or 0.10) end

    row.name = MakeCell(options.label, row, options.rowFont or HEADING_FONT)
    row.newPlayerFriendlyIcon = addon.Appearance:CreateNewPlayerFriendlyIcon(row, NEW_PLAYER_FRIENDLY_ICON_SIZE,
        function() SelectRow(row, "LeftButton") end, function() row:OpenContextMenu() end, CanShowTooltip)
    row.newPlayerFriendlyIcon:SetScript("PreClick", PlayRowClick)
    if not isWhisper then
        row.nameClassIcon = row:CreateTexture(nil, "ARTWORK")
        row.nameClassIcon:SetSize(NAME_CLASS_ICON_SIZE, NAME_CLASS_ICON_SIZE)
        row.nameClassIcon:SetPoint("LEFT", row.name, "RIGHT", NAME_CLASS_ICON_GAP, 0)
        row.nameClassIcon:Hide()
        row.noteIcon = CreateFrame("Button", nil, row)
        row.noteIcon:SetSize(NOTE_ICON_WIDTH, NOTE_ICON_HEIGHT)
        row.noteIcon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.noteIcon:SetScript("PreClick", PlayRowClick)
        row.noteIcon:SetScript("OnClick", SelectRow)
        local noteTexture = row.noteIcon:CreateTexture(nil, "ARTWORK")
        noteTexture:SetAllPoints()
        noteTexture:SetTexture("Interface\\FriendsFrame\\UI-FriendsFrame-Note")
        noteTexture:SetVertexColor(unpack(theme and theme.accent or { 1, 0.82, 0 }))
        row.noteIcon.icon = noteTexture
        if options.tooltip and addon.Gamepad then addon.Gamepad:RegisterControl(row.noteIcon, "Note") end
        row.noteIcon:Hide()
        row.noteLine = MakeCell(options.label, row, options.activityFont)
        row.noteLine:SetHeight(NOTE_LINE_HEIGHT)
        row.noteLine:SetTextColor(unpack(theme and theme.accent or { 0.94, 0.83, 0.53 }))
        row.noteLine:Hide()

    end
    row.level = MakeCell(options.label, row, options.rowFont)
    row.activity = MakeCell(options.label, row, options.activityFont)
    if options.rowFont then
        row.name:SetHeight(BROWSE_TEXT_HEIGHT)
        row.level:SetHeight(BROWSE_TEXT_HEIGHT)
        row.activity:SetHeight(BROWSE_ACTIVITY_HEIGHT)
    end
    if isWhisper then
        if theme and theme.muted then
            row.level:SetTextColor(unpack(theme.muted))
            row.activity:SetTextColor(unpack(theme.muted))
        else
            row.level:SetTextColor(0.75, 0.70, 0.63)
            row.activity:SetTextColor(0.75, 0.70, 0.63)
        end
        local r, g, b = 1, 0.74, 0.28
        if theme and theme.accent then r, g, b = unpack(theme.accent) end
        local transparentGold = CreateColor(r, g, b, 0)
        row.unreadGradient = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.unreadGradient:SetPoint("TOPLEFT", fill, "TOPLEFT")
        row.unreadGradient:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT")
        row.unreadGradient:SetWidth(84)
        row.unreadGradient:SetColorTexture(1, 1, 1, 1)
        row.unreadGradient:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.15), transparentGold)
        row.unreadGradient:Hide()

        row.unreadGlow = row:CreateTexture(nil, "BACKGROUND", nil, 2)
        row.unreadGlow:SetPoint("TOPLEFT", fill, "TOPLEFT", 2, 0)
        row.unreadGlow:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 2, 0)
        row.unreadGlow:SetWidth(16)
        row.unreadGlow:SetColorTexture(1, 1, 1, 1)
        row.unreadGlow:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.50), transparentGold)
        row.unreadGlow:Hide()

        row.unreadBar = row:CreateTexture(nil, "ARTWORK")
        row.unreadBar:SetPoint("TOPLEFT", row.unreadGlow, "TOPLEFT")
        row.unreadBar:SetPoint("BOTTOMLEFT", row.unreadGlow, "BOTTOMLEFT")
        row.unreadBar:SetWidth(3)
        row.unreadBar:SetColorTexture(unpack(theme and theme.accent or { 1, 0.87, 0.46, 1 }))
        row.unreadBar:Hide()
        row.class = MakeCell(options.label, row)
        row.delisted = MakeCell(options.label, row)
        row.delisted:SetText(addon.Locale.Text("Delisted"))
        row.delisted:SetTextColor(unpack(theme and theme.negative or { 1, 0.36, 0.29 }))
        row.message = MakeCell(options.label, row)
    else
        if theme and theme.text then row.level:SetTextColor(unpack(theme.text))
        else row.level:SetTextColor(0.9, 0.84, 0.73) end
        if theme and theme.muted then row.activity:SetTextColor(unpack(theme.muted))
        else row.activity:SetTextColor(0.80, 0.76, 0.69) end
    end
    row.roleBar = CreateFrame("Frame", nil, row)
    local roleIconSize = isWhisper and ROLE_ICON_SIZE or BROWSE_ROLE_ICON_SIZE
    row.roleIconSize, row.isWhisper = roleIconSize, isWhisper
    row.roleBar:SetSize(options.groupRoles and MAX_GROUP_ROLE_ICONS * roleIconSize + 12 or SOLO_ROLE_WIDTH.original, roleIconSize + 1)
    row.roles = {}
    local classRoleLayout = not isWhisper and COLORBLIND_BROWSE_BADGE or nil
    if options.groupRoles then
        for index = 1, MAX_GROUP_ROLE_ICONS do
            local badge = addon.CreateRoleBadge(row.roleBar, roleIconSize, classRoleLayout)
            badge:SetPoint("LEFT", (index - 1) * roleIconSize, 0)
            row.roles[index] = badge
        end
        row.moreRoles = options.label(row.roleBar, "…", options.rowFont)
        row.moreRoles:SetPoint("LEFT", MAX_GROUP_ROLE_ICONS * roleIconSize - 1, 0)
    else
        -- A role keeps the same slot even when the other two roles are absent.
        for index, role in ipairs(options.roles) do
            local badge = addon.CreateRoleBadge(row.roleBar, roleIconSize)
            local anchor = SOLO_ROLE_ANCHORS[index]
            badge:SetPoint(anchor, row.roleBar, anchor, 0, 0)
            row.roles[role.key] = badge
        end
    end
    if options.onInvite then row.invite = MakeInvite(options, row, CanShowTooltip) end
    if options.onRequest then row.request = MakeRequestButton(options, row, CanShowTooltip) end
    if options.onDelete then
        row.deleteWhisper = MakeDeleteWhisper(options, row)
    end
    if not isWhisper and options.showListingTooltip and options.hideListingTooltip then
        row:HookScript("OnEnter", function() ScheduleListingTooltip(options, row) end)
        local function Hide() HideListingTooltip(options, row) end
        row:HookScript("OnLeave", Hide)
        row:HookScript("OnHide", Hide)
        row:HookScript("OnClick", Hide)
        for _, control in pairs({ row.invite, row.request, row.noteIcon, row.newPlayerFriendlyIcon }) do
            control:HookScript("OnEnter", function()
                if row.entry and row.entry.isDelisted == true then ScheduleListingTooltip(options, row) else Hide() end
            end)
            control:HookScript("OnLeave", function() ScheduleListingTooltip(options, row) end)
        end
    end
    return row
end

local function UpdateRoleLayout(row)
    local largeGroup = not row.isWhisper and row.moreRoles ~= nil
        and (row.groupRoleCount or 0) > MAX_GROUP_ROLE_ICONS
    local summary = row.groupRoleSummary == true
    local stride = largeGroup and LARGE_GROUP_ROLE_ICON_SIZE + LARGE_GROUP_ROLE_GAP or row.roleIconSize
    local colorblind = not row.isWhisper and ColorblindMode()
    local stacked = colorblind and row.moreRoles ~= nil and not summary
    local accessible = stacked and (largeGroup and COLORBLIND_DENSE_BADGE or COLORBLIND_BROWSE_BADGE)
    if accessible then stride = accessible.classSize + accessible.gap end
    local verticalStride = accessible and accessible.height + accessible.gap or stride
    row.classPortraitSize = largeGroup and LARGE_GROUP_ROLE_ICON_SIZE or row.roleIconSize
    if largeGroup and not summary and not row.largeRoles then
        row.largeRoles = {}
        for index = 1, MAX_LARGE_GROUP_ROLE_ICONS do
            local badge = addon.CreateRoleBadge(row.roleBar, LARGE_GROUP_ROLE_ICON_SIZE, COLORBLIND_DENSE_BADGE)
            badge:Hide()
            row.largeRoles[index] = badge
        end
    end
    if largeGroup and not summary and row.largeRoleVerticalStride ~= verticalStride then
        for index, badge in ipairs(row.largeRoles) do
            badge:SetPoint("LEFT", ((index - 1) % MAX_GROUP_ROLE_ICONS) * stride,
                index <= MAX_GROUP_ROLE_ICONS and verticalStride / 2 or -verticalStride / 2)
        end
        row.largeRoleVerticalStride = verticalStride
    end
    if row.roleSummaryMode ~= summary then
        for _, badge in ipairs(row.roles or {}) do badge:Hide() end
        for _, badge in ipairs(row.largeRoles or {}) do badge:Hide() end
        for _, badge in ipairs(row.summaryRoles or {}) do badge:SetShown(summary) end
        row.roleSummaryMode = summary
    end
    if row.largeGroupRoles ~= largeGroup and row.moreRoles then
        for _, badge in ipairs(largeGroup and row.roles or row.largeRoles or {}) do badge:Hide() end
    end
    row.largeGroupRoles = largeGroup
    local barHeight = summary and BROWSE_ROLE_ICON_SIZE + 15
        or largeGroup and (accessible and accessible.height + verticalStride or LARGE_GROUP_ROLE_ICON_SIZE * 2 + LARGE_GROUP_ROLE_GAP)
        or accessible and accessible.height
        or row.roleIconSize + 1
    if row.roleBarHeight ~= barHeight then
        row.roleBar:SetHeight(barHeight)
        row.roleBarHeight = barHeight
    end
    local slots = row.roleSlots or MAX_GROUP_ROLE_ICONS
    if row.groupRoleCenter and not summary then
        slots = math.min(MAX_GROUP_ROLE_ICONS, math.max(1, row.visibleGroupRoles or 1))
    end
    if row.roleLayoutX then
        local y = (largeGroup or row.roleLayoutWide or stacked)
            and (barHeight - (row.contentHeight or row:GetHeight())) / 2 or -30
        local x = row.roleLayoutX
        if row.groupRoleCenter then
            -- Only the occupied first-line icons determine the center. A second line starts below the first.
            local iconSize = largeGroup and LARGE_GROUP_ROLE_ICON_SIZE or row.roleIconSize
            local halfWidth = summary and (4 + SUMMARY_ROLE_SPACING + BROWSE_ROLE_ICON_SIZE / 2)
                or ((slots - 1) * stride + iconSize) / 2
            x = row.groupRoleCenter - halfWidth
        end
        if row.roleBarX ~= x or row.roleBarY ~= y then
            row.roleBar:SetPoint("TOPLEFT", x, y)
            row.roleBarX, row.roleBarY = x, y
        end
    end
    if row.moreRoles then
        row.activeGroupRoles = summary and row.summaryRoles or largeGroup and row.largeRoles or row.roles
        row.groupRoleLimit = summary and #row.summaryRoles or largeGroup and MAX_LARGE_GROUP_ROLE_ICONS or row.roleSlots or MAX_GROUP_ROLE_ICONS
        if row.roleLayoutStride == stride and row.roleLayoutSlots == slots
            and row.roleLayoutVerticalStride == verticalStride then return end
        local width = largeGroup and slots * stride - LARGE_GROUP_ROLE_GAP or slots * stride
        if not largeGroup then
            for index, badge in ipairs(row.roles) do badge:SetPoint("LEFT", (index - 1) * stride, 0) end
        end
        row.roleBar:SetWidth(width + 12)
        row.moreRoles:SetPoint("LEFT", width + (largeGroup and 1 or -1), largeGroup and -verticalStride / 2 or 0)
        row.roleLayoutStride, row.roleLayoutSlots = stride, slots
        row.roleLayoutVerticalStride = verticalStride
    end
    return colorblind
end

local function UpdateNameIcons(row, entry)
    local appearance = addon.Appearance
    local class = entry and (entry.leader and entry.leader.class or entry.class)
    local classShown = row.nameClassIcon ~= nil and entry ~= nil and appearance and appearance:IsColorblind()
        and appearance:SetClassIcon(row.nameClassIcon, class) or false
    if row.nameClassIcon then row.nameClassIcon:SetShown(classShown) end
    local friendlyShown = appearance and appearance:IsNewPlayerFriendly(entry) == true or false
    row.newPlayerFriendlyIcon:SetShown(friendlyShown)
    row.newPlayerFriendlyIcon:ClearAllPoints()
    local nameEnd = row.contactLabel and row.check or row.name
    row.newPlayerFriendlyIcon:SetPoint("LEFT", classShown and row.nameClassIcon or nameEnd, "RIGHT", NAME_ICON_GAP, 0)
    local available = row.nameAvailableWidth
    if available then
        if row.delisted and entry and entry.isDelisted == true then
            available = available - DELISTED_WIDTH - 4
        end
        local reserved = (row.contactLabel and CONTACT_BUTTON_SIZE + NAME_ICON_GAP or 0)
            + (classShown and NAME_CLASS_ICON_SIZE + NAME_CLASS_ICON_GAP or 0)
            + (friendlyShown and NEW_PLAYER_FRIENDLY_ICON_SIZE + NAME_ICON_GAP or 0)
        local width = available
        if reserved > 0 then
            width = math.min(math.ceil(row.name:GetUnboundedStringWidth()), available - reserved)
        end
        row.name:SetWidth(math.max(1, width))
    end
end

local function LayoutListingRow(row, index, height, columns, whisperLayout, top, baseHeight)
    local levelX, activityX, rolesX = columns.levelX, columns.activityX, columns.rolesX
    local memberCountTextWidth, wide = columns.memberCountTextWidth, columns.wide
    local y = top and -top or -(index - 1) * height
    local informationHeight = baseHeight or height
    if row.layoutY ~= y then
        row:SetPoint("TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", 0, y)
        row.layoutY = y
    end
    if not whisperLayout and row.layoutHeight == height and row.contentHeight == informationHeight
        and row.layoutLevelX == levelX and row.layoutActivityX == activityX and row.layoutRolesX == rolesX
        and row.layoutLocationX == columns.locationX
        and row.layoutMemberCountTextWidth == memberCountTextWidth
        and row.layoutWide == wide and row.layoutColorblind == columns.colorblind
        and row.layoutHasNote == (row.noteText ~= nil) then return end
    row.layoutHeight, row.contentHeight = height, informationHeight
    row.layoutLevelX, row.layoutActivityX, row.layoutRolesX = levelX, activityX, rolesX
    if not row.moreRoles and not whisperLayout and (row.layoutLocationX == nil) ~= (columns.locationX == nil) then
        row.roleBar:SetWidth(columns.locationX and SOLO_ROLE_WIDTH.compact or SOLO_ROLE_WIDTH.original)
    end
    row.layoutLocationX = columns.locationX
    row.layoutMemberCountTextWidth = memberCountTextWidth
    row.layoutWide, row.layoutColorblind = wide, columns.colorblind
    row.layoutHasNote = row.noteText ~= nil
    row:SetHeight(height)
    local firstLineY = wide and -8 or -6
    local activityY = wide and firstLineY or -29
    local actionInset = (23 - CONTACT_BUTTON_SIZE) / 2
    local actionY = (wide and -4 or -2) - actionInset
    if not whisperLayout then
        firstLineY = wide and (BROWSE_TEXT_HEIGHT + BROWSE_ACTIVITY_HEIGHT - informationHeight) / 2 or -7
        activityY = wide and firstLineY - BROWSE_TEXT_HEIGHT or -32
        if wide and columns.colorblind then activityY = activityY - COLORBLIND_NAME_INSET end
        actionY = wide and (CONTACT_BUTTON_SIZE - informationHeight) / 2 or -5 - actionInset
    end
    local nameRight = levelX - 4
    if columns.locationX then
        if not row.locationDot then
            row.locationDot = row:CreateTexture(nil, "ARTWORK")
            row.locationDot:SetSnapToPixelGrid(false)
            row.locationDot:SetTexelSnappingBias(0)
            row.locationDot:Hide()
        end
        if wide then
            row.locationDot:SetPoint("CENTER", row, "TOPLEFT", columns.locationX, -informationHeight / 2)
        else
            row.locationDot:SetPoint("CENTER", row.roleBar, "LEFT", columns.locationX - rolesX, 0)
        end
    elseif row.locationDot then
        row.locationDot:Hide()
        if row.locationDot.distanceLabel then row.locationDot.distanceLabel:Hide() end
        row.locationRetryAt = nil
    end
    local nameWidth = nameRight - ROW_LEFT_INSET
    PlaceLabel(row.name, ROW_LEFT_INSET, firstLineY, nameWidth)
    row.nameAvailableWidth = nameWidth
    UpdateNameIcons(row, row.entry)
    if whisperLayout then
        PlaceLabel(row.level, levelX, firstLineY, 24)
    else
        if wide then
            row.level:SetPoint("LEFT", row, "TOPLEFT", levelX, -informationHeight / 2)
        else
            row.level:SetPoint("LEFT", row.roleBar, "LEFT", levelX - rolesX, 0)
        end
        row.level:SetWidth(memberCountTextWidth or 28)
        row.level:SetJustifyH((memberCountTextWidth or columns.groupRoleCenter) and "CENTER" or "LEFT")
        row.level:SetJustifyV("MIDDLE")
    end
    local activityRight = not whisperLayout and math.min(nameRight, rolesX - 5) or rolesX - 5
    PlaceLabel(row.activity, activityX, activityY, activityRight - activityX)
    if row.noteLine then
        local noteY = wide and not columns.colorblind and activityY - BROWSE_ACTIVITY_HEIGHT - 3 or -informationHeight + 2
        row.noteIcon:ClearAllPoints()
        row.noteIcon:SetPoint("TOPLEFT", ROW_LEFT_INSET, noteY - 1)
        row.noteLine:SetPoint("TOPLEFT", ROW_LEFT_INSET + NOTE_ICON_WIDTH + NOTE_ICON_GAP, noteY)
        row.noteLine:SetPoint("TOPRIGHT", -ROW_LEFT_INSET, noteY)
    end
    if whisperLayout then
        local messageY = wide and -39 or -57
        row.class:SetPoint("LEFT", row, "LEFT", whisperLayout.classX, 0)
        row.class:SetPoint("RIGHT", row, "RIGHT", -WHISPER_CONTACT_WIDTH - 6, 0)
        row.class:SetHeight(ROLE_ICON_SIZE + 1)
        row.class:SetJustifyV("MIDDLE")
        row.roleBar:SetPoint("TOPLEFT", rolesX, (ROLE_ICON_SIZE + 1 - height) / 2)
        row.roleBar:SetWidth(whisperLayout.roleSlots * ROLE_ICON_SIZE + 12)
        row.message:SetPoint("TOPLEFT", ROW_LEFT_INSET + 4, messageY)
        row.message:SetPoint("TOPRIGHT", row.deleteWhisper and -WHISPER_CONTACT_WIDTH - 4 or -ROW_LEFT_INSET, messageY)
        PlaceLabel(row.delisted, levelX - DELISTED_WIDTH - 4, firstLineY, DELISTED_WIDTH)
        row.roleSlots = whisperLayout.roleSlots
        if row.moreRoles then
            row.moreRoles:SetPoint("LEFT", row.roleSlots * ROLE_ICON_SIZE - 1, 0)
        end
    else
        row.roleLayoutX, row.roleLayoutWide = rolesX, wide
        row.groupRoleCenter = columns.groupRoleCenter
    end
    UpdateRoleLayout(row)
    local inviteX = -BROWSE_ACTION_INSET
    if whisperLayout and row.deleteWhisper then
        row.deleteWhisper:SetPoint("RIGHT", row, "RIGHT", inviteX, 0)
        row.invite:ClearAllPoints()
        row.invite:SetPoint("RIGHT", row.deleteWhisper, "LEFT", -WHISPER_ACTION_GAP, 0)
    elseif row.invite then
        row.invite:SetPoint("TOPRIGHT", inviteX, actionY)
    end
    if row.request then
        row.request:SetPoint("TOPRIGHT", inviteX, actionY)
    end
end

local function SetRowSelected(row, selected)
    if row.selected == selected then
        return
    end
    row.selected = selected
    row.selection:SetShown(selected)
    if row.unreadGradient then
        row.hover:SetShown(not selected)
    else
        row.marker:SetShown(selected)
    end
end

local function ShowContactTooltip(check)
    local row = check:GetParent()
    if not row.contactLabel or not CanOpenListing(row) then return end
    GameTooltip:SetOwner(check, "ANCHOR_CURSOR")
    GameTooltip:SetText(addon.Locale.Text(row.contactLabel))
    GameTooltip:Show()
end

local function HideContactTooltip(check)
    if GameTooltip:IsOwned(check) then GameTooltip:Hide() end
end

-- Browse marks the name without consuming the row's click or location column.
local function UpdateContactMark(row)
    if row.isWhisper or not addon.WhisperInbox then return end
    local entry = row.entry
    local marked = entry and addon.WhisperInbox:GetListingContact(entry) or nil
    local previous = row.contactLabel
    if previous == marked then return end
    row.contactLabel = marked
    if previous and marked then
        if GameTooltip:IsOwned(row.check) then GameTooltip:SetText(addon.Locale.Text(marked)) end
        return
    end
    if not row.check then
        local check = CreateFrame("Frame", nil, row)
        check:SetSize(CONTACT_BUTTON_SIZE, CONTACT_BUTTON_SIZE)
        check:SetPoint("LEFT", row.name, "RIGHT", NAME_ICON_GAP, 0)
        check:SetScript("OnEnter", ShowContactTooltip)
        check:SetScript("OnLeave", HideContactTooltip)
        check:SetScript("OnHide", HideContactTooltip)
        check:EnableMouse(false)
        check:EnableMouseMotion(true)
        local icon = check:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        row.check = check
    end
    if row.nameClassIcon then
        row.nameClassIcon:SetPoint("LEFT", marked and row.check or row.name, "RIGHT", NAME_CLASS_ICON_GAP, 0)
    end
    row.check:SetShown(marked ~= nil)
    return true
end

local function SetContactState(button, shown, enabled)
    if button:IsShown() ~= shown then
        button:SetShown(shown)
    end
    if button:IsEnabled() ~= enabled then
        button:SetEnabled(enabled)
        button.icon:SetAlpha(enabled and 1 or 0.35)
    end
end

local function SetRowRequest(options, row, entry, actionable, actionState)
    local button = row.request
    if not button then
        return
    end

    local state = entry and options.requestState(entry, actionState)
    local display = REQUEST_DISPLAY[state]
    local shown = display ~= nil
    local enabled = shown and actionable and not display.disabled
    SetContactState(button, shown, enabled)
    row.requestState = shown and state or nil
end

local function SetRowContacts(options, row, entry, actionable, actionState)
    actionable = actionable and (row.isWhisper or not entry.isDelisted)
    SetRowRequest(options, row, entry, actionable, actionState)
    row.appliedActionState = actionState
    if not row.invite then return end
    local hasRecipient = entry.name ~= nil and entry.name ~= "" and not entry.hasSelf
    local shownInvite = entry.isGroup == false and hasRecipient and (row.isWhisper or not entry.isDelisted)
    local canInvite = actionable and shownInvite and not entry.isPreview and options.canInvite(entry, actionState) == true
    SetContactState(row.invite, shownInvite, canInvite)
    local description = options.inviteDescription and options.inviteDescription(entry, actionState)
    if row.inviteDescription ~= description then
        row.inviteDescription = description
        if row.invite:IsMouseOver() and row.invite.refreshTooltip then row.invite.refreshTooltip(row.invite) end
    end
end

local function UpdateGroupRoleSummary(options, row, group, total)
    if not row.summaryRoles then
        row.summaryRoles = {}
        for index, role in ipairs(options.roles) do
            local badge = addon.CreateRoleBadge(row.roleBar, BROWSE_ROLE_ICON_SIZE)
            badge:SetPoint("TOPLEFT", 4 + (index - 1) * SUMMARY_ROLE_SPACING, 0)
            badge.count = MakeCell(options.label, badge, options.activityFont)
            badge.count:SetText("—")
            badge.count:SetPoint("TOP", badge, "BOTTOM", 0, -1)
            badge.count:SetSize(24, 14)
            badge.count:SetJustifyH("CENTER")
            badge.count:SetTextColor(unpack(theme and theme.text or { 0.9, 0.84, 0.73 }))
            badge:Hide()
            row.summaryRoles[index] = badge
        end
    end
    local counts = addon.Filters.Readable(group.roleCounts, "table")
    for index, role in ipairs(options.roles) do
        local badge = row.summaryRoles[index]
        badge:SetRole(role, nil, true, BROWSE_ROLE_ICON_SIZE, true)
        local count = counts and addon.Filters.Readable(counts[role.key], "number")
        if not count or count ~= count or count < 0 or count > total or count ~= math.floor(count) then count = nil end
        if badge.reportedCount ~= count then
            badge.count:SetText(count and tostring(count) or "—")
            badge.reportedCount = count
        end
    end
end

local function GroupSummaryTotal(total)
    if total and total > MAX_LARGE_GROUP_ROLE_ICONS and total < math.huge and total % 1 == 0 then return total end
end

local function RefreshListing(options, row, entry, selected, actionable, actionState, skipSelectionContacts, appearanceRevision)
    if not skipSelectionContacts then SetRowSelected(row, selected) end
    if appearanceRevision == nil or row.presentationRevision ~= appearanceRevision then
        UpdateNameIcons(row, entry)
        if entry.isDelisted and not row.isWhisper then
            row.name:SetTextColor(0.5, 0.5, 0.5)
        else
            row.name:SetTextColor(options.classColor(entry.leader and entry.leader.class or entry.class))
        end
        local group = entry
        if row.class then group = entry.groupListing end
        if options.groupRoles then
            local total = not row.isWhisper and entry.isGroup == true and group
                and GroupSummaryTotal(addon.Filters.Readable(group.numMembers, "number")) or nil
            row.groupRoleSummary = total ~= nil
            local groupRoles
            if total then
                row.groupRoleCount = total
                UpdateGroupRoleSummary(options, row, group, total)
            else
                groupRoles = group and options.groupRoles(group) or {}
                row.visibleGroupRoles = #groupRoles
                row.groupRoleCount = math.max(group and group.numMembers or 0, #groupRoles)
            end
            UpdateRoleLayout(row)
            if not total then
                local limit = row.groupRoleLimit
                for index, badge in ipairs(row.activeGroupRoles) do
                    local slot = index <= limit and groupRoles[index] or nil
                    badge:SetShown(slot ~= nil)
                    if slot then
                        badge:SetRole(slot.role, slot.class, true, row.classPortraitSize)
                    end
                end
            end
            row.moreRoles:SetShown(not total and #groupRoles > row.groupRoleLimit)
            if row.message then
                row.roleBar:SetShown(#groupRoles > 0)
            end
        else
            local roleOnly = UpdateRoleLayout(row)
            local roles = entry.roles
            for _, role in ipairs(options.roles) do
                local badge = row.roles[role.key]
                local offered = roles ~= nil and roles[role.key] == true
                if offered then
                    badge:SetRole(role, not roleOnly and entry.class or nil, false, row.classPortraitSize, roleOnly)
                end
                badge:SetShown(offered)
            end
        end
        if entry.isDelisted == true and not row.isWhisper then
            -- Apply after painting so freshly created or restyled badges also fade in grayscale.
            row:DesaturateHierarchy(1)
            row.delistedDesaturation = 1
        end
        -- Native-owned snapshots change identity when their metadata changes.
        -- A completed fallback is also a finished presentation for this revision.
        row.presentationRevision = appearanceRevision
    end

    if not skipSelectionContacts then SetRowContacts(options, row, entry, actionable, actionState) end
end

local function SetDelistedAlpha(row, previous, entry)
    local inactive = entry and entry.isDelisted and not row.isWhisper
    local desaturation = theme and theme.iconDesaturation or 0
    if not inactive and row.delistedDesaturation ~= desaturation then
        row:DesaturateHierarchy(desaturation)
        row.delistedDesaturation = desaturation
    end
    local same = previous and entry and previous.id == entry.id and previous.partyGUID == entry.partyGUID
        and previous.name == entry.name and previous.isGroup == entry.isGroup
    local fade = row.delistedFade
    local started = inactive and entry._delistedAt
    local elapsed = started and math.max(0, GetTime() - started)
    local fading = elapsed and elapsed < DELISTED_FADE_SECONDS
    if fade then
        if fading and same and row.delistedFadeStart == started and fade:IsPlaying() then return end
        fade:Stop()
    end
    if fading then
        if not row.delistedVisibilityHooked then
            row.delistedVisibilityHooked = true
            row:HookScript("OnHide", function()
                if row.delistedFade then row.delistedFade:Stop() end
                row:SetAlpha(row.entry and row.entry.isDelisted and not row.isWhisper and DELISTED_ALPHA or 1)
            end)
            row:HookScript("OnShow", function() SetDelistedAlpha(row, row.entry, row.entry) end)
        end
        if row:IsVisible() then
            if not fade then
                fade = row:CreateAnimationGroup()
                fade:SetToFinalAlpha(true)
                local alpha = fade:CreateAnimation("Alpha")
                alpha:SetFromAlpha(1)
                alpha:SetToAlpha(DELISTED_ALPHA)
                alpha:SetDuration(DELISTED_FADE_SECONDS)
                row.delistedFade = fade
            end
            row.delistedFadeStart = started
            row:SetAlpha(1)
            fade:Play(false, elapsed)
        else
            row:SetAlpha(DELISTED_ALPHA)
        end
    else
        row.delistedFadeStart = nil
        row:SetAlpha(inactive and DELISTED_ALPHA or 1)
    end
end

local function SetRowLocation(row, entry, now)
    if not row.locationDot then return end
    local area = entry and not entry.isDelisted and (entry.leader and entry.leader.areaName or entry.areaName) or nil
    local proximity = area and addon.ActivityProximity:Get(area, entry.activityIDs, entry.activities or { entry.activity })
    addon.SetActivityProximityIcon(row.locationDot, entry and (proximity or UNKNOWN_ROW_PROXIMITY) or nil,
        row.presentationColorblind, "CENTER")
    row.locationRetryAt = area
        and (not proximity or proximity.status == "unknown" or proximity.partial)
        and ((now or GetTime()) + LOCATION_RETRY_SECONDS) or nil
end

local function SetListing(options, row, entry, selected, actionable, actionState, appearanceRevision, memberCountColumn)
    local previous = row.entry
    local inactive = entry and entry.isDelisted == true and not row.isWhisper
    local target = not row.isWhisper and (options.showListingTooltip or inactive) and ListingTooltipTarget(entry)
    if inactive and (not row.listingTooltipDelisted or not SameListingTooltipTarget(row.listingTooltipTarget, target)) then
        HideListingTooltip(options, row, true)
        row.listingTooltipNeedsHover = options.showListingTooltip ~= nil
    elseif options.showListingTooltip and not row.isWhisper then
        if row.listingTooltipDelisted ~= inactive or not SameListingTooltipTarget(row.listingTooltipTarget, target) then
            HideListingTooltip(options, row)
            row.listingTooltipNeedsHover = entry ~= nil
        else
            row.listingTooltipNeedsRefresh = entry ~= nil
        end
    end
    row.listingTooltipTarget, row.listingTooltipDelisted = target, inactive
    local noteText = addon.Filters.GetListingNote(entry)
    row.noteText = noteText
    if row.noteIcon then row.noteIcon:SetShown(entry ~= nil and noteText ~= nil) end
    if row.noteLine then
        row.noteLine:SetShown(entry ~= nil and noteText ~= nil)
        row.noteLine:SetText(noteText and noteText:gsub("%s+", " "):match("^%s*(.-)%s*$") or "")
    end
    row.entry = entry
    UpdateContactMark(row)
    if options.showLocation then SetRowLocation(row, entry) end
    SetDelistedAlpha(row, previous, entry)
    row.presentationRevision = nil
    row:SetShown(entry ~= nil)
    if not entry then
        for _, badge in ipairs(row.summaryRoles or {}) do badge:Hide() end
        row.groupRoleSummary, row.roleSummaryMode = nil, nil
        SetRowRequest(options, row, nil, false, actionState)
        row.appliedActionState = nil
        UpdateNameIcons(row)
        return
    end
    local unread = row.unreadGradient ~= nil and (entry.unread or 0) > 0
    if row.unreadGradient and row.unreadGradient:IsShown() ~= unread then
        row.unreadGradient:SetShown(unread)
        row.unreadGlow:SetShown(unread)
        row.unreadBar:SetShown(unread)
    end
    local name = entry.name or addon.Locale.Text("Unnamed listing")
    row.name:SetText(name .. (entry.hasSelf and addon.Locale.Text(" (you)") or ""))
    local number = entry.level
    if memberCountColumn then number = entry.memberCount end
    row.level:SetText(number and tostring(number) or "—")
    local activity = entry.activity or "—"
    local extraActivities = entry.activities and #entry.activities - 1 or 0
    if extraActivities > 0 then
        activity = activity .. " +" .. extraActivities
    end
    row.activity:SetText(activity)

    if row.class then
        local delisted = entry.isDelisted == true
        row.delisted:SetShown(delisted)
        row.class:SetText(entry.className or options.classLabel(entry.class) or "—")
        row.class:SetTextColor(options.classColor(entry.class))
        row.message:SetText(entry.comment or "")
        if theme and theme.mutedColors then
            row.message:SetTextColor(unpack(unread and theme.heading or theme.text))
        elseif unread then
            row.message:SetTextColor(1, 0.94, 0.66)
        else
            row.message:SetTextColor(0.96, 0.85, 0.56)
        end
    end
    RefreshListing(options, row, entry, selected, actionable, actionState, false, appearanceRevision)
end


function addon.CreateListingPane(parent, options)
    local pane = CreateFrame("Frame", nil, parent)
    local header = CreateFrame(options.onClose and "Frame" or "Button", nil, pane)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(HEADER_HEIGHT)
    pane.header = header
    local headerFill = header:CreateTexture(nil, "BACKGROUND")
    headerFill:SetAllPoints()
    if theme and theme.flat then
        headerFill:SetColorTexture(unpack(theme.headerTop))
    else
        headerFill:SetAtlas("common-button-list-collapseExpand", false)
        if theme and theme.artTint then headerFill:SetVertexColor(unpack(theme.artTint))
        elseif not (theme and theme.classic) then headerFill:SetVertexColor(0.80, 0.75, 0.68) end
    end
    local title = options.label(header, "", LISTING_HEADING_FONT)
    title:SetPoint("TOPLEFT", ROW_LEFT_INSET, -4)
    title:SetHeight(22)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    title:SetMaxLines(1)
    if theme and theme.heading then title:SetTextColor(unpack(theme.heading)) end
    local clearButton, closeButton
    if options.onClose then
        local close = addon.CreateClosePanelButton(header, options.label)
        close:SetSize(CLOSE_SIZE, CLOSE_SIZE)
        close:SetPoint("RIGHT", header, "TOPRIGHT", -CLOSE_RIGHT_INSET, -HEADER_HEIGHT / 2)
        close:SetScript("OnClick", function(...)
            addon.Appearance:PlayClickSound()
            return options.onClose(...)
        end)
        closeButton = close
        if options.onClear then
            clearButton = addon.CreateBurgundyPanelButton(header, options.label, addon.Locale.Text("Clear All"))
            clearButton:SetSize(CLEAR_WIDTH, 22)
            clearButton:SetPoint("RIGHT", header, "TOPRIGHT", -(CLOSE_RIGHT_INSET + CLOSE_SIZE + CLEAR_GAP), -HEADER_HEIGHT / 2)
            clearButton:SetScript("OnClick", function(...)
                addon.Appearance:PlayClickSound()
                return options.onClear(...)
            end)
        end
    else
        header:SetScript("OnEnter", function()
            if theme and theme.text then title:SetTextColor(unpack(theme.text))
            else title:SetTextColor(1, 0.93, 0.76) end
        end)
        header:SetScript("OnLeave", function()
            if theme and theme.heading then title:SetTextColor(unpack(theme.heading))
            else title:SetTextColor(_G[LISTING_HEADING_FONT]:GetTextColor()) end
        end)
    end

    local sortButtons = options.createSortButtons(header)
    local locationWidth = sortButtons.distance and sortButtons.distance:GetWidth() or 0
    options.showLocation = sortButtons.distance ~= nil and options.locationEnabled ~= false
    if sortButtons.distance and not options.showLocation then sortButtons.distance:Hide() end
    local tutorialHeaderTargets = { header = header, levelColumn = sortButtons.level, roleColumn = sortButtons.role }
    function pane:GetTutorialHeaderTargets()
        if self:IsVisible() and header:IsVisible() then return tutorialHeaderTargets end
        return {}
    end
    if addon.Gamepad and not options.classLabel then
        local first = options.groupRoles and 1 or 3
        addon.Gamepad:RegisterControl(header, options.title .. " - expand / collapse")
        addon.Gamepad:SetNavigationRow(header, "browse-headings", first)
        addon.Gamepad:SetNavigationRow(sortButtons.level, "browse-headings", first + 1)
        if sortButtons.memberCount then addon.Gamepad:SetNavigationRow(sortButtons.memberCount, "browse-headings", first + 1) end
        if sortButtons.role then addon.Gamepad:SetNavigationRow(sortButtons.role, "browse-headings", first + 2) end
        if sortButtons.distance then addon.Gamepad:SetNavigationRow(sortButtons.distance, "browse-headings", first + 3) end
    elseif addon.Gamepad then
        local controls = { sortButtons.level }
        if sortButtons.activity then controls[#controls + 1] = sortButtons.activity end
        if clearButton then controls[#controls + 1] = clearButton end
        if closeButton then controls[#controls + 1] = closeButton end
        for order, control in ipairs(controls) do addon.Gamepad:SetNavigationRow(control, "whispers-header", order) end
    end
    local sortHeight = options.classLabel and SORT_BUTTON_HEIGHT or BROWSE_SORT_BUTTON_HEIGHT
    for _, button in pairs(sortButtons) do
        button:SetHeight(sortHeight)
    end
    local classHeading = options.classLabel and options.label(header, addon.Locale.Text("Class"), HEADING_FONT)
    local groupHeading = options.classLabel and options.label(header, addon.Locale.Text("Group"), HEADING_FONT)
    local activitySortWidth = sortButtons.activity and sortButtons.activity:GetWidth()
    local headerActionInset = clearButton and CLOSE_RIGHT_INSET + CLOSE_SIZE + CLEAR_GAP + CLEAR_WIDTH + 4
        or SORT_RIGHT_INSET
    local titleText, baseTitle
    local titleGap = sortButtons.distance and 2 or 8
    local function GetHeaderHeight(wide, titleEnd)
        local stacked = (options.classLabel and not wide)
            or title:GetUnboundedStringWidth() > titleEnd - ROW_LEFT_INSET - titleGap
        return stacked and STACKED_HEADER_HEIGHT or HEADER_HEIGHT
    end

    local function LayoutHeader(wide, levelX, activityX, rolesX, whisperLayout, locationLeft)
        local compactWhispers = whisperLayout and not wide
        local titleEnd = sortButtons.distance and math.min(levelX, rolesX) or levelX
        if titleText and title:GetText() ~= titleText then title:SetText(titleText) end
        local height = GetHeaderHeight(wide, titleEnd)
        -- Keep the red count inline on narrow panes and long translations.
        if sortButtons.distance and (pane.hiddenListingCount or 0) > 0 and height == STACKED_HEADER_HEIGHT then
            title:SetText(baseTitle .. " |cffff4040(-" .. pane.hiddenListingCount .. ")|r")
            height = GetHeaderHeight(wide, titleEnd)
            if height == STACKED_HEADER_HEIGHT then title:SetText(titleText) end
        end
        local stacked = height ~= HEADER_HEIGHT
        local sortY = stacked and sortHeight - height or (sortHeight - height) / 2
        header:SetHeight(height)
        local showLevel = not pane.hideLevelColumn
        if sortButtons.level:IsShown() ~= showLevel then sortButtons.level:SetShown(showLevel) end
        sortButtons.level:SetPoint("TOPLEFT", levelX, compactWhispers and -2 or sortY)
        if sortButtons.memberCount then
            sortButtons.memberCount:SetShown(pane.memberCountColumn == true)
            sortButtons.memberCount:SetPoint("TOPLEFT", levelX, sortY)
        end
        tutorialHeaderTargets.levelColumn = pane.memberCountColumn and sortButtons.memberCount or sortButtons.level
        if sortButtons.role then
            -- The original Role heading sits over DPS. With Location, center it over all three roles.
            local center = locationLeft and SOLO_ROLE_WIDTH.compact / 2 or SOLO_ROLE_WIDTH.original - BROWSE_ROLE_ICON_SIZE / 2
            sortButtons.role:SetPoint("TOPLEFT", rolesX + center - sortButtons.role:GetWidth() / 2, sortY)
        end
        if locationLeft then
            sortButtons.distance:SetPoint("TOPLEFT", header, "TOPLEFT", locationLeft, sortY)
        end
        if header.bossFilterLabel then
            header.bossFilterLabel:SetPoint("RIGHT", locationLeft and sortButtons.distance or header, locationLeft and "LEFT" or "RIGHT", -4, 0)
        end
        if classHeading then
            sortButtons.activity:SetPoint("TOPLEFT", activityX, sortY)
            classHeading:SetPoint("TOPLEFT", whisperLayout.classX, sortY - 4)
            groupHeading:SetPoint("TOPLEFT", rolesX, sortY - 4)
            sortButtons.activity:SetWidth(math.max(1, math.min(activitySortWidth, rolesX - activityX - 4)))
        end
        local fullTitle = stacked and not compactWhispers
        local titleRightPoint = fullTitle and "TOPRIGHT" or "TOPLEFT"
        local titleRightX = fullTitle and -headerActionInset or titleEnd - titleGap
        title:SetPoint("TOPRIGHT", header, titleRightPoint, titleRightX, -4)
        return height
    end

    local filterBar
    if options.createFilters then
        filterBar = CreateFrame("Frame", nil, pane)
        filterBar:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
        filterBar:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT")
        filterBar:SetHeight(FILTER_BAR_HEIGHT)
        local fill = filterBar:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints()
        if theme and theme.panel then fill:SetColorTexture(unpack(theme.panel))
        else fill:SetColorTexture(0.14, 0.115, 0.087, 0.98) end
        local rule = filterBar:CreateTexture(nil, "BORDER")
        rule:SetPoint("BOTTOMLEFT")
        rule:SetPoint("BOTTOMRIGHT")
        rule:SetHeight(1)
        if theme and theme.border then rule:SetColorTexture(unpack(theme.border))
        else rule:SetColorTexture(0.46, 0.36, 0.23, 0.55) end
        pane.filterBar = filterBar
        options.createFilters(filterBar)
    end

    local body = CreateFrame("Frame", nil, pane)
    body:SetPoint("TOPLEFT", filterBar or header, "BOTTOMLEFT", 0, -LIST_TOP_GAP)
    body:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -SCROLL_WIDTH, 0)
    local pixelScroll = not options.classLabel
    local bodyRightInset = SCROLL_WIDTH
    local rowContainer = body
    if pixelScroll then
        body:SetClipsChildren(true)
        rowContainer = CreateFrame("Frame", nil, body)
        rowContainer:SetHeight(1)
    end
    local empty = options.label(body, "No listings")
    empty:SetPoint("TOP", 0, -12)
    if theme and theme.muted then empty:SetTextColor(unpack(theme.muted))
    else empty:SetTextColor(0.76, 0.70, 0.62) end
    empty:SetJustifyH("CENTER")
    empty:SetWordWrap(true)

    local scroll = CreateFrame("Slider", nil, pane)
    scroll:SetOrientation("VERTICAL")
    scroll:SetWidth(9)
    scroll:SetPoint("TOPLEFT", body, "TOPRIGHT", SCROLL_GAP, -1)
    scroll:SetPoint("BOTTOMLEFT", body, "BOTTOMRIGHT", SCROLL_GAP, 1)
    if options.leftInset then
        scroll:SetFrameLevel(body:GetFrameLevel() + 3)
        local border = scroll:CreateTexture(nil, "BORDER")
        border:SetPoint("TOPRIGHT", scroll, "TOPLEFT", 0, 1)
        border:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMLEFT", 0, -1)
        border:SetWidth(1)
        if theme and theme.border then border:SetColorTexture(unpack(theme.border))
        else border:SetColorTexture(0.71, 0.56, 0.33, 0.9) end
    end
    if not pixelScroll then
        scroll:SetValueStep(1)
        scroll:SetObeyStepOnDrag(true)
    end
    scroll:SetMinMaxValues(0, 1)
    scroll:SetValue(0)
    scroll:EnableMouse(true)
    local track = scroll:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    if theme and theme.flat then track:SetColorTexture(unpack(theme.input))
    else track:SetAtlas("!minimal-scrollbar-track-middle", false) end
    local thumb = scroll:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(9, 28)
    if theme and theme.flat then thumb:SetColorTexture(unpack(theme.scroll))
    else
        thumb:SetAtlas("minimal-scrollbar-small-thumb-middle", false)
        if theme and theme.scroll then thumb:SetVertexColor(unpack(theme.scroll)) end
    end
    if options.leftInset then
        thumb:SetAlpha(0)
        local diameter = 5
        local radius = diameter / 2
        local inset = (thumb:GetWidth() - diameter) / 2
        local r, g, b = 0.83, 0.66, 0.35
        if theme and theme.scroll then r, g, b = unpack(theme.scroll) end
        local middle = scroll:CreateTexture(nil, "ARTWORK")
        middle:SetPoint("TOPLEFT", thumb, "TOPLEFT", inset, -radius)
        middle:SetPoint("BOTTOMRIGHT", thumb, "BOTTOMRIGHT", -inset, radius)
        middle:SetColorTexture(r, g, b, 1)
        for _, point in ipairs({ "TOP", "BOTTOM" }) do
            local cap = scroll:CreateTexture(nil, "ARTWORK")
            cap:SetAtlas("CircleMask", false)
            cap:SetSize(diameter, diameter)
            cap:SetPoint(point, thumb, point)
            cap:SetVertexColor(r, g, b)
        end
    end
    scroll:SetThumbTexture(thumb)
    pane.scroll = scroll
    if addon.Gamepad then addon.Gamepad:RegisterControl(scroll, "Scroll listings", { skip = true }) end

    local entries, rows = {}, {}
    local rowHeight, viewportHeight = 1, 0
    local entryTops, entryHeights, totalHeight = {}, {}, 0
    local heightsDirty, layoutColumns, layoutColorblind = true, nil, nil
    local function RebuildEntryOffsets()
        totalHeight = 0
        local sizeDenseGroups = pixelScroll and layoutColorblind and options.groupRoles
        for index, entry in ipairs(entries) do
            local extra = pixelScroll and addon.Filters.GetListingNote(entry) and NOTE_LINE_SPACE or 0
            local contentHeight = rowHeight
            if sizeDenseGroups and entry.isGroup then
                local count = addon.Filters.Readable(entry.numMembers, "number") or 0
                if not GroupSummaryTotal(count)
                    and (count > MAX_GROUP_ROLE_ICONS or (entry.members and #entry.members > MAX_GROUP_ROLE_ICONS)) then
                    contentHeight = math.max(rowHeight, 2 * COLORBLIND_DENSE_BADGE.height + COLORBLIND_DENSE_BADGE.gap + 4)
                end
            end
            entryTops[index], entryHeights[index] = totalHeight, contentHeight + extra
            totalHeight = totalHeight + contentHeight + extra
        end
        for index = #entries + 1, #entryTops do entryTops[index], entryHeights[index] = nil, nil end
        heightsDirty = false
    end
    local function FirstEntryAt(value)
        local low, high = 1, #entryTops
        while low < high do
            local middle = math.floor((low + high + 1) / 2)
            if entryTops[middle] <= value then low = middle else high = middle - 1 end
        end
        return low
    end
    local rowSlots, collapsed = 0, false
    local paintedOffset
    local selectedId, selectedName
    local currentActionState
    local pendingActionStateApply
    local layoutTitle, layoutWidth, layoutHeight
    local stripeTint = theme and theme.rowTint
    local updatingScroll, applyingWheel
    local wheelTarget

    local function StopWheelScroll()
        if wheelTarget ~= nil then
            wheelTarget = nil
            scroll:SetScript("OnUpdate", nil)
        end
    end

    local function IsSelected(entry)
        return selectedId ~= nil and entry.id == selectedId and entry.name == selectedName
    end

    local function Paint(refresh)
        local value = scroll:GetValue()
        local offset = math.floor(value + 0.5)
        local visibleRows = rowSlots
        if pixelScroll then
            offset = #entries > 0 and FirstEntryAt(value) - 1 or 0
            -- Keep frames with entries that remain in view. Only the frames
            -- leaving one edge need binding to entries entering the other.
            local delta = paintedOffset and offset - paintedOffset or 0
            if delta > 0 and delta < rowSlots then
                for _ = 1, delta do table.insert(rows, table.remove(rows, 1)) end
            elseif delta < 0 and -delta < rowSlots then
                for _ = 1, -delta do table.insert(rows, 1, table.remove(rows)) end
            end
            paintedOffset = offset
            local partial = value - (entryTops[offset + 1] or 0)
            rowContainer:SetPoint("TOPLEFT", body, "TOPLEFT", 0, partial)
            rowContainer:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, partial)
            visibleRows = rowSlots
        end
        local actionable, colorblind, actionStateRead, actionStateChanged, appearanceRevision, appearanceRead
        local separatorRight = options.leftInset and (scroll:IsShown() and SCROLL_GAP - 1 or SCROLL_WIDTH - 1)
        for index, row in ipairs(rows) do
            local listingIndex = offset + index
            local entry = not collapsed and index <= visibleRows and entries[listingIndex] or nil
            if entry and pixelScroll and entryTops[listingIndex] >= value + viewportHeight then entry = nil end
            row.gamepadIndex = entry and listingIndex or nil
            if entry and row.separator and row.separatorRight ~= separatorRight then
                row.separatorRight = separatorRight
                row.separator:SetPoint("BOTTOMRIGHT", separatorRight, 0)
                row.selection:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", separatorRight, 2)
            end
            if entry and row.fill then
                local striped = listingIndex % 2 == 0
                if row.striped ~= striped then
                    row.striped = striped
                    if stripeTint then row.fill:SetColorTexture(stripeTint[1], stripeTint[2], stripeTint[3], striped and 0.055 or 0.022)
                    else row.fill:SetColorTexture(0.94, 0.87, 0.75, striped and 0.055 or 0.022) end
                end
            end
            if entry ~= row.entry or (refresh and entry) then
                if colorblind == nil then colorblind = ColorblindMode() end
                if entry and not appearanceRead then
                    appearanceRead = true
                    if options.getAppearanceRevision then appearanceRevision = options.getAppearanceRevision() end
                end
                local reuse = entry ~= nil and entry == row.entry and not row.isWhisper
                    and row.presentationLayout == layoutColumns and row.presentationColorblind == colorblind
                    and options.canReuseMetadata and options.canReuseMetadata(entry) == true
                    and not entry.isWhisper and not entry.isPreview
                if (not reuse or currentActionState == nil) and actionable == nil then
                    if options.getActionState and not actionStateRead then
                        local state = options.getActionState()
                        actionStateChanged = state ~= currentActionState
                        currentActionState, actionStateRead = state, true
                    end
                    if currentActionState then actionable = currentActionState.available == true
                    else actionable = options.actionsAvailable() == true end
                end
                if reuse then
                    if currentActionState then
                        RefreshListing(options, row, entry, nil, actionable, currentActionState, true, appearanceRevision)
                    else
                        RefreshListing(options, row, entry, IsSelected(entry), actionable, nil, false, appearanceRevision)
                    end
                    if options.refreshListingTooltip then row.listingTooltipNeedsRefresh = true end
                else
                    row.presentationLayout, row.presentationColorblind = layoutColumns, colorblind
                    SetListing(options, row, entry, entry ~= nil and IsSelected(entry), actionable, currentActionState, appearanceRevision, pane.memberCountColumn)
                end
            end
            if entry and pixelScroll then
                local height = entryHeights[listingIndex]
                local contentHeight = height - (row.noteText and NOTE_LINE_SPACE or 0)
                LayoutListingRow(row, index, height, layoutColumns, nil, entryTops[listingIndex] - entryTops[offset + 1], contentHeight)
            end
            if row.listingTooltipNeedsHover then ScheduleListingTooltip(options, row) end
            if row.listingTooltipNeedsRefresh then
                row.listingTooltipNeedsRefresh = nil
                if options.refreshListingTooltip then options.refreshListingTooltip(row, entry) end
            end
        end
        if actionStateChanged then
            for _, row in ipairs(rows) do
                if row.entry and row.appliedActionState ~= currentActionState then
                    if actionable == nil then
                        if currentActionState then actionable = currentActionState.available == true
                        else actionable = options.actionsAvailable() == true end
                    end
                    SetRowContacts(options, row, row.entry, actionable, currentActionState)
                end
            end
        end
        if addon.Gamepad then addon.Gamepad:QueueRefresh() end
    end

    local function UpdateScroll(resetScroll, previousOffset)
        local extent = pixelScroll and totalHeight - viewportHeight or #entries - rowSlots
        local maxOffset = math.max(0, extent)
        local offset = resetScroll and 0 or math.min(previousOffset or scroll:GetValue(), maxOffset)
        local _, previousMax = scroll:GetMinMaxValues()
        if resetScroll or collapsed or wheelTarget and wheelTarget > maxOffset then
            StopWheelScroll()
        end
        updatingScroll = true
        if maxOffset ~= previousMax then
            scroll:SetMinMaxValues(0, maxOffset)
        end
        if offset ~= scroll:GetValue() then
            scroll:SetValue(offset)
        end
        updatingScroll = false
        local showScroll = not collapsed and maxOffset > 0
        if pixelScroll then
            local rightInset = showScroll and SCROLL_WIDTH or 0
            if bodyRightInset ~= rightInset then
                bodyRightInset = rightInset
                body:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -rightInset, 0)
            end
        end
        if scroll:IsShown() ~= showScroll then
            scroll:SetShown(showScroll)
        end
        Paint(true)
    end

    local function AdvanceWheel(_, elapsed)
        local value = scroll:GetValue()
        local target = wheelTarget
        local distance = target - value
        local fraction = math.min(1, elapsed * BROWSE_WHEEL_SPEED)
        local nextValue = value + distance * fraction
        if fraction == 1 or math.abs(target - nextValue) < 0.5 then
            nextValue = target
            StopWheelScroll()
        end
        applyingWheel = true
        scroll:SetValue(nextValue)
        applyingWheel = false
    end

    local function Wheel(_, delta)
        local _, maximum = scroll:GetMinMaxValues()
        local value = scroll:GetValue()
        local distance = pixelScroll and BROWSE_WHEEL_DISTANCE or 3
        local target = math.max(0, math.min(maximum, (wheelTarget or value) - delta * distance))
        if not pixelScroll then
            scroll:SetValue(target)
        elseif target == value then
            StopWheelScroll()
        else
            if wheelTarget == nil then
                scroll:SetScript("OnUpdate", AdvanceWheel)
            end
            wheelTarget = target
        end
    end

    local function GetWhisperColumns(width)
        local wide = width >= WHISPER_WIDE_MINIMUM
        local classWidth = math.min(CLASS_WIDTH, math.max(52, math.floor(width * 0.20)))
        local roleSlots = width < 310 and 4 or MAX_GROUP_ROLE_ICONS
        local classX = width - classWidth - WHISPER_CONTACT_WIDTH - 6
        roleSlots = math.min(roleSlots, math.max(1, math.floor((classX - ROW_LEFT_INSET - 20) / ROLE_ICON_SIZE)))
        local rolesX = classX - roleSlots * ROLE_ICON_SIZE - 20
        local levelGap = sortButtons.level:GetWidth() + 4
        local levelX = wide and math.max(145, math.floor((rolesX - levelGap) * 0.43))
            or width - CONTACT_WIDTH - 28
        if not wide and clearButton then
            local headerWidth = width + SCROLL_WIDTH
            levelX = math.min(levelX, headerWidth - headerActionInset - sortButtons.level:GetWidth())
        end
        local activityX = wide and levelX + levelGap or ROW_LEFT_INSET
        return wide, levelX, activityX, rolesX, classX, roleSlots
    end

    function pane:GetFittedHeight(width, availableHeight)
        local wide, levelX = GetWhisperColumns(width - SCROLL_WIDTH)
        local headerSpace = GetHeaderHeight(wide, levelX) + (filterBar and filterBar:GetHeight() or 0) + LIST_TOP_GAP
        if #entries == 0 then
            return math.min(availableHeight, headerSpace + EMPTY_BODY_HEIGHT)
        end
        local rowHeight = wide and WHISPER_ROW_HEIGHT or COMPACT_WHISPER_HEIGHT
        local capacity = CountVisibleRows(availableHeight - headerSpace, rowHeight)
        local preferredRows = math.max(1, math.min(#entries, capacity))
        return math.min(availableHeight, headerSpace + preferredRows * rowHeight)
    end

    local function Layout(width, height, colorblind)
        local wide = width >= WIDE_MINIMUM
        local whisperLayout
        local levelX, activityX, rolesX, groupRoleCenter
        local numberWidth = (pane.memberCountColumn and sortButtons.memberCount or sortButtons.level):GetWidth()
        local memberCountTextWidth = pane.memberCountColumn and sortButtons.memberCount.memberCountTextWidth or nil
        local roleHalf = sortButtons.role and sortButtons.role:GetWidth() / 2
        local browseRoleWidth = BROWSE_ROLE_WIDTH
        local accessible = colorblind and not options.classLabel
        local stackRoles = accessible and options.groupRoles ~= nil
        if stackRoles then
            browseRoleWidth = MAX_GROUP_ROLE_ICONS * (COLORBLIND_BROWSE_BADGE.classSize + COLORBLIND_BROWSE_BADGE.gap) + 12
        end
        -- The action stays at the right edge even when Location is hidden.
        local actionLeft = width - BROWSE_CONTACT_WIDTH
        local locationLeft = options.showLocation and actionLeft - locationWidth or nil
        local locationX = locationLeft and locationLeft + locationWidth / 2
        if options.classLabel then
            local classX, roleSlots
            wide, levelX, activityX, rolesX, classX, roleSlots = GetWhisperColumns(width)
            whisperLayout = { classX = classX, roleSlots = roleSlots }
        elseif wide or accessible then
            activityX = ROW_LEFT_INSET
            if not locationLeft then
                -- Original Browse layout shared by Groups and Players before Location.
                local lastRolesX = actionLeft - BROWSE_ACTION_GAP - browseRoleWidth - 6
                local levelGap = numberWidth + 4
                local preferredLevelX = math.floor(ROW_LEFT_INSET + (lastRolesX - ROW_LEFT_INSET) * 0.72)
                levelX = math.min(preferredLevelX, lastRolesX - levelGap)
                rolesX = levelX + levelGap
            elseif roleHalf then
                local half = math.max(roleHalf, SOLO_ROLE_WIDTH.compact / 2)
                local center = locationLeft - roleHalf
                rolesX = center - SOLO_ROLE_WIDTH.compact / 2
                levelX = math.min(math.floor(center * 2 / 3), center - half - numberWidth - BROWSE_ACTION_GAP)
            else
                -- Balance the group icons between the number and Location, including wider Members headings.
                local roleLimit = locationX - (stackRoles and 12 or 24)
                local lastRolesX = roleLimit - browseRoleWidth - BROWSE_ACTION_GAP
                local preferredLevelX = math.floor(ROW_LEFT_INSET + (lastRolesX - ROW_LEFT_INSET) * 0.76) + 36
                local numberCenter = math.min(preferredLevelX, lastRolesX - 42) + 12
                levelX = numberCenter - (memberCountTextWidth or 28) / 2
                rolesX = numberCenter + 30
                if wide then groupRoleCenter = (numberCenter + locationX) / 2 end
            end
        else
            levelX = (locationLeft or actionLeft) - BROWSE_ACTION_GAP - numberWidth
            activityX = ROW_LEFT_INSET
            local roleWidth = browseRoleWidth
            if roleHalf then
                roleWidth = locationLeft and math.max(roleHalf, SOLO_ROLE_WIDTH.compact / 2) + SOLO_ROLE_WIDTH.compact / 2
                    or SOLO_ROLE_WIDTH.original + math.max(0, roleHalf - BROWSE_ROLE_ICON_SIZE / 2)
            end
            rolesX = math.max(ROW_LEFT_INSET, levelX - roleWidth - BROWSE_ACTION_GAP)
        end
        if pane.hideLevelColumn and not pane.memberCountColumn then
            levelX = wide and rolesX - 4 or actionLeft - BROWSE_ACTION_GAP
        end
        layoutColumns = { levelX = levelX, activityX = activityX, rolesX = rolesX, groupRoleCenter = groupRoleCenter,
            locationX = locationX,
            memberCountTextWidth = memberCountTextWidth, wide = wide, colorblind = accessible }
        local filterHeight = filterBar and filterBar:GetHeight() or 0
        height = height - LayoutHeader(wide, levelX, activityX, rolesX, whisperLayout, locationLeft) - filterHeight - LIST_TOP_GAP
        -- Keep the Browse row sizing from the taller header when revealing more list space.
        local preferredRowHeight = math.floor((height - BROWSE_ROW_HEIGHT_RESERVE) / PREFERRED_ROWS)
        rowHeight = whisperLayout and (wide and WHISPER_ROW_HEIGHT or COMPACT_WHISPER_HEIGHT)
            or wide and math.max(MIN_WIDE_HEIGHT, math.min(MAX_WIDE_HEIGHT, preferredRowHeight))
            or COMPACT_HEIGHT
        if stackRoles then rowHeight = math.max(rowHeight, COLORBLIND_BROWSE_BADGE.height + 4)
        elseif accessible then
            rowHeight = math.max(rowHeight, BROWSE_TEXT_HEIGHT + BROWSE_ACTIVITY_HEIGHT + 2 * COLORBLIND_NAME_INSET + 4)
        end
        viewportHeight = math.max(0, height)
        empty:SetWidth(math.max(1, width - 10))
        rowSlots = pixelScroll and math.ceil(viewportHeight / rowHeight) + 1 or CountVisibleRows(height, rowHeight)
        for index = #rows + 1, rowSlots do
            local row = MakeListingRow(options, rowContainer)
            row.gamepadPane = pane
            if addon.Gamepad then
                if row.invite then addon.Gamepad:RegisterControl(row.invite, "Invite player") end
                if row.request then addon.Gamepad:RegisterControl(row.request, "Request to join") end
                if row.deleteWhisper then addon.Gamepad:RegisterControl(row.deleteWhisper, "Remove whisper") end
            end
            rows[index] = row
            row:EnableMouseWheel(true)
            row:SetScript("OnMouseWheel", Wheel)
            if addon.Gamepad then row:HookScript("OnMouseWheel", function() addon.Gamepad:UseMouse() end) end
            if row.noteIcon then
                row.noteIcon:EnableMouseWheel(true)
                row.noteIcon:SetScript("OnMouseWheel", Wheel)
                row.noteIcon:HookScript("OnMouseDown", StopWheelScroll)
            end
            row.newPlayerFriendlyIcon:EnableMouseWheel(true)
            row.newPlayerFriendlyIcon:SetScript("OnMouseWheel", Wheel)
            row.newPlayerFriendlyIcon:HookScript("OnMouseDown", StopWheelScroll)
            if pixelScroll then
                row:HookScript("OnMouseDown", StopWheelScroll)
                if row.invite then row.invite:HookScript("OnMouseDown", StopWheelScroll) end
                if row.request then
                    row.request:HookScript("OnMouseDown", StopWheelScroll)
                end
            end
        end
        for index = 1, rowSlots do
            local showLevel = not pane.hideLevelColumn or pane.memberCountColumn == true
            if rows[index].level:IsShown() ~= showLevel then rows[index].level:SetShown(showLevel) end
            LayoutListingRow(rows[index], index, rowHeight, layoutColumns, whisperLayout)
        end
    end

    local function RefreshRows(resetScroll)
        local width, height = pane:GetSize()
        width = width - SCROLL_WIDTH
        if width <= 0 or height <= 0 then
            return
        end
        local resized = width ~= layoutWidth or height ~= layoutHeight
        local colorblind = ColorblindMode()
        local modeChanged = layoutColorblind ~= nil and colorblind ~= layoutColorblind
        local offset = scroll:GetValue()
        local anchor = pixelScroll and (resized or modeChanged) and #entryTops > 0
            and (not heightsDirty or modeChanged) and FirstEntryAt(offset)
        if anchor and anchor > #entries then anchor = nil end
        local fraction = anchor and (offset - entryTops[anchor]) / entryHeights[anchor] or 0
        if resized or modeChanged or titleText ~= layoutTitle
            or pane.hiddenListingCount ~= pane.layoutHiddenListingCount then
            Layout(width, height, colorblind)
            layoutWidth, layoutHeight, layoutTitle = width, height, titleText
            layoutColorblind = colorblind
            pane.layoutHiddenListingCount = pane.hiddenListingCount
            if pixelScroll and (resized or modeChanged) then StopWheelScroll() end
        end
        if heightsDirty or resized or modeChanged then
            RebuildEntryOffsets()
            if (resized or modeChanged) and anchor then offset = entryTops[anchor] + fraction * entryHeights[anchor] end
        end
        UpdateScroll(resetScroll, offset)
    end

    function pane:SetListings(list, resetScroll, titleOverride, hiddenCount, hideLevelColumn)
        local hideLevel = hideLevelColumn == true and options.groupRoles ~= nil and not options.classLabel
        local memberCount = hideLevel and sortButtons.memberCount ~= nil
        if self.hideLevelColumn ~= hideLevel or self.memberCountColumn ~= memberCount then
            self.hideLevelColumn = hideLevel
            self.memberCountColumn = memberCount
            layoutWidth = nil
        end
        entries = list
        heightsDirty = true
        hiddenCount = not options.classLabel and type(hiddenCount) == "number" and hiddenCount > 0
            and hiddenCount < math.huge and math.floor(hiddenCount) or 0
        pane.hiddenListingCount = hiddenCount
        baseTitle = addon.Locale.Format("%s (%d)", titleOverride or options.title, #entries)
        local hiddenSuffix = hiddenCount > 0 and addon.Locale.Format("  |cffff4040%d hidden|r", hiddenCount) or nil
        local nextTitle = hiddenSuffix and baseTitle .. hiddenSuffix or baseTitle
        local titleChanged = titleText ~= nextTitle
        if titleChanged then
            titleText = nextTitle
            title:SetText(titleText)
        end
        local showEmpty = #entries == 0
        if clearButton then
            clearButton:SetEnabled(not showEmpty)
        end
        if empty:IsShown() ~= showEmpty then
            empty:SetShown(showEmpty)
        end
        RefreshRows(resetScroll)
        return titleChanged
    end

    function pane:SetStatus(status)
        empty:SetText(status or addon.Locale.Text("No listings"))
    end

    function pane:SetLocationEnabled(enabled, redraw)
        if not sortButtons.distance or options.showLocation == enabled then return end
        options.showLocation = enabled
        sortButtons.distance:SetShown(enabled)
        layoutWidth = nil
        if redraw and self:IsVisible() then
            RefreshRows()
        else
            -- A deferred redraw must not reuse the previous column layout.
            self.browsePresentedListings = nil
        end
    end

    function pane:RefreshLocations()
        if not options.showLocation then return end
        local now
        for _, row in ipairs(rows) do
            if row.locationRetryAt and row.entry and row:IsVisible() then
                now = now or GetTime()
                if now >= row.locationRetryAt then SetRowLocation(row, row.entry, now) end
            end
        end
    end

    function pane:GamepadRowVisible(row)
        if collapsed or not row.entry or not row.gamepadIndex then return false end
        local offset = pixelScroll and scroll:GetValue() or scroll:GetValue() * rowHeight
        local top = pixelScroll and entryTops[row.gamepadIndex] or (row.gamepadIndex - 1) * rowHeight
        local height = pixelScroll and entryHeights[row.gamepadIndex] or rowHeight
        return top >= offset - 0.5 and top + height <= offset + viewportHeight + 0.5
    end

    function pane:GetTutorialTargets()
        if not self:IsVisible() then return {} end
        local function Visible(control) return control and control.IsVisible and control:IsVisible() end
        local chosen, action
        for _, row in ipairs(rows) do
            if CanOpenListing(row) and row:IsVisible() and self:GamepadRowVisible(row) then
                local rowAction = Visible(row.request) and row.request or Visible(row.invite) and row.invite or nil
                if not chosen or rowAction then
                    chosen, action = row, rowAction
                end
                if rowAction then break end
            end
        end
        if not chosen then return {} end
        local row = { frame = chosen, clicks = { chosen }, clip = body }
        local info = { frame = chosen, bounds = { chosen.name, chosen.level, chosen.roleBar, chosen.activity },
            clicks = { chosen }, clip = body }
        if not chosen.entry.isGroup then
            info.text = addon.Locale.Text("Read class, roles and activity details; hover for location and distance. Right-click to whisper.")
        end
        local shortcut
        if not action and options.onListingAction then
            local description = not chosen.entry.isGroup and options.inviteDescription and options.inviteDescription(chosen.entry, options.getActionState and options.getActionState())
            shortcut = { frame = chosen, clip = body, corner = "right",
                text = addon.Locale.Text(chosen.entry.isGroup and "Shift + click to request invite"
                    or description and description.title == (SUGGEST_INVITE or "Suggest Invite") and "Shift + click to suggest invite"
                    or "Shift + click to invite") }
        end
        return { row = row, info = info, action = shortcut or action and { frame = action, clip = body, corner = "right",
                text = action == chosen.request and addon.Locale.Text("Request to join the group with your custom whisper.")
                    or chosen.inviteDescription and chosen.inviteDescription.title == (SUGGEST_INVITE or "Suggest Invite")
                        and addon.Locale.Text("Suggest the player to your group leader.") or addon.Locale.Text("Invite the player to your group.") },
            name = { frame = chosen.name, clicks = { chosen }, clip = body },
            roles = { frame = chosen.roleBar, clicks = { chosen }, clip = body },
            level = { frame = chosen.level, clicks = { chosen }, clip = body },
            activity = { frame = chosen.activity, clicks = { chosen }, clip = body } }
    end

    function pane:GamepadMoveRow(entry, delta)
        if collapsed then return end
        local current
        for index, candidate in ipairs(entries) do
            if candidate == entry or entry and candidate.id == entry.id then current = index; break end
        end
        if not current then return end
        local index = current + delta
        if index < 1 or index > #entries then return end
        local offset = pixelScroll and scroll:GetValue() or scroll:GetValue() * rowHeight
        local top = pixelScroll and entryTops[index] or (index - 1) * rowHeight
        local bottom = top + (pixelScroll and entryHeights[index] or rowHeight)
        local height = pixelScroll and viewportHeight or rowSlots * rowHeight
        if top < offset then offset = top elseif bottom > offset + height then offset = bottom - height end
        StopWheelScroll()
        local low, high = scroll:GetMinMaxValues()
        scroll:SetValue(math.max(low, math.min(high, pixelScroll and offset or math.floor(offset / rowHeight))))
        Paint(false)
        for _, row in ipairs(rows) do if row.entry == entries[index] then return row end end
    end

    function pane:GamepadFirstRow()
        if entries[1] then return self:GamepadMoveRow(entries[1], 0) end
    end

    if addon.Gamepad and filterBar then
        local filters = filterBar.gamepadControls or {}
        local function EnterSection()
            return addon.Gamepad:FirstAvailable(filters) or pane:GamepadFirstRow()
        end
        local headings = { header, sortButtons.level }
        if sortButtons.memberCount then headings[#headings + 1] = sortButtons.memberCount end
        if sortButtons.role then headings[#headings + 1] = sortButtons.role end
        if sortButtons.distance then headings[#headings + 1] = sortButtons.distance end
        for _, control in ipairs(headings) do addon.Gamepad:SetNavigationRoute(control, "down", EnterSection) end
        for _, control in ipairs(filters) do
            addon.Gamepad:SetNavigationRoute(control, "up", header)
            addon.Gamepad:SetNavigationRoute(control, "down", function() return pane:GamepadFirstRow() end)
        end
        pane.gamepadUp = function() return addon.Gamepad:FirstAvailable(filters) or header end
    end

    function pane:SetSelected(id, name)
        if selectedId ~= id or selectedName ~= name then
            selectedId, selectedName = id, name
            for _, row in ipairs(rows) do
                if row.entry then
                    SetRowSelected(row, IsSelected(row.entry))
                end
            end
        end
    end

    function pane:RefreshListingContact(mark)
        for _, row in ipairs(rows) do
            if row.entry and (row.entry.id == mark.id or mark.partyGUID and row.entry.partyGUID == mark.partyGUID) then
                if UpdateContactMark(row) then UpdateNameIcons(row, row.entry) end
                return
            end
        end
    end

    function pane:UpdateActionState(state)
        if currentActionState == state and not pendingActionStateApply then return false end
        currentActionState = state
        if not self:IsVisible() then
            pendingActionStateApply = true
            return true
        end
        pendingActionStateApply = false
        local actionable
        if state then actionable = state.available == true
        else actionable = options.actionsAvailable() == true end
        for _, row in ipairs(rows) do
            if row.entry then SetRowContacts(options, row, row.entry, actionable, state) end
        end
        if addon.Gamepad then addon.Gamepad:QueueRefresh() end
        return true
    end

    local function SetCollapsed(value)
        value = value == true
        if options.onClose or collapsed == value then return end
        collapsed = value
        body:SetShown(not collapsed)
        if filterBar then filterBar:SetShown(not collapsed) end
        UpdateScroll()
    end
    function pane:ExpandForTutorial()
        SetCollapsed(false)
        return not collapsed
    end
    if not options.onClose then
        header:SetScript("OnClick", function()
            addon.Appearance:PlayClickSound()
            SetCollapsed(not collapsed)
        end)
    end
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", Wheel)
    if addon.Gamepad then body:HookScript("OnMouseWheel", function() addon.Gamepad:UseMouse() end) end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", Wheel)
    if addon.Gamepad then scroll:HookScript("OnMouseWheel", function() addon.Gamepad:UseMouse() end) end
    scroll:SetScript("OnValueChanged", function()
        if not applyingWheel then
            StopWheelScroll()
        end
        if not updatingScroll then
            Paint(not pixelScroll)
        end
    end)
    scroll:SetScript("OnHide", StopWheelScroll)
    if pixelScroll then
        scroll:HookScript("OnMouseDown", StopWheelScroll)
    end
    local function OnLayoutChanged()
        RefreshRows()
    end
    pane:SetScript("OnSizeChanged", OnLayoutChanged)
    pane:SetScript("OnShow", OnLayoutChanged)
    if options.getActionState then
        pane:HookScript("OnShow", function() pane:UpdateActionState(options.getActionState()) end)
    end
    pane:SetListings({})
    if addon.Gamepad then
        pane.gamepadRoot = addon.Gamepad:RegisterRoot(pane, options.title, options.classLabel and 25 or options.groupRoles and 11 or 12,
            options.onClose or function() if not InCombatLockdown() then HideUIPanel(LFGParentFrame) end end,
            function() return rows[1] end)
    end
    return pane
end
