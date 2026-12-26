local addon = LFGEnhanced
local Data = addon.RaidCompData
local Tooltip = {}
addon.RaidCompTooltip = Tooltip

local WIDTH, GAP, MARGIN = 380, 6, 12
local WARNING_ICON_SIZE = 16
local CURSOR_GAP, CURSOR_RISE = 36, 16
local backdrop = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } }
local methods = {}
methods.__index = methods

local function T(text) return addon.Locale and addon.Locale.Text(text) or text end
local function Color(key, fallback)
    return addon.Theme and addon.Theme.colors[key] or fallback
end
local function Text(label, value)
    value = value or ""
    if label.value ~= value then label:SetText(value); label.value = value end
end
local function Label(parent, font, wrap, color)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(font)
    label:SetJustifyH("LEFT"); label:SetJustifyV("TOP")
    label:SetWordWrap(wrap == true)
    label:SetTextColor(unpack(color or Color("text", { .94, .88, .75, 1 })))
    return label
end
local function Panel(parent, color)
    local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    panel:SetBackdrop(backdrop)
    panel:SetBackdropColor(unpack(color))
    panel:SetBackdropBorderColor(.34, .34, .34, 1)
    panel:EnableMouse(false)
    return panel
end
local function Position(self, cursorX, cursorY, screenWidth, screenHeight)
    if cursorX == nil then cursorX, cursorY = GetCursorPosition() end
    if type(cursorX) ~= "number" or type(cursorY) ~= "number" then return false end
    screenWidth, screenHeight = screenWidth or UIParent:GetWidth(), screenHeight or UIParent:GetHeight()
    local parentScale = UIParent:GetEffectiveScale()
    if screenWidth <= MARGIN * 2 or screenHeight <= MARGIN * 2 or parentScale <= 0 then return false end
    local scale = math.min(1, (screenWidth - MARGIN * 2) / WIDTH, (screenHeight - MARGIN * 2) / self.height)
    if self.scale ~= scale then self.frame:SetScale(scale); self.scale = scale end
    local left = math.max(MARGIN, math.min(screenWidth - WIDTH * scale - MARGIN,
        cursorX / parentScale - WIDTH * scale - CURSOR_GAP))
    local top = math.max(self.height * scale + MARGIN,
        math.min(screenHeight - MARGIN, cursorY / parentScale + CURSOR_RISE))
    local x, y = left / scale, top / scale
    if self.anchorX ~= x or self.anchorY ~= y or self.anchorScale ~= scale then
        self.frame:ClearAllPoints()
        self.frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
        self.anchorX, self.anchorY, self.anchorScale = x, y, scale
    end
    return true
end
local function Clear(self)
    self.frame:SetScript("OnUpdate", nil)
    self.owner, self.row = nil, nil
    self.anchorX, self.anchorY, self.anchorScale = nil, nil, nil
    for _, card in ipairs(self.cards) do
        card:Hide(); card.source = nil
    end
    self.frame:ClearAllPoints()
end

function Tooltip.Create(fonts)
    fonts = fonts or addon.RaidComp and addon.RaidComp.fonts or {}
    local self = setmetatable({ cards = {}, measurements = {} }, methods)
    local frame = Panel(UIParent, { .095, .10, .115, 1 })
    self.frame = frame
    frame:SetFrameStrata("TOOLTIP"); frame:SetClampedToScreen(true)
    self.title = Label(frame, fonts.heading or GameFontNormal, false, Color("heading", { 1, .82, .30, 1 }))
    self.title:SetPoint("TOPLEFT", 10, -10); self.title:SetSize(WIDTH - 20, 18)
    self.warningIcon = frame:CreateTexture(nil, "ARTWORK")
    self.warningIcon:SetAtlas("transmog-icon-warning-small", false)
    self.warningIcon:SetSize(WARNING_ICON_SIZE, WARNING_ICON_SIZE)
    self.warningIcon:SetPoint("TOPLEFT", 10, -32)
    self.warningIcon:Hide()
    self.warning = Label(frame, fonts.small or GameFontHighlightSmall, true, { 1, .80, .34, 1 })
    self.warning:SetPoint("TOPLEFT", self.warningIcon, "TOPRIGHT", GAP, 0)
    self.warning:SetWidth(WIDTH - 20 - WARNING_ICON_SIZE - GAP)
    self.warning:Hide()
    local maximum = 0
    for _, row in pairs(Data.rows) do maximum = math.max(maximum, #row.sources) end
    for index = 1, maximum do
        local card = Panel(frame, { .018, .020, .026, 1 })
        self.cards[index] = card
        card:SetWidth(WIDTH - 20)
        card.icon = card:CreateTexture(nil, "ARTWORK")
        card.icon:SetSize(36, 36); card.icon:SetPoint("TOPLEFT", 8, -8)
        card.title = Label(card, fonts.heading or GameFontNormal, false, Color("heading", { 1, .82, .30, 1 }))
        card.title:SetPoint("TOPLEFT", 52, -7); card.title:SetSize(WIDTH - 80, 18)
        card.classText = Label(card, fonts.small or GameFontHighlightSmall, false)
        card.classText:SetPoint("TOPLEFT", 52, -25); card.classText:SetSize(WIDTH - 80, 16)
        card.description = Label(card, fonts.body or GameFontHighlight, true)
        card.description:SetPoint("TOPLEFT", 8, -52); card.description:SetWidth(WIDTH - 36)
        card:Hide()
    end
    frame:SetScript("OnHide", function() Clear(self) end)
    self.updatePosition = function()
        if not Position(self) then self:Hide() end
    end
    frame:Hide()
    return self
end

local function SetIcon(card, source)
    local key = source.icon or source.class
    if card.iconKey == key then return end
    card.iconKey = key
    if source.icon then
        card.icon:SetTexture(source.icon); card.icon:SetTexCoord(0, 1, 0, 1); card.icon:Show()
    else
        local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[source.class]
        if coords then
            card.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
            card.icon:SetTexCoord(unpack(coords)); card.icon:Show()
        else card.icon:Hide() end
    end
end

function methods:Show(owner, row, showWarning)
    self:Hide()
    if not owner or type(row) ~= "table" or type(row.sources) ~= "table"
        or #row.sources == 0 or #row.sources > #self.cards then return false end
    local cursorX, cursorY = GetCursorPosition()
    if type(cursorX) ~= "number" or type(cursorY) ~= "number" then return false end
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    if screenWidth <= MARGIN * 2 or screenHeight <= MARGIN * 2 then return false end
    self.owner, self.row = owner, row
    Text(self.title, T(row.label))
    -- Only the fixed catalog owns cached measurements: caller-created rows
    -- cannot grow a permanent cache. Static text and private fonts do not change.
    local cacheable = row.id and Data.rows[row.id] == row
    local metrics = cacheable and self.measurements[row.id]
    if not metrics then metrics = { heights = {} } end
    local y = 34
    local warning = showWarning and row.coverageWarning
    if warning then
        Text(self.warning, T(warning))
        local height = metrics.warningHeight
        if not height then
            -- Release the previous warning's height before measuring all wrapped lines.
            self.warning:SetHeight(0)
            height = math.max(WARNING_ICON_SIZE, math.ceil(self.warning:GetStringHeight()) + 2)
            metrics.warningHeight = height
        end
        if self.warning:GetHeight() ~= height then self.warning:SetHeight(height) end
        y = y + height + GAP
    end
    local warningShown = warning and true or false
    if self.warning:IsShown() ~= warningShown then
        self.warning:SetShown(warningShown)
        self.warningIcon:SetShown(warningShown)
    end
    for index, source in ipairs(row.sources) do
        local card = self.cards[index]
        card.source = source
        Text(card.title, T(source.name))
        local class = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[source.class]
            or Data.classes[source.class] or source.class or T("Unknown")
        Text(card.classText, source.build and class .. " - " .. T(source.build) or class)
        local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[source.class]
        if color then card.classText:SetTextColor(color.r, color.g, color.b)
        else card.classText:SetTextColor(unpack(Color("text", { .94, .88, .75, 1 }))) end
        Text(card.description, T(source.description))
        SetIcon(card, source)
        local height = metrics.heights[index]
        if not height then
            height = 60 + math.ceil(card.description:GetStringHeight())
            metrics.heights[index] = height
        end
        card:ClearAllPoints(); card:SetPoint("TOPLEFT", 10, -y)
        if card:GetHeight() ~= height then card:SetHeight(height) end
        card:Show(); y = y + height + GAP
    end
    if cacheable then self.measurements[row.id] = metrics end
    local height = y + 4
    if self.height ~= height then self.frame:SetSize(WIDTH, height); self.height = height end
    if not Position(self, cursorX, cursorY, screenWidth, screenHeight) then self:Hide(); return false end
    self.frame:SetScript("OnUpdate", self.updatePosition)
    self.frame:Show()
    return true
end

function methods:LeaveOwner(owner)
    -- The hoverable number/text area is narrower than the row rectangle.
    if not owner or owner == self.owner then self:Hide() end
end

function methods:Hide()
    if self.frame:IsShown() then self.frame:Hide() else Clear(self) end
end
