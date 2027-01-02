local _, ns = ...
local Adapter = ns.TopBarAdapter
if not Adapter or Adapter.buildId ~= "classic-infinite" then return end

local Launcher = {}
Launcher.__index = Launcher
local MAX_HISTORY = 3
local TOOLS, BOOK = "LycheeTools", "Lycheepedia"
local READY, WAIT, MUTED = "ff55ff99", "ffff7670", "ffbed0da"
local JADE, CORAL = {85/255, 1, 153/255}, {1, 118/255, 112/255}
local TRACK, UNAVAILABLE = {.2, .2, .2}, {58/255, 85/255, 103/255}
local function color(hex, text) return hex and "|c" .. hex .. text .. "|r" or text end
local function countdown(sec) return ("%d:%02d"):format(math.floor(sec / 60), sec % 60) end
local function clock(at) return date("%H:%M", at) end
local function shifted() return IsShiftKeyDown and IsShiftKeyDown() end

function Adapter:CreateFocusLauncher(hub)
    return setmetatable({ hub = hub, module = hub.module, rows = {}, lastSend = -10 }, Launcher)
end

function Launcher:HandlesAddon(name)
    return name == TOOLS or name == BOOK or name == "LycheeTools_UI"
end

function Launcher:Available()
    return Adapter:IsAddonLoaded(TOOLS) or Adapter:IsAddonLoaded(BOOK)
end

local function core()
    local api = _G.LycheeTools
    if api and type(api.GetInternal) == "function" then
        local ok, internal = pcall(api.GetInternal)
        if ok and type(internal) == "table" then return internal.OverviewCore end
    end
end

-- Walk backwards like OverviewData.continueVisit. Only a confirmed return
-- can look for a predecessor, and only the nearest billed visit on the same
-- character and map can supply it. Keep the latest exit, name and status.
local function recordVisit(self, e, at, status, tint, links)
    if links > 0 and not e.unbilled and type(e.sig) == "string" then
        for i = 1, self.used do
            local row = self.rows[i]
            if row.prefix and row.char == e.char and e.sig:find(row.prefix, 1, true) == 1 then
                local joined = e.continued and not e.pending and not e.wasReset and at <= row.at
                if not joined or not e.revisit then
                    row.prefix = nil
                    links = links - 1
                end
                if joined then
                    row.at = at
                    return links
                end
                break
            end
        end
    end
    if self.used >= MAX_HISTORY then return links end
    self.used = self.used + 1
    local row = self.rows[self.used] or {}
    self.rows[self.used] = row
    row.at, row.name, row.status, row.tint = at, e.name or "副本", status, tint
    row.active, row.leftAt = e.state == "active", tonumber(e.leftAt)
    row.prefix, row.char = nil, nil
    if e.revisit and not e.unbilled and not e.pending and type(e.sig) == "string" then
        row.prefix, row.char = e.sig:match("^%d+#"), e.char
        if row.prefix then links = links + 1 end
    end
    return links
end

-- Read the same account-wide entries as OverviewData. Its summary would load
-- the UI and prune visits. Never mutate the provider's list or retain its rows.
-- Only the two latest releases affect availability. An occupied slot
-- without a known exit sorts after all clocks, but never schedules a timer.
local HELD = math.huge
local problems = {
    disabled = "概览已关闭", classic = "经典计次", restricted = "游戏已限制",
    pending = "待确认", unknown = "出本时间未知", unavailable = "数据未就绪",
}

local function readSnapshot(self, api)
    self.snapshot = self.snapshot or {}
    local ok, state = pcall(api.GetLockoutSnapshot, self.snapshot, MAX_HISTORY)
    if not ok or type(state) ~= "table" or type(state.now) ~= "number"
        or type(state.remaining) ~= "number" or type(state.used) ~= "number"
        or state.used < 0 or state.used > MAX_HISTORY or not (state.status == "ready" or problems[state.status]) then
        self.problem = "数据未就绪"
        return
    end
    self.now, self.count, self.problem = state.now, state.remaining, problems[state.status]
    self.first = state.first == false and HELD or tonumber(state.first)
    self.second = state.second == false and HELD or tonumber(state.second)
    self.unknown = tonumber(state.unknown) or 0
    local wake = math.min(self.first or HELD, self.second or HELD,
        tonumber(state.retryAt) or HELD, tonumber(state.refreshAt) or HELD)
    if wake < HELD and wake > self.now then self.wake = wake end
    for i = 1, state.used do
        local item = state[i]
        if type(item) ~= "table" or type(item.enterAt) ~= "number" then break end
        local row = self.rows[i] or {}
        self.rows[i], self.used = row, i
        row.at, row.leftAt, row.active = item.enterAt, item.leftAt, item.active
        row.name, row.status, row.tint = item.name or "副本", "新本", nil
        if item.kind == "old" then row.status, row.tint = "旧本", MUTED
        elseif item.kind == "pending" then row.status, row.tint = "未知", WAIT end
    end
end

function Launcher:Read()
    self.now, self.count, self.first, self.second = time(), 0, nil, nil
    self.problem, self.wake, self.used, self.unknown = nil, nil, 0, 0
    local api = _G.LycheeTools
    if api and type(api.GetLockoutSnapshot) == "function" then return readSnapshot(self, api) end

    -- Legacy builds only. Never mix a failed snapshot with stale saved data.
    local db = _G.LycheeToolsDB
    local cfg = db and db.overview
    if not db or not self.source or type(self.source.GetLockoutSummary) ~= "function" then
        self.problem = "数据未就绪"; return
    end
    if cfg and cfg.enabled == false then self.problem = "概览已关闭"; return end
    if cfg and cfg.lockoutRule == "classic" then self.problem = "经典计次"; return end
    local inst = db.inst
    local list = inst and inst.entries
    if list and type(list) ~= "table" then self.problem = "数据未就绪"; return end
    -- The public 1.1.15 build starts both clocks at entry. Earlier builds
    -- use exits. A snapshot above always wins, including patched 1.1.15.
    local byEntry = self.byEntry
    local now, pending = self.now
    local links = 0
    local rejected = tonumber(inst and inst.rejectUntil) or 0
    for i = list and #list or 0, 1, -1 do
        local e = list[i]
        local at = type(e) == "table" and tonumber(e.enterAt)
        -- Old difficulty-zero transitions are not separate visits.
        local ref = at and (tonumber(e.leftAt) or at)
        if at and at > 0 and (ref >= now - 90000 or (not byEntry and e.state == "active"))
            and not (byEntry and e.unbilled and e.state ~= "active" and (not e.pending or at <= now - 3600))
            and not (type(e.sig) == "string" and e.sig:find("^%d+#0#")) then
            local held = not byEntry and (e.state == "active" or e.state == "unknown")
            local due = held and HELD or (byEntry and at or ref) + 3600
            -- The visit stays a new lockout even after its charge recovers.
            local status, tint = "新本", nil
            if e.pending and (e.state == "active" or due > now) then
                status, tint = "未知", WAIT
                if not e.char or not self.character or e.char == self.character then
                    pending = true
                    if due ~= HELD and due > now then self.wake = math.min(self.wake or due, due) end
                end
            elseif e.unbilled or e.revisit then
                status, tint = "旧本", MUTED
            end
            if not e.unbilled and not e.continued and due > now then
                if e.state == "unknown" then self.unknown = self.unknown + 1 end
                if not self.second or due >= self.second then
                    self.first, self.second = self.second, due
                elseif not self.first or due > self.first then
                    self.first = due
                end
            end
            if self.used < MAX_HISTORY or links > 0 then
                links = recordVisit(self, e, at, status, tint, links)
            end
        end
    end
    self.count = self.first and 0 or self.second and 1 or 2
    local due = self.first or self.second
    if due and due ~= HELD then self.wake = math.min(self.wake or due, due) end
    if rejected > now then
        self.problem, self.wake = "游戏已限制", math.min(self.wake or rejected, rejected)
    elseif pending then
        self.problem = "待确认"
    elseif self.unknown > 0 then
        self.problem = "出本时间未知"
    end
end

local function channel()
    if _G.IsInRaid and IsInRaid() then return "RAID" end
    if _G.IsInGroup and IsInGroup() then return "PARTY" end
end

function Launcher:Send()
    if GetTime() - self.lastSend < 3 then return end
    self:Read()
    if self.problem then return end
    local due = self.first or self.second
    local msg = ("爆本提示：剩余 %d/2 次"):format(self.count)
    if due == HELD then
        msg = msg .. "，副本中，出本后开始计时"
    elseif due then
        local sec = due - self.now
        msg = msg .. ("，%s 恢复（%d分%d秒后）"):format(clock(due), math.floor(sec / 60), sec % 60)
    end
    msg = msg .. "。"
    local target = channel()
    if target then
        local send = _G.C_ChatInfo and C_ChatInfo.SendChatMessage or _G.SendChatMessage
        if not send then return end
        send(msg, target)
    else
        print(msg)
    end
    self.lastSend = GetTime()
    self:Paint()
end

function Launcher:Adjust()
    local api = _G.LycheeTools
    if api and type(api.AdjustLockout) == "function" then
        self:HidePanel()
        local ok, opened = pcall(api.AdjustLockout)
        if not (ok and opened) and ns.Print then ns.Print("荔枝工具箱界面未加载，无法校正次数。") end
        return
    end
    if not Adapter:LoadAddon("LycheeTools_UI") then
        if ns.Print then ns.Print("荔枝工具箱界面未加载，无法校正次数。") end
        return
    end
    local oc = core()
    self:HidePanel()
    if oc and type(oc.AdjustLockout) == "function" then oc:AdjustLockout()
    elseif _G.LycheeTools_Toggle then LycheeTools_Toggle(true, "overview") end
end

-- Only the icon's Shift clicks are secure actions. No global key bindings,
-- no changing the secure button in combat, no guessed units on missing roles.
local function bindRoles(frame)
    local tank, healer
    if IsInGroup and IsInGroup() and UnitGroupRolesAssigned then
        local raid = IsInRaid and IsInRaid()
        local n = raid and GetNumGroupMembers() or 4
        for i = raid and 1 or 0, n do
            local unit = raid and "raid"..i or i == 0 and "player" or "party"..i
            local role = UnitExists(unit) and UnitGroupRolesAssigned(unit)
            if role == "TANK" and not tank then tank = unit end
            if role == "HEALER" and not healer then healer = unit end
            if tank and healer then break end
        end
    end
    local auto = ns.Runtime:GetModule("AutoMark")
    local cfg = auto and auto.db and auto.db.profile
    local function bind(suffix, unit, mark)
        frame:SetAttribute("shift-type"..suffix, unit and "raidtarget" or nil)
        frame:SetAttribute("shift-unit"..suffix, unit)
        frame:SetAttribute("shift-marker"..suffix, unit and mark or nil)
        frame:SetAttribute("shift-action"..suffix, unit and "set" or nil)
    end
    bind("1", tank, cfg and cfg.tankMarks and cfg.tankMarks[1] or 2)
    bind("2", healer, cfg and cfg.healMarks and cfg.healMarks[1] or 1)
end

-- Only the lockout panel offsets these defaults. Keep the focus menu unchanged.
local BODY, KEY_HEIGHT, TITLE = 17, 19, 18
local WIDTH, PAD, GAP, BUTTON_HEIGHT = 300, 18, 8, 30
local INNER = WIDTH - 2 * PAD
local CELL, ICON_SIZE = (INNER - GAP) / 2, 16
-- The 300-wide atlas and focus menu stay fixed. History starts at 320.
local TIME_MIN, NAME_MIN, STATUS_MIN = 120, 108, 38
local TIME_NAME_GAP, NAME_STATUS_GAP = 12, 6
local BAR_LEFT = PAD + ICON_SIZE + GAP
local BAR_WIDTH = 136 - 10 - BAR_LEFT
local FOOTER, HISTORY_STEP, BASE_HEIGHT = 102, 27, 257

-- Only the counter is branded. Resolve the panel through the same body
-- theme as TransientSurface, including changes while the panel was closed.
local function setPanelFont(p, body)
    local system = ns.UISystem or ns.UI:GetSystem()
    local path, _, flags = system.theme:ResolveFont("body")
    if p.fontPath == path and p.fontFlags == flags and p.bodySize == body then return end
    p.fontPath, p.fontFlags, p.bodySize = path, flags, body
    for f, size in pairs(p.fonts) do Adapter:ApplyFont(f, path, size + body - BODY, flags) end
    return true
end

local function label(frame, x, y, width, size, align, height)
    local f = frame:CreateFontString(nil, "OVERLAY")
    local p = frame.panel or frame
    p.fonts[f] = size
    Adapter:ApplyFont(f, p.fontPath, size + p.bodySize - BODY, p.fontFlags)
    f:SetTextColor(1, 1, 1, 1)
    f:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
    f:SetSize(width, height or size + 5)
    f:SetJustifyH(align or "LEFT")
    f:SetWordWrap(false)
    return f
end

-- Use the original atlas width for UVs even when wide fonts expand the panel.
-- Atlas coordinates are in pixels, see tools/assets/render-lockout.cjs.
local ATLAS = "Interface\\AddOns\\RurutiaSuite\\Media\\Textures\\lockout.tga"
local function piece(frame, layer, x, y, w, h)
    local t = frame:CreateTexture(nil, layer)
    t:SetTexture(ATLAS)
    t:SetTexCoord(x/512, (x+w)/512, y/128, (y+h)/128)
    t:SetSize(w, h)
    return t
end

local function backgroundLayer(p, layer, y)
    local top = piece(p, layer, 2, y, WIDTH, 8)
    top:SetPoint("TOP", p, "TOP")
    local middle = piece(p, layer, 2, y + 9, WIDTH, 2)
    middle:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -8)
    middle:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 8)
    local bottom = piece(p, layer, 2, y + 12, WIDTH, 8)
    bottom:SetPoint("BOTTOM", p, "BOTTOM")
    return { top, middle, bottom }
end

-- One fixed pair of end caps per strip, no masks or new regions on ticks.
local function strip(p, y, layer)
    local left = piece(p, layer, 310, 4, 3, 6)
    local body = piece(p, layer, 50, 40, 1, 6) -- solid white inside the button mask
    local right = piece(p, layer, 313, 4, 3, 6)
    left:SetPoint("TOPLEFT", p, "TOPLEFT", BAR_LEFT, -y)
    body:SetPoint("LEFT", left, "RIGHT")
    right:SetPoint("LEFT", body, "RIGHT")
    return { left = left, body = body, right = right }
end

local function paintStrip(s, width, rgb)
    if width > 0 and s.rgb ~= rgb then
        s.left:SetVertexColor(rgb[1], rgb[2], rgb[3])
        s.body:SetVertexColor(rgb[1], rgb[2], rgb[3])
        s.right:SetVertexColor(rgb[1], rgb[2], rgb[3])
        s.rgb = rgb
    end
    if s.width == width then return end
    if width == 0 then
        s.left:Hide(); s.body:Hide(); s.right:Hide()
    else
        if not s.width or s.width == 0 then
            s.left:Show(); s.body:Show(); s.right:Show()
        end
        local cap = math.min(3, (width - 1) / 2)
        s.left:SetWidth(cap)
        s.right:SetWidth(cap)
        s.body:SetWidth(width - 2 * cap)
    end
    s.width = width
end

local function setSymbol(slot, rgb)
    if slot.symbol == rgb then return end
    slot.symbol = rgb
    if not rgb then slot.icon:Hide(); return end
    local x = rgb == JADE and 320 or 356
    slot.icon:SetTexCoord(x/512, (x+32)/512, 16/128, 48/128)
    slot.icon:SetVertexColor(rgb[1], rgb[2], rgb[3])
    slot.icon:Show()
end

-- Read the same live colors as the Forever equipment sheet when the panel
-- opens. Never register this transient panel with the external skin engine.
local function syncChrome(p, cr, cg, cb)
    local eui, db = _G.EllesmereUI, _G.EllesmereUIDB
    local modules = eui and eui._ModuleNS
    local skin = modules and modules.EllesmereUIBlizzardSkin
    local theme = db and skin and skin.WSkin and skin.WSkin.Theme
    if theme and type(eui.GetBlizzWindowStyle) == "function" then
        local ok, style = pcall(eui.GetBlizzWindowStyle, "charsheet")
        if not ok or style ~= "eui" then theme = nil end
    end

    p.windowTheme = theme
    local r, g, b = .25, .25, .25 -- ForeverBuildDividers default
    if theme then
        p.edgeR, p.edgeG, p.edgeB = theme.brdR or .2, theme.brdG or .2, theme.brdB or .2
        -- PaintEquipmentBorder uses the window color only for an explicit
        -- border style. The provider resolves class, accent and custom modes.
        if db.blizzWinBorderTexture and type(skin.ConfiguredBorderColor) == "function" then
            local ok, c = pcall(skin.ConfiguredBorderColor, db, "blizzWin")
            if ok and type(c) == "table" and c.r and c.g and c.b then
                r, g, b = c.r, c.g, c.b
                p.edgeR, p.edgeG, p.edgeB = r, g, b
            end
        end
    else
        -- Keep the standalone RS palette when the external skin is absent.
        if cr == 1 and cg == 1 and cb == 1 then cr, cg, cb = .42, .81, 1 end
        p.edgeR, p.edgeG, p.edgeB = cr, cg, cb
        r, g, b = 69/255, 82/255, 90/255
    end
    for _, part in ipairs(p.backdropParts) do part:SetVertexColor(r, g, b) end
    p.lineR, p.lineG, p.lineB = r, g, b
end

local function syncPalette(p)
    local cr, cg, cb = Adapter:GetPlayerClassColor()
    p.summary:SetTextColor(cr, cg, cb)
    -- Only old and pending visits override the class color with inline markup.
    for _, row in ipairs(p.history) do row.status:SetTextColor(cr, cg, cb) end
    syncChrome(p, cr, cg, cb)
    p.line:SetColorTexture(p.lineR, p.lineG, p.lineB, 1)
end

-- Keep the hub's callbacks, slot pooling, theme subscription and combat lifecycle.
-- Only this Forever launcher instance draws a rounded menu.
local WHITE = {1, 1, 1, 1}
local TRANSPARENT = {0, 0, 0, 0}
local function paintFocusSlot(menu, slot)
    local p, item = menu.frame, slot.item
    if not item then return end
    if item.id == "focusTitle" then
        syncChrome(p, unpack(item.valueColor))
        if slot.icon then
            slot.icon:ClearAllPoints()
            slot.icon:SetPoint("RIGHT", slot.frame, "RIGHT", -40, 0)
            slot.label:ClearAllPoints()
            slot.label:SetPoint("LEFT", slot.frame, "LEFT")
        end
    elseif slot.kind == "separator" then
        slot.separator:SetColorTexture(p.lineR, p.lineG, p.lineB, 1)
    elseif slot.kind == "button" then
        if not slot.edge then
            slot.background:SetTexture(ATLAS)
            slot.background:SetTexCoord(2/512, 130/512, 30/128, 60/128)
            slot.edge = piece(slot.frame, "BORDER", 134, 30, CELL, BUTTON_HEIGHT)
            slot.edge:SetAllPoints(slot.frame)
            if slot.pixelBorder then ns.UI.PixelBorder:Update(slot.pixelBorder, nil, false) end
        end
        local options = menu.options
        local fill = slot.hovered and options.itemHoverColor or item.selected and options.itemSelectedColor
        if fill then
            slot.background:SetVertexColor(unpack(fill))
            slot.edge:SetVertexColor(unpack(slot.hovered and options.itemHoverBorderColor or options.itemSelectedBorderColor))
        else
            local theme = p.windowTheme
            if theme then
                slot.background:SetVertexColor(theme.bgR or .08, theme.bgG or .08, theme.bgB or .08, theme.bgA or .92)
                slot.edge:SetVertexColor(p.edgeR, p.edgeG, p.edgeB, 1)
            else
                slot.background:SetVertexColor(.08, .08, .08, .92)
                slot.edge:SetVertexColor(.2, .2, .2, 1)
            end
        end
    end
end

function Launcher:AppendFocusKeys(items)
    local menu = self.hub.menu
    if menu and menu._PaintSlot ~= paintFocusSlot then
        menu.frame.backdropParts = backgroundLayer(menu.frame, "BACKGROUND", 2)
        menu.background:Hide()
        menu.options.padding, menu.options.spacing = PAD, GAP
        menu.options.borderColor = TRANSPARENT
        menu._PaintSlot = paintFocusSlot
    end
    local accent = menu and menu.options.itemSelectedBorderColor or { Adapter:GetPlayerClassColor() }
    local title = { id = "focusTitle", kind = "text", span = 6, height = 23, fontSize = TITLE,
        text = "焦点菜单", textColor = WHITE, justifyH = "LEFT", contentInset = 0, wordWrap = false,
        valueColor = accent, valueWidth = 60, iconSize = TITLE }
    for _, item in ipairs(items) do
        item.fontSize, item.textColor = BODY, WHITE
        if item.kind == "separator" then
            item.height = 11
        elseif item.icon then
            item.iconSize = TITLE
            if item.selected then title.icon, title.valueText = item.icon, item.text end
        else
            item.contentInset = 8
            if item.id == "chatMarkerMode" then
                local focus = self.hub:GetFastFocus()
                local mode = focus.GetChatMarkerMode and focus:GetChatMarkerMode() or "text"
                item.text, item.valueWidth, item.valueColor = "播报标记", 40, accent
                item.valueText = mode == "icon" and "图标" or mode == "text" and "文字" or "关闭"
            elseif item.id == "focusSettings" then
                item.valueText, item.valueWidth, item.valueColor = "›", 16, WHITE
            end
        end
    end
    table.insert(items, 1, title)
    items[#items + 1] = { kind = "text", span = 6, height = 1, text = "" }
    local function add(key, caption, span)
        items[#items + 1] = {
            kind = "text", span = span, fontSize = BODY, height = KEY_HEIGHT,
            justifyH = "LEFT", wordWrap = false, contentInset = 0, iconGap = 1, text = key, textColor = WHITE,
            valueText = caption, valueColor = accent, valueJustifyH = "LEFT", valueWidth = span == 6 and INNER - 68 or 62,
        }
    end
    add("Shift+左", "标坦克", 3)
    add("Shift+右", "标治疗", 3)
    add("Shift+中", "焦点设置", 6)
end

local function styleButton(b, enabled, hover)
    if enabled == b.activeStyle and hover == b.hoverStyle then return end
    local p = b.panel
    local theme = p.windowTheme
    if theme then
        -- Composite the sheet's 10% white hover wash into the existing mask.
        local wash = enabled and hover and .1 or 0
        local base = (theme.bgA or .92) * (1 - wash)
        local alpha = base + wash
        local divisor = alpha > 0 and alpha or 1
        b.fill:SetVertexColor(((theme.bgR or .08) * base + wash) / divisor,
            ((theme.bgG or .08) * base + wash) / divisor,
            ((theme.bgB or .08) * base + wash) / divisor, alpha)
        b.edge:SetVertexColor(p.edgeR, p.edgeG, p.edgeB, 1)
    elseif enabled then
        b.fill:SetVertexColor(p.edgeR, p.edgeG, p.edgeB, hover and .32 or .18)
        b.edge:SetVertexColor(p.edgeR, p.edgeG, p.edgeB, hover and 1 or .78)
    else
        b.fill:SetVertexColor(.51, .57, .61, .17)
        b.edge:SetVertexColor(0, 0, 0, 0)
    end
    if enabled then b.caption:SetTextColor(1, 1, 1, 1)
    elseif theme then b.caption:SetTextColor(.54, .54, .54, 1)
    else b.caption:SetTextColor(.68, .75, .79, 1) end
    b.activeStyle, b.hoverStyle = enabled, hover
end

local function hide(frame) frame:Hide() end
local function action(self, x, text, callback)
    local b = self.module:CreateFrame("Button", nil, self.panel, nil, hide, "TopBar challenge action")
    b.panel = self.panel
    b:SetPoint("TOPLEFT", self.panel, "BOTTOMLEFT", x, FOOTER)
    b:SetSize(CELL, BUTTON_HEIGHT)
    b.fill = piece(b, "BACKGROUND", 2, 30, CELL, BUTTON_HEIGHT)
    b.edge = piece(b, "BORDER", 134, 30, CELL, BUTTON_HEIGHT)
    b.fill:SetAllPoints(b)
    b.edge:SetAllPoints(b)
    b.caption = label(b, 0, 0, CELL, BODY, "CENTER", BUTTON_HEIGHT)
    b.caption:SetText(text)
    b:SetScript("OnEnter", function() self:CancelHide(); styleButton(b, b:IsEnabled(), true) end)
    b:SetScript("OnLeave", function() styleButton(b, b:IsEnabled(), false); self:ScheduleHide() end)
    b:SetScript("OnClick", function()
        if self.tools and self.panel:IsShown() and not Adapter:IsInCombat() and b:IsEnabled() then callback(self) end
    end)
    return b
end

-- Refit only when the font or visible names change, never for clock ticks.
-- Reserve the widest digit so that moving from 11:11 to 08:08 cannot shift columns.
local function fitPanel(p)
    local probe = p.measure
    local function extent(text)
        probe:SetText(text)
        return math.ceil(probe:GetStringWidth()) + 3
    end
    local widest, span = 0, "00:00"
    for digit = 0, 9 do
        local pair = tostring(digit):rep(2)
        local stamp = pair .. ":" .. pair
        local width = extent(stamp)
        if width > widest then widest, span = width, stamp end
    end
    local timer = math.max(55, widest)
    local range = math.max(TIME_MIN, extent(span .. " – " .. span), extent(span .. " – 现在"))
    local recover = math.max(88, extent(span .. " 恢复"))
    local shift = math.max(50, extent("Shift") + 4)
    local status = math.max(STATUS_MIN, extent("新本"), extent("旧本"), extent("未知"))
    local name = NAME_MIN
    for _, row in ipairs(p.history) do
        if row.nameText ~= "" then name = math.max(name, extent(row.nameText)) end
    end
    probe:SetText("")

    local history = range + TIME_NAME_GAP + name + NAME_STATUS_GAP + status
    local extra = math.max(history - INNER, timer + 3 + recover - 146, (shift - 50) * 2)
    local half = math.ceil(extra / 2)
    local width, cell = WIDTH + 2 * half, CELL + half
    local x = PAD + cell + GAP
    p:SetWidth(width)
    for _, part in ipairs(p.fillParts) do part:SetWidth(width) end
    for _, part in ipairs(p.backdropParts) do part:SetWidth(width) end
    p.line:SetWidth(width - PAD * 2)
    p.summary:SetWidth(width - PAD - 122)
    p.empty:SetWidth(width - PAD - (PAD + CELL + GAP))
    for _, slot in ipairs(p.slots) do
        slot.timer:SetWidth(timer)
        slot.clock:ClearAllPoints()
        slot.clock:SetPoint("LEFT", slot.timer, "RIGHT", 3, 0)
        slot.clock:SetWidth(width - PAD - 136 - timer - 3)
    end
    local statusX = width - PAD - status
    local nameX = PAD + range + TIME_NAME_GAP
    for i, row in ipairs(p.history) do
        local y = 122 + i * HISTORY_STEP
        row.time:SetWidth(range)
        row.name:SetWidth(statusX - NAME_STATUS_GAP - nameX)
        row.name:ClearAllPoints()
        row.name:SetPoint("TOPLEFT", p, "TOPLEFT", nameX, -y)
        row.status:SetWidth(status)
        row.status:ClearAllPoints()
        row.status:SetPoint("TOPLEFT", p, "TOPLEFT", statusX, -y)
    end
    p.send:ClearAllPoints()
    p.send:SetPoint("TOPLEFT", p, "BOTTOMLEFT", x, FOOTER)
    for _, button in ipairs({p.adjust, p.send}) do
        button:SetWidth(cell)
        button.caption:SetWidth(cell)
    end
    for i = 2, 4, 2 do
        p.keyActions[i - 1]:SetWidth(cell - 26)
        local key, value = p.keys[i], p.keyActions[i]
        local y = i == 2 and 40 or 14
        key:ClearAllPoints()
        key:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", x, y)
        key:SetWidth(shift - 4)
        value:ClearAllPoints()
        value:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", x + shift, y)
        value:SetWidth(cell - shift)
    end
end

function Launcher:EnsurePanel()
    local cfg = self.module:GetProfile().lockout
    local body = math.min(20, math.max(14, tonumber(cfg.textSize) or BODY))
    if not self.panel then
        local p = self.module:CreateFrame("Frame", nil, UIParent, nil, hide, "TopBar challenges")
        self.panel = p
        p:Hide()
        p:SetSize(WIDTH, BASE_HEIGHT)
        p.measure = p:CreateFontString(nil, "OVERLAY")
        p.fonts = { [p.measure] = BODY }
        setPanelFont(p, body)
        p:SetFrameStrata("DIALOG")
        p:SetClampedToScreen(true)
        p:EnableMouse(true)
        p.fillParts = backgroundLayer(p, "BACKGROUND", 66)
        p.backdropParts = backgroundLayer(p, "BORDER", 90)
        p:SetScript("OnEnter", function() self:CancelHide() end)
        p:SetScript("OnLeave", function() self:ScheduleHide() end)
        p.title = label(p, PAD, 14, 100, TITLE, "LEFT", 26)
        p.title:SetTextColor(.94, .97, 1)
        p.title:SetText("爆本监控")
        p.summary = label(p, 122, 14, 160, TITLE, "RIGHT", 26)
        p.slots, p.history = {}, {}
        for i = 1, 2 do
            local y = 48 + (i - 1) * 29
            local icon = piece(p, "ARTWORK", 320, 16, 32, 32)
            icon:SetSize(ICON_SIZE, ICON_SIZE)
            icon:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y - 4)
            icon:Hide()
            p.slots[i] = {
                icon = icon,
                track = strip(p, y + 9, "BORDER"),
                fill = strip(p, y + 9, "ARTWORK"),
                timer = label(p, 136, y, 55, BODY, "LEFT", 24),
                clock = label(p, 194, y, 88, BODY, "RIGHT", 24),
                status = label(p, 136, y, 146, BODY, "LEFT", 24),
            }
        end
        local line = p:CreateTexture(nil, "BORDER")
        line:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -113)
        line:SetSize(INNER, 1)
        p.line = line
        p.historyTitle = label(p, PAD, 122, CELL, BODY)
        p.empty = label(p, PAD + CELL + GAP, 122, CELL, BODY, "RIGHT")
        for i = 1, MAX_HISTORY do
            local y = 122 + i * HISTORY_STEP
            p.history[i] = { time = label(p, PAD, y, TIME_MIN, BODY), name = label(p, 0, y, NAME_MIN, BODY),
                status = label(p, 0, y, STATUS_MIN, BODY, "RIGHT"), nameText = "" }
        end
        p.adjust = action(self, PAD, "校正次数", self.Adjust)
        p.send = action(self, PAD + CELL + GAP, "发送聊天", self.Send)
        p.keys, p.keyActions = {}, {}
        local function shortcut(x, y, width)
            local f = label(p, 0, 0, width, BODY, "LEFT")
            f:ClearAllPoints()
            f:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", x, y)
            return f
        end
        for i = 1, 4 do
            local left = i % 2 == 1
            local x = left and PAD or PAD + CELL + GAP
            local y = i <= 2 and 40 or 14
            local offset = left and 26 or 50
            p.keys[i] = shortcut(x, y, offset - 4)
            p.keyActions[i] = shortcut(x + offset, y, CELL - offset)
        end
        p.needsFit = true
        self.owned = true
    elseif not self.owned then
        self.module:OwnFrame(self.panel, hide, "TopBar challenges")
        self.module:OwnFrame(self.panel.adjust, hide, "TopBar correct")
        self.module:OwnFrame(self.panel.send, hide, "TopBar share")
        self.owned = true
    end
    local p = self.panel
    if setPanelFont(p, body) then p.needsFit = true end
    local opacity = math.min(100, math.max(0, tonumber(cfg.opacity) or 80)) / 100
    for _, part in ipairs(p.fillParts) do part:SetVertexColor(0, 0, 0, opacity) end
    p.showHistory = cfg.showHistory ~= false
    p.historyTitle:SetText(p.showHistory and "最近副本" or "")
    syncPalette(p)
    p.adjust.activeStyle, p.adjust.hoverStyle = nil, false
    p.send.activeStyle, p.send.hoverStyle = nil, false
    p.adjust:Show()
    p.send:Show()
    p:ClearAllPoints()
    p:SetPoint("TOP", self.record.frame, "BOTTOM", 0, -8)
    local function key(i, prefix, caption)
        p.keys[i]:SetText(caption and prefix or "")
        p.keyActions[i]:SetText(caption and self.module:ColorPlayerClassText(caption) or "")
    end
    key(1, "左", "工具箱")
    key(2, "右", self.book and "百科" or self.hub:IsFastFocusAvailable() and "焦点菜单")
    key(3, "中", self.hub:IsFastFocusAvailable() and "焦点菜单")
    key(4, "Shift", "标记")
end

local function renderSlot(slot, due, now, problem, unknown)
    if due and due ~= HELD then
        local sec = due - now
        local progress = math.max(0, 1 - sec / 3600)
        setSymbol(slot, CORAL)
        paintStrip(slot.track, BAR_WIDTH, TRACK)
        paintStrip(slot.fill, progress > 0 and math.max(3, math.floor(BAR_WIDTH * progress + .5)) or 0, CORAL)
        slot.status:SetText("")
        slot.timer:SetText(color(WAIT, countdown(sec)))
        slot.clock:SetText(clock(due) .. " 恢复")
        return
    end
    paintStrip(slot.track, 0, TRACK)
    slot.timer:SetText("")
    slot.clock:SetText("")
    if due == HELD then
        setSymbol(slot, not unknown and CORAL or nil)
        paintStrip(slot.fill, BAR_WIDTH, unknown and UNAVAILABLE or CORAL)
        slot.status:SetText(color(WAIT, unknown and "待校正" or "副本中"))
    else
        setSymbol(slot, not problem and JADE or nil)
        paintStrip(slot.fill, BAR_WIDTH, problem and UNAVAILABLE or JADE)
        slot.status:SetText(problem and "—" or color(READY, "已就绪"))
    end
end

-- History changes on crossings, not on each countdown tick.
local function paintVisitTime(target, row)
    local at, left, active = row and row.at, row and row.leftAt, row and row.active
    if target.at == at and target.left == left and target.active == active then return end
    target.at, target.left, target.active = at, left, active
    local text = ""
    if at then
        text = clock(at)
        if active then
            text = text .. " – 现在"
        elseif left and left > at then
            text = text .. " – " .. clock(left)
        end
    end
    target.time:SetText(text)
end

function Launcher:Paint()
    local p = self.panel
    local problem, n = self.problem, self.count
    self.record.badge:SetText(problem and "?" or tostring(n))
    if not p or not p:IsShown() then return end
    p.summary:SetText(problem and color(WAIT, problem) or "剩余 "..n.." 次")
    renderSlot(p.slots[1], self.first, self.now, problem, self.unknown > 1)
    renderSlot(p.slots[2], self.second, self.now, problem, self.unknown > 0)
    -- Hiding history also removes its heading (one row).
    local visible = p.showHistory and self.used or -1
    if p.visibleRows ~= visible then
        p.visibleRows = visible
        p:SetHeight(BASE_HEIGHT + HISTORY_STEP * visible)
        p.empty:SetText(visible == 0 and color(MUTED, "暂无记录") or "")
    end
    for i, target in ipairs(p.history) do
        local row = i <= visible and self.rows[i]
        paintVisitTime(target, row)
        local name = row and row.name or ""
        if target.nameText ~= name then
            target.nameText, p.needsFit = name, true
            target.name:SetText(name)
        end
        target.status:SetText(row and color(row.tint, row.status) or "")
    end
    if p.needsFit then
        fitPanel(p)
        p.needsFit = nil
    end
    local enabled = not problem and GetTime() - self.lastSend >= 3
    p.send:SetEnabled(enabled)
    styleButton(p.send, enabled, p.send.hoverStyle)
    p.adjust.caption:SetText(problem == "待确认" and color(WAIT, "待确认") or "校正次数")
    local correct = not problem or problem == "待确认" or problem == "游戏已限制" or problem == "出本时间未知"
    p.adjust:SetEnabled(correct)
    styleButton(p.adjust, correct, p.adjust.hoverStyle)
end

local UPDATE, TICK, CLOSE, WAKE = "topbar-entry-update", "topbar-entry-tick", "topbar-entry-close", "topbar-entry-due"

local update
local function tick(module)
    local self = module.fastFocusHub.launcher
    if not self.tools or not self.panel or not self.panel:IsShown() or Adapter:IsInCombat() then return end
    if not self.listener or (self.wake and self.wake <= time()) then return update(module) end
    -- The public API pushes changes. A visible countdown only needs a clock repaint.
    self.now = time()
    self:Paint()
    module:RequestRefresh(TICK, tick, 1)
end

update = function(module)
    local self = module.fastFocusHub.launcher
    if not self.tools or not (self.showPanel or self.showBadge) then return end
    self:Read()
    self:Paint()
    if self.alarm ~= self.wake then
        module:CancelRefresh(WAKE)
        self.alarm = self.wake
        if self.wake then
            module:RequestRefresh(WAKE, function(m)
                self.alarm = nil
                update(m)
            end, math.max(1, self.wake - self.now))
        end
    end
    if self.panel and self.panel:IsShown() and not Adapter:IsInCombat() then
        module:RequestRefresh(TICK, tick, 1)
    end
end

local function providerEvent(module, _, kind)
    if kind == "lockout" or kind == "zone" or kind == "config" or kind == "settings" then
        module:RequestRefresh(UPDATE, update, 0)
    end
end

function Launcher:StopLockout()
    local m = self.module
    if self.listener then
        local api = _G.LycheeTools
        if api and type(api.WatchLockout) == "function" then api.WatchLockout(self.listener, false) end
        self.listener, self.snapshot = nil, nil
    end
    if self.hook then m:RemoveHook(self.hook); self.hook = nil end
    m:CancelRefresh(UPDATE)
    m:CancelRefresh(WAKE)
    self.source, self.alarm = nil, nil
end

function Launcher:Refresh(record)
    local tools, book = Adapter:IsAddonLoaded(TOOLS), Adapter:IsAddonLoaded(BOOK)
    if not tools and not book then return end
    local frame = record.frame
    if not self.record then
        if not Adapter:RegisterThreeButtonSecureClicks(frame) then return end
        self.module:RegisterEvent("GROUP_ROSTER_UPDATE", self.module.GROUP_ROSTER_UPDATE)
        self.module:RegisterEvent("PLAYER_ROLES_ASSIGNED", self.module.GROUP_ROSTER_UPDATE)
    end
    if not record.lycheeLogo then
        -- LycheeUI's plain fruit has transparent margins on a 128px canvas.
        local logo = frame:CreateTexture(nil, "ARTWORK")
        logo:SetTexture("Interface\\AddOns\\RurutiaSuite\\Media\\Menu\\lychee.tga")
        logo:SetTexCoord(24/128, 101/128, 22/128, 102/128)
        -- Keep the original top edge and horizontal center as the fruit shrinks.
        logo:SetSize(20.4, 20.4)
        logo:SetPoint("TOP", frame, "CENTER", -1, 11)
        record.lycheeLogo = logo
    end
    self.record, self.tools, self.book = record, tools, book
    local cfg = self.module:GetProfile().lockout
    self.showPanel, self.showBadge = cfg.showPanel ~= false, cfg.showBadge ~= false
    if self.panel and self.panel:IsShown() then
        if self.showPanel then self:EnsurePanel() else self:HidePanel() end
    end
    record.stateDot:Hide()
    bindRoles(frame)
    if not tools then self:RestoreIcon(); return end
    if not record.badge then
        local badge = frame:CreateFontString(nil, "OVERLAY")
        Adapter:ApplyFont(badge, ns.Font:GetDefaultFontPath(), 16, "")
        badge:SetTextColor(1, 1, 1, 1)
        badge:SetShadowColor(0, 0, 0, .75)
        badge:SetShadowOffset(1, -1)
        -- Preserve the old 22-unit logo's badge position independently of its size.
        badge:SetPoint("BOTTOMLEFT", frame, "CENTER", 10, -14)
        record.badge = badge
    end
    self:RestoreIcon()
    if not self.showPanel and not self.showBadge then return self:StopLockout() end
    local api = _G.LycheeTools
    if api and type(api.GetLockoutSnapshot) == "function" and type(api.WatchLockout) == "function" then
        if not self.listener then
            self.listener = function(kind) providerEvent(self.module, nil, kind) end
            api.WatchLockout(self.listener, true)
        end
    else
        self.source = core()
        self.byEntry = ns.Compat.GetAddOnMetadata(TOOLS, "Version") == "1.1.15"
        local name = UnitName and UnitName("player")
        local realm = GetRealmName and GetRealmName()
        self.character = name and realm and realm ~= "" and (name .. "-" .. realm) or name
        if not self.hook and self.source and type(self.source.Emit) == "function" then
            self.hook = self.module:HookSecureFunction(self.source, "Emit", providerEvent, "TopBar challenges")
        end
    end
    update(self.module)
end

function Launcher:CancelHide()
    self.module:CancelRefresh(CLOSE)
end

function Launcher:ScheduleHide()
    local p = self.panel
    if not p or not p:IsShown() then return end
    self:CancelHide()
    self.module:RequestRefresh(CLOSE, function()
        if not self.record or self.record.frame:IsMouseOver() or p:IsMouseOver() then return end
        self:HidePanel()
    end, .2)
end

function Launcher:HidePanel()
    if self.panel then self.panel:Hide() end
    self:CancelHide()
    self.module:CancelRefresh(TICK)
end

function Launcher:Dismiss(reason)
    if not self.record then return end
    self:HidePanel()
    if reason == "switch" then return end
    self:Leave()
    if reason ~= "owner-hidden" and reason ~= "release" then return end
    local m = self.module
    self:StopLockout()
    m:UnregisterEvent("GROUP_ROSTER_UPDATE")
    m:UnregisterEvent("PLAYER_ROLES_ASSIGNED")
    m:CancelRefresh("topbar-role")
    if self.owned then
        m:ReleaseFrame(self.panel.adjust)
        m:ReleaseFrame(self.panel.send)
        m:ReleaseFrame(self.panel)
        self.owned = nil
    end
    self.record.lycheeLogo:Hide()
    if self.record.badge then self.record.badge:Hide() end
    self.record.icon:Show()
    self.record, self.tools, self.book, self.source, self.alarm = nil, nil, nil, nil, nil
end

function Launcher:Display(focus)
    local r = self.record
    self.hub:HideMenu("switch")
    self.module.view:HideTooltip()
    self.focusMode = focus and self.hub:ShowMenu()
    self:RestoreIcon()
    if not self.focusMode then
        if self.tools and self.showPanel then
            self:EnsurePanel()
            self.panel:Show()
            update(self.module)
        else
            if self.tools then return end
            local text = "左：" .. self.module:ColorPlayerClassText("荔枝百科")
            if self.hub:IsFastFocusAvailable() then text = text .. "\n右：" .. self.module:ColorPlayerClassText("焦点菜单") end
            self.module.view:ShowTooltip(r, text)
        end
    end
end

function Launcher:RestoreIcon()
    local r = self.record
    if self.focusMode then
        r.lycheeLogo:Hide()
        if r.badge then r.badge:Hide() end
        r.icon:Show()
        return
    end
    r.icon:Hide()
    r.lycheeLogo:Show()
    if r.badge then
        if self.showBadge then r.badge:Show() else r.badge:Hide() end
    end
end

local function modifier(module, _, key)
    if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
    local self = module.fastFocusHub.launcher
    if self.record and not Adapter:IsInCombat() and self.record.frame:IsMouseOver() then
        self:Display(shifted())
    end
end

function Launcher:Enter()
    if not self.record then return false end
    self.module:RegisterEvent("MODIFIER_STATE_CHANGED", modifier)
    self.listening = true
    self:Display(shifted())
    return true
end

function Launcher:Leave()
    self.focusMode = nil
    if self.listening then
        self.module:UnregisterEvent("MODIFIER_STATE_CHANGED")
        self.listening = nil
        self:RestoreIcon()
    end
    self:ScheduleHide()
end

function Launcher:Click(button, down)
    if not self.record then return false end
    if down or Adapter:IsInCombat() then return true end
    if shifted() then
        if button == "MiddleButton" then self.hub:HideMenu("settings"); self.hub:OpenFastFocusSettings() end
        return true
    end
    if button == "MiddleButton" or button == "RightButton" and not (self.tools and self.book) then
        self:Display(true)
    elseif button == "LeftButton" or button == "RightButton" then
        self.hub:HideMenu("open")
        self.module.view:HideTooltip()
        if button == "LeftButton" and self.tools then
            if _G.LycheeTools_Toggle then LycheeTools_Toggle(true, "overview") end
        elseif self.book and _G.Lycheepedia_Toggle then
            Lycheepedia_Toggle(true)
        end
    end
    return true
end
