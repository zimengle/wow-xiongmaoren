local addonName = ...
local addon = LFGEnhanced
local theme = addon.Theme and addon.Theme.colors
local rosterWho = addon.RosterWho

local MAX_VISIBLE_MEMBERS = 10
local MAX_CONVERSATION_ROSTER_HEIGHT = 160
local MIN_CONVERSATION_VIEWPORT_HEIGHT = 64
local LEADER_CROWN = "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:14:14|t "
local BUBBLE_RADIUS, BUBBLE_HORIZONTAL_PAD, BUBBLE_VERTICAL_PAD = 9, 10, 6
local BUBBLE_COLORS = {
    incoming = { 0.24, 0.22, 0.20 },
    outgoing = { 0.06, 0.35, 0.76 },
    pending = { 0.14, 0.26, 0.42 },
}
local TITLE_RIGHT_INSET = 37
local NOTE_CARD_INSET, NOTE_CARD_PADDING, NOTE_CARD_OVERLAP = 8, 10, 8
local NOTE_CARD_TEXT_TOP, NOTE_CARD_SCROLL_INSET = 29, 10
local NOTE_CARD_MAX_HEIGHT, NOTE_CARD_SHADOW_HEIGHT = 100, 10
local REPLY_INPUT_HEIGHT, REPLY_STATUS_HEIGHT = 42, 16
local REPLY_TEMPLATE_SIZE, REPLY_TEMPLATE_TEXT_INSET = 22, 36
local REPLY_OUTER_INSET = 14
local REPLY_BOX_HEIGHT = REPLY_INPUT_HEIGHT + REPLY_STATUS_HEIGHT + 1
local REPLY_SCROLL_INSET = REPLY_BOX_HEIGHT + REPLY_OUTER_INSET + 2
local GROUP_CHAT_GAP = 5
local CHAT_DIVIDER_BOTTOM_GAP, CHAT_TOP_FADE_HEIGHT = 4, 14
local DRAWER_BACKGROUND = { 0.10, 0.081, 0.067, 1 }
local NOTE_CARD_BACKGROUND = { 0.15, 0.12, 0.09, 1 }
local PANEL_BORDER_TEXTURE = "Interface\\Tooltips\\UI-Tooltip-Border"
local PANEL_BORDER_COLOR = { 0.71, 0.56, 0.33, 0.9 }
local LOCATION_BUTTON_HEIGHT, GROUP_SECTION_GAP = 22, 13
local LOCATION_FONT = "LFGEnhancedListingActivityFont"
local LOCATION_TIME_COLOR = "|cffac9e88"
local ROSTER_ROW_HEIGHT, ROSTER_DETAILS_GAP, ROSTER_ZONE_GAP = 19, 5, 10
local MAX_GROUP_ROSTER_ROWS = 5
-- Match the full-size Colorblind class badge in Browse.
local COLORBLIND_RIGHT_ROSTER_ICON_SIZE = 28
local COLORBLIND_RIGHT_ROSTER_ROW_HEIGHT = COLORBLIND_RIGHT_ROSTER_ICON_SIZE + 3
local PROXIMITY_DOT_SIZE, PROXIMITY_DOT_GAP = 8, 4
local DUNGEON_ICON_SIZE = 16
local DUNGEON_ICON_TEXTURE = "Interface\\AddOns\\" .. (addonName or "LFG - How It Should Be") .. "\\DungeonPortalBlue.tga"
local PROXIMITY_COLORS = {
    atDungeon = { 0.20, 0.60, 1 },
    near = { 0.30, 0.90, 0.40 },
    nearby = { 1, 0.78, 0.18 },
    far = { 1, 0.48, 0.12 },
    otherContinent = { 1, 0.30, 0.25 },
    unknown = { 0.56, 0.56, 0.56 },
}

local function ConversationID(entry)
    return entry and (entry.conversationID or entry.id)
end

local function ConversationGroup(entry)
    return entry.isGroup and entry or entry.groupListing
end

local function ActivityText(entry)
    local activities = entry.activities
    local count = activities and #activities or 0
    if count > 0 then
        local summary = activities[1]
        if count > 1 then summary = summary .. addon.Locale.Format(" +%d more", count - 1) end
        return summary, table.concat(activities, "\n")
    end
    local activity = entry.activity or ""
    return activity, activity
end

local function StripLocalRealm(name, realm)
    local character, suffix = name:match("^([^-]+)%-(.+)$")
    if realm and suffix and suffix:gsub("%s", ""):lower() == realm then
        return character:lower()
    end
    return name:lower()
end

local function IsGroupLeader(entry)
    if entry.isGroup then
        return true
    end
    local group = ConversationGroup(entry)
    local leaderName = group and group.leader and group.leader.name
    if not leaderName or leaderName == "" then
        leaderName = group and group.name
    end
    if not leaderName or leaderName == "" then
        return false
    end

    local realm = GetNormalizedRealmName and addon.Filters.Readable(GetNormalizedRealmName(), "string")
    realm = realm and realm:lower()
    return StripLocalRealm(entry.name, realm) == StripLocalRealm(leaderName, realm)
end

local function MakeMessageBubble(parent, Label)
    local bubble = CreateFrame("Frame", nil, parent)
    local fills = {}
    local function Fill()
        local fill = bubble:CreateTexture(nil, "BACKGROUND")
        fills[#fills + 1] = fill
        return fill
    end

    local center = Fill()
    center:SetColorTexture(1, 1, 1, 1)
    center:SetPoint("TOPLEFT", BUBBLE_RADIUS, 0)
    center:SetPoint("BOTTOMRIGHT", -BUBBLE_RADIUS, 0)
    local sides = Fill()
    sides:SetColorTexture(1, 1, 1, 1)
    sides:SetPoint("TOPLEFT", 0, -BUBBLE_RADIUS)
    sides:SetPoint("BOTTOMRIGHT", 0, BUBBLE_RADIUS)
    for _, point in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local corner = Fill()
        corner:SetAtlas("CircleMask", false)
        corner:SetSize(BUBBLE_RADIUS * 2, BUBBLE_RADIUS * 2)
        corner:SetPoint(point)
    end

    bubble.fills = fills
    bubble.label = Label(bubble, "")
    bubble.label:SetPoint("TOPLEFT", BUBBLE_HORIZONTAL_PAD, -BUBBLE_VERTICAL_PAD)
    bubble.label:SetJustifyH("LEFT")
    bubble.label:SetJustifyV("TOP")
    bubble.label:SetWordWrap(true)
    bubble.label:SetNonSpaceWrap(true)
    bubble.label:SetTextColor(1, 1, 1)
    return bubble
end

local function LayoutMessageBubble(bubble, message, maxTextWidth, scale, y, isPending)
    local textChanged = bubble.messageText ~= message.text
    local scaleChanged = bubble.textScale ~= scale
    if textChanged then
        bubble.messageText = message.text
        bubble.label:SetText(message.text)
    end
    if textChanged or scaleChanged then
        bubble.textScale = scale
        bubble.naturalTextWidth = math.ceil(bubble.label:GetUnboundedStringWidth())
    end

    local textWidth = math.max(12, math.min(maxTextWidth, bubble.naturalTextWidth))
    local widthChanged = bubble.textWidth ~= textWidth
    if widthChanged then
        bubble.textWidth = textWidth
        bubble.label:SetWidth(textWidth)
    end
    if textChanged or widthChanged or scaleChanged then
        local height = math.max(16, math.ceil(bubble.label:GetStringHeight())) + BUBBLE_VERTICAL_PAD * 2
        if widthChanged or bubble.bubbleHeight ~= height then
            bubble.bubbleHeight = height
            bubble:SetSize(textWidth + BUBBLE_HORIZONTAL_PAD * 2, height)
        end
    end

    local edge = message.outgoing and "TOPRIGHT" or "TOPLEFT"
    if bubble.edge ~= edge or bubble.topOffset ~= y then
        if bubble.edge and bubble.edge ~= edge then
            bubble:ClearAllPoints()
        end
        bubble.edge, bubble.topOffset = edge, y
        bubble:SetPoint(edge, message.outgoing and -2 or 2, -y)
    end

    local style = isPending and "pending" or message.outgoing and "outgoing" or "incoming"
    if bubble.style ~= style then
        bubble.style = style
        local color = BUBBLE_COLORS[style]
        for _, fill in ipairs(bubble.fills) do
            fill:SetVertexColor(color[1], color[2], color[3])
        end
    end
    return bubble.bubbleHeight
end

local function SetPanelButtonPaper(paper, low, high, destructive)
    if theme and theme.stockButtons then
        paper:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
        paper:SetTexCoord(0, 0.625, 0, 0.6875)
    elseif theme and theme.button then
        paper:SetColorTexture(unpack(destructive and theme.buttonDanger or theme.button))
    else
        paper:SetColorTexture(1, 1, 1, 1)
        paper:SetGradient("VERTICAL", low, high)
    end
end

local function MakePanelButton(parent, Label, text, background, font, existingButton)
    local button = existingButton or CreateFrame("Button", nil, parent, "BackdropTemplate")
    local border = button
    if existingButton then
        -- Keep Blizzard's action scripts and enabled state on the original button.
        -- Forever's button asset setters reject nil. Suppress existing artwork
        -- without clearing its native texture slots or action callbacks.
        for _, getter in ipairs({ "GetNormalTexture", "GetHighlightTexture", "GetPushedTexture", "GetDisabledTexture" }) do
            local texture = button[getter](button)
            if texture then texture:SetAlpha(0) end
        end
        for _, key in ipairs({ "Left", "Middle", "Right" }) do
            if button[key] then button[key]:Hide() end
        end
        local nativeLabel = button:GetFontString()
        if nativeLabel then nativeLabel:Hide() end
        border = CreateFrame("Frame", nil, button, "BackdropTemplate")
        border:SetAllPoints()
        border:EnableMouse(false)
    end
    -- Blizzard's red panel artwork already includes its own edge.
    local inset = theme and theme.stockButtons and 0 or 3
    if inset > 0 then
        border:SetBackdrop({ edgeFile = PANEL_BORDER_TEXTURE, edgeSize = 8 })
        border:SetBackdropBorderColor(unpack(theme and (theme.buttonBorder or theme.border) or PANEL_BORDER_COLOR))
    end
    local paper = button:CreateTexture(nil, "BACKGROUND")
    paper:SetPoint("TOPLEFT", inset, -inset)
    paper:SetPoint("BOTTOMRIGHT", -inset, inset)
    paper:SetColorTexture(unpack(theme and theme.button or background or NOTE_CARD_BACKGROUND))
    if theme and theme.stockButtons then SetPanelButtonPaper(paper) end
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetPoint("TOPLEFT", inset, -inset)
    highlight:SetPoint("BOTTOMRIGHT", -inset, inset)
    if theme and theme.stockButtons then
        highlight:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
        highlight:SetTexCoord(0, 0.625, 0, 0.6875)
        highlight:SetBlendMode("ADD")
    else
        highlight:SetColorTexture(unpack(theme and theme.hover or { 1, 0.82, 0.42, 0.10 }))
    end
    local pressed = button:CreateTexture(nil, "ARTWORK")
    pressed:SetPoint("TOPLEFT", inset, -inset)
    pressed:SetPoint("BOTTOMRIGHT", -inset, inset)
    pressed:SetColorTexture(0.025, 0.018, 0.010, 0.18)
    if theme and theme.stockButtons then
        pressed:SetTexture("Interface\\Buttons\\UI-Panel-Button-Down")
        pressed:SetTexCoord(0, 0.625, 0, 0.6875)
    end
    button:SetPushedTexture(pressed)
    local disabled = button:CreateTexture(nil, "ARTWORK")
    disabled:SetPoint("TOPLEFT", inset, -inset)
    disabled:SetPoint("BOTTOMRIGHT", -inset, inset)
    disabled:SetColorTexture(0.06, 0.05, 0.04, 0.18)
    if theme and theme.stockButtons then
        disabled:SetTexture("Interface\\Buttons\\UI-Panel-Button-Disabled")
        disabled:SetTexCoord(0, 0.625, 0, 0.6875)
    end
    button:SetDisabledTexture(disabled)
    -- Keep the caption independent of the native Button text positioning.
    local label = Label(button, text, "GameFontNormalSmall")
    label:SetFontObject(addon.Locale.Font(font or GameFontNormalSmall))
    label:SetPoint("TOPLEFT", button, "TOPLEFT", 4, 0)
    label:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -4, 0)
    label:SetJustifyH("CENTER")
    label:SetJustifyV("MIDDLE")
    label:SetWordWrap(false)
    label:SetMaxLines(1)
    if theme and theme.buttonText then label:SetTextColor(unpack(theme.buttonText)) end
    button.label = label
    local function UpdateCaptionState()
        label:SetAlpha(button:IsEnabled() and 1 or 0.45)
    end
    button:HookScript("OnEnable", UpdateCaptionState)
    button:HookScript("OnDisable", UpdateCaptionState)
    if addon.Gamepad then addon.Gamepad:RegisterControl(button, text) end
    return button, label, paper, {
        border = border, label = label, paper = paper, highlight = highlight,
        pressed = pressed, disabled = disabled,
    }
end

function addon.StyleNativePanelButton(button, Label, destructive)
    local _, label, paper, skin = MakePanelButton(button:GetParent(), Label, button:GetText(), nil, GameFontNormal, button)
    if destructive then
        SetPanelButtonPaper(paper, CreateColor(0.28, 0.055, 0.045, 1), CreateColor(0.52, 0.115, 0.085, 1), true)
    else
        SetPanelButtonPaper(paper, CreateColor(0.12, 0.095, 0.073, 1), CreateColor(0.18, 0.145, 0.107, 1))
    end
    label:SetTextColor(unpack(theme and theme.buttonText or { 0.95, 0.81, 0.51 }))
    skin.active = true
    local function RefreshCaption()
        if not skin.active then return end
        -- Blizzard can change and show its caption again during a button lock
        -- countdown. Mirror that text into our caption and keep just one visible.
        local nativeLabel = button:GetFontString()
        if nativeLabel and nativeLabel ~= label then
            nativeLabel:SetAlpha(0)
            nativeLabel:Hide()
        end
        label:SetText(button:GetText() or "")
        label:SetAlpha(button:IsEnabled() and 1 or 0.45)
    end
    skin.RefreshCaption = RefreshCaption
    hooksecurefunc(button, "SetText", RefreshCaption)
    if type(button.SetFormattedText) == "function" then
        hooksecurefunc(button, "SetFormattedText", RefreshCaption)
    end
    for _, event in ipairs({ "OnShow", "OnEnable", "OnDisable" }) do
        button:HookScript(event, RefreshCaption)
    end
    RefreshCaption()
    return skin
end

-- Invitations and Create Listing share the same native-button presentation.
addon.StyleNativeInviteButton = addon.StyleNativePanelButton

function addon.CreateDarkPanelButton(parent, Label, text)
    return MakePanelButton(parent, Label, text, DRAWER_BACKGROUND)
end

function addon.CreateWarmPanelButton(parent, Label, text)
    local button, label, paper = MakePanelButton(parent, Label, text)
    if theme and theme.stockButtons then return button, label, paper end
    SetPanelButtonPaper(paper, CreateColor(0.12, 0.095, 0.073, 1), CreateColor(0.18, 0.145, 0.107, 1))
    local function RestoreBorder()
        button:SetBackdropBorderColor(unpack(theme and (theme.buttonBorder or theme.border) or PANEL_BORDER_COLOR))
    end
    button:HookScript("OnEnter", function(self)
        if self:IsEnabled() then self:SetBackdropBorderColor(unpack(theme and theme.heading or { 0.95, 0.77, 0.44, 1 })) end
    end)
    button:HookScript("OnLeave", RestoreBorder)
    button:HookScript("OnHide", RestoreBorder)
    button:HookScript("OnDisable", RestoreBorder)
    return button, label, paper
end

local function StyleCheckLocationButton(button, label, paper)
    if theme and theme.stockButtons then return end
    local hovered = false
    local function UpdateStyle()
        local enabled = button:IsEnabled()
        if theme and theme.button then
            paper:SetColorTexture(unpack(theme.button))
            button:SetBackdropBorderColor(unpack(enabled and hovered and theme.heading or theme.buttonBorder or theme.border))
            label:SetTextColor(unpack(theme.buttonText))
            return
        end
        if not enabled then
            paper:SetGradient("VERTICAL", CreateColor(0.12, 0.095, 0.073, 1), CreateColor(0.18, 0.145, 0.107, 1))
            button:SetBackdropBorderColor(unpack(PANEL_BORDER_COLOR))
        elseif hovered then
            paper:SetGradient("VERTICAL", CreateColor(0.26, 0.205, 0.12, 1), CreateColor(0.35, 0.28, 0.17, 1))
            button:SetBackdropBorderColor(1, 0.83, 0.46, 1)
        else
            paper:SetGradient("VERTICAL", CreateColor(0.20, 0.155, 0.095, 1), CreateColor(0.27, 0.215, 0.13, 1))
            button:SetBackdropBorderColor(0.84, 0.65, 0.34, 1)
        end
        label:SetTextColor(1, enabled and hovered and 0.91 or 0.84, enabled and hovered and 0.48 or 0.28)
    end
    local function RestoreStyle() hovered = false; UpdateStyle() end
    button:HookScript("OnEnter", function() hovered = button:IsEnabled(); UpdateStyle() end)
    button:HookScript("OnLeave", RestoreStyle)
    button:HookScript("OnHide", RestoreStyle)
    button:HookScript("OnDisable", RestoreStyle)
    button:HookScript("OnEnable", UpdateStyle)
    UpdateStyle()
end
addon.StyleGoldPanelButton = StyleCheckLocationButton

local burgundyButtonFont, whisperButtonFont
function addon.CreateBurgundyPanelButton(parent, Label, text, font)
    if not font then
        if not burgundyButtonFont then
            burgundyButtonFont = CreateFont("LFGHowItShouldBeBurgundyButtonFont")
            burgundyButtonFont:CopyFontObject(GameFontNormalSmall)
            burgundyButtonFont:SetTextColor(unpack(theme and theme.accent or { 0.95, 0.81, 0.51 }))
        end
        font = burgundyButtonFont
    end
    local button, label, paper = MakePanelButton(parent, Label, text, nil, font)
    SetPanelButtonPaper(paper, CreateColor(0.28, 0.055, 0.045, 1), CreateColor(0.52, 0.115, 0.085, 1), true)
    label:SetTextColor(unpack(theme and theme.buttonText or { 0.95, 0.81, 0.51 }))
    -- Center the visible glyphs, accounting for the font's asymmetric bounds.
    label:SetPoint("TOPLEFT", button, "TOPLEFT", 5, 0.5)
    label:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 0.5)
    return button, label
end

function addon.CreateWhisperPanelButton(parent, Label)
    if not whisperButtonFont then
        whisperButtonFont = CreateFont("LFGHowItShouldBeWhispersFont")
        whisperButtonFont:CopyFontObject(GameFontNormal)
        whisperButtonFont:SetFontHeight(14)
        whisperButtonFont:SetTextColor(unpack(theme and theme.accent or { 0.95, 0.81, 0.51 }))
    end
    local button, label = addon.CreateBurgundyPanelButton(parent, Label, addon.Locale.Text("Whispers"), whisperButtonFont)
    label:SetPoint("TOPLEFT", button, "TOPLEFT", 5, 1.5)
    label:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 1.5)
    return button, label
end

function addon.CreateClosePanelButton(parent, Label)
    local button = addon.CreateBurgundyPanelButton(parent, Label, "")
    if addon.Gamepad then addon.Gamepad:RegisterControl(button, addon.Locale.Text("Close"), { closeButton = true }) end
    button:SetSize(26, 26)
    local cross = CreateFrame("Frame", nil, button)
    cross:SetSize(12, 12)
    cross:SetPoint("CENTER", button, "CENTER", 0.5, 0)
    for _, points in ipairs({ { -4, 4, 4, -4 }, { -4, -4, 4, 4 } }) do
        local line = cross:CreateLine(nil, "ARTWORK")
        line:SetThickness(1.8)
        line:SetColorTexture(unpack(theme and theme.buttonText or { 0.95, 0.81, 0.51, 1 }))
        line:SetStartPoint("CENTER", cross, points[1], points[2])
        line:SetEndPoint("CENTER", cross, points[3], points[4])
    end
    return button
end

local function MakeLocationCooldownBorder(button, onFinished)
    local inset, thickness, startX, startY
    local frame = CreateFrame("Frame", nil, button)
    frame:SetAllPoints(button)
    frame:SetFrameLevel(button:GetFrameLevel() + 3)
    frame:EnableMouse(false)
    local function Stroke()
        local texture = frame:CreateTexture(nil, "OVERLAY")
        texture:SetSnapToPixelGrid(false)
        texture:SetTexelSnappingBias(0)
        texture:SetColorTexture(unpack(theme and theme.accent or { 1, 0.82, 0.27, 1 }))
        texture:Hide()
        return texture
    end
    local segments = {}
    for index = 1, 8 do
        local curved = index % 2 == 0
        segments[index] = { curved = curved, stroke = not curved and Stroke() or nil, tiles = curved and {} or nil }
    end
    local spark = frame:CreateTexture(nil, "OVERLAY", nil, 1)
    spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    spark:SetSize(8, 8)
    spark:SetBlendMode("ADD")
    spark:SetVertexColor(unpack(theme and theme.iconTint or { 1, 0.91, 0.65, 0.95 }))
    if theme and theme.iconDesaturation then spark:SetDesaturation(theme.iconDesaturation) end
    local perimeter, progress, sparkX, sparkY, elapsed = 0, 0, nil, nil, 0

    local function Draw(value)
        progress = math.max(0, math.min(1, value))
        local distance, x, y = progress * perimeter, startX, startY
        for _, segment in ipairs(segments) do
            local filled = math.min(segment.length, distance)
            if segment.filled ~= filled then
                segment.filled = filled
                if segment.curved then
                    for index = 1, segment.tileCount do
                        local tile = segment.tiles[index]
                        local samples = tile.samples
                        local count = #samples
                        if filled <= 0 then
                            count = 0
                        elseif filled < segment.length then
                            -- Sample distances are sorted once during layout, never during animation.
                            local low, high = 1, count
                            while low <= high do
                                local middle = math.floor((low + high) / 2)
                                if samples[middle] <= filled then low = middle + 1 else high = middle - 1 end
                            end
                            count = high
                        end
                        local alpha = count / 64
                        if tile.alpha ~= alpha then
                            tile.alpha = alpha
                            tile.texture:SetAlpha(alpha)
                            tile.texture:SetShown(alpha > 0)
                        end
                    end
                elseif filled > 0 then
                    local endX, endY = segment.x + segment.dx * filled, segment.y + segment.dy * filled
                    if segment.vertical then
                        segment.stroke:SetPoint("TOPLEFT", frame, "TOPLEFT", segment.x - thickness / 2, math.max(segment.y, endY))
                        segment.stroke:SetSize(thickness, filled)
                    else
                        segment.stroke:SetPoint("TOPLEFT", frame, "TOPLEFT", math.min(segment.x, endX), segment.y + thickness / 2)
                        segment.stroke:SetSize(filled, thickness)
                    end
                    segment.stroke:Show()
                else
                    segment.stroke:Hide()
                end
            end
            if filled > 0 then
                if segment.curved then
                    local angle = segment.angle - filled / segment.radius
                    x, y = segment.cx + segment.radius * math.cos(angle), segment.cy + segment.radius * math.sin(angle)
                else
                    x, y = segment.x + segment.dx * filled, segment.y + segment.dy * filled
                end
            end
            distance = math.max(0, distance - segment.length)
        end
        if x ~= sparkX or y ~= sparkY then
            sparkX, sparkY = x, y
            spark:SetPoint("CENTER", frame, "TOPLEFT", x, y)
        end
    end

    local function Layout()
        thickness = PixelUtil.GetNearestPixelSize(0, button:GetEffectiveScale(), 1)
        inset = thickness / 2
        local width, height = math.max(1, button:GetWidth() - 2 * inset), math.max(1, button:GetHeight() - 2 * inset)
        local radius = math.min(3, width / 2, height / 2)
        local left, right, top, bottom = inset, inset + width, -inset, -inset - height
        startX, startY = left + radius, top
        -- Rasterize one quarter-ring into physical-pixel tiles. Tiny native Line
        -- regions can disappear in-game; full-pixel textures keep the curves visible.
        local outer, inner = radius + inset, math.max(0, radius - inset)
        local cells, corner = math.ceil(outer / thickness), {}
        for row = 0, cells - 1 do
            for column = 0, cells - 1 do
                local pixelX, pixelY = -outer + column * thickness, outer - row * thickness
                local samples = {}
                for sampleY = 0, 7 do
                    for sampleX = 0, 7 do
                        local x = pixelX + (sampleX + 0.5) * thickness / 8
                        local y = pixelY - (sampleY + 0.5) * thickness / 8
                        local squared = x * x + y * y
                        if x < 0 and y > 0 and squared >= inner * inner and squared <= outer * outer then
                            samples[#samples + 1] = radius * math.atan(y / -x)
                        end
                    end
                end
                if #samples > 0 then
                    table.sort(samples)
                    corner[#corner + 1] = { x = pixelX, y = pixelY, samples = samples }
                end
            end
        end
        local index, x, y = 0, startX, startY
        perimeter = 0
        local function Straight(endX, endY)
            index = index + 1
            local segment = segments[index]
            local dx, dy = endX - x, endY - y
            segment.vertical = math.abs(dy) > math.abs(dx)
            segment.length = math.sqrt(dx * dx + dy * dy)
            segment.x, segment.y = x, y
            segment.dx, segment.dy = 0, 0
            if segment.length > 0 then segment.dx, segment.dy = dx / segment.length, dy / segment.length end
            segment.filled = nil
            perimeter = perimeter + segment.length
            x, y = endX, endY
        end
        local function Corner(centerX, centerY, angle, rotation)
            index = index + 1
            local segment = segments[index]
            segment.cx, segment.cy, segment.angle, segment.radius = centerX, centerY, angle, radius
            segment.length, segment.filled, segment.tileCount = radius * math.pi / 2, nil, #corner
            for tileIndex, pixel in ipairs(corner) do
                local tile = segment.tiles[tileIndex]
                if not tile then tile = { texture = Stroke() }; segment.tiles[tileIndex] = tile end
                tile.samples, tile.alpha = pixel.samples, nil
                local px, py = pixel.x, pixel.y
                if rotation == 1 then px, py = py - thickness, -px
                elseif rotation == 2 then px, py = -px - thickness, -py + thickness
                elseif rotation == 3 then px, py = -py, px + thickness end
                tile.texture:SetPoint("TOPLEFT", frame, "TOPLEFT", centerX + px, centerY + py)
                tile.texture:SetSize(thickness, thickness)
            end
            for tileIndex = #corner + 1, #segment.tiles do segment.tiles[tileIndex].texture:Hide() end
            perimeter = perimeter + segment.length
            x, y = centerX + radius * math.cos(angle - math.pi / 2), centerY + radius * math.sin(angle - math.pi / 2)
        end
        -- Clockwise from the top-left curve: across, down, left, then back up.
        Straight(right - radius, top)
        Corner(right - radius, top - radius, math.pi / 2, 1)
        Straight(right, bottom + radius)
        Corner(right - radius, bottom + radius, 0, 2)
        Straight(left + radius, bottom)
        Corner(left + radius, bottom + radius, -math.pi / 2, 3)
        Straight(left, top - radius)
        Corner(left + radius, top - radius, math.pi, 0)
        Draw(progress)
    end

    function frame:Stop()
        self:SetScript("OnUpdate", nil)
        self.source, self.deadline, self.duration = nil, nil, nil
        elapsed = 0
        self:Hide()
    end

    local function Tick(self, delta)
        if not button:IsVisible() then self:Stop(); return end
        elapsed = elapsed + delta
        if elapsed < 1 / 30 then return end
        elapsed = 0
        local remaining = self.deadline - GetTime()
        if remaining <= 0 then
            self:SetScript("OnUpdate", nil)
            Draw(1)
            if onFinished then onFinished() else self:Refresh(self.source) end
        else
            Draw(1 - remaining / self.duration)
        end
    end

    function frame:Refresh(checks)
        if not checks or not button:IsVisible() or type(checks.GetCheckCooldown) ~= "function" then
            self:Stop()
            return
        end
        local remaining, duration = checks:GetCheckCooldown()
        if type(remaining) ~= "number" or type(duration) ~= "number" or duration <= 0 then
            self:Stop()
            return
        end
        self.source = checks
        if remaining > 0 then
            self.deadline, self.duration = GetTime() + remaining, duration
            Draw(1 - remaining / duration)
            spark:Show()
            self:Show()
            if not self:GetScript("OnUpdate") then
                elapsed = 0
                self:SetScript("OnUpdate", Tick)
            end
        elseif checks:GetCheckCountdown() then
            -- The throttle is over, but an outstanding WHO reply still blocks another check.
            self:SetScript("OnUpdate", nil)
            Draw(1)
            spark:Hide()
            self:Show()
        else
            self:Stop()
        end
    end

    frame:SetScript("OnSizeChanged", Layout)
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    frame:SetScript("OnEvent", Layout)
    frame:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        elapsed = 0
    end)
    Layout()
    frame:Hide()
    return frame
end

addon.CreateLocationCooldownBorder = MakeLocationCooldownBorder

local function MakeReplyTemplateButton(field)
    local button = CreateFrame("Button", nil, field)
    button:SetSize(REPLY_TEMPLATE_SIZE, REPLY_TEMPLATE_SIZE)
    button:SetPoint("RIGHT", field, "RIGHT", -5, 0)
    button:RegisterForClicks("LeftButtonUp")
    local icon = addon.Appearance:CreateJoinRequestIcon(button, 16)
    button.icon = icon
    addon.Appearance:AddContactFeedback(button, icon, 19 / 23)
    local function UpdateState()
        icon:SetAlpha(button:IsEnabled() and 1 or 0.35)
    end
    button:HookScript("OnEnable", UpdateState)
    button:HookScript("OnDisable", UpdateState)
    UpdateState()
    return button
end

local function MakeReplyBox(parent, Label, send, refresh, tooltip)
    local box = CreateFrame("Frame", nil, parent)
    box:SetPoint("BOTTOMLEFT", REPLY_OUTER_INSET, REPLY_OUTER_INSET)
    box:SetPoint("BOTTOMRIGHT", -REPLY_OUTER_INSET, REPLY_OUTER_INSET)
    box:SetHeight(REPLY_BOX_HEIGHT)
    box:Hide()

    local field = CreateFrame("Frame", nil, box)
    field:SetFrameLevel(box:GetFrameLevel() + 2)
    field:SetPoint("BOTTOMLEFT")
    field:SetPoint("BOTTOMRIGHT")
    field:SetHeight(REPLY_INPUT_HEIGHT)
    field:EnableMouse(true)
    local border = field:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(unpack(theme and theme.inputBorder or { 0.52, 0.41, 0.30, 1 }))
    local fill = field:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(unpack(theme and theme.input or { 0.055, 0.045, 0.037, 1 }))

    local inputScroll = CreateFrame("ScrollFrame", nil, field)
    inputScroll:SetPoint("TOPLEFT", 8, -5)
    inputScroll:SetPoint("BOTTOMRIGHT", -REPLY_TEMPLATE_TEXT_INSET, 5)
    inputScroll:SetClipsChildren(true)
    inputScroll:EnableMouse(true)
    local input = CreateFrame("EditBox", nil, inputScroll)
    -- Native multiline EditBoxes expand their height to fit wrapped text.
    input:SetSize(1, 1)
    input:SetPoint("TOPLEFT")
    input:SetFontObject(addon.Locale.Font(LFGEnhancedTextFont or GameFontHighlight))
    if theme and theme.text then input:SetTextColor(unpack(theme.text)) end
    input:SetMultiLine(true)
    input:SetAutoFocus(false)
    input:SetMaxBytes(255)
    input:SetTextInsets(0, 0, 0, 0)
    input:EnableMouse(true)
    inputScroll:SetScrollChild(input)

    local placeholder = Label(field, addon.Locale.Text("Reply…"))
    placeholder:SetPoint("TOPLEFT", 8, -5)
    placeholder:SetPoint("TOPRIGHT", -REPLY_TEMPLATE_TEXT_INSET, -5)
    placeholder:SetHeight(16)
    placeholder:SetJustifyH("LEFT")
    placeholder:SetJustifyV("TOP")
    placeholder:SetTextColor(unpack(theme and theme.muted or { 0.67, 0.61, 0.54 }))
    placeholder:SetWordWrap(false)
    placeholder:SetMaxLines(1)

    local templateButton = MakeReplyTemplateButton(field)

    local status = Label(box, "", "GameFontHighlightSmall")
    local statusOffset = 1
    status:SetPoint("BOTTOMLEFT", field, "TOPLEFT", 0, statusOffset)
    status:SetPoint("BOTTOMRIGHT", field, "TOPRIGHT", 0, statusOffset)
    status:SetHeight(REPLY_STATUS_HEIGHT)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    status:SetMaxLines(1)
    status:Hide()

    local cursorTop, cursorHeight, inputWidth = 0, 16
    local function SetInputScroll(value)
        local maximum = math.max(0, inputScroll:GetVerticalScrollRange())
        local offset = math.max(0, math.min(maximum, value))
        if inputScroll:GetVerticalScroll() ~= offset then inputScroll:SetVerticalScroll(offset) end
    end
    local function FollowCursor()
        local height = inputScroll:GetHeight()
        local offset = inputScroll:GetVerticalScroll()
        if input:HasFocus() and height > 0 then
            if cursorTop < offset then offset = cursorTop
            elseif cursorTop + cursorHeight > offset + height then offset = cursorTop + cursorHeight - height end
        end
        SetInputScroll(offset)
    end
    local function FinishInputLayout(self)
        self:SetScript("OnUpdate", nil)
        self:UpdateScrollChildRect()
        FollowCursor()
    end
    local function QueueInputLayout()
        if not inputScroll:GetScript("OnUpdate") then inputScroll:SetScript("OnUpdate", FinishInputLayout) end
    end
    local function LayoutInput()
        local width = math.max(1, inputScroll:GetWidth())
        if inputWidth ~= width then inputWidth = width; input:SetWidth(width) end
        QueueInputLayout()
    end
    inputScroll:SetScript("OnSizeChanged", LayoutInput)
    inputScroll:SetScript("OnShow", LayoutInput)
    inputScroll:SetScript("OnScrollRangeChanged", FollowCursor)
    input:SetScript("OnCursorChanged", function(_, _, y, _, height)
        cursorTop = math.max(0, -(addon.Filters.Readable(y, "number") or 0))
        cursorHeight = math.max(1, addon.Filters.Readable(height, "number") or 16)
        FollowCursor()
        QueueInputLayout()
    end)
    input:SetScript("OnEditFocusGained", QueueInputLayout)
    local function Wheel(_, delta)
        SetInputScroll(inputScroll:GetVerticalScroll() - delta * 16)
    end
    inputScroll:EnableMouseWheel(true)
    inputScroll:SetScript("OnMouseWheel", Wheel)
    input:EnableMouseWheel(true)
    input:SetScript("OnMouseWheel", Wheel)
    local function FocusField(_, mouseButton)
        if mouseButton == "LeftButton" and input:IsEnabled() then
            input:SetFocus()
            input:SetCursorPosition(#input:GetText())
        end
    end
    field:SetScript("OnMouseDown", FocusField)
    inputScroll:SetScript("OnMouseDown", FocusField)
    LayoutInput()
    local conversation, drafts, pendingReplies = nil, {}, {}
    local hideTemplateTooltip
    if tooltip then
        hideTemplateTooltip = function()
            if tooltip:IsOwned(templateButton) then tooltip:Hide() end
        end
        templateButton:HookScript("OnEnter", function(self)
            tooltip:SetOwner(self, "ANCHOR_TOP")
            local group = conversation and conversation.isGroup
            local shared = addon.RequestWhisperTooltip
            tooltip:SetText(addon.Locale.Text(group and shared.title or "Use your custom whisper"), NORMAL_FONT_COLOR:GetRGB())
            tooltip:AddLine(addon.Locale.Text(group and shared.text or "Fill the chat box with your custom whisper. You can edit it before sending."), 0.86, 0.86, 0.86, true)
            tooltip:Show()
        end)
        templateButton:HookScript("OnLeave", hideTemplateTooltip)
        templateButton:HookScript("OnHide", hideTemplateTooltip)
        templateButton:HookScript("OnDisable", hideTemplateTooltip)
    end

    local function TemplateBuilder()
        local requests = addon.Requests
        return requests and requests[conversation and conversation.isGroup and "BuildMessage" or "BuildRecruitMessage"]
    end
    local function UpdateTemplateButton()
        local builder = TemplateBuilder()
        templateButton:SetEnabled(conversation ~= nil and input:IsEnabled()
            and not pendingReplies[ConversationID(conversation)] and type(builder) == "function")
    end
    local function Trim(text)
        -- Visual wrapping leaves text untouched; pasted hard line breaks cannot
        -- be sent in a single whisper and use the same normalization on confirm.
        return (text:gsub("[\r\n]+", " "):match("^%s*(.-)%s*$"))
    end
    local function Status(text, failed)
        UpdateTemplateButton()
        status:SetText(text or "")
        status:SetShown(text ~= nil)
        if failed then
            status:SetTextColor(unpack(theme and theme.negative or { 1, 0.55, 0.43 }))
        else
            status:SetTextColor(unpack(theme and theme.muted or { 0.76, 0.70, 0.62 }))
        end
    end
    local function SetText(text)
        input:SetText(text)
        inputScroll:SetVerticalScroll(0)
        placeholder:SetShown(text == "")
        QueueInputLayout()
    end

    templateButton:SetScript("OnClick", function()
        if hideTemplateTooltip then hideTemplateTooltip() end
        if not conversation or not input:IsEnabled() then return end
        local id = ConversationID(conversation)
        if pendingReplies[id] then return end
        local builder = TemplateBuilder()
        if type(builder) ~= "function" then Status(addon.Locale.Text("Invite message is unavailable."), true); return end
        addon.Appearance:PlayClickSound()
        local text, problem = builder(conversation)
        if not text then Status(problem or addon.Locale.Text("Couldn't prepare your invite message."), true); return end
        drafts[id] = text
        SetText(text)
        Status(nil)
        input:SetCursorPosition(#text)
        input:SetFocus()
    end)
    UpdateTemplateButton()

    input:SetScript("OnMouseDown", function(self)
        self:SetFocus()
    end)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    input:SetScript("OnHide", function(self)
        self:ClearFocus()
        inputScroll:SetScript("OnUpdate", nil)
    end)
    input:SetScript("OnTextChanged", function(self, byUser)
        local text = self:GetText()
        placeholder:SetShown(text == "")
        inputScroll:UpdateScrollChildRect()
        QueueInputLayout()
        if byUser and conversation then
            local id = ConversationID(conversation)
            drafts[id] = text ~= "" and text or nil
            if not pendingReplies[id] then
                Status(nil)
            end
        end
    end)
    input:SetScript("OnEnterPressed", function(self)
        if addon.TutorialPracticeMode then Status(addon.Locale.Text("Sending is disabled during the tutorial.")); return end
        if not conversation or not self:IsEnabled() then
            return
        end
        local text = Trim(self:GetText())
        if text == "" then
            self:ClearFocus()
            return
        end
        local id = ConversationID(conversation)
        if pendingReplies[id] then
            return
        end
        local pending = { text = text, bubble = { text = text:gsub("|", "||"), outgoing = true } }
        pendingReplies[id] = pending
        Status(addon.Locale.Text("Sending…"))
        local started, errorMessage = send(conversation, text)
        if pendingReplies[id] ~= pending then
            return
        end
        if not started then
            pendingReplies[id] = nil
            Status(errorMessage, true)
            return
        end
        refresh(id, true)
        pending.timer = C_Timer.NewTimer(6, function()
            pendingReplies[id] = nil
            if ConversationID(conversation) == id then
                Status(addon.Locale.Text("No send confirmation. Check chat."), true)
            end
            refresh(id)
        end)
    end)

    function box:SetConversation(entry)
        local previousID = ConversationID(conversation)
        local id = ConversationID(entry)
        conversation = entry
        if previousID ~= id then
            input:ClearFocus()
            SetText(drafts[id] or "")
            Status(pendingReplies[id] and addon.Locale.Text("Sending…") or nil)
        end
        local canReply = entry and entry.name and entry.name ~= ""
        input:SetEnabled(canReply == true)
        UpdateTemplateButton()
        placeholder:SetText(addon.Locale.Text(canReply and "Reply…" or "Reply unavailable"))
        self:SetShown(entry ~= nil)
    end

    function box:Confirm(id, message, cleaned)
        local pending = pendingReplies[id]
        if not pending or (pending.text ~= message and pending.text ~= cleaned) then
            return
        end
        pendingReplies[id] = nil
        if pending.timer then
            pending.timer:Cancel()
        end
        local viewing = ConversationID(conversation) == id
        if drafts[id] and Trim(drafts[id]) == pending.text then
            drafts[id] = nil
            if viewing then
                SetText("")
            end
        end
        if viewing then
            Status(nil)
        end
        return true
    end

    function box:GetPendingBubble(id)
        local pending = pendingReplies[id]
        return pending and pending.bubble
    end

    function box:Focus()
        if not input:IsVisible() or not input:IsEnabled() then
            return false
        end
        input:SetFocus()
        return true
    end

    function box:ForgetConversation(id)
        local pending = pendingReplies[id]
        if pending and pending.timer then
            pending.timer:Cancel()
        end
        pendingReplies[id], drafts[id] = nil, nil
        if ConversationID(conversation) == id then
            SetText("")
            Status(nil)
            refresh(id)
        end
    end
    box.input, box.templateButton = input, templateButton
    box.tutorialInputField = inputScroll
    if addon.Gamepad then
        addon.Gamepad:RegisterControl(input, addon.Locale.Text("Reply"), { send = true, focusFrame = field, context = function() return ConversationID(conversation) end })
        addon.Gamepad:RegisterControl(templateButton, addon.Locale.Text("Use custom invite message"))
        addon.Gamepad:SetNavigationRow(input, "conversation-reply", 1)
        addon.Gamepad:SetNavigationRow(templateButton, "conversation-reply", 2)
    end
    return box
end

local function MakeScrollViewport(parent, smoothWheel)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)

    local slider = CreateFrame("Slider", nil, parent)
    slider:SetOrientation("VERTICAL")
    slider:SetWidth(8)
    slider:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 3, -1)
    slider:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 3, 1)
    slider:SetMinMaxValues(0, 1)
    slider:SetValue(0)
    slider:EnableMouse(true)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetAtlas("!minimal-scrollbar-track-middle", false)
    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(8, 24)
    thumb:SetAtlas("minimal-scrollbar-small-thumb-middle", false)
    if theme and theme.scroll then thumb:SetVertexColor(unpack(theme.scroll)) end
    slider:SetThumbTexture(thumb)
    if smoothWheel then
        local wheelTarget, wheelMaximum, applyingWheel
        local function StopWheelScroll()
            if wheelTarget ~= nil then
                wheelTarget, wheelMaximum = nil, nil
                scroll:SetScript("OnUpdate", nil)
            end
        end
        local function AdvanceWheel(_, elapsed)
            local _, maximum = slider:GetMinMaxValues()
            if not scroll:IsVisible() or maximum ~= wheelMaximum then StopWheelScroll(); return end
            local value = slider:GetValue()
            local fraction = math.min(1, elapsed * 22)
            local nextValue = value + (wheelTarget - value) * fraction
            if fraction == 1 or math.abs(wheelTarget - nextValue) < 0.5 then
                nextValue = wheelTarget
                StopWheelScroll()
            end
            applyingWheel = true
            slider:SetValue(nextValue)
            applyingWheel = false
        end
        scroll.StopWheelScroll = StopWheelScroll
        slider:SetScript("OnValueChanged", function(_, value)
            if not applyingWheel then StopWheelScroll() end
            scroll:SetVerticalScroll(value)
        end)
        scroll:SetScript("OnMouseWheel", function(_, delta)
            if not scroll:IsVisible() then return end
            local _, maximum = slider:GetMinMaxValues()
            if wheelTarget and maximum ~= wheelMaximum then StopWheelScroll() end
            local value = slider:GetValue()
            local target = math.max(0, math.min(maximum, (wheelTarget or value) - delta * 34))
            if target == value then
                StopWheelScroll()
            else
                if wheelTarget == nil then scroll:SetScript("OnUpdate", AdvanceWheel) end
                wheelTarget, wheelMaximum = target, maximum
            end
        end)
        scroll:HookScript("OnHide", StopWheelScroll)
        slider:HookScript("OnMouseDown", StopWheelScroll)
    else
        slider:SetScript("OnValueChanged", function(_, value)
            scroll:SetVerticalScroll(value)
        end)
        scroll:SetScript("OnMouseWheel", function(_, delta)
            local _, maximum = slider:GetMinMaxValues()
            slider:SetValue(math.max(0, math.min(maximum, slider:GetValue() - delta * 34)))
        end)
    end

    return scroll, content, slider
end

local function SetScrollRange(scroll, slider, maximum, offset, resetScroll)
    local sameOffset
    if scroll.StopWheelScroll then
        local _, previousMaximum = slider:GetMinMaxValues()
        sameOffset = offset == slider:GetValue()
        if resetScroll or previousMaximum ~= maximum or not sameOffset then scroll:StopWheelScroll() end
    end
    scroll:UpdateScrollChildRect()
    slider:SetMinMaxValues(0, maximum)
    if not sameOffset then slider:SetValue(offset) end
    scroll:SetVerticalScroll(slider:GetValue())
    slider:SetShown(maximum > 0 and scroll:IsShown())
end

local function MakeBodyLabel(parent, Label, font)
    local label = Label(parent, "", font)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    label:SetWordWrap(true)
    return label
end

local function PlaceBodyLabel(label, parent, width, y, text, gap)
    local hasText = text and text ~= ""
    label:SetShown(hasText == true)
    if not hasText then
        return y
    end
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
    label:SetWidth(width)
    label:SetText(text)
    return y + math.max(16, label:GetStringHeight()) + gap
end

local function LocationText(areaName)
    return areaName and areaName ~= "" and areaName:gsub("|", "||") or nil
end

local function GroupLeaderName(group)
    local name = group.leader and group.leader.name
    return name and name ~= "" and name or group.name
end

local function LocationMemberKey(name)
    return addon.WhisperInbox:ConversationID(name)
end

local function IsOtherGroupMember(group, leaderName, member)
    local key = LocationMemberKey(member.name)
    return key ~= nil and member.isLeader ~= true and member ~= group.leader
        and key ~= LocationMemberKey(leaderName) and key ~= LocationMemberKey(group.name)
end

-- One cached-role priority for both the visible roster and location checks.
local rosterRoles = {
    { key = "TANK", icon = "tank" },
    { key = "HEALER", icon = "heal" },
    { key = "DAMAGER", icon = "dps" },
}

local function MemberRoleOrder(member)
    for index, role in ipairs(rosterRoles) do
        if member and member.roles and member.roles[role.key] then return index end
    end
    return #rosterRoles + 1
end

local function LocationRoleLess(left, right)
    if left.roleOrder ~= right.roleOrder then return left.roleOrder < right.roleOrder end
    return left.order < right.order
end

local function LocationMembers(group, sortByRole)
    local members, byKey, leaders = {}, {}, {}
    local function Leader(name)
        local key = LocationMemberKey(name)
        if key then leaders[key] = true end
    end
    Leader(GroupLeaderName(group))
    Leader(group.name)
    for _, member in ipairs(group.members or {}) do
        if member.isLeader or member == group.leader then Leader(member.name) end
    end
    for _, member in ipairs(group.members or {}) do
        local key = LocationMemberKey(member.name)
        if key and not leaders[key] and not byKey[key] then
            local target = { key = key, name = member.name, areaName = member.areaName }
            if sortByRole then target.roleOrder, target.order = MemberRoleOrder(member), #members + 1 end
            members[#members + 1], byKey[key] = target, target
        end
    end
    if sortByRole then table.sort(members, LocationRoleLess) end
    return members, byKey
end

local function NextLocationMember(group, checks, sortByRole)
    local oldest, oldestCheck, confirm, confirmCheck
    for _, member in ipairs(LocationMembers(group, sortByRole)) do
        local result = checks:Get(member.name)
        if not result then return member.name, member.areaName end
        local attemptedAt = result.attemptedAt or result.checkedAt or 0
        if result.needsZoneCheck and (not confirmCheck or attemptedAt < confirmCheck) then
            confirm, confirmCheck = member, attemptedAt
        end
        if not oldestCheck or attemptedAt < oldestCheck then
            oldest, oldestCheck = member, attemptedAt
        end
    end
    local nextMember = confirm or oldest
    return nextMember and nextMember.name, nextMember and nextMember.areaName
end

addon.NextLocationMember = NextLocationMember

local function CheckedAgo(checkedAt, now)
    local elapsed = math.max(0, math.floor(now - checkedAt))
    if elapsed < 60 then
        return addon.Locale.Format("%d sec ago", elapsed)
    elseif elapsed < 3600 then
        return addon.Locale.Format("%d min ago", math.floor(elapsed / 60))
    end
    return addon.Locale.Format("%d hr ago", math.floor(elapsed / 3600))
end

local function MakeRosterLabel(row, Label, font)
    local label = Label(row, "", font)
    label:SetWordWrap(false)
    label:SetMaxLines(1)
    return label
end

local function DistanceLabel(proximity)
    if proximity.atDungeon then return "D" end
    if proximity.status == "otherContinent" then return "DC" end
    if proximity.maxZoneSteps and proximity.maxZoneSteps ~= proximity.zoneSteps then return "?" end
    return proximity.zoneSteps or "?"
end

local function SetProximityIcon(texture, proximity, colorblind, labelPosition)
    local textOnly = colorblind and labelPosition == "CENTER"
    texture:SetShown(proximity ~= nil and not textOnly)
    local label = texture.distanceLabel
    if label and (not proximity or not colorblind) then label:Hide() end
    if not proximity then return 0 end
    local atDungeon = not colorblind and proximity.status == "near" and proximity.atDungeon == true
    local size = atDungeon and DUNGEON_ICON_SIZE or PROXIMITY_DOT_SIZE
    texture:SetSize(size, size)
    local color = colorblind and proximity.atDungeon and PROXIMITY_COLORS.atDungeon
        or PROXIMITY_COLORS[proximity.status] or PROXIMITY_COLORS.unknown
    if atDungeon then
        texture:SetTexture(DUNGEON_ICON_TEXTURE, "CLAMP", "CLAMP", "TRILINEAR")
        texture:SetVertexColor(1, 1, 1)
    elseif not textOnly then
        texture:SetAtlas("CircleMask", false, "TRILINEAR")
        texture:SetVertexColor(color[1], color[2], color[3])
    end
    if colorblind then
        if not label then
            label = texture:GetParent():CreateFontString(nil, "OVERLAY", textOnly and "LFGEnhancedTextFont" or LOCATION_FONT)
            if textOnly then
                label:SetPoint("CENTER", texture, "CENTER")
            elseif labelPosition == "LEFT" then
                label:SetPoint("RIGHT", texture, "LEFT", -3, 0)
            else
                label:SetPoint("LEFT", texture, "RIGHT", 3, 0)
            end
            label:SetTextColor(1, 1, 1)
            texture.distanceLabel = label
        end
        if textOnly then label:SetTextColor(color[1], color[2], color[3]) end
        label:SetText(DistanceLabel(proximity))
        label:Show()
        -- Reserve space for DC even if a later location update changes the label.
        size = size + 3 + 20
    end
    return size + PROXIMITY_DOT_GAP
end

-- Shared presentation for list-row and detail-panel proximity indicators.
addon.SetActivityProximityIcon = SetProximityIcon


function addon.ActivityProximityMarkup(proximity)
    if proximity.status == "near" and proximity.atDungeon then
        return "|T" .. DUNGEON_ICON_TEXTURE .. ":14:14|t"
    end
    local color = PROXIMITY_COLORS[proximity.status] or PROXIMITY_COLORS.unknown
    return ("|cff%02x%02x%02x|A:CircleMask:8:8|a|r"):format(
        math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5))
end

function addon.GetActivityProximityLegendEntries()
    local entries = {}
    for _, entry in ipairs({
        { status = "near", atDungeon = true, label = "In dungeon or at entrance", short = "At dungeon" },
        { status = "near", label = "Same zone as dungeon", short = "Same zone" },
        { status = "nearby", label = "1-3 zones away", short = "1–3 zones" },
        { status = "far", label = "4+ zones away", short = "4+ zones" },
        { status = "otherContinent", label = "Different continent", short = "Other continent" },
        { status = "unknown", label = "Distance unknown", short = "Unknown" },
    }) do
        local color = entry.atDungeon and { 1, 1, 1 } or PROXIMITY_COLORS[entry.status]
        entry.color = { color[1], color[2], color[3] }
        entry.label, entry.short = addon.Locale.Text(entry.label), addon.Locale.Text(entry.short)
        entries[#entries + 1] = entry
    end
    return entries
end

function addon.AddActivityProximityLegendToTooltip(tooltip)
    for _, entry in ipairs(addon.GetActivityProximityLegendEntries()) do
        tooltip:AddLine(entry.label, 0.86, 0.86, 0.86, true)
        local color = entry.color
        local size = entry.atDungeon and 14 or 8
        tooltip:AddTexture(entry.atDungeon and DUNGEON_ICON_TEXTURE or "CircleMask", {
            width = size, height = size,
            vertexColor = { r = color[1], g = color[2], b = color[3], a = 1 },
        })
    end
end

function addon.GetActivityProximityLegend(compact)
    local guide = {}
    for index, entry in ipairs(addon.GetActivityProximityLegendEntries()) do
        local entryText = addon.ActivityProximityMarkup(entry) .. "  " .. (compact and entry.short or entry.label)
        if compact and index % 2 == 0 then guide[#guide] = guide[#guide] .. "    " .. entryText
        else guide[#guide + 1] = entryText end
    end
    return table.concat(guide, "\n")
end

local function MakeSoloLocation(parent, options)
    local row = CreateFrame("Frame", nil, parent)
    local label = MakeRosterLabel(row, options.label)
    label:SetPoint("LEFT")
    -- Right justification keeps the visible end beside the icon when truncated.
    -- A short label gets its natural width, so it still starts at the left inset.
    label:SetJustifyH("RIGHT")
    label:SetJustifyV("MIDDLE")
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("LEFT", label, "RIGHT", PROXIMITY_DOT_GAP, 0)
    icon:SetSnapToPixelGrid(false)
    icon:SetTexelSnappingBias(0)
    icon:Hide()
    local prefix = NORMAL_FONT_COLOR:WrapTextInColorCode((LOCATION or addon.Locale.Text("Location")) .. ":")
    local tooltip = options.tooltip
    local function ShowLocation()
        if not row.area then return end
        tooltip:SetOwner(row, "ANCHOR_CURSOR_RIGHT")
        tooltip:SetText(row.name or addon.Locale.Text("Location"), NORMAL_FONT_COLOR:GetRGB())
        tooltip:AddLine(row.area, 0.94, 0.89, 0.80, true)
        if row.proximity then
            local color = PROXIMITY_COLORS[row.proximity.status] or PROXIMITY_COLORS.unknown
            tooltip:AddLine(row.proximity.label, color[1], color[2], color[3], true)
        end
        tooltip:Show()
    end
    local function HideLocation()
        if tooltip:IsOwned(row) then tooltip:Hide() end
    end
    row:EnableMouse(true)
    row:SetScript("OnEnter", ShowLocation)
    row:SetScript("OnLeave", HideLocation)
    row:SetScript("OnHide", HideLocation)
    row:Hide()

    return function(entry, width, y, hidden)
        local area = entry and not hidden and (entry.areaName or (entry.leader and entry.leader.areaName))
        row.area = area and LocationText(area) or nil
        row.name = entry and entry.name
        row.proximity = row.area and addon.ActivityProximity:Get(area,
            entry.activityIDs, entry.activities or { entry.activity }) or nil
        local iconWidth = SetProximityIcon(icon, row.proximity, row.proximity and addon.Appearance:IsColorblind())
        row:SetShown(row.area ~= nil)
        if not row.area then HideLocation(); return y end
        label:SetText(prefix .. " " .. row.area)
        local available = math.max(1, width - iconWidth)
        label:SetWidth(math.min(available, math.ceil(label:GetUnboundedStringWidth())))
        local height = math.max(16, label:GetStringHeight())
        label:SetHeight(height)
        row:SetSize(width, height)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
        if tooltip:IsOwned(row) then ShowLocation() end
        return y + height + 6
    end, row
end

function addon.GroupRosterClassColor(class)
    if theme and theme.classColors then
        local muted = class and theme.classColors[class]
        if muted then return muted.r, muted.g, muted.b end
        return theme.heading[1], theme.heading[2], theme.heading[3]
    end
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color then return color.r, color.g, color.b end
    return NORMAL_FONT_COLOR:GetRGB()
end

function addon.GroupRosterMemberDetails(member, level, classIconSize)
    local text = level and level > 0 and tostring(level) or ""
    local appearance = addon.Appearance
    if not member or not appearance then return text end
    if classIconSize == nil then classIconSize = appearance:IsColorblind() and 16 end
    if classIconSize then
        local icon = appearance:ClassIconMarkup(member.class, classIconSize)
        if icon and icon ~= "" then text = text .. (text ~= "" and " " or "") .. icon end
    end
    if member.roles then
        for _, role in ipairs(rosterRoles) do
            if member.roles[role.key] then
                local gap = text ~= "" and " " or ""
                text = text .. gap .. appearance:RoleMarkup(role.icon, 16, false)
            end
        end
    end
    return text
end

local function ListingTooltipField(value, key, kind)
    local read = addon.Filters.Readable
    value = read(value, "table")
    if not value then return nil end
    local ok, result = pcall(function() return value[key] end)
    if ok then return read(result, kind) end
end

local function ListingTooltipText(value)
    value = addon.Filters.Readable(value, "string")
    return value and value:find("%S") and value or nil
end

local function ListingTooltipValues(values, kind)
    local result = {}
    for _, value in ipairs(addon.Filters.Readable(values, "table") or {}) do
        value = addon.Filters.Readable(value, kind)
        if value then result[#result + 1] = value end
    end
    return result
end

local function ListingCompletedEncounters(entry, activityIDs)
    if #activityIDs ~= 1 or ListingTooltipField(entry, "isWhisper", "boolean") == true
        or ListingTooltipField(entry, "isDelisted", "boolean") == true then return end
    -- Use the same completed-encounter data and single-activity rule as
    -- Blizzard's tooltip. Nothing is tracked or queried in the background.
    local encounters = addon.Filters.GetCompletedEncounters(ListingTooltipField(entry, "id", "number"))
    if encounters then
        local names = {}
        for _, name in ipairs(ListingTooltipValues(encounters, "string")) do
            if ListingTooltipText(name) then names[#names + 1] = name end
        end
        return names
    end
end

function addon.PopulateListingTooltip(tooltip, entry)
    if not tooltip or type(tooltip.ClearLines) ~= "function" or type(tooltip.SetText) ~= "function"
        or type(tooltip.AddDoubleLine) ~= "function" or type(tooltip.AddTexture) ~= "function" then return false end
    tooltip:ClearLines()
    entry = addon.Filters.Readable(entry, "table")
    if not entry then return false end

    local field, text = ListingTooltipField, ListingTooltipText
    local leader = field(entry, "leader", "table")
    local name = text(field(leader, "name", "string")) or text(field(entry, "name", "string"))
    local matching, flagged
    for _, member in ipairs(field(entry, "members", "table") or {}) do
        local memberName = text(field(member, "name", "string"))
        if memberName and name and memberName:lower() == name:lower() then matching = member; break end
        if field(member, "isLeader", "boolean") == true then flagged = member end
    end
    matching = matching or flagged
    leader = leader or matching
    tooltip:SetText(addon.Locale.Text("Player location"), NORMAL_FONT_COLOR:GetRGB())

    local area = text(field(leader, "areaName", "string")) or text(field(matching, "areaName", "string"))
        or text(field(entry, "areaName", "string"))
    local activityIDs = ListingTooltipValues(field(entry, "activityIDs", "table"), "number")
    local activityNames = ListingTooltipValues(field(entry, "activities", "table"), "string")
    if #activityNames == 0 then
        local activity = text(field(entry, "activity", "string"))
        if activity then activityNames[1] = activity end
    end
    local proximity
    local provider = addon.ActivityProximity
    if provider and type(provider.Get) == "function" then
        local ok, value = pcall(provider.Get, provider, area, activityIDs, activityNames)
        if ok then proximity = addon.Filters.Readable(value, "table") end
    end
    local status = field(proximity, "status", "string")
    local atDungeon = status == "near" and field(proximity, "atDungeon", "boolean") == true
    local color = atDungeon and { 1, 1, 1 } or PROXIMITY_COLORS[status] or PROXIMITY_COLORS.unknown
    tooltip:AddDoubleLine(area and LocationText(area) or addon.Locale.Text("Unknown"),
        text(field(proximity, "label", "string")) or addon.Locale.Text("Zone distance unknown"),
        0.86, 0.86, 0.86, 0.86, 0.86, 0.86)
    local size = atDungeon and 14 or 8
    tooltip:AddTexture(atDungeon and DUNGEON_ICON_TEXTURE or "CircleMask", {
        width = size, height = size,
        region = Enum.TooltipTextureRelativeRegion.RightLine,
        anchor = Enum.TooltipTextureAnchor.LeftCenter,
        margin = { left = 6, right = 6 },
        vertexColor = { r = color[1], g = color[2], b = color[3], a = 1 },
    })
    local completed = ListingCompletedEncounters(entry, activityIDs)
    if completed and #completed > 0 then
        tooltip:AddLine(" ")
        tooltip:AddLine(addon.Locale.Format("Bosses defeated: %d", #completed), 1, 0.82, 0)
        for _, name in ipairs(completed) do
            tooltip:AddLine(name:gsub("|", "||"), 1, 0.2, 0.2, true)
        end
    end
    if field(entry, "isDelisted", "boolean") == true and field(entry, "isWhisper", "boolean") ~= true then
        tooltip:AddLine(" ")
        tooltip:AddLine(addon.Locale.Text("Delisted"), 0.6, 0.6, 0.6)
    end
    if text(field(entry, "name", "string")) and field(entry, "isWhisper", "boolean") ~= true
        and field(entry, "isPreview", "boolean") ~= true and field(entry, "isDelisted", "boolean") ~= true then
        tooltip:AddLine(" ")
        if field(entry, "hasSelf", "boolean") ~= true then
            local group = field(entry, "isGroup", "boolean")
            if group == true then
                tooltip:AddLine(addon.Locale.Text("Shift + click to request invite"), 1, 0.82, 0)
            elseif group == false then
                local state = type(addon.GetBrowseActionState) == "function" and addon.GetBrowseActionState()
                local hint = "Shift + click for custom invite"
                if state and state.inviteMode == "suggest" then
                    hint = "Shift + click to suggest invite"
                elseif addon.Options and addon.Options.IsFeatureEnabled and not addon.Options:IsFeatureEnabled("inviteWhisper") then
                    hint = "Shift + click for invite"
                end
                tooltip:AddLine(addon.Locale.Text(hint), 1, 0.82, 0)
            end
            local options = addon.Options
            local modifier = options and type(options.GetHideListingModifier) == "function"
                and options:GetHideListingModifier() or "CTRL"
            if modifier == "CTRL" then
                tooltip:AddLine(addon.Locale.Text("Ctrl + click to hide listing"), 0.6, 0.6, 0.6)
            elseif modifier == "ALT" then
                tooltip:AddLine(addon.Locale.Text("Alt + click to hide listing"), 0.6, 0.6, 0.6)
            end
        end
        tooltip:AddLine(addon.Locale.Text("Right click for more options"), 0.6, 0.6, 0.6)
    end
    return true
end

local function RosterWhisperTarget(name)
    if addon.TutorialPracticeMode or type(ChatFrame_SendTell) ~= "function" then return end
    local read, inbox = addon.Filters.Readable, addon.WhisperInbox
    name = read(name, "string")
    if not name or not name:find("%S") or not inbox then return end
    local target = inbox:ContactTarget(name)
    if not target or not target:find("%S") then return end
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if type(locked) == "function" then
        local ok, value = pcall(locked)
        if not ok or read(value, "boolean") ~= false then return end
    end
    -- Only an explicit menu action reads our identity; never query per row.
    local ownName = UnitFullName or UnitName
    if type(ownName) == "function" then
        local ok, player, realm = pcall(ownName, "player")
        player, realm = ok and read(player, "string"), read(realm, "string")
        if player and player ~= "" then
            local ownTarget = realm and realm ~= "" and player .. "-" .. realm or player
            if inbox:ConversationID(target) == inbox:ConversationID(ownTarget) then return end
        end
    end
    return target
end

local function RosterMemberMenu(row, button)
    if button ~= "RightButton" or not row:IsVisible() or not MenuUtil
        or type(MenuUtil.CreateContextMenu) ~= "function" then return end
    local target = RosterWhisperTarget(row.whisperName)
    if not target then return end
    local revision = row.whisperRevision
    MenuUtil.CreateContextMenu(row, function(_, root)
        addon.Locale.MenuText(root:CreateButton(addon.Locale.Text("Whisper"), function()
            if row:IsVisible() and row.whisperRevision == revision then
                local current = RosterWhisperTarget(row.whisperName)
                if current == target then ChatFrame_SendTell(current) end
            end
        end))
    end)
end

local function MakeGroupRoster(parent, options, onMouseWheel, hideOverflow, sortByRole, showAllMembers, onRowCreated, onMemberMenu)
    -- Invites can arrive before Browse has created its fonts.
    for name, height in pairs({ LFGEnhancedTextFont = 14, LFGEnhancedListingActivityFont = 12 }) do
        if not _G[name] then
            local font = CreateFont(name)
            font:CopyFontObject(GameFontHighlight)
            font:SetFontHeight(height)
        end
    end
    local function RosterLabel(row, text, font)
        return options.label(row, text, font or "LFGEnhancedTextFont")
    end
    local tooltip = options.tooltip
    local function ShowMember(row)
        tooltip:SetOwner(row, "ANCHOR_CURSOR_RIGHT")
        local r, g, b = row.name:GetTextColor()
        tooltip:SetText(row.description, r, g, b)
        if row.area or row.checkedAt then
            tooltip:AddLine(row.lastKnown and (addon.Locale.Text("Last known: ") .. row.area) or row.area or addon.Locale.Text("Location unavailable"), 0.94, 0.89, 0.80, true)
        end
        if row.checkedAt then
            tooltip:AddLine(LOCATION_TIME_COLOR .. addon.Locale.Text(row.lastKnown and "Last check " or "Checked ") .. CheckedAgo(row.checkedAt, GetTime()) .. "|r")
        end
        if row.proximity then
            local proximity = row.proximity
            local color = PROXIMITY_COLORS[proximity.status] or PROXIMITY_COLORS.unknown
            tooltip:AddLine(proximity.label, color[1], color[2], color[3], true)
        end
        tooltip:Show()
    end

    local function HideMember(row)
        if tooltip:IsOwned(row) then
            tooltip:Hide()
        end
    end

    local members, status = {}, MakeBodyLabel(parent, RosterLabel)
    local roleMembers = sortByRole and { {}, {}, {}, {} }
    status:SetTextColor(unpack(theme and theme.muted or { 0.72, 0.66, 0.58 }))
    local function MakeMemberRow(index)
        local row = CreateFrame("Frame", nil, parent)
        row:SetHeight(ROSTER_ROW_HEIGHT)
        row.rosterHeight = ROSTER_ROW_HEIGHT
        row.name = MakeRosterLabel(row, RosterLabel)
        row.name:SetJustifyH("LEFT")
        row.name:SetPoint("LEFT")
        row.details = MakeRosterLabel(row, RosterLabel)
        row.details:SetJustifyH("LEFT")
        row.details:SetPoint("LEFT", row.name, "RIGHT", ROSTER_DETAILS_GAP, 0)
        row.location = MakeRosterLabel(row, RosterLabel, LOCATION_FONT)
        -- Truncated text can be narrower than its field. Keep its visible start
        -- beside the dot instead of right-justifying it away from the field edge.
        row.location:SetJustifyH("LEFT")
        row.location:SetPoint("RIGHT")
        row.location:SetTextColor(unpack(theme and theme.muted or { 0.76, 0.70, 0.61 }))
        row.proximityDot = row:CreateTexture(nil, "ARTWORK")
        row.proximityDot:SetSize(PROXIMITY_DOT_SIZE, PROXIMITY_DOT_SIZE)
        row.proximityDot:SetPoint("RIGHT", row.location, "LEFT", -PROXIMITY_DOT_GAP, 0)
        -- Use the native circle atlas directly, with smooth resampling at UI scales.
        row.proximityDot:SetAtlas("CircleMask", false, "TRILINEAR")
        row.proximityDot:SetSnapToPixelGrid(false)
        row.proximityDot:SetTexelSnappingBias(0)
        row.proximityDot:Hide()
        row:EnableMouse(true)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", onMouseWheel)
        row:SetScript("OnEnter", ShowMember)
        row:SetScript("OnLeave", HideMember)
        row:SetScript("OnHide", HideMember)
        row:Hide()
        members[index] = row
        if onRowCreated then onRowCreated(row) end
        if onMemberMenu then
            row:SetScript("OnMouseUp", function(owner, button)
                if button == "RightButton" then HideMember(owner); onMemberMenu(owner, button) end
            end)
            row:HookScript("OnHide", function(owner)
                owner.whisperName, owner.whisperGroup = nil, nil
                owner.whisperRevision = (owner.whisperRevision or 0) + 1
            end)
        end
        return row
    end
    for index = 1, MAX_VISIBLE_MEMBERS do MakeMemberRow(index) end

    return function(group, width, hideLocations, checks, classIconSize)
        parent:SetWidth(width)
        local rowHeight = classIconSize and COLORBLIND_RIGHT_ROSTER_ROW_HEIGHT or ROSTER_ROW_HEIGHT
        local y, named = 0, 0
        local function PlaceMember(name, member, isLeader)
            if not name or name == "" then
                return
            end
            named = named + 1
            local row = members[named]
            if not row and showAllMembers then row = MakeMemberRow(named) end
            if not row then
                return
            end
            if onMemberMenu and (row.whisperName ~= name or row.whisperGroup ~= group) then
                row.whisperName, row.whisperGroup = name, group
                row.whisperRevision = (row.whisperRevision or 0) + 1
            end

            local level = member and member.level or (isLeader and group.level or nil)
            local details = options.memberDetails(member, level, classIconSize)
            local r, g, b = options.classColor(member and member.class)
            row.name:SetTextColor(r, g, b)
            row.name:SetText(isLeader and LEADER_CROWN .. name or name)
            row.details:SetTextColor(r, g, b)
            row.details:SetText(details)
            row.details:SetShown(details ~= "")
            row.description = details ~= "" and name .. "  " .. details or name
            local detailsWidth = 0
            if details ~= "" then
                local textWidth = math.ceil(row.details:GetUnboundedStringWidth())
                row.details:SetWidth(textWidth)
                detailsWidth = textWidth + ROSTER_DETAILS_GAP
            end

            local check = not hideLocations and checks and not isLeader and checks:Get(name)
            row.checkedAt = check and (check.attemptedAt or check.checkedAt)
            local reportedArea = check and check.areaName
            if not reportedArea or reportedArea == "" then
                reportedArea = member and member.areaName
            end
            row.area = not hideLocations and LocationText(reportedArea)
            row.lastKnown = row.area and check and (check.lastKnown == true or not check.areaName or check.areaName == "") or nil
            local locationText = not hideLocations and (row.lastKnown and (addon.Locale.Text("Last known: ") .. row.area)
                or row.area or (row.checkedAt and addon.Locale.Text("Unavailable")))
            row.location:SetShown(locationText ~= nil and locationText ~= false)
            row.proximity = not hideLocations and (check or row.area)
                and addon.ActivityProximity:Get(reportedArea, group.activityIDs, group.activities or { group.activity }, check and check.zoneID) or nil
            row.location:ClearAllPoints()
            row.location:SetPoint("RIGHT")
            local dotWidth = SetProximityIcon(row.proximityDot, row.proximity, classIconSize, "LEFT")
            local nameWidth = width - detailsWidth - dotWidth
            local idealNameWidth = math.ceil(row.name:GetUnboundedStringWidth())
            if locationText then
                row.location:SetText(locationText)
                local available = math.max(2, nameWidth - ROSTER_ZONE_GAP)
                local preferredZone = math.max(available - idealNameWidth, math.floor(available * 0.44))
                if not row.area then
                    preferredZone = math.max(preferredZone, available - 24)
                end
                local zoneWidth = math.min(math.ceil(row.location:GetUnboundedStringWidth()), preferredZone)
                row.location:SetWidth(zoneWidth)
                nameWidth = available - zoneWidth
            end
            row.name:SetWidth(math.max(1, math.min(idealNameWidth, nameWidth)))
            if row.rosterHeight ~= rowHeight then
                row:SetHeight(rowHeight)
                row.rosterHeight = rowHeight
            end
            row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
            row:SetWidth(width)
            row:Show()
            if tooltip:IsOwned(row) then
                ShowMember(row)
            end
            y = y + rowHeight
        end

        if group then
            local leaderName = GroupLeaderName(group)
            if sortByRole then
                PlaceMember(leaderName, group.leader, true)
                for _, member in ipairs(group.members or {}) do
                    if IsOtherGroupMember(group, leaderName, member) then
                        local bucket = roleMembers[MemberRoleOrder(member)]
                        bucket[#bucket + 1] = member
                    end
                end
                for _, bucket in ipairs(roleMembers) do
                    for position, member in ipairs(bucket) do
                        PlaceMember(member.name, member, false)
                        bucket[position] = nil
                    end
                end
            else
                PlaceMember(leaderName, group.leader, true)
                for _, member in ipairs(group.members or {}) do
                    if IsOtherGroupMember(group, leaderName, member) then
                        PlaceMember(member.name, member, false)
                    end
                end
            end
        end
        for index = named + 1, #members do
            members[index]:Hide()
        end
        local note
        if group and named == 0 then
            note = addon.Locale.Text("Roster unavailable")
        elseif not hideOverflow and named > #members then
            note = addon.Locale.Format("+%d more players", named - #members)
        end
        return PlaceBodyLabel(status, parent, width, y, note, 3)
    end, members, status
end

addon.CreateGroupRoster = MakeGroupRoster
addon.GroupRosterRowHeight = ROSTER_ROW_HEIGHT

function addon.CreateBrowseSidePanel(parent)
    local drawer = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    drawer:SetFrameLevel(parent:GetFrameLevel() + 10)
    drawer:SetClampedToScreen(true)
    drawer:EnableMouse(true)
    drawer:Hide()

    local background = drawer:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(unpack(theme and theme.panel or DRAWER_BACKGROUND))
    drawer:SetBackdrop({ edgeFile = PANEL_BORDER_TEXTURE, edgeSize = 12 })
    drawer:SetBackdropBorderColor(unpack(theme and theme.border or PANEL_BORDER_COLOR))
    return drawer
end

local function MakeListingNoteCard(drawer, options)
    -- A sibling lets the whole card, including its text, sit behind the drawer.
    local card = addon.CreateBrowseSidePanel(drawer:GetParent())
    card:SetFrameLevel(drawer:GetFrameLevel() - 5)
    card:SetClampedToScreen(false)
    card:SetPoint("BOTTOMLEFT", drawer, "TOPLEFT", NOTE_CARD_INSET, -NOTE_CARD_OVERLAP)
    card:SetPoint("BOTTOMRIGHT", drawer, "TOPRIGHT", -NOTE_CARD_INSET, -NOTE_CARD_OVERLAP)
    local paper = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    paper:SetAllPoints()
    paper:SetColorTexture(unpack(theme and theme.card or NOTE_CARD_BACKGROUND))
    local heading = options.label(card, "Note", "GameFontNormal")
    heading:SetPoint("TOPLEFT", NOTE_CARD_PADDING, -8)
    heading:SetPoint("TOPRIGHT", -NOTE_CARD_PADDING, -8)
    heading:SetHeight(16)
    heading:SetJustifyH("CENTER")
    if theme and theme.heading then heading:SetTextColor(unpack(theme.heading)) end

    local scroll, content, slider = MakeScrollViewport(card)
    scroll:SetPoint("TOPLEFT", NOTE_CARD_PADDING, -NOTE_CARD_TEXT_TOP)
    local note = MakeBodyLabel(content, options.label)
    note:SetPoint("TOPLEFT")
    note:SetNonSpaceWrap(true)
    note:SetTextColor(unpack(theme and theme.text or { 0.94, 0.88, 0.77 }))

    -- The front window casts a soft shadow across the card's exposed lower edge.
    local shadow = card:CreateTexture(nil, "OVERLAY")
    shadow:SetPoint("BOTTOMLEFT", 3, NOTE_CARD_OVERLAP)
    shadow:SetPoint("BOTTOMRIGHT", -3, NOTE_CARD_OVERLAP)
    shadow:SetHeight(NOTE_CARD_SHADOW_HEIGHT)
    shadow:SetColorTexture(1, 1, 1, 1)
    shadow:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.60), CreateColor(0, 0, 0, 0))

    local noteText
    function card:RefreshNote(resetScroll)
        if not noteText then
            self:Hide()
        else
            local width = math.max(1, drawer:GetWidth() - 2 * NOTE_CARD_INSET
                - 2 * NOTE_CARD_PADDING - NOTE_CARD_SCROLL_INSET)
            note:SetWidth(width)
            local contentHeight = math.max(16, math.ceil(note:GetStringHeight()))
            local height = math.min(contentHeight, NOTE_CARD_MAX_HEIGHT - NOTE_CARD_TEXT_TOP - NOTE_CARD_PADDING)
            local exposedHeight = NOTE_CARD_TEXT_TOP + height + NOTE_CARD_PADDING
            self:SetHeight(exposedHeight + NOTE_CARD_OVERLAP)
            scroll:SetSize(width, height)
            content:SetSize(width, contentHeight)
            local maximum = math.max(0, contentHeight - height)
            local offset = resetScroll and 0 or math.min(slider:GetValue(), maximum)
            self:SetShown(drawer:IsShown())
            SetScrollRange(scroll, slider, maximum, offset)
        end
    end

    function card:SetNote(text, resetScroll)
        local changed = noteText ~= text
        noteText = text
        note:SetText(text or "")
        self:RefreshNote(resetScroll or changed)
    end

    drawer:HookScript("OnShow", function() card:RefreshNote(false) end)
    drawer:HookScript("OnHide", function() card:Hide() end)
    return card, scroll, content
end

function addon.StyleActivityTitle(label)
    local font = _G.LFGEnhancedActivityFont
    if not font then
        font = CreateFont("LFGEnhancedActivityFont")
        font:CopyFontObject(GameFontHighlightLarge)
        font:SetFontHeight(22)
    end
    label:SetFontObject(addon.Locale.Font(font))
    label:SetTextColor(unpack(theme and theme.heading or { 1, 0.89, 0.66 }))
end

local function MakeActivityTitle(parent, Label)
    local header = CreateFrame("Frame", nil, parent)
    header:EnableMouseMotion(true)
    local title = MakeBodyLabel(header, Label)
    title:SetPoint("TOPLEFT")
    title:SetMaxLines(2)
    addon.StyleActivityTitle(title)
    local fullText, hovered, tooltip, tooltipText
    local measuredText, naturalWidth, measuredFont, measuredHeight, measuredFlags, measuredScale

    local function ShowActivities()
        if not hovered or not fullText or fullText == "" or not header:IsVisible() then return end
        if not tooltip then
            tooltip = addon.CreateBrowseSidePanel(header)
            tooltip:EnableMouse(false)
            tooltip:SetFrameStrata("TOOLTIP")
            tooltip:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
            tooltipText = MakeBodyLabel(tooltip, Label)
            tooltipText:SetPoint("TOPLEFT", 10, -10)
            tooltipText:SetTextColor(unpack(theme and theme.text or { 0.94, 0.89, 0.80 }))
        end
        local font, height, flags = tooltipText:GetFont()
        local scale = tooltip:GetEffectiveScale()
        local textChanged = measuredText ~= fullText
        local changed = textChanged or measuredFont ~= font or measuredHeight ~= height
            or measuredFlags ~= flags or measuredScale ~= scale
        if textChanged then tooltipText:SetText(fullText) end
        if changed then
            naturalWidth = math.ceil(tooltipText:GetUnboundedStringWidth())
            measuredText, measuredFont, measuredHeight = fullText, font, height
            measuredFlags, measuredScale = flags, scale
        end
        local width = math.min(math.max(32, UIParent:GetWidth() - 24), naturalWidth + 20)
        if changed or tooltip:GetWidth() ~= width then
            tooltipText:SetWidth(math.max(1, width - 20))
            tooltip:SetSize(width, math.ceil(tooltipText:GetStringHeight()) + 20)
        end
        if not tooltip:IsShown() then tooltip:Show() end
    end

    local function HideActivities()
        hovered = false
        if tooltip then tooltip:Hide() end
    end
    header:SetScript("OnEnter", function() hovered = true; ShowActivities() end)
    header:SetScript("OnLeave", HideActivities)
    header:SetScript("OnHide", HideActivities)

    function header:SetActivity(summary, activities)
        if title:GetText() ~= summary then title:SetText(summary) end
        fullText = activities
        self:SetShown(summary ~= "")
        if hovered then ShowActivities() end
    end
    function header:Layout(width)
        self:SetWidth(width)
        title:SetWidth(width)
        self:SetHeight(math.max(22, title:GetStringHeight()))
    end
    if addon.Gamepad then
        addon.Gamepad:RegisterControl(header, addon.Locale.Text("Activities"), { navigationOnly = true })
        addon.Gamepad:SetNavigationRow(header, "conversation-activity", 1)
    end
    return header, title
end

function addon.CreateListingDetails(parent, options)
    local Label = options.label
    local drawer = addon.CreateBrowseSidePanel(parent)
    drawer:SetWidth(options.width)
    addon.Appearance:EnableNewPlayerFriendlyTooltipLinks(drawer)

    local close = addon.CreateClosePanelButton(drawer, Label)
    close:SetSize(32, 32)
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function(...)
        addon.Appearance:PlayClickSound()
        return options.onClose(...)
    end)

    local noteCard, noteScroll, noteContent = MakeListingNoteCard(drawer, options)

    function drawer:SetContainer(owner)
        if self:GetParent() == owner then return end
        local scale = self:GetEffectiveScale() / owner:GetEffectiveScale()
        self:SetParent(owner)
        self:SetScale(scale)
        noteCard:SetParent(owner)
        noteCard:SetScale(scale)
    end

    local detached, interaction, resize, cursorShown, dragSource
    local infoOnly, layoutHeight, fullHeight = false
    function drawer:IsInfoOnly() return infoOnly end
    local function ClearResizeCursor()
        if cursorShown then SetCursor(nil); cursorShown = nil end
    end
    local function PinPosition(left, top)
        drawer:ClearAllPoints()
        drawer:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
    local function StopInteraction()
        if not interaction then return end
        drawer:StopMovingOrSizing()
        interaction, dragSource = nil, nil
        local left, top = drawer:GetLeft(), drawer:GetTop()
        if left and top then
            PinPosition(left, top)
        end
        if addon.Gamepad then addon.Gamepad:QueueRefresh() end
    end
    local function ResizeLimits()
        local scale = UIParent:GetEffectiveScale() / drawer:GetEffectiveScale()
        local width = math.max(1, math.min(640, UIParent:GetWidth() * scale - 20))
        local height = math.max(1, math.min(900, UIParent:GetHeight() * scale - 20))
        return math.min(260, width), math.min(320, height), width, height
    end
    local function StartDrag(surface, button)
        if not detached or interaction or button ~= "LeftButton" then return end
        if addon.Gamepad then addon.Gamepad:UseMouse() end
        drawer:StartMoving()
        interaction, dragSource = "move", surface
    end
    local function DragSurfaceHidden(surface)
        if dragSource == surface then StopInteraction() end
    end
    local function DragSurface(surface)
        surface:RegisterForDrag("LeftButton")
        surface:SetScript("OnDragStart", StartDrag)
        surface:SetScript("OnDragStop", StopInteraction)
        if surface ~= drawer then surface:HookScript("OnHide", DragSurfaceHidden) end
    end
    DragSurface(drawer)
    drawer:HookScript("OnHide", function() ClearResizeCursor(); StopInteraction() end)

    function drawer:SetDetached(value)
        value = value == true
        if (detached == true) == value then return end
        ClearResizeCursor()
        StopInteraction()
        detached = value
        self:SetMovable(value)
        self:SetResizable(value and not infoOnly)
        if not value then
            self:SetContainer(parent)
            self:ClearAllPoints()
            if resize then resize:Hide() end
            return
        end
        local left, top, width, height = self:GetLeft(), self:GetTop(), self:GetWidth(), self:GetHeight()
        self:SetContainer(UIParent)
        self:ClearAllPoints()
        self:SetSize(width, height)
        if left and top then self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        else self:SetPoint("CENTER", UIParent, "CENTER") end
        if not resize then
            -- Create this input-only corner once, on the first opt-in.
            resize = CreateFrame("Frame", nil, self)
            resize:SetPoint("BOTTOMRIGHT", 3, -3)
            resize:SetSize(16, 16)
            resize:SetFrameLevel(self:GetFrameLevel() + 15)
            resize:EnableMouse(true)
            resize:RegisterForDrag("LeftButton")
            resize:SetScript("OnEnter", function()
                if detached and not cursorShown then SetCursor("UI_RESIZE_CURSOR"); cursorShown = true end
            end)
            resize:SetScript("OnLeave", ClearResizeCursor)
            resize:SetScript("OnHide", function() ClearResizeCursor(); StopInteraction() end)
            resize:SetScript("OnDragStart", function(_, button)
                if not detached or interaction or button ~= "LeftButton" then return end
                if addon.Gamepad then addon.Gamepad:UseMouse() end
                local x, y = self:GetLeft(), self:GetTop()
                if x and y then PinPosition(x, y) end
                self:SetResizeBounds(ResizeLimits())
                self:StartSizing("BOTTOMRIGHT", true)
                interaction = "resize"
            end)
            resize:SetScript("OnDragStop", StopInteraction)
            self.detachedResizeHandle = resize
        end
        resize:SetShown(not infoOnly)
    end

    local title = Label(drawer, "", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 11, -8)
    title:SetHeight(36)
    title:SetJustifyH("LEFT")
    title:SetJustifyV("TOP")
    title:SetMaxLines(2)

    local conversationActivity, conversationActivityText = MakeActivityTitle(drawer, Label)
    conversationActivity:SetPoint("TOPLEFT", 11, -44)

    local listingHeader = CreateFrame("Frame", nil, drawer)
    listingHeader:SetAllPoints()
    local rosterHeading = Label(listingHeader, "", "LFGEnhancedTextFont")
    rosterHeading:SetJustifyH("LEFT")
    rosterHeading:SetWordWrap(false)
    rosterHeading:SetHeight(18)
    rosterHeading:SetTextColor(unpack(theme and theme.heading or { 1, 0.82, 0 }))
    rosterHeading:Hide()
    local metadataScroll, metadataContent, metadataSlider = MakeScrollViewport(listingHeader, true)
    local LayoutConversationRoster, rosterRows, rosterStatus = addon.CreateGroupRoster(metadataContent, options, metadataScroll:GetScript("OnMouseWheel"), true, true, true, DragSurface, RosterMemberMenu)
    local groupFooter = CreateFrame("Frame", nil, listingHeader)
    local groupPlaystyle = MakeBodyLabel(groupFooter, Label)
    groupPlaystyle:SetPoint("LEFT")
    groupPlaystyle:SetJustifyV("MIDDLE")
    local checkLocation, checkLocationLabel, checkLocationPaper = addon.CreateWarmPanelButton(groupFooter, Label, addon.Locale.Text("Check Locations"))
    StyleCheckLocationButton(checkLocation, checkLocationLabel, checkLocationPaper)
    checkLocationLabel:SetPoint("TOPLEFT", checkLocation, "TOPLEFT", 4, 1)
    checkLocationLabel:SetPoint("BOTTOMRIGHT", checkLocation, "BOTTOMRIGHT", -4, 1)
    checkLocation:SetHeight(LOCATION_BUTTON_HEIGHT)
    checkLocation:SetPoint("RIGHT")

    groupFooter:Hide()

    local listing, locationTicker, locationChecks
    local function GetLocationGroup()
        local group = listing and not listing.isDelisted and ConversationGroup(listing)
        return locationChecks and group and not group.isDelisted and group or nil
    end
    local cooldownBorder
    local function UpdateLocationButton()
        if not checkLocation:IsShown() or not locationChecks then
            cooldownBorder:Stop()
            return
        end
        checkLocation:SetEnabled(locationChecks:CanCheck())
        cooldownBorder:Refresh(locationChecks)
    end
    cooldownBorder = MakeLocationCooldownBorder(checkLocation, UpdateLocationButton)

    checkLocation:SetScript("OnClick", function()
        local group = GetLocationGroup()
        if group and locationChecks:CanCheck() then
            local name, areaName = NextLocationMember(group, locationChecks, true)
            if name then
                addon.Appearance:PlayClickSound()
                locationChecks:Check(name, areaName)
                UpdateLocationButton()
            end
        end
    end)

    local reply = MakeReplyBox(drawer, Label, options.onReply, function(id, resetScroll)
        if ConversationID(listing) == id then
            drawer:RefreshConversation(resetScroll)
        end
    end, options.tooltip)

    local scroll, content, slider = MakeScrollViewport(drawer)
    scroll:SetPoint("TOPLEFT", 11, -50)
    scroll:SetPoint("BOTTOMRIGHT", -20, REPLY_SCROLL_INSET)

    local topShade = CreateFrame("Frame", nil, drawer)
    topShade:SetPoint("TOPLEFT", scroll, "TOPLEFT")
    topShade:SetPoint("TOPRIGHT", scroll, "TOPRIGHT")
    topShade:EnableMouse(false)
    topShade:SetHeight(CHAT_TOP_FADE_HEIGHT)
    topShade:SetFrameLevel(content:GetFrameLevel() + 3)
    local fade = topShade:CreateTexture(nil, "OVERLAY")
    fade:SetAllPoints()
    fade:SetColorTexture(1, 1, 1, 1)
    local r, g, b = unpack(theme and theme.panel or DRAWER_BACKGROUND)
    fade:SetGradient("VERTICAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, 1))
    topShade:Hide()
    slider:HookScript("OnValueChanged", function(_, value)
        topShade:SetShown(not infoOnly and value > 0)
    end)

    local emptyConversation = Label(content, addon.Locale.Text("No messages yet."))
    emptyConversation:SetTextColor(unpack(theme and theme.muted or { 0.76, 0.70, 0.62 }))

    local LayoutSoloLocation, soloLocation = MakeSoloLocation(metadataContent, options)
    local playstyle = MakeBodyLabel(metadataContent, Label)
    local playstyleLabel = NORMAL_FONT_COLOR:WrapTextInColorCode((GROUP_FINDER_FILTER_PLAYSTYLE or addon.Locale.Text("Playstyle")) .. ":")

    local function PlaystyleText(entry)
        local name = addon.Filters.Readable(entry.playstyle, "string")
        local id = addon.Filters.Readable(entry.playstyleID, "number")
        if not name or not name:find("%S") then
            name = nil
            if id == 0 then
                name = addon.Locale.Text("Unknown")
            elseif id then
                for _, style in ipairs(addon.Filters.GetPlaystyles()) do
                    if style.id == id then name = style.label; break end
                end
            end
        end
        return name and playstyleLabel .. " " .. name or nil
    end
    local chatDivider = drawer:CreateTexture(nil, "OVERLAY")
    chatDivider:SetSnapToPixelGrid(false)
    chatDivider:SetTexelSnappingBias(0)
    chatDivider:SetColorTexture(unpack(theme and theme.rowRule or { 0.93, 0.74, 0.40, 0.48 }))
    local function UpdateDividerThickness()
        -- Keep the thin rule visible when row heights place it between pixels.
        chatDivider:SetHeight(PixelUtil.GetNearestPixelSize(0.75, drawer:GetEffectiveScale(), 1))
    end
    UpdateDividerThickness()
    drawer:RegisterEvent("UI_SCALE_CHANGED")
    drawer:HookScript("OnEvent", UpdateDividerThickness)

    local function ResizeScroll(contentHeight, scrollHeight, resetScroll, hasMessages)
        local oldOffset = slider:GetValue()
        local _, oldMaximum = slider:GetMinMaxValues()
        local followLatest = hasMessages and (resetScroll or oldOffset >= oldMaximum - 1)
        content:SetHeight(math.max(1, contentHeight))
        local maximum = math.max(0, contentHeight - scrollHeight)
        local offset = followLatest and maximum or resetScroll and 0 or math.min(oldOffset, maximum)
        SetScrollRange(scroll, slider, maximum, offset)
    end

    local bubbles, visibleBubbles = {}, 0
    local function UpdateConversationAnchors(resetScroll)
        local width = math.max(1, drawer:GetWidth() - 31)
        conversationActivity:Layout(width)
        local scrollTop = conversationActivity:IsShown()
            and -44 - conversationActivity:GetHeight() - GROUP_SECTION_GAP or -50
        local group = ConversationGroup(listing)
        local total = group and addon.Filters.Readable(group.numMembers, "number")
        local showCount = total and total > 5 and total < math.huge and total % 1 == 0
        rosterHeading:SetShown(showCount == true)
        if showCount then
            local text = addon.Locale.Format("%s (%d)", addon.Locale.Text("Group members"), total)
            if rosterHeading:GetText() ~= text then rosterHeading:SetText(text) end
            rosterHeading:SetPoint("TOPLEFT", 11, scrollTop)
            rosterHeading:SetWidth(width)
            scrollTop = scrollTop - rosterHeading:GetHeight() - 6
        end
        local locationGroup = GetLocationGroup()
        local showLocationButton = locationGroup and NextLocationMember(locationGroup, locationChecks, true) ~= nil
        checkLocation:SetShown(showLocationButton == true)
        UpdateLocationButton()
        local classIconSize = group and addon.Appearance:IsColorblind() and COLORBLIND_RIGHT_ROSTER_ICON_SIZE or false
        local rowHeight = classIconSize and COLORBLIND_RIGHT_ROSTER_ROW_HEIGHT or ROSTER_ROW_HEIGHT
        local y = LayoutConversationRoster(group, width, listing.isDelisted, locationGroup and locationChecks, classIconSize)
        local metadataTop = group and y or 4
        y = LayoutSoloLocation(not group and listing or nil, width, metadataTop, listing.isDelisted)
        y = PlaceBodyLabel(playstyle, metadataContent, width, y, not group and PlaystyleText(listing), 6)
        local hasMetadata = group ~= nil or y > metadataTop
        listingHeader:SetShown(hasMetadata)
        chatDivider:SetShown(hasMetadata and not infoOnly)
        if not hasMetadata then
            groupFooter:Hide()
            scroll:SetPoint("TOPLEFT", 11, scrollTop)
            if infoOnly then
                local height = math.max(64, -scrollTop + 14)
                if (detached or layoutHeight) and drawer:GetHeight() ~= height then drawer:SetHeight(height) end
            end
            return
        end

        local buttonWidth = showLocationButton and math.min(118, math.floor(width * 0.58)) or 0
        if showLocationButton then
            checkLocation:SetWidth(buttonWidth)
        end
        local groupPlaystyleText = group and PlaystyleText(group)
        groupPlaystyle:SetWidth(math.max(1, width - (showLocationButton and buttonWidth + 6 or 0)))
        groupPlaystyle:SetText(groupPlaystyleText or "")
        groupPlaystyle:SetShown(groupPlaystyleText ~= nil)
        local footerHeight = math.max(showLocationButton and LOCATION_BUTTON_HEIGHT or 0,
            groupPlaystyleText and math.ceil(groupPlaystyle:GetStringHeight()) or 0)
        local footerGap = GROUP_SECTION_GAP
        local footerSpace = footerHeight > 0 and footerHeight + footerGap or 0
        groupFooter:SetPoint("TOPLEFT", metadataScroll, "BOTTOMLEFT", 0, -footerGap)
        groupFooter:SetPoint("TOPRIGHT", metadataScroll, "BOTTOMRIGHT", 0, -footerGap)
        groupFooter:SetHeight(math.max(1, footerHeight))
        groupFooter:SetShown(footerHeight > 0)

        local dividerGap = group and GROUP_CHAT_GAP + 4 or 0
        local chatGap = dividerGap + CHAT_DIVIDER_BOTTOM_GAP
        local available = drawer:GetHeight() + scrollTop - REPLY_SCROLL_INSET - footerSpace - chatGap
        local chatHeight = math.max(40, math.min(MIN_CONVERSATION_VIEWPORT_HEIGHT, available - math.min(38, y)))
        local metadataRoom = infoOnly and ((layoutHeight or math.huge) + scrollTop - footerSpace - 14) or available - chatHeight
        local height = math.min(y, group and MAX_GROUP_ROSTER_ROWS * rowHeight or MAX_CONVERSATION_ROSTER_HEIGHT, math.max(19, metadataRoom))
        metadataScroll:SetPoint("TOPLEFT", 11, scrollTop)
        metadataScroll:SetPoint("TOPRIGHT", -20, scrollTop)
        metadataContent:SetHeight(math.max(1, y))
        metadataScroll:SetHeight(math.max(1, height))
        local maximum = math.max(0, y - height)
        local offset = resetScroll and 0 or math.min(metadataSlider:GetValue(), maximum)
        SetScrollRange(metadataScroll, metadataSlider, maximum, offset, resetScroll)

        if infoOnly then
            local compactHeight = math.max(64, -scrollTop + height + footerSpace + 14)
            if (detached or layoutHeight) and drawer:GetHeight() ~= compactHeight then drawer:SetHeight(compactHeight) end
            return
        end
        local anchor = footerHeight > 0 and groupFooter or metadataScroll
        chatDivider:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 6, -dividerGap)
        chatDivider:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", -6, -dividerGap)
        scroll:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -chatGap)
    end

    local function LayoutConversation(width, scrollHeight, resetScroll)
        local messages = options.getMessages(listing) or {}
        local pending = reply:GetPendingBubble(ConversationID(listing))
        local messageCount = #messages + (pending and 1 or 0)
        local y = 4
        emptyConversation:SetShown(messageCount == 0)
        emptyConversation:SetWidth(width)
        emptyConversation:SetPoint("TOP", content, "TOP", 0, -y - 8)
        local previousOutgoing
        local scale = drawer:GetEffectiveScale()
        local maxTextWidth = math.max(12, math.floor(width * 0.80) - BUBBLE_HORIZONTAL_PAD * 2)
        for index = 1, messageCount do
            local message = messages[index] or pending
            local bubble = bubbles[index]
            if not bubble then
                bubble = MakeMessageBubble(content, Label)
                bubbles[index] = bubble
            end
            if index > 1 then
                y = y + (previousOutgoing == message.outgoing and 4 or 9)
            end
            y = y + LayoutMessageBubble(bubble, message, maxTextWidth, scale, y, message == pending)
            if index > visibleBubbles then
                bubble:Show()
            end
            previousOutgoing = message.outgoing
        end
        for index = messageCount + 1, visibleBubbles do
            bubbles[index]:Hide()
        end
        visibleBubbles = messageCount
        local emptyHeight = messageCount == 0 and math.max(16, emptyConversation:GetStringHeight()) + 8 or 0
        ResizeScroll(y + emptyHeight + 4, scrollHeight, resetScroll, messageCount > 0)
    end

    local function LayoutContent(resetScroll)
        if not listing or infoOnly then
            return
        end
        local scrollWidth, scrollHeight = scroll:GetSize()
        local width = math.max(1, scrollWidth > 0 and scrollWidth or drawer:GetWidth() - 31)
        content:SetWidth(width)
        LayoutConversation(width, scrollHeight, resetScroll)
    end

    function drawer:SetLayoutHeight(height, reanchored)
        -- Docking can change without changing its available height. Fit again
        -- after removing the full panel's bottom anchor.
        if layoutHeight == height and not reanchored then return end
        layoutHeight = height
        if listing and infoOnly then UpdateConversationAnchors(false) end
    end

    local function UpdatePanelMode()
        local wanted = addon.Options:GetDetailsPanelMode() == "info"
        if wanted == infoOnly then return false end
        StopInteraction()
        if wanted then
            fullHeight = drawer:GetHeight()
            layoutHeight = nil -- Wait for Browse to remove the docked bottom anchor.
        end
        infoOnly = wanted
        reply:SetShown(not infoOnly)
        scroll:SetShown(not infoOnly)
        drawer:SetResizable(detached == true and not infoOnly)
        if resize then resize:SetShown(detached == true and not infoOnly) end
        if infoOnly then
            reply.input:ClearFocus()
            slider:Hide()
            topShade:Hide()
        else
            topShade:SetShown(slider:GetValue() > 0)
            local restored = fullHeight and fullHeight > 0 and fullHeight or layoutHeight
            if detached and restored and drawer:GetHeight() ~= restored then drawer:SetHeight(restored) end
        end
        return true
    end

    scroll:SetScript("OnSizeChanged", function()
        LayoutContent(false)
    end)
    drawer:SetScript("OnSizeChanged", function()
        noteCard:RefreshNote(false)
        if listing then
            UpdateConversationAnchors(false)
        end
    end)

    local function StopLocationTicker()
        cooldownBorder:Stop()
        if locationTicker then
            locationTicker:Cancel()
            locationTicker = nil
        end
    end

    local function UpdateLocationTicker()
        if not drawer:IsVisible() or not checkLocation:IsShown() then
            StopLocationTicker()
        else
            UpdateLocationButton()
            if not locationTicker then
                locationTicker = C_Timer.NewTicker(1, UpdateLocationButton)
            end
        end
    end

    drawer:HookScript("OnShow", UpdateLocationTicker)
    drawer:HookScript("OnHide", StopLocationTicker)

    function drawer:RefreshLocations(checks)
        if checks == locationChecks and self:IsVisible() and GetLocationGroup() then
            UpdateConversationAnchors(false)
            UpdateLocationTicker()
        end
    end

    rosterWho.OnChanged = function(checks)
        drawer:RefreshLocations(checks)
    end

    function drawer:ConfirmReply(id, message, cleaned)
        return reply:Confirm(id, message, cleaned)
    end

    function drawer:ForgetConversation(id)
        reply:ForgetConversation(id)
    end

    function drawer:FocusReply()
        if infoOnly then return false end
        return reply:Focus()
    end

    function drawer:RefreshConversation(resetScroll)
        if listing and self:IsVisible() and not infoOnly then
            LayoutContent(resetScroll)
            if addon.Gamepad then addon.Gamepad:QueueRefresh() end
        end
    end

    function drawer:UpdateListing(entry, resetScroll)
        if not addon.Appearance:IsNewPlayerFriendly(entry) then
            addon.Appearance:HideNewPlayerFriendlyTooltip(self)
        end
        local resetNoteScroll = resetScroll or ConversationID(entry) ~= ConversationID(listing)
        if resetNoteScroll then metadataScroll:StopWheelScroll() end
        local reopen = entry and (resetNoteScroll or not self:IsShown())
        listing = entry
        local modeChanged = entry and UpdatePanelMode()
        if (reopen or modeChanged) and addon.Gamepad and addon.Gamepad.ResetRootFocus then
            addon.Gamepad:ResetRootFocus(self, infoOnly and metadataScroll or reply.input)
        end
        if entry and options.getLocationChecks then
            locationChecks = options.getLocationChecks(entry)
        else
            locationChecks = entry and rosterWho or nil
        end
        if not entry then
            noteCard:SetNote(nil)
            reply:SetConversation(nil)
            self:Hide()
            return
        end

        local titleText = addon.Locale.Text("Unnamed listing")
        if entry.name and entry.name ~= "" then
            local details = options.memberDetails(entry.leader, entry.level)
            local friendly = addon.Appearance:NewPlayerFriendlyMarkup(entry, 14)
            titleText = entry.name .. (friendly ~= "" and " " .. friendly or "")
            if details ~= "" then titleText = titleText .. "  " .. details end
            if IsGroupLeader(entry) then
                titleText = LEADER_CROWN .. titleText
            end
        end
        if title:GetText() ~= titleText then addon.Appearance:HideNewPlayerFriendlyTooltip(self) end
        title:SetText(titleText)
        title:SetTextColor(options.classColor(entry.leader and entry.leader.class or entry.class))
        if not infoOnly then reply:SetConversation(entry) end
        local group = ConversationGroup(entry)
        local info = group or entry
        local noteText = addon.Filters.GetListingNote(entry)
        noteCard:SetNote(noteText, resetNoteScroll)
        title:SetPoint("TOPRIGHT", -TITLE_RIGHT_INSET, -8)

        local activityText, activityList = ActivityText(info)
        if group and activityText == "" then
            activityText, activityList = ActivityText(entry)
        end
        conversationActivity:SetActivity(activityText, activityList)
        UpdateConversationAnchors(resetScroll)
        self:Show()
        UpdateLocationTicker()
        LayoutContent(resetScroll)
        if addon.Gamepad then addon.Gamepad:QueueRefresh() end
    end

    -- Move from passive panel content as well as the outer background. Keep
    -- button/edit-box/scrollbar handlers and all mouse/hover/wheel settings.
    for _, surface in ipairs({ noteCard, noteScroll, noteContent, metadataScroll, metadataContent,
        scroll, content, soloLocation }) do DragSurface(surface) end

    if addon.Gamepad then
        addon.Gamepad:SetNavigationRow(close, "conversation-header", 1)
        addon.Gamepad:RegisterControl(metadataScroll, function() return addon.Locale.Text(ConversationGroup(listing) and "Group information" or "Player information") end, { navigationOnly = true })
        addon.Gamepad:SetNavigationRow(metadataScroll, "conversation-information", 1)
        addon.Gamepad:SetNavigationRow(checkLocation, "conversation-locations", 1)
        addon.Gamepad:RegisterControl(scroll, addon.Locale.Text("Message history"), { navigationOnly = true })
        addon.Gamepad:SetNavigationRow(scroll, "conversation-messages", 1)
        addon.Gamepad:RegisterControl(metadataSlider, addon.Locale.Text("Scroll information"), { skip = true })
        addon.Gamepad:RegisterControl(slider, addon.Locale.Text("Scroll messages"), { skip = true })
        local root = addon.Gamepad:RegisterRoot(drawer, addon.Locale.Text("Conversation"), 30, options.onClose, reply.input)
        root.shortcut = function() if not infoOnly then addon.Gamepad:Activate(reply.templateButton) end end
        root.scroll = function(delta)
            local activeSlider = infoOnly and metadataSlider or slider
            local low, high = activeSlider:GetMinMaxValues()
            activeSlider:SetValue(math.max(low, math.min(high, activeSlider:GetValue() + delta * 85)))
        end
    end

    function drawer:GetTutorialTargets()
        if not self:IsVisible() then return {} end
        local rosterBounds = {}
        for _, row in ipairs(rosterRows) do
            if row:IsVisible() then rosterBounds[#rosterBounds + 1] = row end
        end
        if rosterStatus:IsVisible() then rosterBounds[#rosterBounds + 1] = rosterStatus end
        if soloLocation:IsVisible() then rosterBounds[#rosterBounds + 1] = soloLocation end
        return { summary = { frame = metadataScroll, widthFrame = self, widthInset = 0,
                bounds = { title, conversationActivityText, metadataScroll, groupPlaystyle, playstyle, checkLocation },
                clicks = { checkLocation } },
            conversation = { frame = scroll, bounds = { scroll, reply, reply.tutorialInputField or reply.input, reply.templateButton },
                clicks = { reply.input, reply.templateButton } },
            name = { frame = title, tight = true },
            activities = { frame = conversationActivityText, tight = true },
            roster = { frame = rosterBounds[1], bounds = rosterBounds, clip = metadataScroll,
                text = soloLocation:IsVisible() and "Player location." or "Members, roles and locations." },
            playstyle = { frame = groupPlaystyle:IsVisible() and groupPlaystyle or playstyle, tight = true,
                reason = "Playstyle not provided." },
            locations = { frame = checkLocation, corner = "right", reason = "Location checks unavailable." }, chat = scroll,
            input = { frame = reply.tutorialInputField or reply.input, clicks = { reply.input } },
            template = reply.templateButton }
    end
    return drawer
end

