-- Session: what was measured since login. no frames in here, the window only reads it

local _, ns = ...
local P = ns.Profiler

local S = {
  rows = {},     -- one per addon, or per suite when grouping is on
  totals = {},   -- fps, all addons together, stutter count
  stutters = {}, -- newest first
  timeline = { ms = {}, hit = {} }, -- one entry per second of play, newest last: addon time and whether it stuttered
  fights = {},   -- the last boss fights, newest first: name, how long, stutters during it
}
ns.Session = S

local format, floor, max = string.format, math.floor, math.max
local sort, concat, insert, remove, wipe = table.sort, table.concat, table.insert, table.remove, wipe
local ipairs, pairs, next, tostring = ipairs, pairs, next, tostring
local OVER, THRESHOLDS = P.OVER, P.THRESHOLDS

local GRACE = 3      -- seconds after a loading screen that still count as loading
local CALL_FROM = 100 -- ms: a stutter this long is said in chat, when that's switched on
local CALL_GAP = 10   -- seconds between two chat lines at least
local MAX_LOG = 50
local MAX_FIGHTS = 5
local TIMELINE = 60  -- seconds the chart goes back
local ALL = "*all*"  -- all addons together, kept next to the per-addon numbers
local WATCHED = { 50, 100, 500, 1000 }

-- [name] = its counters when counting last started. what's in there doesn't count:
-- loading screens and everything before the last reset
local ignored = {}
-- [name] = its slowest frame on record when the current stretch of play started
local peakAtStart = {}
-- [name] = a record it set while you were playing
local playRecord = {}
-- [name] = counters at the last look, to tell who just stuttered
local seen = {}
local leaveSnap, loading, firstLoadDone, loadGen = nil, true, false, 0
local played, playingSince = 0, nil -- seconds of play counted, and when the current stretch began
local stutteredNow = false          -- something went in the log since the last timeline entry
local lastCombat, lastZone          -- as they were a second ago
local sessionStart = GetTime()
local polls = 0                     -- seconds of play, counted in polls
local lastCall = -CALL_GAP          -- when a stutter was last said in chat
local boss                          -- the boss fight that's on: name, at, n, worst

local function Read(name, m)
  if name == ALL then return P.Overall(m) end
  return P.AddOn(name, m)
end

function S.Span(seconds)
  seconds = floor(seconds)
  if seconds < 60 then return seconds .. " s" end
  if seconds < 3600 then return format("%d min", floor(seconds / 60)) end
  return format("%d h %02d min", floor(seconds / 3600), floor(seconds % 3600 / 60))
end

local function InCombat()
  return (InCombatLockdown and InCombatLockdown()) and true or false
end

local function Zone()
  local zone = GetRealZoneText and GetRealZoneText()
  return zone ~= "" and zone or nil
end

-- seconds you've been playing since login or the last reset, loading screens taken out. nil before the first one ends
local function PlayTime()
  if not firstLoadDone then return nil end
  return played + (playingSince and GetTime() - playingSince or 0)
end

-- spike counts

local function Counts(name)
  local t = { peak = Read(name, P.PEAK) or 0 }
  for _, ms in ipairs(THRESHOLDS) do t[ms] = Read(name, OVER[ms]) or 0 end
  return t
end

local function Snapshot()
  local t = { [ALL] = Counts(ALL) }
  for _, name in ipairs(P.Loaded()) do t[name] = Counts(name) end
  return t
end

-- frames over ms that count. raw = the counter if you already read it
local function Counted(name, ms, raw)
  local ig = ignored[name]
  return max(0, (raw or Read(name, OVER[ms]) or 0) - (ig and ig[ms] or 0))
end
S.Counted = Counted

function S.Loading()
  return loading
end

-- the game can't reset its record, so remember which records were there before you started playing
local function StartPlaying(snapshot)
  for name, counts in pairs(snapshot) do peakAtStart[name] = counts.peak end
  playingSince = GetTime()
end

-- true when this addon's slowest frame on record happened while you were playing
local function RecordSetInPlay(name, peak)
  if not firstLoadDone or peak <= 0 then return false end
  if playRecord[name] == peak then return true end
  return not loading and peak > (peakAtStart[name] or 0)
end

-- stutter log

local function Look(name)
  local t = { peak = Read(name, P.PEAK) or 0 }
  for _, ms in ipairs(WATCHED) do t[ms] = Read(name, OVER[ms]) or 0 end
  return t
end

local function Sync()
  wipe(seen)
  seen[ALL] = Look(ALL)
  for _, name in ipairs(P.Loaded()) do seen[name] = Look(name) end
end

-- what happened between two looks: log entries and how many frames, nil if nothing went over 50 ms
local function Stutters(name, was, now)
  local d = {}
  for _, ms in ipairs(WATCHED) do d[ms] = now[ms] - (was and was[ms] or 0) end
  if d[50] <= 0 then return nil, 0 end
  local who = name ~= ALL and name or nil
  local list = {}
  -- how many fell in each range, straight from the counters
  for i, ms in ipairs(WATCHED) do
    local above = WATCHED[i + 1]
    local n = d[ms] - (above and d[above] or 0)
    if n > 0 then list[#list + 1] = { name = who, n = n, floor = ms } end
  end
  -- a single frame that is also a new record: the record is exactly how long it took
  if d[50] == 1 and now.peak > 50 and now.peak > (was and was.peak or 0) then list[1].ms = now.peak end
  return list, d[50]
end

local function Log(e)
  e.time = date("%H:%M:%S")
  -- it's noticed up to a second late. only say where you were if that was the same a second ago
  local combat, zone = InCombat(), Zone()
  if combat == lastCombat then e.combat = combat end
  if zone == lastZone then e.zone = zone end
  insert(S.stutters, 1, e)
  S.stutters[MAX_LOG + 1] = nil
  stutteredNow = true
  if boss then
    e.boss = boss.name
    boss.n = boss.n + e.n
    if not S.Quiet(e.name) then boss.heard = true end
    if not boss.worst or (e.ms or e.floor) > (boss.worst.ms or boss.worst.floor) then boss.worst = e end
  end
end

-- addons you asked not to hear about in chat. kept by suite, the way the history is: one switch for an
-- addon and its modules, whichever of their lines it was set on
local function QuietKey(name)
  return P.Suites(P.Loaded())[name] or name
end

function S.Quiet(name)
  local quiet = ns.db.quiet
  return quiet ~= nil and name ~= nil and quiet[QuietKey(name)] == true
end

function S.SetQuiet(name, on)
  local quiet = ns.db.quiet or {}
  quiet[QuietKey(name)] = on and true or nil
  ns.db.quiet = next(quiet) and quiet or nil
end

-- one line in chat for the longest of what was just caught, not more often than every CALL_GAP seconds
local function Callout(e)
  if not e or not ns.db.chat or (e.ms or e.floor) < CALL_FROM then return end
  local now = GetTime()
  if now - lastCall < CALL_GAP then return end
  lastCall = now
  local who = e.name or "Several addons together"
  if e.n > 1 then
    ns.Print(format("%s held the game up %d times, %s each.", who, e.n, S.HowLong(e)))
  else
    ns.Print(format("%s held the game up for %s.", who, S.HowLong(e)))
  end
end

local function Detect()
  local found, worst = 0, nil
  local function Add(e)
    Log(e)
    if S.Quiet(e.name) then return end
    if not worst or (e.ms or e.floor) > (worst.ms or worst.floor) then worst = e end
  end
  for _, name in ipairs(P.Loaded()) do
    local now = Look(name)
    local list, n = Stutters(name, seen[name], now)
    seen[name] = now
    if list then
      for _, e in ipairs(list) do Add(e) end
      found = found + n
    end
  end
  local now = Look(ALL)
  local list, n = Stutters(ALL, seen[ALL], now)
  seen[ALL] = now
  if list and found == 0 then
    -- no single addon went over 50 ms, several small ones added up in the same frame
    for _, e in ipairs(list) do Add(e) end
  elseif list and n > found then
    -- some were one addon, the rest several adding up. how long those took can't be told apart
    Log({ n = n - found, floor = 50, open = true })
  end
  Callout(worst)
end

-- brings the log up to date: one read, more only if something stuttered since the last look
local function Catch()
  local total, last = P.Overall(OVER[50]), seen[ALL]
  if not (total and last and total == last[50]) then Detect() end
end

-- boss fights. what's caught between the pull and the end belongs to the fight, so both ends look first
function S.FightStart(name)
  if loading or not P.Available() then return end
  -- a name the game keeps from addons can't be kept or compared
  if (issecretvalue ~= nil and issecretvalue(name)) or type(name) ~= "string" then name = "The boss" end
  Catch()
  boss = { name = name, at = GetTime(), n = 0 }
end

function S:FightEnd()
  local b = boss
  if not b then return end
  if not loading then Catch() end
  boss = nil
  b.took, b.at = GetTime() - b.at, nil
  insert(self.fights, 1, b)
  self.fights[MAX_FIGHTS + 1] = nil
  -- a clean fight says nothing in chat, and neither does one where only addons you silenced stuttered.
  -- both are in the report
  if not b.heard or not ns.db.chat then return end
  local line = format("%s, %s: addons made the game stutter %d time%s.", b.name, S.Span(b.took), b.n,
    b.n == 1 and "" or "s")
  if not S.Quiet(b.worst.name) then
    line = format("%s Longest: %s, %s.", line, b.worst.name or "several addons together", S.HowLong(b.worst))
  end
  ns.Print(line)
end

-- once a second, window open or not: two profiler reads. more only after a stutter, and for the history
function S:Poll()
  if loading then return end
  if P.Available() then
    Catch()

    local line = self.timeline
    line.ms[#line.ms + 1] = P.Overall(P.RECENT) or self.totals.recent or 0
    if ns.feed then ns.feed.text = format("%.2f ms", line.ms[#line.ms]) end
    line.hit[#line.hit + 1] = stutteredNow
    stutteredNow = false
    if #line.ms > TIMELINE then
      remove(line.ms, 1)
      remove(line.hit, 1)
    end
    -- every half minute of play, one look at every addon for the history
    polls = polls + 1
    if polls % ns.History.EVERY == 0 then ns.History.Look() end
  end
  lastCombat, lastZone = InCombat(), Zone()
end

-- loading screens

function S:LeftWorld()
  loadGen = loadGen + 1
  loading = true
  boss = nil -- a fight that ends on a loading screen has no clean end to count to
  if playingSince then
    played = played + GetTime() - playingSince
    playingSince = nil
  end
  -- remember the counters so what happens on the loading screen can be left out
  if firstLoadDone and not leaveSnap then
    leaveSnap = Snapshot()
    for name, counts in pairs(leaveSnap) do
      if counts.peak > (peakAtStart[name] or 0) then playRecord[name] = counts.peak end
    end
  end
end

local function LoadingDone()
  local now = Snapshot()
  if not firstLoadDone then
    ignored = now -- login or /reload, nothing before this counts
    firstLoadDone = true
  elseif leaveSnap then
    for name, counts in pairs(now) do
      local was, ig = leaveSnap[name], ignored[name]
      if not was then
        ignored[name] = counts -- loaded on the loading screen
      else
        if not ig then
          ig = {}
          ignored[name] = ig
        end
        for _, ms in ipairs(THRESHOLDS) do ig[ms] = (ig[ms] or 0) + counts[ms] - was[ms] end
      end
    end
  end
  leaveSnap = nil
  loading = false
  StartPlaying(now)
  lastCombat, lastZone = InCombat(), Zone()
  Sync()
end

function S:EnteredWorld()
  loadGen = loadGen + 1
  local gen = loadGen
  -- a second loading screen before this fires makes it stale
  C_Timer.After(GRACE, function()
    if gen == loadGen then LoadingDone() end
  end)
end

-- count from now
function S:Mark()
  ns.History.Flush(true) -- what was counted so far still goes in the history
  ignored = Snapshot()
  wipe(playRecord)
  played = 0
  StartPlaying(ignored)
  -- reset while a loading screen is still settling: the clock starts when it's over, and only what
  -- comes after the reset is left out
  if loading then playingSince = nil end
  if leaveSnap then leaveSnap = Snapshot() end
  wipe(self.stutters)
  wipe(self.fights)
  if boss then boss.n, boss.worst, boss.heard = 0, nil, nil end
  Sync()
end

-- rows

-- one table per addon and per suite, kept so a refresh every second makes no garbage
local units, suiteRows = {}, {}

local function Unit(name)
  local u = units[name]
  if not u then
    u = { name = name }
    u.members = { u }
    units[name] = u
  end
  return u
end

local function SuiteRow(key)
  local r = suiteRows[key]
  if not r then
    r = { name = key, members = {} }
    suiteRows[key] = r
  end
  return r
end

-- reads the profiler for every loaded addon and fills rows and totals
function S:Collect()
  local list = P.Loaded()
  local suites = ns.db.group and P.Suites(list) or nil
  local rows, t = self.rows, self.totals
  wipe(rows)
  for _, r in pairs(suiteRows) do wipe(r.members) end

  local sumRecent, sumOver50, topOver50, behind = 0, 0, 0, false
  for _, name in ipairs(list) do
    local u = Unit(name)
    local raw50 = P.AddOn(name, OVER[50]) or 0
    u.recent = P.AddOn(name, P.RECENT) or 0
    u.session = P.AddOn(name, P.SESSION) or 0
    u.peak = P.AddOn(name, P.PEAK) or 0
    u.peakInPlay = RecordSetInPlay(name, u.peak)
    u.over5 = Counted(name, 5)
    u.over50 = Counted(name, 50, raw50)
    sumRecent, sumOver50 = sumRecent + u.recent, sumOver50 + u.over50
    if u.over50 > topOver50 then topOver50 = u.over50 end
    -- a stutter the log hasn't got yet
    if not loading and (not seen[name] or raw50 > seen[name][50]) then behind = true end
    local r = SuiteRow(suites and suites[name] or name)
    if #r.members == 0 then rows[#rows + 1] = r end
    r.members[#r.members + 1] = u
  end

  for i, r in ipairs(rows) do
    if #r.members == 1 then
      rows[i] = r.members[1] -- on its own, it's just that addon
    else
      -- a suite: times and counts are its modules added up, the slowest frame is its slowest module's
      r.recent, r.session, r.peak, r.over5, r.over50, r.peakInPlay = 0, 0, 0, 0, 0, false
      for _, u in ipairs(r.members) do
        r.recent, r.session = r.recent + u.recent, r.session + u.session
        r.over5, r.over50 = r.over5 + u.over5, r.over50 + u.over50
        if u.peak > r.peak or (u.peak == r.peak and u.peakInPlay) then r.peak, r.peakInPlay = u.peak, u.peakInPlay end
      end
    end
  end

  t.addons = #list
  -- no session average for all addons together: the game's overall one counts frames from before you
  -- logged in, so it comes out lower than a single addon's
  t.recent = P.Overall(P.RECENT) or sumRecent
  -- frames where all addons together went over 50 ms, also when no single one did.
  -- if that counter is missing or lower than one addon's own count it can't be right, add up the addons instead
  local all = P.Overall(OVER[50])
  all = all and Counted(ALL, 50, all)
  t.stutters = (all and all >= topOver50) and all or sumOver50
  t.fps = GetFramerate() or 0
  -- the addons' part of everything the game does per frame. both numbers are the profiler's, over the same 60 frames
  local game = P.Application(P.RECENT)
  t.share = (game and game > 0 and t.recent <= game) and t.recent / game or nil
  -- only for the colour, when the profiler has no number for the whole game: against the frame time
  t.load = t.share or t.recent * t.fps / 1000
  t.played = PlayTime()

  if behind then Detect() end
end

-- just the two numbers at the top. while an fps test is on the window reads nothing else,
-- so it costs the same in every run whatever is loaded
function S:Glance()
  local t = self.totals
  t.fps = GetFramerate() or 0
  t.recent = P.Overall(P.RECENT) or t.recent or 0
end

local sortKey
local function ByNumber(a, b)
  local x, y = a[sortKey], b[sortKey]
  if x == y then return a.name < b.name end
  return x > y
end
local function ByName(a, b) return a.name:lower() < b.name:lower() end

function S:Sort(key)
  sortKey = key
  sort(self.rows, key == "name" and ByName or ByNumber)
end

-- the extra numbers for one row's tooltip
function S:Detail(row)
  local d = { counts = {} }
  for _, ms in ipairs(THRESHOLDS) do d.counts[ms] = 0 end
  for _, u in ipairs(row.members) do
    for _, ms in ipairs(THRESHOLDS) do d.counts[ms] = d.counts[ms] + Counted(u.name, ms) end
  end
  d.share = self.totals.recent > 0 and row.recent / self.totals.recent or 0
  return d
end

-- two facts, each with how serious it is ("good" | "warn" | "bad"): what addons take right now,
-- and the stutters so far. nothing guessed. the second is missing until counting has started
function S:Status()
  if not P.Available() then return "bad", "This client has no addon profiler, so there is nothing to measure." end
  if P.Off() then return "bad", "The game's addon profiler is switched off, so every number reads 0." end
  local t = self.totals
  local level = t.load >= 0.25 and "bad" or t.load >= 0.10 and "warn" or "good"
  local now
  if t.share then
    local percent = floor(t.share * 100 + 0.5)
    now = format("Addons take %s of each frame right now.", percent < 1 and "less than 1%" or percent .. "%")
  else
    now = format("Addons take %.2f ms of each frame right now.", t.recent)
  end
  if not t.played then return level, now end
  if t.stutters > 0 then
    return level, now, "bad", format("They made the game stutter %d time%s in %s of play.", t.stutters,
      t.stutters == 1 and "" or "s", S.Span(t.played))
  end
  return level, now, "good", format("No stutters from them in %s of play.", S.Span(t.played))
end

function S.HowLong(e)
  if e.ms then return format("%d ms", floor(e.ms + 0.5)) end
  if e.open then return "over 50 ms" end
  if e.floor >= 1000 then return "over 1 s" end
  if e.floor >= 500 then return "0.5-1 s" end
  if e.floor >= 100 then return "100-500 ms" end
  return "50-100 ms"
end

function S.Who(e)
  local who = e.name or "several addons"
  return e.n > 1 and (who .. " x" .. e.n) or who
end

function S.Where(e)
  if e.boss then return e.boss end
  if e.combat and e.zone then return "combat, " .. e.zone end
  return e.combat and "combat" or e.zone or ""
end

-- "Questie 0.30, SpellCoda 0.06": the first few rows by key, leaving out what's under least
local function Top(rows, key, fmt, least)
  S:Sort(key)
  local parts = {}
  for i = 1, #rows do
    local v = rows[i][key]
    if #parts < 5 and v >= least then parts[#parts + 1] = rows[i].name .. " " .. format(fmt, v) end
  end
  return #parts > 0 and concat(parts, ", ") or "none"
end

-- plain lines for chat or to copy. short leaves out the stutter list
function S:Report(short)
  if not P.Available() then return { "this client has no addon profiler, so there is nothing to measure." } end
  if P.Off() then return { "the game's addon profiler is switched off, so every number reads 0." } end
  self:Collect()
  local t, rows, lines = self.totals, self.rows, {}
  lines[1] = format("PerfWatch %s, %s since login or /reload, %d addons.", ns.VERSION,
    S.Span(GetTime() - sessionStart), t.addons)
  lines[2] = format("FPS %d now. Addons %.2f ms per frame now%s.", floor(t.fps + 0.5), t.recent,
    t.share and format(", %.1f%% of the time the game takes per frame", t.share * 100) or "")
  lines[3] = "Most time per frame, average ms: " .. Top(rows, "session", "%.2f", 0.005)
  lines[4] = format("Stutters over 50 ms in %s of play, loading screens left out: %d. By addon: %s",
    S.Span(t.played or 0), t.stutters, Top(rows, "over50", "%d", 1))
  if not short then
    for i = 1, #self.stutters do
      local e = self.stutters[i]
      if i > 8 then
        lines[#lines + 1] = format("  and %d more", #self.stutters - 8)
        break
      end
      local where = S.Where(e)
      lines[#lines + 1] = format("  %s %s, %s%s", e.time, S.Who(e), S.HowLong(e),
        where ~= "" and (" (" .. where .. ")") or "")
    end
  end
  if not short and #self.fights > 0 then
    local parts = {}
    for i, b in ipairs(self.fights) do
      parts[i] = format("%s (%s) %s", b.name, S.Span(b.took), b.n == 0 and "none" or tostring(b.n))
    end
    lines[#lines + 1] = "Stutters during boss fights: " .. concat(parts, ", ")
  end
  lines[#lines + 1] = "Frames over 5 ms: " .. Top(rows, "over5", "%d", 1)
  lines[#lines + 1] = "Slowest single frame, loading screens included (ms): " .. Top(rows, "peak", "%.1f", 0.05)
  if not short then
    for _, line in ipairs(ns.Test.Lines()) do lines[#lines + 1] = line end
  end
  self:Sort(ns.db.sort)
  return lines
end

-- one addon's numbers as text for its author. row: a line of the list, an addon or a suite
function S:AuthorReport(row)
  local version = P.Version(row.name)
  for _, u in ipairs(row.members) do
    if version ~= "" then break end
    version = P.Version(u.name)
  end
  local game = ""
  if GetBuildInfo then
    local client, build = GetBuildInfo()
    game = format(" on WoW %s (%s)", tostring(client), tostring(build))
  end
  local t, d, lines = self.totals, self:Detail(row), {}
  lines[1] = format("%s%s, measured with PerfWatch %s%s.", row.name, version ~= "" and (" " .. version) or "",
    ns.VERSION, game)
  if #row.members > 1 then lines[#lines + 1] = format("%d modules, their numbers added up.", #row.members) end
  lines[#lines + 1] = format("Time per frame: %.3f ms now, %.3f ms on average since login or /reload.", row.recent,
    row.session)
  lines[#lines + 1] = format("Slowest single frame: %.1f ms%s.", row.peak,
    row.peakInPlay and "" or ", on a loading screen or before the last reset")
  lines[#lines + 1] = format("Slow frames in %s of play, loading screens left out: %d over 5 ms, %d over 10 ms, "
    .. "%d over 50 ms, %d over 100 ms.", S.Span(t.played or 0), d.counts[5], d.counts[10], d.counts[50], d.counts[100])
  local mine, shown = {}, 0
  for _, u in ipairs(row.members) do mine[u.name] = true end
  for _, e in ipairs(self.stutters) do
    if e.name and mine[e.name] then
      shown = shown + 1
      if shown > 8 then break end
      local where = S.Where(e)
      -- a suite's line says which module it was
      lines[#lines + 1] = format("  %s %s%s%s%s", e.time, #row.members > 1 and (e.name .. ", ") or "",
        S.HowLong(e), e.n > 1 and (" x" .. e.n) or "", where ~= "" and (" (" .. where .. ")") or "")
    end
  end
  local history = ns.History.Lines(row)
  if history then
    for i = 1, #history, 2 do
      -- the labels are the tooltip's: "9.8.1, since 01 Dec", "9.8.0 before", or "All sessions" with no version
      local label = history[i]
      if label ~= "All sessions" then label = (label:sub(1, 1) == " " and "The version" or "Version ") .. label end
      lines[#lines + 1] = format("%s: %s.", label, history[i + 1])
    end
  end
  local last = ns.Test.Last(row.name)
  if last then
    lines[#lines + 1] = format("FPS test (%s%s): %s %s", last.when, last.zone and (", " .. last.zone) or "",
      ns.Test.Headline(last), ns.Test.Detail(last))
  end
  lines[#lines + 1] = "The numbers are from the game's own addon profiler (C_AddOnProfiler)."
  return lines
end
