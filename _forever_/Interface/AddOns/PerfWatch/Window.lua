-- Window: draws what Session holds. nothing in here measures anything

local _, ns = ...
local S, T = ns.Session, ns.Test

local Win = {}
ns.Window = Win

local format, floor, max, min = string.format, math.floor, math.max, math.min
local ipairs, concat = ipairs, table.concat
local Decimals = ns.Decimals

local W, H, PAD = 500, 548, 14
local LIST_X, LIST_W = 12, W - 24
local ROW_H = 18
local ADDON_ROWS, STUTTER_ROWS = 12, 4
local ADDONS_TOP, STUTTERS_TOP = 172, 418 -- where each section's label sits
local BARS, BAR_W, CHART_H = 60, 4, 40    -- one bar per second
local METER_W = 48

local WHITE8 = "Interface\\Buttons\\WHITE8x8"
-- the font the game uses for numbers, only for the big fps figure
local NUMBER_FONT = (NumberFontNormal and NumberFontNormal:GetFont()) or "Fonts\\ARIALN.TTF"
-- greys only. colour is kept for numbers that need attention, and kept quiet
local COL = {
  bg = { 0.066, 0.068, 0.074, 0.97 },
  edge = { 0.22, 0.225, 0.24, 1 },
  line = { 0.14, 0.145, 0.155, 1 },
  text = { 0.86, 0.87, 0.88 },  -- what you read first
  muted = { 0.5, 0.51, 0.53 },  -- labels
  bar = { 0.6, 0.62, 0.65 },    -- chart bars, meters, the tick
  good = { 0.62, 0.64, 0.66 },  -- nothing wrong: no colour, just calm
  warn = { 0.8, 0.66, 0.4 },
  bad = { 0.83, 0.43, 0.39 },
}
local TEXT = "|cffdbdee0" -- COL.text
local GREY = "|cff5d6066" -- zeros and side notes

-- warn/bad: from where a number turns yellow and red. perMinute: judged by how often it happened per minute
-- of play, not by the count, which only ever grows
local COLUMNS = {
  { key = "recent", label = "Now", width = 52, fmt = "%.2f", warn = 0.3, bad = 1,
    tip = "Time it takes per frame right now, in ms (the last 60 frames). This is the main number." },
  { key = "session", label = "Avg", width = 52, fmt = "%.2f", warn = 0.3, bad = 1,
    tip = "Time per frame since login or /reload, in ms." },
  { key = "peak", label = "Worst", width = 56, fmt = "%.1f", warn = 16, bad = 50,
    tip = "Its slowest single frame since login or /reload, in ms. Grey means that frame was on a loading "
      .. "screen or before the last reset, not while you were playing. For a suite: its slowest module." },
  { key = "over5", label = ">5 ms", width = 48, fmt = "%d", warn = 1, bad = 10, perMinute = true,
    tip = "Frames where it took over 5 ms while you were playing. Small hitches. It's coloured when that's "
      .. "once a minute of play or more. For a suite: its modules' counts added up." },
  { key = "over50", label = ">50 ms", width = 52, fmt = "%d", warn = 1, bad = 1,
    tip = "Frames where it took over 50 ms while you were playing, long enough to see. "
      .. "For a suite: its modules' counts added up." },
}
local NAME_X, NAME_W = 56, 160
local RUN_H, RUN_BAR_X, RUN_BAR_W = 26, 126, 196 -- fps test: the three runs and their bars
local STUTTER_COLUMNS = { 58, 170, 80, 168 } -- when, addon, how long, where

local frame, body, reportBox, testBox
local hero, addons, stutters = {}, {}, {}
local offsets = { addons = 0, stutters = 0 }
local showingReport = false
local menu, catcher -- what a click on a row opens
local intro -- an fps test that's been opened and not started yet
local ticker
local Render

-- ui helpers

local function Text(parent, font, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

-- a whole number in a size the game has no font object for. nothing with a decimal point goes through
-- here: at odd sizes some fonts lose the point, and 0.48 would read as 048
local function BigNumber(parent, size)
  local fs = Text(parent, "GameFontHighlightLarge")
  fs:SetFont(NUMBER_FONT, size, "")
  return fs
end

local function Solid(parent, layer, c, a)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  t:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
  return t
end

local function Hairline(parent, y)
  local t = Solid(parent, "ARTWORK", COL.line)
  t:SetHeight(1)
  t:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -y)
  t:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -y)
end

local function Outline(f, on)
  local c = on and COL.bar or COL.edge
  f:SetBackdropBorderColor(c[1], c[2], c[3], 1)
end

local function Tip(owner, title, text)
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  GameTooltip:AddLine(title, 1, 1, 1)
  if text then GameTooltip:AddLine(text, 0.75, 0.75, 0.75, true) end
  GameTooltip:Show()
end

local function HideTip() GameTooltip:Hide() end

-- an area that only explains itself on hover
local function Explain(parent, title, text)
  local f = CreateFrame("Frame", nil, parent)
  f:EnableMouse(true)
  f:SetScript("OnEnter", function(self) Tip(self, title, text) end)
  f:SetScript("OnLeave", HideTip)
  return f
end

local function FlatButton(parent, label, width, tipText)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(width, 20)
  b:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
  b:SetBackdropColor(0, 0, 0, 0.3)
  Outline(b, false)
  b.text = Text(b, "GameFontHighlightSmall", "CENTER")
  b.text:SetPoint("CENTER")
  b.text:SetText(label)
  b.text:SetTextColor(COL.text[1], COL.text[2], COL.text[3])
  b:SetScript("OnEnter", function(self)
    Outline(self, true)
    if tipText then Tip(self, label, tipText) end
  end)
  b:SetScript("OnLeave", function(self)
    Outline(self, false)
    HideTip()
  end)
  return b
end

-- a small switch: a box with a tick and a label
local function Check(parent, label, width, tipText, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width, 20)
  local box = CreateFrame("Frame", nil, b, "BackdropTemplate")
  box:SetSize(13, 13)
  box:SetPoint("LEFT", 0, 0)
  box:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
  box:SetBackdropColor(0, 0, 0, 0.3)
  Outline(box, false)
  b.tick = Solid(box, "OVERLAY", COL.bar)
  b.tick:SetSize(7, 7)
  b.tick:SetPoint("CENTER")
  b.text = Text(b, "GameFontHighlightSmall")
  b.text:SetPoint("LEFT", box, "RIGHT", 8, 0)
  b.text:SetText(label)
  b.text:SetTextColor(COL.text[1], COL.text[2], COL.text[3])
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(self)
    Outline(box, true)
    Tip(self, label, tipText)
  end)
  b:SetScript("OnLeave", function()
    Outline(box, false)
    HideTip()
  end)
  return b
end

local function CloseButton(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(22, 22)
  b.lines = {}
  for i, angle in ipairs({ 45, -45 }) do
    local l = b:CreateTexture(nil, "ARTWORK")
    l:SetColorTexture(1, 1, 1, 1)
    l:SetSize(13, 2)
    l:SetPoint("CENTER")
    l:SetRotation(math.rad(angle))
    l:SetVertexColor(COL.muted[1], COL.muted[2], COL.muted[3])
    b.lines[i] = l
  end
  b:SetScript("OnEnter", function(self)
    for _, l in ipairs(self.lines) do l:SetVertexColor(COL.bad[1], COL.bad[2], COL.bad[3]) end
  end)
  b:SetScript("OnLeave", function(self)
    for _, l in ipairs(self.lines) do l:SetVertexColor(COL.muted[1], COL.muted[2], COL.muted[3]) end
  end)
  b:SetScript("OnClick", onClick)
  return b
end

-- shows where you are in a list, you scroll with the wheel
local function MakeScroll(section, top, height)
  section.thumb = Solid(body, "OVERLAY", COL.bar, 0.45)
  section.thumb:SetWidth(2)
  section.thumbTop, section.thumbRoom = top, height
end

local function UpdateScroll(section, offset, visible, total)
  if total <= visible then
    section.thumb:Hide()
    return
  end
  local h = max(14, section.thumbRoom * visible / total)
  local y = (section.thumbRoom - h) * offset / (total - visible)
  section.thumb:SetHeight(h)
  section.thumb:ClearAllPoints()
  section.thumb:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -7, -(section.thumbTop + y))
  section.thumb:Show()
end

local function Hex(c)
  return format("|cff%02x%02x%02x", floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5))
end

-- zeros in grey so the numbers that matter stand out
local function Tone(v, warn, bad)
  if v <= 0 then return GREY end
  if v >= bad then return Hex(COL.bad) end
  if v >= warn then return Hex(COL.warn) end
  return TEXT
end

local function Scroll(list, delta)
  offsets[list] = offsets[list] - delta * 3
  Render()
end

-- top: fps, addon time, the last minute, the status line

local function BuildHero()
  hero.fps = BigNumber(frame, 34)
  hero.fps:SetPoint("TOPLEFT", PAD, -36)
  hero.fps:SetTextColor(COL.text[1], COL.text[2], COL.text[3])
  local label = Text(frame, "GameFontNormalSmall")
  label:SetPoint("TOPLEFT", hero.fps, "TOPRIGHT", 6, -5)
  label:SetText("FPS")
  label:SetTextColor(COL.muted[1], COL.muted[2], COL.muted[3])

  hero.ms = Text(frame, "GameFontHighlightLarge")
  hero.ms:SetPoint("TOPLEFT", PAD, -84)
  local now = Text(frame, "GameFontDisableSmall")
  now:SetPoint("LEFT", hero.ms, "RIGHT", 6, -1)
  now:SetText("addons per frame now")

  local readout = Explain(frame, "FPS and addon time",
    "Your frame rate, and the time all your addons together take out of every frame, over the last 60 frames. "
      .. "It's the game's own profiler number. The profiler doesn't time Blizzard's interface, or what addons "
      .. "do on mouse clicks and hovering.")
  readout:SetPoint("TOPLEFT", PAD, -34)
  readout:SetSize(220, 74)

  -- a bar per second, red where it stuttered
  local chart = Explain(frame, "The last 60 seconds",
    "One bar per second of play: the time all addons took per frame. A red bar is a second in which an addon "
      .. "stutter was caught. Loading screens are skipped. It keeps recording while this window is closed.")
  chart:SetPoint("TOPRIGHT", -16, -44)
  chart:SetSize(BARS * BAR_W, CHART_H)
  local base = Solid(chart, "ARTWORK", COL.edge)
  base:SetHeight(1)
  base:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", 0, 0)
  base:SetPoint("TOPRIGHT", chart, "BOTTOMRIGHT", 0, 0)
  chart.bars = {}
  for i = 1, BARS do
    local bar = Solid(chart, "ARTWORK", COL.bar, 0.7)
    bar:SetWidth(BAR_W - 1)
    bar:SetPoint("BOTTOMLEFT", (i - 1) * BAR_W, 0)
    chart.bars[i] = bar
  end
  local caption = Text(frame, "GameFontDisableSmall")
  caption:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", 0, -5)
  caption:SetText("addon time, last 60 s of play")
  chart.scale = Text(frame, "GameFontDisableSmall", "RIGHT")
  chart.scale:SetPoint("TOPRIGHT", chart, "BOTTOMRIGHT", 0, -5)
  hero.chart = chart

  -- what is known: three facts, a line each
  hero.status, hero.status2 = Text(frame, "GameFontHighlightSmall"), Text(frame, "GameFontHighlightSmall")
  hero.status3 = Text(frame, "GameFontHighlightSmall")
  hero.status:SetPoint("TOPLEFT", PAD, -122)
  hero.status:SetWidth(W - 2 * PAD)
  hero.status2:SetPoint("TOPLEFT", PAD, -136)
  hero.status2:SetWidth(W - 2 * PAD)
  hero.status3:SetPoint("TOPLEFT", PAD, -150)
  hero.status3:SetWidth(W - 2 * PAD)
end

local function Status(fs, level, text)
  fs:SetText(text and Decimals(text) or "")
  local c = COL[level or "muted"]
  fs:SetTextColor(c[1], c[2], c[3])
end

-- the chart's top value: the first of these the busiest second fits under
local SCALES = { 0.5, 1, 2, 5, 10, 20, 50, 100 }

local function RenderHero(testing)
  local t = S.totals
  hero.fps:SetText(tostring(floor(t.fps + 0.5)))
  if testing then
    hero.ms:SetText(TEXT .. Decimals(format("%.2f ms", t.recent)) .. "|r")
    Status(hero.status, "muted", "FPS test running. The lists are back when it's done.")
    Status(hero.status2)
    Status(hero.status3)
  else
    local tone = t.load >= 0.10 and Tone(t.load, 0.10, 0.25) or TEXT
    hero.ms:SetText(tone .. Decimals(format("%.2f ms", t.recent)) .. "|r")
    local level, text, level2, text2, level3, text3 = S:Status()
    Status(hero.status, level, text)
    Status(hero.status2, level2, text2)
    Status(hero.status3, level3, text3)
  end

  local line, chart = S.timeline, hero.chart
  local busiest, scale = 0, SCALES[#SCALES]
  for i = 1, #line.ms do
    if line.ms[i] > busiest then busiest = line.ms[i] end
  end
  for i = #SCALES, 1, -1 do
    if busiest <= SCALES[i] then scale = SCALES[i] end
  end
  for i = 1, BARS do
    local bar, at = chart.bars[i], #line.ms - BARS + i -- newest on the right
    if at >= 1 then
      local hit = line.hit[at]
      local c = hit and COL.bad or COL.bar
      bar:SetColorTexture(c[1], c[2], c[3], hit and 1 or 0.7)
      bar:SetHeight(hit and CHART_H or max(1, CHART_H * min(line.ms[at] / scale, 1)))
      bar:Show()
    else
      bar:Hide()
    end
  end
  chart.scale:SetText(Decimals(format(scale < 1 and "%.1f ms" or "%d ms", scale)))
end

-- addon list

local function RowTooltip(row)
  local r = row.data
  if not r then return end
  local d = S:Detail(r)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(r.name, 1, 1, 1)
  local function line(left, right) GameTooltip:AddDoubleLine(left, Decimals(right), 0.7, 0.7, 0.7, 1, 1, 1) end
  line("Now", format("%.3f ms, %d%% of all addon time", r.recent, floor(d.share * 100 + 0.5)))
  local suite = #r.members > 1
  line("Average since login", format("%.3f ms", r.session))
  line(suite and "Slowest frame of one module" or "Slowest frame",
    format("%.1f ms%s", r.peak, r.peakInPlay and "" or ", not while playing"))
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(suite and "Slow frames while playing, modules added up" or "Slow frames while playing",
    1, 1, 1)
  for _, ms in ipairs(ns.Profiler.THRESHOLDS) do
    if ms >= 5 or d.counts[ms] > 0 then
      line(ms >= 1000 and "over 1 s" or ("over " .. ms .. " ms"), tostring(d.counts[ms]))
    end
  end
  if suite then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(#r.members .. " modules, most expensive now", 1, 1, 1)
    local order = {}
    for i, u in ipairs(r.members) do order[i] = u end
    table.sort(order, function(a, b)
      if a.recent ~= b.recent then return a.recent > b.recent end
      return a.name < b.name
    end)
    for i = 1, min(5, #order) do line(order[i].name, format("%.3f ms", order[i].recent)) end
  end
  local history = ns.History.Lines(r)
  if history then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Across sessions, while playing", 1, 1, 1)
    for i = 1, #history, 2 do line(history[i], history[i + 1]) end
  end
  local last = T.Last(r.name)
  if last then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("FPS test, " .. last.when .. (last.zone and (", " .. last.zone) or ""), 1, 1, 1)
    GameTooltip:AddLine(Decimals(T.Headline(last) .. " " .. T.Detail(last)), 0.75, 0.75, 0.75, true)
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("The game bills code to the addon that started it.", 0.5, 0.5, 0.5, true)
  if S.Quiet(r.name) then GameTooltip:AddLine("Kept out of chat.", 0.5, 0.5, 0.5, true) end
  GameTooltip:AddLine("Click: FPS test, a report for its author, chat.", 0.5, 0.5, 0.5, true)
  GameTooltip:Show()
end

local function SortHeader(key, label, tip, x, width, justify)
  local b = CreateFrame("Button", nil, body)
  b:SetSize(width, 16)
  b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -ADDONS_TOP)
  b.text = Text(b, "GameFontNormalSmall", justify)
  b.text:SetPoint("LEFT", justify == "LEFT" and 2 or 0, 0)
  b.text:SetPoint("RIGHT", justify == "LEFT" and 0 or -8, 0)
  b.label = label
  b:SetScript("OnClick", function()
    ns.db.sort = key
    offsets.addons = 0
    Render()
  end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(label, 1, 1, 1)
    GameTooltip:AddLine(tip, 0.75, 0.75, 0.75, true)
    GameTooltip:AddLine("Click to sort.", 0.5, 0.5, 0.5)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", HideTip)
  addons.heads[key] = b
end

local function BuildAddons()
  addons.heads = {}
  SortHeader("name", "ADDONS", "Your loaded addons. With grouping on, the modules of one suite are added up "
    .. "into one line.", LIST_X, NAME_X + NAME_W, "LEFT")
  local x = LIST_X + NAME_X + NAME_W
  for _, col in ipairs(COLUMNS) do
    SortHeader(col.key, col.label, col.tip, x, col.width, "RIGHT")
    x = x + col.width
  end

  addons.rows = {}
  for i = 1, ADDON_ROWS do
    local r = CreateFrame("Button", nil, body)
    r:SetSize(LIST_W, ROW_H)
    r:SetPoint("TOPLEFT", frame, "TOPLEFT", LIST_X, -(ADDONS_TOP + 18 + (i - 1) * ROW_H))
    if i % 2 == 0 then Solid(r, "BACKGROUND", { 1, 1, 1 }, 0.018):SetAllPoints() end
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.04)
    -- level meter: its share of the column you sorted by
    r.meter = Solid(r, "ARTWORK", COL.bar, 0.7)
    r.meter:SetHeight(6)
    r.meter:SetPoint("LEFT", 4, 0)
    r.name = Text(r, "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", NAME_X, 0)
    r.name:SetWidth(NAME_W - 4)
    r.name:SetTextColor(COL.text[1], COL.text[2], COL.text[3])
    r.cells = {}
    local cx = NAME_X + NAME_W
    for ci, col in ipairs(COLUMNS) do
      local fs = Text(r, "GameFontHighlightSmall", "RIGHT")
      fs:SetPoint("LEFT", cx, 0)
      fs:SetWidth(col.width - 8)
      r.cells[ci] = fs
      cx = cx + col.width
    end
    r:SetScript("OnEnter", RowTooltip)
    r:SetScript("OnLeave", HideTip)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(self)
      if self.data then
        HideTip()
        Win.ShowMenu(self.data)
      end
    end)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(_, delta) Scroll("addons", delta) end)
    addons.rows[i] = r
  end
  MakeScroll(addons, ADDONS_TOP + 18, ADDON_ROWS * ROW_H)
end

local function RenderAddons()
  local rows, key = S.rows, ns.db.sort
  offsets.addons = max(0, min(offsets.addons, #rows - ADDON_ROWS))
  -- meters follow the sorted column, by name they follow Now
  local meterKey = key == "name" and "recent" or key
  local top = 0
  for _, r in ipairs(rows) do
    if r[meterKey] > top then top = r[meterKey] end
  end
  local c = meterKey == "over50" and COL.bad or COL.bar
  local minutes = max(S.totals.played or 0, 60) / 60
  for i = 1, ADDON_ROWS do
    local row, r = addons.rows[i], rows[i + offsets.addons]
    row.data = r
    if r then
      row.name:SetText(#r.members > 1 and format("%s  %s%d|r", r.name, GREY, #r.members) or r.name)
      for ci, col in ipairs(COLUMNS) do
        local text = format(col.fmt, r[col.key])
        local judged = col.perMinute and r[col.key] / minutes or r[col.key]
        -- what reads as zero is shown as zero: 0.004 is "0.00" and grey like any other 0.00
        local quiet = tonumber(text) == 0 or (col.key == "peak" and not r.peakInPlay)
        row.cells[ci]:SetText((quiet and GREY or Tone(judged, col.warn, col.bad)) .. Decimals(text) .. "|r")
      end
      local share = top > 0 and r[meterKey] / top or 0
      row.meter:SetShown(share > 0)
      row.meter:SetWidth(max(1, METER_W * share))
      row.meter:SetColorTexture(c[1], c[2], c[3], 0.7)
      row:Show()
    else
      row:Hide()
    end
  end
  for k, b in pairs(addons.heads) do
    local on = k == key
    if k == "name" then
      b.text:SetText(format("%sADDONS|r  %s%d%s|r", TEXT, GREY, S.totals.addons, on and "  a-z" or ""))
    else
      b.text:SetText(b.label)
      local tone = on and COL.text or COL.muted
      b.text:SetTextColor(tone[1], tone[2], tone[3])
    end
  end
  UpdateScroll(addons, offsets.addons, ADDON_ROWS, #rows)
end

-- stutter log

-- a line of the log in full. the list cuts long zone and boss names short
local function StutterTooltip(row)
  local e = row.e
  if not e then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(S.Who(e), 1, 1, 1)
  GameTooltip:AddLine(S.Stamp(e) .. ", " .. Decimals(S.HowLong(e)), 0.75, 0.75, 0.75)
  local where = S.Where(e)
  if where ~= "" then GameTooltip:AddLine(where, 0.75, 0.75, 0.75, true) end
  local part = S.Part(e)
  if part then GameTooltip:AddLine(part, 0.5, 0.5, 0.5, true) end
  GameTooltip:Show()
end

local function BuildStutters()
  stutters.label = Text(body, "GameFontNormalSmall")
  stutters.label:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -(STUTTERS_TOP + 2))
  local about = Explain(body, "Stutters",
    "A stutter is a frame that took over 50 ms while you were playing. They're listed newest first, each "
      .. "with the addon that took over 50 ms of it. The time is when it was caught, at most a second after "
      .. "it happened. The length is exact when it was the slowest frame so far, otherwise the range it fell "
      .. "in. Where you were is only shown when it's certain. Loading screens don't count. It keeps recording "
      .. "while this window is closed.\n\n"
      .. "The grey lines are stutters no addon took over 50 ms of. Their length is the whole frame's. "
      .. "\"Not an addon\": all your addons together took 10 ms of it at most. \"Can't tell\": they took "
      .. "under 50 ms of it, and how much isn't known. Under 20 FPS every frame is a stutter, also when the "
      .. "game runs in the background at a low FPS limit.\n\n"
      .. "The list is kept when you log out or reload, up to 50 lines. What was caught before your last login "
      .. "or reload is under \"Earlier sessions\" and isn't in the counts above, which start again each time. "
      .. "A line from another day shows the day instead of the time. Reset clears the list.")
  about:SetPoint("TOPLEFT", frame, "TOPLEFT", LIST_X, -STUTTERS_TOP)
  about:SetSize(LIST_W, 16)

  stutters.rows = {}
  for i = 1, STUTTER_ROWS do
    local r = CreateFrame("Frame", nil, body)
    r:SetSize(LIST_W, ROW_H)
    r:SetPoint("TOPLEFT", frame, "TOPLEFT", LIST_X, -(STUTTERS_TOP + 18 + (i - 1) * ROW_H))
    if i % 2 == 0 then Solid(r, "BACKGROUND", { 1, 1, 1 }, 0.018):SetAllPoints() end
    r.cells = {}
    local cx = 0
    for ci, width in ipairs(STUTTER_COLUMNS) do
      local fs = Text(r, "GameFontHighlightSmall")
      fs:SetPoint("LEFT", cx + 6, 0)
      fs:SetWidth(width - 8)
      r.cells[ci] = fs
      cx = cx + width
    end
    r:EnableMouse(true)
    r:SetScript("OnEnter", StutterTooltip)
    r:SetScript("OnLeave", HideTip)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(_, delta) Scroll("stutters", delta) end)
    stutters.rows[i] = r
  end
  stutters.none = Text(body, "GameFontHighlightSmall")
  stutters.none:SetPoint("TOPLEFT", frame, "TOPLEFT", LIST_X + 6, -(STUTTERS_TOP + 21))
  MakeScroll(stutters, STUTTERS_TOP + 18, STUTTER_ROWS * ROW_H)
end

local function RenderStutters()
  local log, t = S.stutters, S.totals
  -- what was kept from before the last login or reload comes after this session's lines, under a line
  -- that says so. heading: where that line sits in the list
  local heading
  for i, e in ipairs(log) do
    if e.old then
      heading = i
      break
    end
  end
  local lines = #log + (heading and 1 or 0)
  offsets.stutters = max(0, min(offsets.stutters, lines - STUTTER_ROWS))
  -- every stutter the game had, when it counts those, else the addons' ones. what addons were behind is
  -- in red. the count is frames, the list can be shorter: two in the same second share a line
  local mine = t.played and t.stutters or 0
  local count = t.played and t.frames or mine
  local tone = count == 0 and GREY or count == mine and Hex(COL.bad) or TEXT
  local from = (mine > 0 and count ~= mine) and format("%s,|r %s%d from addons|r", GREY, Hex(COL.bad), mine) or ""
  stutters.label:SetText(format("%sSTUTTERS|r  %s%d|r  %s%s|r%s", TEXT, tone, count, GREY,
    t.played and ("in " .. S.Span(t.played) .. " of play") or "still loading", from))
  for i = 1, STUTTER_ROWS do
    local row, at = stutters.rows[i], i + offsets.stutters
    local e = log[(heading and at > heading) and at - 1 or at]
    if at == heading then
      row.cells[1]:SetText("")
      row.cells[2]:SetText(GREY .. "Earlier sessions|r")
      row.cells[3]:SetText("")
      row.cells[4]:SetText("")
      row.e = nil
      if GameTooltip:IsOwned(row) then HideTip() end
      row:Show()
    elseif e then
      row.cells[1]:SetText(GREY .. S.When(e) .. "|r")
      -- a stutter no addon is named for is listed in grey
      row.cells[2]:SetText((e.game and Hex(COL.muted) or TEXT) .. S.Who(e) .. "|r")
      row.cells[3]:SetText((e.game and Hex(COL.muted) or e.floor >= 100 and Hex(COL.bad) or Hex(COL.warn))
        .. Decimals(S.HowLong(e)) .. "|r")
      row.cells[4]:SetText(GREY .. S.Where(e) .. "|r")
      row.e = e
      row:Show()
      -- the list moves under the mouse when a new one comes in
      if GameTooltip:IsOwned(row) then StutterTooltip(row) end
    else
      row.e = nil
      if GameTooltip:IsOwned(row) then HideTip() end
      row:Hide()
    end
  end
  if #log == 0 then
    stutters.none:SetText(t.played and "None. A stutter is a frame over 50 ms, listed here with the addon behind it."
      or "Counting starts once you're in the world.")
    local c = t.played and COL.good or COL.muted
    stutters.none:SetTextColor(c[1], c[2], c[3])
  end
  stutters.none:SetShown(#log == 0)
  UpdateScroll(stutters, offsets.stutters, STUTTER_ROWS, lines)
end

-- report you can copy

local function BuildReport()
  local box = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  box:SetPoint("TOPLEFT", LIST_X, -ADDONS_TOP)
  box:SetPoint("BOTTOMRIGHT", -LIST_X, 40)
  box:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
  box:SetBackdropColor(0, 0, 0, 0.35)
  Outline(box, false)
  local hint = Text(box, "GameFontDisableSmall")
  hint:SetPoint("BOTTOMLEFT", 8, 6)
  hint:SetText("Ctrl+C copies it, for a bug report or a forum post. Esc goes back.")
  local edit = CreateFrame("EditBox", nil, box)
  edit:SetPoint("TOPLEFT", 8, -8)
  edit:SetPoint("TOPRIGHT", -8, -8)
  edit:SetHeight(280)
  edit:SetMultiLine(true)
  edit:SetAutoFocus(false)
  edit:SetFontObject(GameFontHighlightSmall)
  edit:SetScript("OnEscapePressed", function() Win.ShowReport(false) end)
  box.edit = edit
  box:Hide()
  reportBox = box
end

function Win.ShowReport(on, row)
  showingReport = on and true or false
  if showingReport then
    reportBox.edit:SetText(concat(row and S:AuthorReport(row) or S:Report(), "\n"))
    reportBox.edit:SetFocus()
    reportBox.edit:HighlightText()
  else
    reportBox.edit:ClearFocus()
  end
  Render()
end

-- fps test: takes the place of the two lists while it's open

local function BuildTest()
  local box = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  box:SetPoint("TOPLEFT", LIST_X, -ADDONS_TOP)
  box:SetPoint("BOTTOMRIGHT", -LIST_X, 40)
  box:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
  box:SetBackdropColor(0, 0, 0, 0.35)
  Outline(box, false)

  local function Wrapped(font, y, height, c)
    local fs = Text(box, font)
    fs:SetPoint("TOPLEFT", 12, -y)
    fs:SetWidth(LIST_W - 24)
    fs:SetHeight(height)
    fs:SetJustifyV("TOP")
    if fs.SetWordWrap then fs:SetWordWrap(true) end
    fs:SetTextColor(c[1], c[2], c[3])
    return fs
  end

  box.title = Text(box, "GameFontNormalSmall")
  box.title:SetPoint("TOPLEFT", 12, -12)
  box.what = Wrapped("GameFontHighlightSmall", 32, 38, COL.muted)
  -- the three runs: a label, a bar as long as its fps, the number. the bars start at zero, so a gap
  -- between them is the real gap
  box.rows = {}
  for i = 1, 3 do
    local y = 82 + (i - 1) * RUN_H
    local label = Text(box, "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", 12, -y)
    label:SetTextColor(COL.muted[1], COL.muted[2], COL.muted[3])
    local track = Solid(box, "BORDER", { 1, 1, 1 }, 0.035)
    track:SetSize(RUN_BAR_W, 8)
    track:SetPoint("TOPLEFT", RUN_BAR_X, -(y + 2))
    local bar = Solid(box, "ARTWORK", COL.bar, 0.7)
    bar:SetHeight(8)
    bar:SetPoint("TOPLEFT", RUN_BAR_X, -(y + 2))
    local value = Text(box, "GameFontHighlight", "RIGHT")
    value:SetPoint("TOPRIGHT", -12, -(y - 1))
    value:SetWidth(134)
    box.rows[i] = { label = label, value = value, bar = bar, track = track }
  end
  box.head = Text(box, "GameFontHighlight")
  box.head:SetPoint("TOPLEFT", 12, -170)
  box.head:SetWidth(LIST_W - 24)
  box.head:SetTextColor(COL.text[1], COL.text[2], COL.text[3])
  box.detail = Wrapped("GameFontHighlightSmall", 190, 54, COL.text)
  box.warn = Wrapped("GameFontHighlightSmall", 248, 28, COL.warn)
  box.note = Wrapped("GameFontHighlightSmall", 282, 14, COL.muted)

  -- only while a test is on. before and after, the footer's Back leaves
  box.cancel = FlatButton(box, "Cancel", 66)
  box.cancel:SetPoint("BOTTOMRIGHT", -10, 10)
  box.cancel:SetScript("OnClick", function()
    T.Cancel()
    Render()
  end)
  -- after a test of every addon that showed a cost
  box.second = FlatButton(box, "Find which one", 120)
  box.second:SetScript("OnClick", function()
    T.Find()
    Render()
  end)
  box.primary = FlatButton(box, "Start", 150)
  box.primary:SetScript("OnClick", function()
    if T.Active() then
      T.Next()
    elseif intro then
      if T.Start(intro) then intro = nil end
    else
      T.Share()
    end
    Render()
  end)
  box:Hide()
  testBox = box
end

local function RenderTest()
  local v, box = T.View(intro), testBox
  box.title:SetText(format("%sFPS TEST|r  %s%s|r", TEXT, GREY, v.target))
  box.what:SetText(v.what or "")
  local best = 0
  for _, row in ipairs(v.rows) do
    if row.fps and row.fps > best then best = row.fps end
  end
  for i, row in ipairs(v.rows) do
    local line = box.rows[i]
    line.label:SetText(row.label)
    line.value:SetText((row.done and TEXT or GREY) .. Decimals(row.text) .. "|r")
    -- the run without the addons is the brighter bar
    local c = row.without and COL.text or COL.bar
    line.bar:SetColorTexture(c[1], c[2], c[3], row.without and 0.9 or 0.7)
    line.bar:SetWidth(row.fps and max(1, RUN_BAR_W * row.fps / best) or 1)
    line.bar:SetShown(row.fps ~= nil)
  end
  box.head:SetText(Decimals(v.head))
  box.detail:SetText(Decimals(v.detail))
  box.warn:SetText(v.warn or "")
  box.note:SetText(v.note or "")
  box.cancel:SetShown(v.cancel)
  box.primary:SetShown(v.primary ~= nil)
  if v.primary then
    box.primary.text:SetText(v.primary)
    box.primary:SetEnabled(v.enabled)
    box.primary:SetAlpha(v.enabled and 1 or 0.4)
    box.primary:ClearAllPoints()
    if v.cancel then
      box.primary:SetPoint("RIGHT", box.cancel, "LEFT", -8, 0)
    else
      box.primary:SetPoint("BOTTOMRIGHT", -10, 10)
    end
  end
  box.second:SetShown(v.second ~= nil)
  if v.second then
    box.second:SetEnabled(v.secondEnabled)
    box.second:SetAlpha(v.secondEnabled and 1 or 0.4)
    box.second:ClearAllPoints()
    if v.primary then
      box.second:SetPoint("RIGHT", box.primary, "LEFT", -8, 0)
    else
      box.second:SetPoint("BOTTOMRIGHT", -10, 10)
    end
  end
end

-- frame

function Render()
  if not frame or not frame:IsShown() then return end
  local testing = T.Active()
  local panel = testing or intro ~= nil or T.result ~= nil
  if panel then showingReport = false end
  if testing then
    S:Glance()
  else
    S:Collect()
    S:Sort(ns.db.sort)
  end
  RenderHero(testing)
  body:SetShown(not showingReport and not panel)
  reportBox:SetShown(showingReport)
  testBox:SetShown(panel)
  frame.report.text:SetText(showingReport and "Back" or "Report")
  frame.test.text:SetText((panel and not testing) and "Back" or "FPS test")
  frame.report:SetAlpha(testing and 0.4 or 1)
  frame.test:SetAlpha(testing and 0.4 or 1)
  frame.group.tick:SetShown(ns.db.group)
  frame.chat.tick:SetShown(ns.db.chat)
  if panel then return RenderTest() end
  if showingReport then return end
  RenderAddons()
  RenderStutters()
end

Win.Refresh = function() Render() end

local function BuildFrame()
  frame = CreateFrame("Frame", "PerfWatchFrame", UIParent, "BackdropTemplate")
  frame:SetSize(W, H)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:SetBackdrop({
    bgFile = WHITE8, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  frame:SetBackdropColor(COL.bg[1], COL.bg[2], COL.bg[3], COL.bg[4])
  Outline(frame, false)
  frame:ClearAllPoints()
  local pos = ns.db.pos
  if pos then
    frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    frame:SetPoint("CENTER")
  end

  -- drag the top strip to move
  local grip = CreateFrame("Frame", nil, frame)
  grip:SetPoint("TOPLEFT", 4, -4)
  grip:SetPoint("TOPRIGHT", -30, -4)
  grip:SetHeight(26)
  grip:EnableMouse(true)
  grip:RegisterForDrag("LeftButton")
  grip:SetScript("OnDragStart", function() frame:StartMoving() end)
  grip:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    local p, _, rp, x, y = frame:GetPoint()
    ns.db.pos = { p, rp, x, y }
  end)
  local title = Text(frame, "GameFontNormal")
  title:SetPoint("TOPLEFT", PAD, -10)
  title:SetText("PerfWatch")
  title:SetTextColor(COL.text[1], COL.text[2], COL.text[3])
  CloseButton(frame, function() frame:Hide() end):SetPoint("TOPRIGHT", -6, -6)

  -- the two lists live in here so the report can take their place
  body = CreateFrame("Frame", nil, frame)
  body:SetAllPoints()
  Hairline(body, ADDONS_TOP - 6)
  Hairline(body, STUTTERS_TOP - 6)
end

-- the two switches on the left, buttons on the right
local function BuildFooter()
  frame.group = Check(frame, "Group modules", 108,
    "Adds up addons that come in several parts, like a suite and its modules, into one line. Hover the line "
      .. "to see the parts.",
    function()
      ns.db.group = not ns.db.group
      offsets.addons = 0
      Render()
    end)
  frame.group:SetPoint("BOTTOMLEFT", PAD, 10)
  frame.chat = Check(frame, "Say it in chat", 108,
    "When an addon holds the game up for 100 ms or more, PerfWatch names it in chat, at most once every "
      .. "10 seconds. It also says so when an update made an addon heavier than its last version.",
    function()
      ns.db.chat = not ns.db.chat
      Render()
    end)
  frame.chat:SetPoint("LEFT", frame.group, "RIGHT", 8, 0)

  frame.report = FlatButton(frame, "Report", 66,
    "The numbers as text you can copy, for a bug report to an addon's author or a forum post.")
  frame.report:SetPoint("BOTTOMRIGHT", -PAD, 10)
  frame.report:SetScript("OnClick", function()
    if T.Active() then return end
    intro = nil
    T.Dismiss()
    Win.ShowReport(not showingReport)
  end)
  local reset = FlatButton(frame, "Reset", 66,
    "Start counting slow frames and stutters from now, and clear the list. Good right before you test "
      .. "something. Same as /perf mark.")
  reset:SetPoint("RIGHT", frame.report, "LEFT", -8, 0)
  reset:SetScript("OnClick", function()
    S:Mark()
    Render()
  end)
  frame.test = FlatButton(frame, "FPS test", 66,
    "Measures what your addons cost you in FPS: your real frame rate with them on, off and on again. "
      .. "For one addon, click it in the list.")
  frame.test:SetPoint("RIGHT", reset, "LEFT", -8, 0)
  frame.test:SetScript("OnClick", function()
    if T.Active() then return end
    if intro or T.result then
      intro = nil
      T.Dismiss()
      Render()
    else
      Win.ShowTest()
    end
  end)
end

-- what a click on a row offers. a click anywhere else closes it
local function BuildMenu()
  catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN")
  catcher:RegisterForClicks("AnyUp")
  catcher:SetScript("OnClick", function() Win.HideMenu() end)
  catcher:Hide()

  menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  menu:SetSize(176, 90)
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetClampedToScreen(true)
  menu:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
  menu:SetBackdropColor(COL.bg[1], COL.bg[2], COL.bg[3], 1)
  Outline(menu, false)
  menu.title = Text(menu, "GameFontDisableSmall")
  menu.title:SetPoint("TOPLEFT", 10, -8)
  menu.title:SetWidth(156)

  -- one line of it: text on the left, lit while the pointer is on it
  local function Line(y, label, onClick, tipText)
    local b = CreateFrame("Button", nil, menu)
    b:SetPoint("TOPLEFT", 1, -y)
    b:SetPoint("TOPRIGHT", -1, -y)
    b:SetHeight(20)
    local lit = Solid(b, "BACKGROUND", COL.text, 0.07)
    lit:SetAllPoints()
    lit:Hide()
    b.text = Text(b, "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 9, 0)
    b.text:SetText(label)
    b.text:SetTextColor(COL.text[1], COL.text[2], COL.text[3])
    b:SetScript("OnEnter", function(self)
      lit:Show()
      if tipText then Tip(self, label, tipText) end
    end)
    b:SetScript("OnLeave", function()
      lit:Hide()
      HideTip()
    end)
    b:SetScript("OnClick", onClick)
    return b
  end

  Line(24, "FPS test", function()
    local row = menu.row
    Win.HideMenu()
    Win.ShowTest(row)
  end)
  Line(44, "Report for its author", function()
    local row = menu.row
    Win.HideMenu()
    if T.Active() then return end
    intro = nil
    T.Dismiss()
    Win.ShowReport(true, row)
  end)
  -- a switch: the same box as the two under the lists, at the end of its line
  menu.chat = Line(64, "Say it in chat", function()
    S.SetQuiet(menu.row.name, not S.Quiet(menu.row.name))
    menu.chat.tick:SetShown(not S.Quiet(menu.row.name))
  end, "Off: PerfWatch doesn't name this one in chat, not for a stutter and not after an update. It still counts.")
  local box = CreateFrame("Frame", nil, menu.chat, "BackdropTemplate")
  box:SetSize(13, 13)
  box:SetPoint("RIGHT", -9, 0)
  box:SetBackdrop({ bgFile = WHITE8, edgeFile = WHITE8, edgeSize = 1 })
  box:SetBackdropColor(0, 0, 0, 0.3)
  Outline(box, false)
  menu.chat.tick = Solid(box, "OVERLAY", COL.bar)
  menu.chat.tick:SetSize(7, 7)
  menu.chat.tick:SetPoint("CENTER")
  menu:Hide()
end

function Win.ShowMenu(row)
  menu.row = row
  menu.title:SetText(row.name)
  menu.chat.tick:SetShown(not S.Quiet(row.name))
  local x, y, scale = 0, 0, UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
  if GetCursorPosition then x, y = GetCursorPosition() end
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 2, y / scale - 2)
  catcher:Show()
  menu:Show()
end

function Win.HideMenu()
  if not menu then return end
  menu:Hide()
  catcher:Hide()
  HideTip()
end

local function Build()
  BuildFrame()
  BuildHero()
  BuildAddons()
  BuildStutters()
  BuildReport()
  BuildTest()
  BuildFooter()
  BuildMenu()

  frame:SetScript("OnShow", function()
    Render()
    if ticker then ticker:Cancel() end
    ticker = C_Timer.NewTicker(1, Render)
  end)
  frame:SetScript("OnHide", function()
    if ticker then
      ticker:Cancel()
      ticker = nil
    end
    showingReport = false
    intro = nil
    reportBox.edit:ClearFocus()
    Win.HideMenu()
  end)

  tinsert(UISpecialFrames, "PerfWatchFrame")
  frame:Hide()
end

function Win.Toggle()
  if not frame then Build() end
  frame:SetShown(not frame:IsShown())
end

function Win.Open()
  if not frame then Build() end
  frame:Show()
  Render()
end

function Win.IsShown()
  return frame ~= nil and frame:IsShown()
end

-- the fps test for one row of the list, or for every addon
function Win.ShowTest(row)
  Win.Open()
  if T.Active() then return end
  showingReport = false
  reportBox.edit:ClearFocus()
  T.Dismiss()
  intro = T.Plan(row)
  Render()
end

-- the short version, into whatever tooltip asks: the addon list button's, or a bar's
function Win.SummaryLines(tip)
  S:Collect()
  local t = S.totals
  local level, text, level2, text2, level3, text3 = S:Status()
  tip:AddDoubleLine("PerfWatch", format("%d FPS", floor(t.fps + 0.5)), 1, 1, 1, 1, 1, 1)
  tip:AddDoubleLine("Addons, per frame now", Decimals(format("%.2f ms", t.recent)), 0.7, 0.7, 0.7, 1, 1, 1)
  tip:AddLine(Decimals(text), COL[level][1], COL[level][2], COL[level][3], true)
  if text2 then tip:AddLine(Decimals(text2), COL[level2][1], COL[level2][2], COL[level2][3], true) end
  if text3 then tip:AddLine(Decimals(text3), COL[level3][1], COL[level3][2], COL[level3][3], true) end
  tip:AddLine("Click to open.", 0.5, 0.5, 0.5)
end

-- tooltip for the addon list button
function Win.Summary(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
  Win.SummaryLines(GameTooltip)
  GameTooltip:Show()
end
