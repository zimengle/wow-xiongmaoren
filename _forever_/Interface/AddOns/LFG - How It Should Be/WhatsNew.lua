local addonName = ...
local addon = LFGEnhanced
local theme = addon.Theme and addon.Theme.colors
local WhatsNew = {}
addon.WhatsNew = WhatsNew

local FEATURE = "listingLocations"
local WIDTH, HEIGHT = 620, 542
local window, ready
local pending = true
local events = CreateFrame("Frame")

local function Accessible(value)
    return not canaccessvalue or canaccessvalue(value)
end

local function NoticeState(create)
    local db = LFGEnhancedAccountDB
    if not Accessible(db) then return nil, false end
    if db == nil then
        if not create then return nil, true end
        db = {}
        LFGEnhancedAccountDB = db
    elseif type(db) ~= "table" then return nil, false end
    local state = db.whatsNew
    if not Accessible(state) then return nil, false end
    if state == nil then
        if not create then return nil, true end
        state = {}
        db.whatsNew = state
    elseif type(state) ~= "table" then return nil, false end
    local seen = state[FEATURE]
    if not Accessible(seen) or seen ~= nil and type(seen) ~= "boolean" then return nil, false end
    return state, true
end

local function Stop()
    pending = false
    events:UnregisterAllEvents()
end

function WhatsNew:Dismiss()
    if not self:IsShown() then return false end
    window:Hide()
    return true
end

local function Label(parent, text, font)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(addon.Locale.Font(font or GameFontHighlight))
    label:SetText(text)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    if theme and theme.text then label:SetTextColor(unpack(theme.text)) end
    return label
end

local function CreateWindow()
    local frame = CreateFrame("Frame", "LFGEnhancedWhatsNewFrame", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetFrameLevel(30)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    frame:SetBackdropColor(unpack(theme and theme.window or { 0.095, 0.075, 0.058, 0.98 }))
    frame:SetBackdropBorderColor(unpack(theme and theme.border or { 0.71, 0.56, 0.33, 1 }))
    frame:Hide()

    local titleBar = frame:CreateTexture(nil, "BORDER")
    titleBar:SetPoint("TOPLEFT", 8, -8)
    titleBar:SetPoint("TOPRIGHT", -8, -8)
    titleBar:SetHeight(42)
    titleBar:SetColorTexture(unpack(theme and theme.headerTop or { 0.055, 0.042, 0.03, 1 }))
    local titleRule = frame:CreateTexture(nil, "BORDER", nil, 1)
    titleRule:SetPoint("BOTTOMLEFT", titleBar, "BOTTOMLEFT")
    titleRule:SetPoint("BOTTOMRIGHT", titleBar, "BOTTOMRIGHT")
    titleRule:SetHeight(1)
    titleRule:SetColorTexture(unpack(theme and theme.rowRule or { 0.25, 0.25, 0.25, 1 }))

    local heading = Label(frame, addon.Locale.Text("New in LFG - How It Should Be"), GameFontNormalLarge)
    heading:SetPoint("TOPLEFT", 42, -22)
    heading:SetPoint("TOPRIGHT", -42, -22)
    heading:SetHeight(24)
    heading:SetJustifyH("CENTER")
    if theme and theme.heading then heading:SetTextColor(unpack(theme.heading)) end
    local bodyFont = CreateFont("LFGEnhancedWhatsNewBodyFont")
    bodyFont:CopyFontObject(GameFontHighlight)
    bodyFont:SetFontHeight(16)
    local textLeft = 174
    local textWidth = WIDTH - textLeft - 32
    local title = Label(frame, addon.Locale.Text("New Location column"), GameFontNormalHuge or GameFontNormalLarge)
    title:SetPoint("TOPLEFT", textLeft, -190)
    title:SetWidth(textWidth)
    title:SetHeight(30)
    if theme and theme.heading then title:SetTextColor(unpack(theme.heading)) end
    frame.title = title
    local function Paragraph(anchor, text)
        local body = Label(frame, text, bodyFont)
        body:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14)
        body:SetWidth(textWidth)
        body:SetWordWrap(true)
        return body
    end
    frame.body = Paragraph(title,
        addon.Locale.Format("Click |cffffd100%s|r in Groups or Players to sort by distance to the activity.",
            addon.Locale.Text("Location")))
    frame.settingsHint = Paragraph(frame.body, addon.Locale.Format("Disabled by default. Enable it in |cffffd100%s > %s|r.",
        addon.Locale.Text("Settings"), addon.Locale.Text("Features")))

    local screenshot = frame:CreateTexture(nil, "ARTWORK")
    screenshot:SetPoint("TOPLEFT", 32, -76)
    screenshot:SetSize(104, 548 * 104 / 130)
    screenshot:SetTexture("Interface\\AddOns\\" .. addonName .. "\\LocationNotice.tga")
    screenshot:SetTexCoord(0, 130 / 256, 0, 548 / 1024)
    local function ImageBorder(image)
        local shadow = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        shadow:SetPoint("TOPLEFT", image, "TOPLEFT", -2, 2)
        shadow:SetPoint("BOTTOMRIGHT", image, "BOTTOMRIGHT", 8, -8)
        shadow:SetColorTexture(0, 0, 0, 0.7)
        local rim = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
        rim:SetPoint("TOPLEFT", image, "TOPLEFT", -5, 5)
        rim:SetPoint("BOTTOMRIGHT", image, "BOTTOMRIGHT", 5, -5)
        rim:SetColorTexture(0.22, 0.22, 0.22, 1)
        local border = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
        border:SetPoint("TOPLEFT", image, "TOPLEFT", -4, 4)
        border:SetPoint("BOTTOMRIGHT", image, "BOTTOMRIGHT", 4, -4)
        border:SetColorTexture(0, 0, 0, 1)
        return { border, rim, shadow }
    end
    local imageBorder = ImageBorder(screenshot)

    local close = addon.CreateClosePanelButton(frame, Label)
    close:SetSize(30, 30)
    close:SetPoint("TOPRIGHT", -10, -10)
    close:SetScript("OnClick", function() WhatsNew:Dismiss() end)
    local settings = addon.CreateBurgundyPanelButton(frame, Label, addon.Locale.Text("Settings"), GameFontNormal)
    settings:SetSize(144, 28)
    settings:SetPoint("TOP", frame.settingsHint, "BOTTOMLEFT", WIDTH / 2 - textLeft, -26)
    settings:SetScript("OnClick", function()
        if WhatsNew:Dismiss() then addon.Options:ShowLocationColumn() end
    end)
    frame.settings = settings
    local accept, acceptLabel = addon.CreateBurgundyPanelButton(frame, Label, addon.Locale.Text("Got it"), GameFontNormal)
    accept:SetSize(144, 28)
    accept:SetPoint("BOTTOM", 0, 20)
    accept:SetScript("OnClick", function() WhatsNew:Dismiss() end)

    -- Record the first visible presentation, even if the user reloads before closing.
    frame:SetScript("OnShow", function()
        local state = NoticeState(true)
        if state then state[FEATURE] = true end
        frame:SetScript("OnShow", nil)
    end)
    frame:SetScript("OnHide", function()
        if not frame:IsShown() then Stop() end
    end)
    UISpecialFrames[#UISpecialFrames + 1] = "LFGEnhancedWhatsNewFrame"
    frame.heading = heading
    frame.titleBar = titleBar
    frame.screenshot, frame.imageBorder = screenshot, imageBorder
    frame.close, frame.accept = close, accept
    frame.acceptLabel = acceptLabel
    return frame
end

function WhatsNew:IsShown()
    return window ~= nil and window:IsShown() or false
end

function WhatsNew:GetFrame() return window end

function WhatsNew:PauseForTutorial()
    self:Dismiss()
end

function WhatsNew:TryShow()
    if not pending or not ready then return false end
    if not window then
        local state, valid = NoticeState(false)
        if not valid or state and state[FEATURE] then
            Stop()
            return false
        end
        if InCombatLockdown and InCombatLockdown() == true
            or addon.Tutorial and addon.Tutorial:IsActive() then
            return false
        end
        window = CreateWindow()
    end
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    window:SetScale(math.max(0.1, math.min(1, (width - 40) / WIDTH, (height - 40) / HEIGHT)))
    if not window:IsShown() then window:Show() end
    return true
end

for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then ready = true; WhatsNew:TryShow()
    elseif event == "PLAYER_REGEN_DISABLED" then WhatsNew:Dismiss()
    else WhatsNew:TryShow() end
end)
