local addon = LFGEnhanced
local function Enabled()
    return addon and type(addon.IsTutorialEnabled) == "function" and addon.IsTutorialEnabled() == true
end
if not Enabled() then return end
local Readable = addon.Filters.Readable
local Tutorial = {}
addon.Tutorial = Tutorial
local DISCORD_URL = "https://discord.gg/Tg8M4AYwDB"

local steps = {
    { "listingBasics", "Create Listing", "Choose your role", {
        { key = "listing.roles", text = "Choose your role." },
    }, "listing.roles", page = "listing", side = "right" },
    { "listingCategory", "Create Listing", "Choose a category", {
        { key = "listing.category", text = "Choose a category." },
    }, "listing.category", page = "listing", side = "right" },
    { "listingActivities", "Create Listing", "Choose activities", {
        { key = "listing.setup",
            text = "Select a playstyle and activities, add an optional note, then list yourself or your group." },
    }, "listing.setup", page = "listing", side = "right" },
    { "browseFind", "Browse", "Browse activities", {
        { key = "browseCategory", also = { "activities", "playstyle", "refresh" },
            text = 'Filter activities and playstyles to show listings. To refresh listings, press "Search again".' },
    }, "browseCategory", page = "browse", side = "right" },
    { "browseFilters", "Browse", "Filter groups and players", {
        { key = "classes", also = { "levels" },
            text = "Filter groups and players by role or level range." },
    }, "levels", page = "browse" },
    { "groupNeeds", "Browse", "Filter group roles", {
        { key = "hasRoles", also = { "needsRoles" },
            text = "Filter groups by the roles they have, the roles they need, or both." },
    }, "hasRoles", page = "browse" },
    { "sortListings", "Listings", "Sort listings", {
        { key = "groups.header", also = { "players.header" }, text = "Click column headers to sort listings." },
    }, "groups.header", page = "browse", side = "above",
        connectors = { "groups.levelColumn", "players.levelColumn", "players.roleColumn" } },
    { "rowOverview", "Listings", "Read a group listing", {
        { key = "row.info", text = "Read players, roles and activity details; hover for location and distance. Right-click to whisper or send your custom whisper.", adaptiveText = true },
        { key = "row.action", text = "Request to join the group with your custom whisper.", adaptiveText = true, corner = "right" },
    }, "row.info", page = "browse" },
    { "openDetails", "Listings", "Open a listing", {
        { key = "row.row", text = "Take a closer look at a listing by clicking it." },
    }, "row.row", page = "browse" },
    { "detailsInfo", "Details", "Meet the group", {
        { key = "details.summary",
            text = "See the leader, activity, member names, classes, roles and playstyle. Check group member location here.\n\nThe Check Locations button has a 5-second cooldown. We need to save our mana." },
    }, "details.summary", page = "browse", side = "right" },
    { "detailsChat", "Details", "Chat with the leader", {
        { key = "details.conversation",
            text = "Chat with the leader, view conversation history, or send your custom whisper." },
    }, "details.conversation", page = "browse" },
    { "playerFilters", "Players", "Filter player roles", {
        { key = "playerRole", text = "Filter by player roles (Tank, Healer, DPS)." },
    }, "playerRole", page = "browse" },
    { "whispers", "Whispers", "Open the whisper list", {
        { key = "whispers", text = "Open the whisper list to view chats from groups and players." },
    }, "whispers", page = "browse", side = "right", highlights = { "whisperList" } },
    { "options", "Options", "Features and accessibility", {
        { key = "options.general", text = "Toggle features and accessibility options." },
    }, "options.general", page = "browse" },
    { "optionsMessages", "Options", "Custom whispers", {
        { key = "options.messages",
            text = "Edit custom whispers for requests to join groups and invitations to individual players." },
    }, "options.messages", page = "browse" },
    { "complete", "Tutorial", "Good luck out there", {}, "finder", final = true },
}
local active, index = false, 1
local overlay, bubble, spotlight, pulse, current
local finderWatched = setmetatable({}, { __mode = "k" })
local refreshing, elapsed = false, 0
local preparationReason
local positioned
local inputFrame
local navigationRows = { { controls = {} } }

local function Field(object, key)
    object = Readable(object)
    if object == nil then return nil end
    local ok, value = pcall(function() return object[key] end)
    return ok and Readable(value) or nil
end
local function Call(object, method, ...)
    local fn = Field(object, method)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, object, ...)
    return ok and Readable(value) or nil
end
local function Context()
    if type(addon.GetTutorialContext) ~= "function" then return nil end
    local ok, context = pcall(addon.GetTutorialContext)
    return ok and Readable(context, "table") or nil
end
local function Visible(frame)
    return frame and Call(frame, "IsForbidden") ~= true
        and (Call(frame, "IsVisible") == true or not Field(frame, "IsVisible") and Call(frame, "IsShown") == true)
end
local function Combat() return InCombatLockdown and InCombatLockdown() == true end
local function Database(create)
    local db = Readable(LFGEnhancedCharacterDB, "table")
    if not db and create then db = {}; LFGEnhancedCharacterDB = db end
    local state = db and Readable(db.tutorial, "table")
    if not state and create then state = {}; db.tutorial = state end
    return state
end
local function AccountDatabase(create)
    local db = Readable(LFGEnhancedAccountDB, "table")
    if not db and create then db = {}; LFGEnhancedAccountDB = db end
    return db
end
local function Save(status)
    local state = Database(true)
    state.version, state.status, state.step, state.stepID = 2, status, index, steps[index][1]
    if status == "completed" or status == "skipped" then
        AccountDatabase(true).tutorialCompleted = true
    end
end
local function Hide()
    positioned = nil
    local wasActive = addon.TutorialPracticeMode
    addon.TutorialPracticeMode, addon.TutorialInputFilter = nil, nil
    if inputFrame then inputFrame:Hide(); inputFrame.step = nil end
    if bubble and bubble.discord then bubble.discord:ClearFocus() end
    for _, animation in ipairs(Tutorial.pulses or {}) do animation:Stop() end
    for _, frame in ipairs(Tutorial.spotlights or {}) do frame:Hide() end
    for _, marker in ipairs(Tutorial.markers or {}) do marker:Hide() end
    if overlay then overlay:Hide(); overlay:SetScript("OnUpdate", nil) end
    if Tutorial.sortArrows then Tutorial.sortArrows:Hide() end
    if bubble then bubble:Hide() end
    if wasActive and addon.Gamepad and addon.Gamepad.QueueRefresh then addon.Gamepad:QueueRefresh() end
end
local function CanRun()
    if Enabled() then return true end
    active, refreshing = false, false
    Hide()
    return false
end
local function Targets(owner)
    return Readable(Call(owner, "GetTutorialTargets"), "table") or {}
end
local function Resolve(context, key)
    if key == "finder" then return Field(context, "finder") end
    local panel = Field(context, "panel")
    local group, name = key:match("^([^%.]+)%.(.+)$")
    if group == "listing" then return Field(Targets(addon.CreateListing), name) end
    if group == "row" then return Field(Field(context, "rowTargets"), name) end
    if group == "options" then return Field(Targets(addon.Options), name) end
    if group == "groups" or group == "players" or group == "details" then
        if group ~= "details" and (name == "header" or name == "levelColumn" or name == "roleColumn") then
            return Field(Readable(Call(Field(panel, group), "GetTutorialHeaderTargets"), "table"), name)
        end
        return Field(Targets(Field(panel, group)), name)
    end
    return Field(Field(panel, "tutorialTargets") or Field(context, "targets"), key)
end
local function Descriptor(value)
    local region = type(Field(value, "GetLeft")) == "function" and type(Field(value, "GetWidth")) == "function"
    local frame = region and value or Field(value, "frame")
    local descriptor = { frame = frame, clicks = not region and Field(value, "clicks"),
        reason = not region and Field(value, "reason"), bounds = not region and (Field(value, "bounds") or Field(value, "frames")),
        clip = not region and Field(value, "clip"), corner = not region and Field(value, "corner"),
        tight = not region and Field(value, "tight"), text = not region and Field(value, "text"),
        widthFrame = not region and Field(value, "widthFrame"), widthInset = not region and Field(value, "widthInset"),
        leftInset = not region and Field(value, "leftInset") }
    if not Visible(frame) then descriptor.frame = nil end
    return descriptor
end
local function RequiredPage(step)
    local page = step.page
    if page == "listing" then return page, "listingTab", "Create Listing" end
    if page == "browse" then return page, "browseTab", "Browse" end
end

local function Label(parent, text, font)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(addon.Locale.Font(font or GameFontHighlight))
    label:SetText(text)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    return label
end
local function SetText(label, text)
    if label:GetText() ~= text then label:SetText(text) end
end

local function UpdateOverlay(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.20 then return end
    elapsed = 0
    Tutorial:NotifyUIChanged()
end
local MAX_TARGETS = 4
local function ThinGoldFrame(frame, highlight)
    for _, corner in ipairs({ "TopLeft", "TopRight", "BottomLeft", "BottomRight" }) do
        local point = corner:upper()
        local x, y = corner:find("Left", 1, true) and -4 or 4, corner:find("Top", 1, true) and 4 or -4
        local glow = frame["Glow" .. corner]
        glow:SetSize(7, 7)
        glow:ClearAllPoints()
        glow:SetPoint(point, frame, point, x, y)
        local shadow = frame["Shadow" .. corner]
        if highlight then shadow:Hide()
        else
            shadow:SetSize(16, 16)
            shadow:ClearAllPoints()
            shadow:SetPoint(point, frame, point, x * 2.5, y * 2.5)
        end
    end
    for _, side in ipairs({ "Top", "Bottom", "Left", "Right" }) do
        local glow, shadow = frame["Glow" .. side], frame["Shadow" .. side]
        if side == "Top" or side == "Bottom" then glow:SetHeight(7); shadow:SetHeight(16)
        else glow:SetWidth(7); shadow:SetWidth(16) end
        if highlight then shadow:Hide() end
    end
end
local function CreateUI()
    if bubble then return end
    inputFrame = CreateFrame("Frame", "LFGHowItShouldBeTutorialInput", UIParent)
    inputFrame:SetAllPoints(UIParent)
    inputFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    inputFrame:SetFrameLevel(99)
    inputFrame:EnableMouse(false)
    inputFrame.blockers = {}
    Tutorial.input = inputFrame
    overlay = CreateFrame("Frame", "LFGHowItShouldBeTutorialDim", UIParent)
    overlay:EnableMouse(false)
    overlay:SetScale(1)
    -- Keep normal location tooltips above the dim, borders, numbers and callout.
    overlay:SetFrameStrata("FULLSCREEN_DIALOG")
    overlay:SetFrameLevel(100)
    overlay.rectangles = {}
    Tutorial.spotlights, Tutorial.markers, Tutorial.pulses = {}, {}, {}
    for n = 1, MAX_TARGETS do
        local border = CreateFrame("Frame", "LFGHowItShouldBeTutorialSpotlight" .. n, UIParent, "GlowBoxTemplate")
        border:EnableMouse(false)
        border:SetScale(1)
        border:SetFrameStrata("FULLSCREEN_DIALOG")
        border:SetFrameLevel(101)
        border.BG:Hide()
        ThinGoldFrame(border, true)
        local animation = border:CreateAnimationGroup()
        animation:SetLooping("REPEAT")
        for order, values in ipairs({ { 0.35, 0.75 }, { 0.75, 0.35 } }) do
            local alpha = animation:CreateAnimation("Alpha")
            alpha:SetOrder(order)
            alpha:SetDuration(0.90)
            alpha:SetFromAlpha(values[1])
            alpha:SetToAlpha(values[2])
            alpha:SetSmoothing("IN_OUT")
        end
        local marker = CreateFrame("Frame", "LFGHowItShouldBeTutorialNumber" .. n, UIParent)
        marker:EnableMouse(false)
        marker:SetSize(22, 22)
        marker:SetFrameStrata("FULLSCREEN_DIALOG")
        marker:SetFrameLevel(105)
        local rim = marker:CreateTexture(nil, "BACKGROUND")
        rim:SetAllPoints()
        rim:SetAtlas("CircleMask", false)
        rim:SetVertexColor(1, 0.82, 0, 1)
        local fill = marker:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", 2, -2)
        fill:SetPoint("BOTTOMRIGHT", -2, 2)
        fill:SetAtlas("CircleMask", false)
        fill:SetVertexColor(0.08, 0.08, 0.08, 1)
        marker.label = Label(marker, "", GameFontNormal)
        marker.label:SetTextColor(1, 0.82, 0)
        marker.label:SetSize(22, 22)
        marker.label:SetPoint("CENTER", marker, "CENTER", 0, 0)
        marker.label:SetJustifyH("CENTER")
        marker.label:SetJustifyV("MIDDLE")
        marker.rim = rim
        Tutorial.spotlights[n], Tutorial.markers[n], Tutorial.pulses[n] = border, marker, animation
        if n == 1 then spotlight, pulse = border, animation end
    end
    local leaders = CreateFrame("Frame", "LFGHowItShouldBeTutorialSortArrows", UIParent)
    leaders:SetAllPoints(UIParent)
    leaders:SetFrameStrata("FULLSCREEN_DIALOG")
    leaders:SetFrameLevel(104)
    leaders:EnableMouse(false)
    local function Line()
        local line = leaders:CreateLine(nil, "OVERLAY")
        line:SetThickness(1.5)
        line:SetColorTexture(1, 0.82, 0, 1)
        return line
    end
    leaders.rail, leaders.link, leaders.drops = Line(), Line(), {}
    for n = 1, 3 do leaders.drops[n] = { Line(), Line(), Line() } end
    leaders:Hide()
    Tutorial.sortArrows = leaders
    bubble = CreateFrame("Frame", "LFGHowItShouldBeTutorialBubble", UIParent, "GlowBoxTemplate")
    bubble:SetSize(296, 150)
    ThinGoldFrame(bubble, false)
    bubble:SetFrameStrata("FULLSCREEN_DIALOG")
    bubble:SetFrameLevel(110)
    -- Position() already clamps the whole callout. Keep one positioning owner
    -- so a native clamp cannot compete with the explicit placement.
    bubble:SetClampedToScreen(false)
    bubble:EnableMouse(true)
    -- Reuse Blizzard's help-tip art, constructed once for the retained tour.
    bubble.arrow = CreateFrame("Frame", nil, bubble, "GlowBoxArrowTemplate")
    bubble.arrow:SetSize(61, 61)
    bubble.arrow:EnableMouse(false)
    bubble.arrow.Arrow:ClearAllPoints()
    bubble.arrow.Arrow:SetPoint("CENTER")
    bubble.arrow:Hide()
    bubble.close = CreateFrame("Button", nil, bubble)
    bubble.close:SetSize(18, 18)
    bubble.close:SetPoint("TOPRIGHT", -3, -3)
    local closeIcon = bubble.close:CreateTexture(nil, "ARTWORK")
    closeIcon:SetAllPoints()
    closeIcon:SetAtlas("common-icon-yellowx", false)
    bubble.close:SetNormalTexture(closeIcon)
    local closeDown = bubble.close:CreateTexture(nil, "ARTWORK")
    closeDown:SetAllPoints()
    closeDown:SetAtlas("common-icon-yellowx-down", false)
    bubble.close:SetPushedTexture(closeDown)
    bubble.close:SetScript("OnClick", function() Tutorial:Skip() end)
    bubble.progress = Label(bubble, "", GameFontHighlightSmall)
    bubble.progress:SetJustifyH("RIGHT")
    bubble.mode = Label(bubble, addon.Locale.Text("Tutorial — some actions disabled"), GameFontNormalSmall)
    bubble.mode:SetPoint("TOPLEFT", 15, -12)
    bubble.body = Label(bubble, "", GameFontHighlightLeft)
    bubble.body:SetTextColor(1, 1, 1)
    bubble.body:SetWordWrap(true)
    bubble.body:SetSpacing(4)
    bubble.discord = CreateFrame("EditBox", "LFGHowItShouldBeTutorialDiscord", bubble, "InputBoxTemplate")
    bubble.discord:SetAutoFocus(false)
    bubble.discord:SetFontObject(addon.Locale.Font(GameFontHighlight))
    bubble.discord:SetJustifyH("LEFT")
    bubble.discord:SetHeight(24)
    bubble.discord:SetText(DISCORD_URL)
    bubble.discord:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    bubble.discord:SetScript("OnMouseUp", function(self) self:SetFocus(); self:HighlightText() end)
    bubble.discord:SetScript("OnTextChanged", function(self, byUser)
        if byUser then self:SetText(DISCORD_URL); self:HighlightText() end
    end)
    bubble.discord:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    bubble.discord:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    bubble.copyHint = Label(bubble, addon.Locale.Text("Click the link, then press Ctrl+C to copy."), GameFontHighlightSmall)
    bubble.signoff = Label(bubble, addon.Locale.Text("Good luck out there!"), GameFontHighlightLeft)
    bubble.discord:Hide(); bubble.copyHint:Hide(); bubble.signoff:Hide()
    local function Button(text, action)
        local button = CreateFrame("Button", nil, bubble, "UIPanelButtonTemplate")
        button:SetText(text)
        button.label = button:GetFontString()
        button.label:SetFontObject(addon.Locale.Font(button.label:GetFontObject()))
        button:SetSize(68, 22)
        button:SetScript("OnClick", action)
        return button
    end
    bubble.back = Button(addon.Locale.Text("Back"), function() if type(Tutorial.Back) == "function" then Tutorial:Back() end end)
    bubble.back:SetPoint("BOTTOMLEFT", 15, 31)
    bubble.next = Button(addon.Locale.Text("Next"), function() Tutorial:Next() end)
    bubble.next:SetPoint("BOTTOMRIGHT", -15, 31)
    bubble.skip = CreateFrame("Button", nil, bubble)
    bubble.skip:SetSize(112, 18)
    bubble.skip:SetPoint("BOTTOMLEFT", 15, 7)
    bubble.skip.icon = bubble.skip:CreateTexture(nil, "ARTWORK")
    bubble.skip.icon:SetSize(10, 10)
    bubble.skip.icon:SetPoint("LEFT", 0, 0)
    bubble.skip.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    bubble.skip.label = Label(bubble.skip, addon.Locale.Text("Skip tutorial"), GameFontNormalSmall)
    bubble.skip.label:SetPoint("LEFT", bubble.skip.icon, "RIGHT", 5, 0)
    bubble.skip.label:SetJustifyV("MIDDLE")
    local function SkipColor(hovered) bubble.skip.label:SetTextColor(1, hovered and 0.57 or 0.35, hovered and 0.48 or 0.29) end
    SkipColor(false)
    bubble.skip:SetScript("OnEnter", function() SkipColor(true) end)
    bubble.skip:SetScript("OnLeave", function() SkipColor(false) end)
    bubble.skip:SetScript("OnClick", function() Tutorial:Skip() end)
    function bubble:Layout()
        -- Match native help tips: inherit WoW's font sizes and UI scale.
        local scale = 1
        local screenWidth = Readable(Call(UIParent, "GetWidth"), "number") or 800
        local width = math.max(220, math.min(296, screenWidth - 24))
        local body = self.body:GetText()
        local final = current and current.final == true
        if self.layoutWidth == width and self.layoutScale == scale and self.layoutBody == body and self.layoutFinal == final then return end
        self.layoutWidth, self.layoutScale, self.layoutBody, self.layoutFinal = width, scale, body, final
        self:SetWidth(width)
        local innerWidth = width - 30
        self.progress:SetWidth(60)
        self.progress:ClearAllPoints()
        self.progress:SetPoint("BOTTOMRIGHT", -15, 9)
        local bodyTop = 31
        self.body:SetWidth(innerWidth - 18)
        self.body:ClearAllPoints()
        self.body:SetPoint("TOPLEFT", 15, -bodyTop)
        local textBottom = bodyTop + math.max(12, Readable(self.body:GetStringHeight(), "number") or 12)
        self.discord:SetShown(final); self.copyHint:SetShown(final); self.signoff:SetShown(final)
        if final then
            self.discord:ClearAllPoints(); self.discord:SetPoint("TOPLEFT", 20, -textBottom - 12)
            self.discord:SetWidth(width - 40)
            self.copyHint:ClearAllPoints(); self.copyHint:SetPoint("TOPLEFT", 15, -textBottom - 42)
            self.copyHint:SetWidth(innerWidth)
            self.signoff:ClearAllPoints(); self.signoff:SetPoint("TOPLEFT", 15, -textBottom - 66)
            textBottom = textBottom + 82
        else self.discord:ClearFocus() end
        self:SetHeight(math.max(126, textBottom + 10 + self.next:GetHeight() + 31))
    end
    if addon.Gamepad then
        addon.Gamepad:RegisterControl(bubble.close, addon.Locale.Text("Skip tutorial"))
        addon.Gamepad:RegisterControl(bubble.back, addon.Locale.Text("Tutorial back"))
        addon.Gamepad:RegisterControl(bubble.next, addon.Locale.Text("Tutorial next"))
        addon.Gamepad:RegisterControl(bubble.skip, addon.Locale.Text("Skip tutorial"))
        addon.Gamepad:RegisterControl(bubble.discord, addon.Locale.Text("Copy Discord link"))
        if addon.Gamepad.RegisterRoot then
            local root = addon.Gamepad:RegisterRoot(bubble, addon.Locale.Text("Tutorial"), 95, function() Tutorial:Skip() end,
                bubble.next, function() return addon.TutorialPracticeMode == true end)
            root.navigationRows = function() return navigationRows end
            root.managedInput = true
        end
    end
    Tutorial.frame, Tutorial.overlay, Tutorial.spotlight, Tutorial.pulse = bubble, overlay, spotlight, pulse
    Hide()
end

-- All rectangles below use UIParent units. Both the hole and border are drawn
-- from the same measured rectangle, rather than mixing scaled native anchors.
local function RawRect(frame)
    local left = Readable(Call(frame, "GetLeft"), "number")
    local top = Readable(Call(frame, "GetTop"), "number")
    local width = Readable(Call(frame, "GetWidth"), "number")
    local height = Readable(Call(frame, "GetHeight"), "number")
    local scale = Readable(Call(frame, "GetEffectiveScale"), "number")
    local parentScale = Readable(Call(UIParent, "GetEffectiveScale"), "number") or 1
    if left and top and width and height and width > 0 and height > 0 and scale and scale > 0 and parentScale > 0 then
        local ratio = scale / parentScale
        return left * ratio, top * ratio, width * ratio, height * ratio, ratio
    end
end
local function Intersect(left, top, width, height, x, y, w, h)
    local right, bottom = math.min(left + width, x + w), math.max(top - height, y - h)
    left, top = math.max(left, x), math.min(top, y)
    if right > left and top > bottom then return left, top, right - left, top - bottom end
end
local function Rect(frame, clip, tight)
    local left, top, width, height, ratio = RawRect(frame)
    if not left then return end
    if tight then
        local textWidth = Readable(Call(frame, "GetStringWidth"), "number")
        local textHeight = Readable(Call(frame, "GetStringHeight"), "number")
        if not textWidth or not textHeight or textWidth <= 0 or textHeight <= 0 then return end
        local visibleWidth, visibleHeight = math.min(width, textWidth * ratio), math.min(height, textHeight * ratio)
        local horizontal, vertical = Call(frame, "GetJustifyH"), Call(frame, "GetJustifyV")
        if horizontal == "RIGHT" then left = left + width - visibleWidth
        elseif horizontal == "CENTER" then left = left + (width - visibleWidth) / 2 end
        if vertical == "BOTTOM" then top = top - height + visibleHeight
        elseif vertical == "MIDDLE" or vertical == "CENTER" then top = top - (height - visibleHeight) / 2 end
        width, height = visibleWidth, visibleHeight
    end
    local ancestor = Call(frame, "GetParent")
    for _ = 1, 30 do
        if not ancestor or ancestor == UIParent then break end
        if Call(ancestor, "IsObjectType", "ScrollFrame") == true or Call(ancestor, "DoesClipChildren") == true then
            local x, y, w, h = RawRect(ancestor)
            if not x then return end
            left, top, width, height = Intersect(left, top, width, height, x, y, w, h)
            if not left then return end
        end
        ancestor = Call(ancestor, "GetParent")
    end
    if clip then
        local x, y, w, h = RawRect(clip)
        if not x or not Visible(clip) then return end
        return Intersect(left, top, width, height, x, y, w, h)
    end
    return left, top, width, height
end
local function TargetRect(descriptor)
    local target = Field(descriptor, "frame")
    local frames = Readable(Field(descriptor, "bounds"), "table")
    local clip = Field(descriptor, "clip")
    if frames and #frames > 0 then
        local left, top, right, bottom
        for _, frame in ipairs(frames) do
            if Visible(frame) then
                local x, y, w, h = Rect(frame, clip, descriptor.tight)
                if x then
                    left, top = left and math.min(left, x) or x, top and math.max(top, y) or y
                    right, bottom = right and math.max(right, x + w) or x + w, bottom and math.min(bottom, y - h) or y - h
                end
            end
        end
        if left then
            local widthFrame = Field(descriptor, "widthFrame")
            if Visible(widthFrame) then
                local x, _, w, _, ratio = RawRect(widthFrame)
                local inset = (Readable(descriptor.widthInset, "number") or 0) * (ratio or 1)
                if x then left, right = x + inset + (descriptor.leftInset or 0) * ratio, x + w - inset end
            end
            return left, top, right - left, top - bottom
        end
        return
    end
    return Rect(target, clip, descriptor.tight)
end
local function SubtractHole(rectangles, hole)
    local result = {}
    local function Add(x, y, w, h)
        if w > 0 and h > 0 then result[#result + 1] = { x, y, w, h } end
    end
    for _, rect in ipairs(rectangles) do
        local x, y = math.max(rect[1], hole[1]), math.max(rect[2], hole[2])
        local right = math.min(rect[1] + rect[3], hole[1] + hole[3])
        local bottom = math.min(rect[2] + rect[4], hole[2] + hole[4])
        if right > x and bottom > y then
            Add(rect[1], rect[2], rect[3], y - rect[2])
            Add(rect[1], bottom, rect[3], rect[2] + rect[4] - bottom)
            Add(rect[1], y, x - rect[1], bottom - y)
            Add(right, y, rect[1] + rect[3] - right, bottom - y)
        else result[#result + 1] = rect end
    end
    return result
end
local function Descendant(frame, parent)
    for _ = 1, 40 do
        if not frame then return false end
        if frame == parent then return true end
        frame = Call(frame, "GetParent")
    end
    return false
end
local function InsideTargets(frame)
    local x, y, w, h = RawRect(frame)
    if not x then return false end
    x, y = x + w / 2, y - h / 2
    for _, rect in ipairs(Tutorial.allowedRects or {}) do
        if x >= rect[1] and x <= rect[1] + rect[3] and y <= rect[2] and y >= rect[2] - rect[4] then return true end
    end
    return false
end
local function InputPopup()
    if addon.Gamepad and addon.Gamepad.GetTutorialInputPopup then
        local popup, edit = addon.Gamepad:GetTutorialInputPopup()
        if Visible(popup) and (Descendant(edit, bubble) or InsideTargets(edit)) then return popup end
    end
end
function Tutorial:AllowsControl(frame)
    if not addon.TutorialPracticeMode then return true end
    if Descendant(frame, bubble) then return true end
    for _, blocked in ipairs(current and current.blocked or {}) do
        if Descendant(frame, blocked) then return false end
    end
    if current and current.categoryBack and Descendant(frame, current.categoryBack) then return true end
    if InsideTargets(frame) then return true end
    local popup = InputPopup()
    if popup and Descendant(frame, popup) then return true end
    -- Dropdown choices are transient children of the currently highlighted menu.
    local manager = Menu and Menu.GetManager and Menu.GetManager()
    local menu = manager and Call(manager, "GetOpenMenu")
    local owner = menu and Call(menu, "GetOwnerRegion")
    return owner and Descendant(frame, menu) and InsideTargets(owner) or false
end
local function FilterInput(frame) return Tutorial:AllowsControl(frame) end
local function IgnoreInput() end
local function WindowCoverage(windowRects, left, top)
    local rectangles, scopes = {}, {}
    for _, rect in ipairs(windowRects) do
        local scope = { rect[1] - left, top - rect[2], rect[3], rect[4] }
        local added = { scope }
        for _, previous in ipairs(scopes) do added = SubtractHole(added, previous) end
        for _, piece in ipairs(added) do rectangles[#rectangles + 1] = piece end
        scopes[#scopes + 1] = scope
    end
    return rectangles
end
local function UpdateInput(targets, screenHeight, windows, windowRects)
    Tutorial.allowedRects = targets
    -- The parent is mouse-transparent. Shields cover only actual LFG windows,
    -- including separate side panels; space between them remains usable.
    local masks = WindowCoverage(windowRects, 0, screenHeight)
    for _, target in ipairs(targets) do
        masks = SubtractHole(masks, { target[1], screenHeight - target[2], target[3], target[4] })
    end
    if current.backRect then
        local rect = current.backRect
        masks = SubtractHole(masks, { rect[1], screenHeight - rect[2], rect[3], rect[4] })
    end
    for _, blocked in ipairs(current.blockedRects) do
        masks[#masks + 1] = { blocked[1], screenHeight - blocked[2], blocked[3], blocked[4] }
    end
    if current.popupRect then
        local rect = current.popupRect
        masks = SubtractHole(masks, { rect[1], screenHeight - rect[2], rect[3], rect[4] })
    end
    for n, rect in ipairs(masks) do
        local shield = inputFrame.blockers[n]
        if not shield then
            shield = CreateFrame("Frame", nil, inputFrame)
            shield:SetMouseClickEnabled(true)
            shield:SetMouseMotionEnabled(false)
            shield:EnableMouseWheel(true)
            shield:SetScript("OnMouseDown", IgnoreInput)
            shield:SetScript("OnMouseUp", IgnoreInput)
            shield:SetScript("OnMouseWheel", IgnoreInput)
            inputFrame.blockers[n] = shield
        end
        shield:ClearAllPoints()
        shield:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", rect[1], screenHeight - rect[2])
        shield:SetSize(rect[3], rect[4]); shield:Show()
    end
    for n = #masks + 1, #inputFrame.blockers do inputFrame.blockers[n]:Hide() end
    local controls, seen = {}, {}
    local function Add(frame)
        if frame and not seen[frame] then seen[frame] = true; controls[#controls + 1] = frame end
    end
    for _, control in ipairs({ bubble.back, bubble.next, bubble.skip, bubble.close }) do Add(control) end
    if current.final then Add(bubble.discord) end
    Add(current.categoryBack)
    for _, descriptor in ipairs(current.targets) do
        Add(descriptor.frame)
        for _, control in ipairs(descriptor.clicks or {}) do Add(control) end
    end
    for _, descriptor in ipairs(current.connectors or {}) do Add(descriptor.frame) end
    navigationRows[1].controls = controls
    addon.TutorialPracticeMode, addon.TutorialInputFilter = true, FilterInput
    inputFrame:Show()
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if focus and focus.ClearFocus then
        for _, window in ipairs(windows) do
            if Descendant(focus, window) then
                if not FilterInput(focus) then focus:ClearFocus() end
                break
            end
        end
    end
    if inputFrame.step ~= current.step then
        inputFrame.step = current.step
        if addon.Gamepad and addon.Gamepad.UpdateNativeBinding then addon.Gamepad:UpdateNativeBinding(nil) end
        if addon.Gamepad and addon.Gamepad.QueueRefresh then addon.Gamepad:QueueRefresh() end
    end
end
local function ArrowFor(left, top, width, height, targets, arrowDepth)
    local right, bottom = left + width, top - height
    local best, score
    local function Try(side, degrees, x, y, gap, target)
        if gap < arrowDepth then return end
        local cost = gap + math.abs(x - (left + width / 2)) * 0.05 + math.abs(y - (top - height / 2)) * 0.05
        if not score or cost < score then
            best, score = { side = side, degrees = degrees, x = x, y = y, gap = gap, number = target.number }, cost
        end
    end
    for _, target in ipairs(targets) do
        local x, y, w, h = target[1], target[2], target[3], target[4]
        local lowY, highY = math.max(bottom + 24, y - h), math.min(top - 24, y)
        if lowY <= highY then
            local aim = math.max(lowY, math.min(highY, y - h / 2))
            if x + w <= left then Try("LEFT", 90, left, aim, left - x - w, target)
            elseif x >= right then Try("RIGHT", 270, right, aim, x - right, target) end
        end
        local lowX, highX = math.max(left + 24, x), math.min(right - 24, x + w)
        if lowX <= highX then
            local aim = math.max(lowX, math.min(highX, x + w / 2))
            if y - h >= top then Try("TOP", 180, aim, top, y - h - top, target)
            elseif y <= bottom then Try("BOTTOM", 0, aim, bottom, bottom - y, target) end
        end
    end
    return best
end
local function Position(context)
    local parentScale = Readable(Call(UIParent, "GetEffectiveScale"), "number") or 1
    local sorting = current and current.connectors ~= nil
    local final = current and current.final == true
    local function Stable(value)
        -- Ignore fractional-pixel measurement noise on text-sensitive steps.
        return (sorting or final) and math.floor(value * parentScale + 0.5) / parentScale or value
    end
    local function Measure(frame)
        local x, y, w, h = RawRect(frame)
        if x then return Stable(x), Stable(y), Stable(w), Stable(h) end
    end
    local finder = Field(context, "finder")
    local left, top, width, height = Measure(finder)
    if not left then Hide(); return end
    bubble:Layout()
    local finderCenterX, finderCenterY = left + width / 2, top - height / 2
    local right, bottom = left + width, top - height
    local inputWindows, inputRects = { finder }, { { left, top, width, height } }
    local panel = Field(context, "panel")
    -- Native side tabs extend past the finder rectangle; shield their actual
    -- bounds too, leaving the game and gaps between windows clickable.
    local ownedWindows = { Field(panel, "details"), Field(panel, "whisperWindow"), Field(context, "options"),
        Resolve(context, "listingTab"), Resolve(context, "browseTab"), Resolve(context, "whoTab") }
    for n = 1, 6 do
        local owned = ownedWindows[n]
        if Visible(owned) then
            local x, y, w, h = Measure(owned)
            if x then
                inputWindows[#inputWindows + 1] = owned
                inputRects[#inputRects + 1] = { x, y, w, h }
                left, top, right, bottom = math.min(left, x), math.max(top, y), math.max(right, x + w), math.min(bottom, y - h)
            end
        end
    end
    width, height = right - left, top - bottom
    local descriptors = current and Readable(current.targets, "table") or nil
    if not descriptors then descriptors = { current } end
    local targets = {}
    local screenWidth = Readable(Call(UIParent, "GetWidth"), "number") or 800
    local screenHeight = Readable(Call(UIParent, "GetHeight"), "number") or 600
    local padding = 6 / math.max(0.01, parentScale)
    local function Overlap(x, y, w, h, rx, ry, rw, rh)
        local _, _, ow, oh = Intersect(x, y, w, h, rx, ry, rw, rh)
        return ow and ow * oh or 0
    end
    local measured = {}
    for n = 1, MAX_TARGETS do
        local descriptor = descriptors[n]
        if descriptor and Visible(Field(descriptor, "frame")) then
            local tx, ty, tw, th
            if descriptor.rect then tx, ty, tw, th = unpack(descriptor.rect)
            else tx, ty, tw, th = TargetRect(descriptor) end
            if tx then
                local number = Readable(Field(descriptor, "number"), "number") or n
                measured[#measured + 1] = { Stable(tx), Stable(ty), Stable(tw), Stable(th),
                    number = number, corner = Field(descriptor, "corner"), widthInset = descriptor.widthInset }
            end
        end
    end
    local bubbleScale = (Readable(Call(bubble, "GetEffectiveScale"), "number") or parentScale) / parentScale
    local bw, bh = bubble:GetWidth() * bubbleScale, bubble:GetHeight() * bubbleScale
    -- Observe current bounds while active, but only rebuild masks, anchors and
    -- badges when their measured inputs change. Hide invalidates this snapshot.
    local geometry = { left, top, width, height, parentScale, screenWidth, screenHeight, bubbleScale, bw, bh,
        current and current.side or "", current and current.numbered == true, current and current.step or "",
        current and current.categoryBack or "" }
    for n, rect in ipairs(inputRects) do
        geometry[#geometry + 1] = inputWindows[n]
        for _, value in ipairs(rect) do geometry[#geometry + 1] = value end
    end
    current.backRect = nil
    if Visible(current.categoryBack) then
        local x, y, w, h = Measure(current.categoryBack)
        if x then
            current.backRect = { x, y, w, h }
            geometry[#geometry + 1] = current.categoryBack
            for _, value in ipairs(current.backRect) do geometry[#geometry + 1] = value end
        end
    end
    current.popupRect = nil
    local popup = InputPopup()
    if popup then
        local x, y, w, h = Measure(popup)
        if x then
            current.popupRect = { x, y, w, h }
            geometry[#geometry + 1] = popup
            for _, value in ipairs(current.popupRect) do geometry[#geometry + 1] = value end
        end
    end
    current.blockedRects = {}
    for _, frame in ipairs(current.blocked or {}) do
        if Visible(frame) then
            local x, y, w, h = Measure(frame)
            if x then
                current.blockedRects[#current.blockedRects + 1] = { x, y, w, h }
                geometry[#geometry + 1] = frame
                for _, value in ipairs({ x, y, w, h }) do geometry[#geometry + 1] = value end
            end
        end
    end
    for _, control in ipairs(measured) do
        for n = 1, 4 do geometry[#geometry + 1] = control[n] end
        geometry[#geometry + 1] = control.number
        geometry[#geometry + 1] = control.corner or ""
        geometry[#geometry + 1] = control.widthInset or ""
    end
    for _, descriptor in ipairs(descriptors) do
        geometry[#geometry + 1] = descriptor.frame or ""
        for _, frame in ipairs(descriptor.clicks or {}) do geometry[#geometry + 1] = frame end
    end
    local connectorRects = {}
    if current and current.connectors then
        for _, descriptor in ipairs(current.connectors) do
            if descriptor.rect then
                local rect = {}
                for n = 1, 4 do
                    rect[n] = Stable(descriptor.rect[n])
                    geometry[#geometry + 1] = rect[n]
                end
                connectorRects[#connectorRects + 1] = rect
            end
        end
    end
    local same = positioned and #positioned == #geometry
    if same then
        for n, value in ipairs(geometry) do if positioned[n] ~= value then same = false; break end end
    end
    if same then return end
    positioned = geometry
    local rectangles = WindowCoverage(inputRects, left, top)
    overlay:ClearAllPoints()
    overlay:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    overlay:SetSize(width, height)
    for slot, control in ipairs(measured) do
        local tx, ty, tw, th = control[1], control[2], control[3], control[4]
        local padLeft, padRight, padTop, padBottom = padding, padding, padding, padding
        if control.widthInset then padLeft, padRight = 0, 0 end
        -- Leave a visible dark seam between adjacent dropdown/button boxes.
        for otherSlot, other in ipairs(measured) do
            if slot ~= otherSlot and math.min(ty, other[2]) > math.max(ty - th, other[2] - other[4]) then
                local before, after = tx - other[1] - other[3], other[1] - tx - tw
                if before >= 0 then padLeft = math.min(padLeft, math.max(0, (before - 2 / parentScale) / 2)) end
                if after >= 0 then padRight = math.min(padRight, math.max(0, (after - 2 / parentScale) / 2)) end
            end
            if slot ~= otherSlot and math.min(tx + tw, other[1] + other[3]) > math.max(tx, other[1]) then
                local before, after = other[2] - other[4] - ty, ty - th - other[2]
                if before >= 0 then padTop = math.min(padTop, math.max(0, (before - 2 / parentScale) / 2)) end
                if after >= 0 then padBottom = math.min(padBottom, math.max(0, (after - 2 / parentScale) / 2)) end
            end
        end
        local bx, by, bw, bh = tx - padLeft, ty + padTop, tw + padLeft + padRight, th + padTop + padBottom
        targets[slot] = { bx, by, bw, bh, number = control.number, corner = control.corner }
        local x, y = math.min(width, math.max(0, bx - left)), math.min(height, math.max(0, top - by))
        local edgeRight, edgeBottom = math.min(width, bx + bw - left), math.min(height, top - by + bh)
        if edgeRight > x and edgeBottom > y then rectangles = SubtractHole(rectangles, { x, y, edgeRight - x, edgeBottom - y }) end
        local border, animation = Tutorial.spotlights[slot], Tutorial.pulses[slot]
        border:ClearAllPoints()
        border:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", bx, by)
        border:SetSize(bw, bh)
        border.number = control.number
        border:Show()
        if not animation:IsPlaying() then animation:Play() end
    end
    -- Keep the circle tangent to a real corner, above/below or just beside it.
    -- Prefer the top edge and reject placements over neighboring highlights.
    local badges = {}
    local numberedCount = current and current.numbered and #targets or 0
    for slot = 1, numberedCount do
        local target = targets[slot]
        local marker = Tutorial.markers[slot]
        local markerRatio = (Readable(Call(marker, "GetEffectiveScale"), "number") or parentScale) / parentScale
        local mw = marker:GetWidth() * markerRatio
        local tx, ty, tw, th = target[1], target[2], target[3], target[4]
        local radius = mw / 2
        local preferred = target.corner == "right" and "right" or "left"
        local candidates = {}
        for edge, cornerY in ipairs({ ty, ty - th }) do
            for _, side in ipairs({ preferred, preferred == "left" and "right" or "left" }) do
                local cornerX = side == "left" and tx or tx + tw
                local cost = (edge - 1) * radius * 4 + (side == preferred and 0 or radius * 2)
                candidates[#candidates + 1] = { cornerX - radius, cornerY + (edge == 1 and mw or 0), cost = cost }
                candidates[#candidates + 1] = { side == "left" and cornerX - mw or cornerX, cornerY + radius,
                    cost = cost + radius * 3 }
            end
        end
        local bestX, bestY, bestScore
        for _, point in ipairs(candidates) do
            local mx = math.max(4, math.min(screenWidth - mw - 4, point[1]))
            local my = math.max(mw + 4, math.min(screenHeight - 4, point[2]))
            local score = point.cost + (math.abs(mx - point[1]) + math.abs(my - point[2])) * 10000000
            for otherSlot, control in ipairs(targets) do
                if otherSlot ~= slot then score = score + Overlap(mx, my, mw, mw, control[1], control[2], control[3], control[4]) * 10000 end
            end
            for _, badge in ipairs(badges) do score = score + Overlap(mx, my, mw, mw, badge[1], badge[2], badge[3], badge[4]) * 1000000 end
            if not bestScore or score < bestScore then bestX, bestY, bestScore = mx, my, score end
        end
        marker:ClearAllPoints()
        marker:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", bestX / markerRatio, bestY / markerRatio)
        if marker.number ~= target.number then
            marker.number = target.number
            SetText(marker.label, tostring(target.number))
            marker.label:ClearAllPoints()
            marker.label:SetPoint("CENTER", marker, "CENTER", 0, 0)
        end
        marker:Show()
        badges[slot] = { bestX, bestY, mw, mw }
    end
    for n = numberedCount + 1, MAX_TARGETS do
        Tutorial.markers[n]:Hide()
        Tutorial.markers[n].number = nil
    end
    for n = #targets + 1, MAX_TARGETS do
        Tutorial.spotlights[n]:Hide()
        Tutorial.markers[n]:Hide()
        Tutorial.spotlights[n].number, Tutorial.markers[n].number = nil, nil
        Tutorial.pulses[n]:Stop()
    end
    if current.backRect then
        local rect = current.backRect
        rectangles = SubtractHole(rectangles, { rect[1] - left, top - rect[2], rect[3], rect[4] })
    end
    if current.popupRect then
        local rect = current.popupRect
        rectangles = SubtractHole(rectangles, { rect[1] - left, top - rect[2], rect[3], rect[4] })
    end
    for n, rect in ipairs(rectangles) do
        local texture = overlay.rectangles[n]
        if not texture then
            texture = overlay:CreateTexture(nil, "BACKGROUND")
            texture:SetColorTexture(0, 0, 0, 0.60)
            overlay.rectangles[n] = texture
        end
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", overlay, "TOPLEFT", rect[1], -rect[2])
        texture:SetSize(rect[3], rect[4])
        texture:Show()
    end
    for n = #rectangles + 1, #overlay.rectangles do overlay.rectangles[n]:Hide() end
    local margin, gap = 12, #connectorRects > 0 and 54 or 22
    local candidates = {
        { right + gap, top }, { left - bw - gap, top }, { right - bw, bottom - gap }, { right - bw, top + bh + gap },
        { left + gap, top - gap }, { right - bw - gap, top - gap },
        { left + gap, bottom + bh + gap }, { right - bw - gap, bottom + bh + gap },
    }
    for _, target in ipairs(targets) do
        local x, y, w, h = target[1], target[2], target[3], target[4]
        candidates[#candidates + 1] = { x + w + gap, y - h / 2 + bh / 2 }
        candidates[#candidates + 1] = { x - bw - gap, y - h / 2 + bh / 2 }
        candidates[#candidates + 1] = { x + w / 2 - bw / 2, y + bh + gap }
        candidates[#candidates + 1] = { x + w / 2 - bw / 2, y - h - gap }
    end
    local preferredRight, preferredAbove
    if current and current.side == "right" then
        for _, target in ipairs(targets) do preferredRight = math.max(preferredRight or 0, target[1] + target[3]) end
        if preferredRight and preferredRight + gap + bw > screenWidth - margin then preferredRight = nil end
    end
    if current and current.side == "above" then
        for _, target in ipairs(targets) do preferredAbove = math.max(preferredAbove or 0, target[2]) end
        if preferredAbove and preferredAbove + gap + bh > screenHeight - margin then preferredAbove = nil end
    end
    if sorting and preferredAbove and targets[1] then
        -- A single centered candidate avoids switching between equivalent
        -- column-based positions when the native headers settle.
        local target = targets[1]
        candidates = { { target[1] + target[3] / 2 - bw / 2, preferredAbove + gap + bh } }
    end
    if final then candidates = { { finderCenterX - bw / 2, finderCenterY + bh / 2 } } end
    local bestX, bestY, bestScore, bestArrow
    for _, point in ipairs(candidates) do
        local px = math.max(margin, math.min(math.max(margin, screenWidth - bw - margin), point[1]))
        local py = math.max(bh + margin, math.min(screenHeight - margin, point[2]))
        if final then px, py = Stable(px), Stable(py) end
        local arrow = ArrowFor(px, py, bw, bh, targets, 21 * bubbleScale)
        local score = Overlap(px, py, bw, bh, left, top, width, height) * 0.01
            + (arrow and arrow.gap * arrow.gap or #targets > 0 and 1000000000 or 0)
        if preferredRight and (px < preferredRight + gap - 0.01 or not arrow or arrow.side ~= "LEFT") then
            score = score + 1000000000000
        end
        if preferredAbove and (py - bh < preferredAbove + gap - 0.01 or not arrow or arrow.side ~= "BOTTOM") then
            score = score + 1000000000000
        end
        for _, target in ipairs(targets) do score = score + Overlap(px, py, bw, bh, target[1], target[2], target[3], target[4]) * 100000 end
        for _, badge in ipairs(badges) do score = score + Overlap(px, py, bw, bh, badge[1], badge[2], badge[3], badge[4]) * 1000 end
        if not bestScore or score < bestScore then bestX, bestY, bestScore, bestArrow = px, py, score, arrow end
    end
    if bubble.positionX ~= bestX or bubble.positionY ~= bestY or bubble.positionScale ~= bubbleScale then
        bubble.positionX, bubble.positionY, bubble.positionScale = bestX, bestY, bubbleScale
        bubble:ClearAllPoints()
        bubble:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", bestX / bubbleScale, bestY / bubbleScale)
    end
    local arrow = bubble.arrow
    if bestArrow then
        local side, degrees = bestArrow.side, bestArrow.degrees
        local vertical = side == "TOP" or side == "BOTTOM"
        local x = vertical and (bestArrow.x - bestX - bw / 2) / bubbleScale or 0
        local y = not vertical and (bestArrow.y - bestY + bh / 2) / bubbleScale or 0
        local gx = side == "LEFT" and -4 or side == "RIGHT" and 4 or 0
        local gy = side == "TOP" and 4 or side == "BOTTOM" and -4 or 0
        arrow:ClearAllPoints()
        -- The native arrow is 21 units deep. Put its base on the border,
        -- instead of putting half of its artwork over the callout text.
        arrow:SetPoint("CENTER", bubble, side, x + gx / 4 * 10.5, y + gy / 4 * 10.5)
        arrow.targetNumber = bestArrow.number
        if arrow.degrees ~= degrees then
            SetClampedTextureRotation(arrow.Arrow, degrees)
            SetClampedTextureRotation(arrow.Glow, degrees)
            arrow.Glow:ClearAllPoints()
            arrow.Glow:SetPoint("CENTER", arrow.Arrow, "CENTER", gx, gy)
            arrow.degrees = degrees
        end
        arrow:Show()
    else arrow.targetNumber = nil; arrow:Hide() end
    local leaders = Tutorial.sortArrows
    if #connectorRects > 0 and targets[1] then
        local function Pixel(value) return math.floor(value * parentScale + 0.5) / parentScale end
        local railY, lowX, highX = bestY - bh - 18, bestX + bw / 2, bestX + bw / 2
        for _, rect in ipairs(connectorRects) do
            local x = Pixel(rect[1] + rect[3] / 2)
            lowX, highX = math.min(lowX, x), math.max(highX, x)
            railY = math.max(railY, rect[2] + 20)
        end
        if railY > bestY - bh and railY < bestY + 8 then railY = math.min(screenHeight - 6, bestY + 18) end
        railY = Pixel(railY)
        local linkX = Pixel(bestX + bw / 2)
        lowX, highX = Pixel(lowX), Pixel(highX)
        local function Segment(line, x1, y1, x2, y2)
            line:SetStartPoint("BOTTOMLEFT", UIParent, x1, y1)
            line:SetEndPoint("BOTTOMLEFT", UIParent, x2, y2)
            line:Show()
        end
        Segment(leaders.rail, lowX, railY, highX, railY)
        Segment(leaders.link, linkX, bestY - bh > railY and bestY - bh or bestY, linkX, railY)
        local headWidth, headHeight = Pixel(5), Pixel(7)
        for n, lines in ipairs(leaders.drops) do
            local rect = connectorRects[n]
            if rect then
                -- Keep the column's horizontal aim, but stop at the outside
                -- top edge of the combined header highlight.
                local x, y = Pixel(rect[1] + rect[3] / 2), targets[1][2]
                Segment(lines[1], x, railY, x, y)
                Segment(lines[2], x - headWidth, y + headHeight, x, y)
                Segment(lines[3], x + headWidth, y + headHeight, x, y)
            else for _, line in ipairs(lines) do line:Hide() end end
        end
        leaders:Show()
        arrow:Hide()
    else leaders:Hide() end
    UpdateInput(targets, screenHeight, inputWindows, inputRects)
    overlay:Show()
    bubble:Show()
end


local function MissingReason(step, context)
    if step.page == "listing" and Visible(Field(Field(context, "listing"), "LockedView")) then
        return "Only the group leader can configure a listing. Choose Next to continue."
    end
    if step[5]:match("^row%.") then return "Refresh for listings, or Next." end
    if step[5]:match("^details%.") then return "Select a listing, or Next." end
    if step[1] == "whispers" then return "No LFG chats yet." end
    return "Not available here."
end
local function ItemDescriptor(context, item, number)
    local descriptor = Descriptor(Resolve(context, item.key))
    descriptor.number = number
    descriptor.corner = item.corner or descriptor.corner
    if item.also then
        local bounds, clicks = {}, {}
        local function Add(other)
            if not descriptor.frame and other.frame then descriptor.frame = other.frame end
            if other.bounds then
                for _, frame in ipairs(other.bounds) do bounds[#bounds + 1] = frame end
            elseif other.frame then bounds[#bounds + 1] = other.frame end
            if other.frame then clicks[#clicks + 1] = other.frame end
            for _, control in ipairs(other.clicks or {}) do clicks[#clicks + 1] = control end
        end
        Add(descriptor)
        for _, key in ipairs(item.also) do Add(Descriptor(Resolve(context, key))) end
        descriptor.bounds, descriptor.clicks = bounds, clicks
    end
    return descriptor
end
function Tutorial:NotifyUIChanged()
    if not CanRun() then return false end
    if not active or refreshing then return end
    refreshing = true
    local context = Context()
    local finder = context and Field(context, "finder")
    if Combat() or not Visible(finder) then Hide(); refreshing = false; return end
    CreateUI()
    if not finderWatched[finder] and type(Field(finder, "HookScript")) == "function" then
        finderWatched[finder] = true
        finder:HookScript("OnHide", Hide)
        finder:HookScript("OnShow", function() if active then Tutorial:NotifyUIChanged() end end)
    end
    local step = steps[index]
    -- Follow the already-observed native form state without invoking native
    -- actions or preparation from this observer. No new polling is needed.
    local listing = Field(context, "listing")
    if (step[1] == "listingCategory" or step[1] == "listingActivities") and Visible(listing) then
        if step[1] == "listingCategory" and Visible(Field(listing, "ActivityView")) then
            index = index + 1
            preparationReason = nil
            Save("active")
            step = steps[index]
        elseif step[1] == "listingActivities" and Visible(Field(listing, "CategoryView"))
            and not Visible(Field(listing, "ActivityView")) then
            index = index - 1
            preparationReason = nil
            Save("active")
            step = steps[index]
        end
    end
    local page, tab, pageName = RequiredPage(step)
    local pageGate = page and not Visible(Field(context, page))
    current = { targets = {}, gate = pageGate,
        side = step.side, numbered = not pageGate and #step[4] > 1,
        step = step[1], final = step.final == true, blocked = {} }
    if step.page == "listing" then current.categoryBack = Field(context, "listingBack") end
    for _, key in ipairs({ "PostButton", "BackButton" }) do
        local control = Field(listing, key)
        if control and control ~= current.categoryBack then current.blocked[#current.blocked + 1] = control end
    end
    local text = {}
    if step.final then
        text[1] = addon.Locale.Text("May finding your next group be easier!\n\nQuestions, bug reports or feature requests? Join me on Discord:")
    elseif pageGate then
        local descriptor = Descriptor(Resolve(context, tab))
        descriptor.number = 1
        current.targets[1], current.frame = descriptor, descriptor.frame
        text[1] = preparationReason and addon.Locale.Text(preparationReason) or addon.Locale.Format("Open %s to continue.", addon.Locale.Text(pageName))

    else
        local visible = false
        for number, item in ipairs(step[4]) do
            local descriptor = ItemDescriptor(context, item, number)
            if descriptor.frame then
                local x, y, w, h = TargetRect(descriptor)
                if x then descriptor.rect = { x, y, w, h }
                else descriptor.frame = nil end
            end
            current.targets[number] = descriptor
            if descriptor.frame then
                current.frame, visible = current.frame or descriptor.frame, true
            end
            local explanation = addon.Locale.Text(item.adaptiveText and descriptor.text or item.text)
            if not descriptor.frame then explanation = descriptor.reason and addon.Locale.Text(descriptor.reason) or (explanation .. addon.Locale.Text(" (Unavailable.)")) end
            text[#text + 1] = #step[4] > 1 and ("%d. %s"):format(number, explanation) or explanation
        end
        if step.hint then text[#text + 1] = addon.Locale.Text(step.hint) end
        if not visible then text[#text + 1] = addon.Locale.Text(preparationReason or MissingReason(step, context)) end

    end
    if not current.gate and step.highlights then
        for _, key in ipairs(step.highlights) do
            current.targets[#current.targets + 1] = Descriptor(Resolve(context, key))
        end
    end
    if not current.gate and step.connectors then
        current.connectors = {}
        for _, key in ipairs(step.connectors) do
            local descriptor = Descriptor(Resolve(context, key))
            if descriptor.frame then
                local x, y, w, h = TargetRect(descriptor)
                if x then descriptor.rect = { x, y, w, h } end
            end
            current.connectors[#current.connectors + 1] = descriptor
        end
    end
    SetText(bubble.progress, ("%d / %d"):format(index, #steps))
    SetText(bubble.body, table.concat(text, "\n"))
    SetText(bubble.next.label, addon.Locale.Text(index == #steps and "Finish" or "Next"))
    if bubble.back and bubble.back:IsEnabled() ~= (index > 1) then bubble.back:SetEnabled(index > 1) end
    Position(context, current.frame)
    if not overlay:GetScript("OnUpdate") then elapsed = 0; overlay:SetScript("OnUpdate", UpdateOverlay) end
    refreshing = false
end
local function PrepareStep()
    preparationReason = nil
    if type(addon.PrepareTutorialStep) ~= "function" then return end
    local ok, ready, reason = pcall(addon.PrepareTutorialStep, steps[index][1], steps[index][5])
    if not ok then preparationReason = "Open the highlighted tab or panel to continue."
    elseif ready == false then preparationReason = Readable(reason, "string") end
end
local function ClosePanels()
    if type(addon.CloseTutorialPanels) == "function" then pcall(addon.CloseTutorialPanels) end
end
function Tutorial:Start(replay)
    if not CanRun() then return false end
    local account = AccountDatabase(false)
    if not replay and account and Readable(account.tutorialCompleted, "boolean") == true then return false end
    local state = Database(false)
    local status = state and Readable(state.status, "string")
    -- Carry forward this character's earlier Finish/Skip without clearing its
    -- progress or reading any other character's private settings.
    if status == "completed" or status == "skipped" then
        account = account or AccountDatabase(true)
        if account.tutorialCompleted ~= true then account.tutorialCompleted = true end
        if not replay then return false end
    end
    index = 1
    if not replay and status == "active" and Field(state, "version") == 2 then
        local savedID = Field(state, "stepID")
        if savedID == "listingPost" then savedID = "listingActivities" end
        for n, step in ipairs(steps) do if step[1] == savedID then index = n; break end end
    end
    active, preparationReason = true, nil
    if addon.WhatsNew then addon.WhatsNew:PauseForTutorial() end
    Save("active")
    PrepareStep()
    self:NotifyUIChanged()
    return true
end
function Tutorial:OnFinderShown()
    if not CanRun() then return false end
    if active then self:NotifyUIChanged(); return true end
    return self:Start(false)
end
function Tutorial:Next()
    if not CanRun() then return false end
    if not active or Combat() then return false end
    local context = Context()
    if not context or not Visible(Field(context, "finder")) then return false end
    if steps[index][1] == "listingCategory" then
        if Visible(Field(Field(context, "listing"), "LockedView")) then
            -- Blizzard owns this leader-only form. Skip its unavailable setup
            -- step without selecting a category or changing native controls.
            index = index + 1
        else
            local listing = addon.CreateListing
            if not listing or type(listing.SelectTutorialDefaultCategory) ~= "function"
                or listing:SelectTutorialDefaultCategory() ~= true then
                PrepareStep()
                self:NotifyUIChanged()
                return false
            end
        end
    end
    index = index + 1
    preparationReason = nil
    if index > #steps then
        index, active = #steps, false
        Save("completed")
        Hide()
        ClosePanels()
        if addon.WhatsNew then addon.WhatsNew:TryShow() end
    else
        PrepareStep()
        Save("active")
        self:NotifyUIChanged()
    end
    return true
end
function Tutorial:Back()
    if not CanRun() then return false end
    if not active or Combat() or index <= 1 then return false end
    local context = Context()
    if not context or not Visible(Field(context, "finder")) then return false end
    index = index - 1
    PrepareStep()
    Save("active")
    self:NotifyUIChanged()
    return true
end
function Tutorial:OnListingSelected(entry)
    if not Enabled() or not active or steps[index][1] ~= "openDetails" or Combat() then return false end
    if not Readable(entry, "table") or Field(entry, "isWhisper") == true then return false end
    local context = Context()
    if not context or not Visible(Field(Field(context, "panel"), "details")) then return false end
    return self:Next()
end
function Tutorial:Skip()
    if not CanRun() then return false end
    if not active then return false end
    active = false
    Save("skipped")
    Hide()
    ClosePanels()
    if addon.WhatsNew then addon.WhatsNew:TryShow() end
    return true
end
function Tutorial:IsActive() return Enabled() and active or false end
function Tutorial:GetStep() return index, steps[index][1], #steps end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then Hide()
    elseif active then Tutorial:NotifyUIChanged() end
end)
