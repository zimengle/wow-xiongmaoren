local addonName = ...
local addon = LFGEnhanced
local theme = addon.Theme and addon.Theme.colors
local InvitePopup = {}
addon.InvitePopup = InvitePopup

local WIDTH, INSET, VISIBLE_ROWS = 328, 16, 5
local ROW_HEIGHT = addon.GroupRosterRowHeight
local roles = {
    { key = "TANK", label = TANK or "Tank", global = "LFGInvitePopupRoleButtonTank" },
    { key = "HEALER", label = HEALER or "Healer", global = "LFGInvitePopupRoleButtonHealer" },
    { key = "DAMAGER", label = DAMAGER or "DPS", global = "LFGInvitePopupRoleButtonDPS" },
}
local popup, ui, nativeView, inviter, active, contextQueued, refreshing
local roleView, RestoreStandardView, ActivateRoleView
local applyOptionsPending
local standardViews = setmetatable({}, { __mode = "k" })
local partyInviteVersion = 0
local pendingStandard

local function ThemeEnabled()
    return not addon.Options or not addon.Options.IsFeatureEnabled or addon.Options:IsFeatureEnabled("themedInvites")
end

local function HasOwnListing()
    if not C_LFGList or type(C_LFGList.HasActiveEntryInfo) ~= "function" then return false end
    return addon.Filters.Readable(C_LFGList.HasActiveEntryInfo(), "boolean") == true
end

local function RestoreUnlistedView(view)
    if not view or not view.decorated then return end
    if InCombatLockdown() and view.frame:IsProtected() then
        applyOptionsPending = true
        return
    end
    RestoreStandardView(view)
end

local function Label(parent, text, font)
    local label = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
    label:SetText(text or "")
    label:SetJustifyH("LEFT")
    return label
end

local function SetTop(region, parent, y, width)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", INSET, -y)
    region:SetWidth(width or WIDTH - INSET * 2)
end

local function PlainInviter(name)
    name = addon.Filters.Readable(name, "string")
    if name then
        -- The native social relationship code may wrap the inviter in a color.
        return name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    end
end

local function InvitationWarning(message)
    return message:gsub("|n", "\n"):match("^[^\r\n]*[\r\n]+(.*)$") or ""
end

local function InviterMember(view, listing)
    local inbox = addon.WhisperInbox
    local id = view.inviter and inbox:ConversationID(view.inviter)
    if not listing or not id then return end
    local leader = listing.leader
    if leader and inbox:ConversationID(leader.name) == id then return leader end
    -- Members other than the leader can also send invitations. Match the
    -- inviter's identity instead of borrowing the leader's class or role.
    for _, member in ipairs(listing.members or {}) do
        if inbox:ConversationID(member.name) == id then return member end
    end
end

local function SetRoster(view, listing, resetScroll)
    local ui = view.ui
    local previousOverflow = ui.content:GetHeight() > VISIBLE_ROWS * ROW_HEIGHT
    local width = WIDTH - INSET * 2 - (previousOverflow and 12 or 0)
    local contentHeight = ui.layoutRoster(listing, width, listing and listing.isDelisted, view.checks)
    local viewport = math.min(contentHeight, VISIBLE_ROWS * ROW_HEIGHT)
    local maxScroll = math.max(0, contentHeight - viewport)
    -- The previous height is only a hint; verify before deciding the width.
    if (maxScroll > 0) ~= previousOverflow then
        width = WIDTH - INSET * 2 - (maxScroll > 0 and 12 or 0)
        contentHeight = ui.layoutRoster(listing, width, listing and listing.isDelisted, view.checks)
        maxScroll = math.max(0, contentHeight - viewport)
    end
    ui.scroll:SetHeight(math.max(1, viewport))
    ui.content:SetHeight(math.max(1, contentHeight))
    local offset = resetScroll and 0 or math.min(maxScroll, ui.slider:GetValue() or 0)
    ui.slider:SetMinMaxValues(0, maxScroll)
    ui.slider:SetShown(maxScroll > 0)
    ui.slider:SetValue(offset)
    ui.scroll:SetVerticalScroll(offset)
    return viewport
end

local function StopLocationUpdates(view)
    if view.ui.cooldown then view.ui.cooldown:Stop() end
    if view.locationTicker then
        view.locationTicker:Cancel()
        view.locationTicker = nil
    end
end

local function UpdateLocationButton(view)
    local button, checks, listing = view.ui.checkLocation, view.checks, view.listing
    local member = listing and checks and addon.NextLocationMember(listing, checks)
    button:SetShown(listing ~= nil and listing.numMembers > 1 and checks ~= nil)
    if not button:IsShown() or not view.frame:IsVisible() then
        StopLocationUpdates(view)
        return
    end
    button:SetEnabled(member ~= nil and checks:CanCheck())
    view.ui.cooldown:Refresh(checks)
    if not view.locationTicker then
        view.locationTicker = C_Timer.NewTicker(1, function() UpdateLocationButton(view) end)
    end
end

local function LayoutActions(view)
    local parent, inset, bottom = view.frame, INSET, 14
    if view.buttonContainer then
        parent, inset, bottom = view.buttonContainer, 0, 0
        parent:ClearAllPoints()
        parent:SetPoint("BOTTOMLEFT", view.frame, "BOTTOMLEFT", INSET, 14)
        parent:SetSize(WIDTH - INSET * 2, 28)
        if parent.SetFixedSize then parent:SetFixedSize(WIDTH - INSET * 2, 28) end
    end
    for index, button in ipairs({ view.accept, view.decline }) do
        button:ClearAllPoints()
        button:SetSize((WIDTH - INSET * 2 - 8) / 2, 28)
        button:SetPoint(index == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", parent,
            index == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", index == 1 and inset or -inset, bottom)
    end
end

local function RenderView(view, listing, resetScroll)
    local ui, popup = view.ui, view.frame
    if view.standard then
        if popup.which ~= "PARTY_INVITE" then RestoreStandardView(view); return end
        local message = addon.Filters.Readable(view.sourceText:GetText(), "string")
        if not message or message == "" then RestoreStandardView(view); return end
        -- A pooled native dialog may already contain the next invitation. Wait
        -- for its event adapter before pairing that message with a new roster.
        if message ~= view.sourceMessage then return end
        -- Blizzard puts the invitation on the first line. Keep the following
        -- localized warning paragraphs separate from the inviter's name.
        local warning = InvitationWarning(message)
        view.warning:SetText(warning)
        view.warning:SetShown(warning:find("%S") ~= nil)
    end
    view.listing = listing
    if view.native then view.checks = addon.RosterWho end
    local title = view.title
    local member = InviterMember(view, listing)
    local name = view.inviter or UNKNOWN or "Unknown player"
    local icons = addon.GroupRosterMemberDetails(member)
    title:SetText(name .. (icons ~= "" and "  " .. icons or ""))
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", INSET, -38)
    title:SetWidth(WIDTH - INSET * 2)
    title:SetHeight(0)
    title:SetJustifyH("CENTER")
    addon.StyleActivityTitle(title)
    if member and member.class then title:SetTextColor(addon.GroupRosterClassColor(member.class)) end
    title:SetWordWrap(true)
    local titleHeight = addon.Filters.Readable(title:GetStringHeight(), "number") or 38
    local y = 38 + math.max(18, titleHeight) + 16
    local activity = listing and (view.native and addon.InviteContext.GetActivityText(listing)
        or table.concat(listing.activities or {}, ", "))
    if activity == "" then activity = listing and listing.activity end
    ui.activity:SetText(activity or (listing and addon.Locale.Text("Dungeon Finder group") or addon.Locale.Text("Group details unavailable")))
    SetTop(ui.activity, popup, y)
    y = y + math.max(22, ui.activity:GetStringHeight()) + 10
    local partyGUID = listing and listing.partyGUID
    local rosterHeight = SetRoster(view, listing, resetScroll or ui.partyGUID ~= partyGUID)
    ui.partyGUID, ui.resultID = partyGUID, listing and listing.id
    ui.group:SetShown(listing ~= nil)
    ui.scroll:SetShown(listing ~= nil and rosterHeight > 0)
    ui.unavailable:SetShown(listing == nil or rosterHeight == 0)
    if listing then
        ui.group:SetText(addon.Locale.Format("Group Finder listing (%d)", listing.numMembers))
        SetTop(ui.group, popup, y)
        y = y + 22
        SetTop(ui.scroll, popup, y)
        ui.slider:ClearAllPoints()
        ui.slider:SetPoint("TOPRIGHT", ui.scroll, "TOPRIGHT", 0, -2)
        ui.slider:SetPoint("BOTTOMRIGHT", ui.scroll, "BOTTOMRIGHT", 0, 2)
        if rosterHeight > 0 then y = y + rosterHeight + 14 end
    end
    if not listing or rosterHeight == 0 then
        ui.unavailable:SetText(listing and addon.Locale.Text("Player details are unavailable.")
            or (#view.roles > 0 and addon.Locale.Text("No matching current listing is available. You can still choose your role and respond below.")
                or addon.Locale.Text("No matching current listing is available. You can still respond below.")))
        SetTop(ui.unavailable, popup, y)
        y = y + ui.unavailable:GetStringHeight() + 16
    end
    ui.footer:SetShown(listing ~= nil)
    if listing then
        SetTop(ui.footer, popup, y)
        local style = listing.playstyle
        ui.playstyle:SetText("|cffffd100" .. (GROUP_FINDER_FILTER_PLAYSTYLE or "Playstyle")
            .. ":|r " .. (style and style ~= "" and style or "Unavailable"))
        UpdateLocationButton(view)
        ui.playstyle:SetWidth(WIDTH - INSET * 2 - (ui.checkLocation:IsShown() and 126 or 0))
        y = y + 36
    else
        UpdateLocationButton(view)
    end
    SetTop(ui.rule, popup, y)
    ui.choose:SetShown(#view.roles > 0)
    if #view.roles > 0 then
        SetTop(ui.choose, popup, y + 12)
        y = y + 34
        for index, button in ipairs(view.roles) do
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", popup, "TOPLEFT", 42 + (index - 1) * 96, -y)
            button:SetSize(52, 52)
            ui.roleLabels[index]:SetAlpha(button:IsEnabled() and 1 or 0.4)
        end
        y = y + 82
    else
        y = y + 16
    end
    local warning = view.warning
    local warningText = warning and addon.Filters.Readable(warning:GetText(), "string")
    local hasWarning = warning and type(warningText) == "string" and warningText:find("%S") ~= nil and warning:IsShown()
    if warning then warning:SetShown(hasWarning == true) end
    if hasWarning then
        SetTop(warning, popup, y)
        warning:SetHeight(0)
        warning:SetJustifyH("LEFT")
        warning:SetFontObject(GameFontHighlightSmall)
        y = y + (addon.Filters.Readable(warning:GetStringHeight(), "number") or 52) + 12
    end
    ui.height = y + 42
    if view.standard then
        popup.skipChildLayout = true
        if popup.SetFixedSize then popup:SetFixedSize(WIDTH, ui.height) end
        LayoutActions(view)
    end
    popup:SetSize(WIDTH, ui.height)
end

local function Render(resetScroll, listing, resolved)
    if not active or refreshing then return end
    if not HasOwnListing() then RestoreUnlistedView(nativeView); return end
    refreshing = true
    if not resolved then listing = addon.InviteContext.Resolve(inviter) end
    RenderView(nativeView, listing, resetScroll)
    refreshing = false
end

local function CreateView(view)
    local frame, popup = view.frame, view.frame
    if view.sourceText then
        popup = CreateFrame("Frame", nil, frame)
        popup.ignoreInLayout = true
        popup:SetAllPoints(frame)
        popup:EnableMouse(false)
        view.panel = popup
        view.title = Label(popup, "")
        view.warning = Label(popup, "", "GameFontHighlightSmall")
        view.warning:Hide()
        popup:Hide()
    end
    local ui = { roleLabels = {} }
    view.ui = ui
    local backdrop = CreateFrame("Frame", nil, popup, "BackdropTemplate")
    backdrop:SetAllPoints()
    backdrop:EnableMouse(false)
    backdrop:SetFrameLevel(popup:GetFrameLevel())
    backdrop:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
    backdrop:SetBackdropBorderColor(unpack(theme and theme.border or { 0.71, 0.56, 0.33, 0.95 }))
    if popup.Border then popup.Border:Hide() end
    local background = popup:CreateTexture(nil, "BACKGROUND", nil, -7)
    background:SetPoint("TOPLEFT", 3, -3)
    background:SetPoint("BOTTOMRIGHT", -3, 3)
    if theme and theme.stockButtons then
        background:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background")
        if theme.artTint then background:SetVertexColor(unpack(theme.artTint)) end
    else
        background:SetColorTexture(unpack(theme and theme.panel or { 0.10, 0.081, 0.067, 1 }))
    end
    local headerFill = popup:CreateTexture(nil, "BACKGROUND", nil, -6)
    headerFill:SetPoint("TOPLEFT", 4, -4)
    headerFill:SetPoint("TOPRIGHT", -4, -4)
    headerFill:SetHeight(31)
    if theme and theme.flat then
        headerFill:SetColorTexture(unpack(theme.headerTop))
    else
        headerFill:SetColorTexture(1, 1, 1, 1)
        headerFill:SetGradient("VERTICAL", CreateColor(unpack(theme and theme.headerBottom or { 0.10, 0.081, 0.067, 0 })),
            CreateColor(unpack(theme and theme.headerTop or { 0.24, 0.195, 0.14, 1 })))
    end
    ui.heading = Label(popup, addon.Locale.Text("Group invitation"), "GameFontNormalLarge")
    SetTop(ui.heading, popup, 14)
    ui.heading:SetJustifyH("CENTER")
    if theme and theme.heading then ui.heading:SetTextColor(unpack(theme.heading)) end
    ui.activity = Label(popup, "")
    addon.StyleActivityTitle(ui.activity)
    ui.activity:SetWordWrap(true)
    ui.activity:SetMaxLines(2)
    ui.group = Label(popup, "", "GameFontNormal")
    if theme and theme.heading then ui.group:SetTextColor(unpack(theme.heading)) end
    ui.unavailable = Label(popup, "", "GameFontHighlightSmall")
    ui.unavailable:SetTextColor(unpack(theme and theme.muted or { 0.76, 0.71, 0.61 }))
    ui.unavailable:SetWordWrap(true)
    ui.footer = CreateFrame("Frame", nil, popup)
    ui.footer:SetHeight(22)
    ui.playstyle = Label(ui.footer, "", "GameFontHighlightSmall")
    ui.playstyle:SetPoint("LEFT")
    ui.playstyle:SetWordWrap(false)
    ui.playstyle:SetMaxLines(1)
    if theme and theme.text then ui.playstyle:SetTextColor(unpack(theme.text)) end
    local check, caption = addon.CreateWarmPanelButton(ui.footer, Label, "Check Locations")
    ui.checkLocation = check
    check:SetSize(118, 22)
    check:SetPoint("RIGHT")
    caption:SetPoint("TOPLEFT", check, "TOPLEFT", 4, 1)
    caption:SetPoint("BOTTOMRIGHT", check, "BOTTOMRIGHT", -4, 1)
    ui.cooldown = addon.CreateLocationCooldownBorder(check, function() UpdateLocationButton(view) end)
    check:SetScript("OnClick", function()
        local listing, checks = view.listing, view.checks
        if not listing or not checks or not checks:CanCheck() then return end
        local name, areaName = addon.NextLocationMember(listing, checks)
        if name then
            checks:Check(name, areaName)
            UpdateLocationButton(view)
        end
    end)
    frame:HookScript("OnHide", function() StopLocationUpdates(view) end)
    ui.choose = Label(popup, addon.Locale.Text("Choose your role"), "GameFontNormal")
    if theme and theme.heading then ui.choose:SetTextColor(unpack(theme.heading)) end
    ui.rule = popup:CreateTexture(nil, "ARTWORK")
    ui.rule:SetHeight(1)
    ui.rule:SetColorTexture(unpack(theme and theme.rowRule or { 0.71, 0.56, 0.33, 0.45 }))
    ui.scroll = CreateFrame("ScrollFrame", nil, popup)
    ui.content = CreateFrame("Frame", nil, ui.scroll)
    ui.scroll:SetScrollChild(ui.content)
    ui.scroll:EnableMouseWheel(true)
    ui.slider = CreateFrame("Slider", nil, popup)
    ui.slider:SetWidth(6)
    ui.slider:EnableMouse(true)
    ui.slider:SetOrientation("VERTICAL")
    ui.slider:SetValueStep(1)
    local thumb = ui.slider:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(4, 24)
    thumb:SetColorTexture(unpack(theme and theme.scroll or { 0.71, 0.56, 0.33, 0.9 }))
    ui.slider:SetThumbTexture(thumb)
    ui.slider:SetScript("OnValueChanged", function(_, value) ui.scroll:SetVerticalScroll(value) end)
    ui.scroll:SetScript("OnMouseWheel", function(_, delta)
        local minimum, maximum = ui.slider:GetMinMaxValues()
        ui.slider:SetValue(math.max(minimum, math.min(maximum, ui.slider:GetValue() - delta * ROW_HEIGHT)))
    end)
    ui.layoutRoster = addon.CreateGroupRoster(ui.content, {
        label = Label,
        memberDetails = addon.GroupRosterMemberDetails,
        classColor = addon.GroupRosterClassColor,
        tooltip = GameTooltip,
    }, ui.scroll:GetScript("OnMouseWheel"))
    for index, button in ipairs(view.roles) do
        local role = roles[index]
        local label = Label(button, role.label, "GameFontNormalSmall")
        label:SetPoint("TOP", button, "BOTTOM", 0, -7)
        ui.roleLabels[index] = label
    end
    ui.buttonSkins = { addon.StyleNativeInviteButton(view.accept, Label, false),
        addon.StyleNativeInviteButton(view.decline, Label, true) }
    LayoutActions(view)
    popup:SetClampedToScreen(true)
    if addon.Gamepad then
        local root = addon.Gamepad:RegisterRoot(popup, "Group invitation", 75, function()
            -- Back moves focus to Decline; declining still requires a separate Select press.
            addon.Gamepad:SetFocus(view.decline)
        end, function() return view.roles[1] or view.accept end)
        -- Standard invitations keep their native buttons outside the themed child panel.
        root.managedInput = true
        root.nativeHost = view.native and frame or nil
        root.navigationRows = function()
            local rows, roleControls = {}, {}
            for _, roleButton in ipairs(view.roles) do
                if roleButton:IsVisible() and roleButton:IsEnabled() then roleControls[#roleControls + 1] = roleButton end
            end
            if #roleControls > 0 then rows[#rows + 1] = { controls = roleControls } end
            if ui.checkLocation:IsVisible() and ui.checkLocation:IsEnabled() then rows[#rows + 1] = { controls = { ui.checkLocation } } end
            local actions = {}
            for _, action in ipairs({ view.accept, view.decline }) do
                if action:IsVisible() and action:IsEnabled() then actions[#actions + 1] = action end
            end
            if #actions > 0 then rows[#rows + 1] = { controls = actions } end
            return rows
        end
        frame:HookScript("OnShow", function()
            root.lastFocus = nil
            addon.Gamepad:QueueRefresh()
        end)
        frame:HookScript("OnHide", function() addon.Gamepad:QueueRefresh() end)
        root.extra = { view.accept, view.decline }
        for _, roleButton in ipairs(view.roles) do root.extra[#root.extra + 1] = roleButton end
        addon.Gamepad:RegisterControl(view.accept, ACCEPT or "Accept", { nativeAction = view.native == true })
        addon.Gamepad:RegisterControl(view.decline, DECLINE or "Decline", { nativeAction = view.native == true, backTarget = true })
        for index, roleButton in ipairs(view.roles) do
            addon.Gamepad:RegisterControl(roleButton, roles[index].label, { nativeAction = view.native == true })
            if roleButton.checkButton then addon.Gamepad:RegisterControl(roleButton.checkButton, roles[index].label, { skip = true }) end
        end
    end
    return view
end

local function CaptureGeometry(frame)
    local points = {}
    for index = 1, frame:GetNumPoints() do points[index] = { frame:GetPoint(index) } end
    return { points = points, width = frame:GetWidth(), height = frame:GetHeight(), scale = frame:GetScale(),
        fixedWidth = frame.fixedWidth, fixedHeight = frame.fixedHeight, skipChildLayout = frame.skipChildLayout }
end

local function RestoreGeometry(frame, state, preservePosition)
    frame.fixedWidth, frame.fixedHeight, frame.skipChildLayout = state.fixedWidth, state.fixedHeight, state.skipChildLayout
    if not preservePosition then
        frame:ClearAllPoints()
        for _, point in ipairs(state.points) do frame:SetPoint(unpack(point)) end
    end
    frame:SetSize(state.width, state.height)
    if not preservePosition then frame:SetScale(state.scale) end
end

local function CaptureButton(button)
    local function TextureOrEmpty(texture)
        if texture then return texture end
        -- Native template buttons can have no pressed/disabled asset. This
        -- client rejects nil in the setters, so restore an invisible asset.
        -- Once restored, the getter returns it on later captures: no new
        -- fallback textures are allocated on repeated theme toggles.
        local empty = button:CreateTexture(nil, "ARTWORK")
        empty:SetAllPoints(button)
        empty:SetColorTexture(0, 0, 0, 0)
        empty:Hide()
        return empty
    end
    local state = { geometry = CaptureGeometry(button), regions = {}, label = button.label,
        pushed = TextureOrEmpty(button:GetPushedTexture()), disabled = TextureOrEmpty(button:GetDisabledTexture()) }
    local function Add(region)
        if region then state.regions[#state.regions + 1] = { region = region, alpha = region:GetAlpha(), shown = region:IsShown() } end
    end
    for _, getter in ipairs({ "GetNormalTexture", "GetHighlightTexture", "GetPushedTexture", "GetDisabledTexture", "GetFontString" }) do
        Add(button[getter](button))
    end
    for _, key in ipairs({ "Left", "Middle", "Right", "Flash" }) do Add(button[key]) end
    return state
end

local function CaptureStandard(view)
    local frame = view.frame
    local state = { geometry = CaptureGeometry(frame), textAlpha = view.sourceText:GetAlpha(), visuals = {},
        buttons = { CaptureButton(view.accept), CaptureButton(view.decline) } }
    if view.buttonContainer then state.container = CaptureGeometry(view.buttonContainer) end
    if view.sourceWarning then state.warningAlpha = view.sourceWarning:GetAlpha() end
    state.roles = {}
    for index, role in ipairs(view.roles) do state.roles[index] = CaptureGeometry(role) end
    for _, region in pairs({ background = frame.BG, border = frame.Border, nineSlice = frame.NineSlice }) do
        state.visuals[#state.visuals + 1] = { region = region, shown = region:IsShown() }
    end
    return state
end

local function ApplyStandard(view)
    view.decorated = true
    view.sourceText:SetAlpha(0)
    if view.sourceWarning then view.sourceWarning:SetAlpha(0) end
    for _, saved in ipairs(view.original.visuals) do saved.region:Hide() end
    for index, button in ipairs({ view.accept, view.decline }) do
        for _, saved in ipairs(view.original.buttons[index].regions) do saved.region:SetAlpha(0); saved.region:Hide() end
        local skin = view.ui.buttonSkins[index]
        skin.active = true
        button.label = skin.label
        skin.RefreshCaption()
        for _, region in ipairs({ skin.border, skin.paper, skin.highlight, skin.label }) do region:Show() end
        button:SetPushedTexture(skin.pressed)
        button:SetDisabledTexture(skin.disabled)
    end
    view.panel:Show()
end

RestoreStandardView = function(view)
    if not view.decorated then return end
    view.decorated = false
    StopLocationUpdates(view)
    if nativeView == view then
        active, inviter = false, nil
    end
    view.panel:Hide()
    local state = view.original
    view.sourceText:SetAlpha(state.textAlpha)
    if view.sourceWarning then view.sourceWarning:SetAlpha(state.warningAlpha) end
    for index, role in ipairs(view.roles) do RestoreGeometry(role, state.roles[index]) end
    for _, saved in ipairs(state.visuals) do saved.region:SetShown(saved.shown) end
    for index, button in ipairs({ view.accept, view.decline }) do
        local saved, skin = state.buttons[index], view.ui.buttonSkins[index]
        skin.active = false
        button:SetPushedTexture(saved.pushed)
        button:SetDisabledTexture(saved.disabled)
        for _, region in ipairs({ skin.border, skin.paper, skin.highlight, skin.label, skin.pressed, skin.disabled }) do region:Hide() end
        for _, original in ipairs(saved.regions) do
            original.region:SetAlpha(original.alpha)
            original.region:SetShown(original.shown)
        end
        button.label = saved.label
        RestoreGeometry(button, saved.geometry)
    end
    if state.container then RestoreGeometry(view.buttonContainer, state.container) end
    -- Blizzard may have restacked this dialog while it was decorated.
    -- Restore its themed dimensions without overwriting native anchors or scale.
    RestoreGeometry(view.frame, state.geometry, true)
    view.listing = nil
end

local function ActivateView(view, name, listing, resolved)
    if nativeView and nativeView ~= view then StopLocationUpdates(nativeView) end
    nativeView, popup, ui = view, view.frame, view.ui
    inviter, active = PlainInviter(name), true
    view.inviter = inviter
    Render(true, listing, resolved)
end

local function ShowStandardInvite(name)
    if not ThemeEnabled() then return end
    name = PlainInviter(name)
    local frame = StaticPopup_FindVisible and StaticPopup_FindVisible("PARTY_INVITE")
    if not frame then pendingStandard = nil; return end
    if not frame:IsShown() or frame:IsForbidden()
        or (InCombatLockdown() and frame:IsProtected()) or not frame.GetButton1
        or not frame.GetButton2 or not frame.GetTextFontString then return end
    if not HasOwnListing() then
        pendingStandard = nil
        RestoreUnlistedView(standardViews[frame])
        return
    end
    local listing = addon.InviteContext.Resolve(name)
    local text, accept, decline = frame:GetTextFontString(), frame:GetButton1(), frame:GetButton2()
    local message = text and addon.Filters.Readable(text:GetText(), "string")
    -- An unreadable message must stay on Blizzard's own visible text region.
    if not message or message == "" or not accept or not decline
        or not accept:GetPushedTexture() or not accept:GetDisabledTexture()
        or not decline:GetPushedTexture() or not decline:GetDisabledTexture() then return end
    local view = standardViews[frame]
    if not view then
        view = { native = true, standard = true, frame = frame, sourceText = text, roles = {},
            accept = accept, decline = decline, buttonContainer = frame.ButtonContainer }
        view.original = CaptureStandard(view)
        CreateView(view)
        standardViews[frame] = view
        frame:HookScript("OnHide", function() RestoreStandardView(view) end)
        if type(frame.Resize) == "function" then
            hooksecurefunc(frame, "Resize", function()
                if not view.decorated or view.resizeQueued then return end
                view.resizeQueued = true
                C_Timer.After(0, function()
                    view.resizeQueued = false
                    if view.decorated and active and nativeView == view and frame:IsShown() then Render() end
                end)
            end)
        end
    elseif not view.decorated then
        view.original = CaptureStandard(view)
    end
    if not view.decorated then ApplyStandard(view) end
    view.sourceMessage = message
    pendingStandard = nil
    ActivateView(view, name, listing, true)
end

local function QueueStandardInvite(name, tank, healer, damage, _, _, _, _, questSession)
    partyInviteVersion = partyInviteVersion + 1
    local version = partyInviteVersion
    pendingStandard = nil
    for _, value in pairs({ tank = tank, healer = healer, damage = damage, questSession = questSession }) do
        local flag = addon.Filters.Readable(value, "boolean")
        if flag == true or (flag == nil and type(value) ~= "nil") then return end
    end
    pendingStandard = { name = name, version = version }
    if not ThemeEnabled() then return end
    -- Native and addon event handlers may run in either order. Read the fully
    -- initialized native dialog after this event dispatch has finished.
    C_Timer.After(0, function()
        if version == partyInviteVersion then ShowStandardInvite(name) end
    end)
end

local function Attach()
    if addon.Theme and addon.Theme.IsInitialized and not addon.Theme.IsInitialized() then return end
    if not ThemeEnabled() then return end
    if roleView or not LFGInvitePopup or not LFGInvitePopupText or not LFGInvitePopupAcceptButton
        or not LFGInvitePopupDeclineButton or type(LFGInvitePopup_Update) ~= "function" then return end
    for _, role in ipairs(roles) do if not _G[role.global] then return end end
    if LFGInvitePopup:IsForbidden() or (InCombatLockdown() and LFGInvitePopup:IsProtected()) then return end
    local rolePopup = LFGInvitePopup
    roleView = { native = true, frame = rolePopup, sourceText = LFGInvitePopupText,
        sourceWarning = rolePopup.QueueWarningText, roles = { LFGInvitePopupRoleButtonTank,
            LFGInvitePopupRoleButtonHealer, LFGInvitePopupRoleButtonDPS },
        accept = LFGInvitePopupAcceptButton, decline = LFGInvitePopupDeclineButton }
    roleView.original = CaptureStandard(roleView)
    CreateView(roleView)
    -- Both native invitation kinds use the same reversible decoration. Native
    -- labels and callbacks stay intact beneath an addon-owned presentation.
    roleView.decorated = true
    RestoreStandardView(roleView)
    if not active then
        nativeView, popup, ui = roleView, rolePopup, roleView.ui
    end
    rolePopup:HookScript("OnHide", function()
        RestoreStandardView(roleView)
    end)
    -- Never replace native scripts: their role restrictions, acceptance arguments,
    -- cancellation and countdown remain under Blizzard's control.
    hooksecurefunc("LFGInvitePopup_Update", function(name)
        roleView.inviter = PlainInviter(name)
        if not ThemeEnabled() then return end
        ActivateRoleView(name)
    end)
    if rolePopup:IsShown() then
        -- An already-open invitation has no reliable inviter identity here.
        ActivateRoleView(roleView.inviter)
    end
end

ActivateRoleView = function(name)
    if not roleView or not ThemeEnabled() then return end
    if not HasOwnListing() then RestoreUnlistedView(roleView); return end
    if not roleView.decorated then
        roleView.original = CaptureStandard(roleView)
        ApplyStandard(roleView)
    end
    local source = roleView.sourceWarning
    local warning = source and addon.Filters.Readable(source:GetText(), "string") or ""
    roleView.warning:SetText(warning or "")
    roleView.warning:SetShown(source ~= nil and source:IsShown() and warning ~= nil and warning ~= "")
    ActivateView(roleView, name)
end

function InvitePopup:ApplyOptions()
    for _, view in pairs(standardViews) do
        if view.decorated and InCombatLockdown() and view.frame:IsProtected() then applyOptionsPending = true; return end
    end
    if roleView and InCombatLockdown() and roleView.frame:IsProtected() then applyOptionsPending = true; return end
    applyOptionsPending = nil
    if not ThemeEnabled() then
        for _, view in pairs(standardViews) do RestoreStandardView(view) end
        if roleView then RestoreStandardView(roleView) end
    else
        Attach()
        if roleView and roleView.frame:IsShown() then
            ActivateRoleView(roleView.inviter)
        elseif pendingStandard and pendingStandard.version == partyInviteVersion then
            ShowStandardInvite(pendingStandard.name)
        else
            for _, view in pairs(standardViews) do
                if view.frame:IsShown() and view.frame.which == "PARTY_INVITE" then
                    ShowStandardInvite(view.inviter)
                    break
                end
            end
        end
    end
    if addon.Gamepad then addon.Gamepad:QueueRefresh() end
end

if addon.Options and addon.Options.AddListener then
    addon.Options:AddListener(function(key) if key == "features" then InvitePopup:ApplyOptions() end end)
end

function InvitePopup:RefreshLocations(checks)
    for _, view in pairs({ native = nativeView }) do
        if view.checks == checks and view.listing and view.frame:IsVisible() then
            SetRoster(view, view.listing, false)
            UpdateLocationButton(view)
        end
    end
end

addon.RosterWho:AddListener(function(checks) InvitePopup:RefreshLocations(checks) end)

local events = CreateFrame("Frame")
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN",
    "PLAYER_REGEN_ENABLED", "PARTY_INVITE_REQUEST", "PARTY_INVITE_CANCEL", "LFG_LIST_SEARCH_RESULTS_RECEIVED",
    "LFG_LIST_SEARCH_RESULT_UPDATED", "LFG_LIST_UPDATE_SEARCH_RESULTS", "LFG_LIST_ACTIVE_ENTRY_UPDATE" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, resultID, ...)
    if event == "ADDON_LOADED" and resultID == addonName and addon.Theme and addon.Theme.IsInitialized
        and not addon.Theme.IsInitialized() then
        if addon.Locale and addon.Locale.Initialize then addon.Locale.Initialize() end
        addon.Theme:Initialize(addon.Options:GetTheme())
    end
    if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
        if active and popup:IsShown() and not HasOwnListing() then RestoreUnlistedView(nativeView) end
        return
    end
    if event == "PLAYER_LOGIN" or (event == "ADDON_LOADED" and resultID == addonName) then InvitePopup:ApplyOptions() end
    if event == "PLAYER_REGEN_ENABLED" and applyOptionsPending then InvitePopup:ApplyOptions() end
    if event == "PARTY_INVITE_REQUEST" then
        QueueStandardInvite(resultID, ...)
    elseif event == "PARTY_INVITE_CANCEL" then
        partyInviteVersion = partyInviteVersion + 1
        pendingStandard = nil
    end
    if not roleView then Attach() end
    if pendingStandard and (event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" or event == "LFG_LIST_SEARCH_RESULT_UPDATED"
        or event == "LFG_LIST_UPDATE_SEARCH_RESULTS") then
        local pending = pendingStandard
        if pending.version == partyInviteVersion then ShowStandardInvite(pending.name) end
    end
    if not active or not popup:IsShown() then
        return
    end
    if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" or event == "LFG_LIST_SEARCH_RESULT_UPDATED"
        or event == "LFG_LIST_UPDATE_SEARCH_RESULTS" then
        if event == "LFG_LIST_SEARCH_RESULT_UPDATED" and ui.resultID
            and addon.Filters.Readable(resultID, "number") ~= ui.resultID then return end
        if contextQueued then return end
        contextQueued = true
        C_Timer.After(0, function()
            contextQueued = false
            if active and popup:IsShown() then Render() end
        end)
    end
end)
Attach()

