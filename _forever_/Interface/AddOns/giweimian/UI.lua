local _, ns = ...
local L = ns.L
local backdrop = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1,
}

local function frame(name, width, height)
    local f = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:Hide()
    f:SetSize(width, height)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    if f.SetBackdrop then
        f:SetBackdrop(backdrop)
        f:SetBackdropColor(0.045, 0.063, 0.093, 0.98)
        f:SetBackdropBorderColor(0.25, 0.68, 0.72, 1)
    end
    tinsert(UISpecialFrames, name)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() f:Hide() end)
    return f
end

local function window(name, title, width, height)
    local f = frame(name, width, height)
    f:SetMovable(true)
    f:SetPoint("CENTER")
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("TOPLEFT", 20, -16)
    label:SetText("|cff4de6e6giweimian|r   " .. title)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(0.25, 0.68, 0.72, 0.4)
    rule:SetPoint("TOPLEFT", 14, -43)
    rule:SetPoint("TOPRIGHT", -14, -43)
    rule:SetHeight(1)
    return f
end

function ns.Button(parent, text, w, h, onClick, kind)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h)
    b:SetText(text)
    if kind == "primary" then b:SetNormalFontObject("GameFontNormal") end
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

function ns.Scroll(parent, x, y, w, h)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", x, y)
    scroll:SetSize(w, h)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(w, 10)
    scroll:SetScrollChild(body)
    return scroll, body
end

function ns.ToggleMain()
    local p = ns.panel
    if not p then
        p = window("giweimianPanel", L("位面", "Layers"), 678, 500)
        ns.panel = p
        -- 保留原位面页的内容宽度，左右留出边距与滚动条。
        ns.BuildPanel(p)
        local settings = ns.Button(p, L("设置", "Settings"), 74, 22, function()
            p.scroll:SetVerticalScroll(p.scroll:GetVerticalScrollRange())
        end)
        settings:SetPoint("TOPRIGHT", -42, -11)
        local log = ns.Button(p, L("记录", "Log"), 66, 22, function() ns.LayerSlash("log") end)
        log:SetPoint("RIGHT", settings, "LEFT", -6, 0)
        local stats = ns.Button(p, L("统计", "Stats"), 66, 22, function()
            ns.ShowBox(L("换层统计", "Layer statistics"), L("近 7 天和 14 天", "Last 7 and 14 days"), ns.LayerStatText())
        end)
        stats:SetPoint("RIGHT", log, "LEFT", -6, 0)
    end
    if p:IsShown() then return p:Hide() end
    p:Show()
    p.refreshNow()
    p.scroll:SetVerticalScroll(0)
end

local menu
function ns.PopMenu(anchor, title, items)
    if not menu then
        menu = frame("giweimianMenu", 270, 100)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu.heading = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        menu.heading:SetPoint("TOPLEFT", 14, -12)
        menu.rows = {}
        anchor:HookScript("OnHide", function() menu:Hide() end)
    elseif menu:IsShown() then
        menu:Hide()
        return
    end
    menu.heading:SetText(title)
    local width = math.max(260, menu.heading:GetStringWidth() + 54)
    for _, row in ipairs(menu.rows) do row:Hide() end
    for i, item in ipairs(items) do
        local row = menu.rows[i]
        if not row then
            row = CreateFrame("Button", nil, menu)
            row:SetPoint("TOPLEFT", 6, -34 - (i - 1) * 24)
            row:SetPoint("TOPRIGHT", -6, -34 - (i - 1) * 24)
            row:SetHeight(24)
            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.label:SetPoint("LEFT", 8, 0)
            local highlight = row:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints()
            highlight:SetColorTexture(0.3, 0.9, 0.9, 0.15)
            menu.rows[i] = row
        end
        row.label:SetText(item.text)
        width = math.max(width, row.label:GetStringWidth() + 34)
        row:SetScript("OnClick", function() menu:Hide(); item.fn() end)
        row:Show()
    end
    menu:SetSize(width, 42 + #items * 24)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
    menu:Show()
end

local box
function ns.ShowBox(title, hint, text)
    if not box then
        box = window("giweimianLog", "", 574, 320)
        box:SetFrameStrata("FULLSCREEN_DIALOG")
        box.heading = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        box.heading:SetPoint("TOPRIGHT", -40, -17)
        local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
        scroll:SetSize(514, 248)
        scroll:SetPoint("TOPLEFT", 18, -56)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject("GameFontHighlight")
        edit:SetWidth(510)
        edit:SetScript("OnEscapePressed", function() box:Hide() end)
        scroll:SetScrollChild(edit)
        box.edit = edit
    end
    box.heading:SetText(title .. "   |cffaaaaaa" .. hint .. "|r")
    box:Show()
    box.edit:SetText(text ~= "" and text or L("暂无记录", "No entries yet"))
    box.edit:SetFocus()
    box.edit:SetCursorPosition(0)
    box.edit:HighlightText()
end
