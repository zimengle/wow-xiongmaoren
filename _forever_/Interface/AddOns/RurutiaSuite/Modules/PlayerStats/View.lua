local _, ns = ...
local cards = ns.PlayerStatsAdapter
if not cards then return end

local View = {}
ns.PlayerStatsView = View
local secret = cards.Secret
local function Present(value) return type(value) ~= "nil" end

local regenScale = { breakpointData = { { breakpoint = 0, abbreviation = "", significandDivisor = 0.199999,
    fractionDivisor = 1, abbreviationIsGlobal = false } } }
local formats = { int = { "%.0f", "%.0f %+.0f", "%.0f %+.0f %+.0f" }, level = { "%.1f" },
    speed = { "%.2f", "%.2f/%.2f" }, pct = {} }
for digits = 0, 2 do
    local fmt = "%." .. digits .. "f%%"
    formats.pct[digits] = { fmt, fmt .. "+" .. fmt, fmt .. "/" .. fmt }
end
local lastClean = {}

local function ClampDigits(digits)
    local value = math.floor(tonumber(digits) or 1)
    if value < 0 then return 0 end
    if value > 2 then return 2 end
    return value
end

local function RenderSum(text, card, fmt, preferCached, a, b, c)
    -- Compact absent components before displaying. Never branch on a secret operand.
    if not Present(a) then a, b, c = b, c, nil end
    if not Present(b) then b, c = c, nil end
    if not Present(a) then a, b = b, nil end
    if not Present(a) then return text:SetText("—") end
    if secret(a) or secret(b) or secret(c) then
        if preferCached and lastClean[card.id] ~= nil then
            return text:SetFormattedText(fmt[1], lastClean[card.id])
        end
        if not Present(b) then return text:SetFormattedText(fmt[1], a) end
        if Present(c) then return text:SetFormattedText(fmt[3], a, b, c) end
        return text:SetFormattedText(fmt[2], a, b)
    end
    local total = a + (b or 0) + (c or 0)
    lastClean[card.id] = total
    text:SetFormattedText(fmt[1], total)
end

local function FormatRegenPart(value)
    if secret(value) then
        if AbbreviateNumbers then
            local ok, scaled = pcall(AbbreviateNumbers, value, regenScale)
            if ok and Present(scaled) then return "%s", scaled end
        end
        return "%.1f", value, true
    end
    return "%.0f", math.floor(value * 5)
end

function View.Render(text, card, digits, sources)
    local a, b, c = card.read(sources)
    local fmt = formats[card.format]
    if card.format == "pct" then fmt = fmt[ClampDigits(digits)] end
    if card.operation == "sum" then return RenderSum(text, card, fmt, false, a, b, c) end
    if card.operation == "sumCached" then return RenderSum(text, card, fmt, true, a, b, c) end
    if card.operation == "speedDual" then
        if not Present(a) then
            if secret(b) then return text:SetFormattedText(fmt[1], b) end
            return text:SetText("—")
        end
        if Present(b) and (secret(b) or (type(b) == "number" and b > 0)) then
            return text:SetFormattedText(fmt[2], a, b)
        end
        return text:SetFormattedText(fmt[1], a)
    end
    if card.operation == "pctDual" then
        if not Present(a) then return text:SetText("—") end
        if Present(b) then return text:SetFormattedText(fmt[3], a, b) end
        return text:SetFormattedText(fmt[1], a)
    end
    if card.operation == "regenDual" then
        if not Present(a) and not Present(b) then return text:SetText("—") end
        if Present(a) and Present(b) then
            local f1, v1, perSecondA = FormatRegenPart(a)
            local f2, v2, perSecondB = FormatRegenPart(b)
            if perSecondA or perSecondB then
                return text:SetFormattedText("%.1f/s / %.1f/s", a, b)
            end
            return text:SetFormattedText(f1 .. "/" .. f2, v1, v2)
        end
        if not Present(a) then a = b end
        local f1, v1, perSecond = FormatRegenPart(a)
        return text:SetFormattedText(f1 .. (perSecond and "/s" or "/5s"), v1)
    end
    if not Present(a) then return text:SetText("—") end
    if card.operation == "regen" then
        if secret(a) then
            if AbbreviateNumbers then
                local ok, scaled = pcall(AbbreviateNumbers, a, regenScale)
                if ok and Present(scaled) then return text:SetFormattedText("%s", scaled) end
            end
            return text:SetFormattedText("%.1f/s", a)
        end
        a = math.floor(a * 5)
    end
    text:SetFormattedText(fmt[1], a)
    if card.dynamicLabels then return b end
end

local palette = {
    str = { 0.99, 0.59, 0.52 }, agi = { 0.64, 0.88, 0.49 }, int = { 0.56, 0.77, 1 },
    sta = { 0.98, 0.82, 0.48 }, spi = { 0.82, 0.71, 0.96 },
    gear = { 0.90, 0.80, 0.54 }, base = { 0.79, 0.89, 1 }, defense = { 0.56, 0.83, 0.94 },
    physical = { 1, 0.71, 0.52 }, accuracy = { 0.99, 0.87, 0.56 }, spell = { 0.81, 0.68, 1 }, heal = { 0.61, 0.90, 0.69 },
    mp5 = { 0.38, 0.65, 0.98 }, mp5Both = { 0.38, 0.65, 0.98 }, maxMana = { 0.92, 0.82, 0.36 },
}
local classicRed = { 1, 0.2, 0.2 }
local classicGreen = { 0, 1, 0 }
local classicBlue = { 0, 0.4, 0.8 }
local classicPurple = { 0.8, 0.6, 0.8 }
local classicBrightYellow = { 1, 1, 0.2 }
local classicMidYellow = { 1, 1, 0.4 }
local classicPaleYellow = { 1, 1, 0.8 }
local classicPalette = {
    heal = classicGreen,
    ap = classicRed, rap = classicRed, spell = classicRed, maxSpell = classicRed,
    school2 = classicRed, school3 = classicRed, school4 = classicRed,
    school5 = classicRed, school6 = classicRed, school7 = classicRed,
    armor = classicBlue, mp5 = classicBlue, mp5Both = classicBlue, baseMp5 = classicBlue,
    parry = classicPurple,
    sHaste = classicBrightYellow, maxMana = classicBrightYellow, maxHealth = classicBrightYellow,
    block = classicBrightYellow, blockValue = classicBrightYellow,
    sHit = classicMidYellow, speed = classicMidYellow, rSpeed = classicMidYellow,
    pen = classicMidYellow, mastery = classicMidYellow, vers = classicMidYellow,
}
local white = { 1, 1, 1 }
local function ClassRGB()
    local class = cards.Class()
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color then return color.r, color.g, color.b end
    return 1, 1, 1
end

local function ResolveValueMode(profile)
    if profile.valueMode then return profile.valueMode end
    if profile.followValue then return "label" end
    return "white"
end

function View.Color(profile, row)
    local override
    if ResolveValueMode(profile) ~= "row" then
        override = profile.rowModes[row.id]
    end
    local mode = override
    if not mode or mode == "global" then mode = profile.labelMode end
    if mode == "class" then
        return ClassRGB()
    elseif mode == "stat" then
        return unpack(palette[row.id] or palette[row.group] or white)
    elseif mode == "custom" then
        return unpack(override == "custom" and (profile.rowColors[row.id] or white) or profile.customColor)
    end
    return 1, 1, 1
end

function View.ValueColor(profile, row, lr, lg, lb)
    local mode = ResolveValueMode(profile)
    if mode == "label" then
        return lr, lg, lb
    elseif mode == "class" then
        return ClassRGB()
    elseif mode == "stat" then
        return unpack(palette[row.id] or palette[row.group] or white)
    elseif mode == "classic" then
        return unpack(classicPalette[row.id] or classicPaleYellow)
    elseif mode == "row" then
        local override = profile.rowModes[row.id]
        if override == "class" then return ClassRGB() end
        if override == "custom" then return unpack(profile.rowColors[row.id] or white) end
        return unpack(palette[row.id] or palette[row.group] or white)
    end
    return 1, 1, 1
end

local function Hide(frame) frame:Hide() end
function View.Acquire(module)
    if module.frame then
        module:OwnFrame(module.frame, Hide, "PlayerStats panel")
        return
    end
    local frame = module:CreateFrame("Frame", nil, UIParent, nil, Hide, "PlayerStats panel")
    module.frame, module.pool = frame, {}
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(false)
end

View.AnchorNames = {
    TOPLEFT = "左上", TOP = "正上", TOPRIGHT = "右上", LEFT = "正左", CENTER = "居中",
    RIGHT = "正右", BOTTOMLEFT = "左下", BOTTOM = "正下", BOTTOMRIGHT = "右下",
}
local function Anchor(module, field)
    local value = module.db.profile[field]
    return View.AnchorNames[value] and value or module.defaults.profile[field]
end

local function IsCoordinate(value)
    return not secret(value) and type(value) == "number" and value > -math.huge and value < math.huge
end

local function CanAnchorTo(region, frame)
    if region.IsForbidden and region:IsForbidden() then return false end
    local parent = region
    while parent do
        if parent == frame then return false end
        parent = parent:GetParent()
    end
    local x, y = region:GetCenter()
    local scale = region:GetEffectiveScale()
    return IsCoordinate(x) and IsCoordinate(y) and IsCoordinate(scale) and scale > 0
        and IsCoordinate(region:GetLeft()) and IsCoordinate(region:GetRight())
        and IsCoordinate(region:GetTop()) and IsCoordinate(region:GetBottom())
end

local function UsableTarget(region, frame)
    if region == UIParent then return true end
    if not region then return false end
    local ok, usable = pcall(CanAnchorTo, region, frame)
    return ok and usable
end

local function PointCoords(region, point)
    local left = region.GetLeft and region:GetLeft()
    local bottom = region.GetBottom and region:GetBottom()
    if not left or not bottom then return end
    local x, y = left, bottom
    if not point:find("LEFT") then
        local right = region.GetRight and region:GetRight()
        if not right and region.GetWidth then right = left + region:GetWidth() end
        if not right then return end
        x = point:find("RIGHT") and right or (left + right) / 2
    end
    if not point:find("BOTTOM") then
        local top = region.GetTop and region:GetTop()
        if not top and region.GetHeight then top = bottom + region:GetHeight() end
        if not top then return end
        y = point:find("TOP") and top or (bottom + top) / 2
    end
    return x, y
end

function View.SaveOffsets(module, changedAnchor, round)
    if not module.frame then return end
    -- StartMoving temporarily detaches the frame. Use the last applied relative frame.
    local relative = module.position and module.position.relative
    if not UsableTarget(relative, module.frame) then relative = UIParent end
    local point, relativePoint = Anchor(module, "point"), Anchor(module, "relativePoint")
    if relative == UIParent and module:AnchorTarget() ~= "screen" then
        local defaults = module.defaults.profile
        if changedAnchor ~= "point" then point = defaults.point end
        if changedAnchor ~= "relativePoint" then relativePoint = defaults.relativePoint end
    end
    local x, y = PointCoords(module.frame, point)
    local rx, ry = PointCoords(relative, relativePoint)
    if x and rx then
        -- SetPoint offsets are in the panel's units, regardless of the target's scale.
        local scale = relative:GetEffectiveScale() / module.frame:GetEffectiveScale()
        local p = module.db.profile
        if relative == UIParent then p.anchorTarget = "screen" end
        p.point, p.relativePoint = point, relativePoint
        local dx, dy = x - rx * scale, y - ry * scale
        if round then p.x, p.y = round(dx), round(dy)
        else p.x, p.y = math.floor(dx + 0.5), math.floor(dy + 0.5) end
    end
    return relative
end

function View.Position(module, keepTarget)
    local frame = module.frame
    if not module.active or not frame then return end
    local overlay = frame.__rsMoveOverlayRecord
    if overlay and overlay.dragActive then return end

    local target = module:AnchorTarget()
    local requested = _G[ns.PlayerStatsAnchorGlobals[target]]
    local relative = keepTarget or requested
    if not UsableTarget(relative, frame) then relative = UIParent end
    local p = module.db.profile
    local defaults = module.defaults.profile
    local point, relativePoint = Anchor(module, "point"), Anchor(module, "relativePoint")
    local x, y = p.x or module:GetDefaultX(), p.y
    if relative == UIParent and target ~= "screen" then
        point, relativePoint, x, y = defaults.point, defaults.relativePoint, module:GetDefaultX(), defaults.y
    end
    local position = module.position or {}
    if not keepTarget and position.relative == relative and position.point == point
        and position.relativePoint == relativePoint and position.x == x and position.y == y then
        return relative ~= UIParent or target == "screen"
    end
    frame:ClearAllPoints()
    if relative ~= UIParent then
        -- WoW can reject an anchor even when the target has valid geometry.
        local ok = pcall(frame.SetPoint, frame, point, relative, relativePoint, x, y)
        if not ok then
            relative = UIParent
            point, relativePoint, x, y = defaults.point, defaults.relativePoint, module:GetDefaultX(), defaults.y
            frame:ClearAllPoints()
        end
    end
    if relative == UIParent then frame:SetPoint(point, UIParent, relativePoint, x, y) end
    position.relative, position.point, position.relativePoint = relative, point, relativePoint
    position.x, position.y = x, y
    module.position = position
    return relative ~= UIParent or target == "screen"
end

local function Column(frame, align)
    local text = frame:CreateFontString(nil, "OVERLAY")
    text:SetJustifyH(align)
    text:SetWordWrap(false)
    return text
end

local function LabelChars(text)
    local count = 0
    for _ in tostring(text or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        count = count + 1
    end
    return count
end

local function DisplayLabel(card, shortLabels, key)
    if key then card = card.dynamicLabels[key] or card end
    if shortLabels ~= false then
        local short = card.short
        if type(short) == "function" then return short() or card.label end
        if type(short) == "string" and short ~= "" then return short end
    end
    return card.label
end

local function LabelWidth(label, caption, size, update)
    local measure = label.GetUnboundedStringWidth or label.GetStringWidth
    if update and measure and not label.GetUnboundedStringWidth then label:SetWidth(0) end
    local width = measure and measure(label)
    if update and measure and not label.GetUnboundedStringWidth then label:SetWidth(update) end
    if width and width > 0 then return math.ceil(width) + 2 end
    return LabelChars(caption) * size
end

function View.UpdateLabel(module, pair, card, key)
    pair.labelKey = key
    local caption = DisplayLabel(card, module.db.profile.shortLabels, key)
    if pair.caption == caption then return false end
    pair.caption = caption
    pair.label:SetText(caption)
    local width = LabelWidth(pair.label, caption, module.db.profile.fontSize, module.labelWidth)
    if pair.captionWidth == width then return false end
    pair.captionWidth = width
    return true
end

function View.RefreshLabelWidth(module)
    local width = 2 * module.db.profile.fontSize
    for index = 1, #module.visible do
        width = math.max(width, module.pool[index].captionWidth)
    end
    if width ~= module.labelWidth then View.Layout(module, width) end
end

function View.Layout(module, measuredWidth)
    local p, frame = module.db.profile, module.frame
    local size, gap = p.fontSize, p.spacing
    local valueScale = math.max(60, math.min(160, math.floor(tonumber(p.valueScale) or 100))) / 100
    local normalValueSize = math.max(8, math.floor(size * valueScale + 0.5))
    local boost = math.max(0, math.min(48, math.floor(tonumber(p.firstRowBoost) or 0)))
    local row1ValueSize = boost > 0 and (size + boost) or normalValueSize
    local row1Height = math.max(size, row1ValueSize)
    local normalRowHeight = math.max(size, normalValueSize)
    local shortLabels = p.shortLabels ~= false
    local valueLeft = p.layoutDirection == "value-left"
    local colGap = p.columnGap ~= nil and p.columnGap or 8
    local valueWidth = valueLeft and math.max(normalValueSize * 5, math.floor(row1ValueSize * 3.5)) or size * 5
    local maxPctDualSize
    for index = 1, #module.visible do
        local card = cards.byID[module.visible[index]]
        if card and card.operation == "pctDual" then
            local rowSize = index == 1 and row1ValueSize or normalValueSize
            maxPctDualSize = maxPctDualSize and math.max(maxPctDualSize, rowSize) or rowSize
        end
    end
    if maxPctDualSize then
        local d = ClampDigits(p.digits)
        local factor = d == 2 and 6.5 or (d == 1 and 5.8 or 5)
        valueWidth = math.max(valueWidth, math.floor(maxPctDualSize * factor))
    end
    local labelAlign = p.labelAlign == "RIGHT" and "RIGHT" or "LEFT"
    local valueAlign = valueLeft and "RIGHT" or "LEFT"
    local row1ValueDrop = boost > 0 and math.min(4, math.floor(boost * 0.12)) or 0
    local path = ns.Font:GetFontPath()
    local labelWidth = 2 * size
    if measuredWidth then
        labelWidth = measuredWidth
    else
        for index, id in ipairs(module.visible) do
            local card = cards.byID[id]
            local pair = module.pool[index]
            if not pair then
                pair = { label = Column(frame, labelAlign), value = Column(frame, valueAlign) }
                module.pool[index] = pair
            end
            if pair.id ~= id then pair.id, pair.labelKey = id, nil end
            local label = pair.label
            local caption = DisplayLabel(card, shortLabels, pair.labelKey)
            ns.Font:ApplyFontString(label, path, size, p.outline)
            label:SetWidth(0)
            label:SetText(caption)
            -- Labels are plain text. Stat values may be secret and must not be measured.
            pair.caption, pair.captionWidth = caption, LabelWidth(label, caption, size)
            labelWidth = math.max(labelWidth, pair.captionWidth)
        end
    end
    module.labelWidth = labelWidth
    for index, id in ipairs(module.visible) do
        local card, pair = cards.byID[id], module.pool[index]
        local valueSize = index == 1 and row1ValueSize or normalValueSize
        local label, value = pair.label, pair.value
        label:SetJustifyH(labelAlign)
        value:SetJustifyH(valueAlign)
        ns.Font:ApplyFontString(value, path, valueSize, p.outline)
        label:SetWidth(labelWidth)
        value:SetWidth(0)
        label:ClearAllPoints()
        value:ClearAllPoints()
        local rowBottom = -row1Height - (index - 1) * (normalRowHeight + gap)
        local valueBottom = index == 1 and (rowBottom - row1ValueDrop) or rowBottom
        if valueLeft then
            value:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -(labelWidth + colGap), valueBottom)
            label:SetPoint("BOTTOMLEFT", frame, "TOPRIGHT", -labelWidth, rowBottom)
        else
            label:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, rowBottom)
            value:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", labelWidth + colGap, valueBottom)
        end
        local lr, lg, lb = View.Color(p, card)
        label:SetTextColor(lr, lg, lb)
        local vr, vg, vb = View.ValueColor(p, card, lr, lg, lb)
        value:SetTextColor(vr, vg, vb)
    end
    for index = #module.visible + 1, #module.pool do
        module.pool[index].label:SetText("")
        module.pool[index].value:SetText("")
    end
    local totalHeight = #module.visible > 0
        and (row1Height + (#module.visible - 1) * (normalRowHeight + gap)) or size
    local frameWidth = labelWidth + colGap + valueWidth
    frame:SetSize(frameWidth, math.max(size, totalHeight))
    View.Position(module)
    frame:SetShown(#module.visible > 0)
end

function View.Unlock(module, unlocked)
    local frame = module.frame
    if unlocked then
        local function Settings() return ns.UI:OpenMain("player-stats") end
        local function SetPosition(x, y)
            local p = module.db.profile
            local position = module.position
            if position and position.relative == UIParent then
                p.anchorTarget = "screen"
                p.point, p.relativePoint = position.point, position.relativePoint
            else
                p.point, p.relativePoint = Anchor(module, "point"), Anchor(module, "relativePoint")
            end
            p.x, p.y = x, y
        end
        if not module.overlay then
            module.overlay = ns.MoveOverlay:Ensure(frame, {
                id = "PlayerStats",
                label = "人物属性",
                createFrame = function(parent)
                    return module:CreateFrame("Button", nil, parent, "BackdropTemplate", Hide, "PlayerStats move overlay")
                end,
                canInteract = function() return not InCombatLockdown() end,
                onSettings = Settings,
                onDragStop = function()
                    View.Position(module, View.SaveOffsets(module, nil, ns.MoveGeometry.RoundCoordinate))
                end,
                nudgeConfig = {
                    label = "人物属性", onSettings = Settings,
                    resetPosition = function() return module:ResetPosition() end,
                    getPosition = function()
                        local position = module.position
                        if position then return position.x, position.y end
                        return module.db.profile.x or module:GetDefaultX(), module.db.profile.y
                    end,
                    setPosition = SetPosition,
                    applyPosition = function() View.Position(module, module.position and module.position.relative) end,
                },
            })
        end
        if not module.overlay then return false end
        module:OwnFrame(module.overlay, Hide, "PlayerStats move overlay")
        module.overlay:Show()
    elseif module.overlay then
        local record = frame.__rsMoveOverlayRecord
        local movedOriginal = record.dragActive and not record.proxy
        ns.MoveOverlay:CancelDrag(record)
        if movedOriginal and not InCombatLockdown() then
            module.position = nil
            View.Position(module)
        end
        module.overlay:Hide()
        if ns.MoveNudge and ns.MoveNudge.target == frame then ns:HideMoveNudgeFrame() end
    end
    return true
end
