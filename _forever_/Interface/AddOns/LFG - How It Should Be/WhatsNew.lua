local addonName = ...
local addon = LFGEnhanced
local theme = addon.Theme and addon.Theme.colors
local Readable = addon.Filters.Readable
local WhatsNew = {}
addon.WhatsNew = WhatsNew

local FEATURE = "raidComp"
local WIDTH, HEIGHT = 940, 720
local window, ready, temporarilyHidden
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

local function HideTemporarily()
    if not window or not window:IsShown() then return end
    temporarilyHidden = true
    window:Hide()
    temporarilyHidden = false
end

function WhatsNew:Dismiss()
    if not pending then return false end
    local state, valid = NoticeState(true)
    if valid then state[FEATURE] = true end
    Stop()
    if window then window:Hide() end
    return valid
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
    frame:SetBackdrop({ bgFile = theme and theme.stockButtons and "Interface\\DialogFrame\\UI-DialogBox-Background" or "Interface\\Buttons\\WHITE8X8",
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
    local title = Label(frame, addon.Locale.Text("Make your raid comp"), GameFontNormalHuge or GameFontNormalLarge)
    title:SetPoint("TOPLEFT", 24, -69)
    title:SetPoint("TOPRIGHT", -24, -69)
    title:SetHeight(30)
    if theme and theme.heading then title:SetTextColor(unpack(theme.heading)) end
    local bodyFont = CreateFont("LFGEnhancedWhatsNewBodyFont")
    bodyFont:CopyFontObject(GameFontHighlight)
    bodyFont:SetFontHeight(16)
    local body = Label(frame,
        addon.Locale.Text("Prepare your raid composition before raid night."),
        bodyFont)
    body:SetPoint("TOPLEFT", 28, -116)
    body:SetPoint("TOPRIGHT", -28, -116)
    body:SetHeight(48)
    body:SetWordWrap(true)

    local previewHeight = 600 * 964 / 1226
    local tabTop = -176 - (previewHeight - 320) / 2
    local screenshot = frame:CreateTexture(nil, "ARTWORK")
    screenshot:SetPoint("TOPLEFT", 44, tabTop); screenshot:SetSize(195, 320)
    screenshot:SetTexture("Interface\\AddOns\\" .. addonName .. "\\RaidCompNotice.tga")
    screenshot:SetTexCoord(0, 195 / 256, 0, 320 / 512)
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
    local buffsScreenshot = frame:CreateTexture(nil, "ARTWORK")
    buffsScreenshot:SetPoint("TOPLEFT", 300, -176); buffsScreenshot:SetSize(600, previewHeight)
    buffsScreenshot:SetTexture("Interface\\AddOns\\" .. addonName .. "\\RaidCompBuffsNotice.tga")
    buffsScreenshot:SetTexCoord(0, 1226 / 2048, 0, 964 / 1024)
    local buffsImageBorder = ImageBorder(buffsScreenshot)

    local function ArrowLine(x1, y1, x2, y2)
        local line = frame:CreateLine(nil, "OVERLAY")
        line:SetThickness(3)
        line:SetStartPoint("TOPLEFT", frame, x1, y1)
        line:SetEndPoint("TOPLEFT", frame, x2, y2)
        line:SetColorTexture(unpack(theme and theme.heading or { 1, 0.82, 0.3, 1 }))
        return line
    end
    local arrowY = tabTop - 250
    local arrow = { ArrowLine(270, arrowY, 186, arrowY), ArrowLine(186, arrowY, 196, arrowY + 10),
        ArrowLine(186, arrowY, 196, arrowY - 10) }

    local close = addon.CreateClosePanelButton(frame, Label)
    close:SetSize(30, 30)
    close:SetPoint("TOPRIGHT", -10, -10)
    close:SetScript("OnClick", function() WhatsNew:Dismiss() end)
    local accept, acceptLabel = addon.CreateBurgundyPanelButton(frame, Label, addon.Locale.Text("Got it"), GameFontNormal)
    accept:SetSize(110, 28)
    accept:SetPoint("BOTTOM", 0, 20)
    accept:SetScript("OnClick", function() WhatsNew:Dismiss() end)

    frame:SetScript("OnHide", function()
        -- Native Escape dismissal is an acknowledgement; combat/tutorial hides are not.
        if pending and not temporarilyHidden and not frame:IsShown() then WhatsNew:Dismiss() end
    end)
    UISpecialFrames[#UISpecialFrames + 1] = "LFGEnhancedWhatsNewFrame"
    frame.heading, frame.title, frame.body = heading, title, body
    frame.titleBar = titleBar
    frame.screenshot, frame.imageBorder = screenshot, imageBorder
    frame.buffsScreenshot, frame.buffsImageBorder = buffsScreenshot, buffsImageBorder
    frame.arrow = arrow
    frame.close, frame.accept = close, accept
    frame.acceptLabel = acceptLabel
    return frame
end

function WhatsNew:IsShown()
    return window ~= nil and window:IsShown() or false
end

function WhatsNew:GetFrame() return window end

function WhatsNew:PauseForTutorial()
    if pending then HideTemporarily() end
end

function WhatsNew:TryShow()
    if not pending or not ready then return false end
    local state, valid = NoticeState(false)
    if not valid or state and Readable(state[FEATURE], "boolean") == true
        or addon.RaidComp and not addon.RaidComp:IsEnabled() then
        Stop()
        HideTemporarily()
        return false
    end
    if InCombatLockdown and InCombatLockdown() == true
        or addon.Tutorial and addon.Tutorial:IsActive() then
        HideTemporarily()
        return false
    end
    if not window then window = CreateWindow() end
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    window:SetScale(math.max(0.1, math.min(1, (width - 40) / WIDTH, (height - 40) / HEIGHT)))
    window:Show()
    return true
end

for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then ready = true; WhatsNew:TryShow()
    elseif event == "PLAYER_REGEN_DISABLED" then HideTemporarily()
    else WhatsNew:TryShow() end
end)
