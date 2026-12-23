-- Test: your real fps with addons on, off and on again, measured. nothing in here runs unless you start one

local ADDON, ns = ...
local P = ns.Profiler

local T = {}
ns.Test = T

local format, abs, max, min, floor, ceil = string.format, math.abs, math.max, math.min, math.floor, math.ceil
local concat, insert, ipairs = table.concat, table.insert, ipairs

local RUN = 20     -- seconds counted per run
local SETTLE = 10  -- seconds left alone after a loading screen
local RESTART = 2  -- seconds left alone before a run starts, or starts again
local KEEP = 20    -- results remembered
-- finding which one: a run within this share of the cost of one end counts as that end. the test before it
-- only starts a search when its two runs with the addons are within a quarter of the cost of each other, so
-- this leaves room for a run that wanders as much again (seen in game, 13 Dec: 104 to 124 fps with one
-- addon wasting 6 ms a frame under vertical sync)
local NEAR = 0.35
local ALL = "*all*"
local PHASES = { "first", "off", "back" }
T.RUN, T.SETTLE, T.RESTART, T.ALL = RUN, SETTLE, RESTART, ALL

-- ns.db.test holds a test while it's on, so it gets through the two reloads:
--   phase    "first" | "off" | "back": which of the three runs it's at
--   addons   what gets switched off, who and id: the character's name and GUID, before: what was loaded
--   runs     [phase] = fps
--   cpu      [phase] = { ms, update, n, lo, hi }: the time the CPU worked on a frame in that run, from the
--            game's own numbers, read once a second. missing when the game didn't answer often enough
--   waiting  the switch is made and the reload still has to happen
-- finding which one, after a test of every addon that showed a cost: half of them off at a time, the half
-- the cost follows is halved again, and what's left is tested on its own the usual way.
--   phase    "find" while halving, "done" when it ends with nothing to test on its own
--   find     on, off: the two numbers of the test before. left, names: the groups still in question and
--            what they're called. cut: how many of them, from the front, are off in this run.
--            said: what the run showed, "off" | "on" | "both" | "drift"
--   addons   what's off right now
--   halved   this test came out of a search, also the last one, of the one addon that was left
local runner          -- counts frames. only has an OnUpdate while a run counts down or measures
local state, why      -- "wait" | "run" | "hold" | "ready" | "stuck", and what it's on hold for
local settling        -- the wait is the long one after a loading screen
local left = 0        -- seconds to go
local frames, total = 0, 0
local SLICE = RUN / 4 -- a run is also counted in four parts, to see whether fps held still inside it
local partFrames, partTime, lo, hi = 0, 0, nil, nil -- the part being counted, and the lowest and highest so far
local ASKS = 10       -- answers a run needs for its CPU time to count
local asked = 0       -- seconds of the run the game was asked at
local cpuN, cpuSum, updSum, cpuLo, cpuHi = 0, 0, 0, nil, nil
local cpuParts = {}   -- [1..4] = { sum, answers }: the same four parts, for the CPU's time

T.result = nil        -- the last test that ended, until the window lets go of it

local function InCombat()
  return (InCombatLockdown and InCombatLockdown()) and true or false
end

local function Moving()
  return (IsPlayerMoving and IsPlayerMoving()) and true or false
end

local function Zone()
  local zone = GetRealZoneText and GetRealZoneText()
  return zone ~= "" and zone or nil
end

-- the game can hide who a unit is. a hidden value can't be compared or saved, so it counts as not known
local function Plain(v)
  if type(v) ~= "string" or (issecretvalue ~= nil and issecretvalue(v)) then return nil end
  return v
end

-- this character, the way the game's addon list names it
local function Me()
  return Plain(UnitGUID("player"))
end

local function Reload()
  local reload = (C_UI and C_UI.Reload) or ReloadUI
  if reload then reload() end
end

local function CVar(name)
  local get = (C_CVar and C_CVar.GetCVar) or GetCVar
  if not get then return nil end
  local ok, value = pcall(get, name)
  return ok and value or nil
end

local function Setting(switch, value)
  local n = CVar(switch) == "1" and tonumber(CVar(value)) or nil
  return (n and n > 0) and n or nil
end

-- the settings that hold fps somewhere: a ceiling, the screen's refresh rate, the picture quality the game
-- gives up to reach a target, and the ceiling while the game isn't the window in front
function T.Limit()
  return { cap = Setting("useMaxFPS", "maxFPS"), vsync = CVar("vsync") == "1",
    target = Setting("useTargetFPS", "targetFPS"), away = Setting("useMaxFPSBk", "maxFPSBk") }
end

local function Refresh()
  if ns.Window then ns.Window.Refresh() end
end

local function WindowShown()
  return ns.Window ~= nil and ns.Window.IsShown()
end

function T.Active()
  return ns.db ~= nil and ns.db.test ~= nil
end

local function At(fps, setting)
  return setting ~= nil and abs(fps - setting) <= setting * 0.02
end

-- the same three runs in the time the CPU worked on a frame. a limit on fps doesn't hide a cost there.
-- only when every run has that number, none of them reads as long as the whole frame (then the waiting
-- is inside it and it says nothing), and the two runs with are within a tenth of each other
local function Work(r, cpu)
  local x, y, z = cpu and cpu.first, cpu and cpu.off, cpu and cpu.back
  if not (x and y and z) then return nil end
  r.cpu = { first = x.ms, off = y.ms, back = z.ms }
  -- how far the answers inside each run were apart, and how many there were. kept with the result
  r.span = {}
  for phase, c in pairs(cpu) do
    if phase ~= "find" then
      r.span[phase] = { lo = c.lo, hi = c.hi, n = c.n, update = c.update, least = c.least, most = c.most }
    end
  end
  if x.ms >= 970 / r.first or y.ms >= 970 / r.off or z.ms >= 970 / r.back then return nil end
  local on, apart = (x.ms + z.ms) / 2, abs(x.ms - z.ms)
  if apart > on * 0.10 then return nil end
  local w = { first = x.ms, off = y.ms, back = z.ms, on = on, diff = on - y.ms,
    low = min(x.ms, z.ms) - y.ms, high = max(x.ms, z.ms) - y.ms }
  -- a cost: the run without is under both runs with, by more than those two differ and by more than 5%,
  -- and it was under them all the way: its highest part is below the lowest part of either run with.
  -- so a number that wanders on this PC can't pass for a cost
  local under = (y.most or y.ms) < min(x.least or x.ms, z.least or z.ms)
  if under and w.low > max(apart, on * 0.05) then
    w.kind, w.steady = "costs", apart <= on * 0.02
  else
    w.kind = "same"
  end
  return w
end

-- what the three runs say, and nothing more. a cost only counts when the run without beats both runs with.
-- cpu: [phase] = { ms = ... }, the CPU's time per frame in each run, when the game gave it
function T.Verdict(a, b, c, limit, cpu)
  limit = limit or {}
  local on, lowest, highest = (a + c) / 2, min(a, b, c), max(a, b, c)
  local r = { first = a, off = b, back = c, on = on, diff = b - on, low = b - max(a, c), high = b - min(a, c) }
  local apart, margin = abs(a - c), on * 0.01
  -- one run stuck at the background limit and well under the others: the game wasn't in front for it.
  -- both runs with at that number is something else, that can be what the addons really cost
  if At(lowest, limit.away) and highest > lowest * 1.1 and not (At(a, limit.away) and At(c, limit.away)) then
    r.kind, r.away = "away", limit.away
  elseif apart > on * 0.10 then
    r.kind = "apart"
  elseif r.low > margin then
    r.kind = "costs"
    r.steady = apart <= on * 0.02 -- the two runs with agree: one number says it
  elseif r.high < -margin then
    r.kind = "lower"
  else
    r.kind = "same"
    -- nothing can show while something holds fps where it is
    if limit.cap and on >= limit.cap * 0.97 then
      r.cap = limit.cap
    elseif At(on, limit.target) then
      r.aim = limit.target
    elseif limit.vsync and on >= 58 then
      r.vsync = true
    end
  end
  local work = Work(r, cpu)
  -- fps didn't move: what the CPU's time says is the result
  if r.kind == "same" then r.work = work end
  return r
end

-- counting

local Finish

-- one answer from the game. the one asked for as the run starts is thrown away: it may reach back
-- to before the run
local function Sample(s)
  if state ~= "run" or total < 0.5 then return end
  cpuN, cpuSum, updSum = cpuN + 1, cpuSum + s.cpu, updSum + (s.update or 0)
  if not cpuLo or s.cpu < cpuLo then cpuLo = s.cpu end
  if not cpuHi or s.cpu > cpuHi then cpuHi = s.cpu end
  local i = min(floor(total / SLICE) + 1, 4)
  local part = cpuParts[i] or { 0, 0 }
  part[1], part[2] = part[1] + s.cpu, part[2] + 1
  cpuParts[i] = part
end

-- the lowest and the highest of the four parts' averages. a part with one answer isn't an average
local function PartRange()
  local least, most
  for _, part in pairs(cpuParts) do
    if part[2] > 1 then
      local ms = part[1] / part[2]
      if not least or ms < least then least = ms end
      if not most or ms > most then most = ms end
    end
  end
  return least, most
end

-- one part of a run is over. the last one ends with the run, a frame or two short, and still counts
local function Part()
  if partTime >= SLICE * 0.9 then
    local fps = partFrames / partTime
    if not lo or fps < lo then lo = fps end
    if not hi or fps > hi then hi = fps end
  end
  partFrames, partTime = 0, 0
end

local function OnUpdate(_, elapsed)
  if state == "wait" then
    left = left - elapsed
    if left > 0 then return end
    if InCombat() then
      state, why = "hold", "combat"
    elseif Moving() then
      state, why = "hold", "moving"
    else
      state, frames, total, left = "run", -1, 0, RUN
      partFrames, partTime, lo, hi = 0, 0, nil, nil
      asked, cpuN, cpuSum, updSum, cpuLo, cpuHi = 0, 0, 0, 0, nil, nil
      cpuParts = {}
      P.WatchFrames(Sample)
      P.AskFrames()
      return
    end
    runner:SetScript("OnUpdate", nil)
    Refresh()
  elseif state == "run" then
    frames = frames + 1
    -- the first frame's time began before the run did
    if frames > 0 then
      total = total + elapsed
      left = RUN - total
      partFrames, partTime = partFrames + 1, partTime + elapsed
      if total >= asked + 1 and total < RUN then
        asked = floor(total)
        P.AskFrames()
      end
      if partTime >= SLICE or total >= RUN then Part() end
      if total >= RUN then Finish() end
    end
  end
end

local function Begin(wait)
  state, why, left, settling = "wait", nil, wait, wait >= SETTLE
  runner:SetScript("OnUpdate", OnUpdate)
end

local function Hold(reason)
  state, why = "hold", reason
  runner:SetScript("OnUpdate", nil)
  P.WatchFrames(nil)
end

local EVENTS = {
  "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_LEAVING_WORLD",
  "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING", "PLAYER_STARTED_TURNING", "PLAYER_STOPPED_TURNING",
  "PLAYER_STARTED_LOOKING", "PLAYER_STOPPED_LOOKING",
}

-- a run only counts if you stood still, out of combat, for all of it
local function OnEvent(_, event)
  if state ~= "wait" and state ~= "run" and state ~= "hold" then return end
  if event == "PLAYER_LEAVING_WORLD" then
    Hold("loading")
  elseif event == "PLAYER_REGEN_DISABLED" then
    Hold("combat")
  elseif event == "PLAYER_REGEN_ENABLED" then
    if why == "combat" then Begin(RESTART) end
  elseif event:find("STARTED", 1, true) then
    if state ~= "hold" then Hold("moving") end
  elseif why == "moving" then
    Begin(RESTART)
  end
  Refresh()
end

local function Listen(on)
  if not runner then
    if not on then return end
    runner = CreateFrame("Frame")
    runner:SetScript("OnEvent", OnEvent)
  end
  for _, event in ipairs(EVENTS) do
    pcall(on and runner.RegisterEvent or runner.UnregisterEvent, runner, event)
  end
  if not on then
    runner:SetScript("OnUpdate", nil)
    P.WatchFrames(nil)
    state, why = nil, nil
  end
end

local function Switch(test, on)
  for _, name in ipairs(test.addons) do P.Switch(name, test.id, on) end
  P.Save()
end

-- words

local function Names(list)
  if #list <= 4 then return concat(list, ", ") end
  return format("%s, %s, %s and %d more", list[1], list[2], list[3], #list - 3)
end

-- "Questie is" / "your addons are"
local function Is(t, capital)
  if t.target ~= ALL then return t.label .. " is" end
  return capital and "Your addons are" or "your addons are"
end

local function It(t)
  return t.target == ALL and "them" or "it"
end

function T.Headline(r)
  local all = r.target == ALL
  if r.kind == "costs" then
    local who = all and "Your addons cost" or (r.label .. " costs")
    if r.steady then return format("%s you %.1f FPS here.", who, r.diff) end
    return format("%s you %.1f to %.1f FPS here.", who, r.low, r.high)
  elseif r.kind == "away" then
    return "This one doesn't count."
  elseif r.kind == "lower" then
    return format("FPS was lower without %s here.", all and "your addons" or r.label)
  elseif r.kind == "apart" then
    return "Can't tell here."
  elseif r.kind == "same" then
    local w = r.work
    if w and w.kind == "costs" then
      local who = all and "Your addons take" or (r.label .. " takes")
      if w.steady then return format("%s %.2f ms a frame here.", who, w.diff) end
      return format("%s %.2f to %.2f ms a frame here.", who, w.low, w.high)
    end
    return (not w and (r.cap or r.aim or r.vsync)) and "No difference here." or "No difference you can measure here."
  elseif r.kind == "spread" then
    return "The cost didn't go with either half."
  elseif r.kind == "drift" then
    return "Can't tell here."
  elseif r.kind == "failed" then
    return "The test stopped."
  end
  return "Cancelled."
end

function T.Detail(r)
  if r.kind == "spread" then
    return format("With %s off: %.1f FPS. With all of them on it was %.1f, with all of them off %.1f. That's in "
      .. "between: either several addons share the cost, or FPS isn't steady enough here to tell.", r.half, r.back,
      r.first, r.off)
  elseif r.kind == "drift" then
    return format("With %s off: %.1f FPS. That's outside what the test before measured, %.1f with all of them on "
      .. "and %.1f with all of them off. Your FPS changed in between, so the search stopped.", r.half, r.back,
      r.first, r.off)
  elseif r.kind == "failed" and r.early == "mid" then
    return format("The game didn't switch %s off, so the search stopped. Everything is switched back on, "
      .. "/reload to load it.", r.culprit)
  elseif r.kind == "failed" and r.early then
    return format("The game didn't switch %s off, so there's nothing to compare. Nothing was changed.", r.culprit)
  elseif r.kind == "failed" then
    return format("%s was still loaded after the reload, so there was nothing to compare. "
      .. "Everything is switched back on, /reload to load it.", r.culprit)
  elseif r.kind == "cancelled" then
    return format("%s switched back on. Type /reload to load %s.", Is(r, true), It(r))
  end
  local runs = format("%.1f and %.1f FPS with %s, %.1f without.", r.first, r.back, It(r), r.off)
  local cpu = r.cpu and format(" %.2f and %.2f ms with %s, %.2f without.", r.cpu.first, r.cpu.back, It(r), r.cpu.off)
  if r.kind == "away" then
    return runs .. format(" %d is your Background FPS setting, what you get while the game isn't the window in "
      .. "front. Keep it in front for all three runs.", r.away)
  elseif r.kind == "apart" then
    return runs .. format(" The two runs with %s are too far apart to compare. Try a spot where less is going on.",
      It(r))
  elseif r.work then
    -- fps was held or didn't move, the CPU's time per frame is what was compared
    local why = r.cap and format(" %d is your Max FPS setting, so it was measured in CPU time per frame:", r.cap)
      or r.aim and format(" %d is your Target FPS setting, so it was measured in CPU time per frame:", r.aim)
      or r.vsync and " Vertical sync is on, so it was measured in CPU time per frame:"
      or " CPU time per frame:"
    return runs .. why .. cpu
  elseif r.cap then
    return runs .. format(" %d is your Max FPS setting, so a cost can't show here. Test where your FPS is lower, "
      .. "or raise the limit.", r.cap)
  elseif r.aim then
    return runs .. format(" %d is your Target FPS setting. The game lowers the picture quality to hold it, and "
      .. "that can hide a cost. Test where your FPS is lower.", r.aim)
  elseif r.vsync then
    return runs .. " Vertical sync is on, and that holds your FPS at your screen's refresh rate. If that's what "
      .. "you're at here, a cost can't show. Test where your FPS is lower."
  elseif r.total and r.kind == "costs" then
    -- the one a search ended on, next to what all of them cost in the test before it
    return runs .. format(" All your addons together cost %.1f.", r.total)
  elseif r.total then
    return runs .. " Switching off half at a time pointed at it, but tested on its own it shows no cost."
  elseif r.kind == "costs" and cpu then
    return runs .. " CPU time per frame:" .. cpu
  end
  return runs
end

-- what the first run already shows, before anything is switched off: fps that moved too much to compare,
-- or fps that never left a limit. both are read from the run itself, in its four parts. the 10% is the
-- same line the result draws between its two runs with. second value: it's no warning, the test can go on
function T.FirstRun(test)
  local fps, s = test.runs.first, test.spread and test.spread.first
  if not fps or not s then return nil end
  local swing = s[2] - s[1]
  if swing > fps * 0.10 then
    return format("FPS moved between %d and %d during this run. That's too unsteady to compare. Try a spot "
      .. "where less is going on.", floor(s[1] + 0.5), floor(s[2] + 0.5))
  elseif swing <= fps * 0.01 then
    local limit = T.Limit()
    local held = (limit.cap and fps >= limit.cap * 0.97) or At(fps, limit.target) or (limit.vsync and fps >= 58)
    local c = test.cpu and test.cpu.first
    -- fps is held, and the CPU's time per frame is well under the frame's length: that can be compared
    if held and c and c.ms < 970 / fps then
      return format("FPS is held at %d here, so the test goes by CPU time per frame.", floor(fps + 0.5)), true
    end
    if limit.cap and fps >= limit.cap * 0.97 then
      return format("FPS stayed at your Max FPS setting (%d) for the whole run. A cost can't show here.", limit.cap)
    elseif At(fps, limit.target) then
      return format("FPS stayed at your Target FPS setting (%d) for the whole run. A cost can't show here.",
        limit.target)
    elseif limit.vsync and fps >= 58 then
      return format("FPS stayed at %.1f for the whole run and vertical sync is on. If that's your screen's "
        .. "refresh rate, a cost can't show here.", fps)
    end
  end
end

-- the last result for a row name, or ALL
function T.Last(target)
  for _, r in ipairs(ns.db.results or {}) do
    if r.target == target then return r end
  end
end

-- for the report
function T.Lines()
  local lines = {}
  for i, r in ipairs(ns.db.results or {}) do
    if i > 3 then break end
    lines[i] = format("FPS test, %s (%s%s): %s %s", r.target == ALL and "all addons" or r.label, r.when,
      r.zone and (", " .. r.zone) or "", T.Headline(r), T.Detail(r))
  end
  return lines
end

-- starting, going on, stopping

-- what a test of this row would switch off. no row: every addon
function T.Plan(row)
  local all = row == nil
  local id = Me()
  local plan = { target = all and ALL or row.name, label = all and "all addons" or row.name,
    who = Plain(UnitName("player")) or "that character", id = id, addons = {}, also = {} }
  if not P.CanSwitch() then
    plan.blocked = "This client doesn't let an addon switch addons off, so there's nothing to test with."
    return plan
  elseif not id then
    plan.blocked = "The game won't say which character this is right now, so nothing can be switched off for it."
    return plan
  end
  local names = {}
  if all then
    for i, name in ipairs(P.Loaded()) do names[i] = name end
  else
    for i, unit in ipairs(row.members) do names[i] = unit.name end
  end
  for _, name in ipairs(names) do
    if name ~= ADDON and P.Enabled(name, id) then plan.addons[#plan.addons + 1] = name end
  end
  if not all and #names == 1 and names[1] == ADDON then
    plan.blocked = "PerfWatch has to stay on to do the measuring, so it can't test itself."
  elseif #plan.addons == 0 then
    plan.blocked = "There's nothing here that can be switched off."
  elseif not all then
    plan.also = P.Dependents(plan.addons)
  end
  return plan
end

function T.Start(plan)
  if T.Active() or plan.blocked or InCombat() then return false end
  local before = {}
  for i, name in ipairs(P.Loaded()) do before[i] = name end
  ns.db.test = { phase = "first", target = plan.target, label = plan.label, who = plan.who, id = plan.id,
    addons = plan.addons, also = plan.also, before = before, runs = {}, zone = Zone(), when = date("%d %b %H:%M") }
  T.result = nil
  Listen(true)
  Begin(RESTART)
  return true
end

-- the switch didn't take: stop and put everything back. early: found out before reloading
local function Failed(test, name, early)
  Switch(test, true)
  ns.db.test = nil
  Listen(false)
  T.result = { kind = "failed", target = test.target, label = test.label, culprit = name, early = early }
  ns.Window.Open()
end

-- finding which one

local function Flat(groups, from, to)
  local names = {}
  for i = from, to do
    for _, name in ipairs(groups[i]) do names[#names + 1] = name end
  end
  return names
end

-- runs it takes at most to get from this many groups to one
local function Halvings(n)
  local steps = 0
  while n > 1 do
    n, steps = ceil(n / 2), steps + 1
  end
  return steps
end

-- what the first so many groups are called together
local function Called(f, n)
  local keys = {}
  for i = 1, n do
    for _, key in ipairs(f.names[i]) do keys[#keys + 1] = key end
  end
  return Names(keys)
end

-- one group as the name of a test: what can only be switched together is joined, "BugSack + !BugGrabber"
local function Joined(keys)
  if #keys <= 3 then return concat(keys, " + ") end
  return format("%s + %s + %d more", keys[1], keys[2], #keys - 2)
end

-- can the result on screen be searched: a test of every addon, a cost well clear of what the two runs with
-- them differ by, and more than one thing to switch. the groups are worked out once per result
local findFor, findGroups, findNames, findPlan
function T.CanFind()
  local r = T.result
  if T.Active() or not r or r.target ~= ALL or r.kind ~= "costs" then return nil end
  if r.low < max(abs(r.first - r.back), r.on * 0.01) * 4 then return nil end
  if findFor ~= r then
    findFor, findGroups, findNames, findPlan = r, nil, nil, T.Plan()
    if not findPlan.blocked then findGroups, findNames = P.Groups(findPlan.addons) end
  end
  if not findGroups or #findGroups < 2 then return nil end
  -- the halvings, one reload to switch everything back on, and two for the test of what's left
  return Halvings(#findGroups) + 3
end

-- the first half of what's left goes off, what was off before comes back on, and the game reloads
local function Halve(test)
  local f = test.find
  Switch(test, true)
  f.cut = ceil(#f.left / 2)
  test.addons = Flat(f.left, 1, f.cut)
  Switch(test, false)
  for _, name in ipairs(test.addons) do
    if P.Enabled(name, test.id) then
      Failed(test, name, f.step > 0 and "mid" or true)
      return false
    end
  end
  f.step, f.said, f.fps, f.half = f.step + 1, nil, nil, nil
  test.runs.find, test.spread, test.stopped, test.waiting = nil, nil, nil, true
  test.cpu = nil
  state = "stuck" -- only ever shown if the game doesn't reload
  Reload()
  return true
end

function T.Find()
  if not T.CanFind() or InCombat() then return false end
  local r, plan = T.result, findPlan
  local before = {}
  for i, name in ipairs(P.Loaded()) do before[i] = name end
  local test = { phase = "find", target = ALL, label = "which one", who = plan.who, id = plan.id, addons = {},
    also = {}, before = before, runs = {}, zone = Zone(), when = date("%d %b %H:%M"), halved = true,
    find = { on = r.on, off = r.off, left = findGroups, names = findNames, step = 0 } }
  findFor, findGroups, findNames, findPlan = nil, nil, nil, nil
  ns.db.test = test
  T.result = nil
  Listen(true)
  return Halve(test)
end

-- a run of the search is measured: which side is the cost on
local function Judge(test)
  local f = test.find
  local fps = test.runs.find
  local share = (fps - f.on) / (f.off - f.on) -- how much of the cost came back with this half off
  f.fps, f.half = fps, Called(f, f.cut)
  if share > 1 + NEAR or share < -NEAR then
    f.said = "drift"
  elseif share >= 1 - NEAR then
    f.said = "off"
  elseif share <= NEAR then
    f.said = "on"
  else
    f.said = "both"
  end
  if f.said ~= "off" and f.said ~= "on" then return end
  local kept, names = {}, {}
  local from, to = f.said == "off" and 1 or f.cut + 1, f.said == "off" and f.cut or #f.left
  for i = from, to do
    kept[#kept + 1], names[#names + 1] = f.left[i], f.names[i]
  end
  f.left, f.names = kept, names
end

-- the button after a run of the search: the next half, the test of the one that's left, or the end
local function FindNext(test)
  local f = test.find
  if f.said == "both" or f.said == "drift" then
    Switch(test, true)
    test.phase, test.waiting = "done", true
  elseif #f.left > 1 then
    return Halve(test)
  else
    -- one left: from here on it's the usual test, of that one. its first run comes after this reload
    Switch(test, true)
    local label = Joined(f.names[1])
    test.phase, test.target, test.label, test.addons, test.runs = "first", label, label, f.left[1], {}
    test.total, test.find, test.spread, test.stopped, test.waiting = f.off - f.on, nil, nil, nil, true
    test.cpu = nil
  end
  state = "stuck"
  Reload()
  return true
end

-- a search that ended with nothing to test on its own, after the reload that loads everything again
local function Ended(test)
  local f = test.find
  local r = { kind = f.said == "drift" and "drift" or "spread", target = ALL, label = "all addons", zone = test.zone,
    when = test.when, first = f.on, off = f.off, back = f.fps, half = f.half, halved = true }
  ns.db.test = nil
  Listen(false)
  local list = ns.db.results or {}
  ns.db.results = list
  insert(list, 1, r)
  list[KEEP + 1] = nil
  T.result = r
  ns.Window.Open()
end

-- the button between two runs: make the switch, save it, reload
function T.Next()
  local test = ns.db.test
  if not test or state ~= "ready" or InCombat() then return false end
  if test.phase == "find" then return FindNext(test) end
  local on = test.phase == "off"
  Switch(test, on)
  if not on then
    -- ask the game if it took before reloading for nothing
    for _, name in ipairs(test.addons) do
      if P.Enabled(name, test.id) then
        Failed(test, name, true)
        return false
      end
    end
  end
  test.phase, test.waiting = on and "back" or "off", true
  state = "stuck" -- only ever shown if the game doesn't reload
  Reload()
  return true
end

local function Conclude(test)
  local r = T.Verdict(test.runs.first, test.runs.off, test.runs.back, T.Limit(), test.cpu)
  r.target, r.label, r.zone, r.when = test.target, test.label, test.zone, test.when
  r.stopped, r.missing, r.total = test.stopped, test.missing, test.total
  ns.db.test = nil
  Listen(false)
  local list = ns.db.results or {}
  ns.db.results = list
  insert(list, 1, r)
  list[KEEP + 1] = nil
  T.result = r
  if not WindowShown() then ns.Print("FPS test: " .. T.Headline(r) .. " " .. T.Detail(r)) end
end

function Finish()
  runner:SetScript("OnUpdate", nil)
  P.WatchFrames(nil)
  local test = ns.db.test
  test.runs[test.phase] = frames / total
  test.cpu = test.cpu or {}
  local least, most = PartRange()
  test.cpu[test.phase] = cpuN >= ASKS and { ms = cpuSum / cpuN, update = updSum / cpuN, n = cpuN,
    lo = cpuLo, hi = cpuHi, least = least, most = most } or nil
  if lo then
    test.spread = test.spread or {}
    test.spread[test.phase] = { lo, hi }
  end
  if test.phase == "back" then
    Conclude(test)
  else
    if test.phase == "find" then Judge(test) end
    state = "ready"
    if not WindowShown() then ns.Print("FPS test: that run is done. /perf to go on.") end
  end
  Refresh()
end

-- you logged out or quit halfway. nothing stays switched off
local function Interrupted(test, me)
  ns.db.test = nil
  if test.phase ~= "off" and test.phase ~= "find" and test.phase ~= "done" then return end
  Switch(test, true)
  if me and test.id ~= me then
    ns.Print(format("the FPS test on %s didn't finish. %s switched back on there.", test.who, Is(test, true)))
  else
    ns.Print(format("the FPS test didn't finish. %s switched back on, /reload to load %s.", Is(test, true),
      It(test)))
  end
end

function T.EnteredWorld(isLogin, isReload)
  local test = ns.db and ns.db.test
  if not test then return end
  if not test.id then
    -- left by the first 2.1 build, which never got an addon switched off. nothing to put back
    ns.db.test = nil
    return
  end
  local me = Me()
  if isLogin or (me and test.id ~= me) then return Interrupted(test, me) end
  Listen(true)
  if test.waiting and not isReload then
    state = "stuck" -- a loading screen, not the reload it's waiting for
  elseif test.phase == "done" then
    return Ended(test)
  elseif test.runs[test.phase] then
    state = "ready" -- measured already, the button is still to be clicked
  else
    test.waiting = nil
    local now, gone = {}, {}
    for _, name in ipairs(P.Loaded()) do now[name] = true end
    for _, name in ipairs(test.before) do
      if not now[name] then gone[#gone + 1] = name end
    end
    if test.phase == "off" or test.phase == "find" then
      for _, name in ipairs(test.addons) do
        if now[name] then return Failed(test, name) end
      end
      test.stopped = gone
    elseif test.phase == "back" then
      test.missing = gone
    end
    Begin(SETTLE)
  end
  ns.Window.Open()
end

function T.Cancel()
  local test = ns.db.test
  T.result = nil
  if not test then return end
  ns.db.test = nil
  Listen(false)
  local unloaded
  if test.phase == "off" then
    Switch(test, true)
    unloaded = not test.waiting -- off for real, not just switched off with the reload still to come
  elseif test.phase == "back" then
    unloaded = test.waiting     -- switched back on, the reload that loads them didn't happen
  elseif test.phase == "find" or test.phase == "done" then
    Switch(test, true)
    -- in a search something is off for real from its first reload on
    unloaded = not test.waiting or test.find.step > 1 or test.phase == "done"
  elseif test.phase == "first" and test.halved then
    unloaded = test.waiting     -- the search's last half is switched back on and not loaded yet
  end
  if unloaded then
    Reload()
    -- after a search it's never just the one addon that's waiting for the reload
    local all = test.halved and test.phase ~= "off" and test.phase ~= "back"
    T.result = { kind = "cancelled", target = all and ALL or test.target, label = test.label }
  end
end

function T.Dismiss()
  T.result = nil
end

-- a result worth telling someone: a clear cost, or a clear nothing
local function Tellable(r)
  return r ~= nil and (r.kind == "costs"
    or (r.kind == "same" and (r.work ~= nil or not (r.cap or r.aim or r.vsync))))
end

local function OpenChat()
  return (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
end

-- the result as you'd say it yourself
function T.Sentence(r)
  local all = r.target == ALL
  local runs = format("(%.1f and %.1f with %s, %.1f without)", r.first, r.back, It(r), r.off)
  local w = r.kind == "same" and r.work
  if w and w.kind == "costs" then
    local who = all and "my addons take" or (r.label .. " takes")
    local how = format("(CPU time per frame %.2f and %.2f ms with %s, %.2f without, FPS stayed at %d)", w.first,
      w.back, It(r), w.off, floor(r.on + 0.5))
    if w.steady then return format("PerfWatch FPS test: %s %.2f ms a frame here %s.", who, w.diff, how) end
    return format("PerfWatch FPS test: %s %.2f to %.2f ms a frame here %s.", who, w.low, w.high, how)
  end
  if r.kind == "same" then
    return format("PerfWatch FPS test: no difference I can measure with or without %s here %s.",
      all and "my addons" or r.label, runs)
  end
  local who = all and "my addons cost" or (r.label .. " costs")
  if r.steady then return format("PerfWatch FPS test: %s me %.1f FPS here %s.", who, r.diff, runs) end
  return format("PerfWatch FPS test: %s me %.1f to %.1f FPS here %s.", who, r.low, r.high, runs)
end

-- puts the result in the chat box. you pick the channel and press enter, PerfWatch sends nothing itself
function T.Share()
  local open = OpenChat()
  if not open or not Tellable(T.result) then return false end
  open(T.Sentence(T.result))
  return true
end

-- what the window shows: for a plan, a test that's on, or the one that just ended

local function LimitWarning()
  local limit, fps = T.Limit(), GetFramerate() or 0
  -- where the game gives the CPU's time per frame, and that is well under the frame's length, a limit
  -- on fps hides nothing from the test. asked once, and nothing is said until the answer is in
  if P.ProbeFrames() then return nil end
  local s = P.Frames()
  if s and fps > 0 and s.cpu < 970 / fps then return nil end
  if limit.cap and fps >= limit.cap * 0.97 then
    return format("You're at your Max FPS setting (%d) right now. Here the test can't show a cost.", limit.cap)
  elseif limit.vsync and fps >= 58 then
    return format("Vertical sync is on. If %d FPS is your screen's refresh rate, the test can't show a cost here.",
      floor(fps + 0.5))
  end
end

local function Fill(v, head, detail)
  v.head, v.detail = head, detail
end

function T.View(plan)
  local test, r = ns.db.test, T.result
  local t = test or r or plan
  local all = t.target == ALL
  local v = { target = t.label, rows = {}, cancel = test ~= nil }

  local labels = all and { "Addons on", "Addons off", "Addons on again" }
    or { "With it", "Without it", "With it again" }
  local runs = test and test.runs or (r and { first = r.first, off = r.off, back = r.back }) or {}
  local at, f = test and test.phase, test and test.find
  -- a result that went by the CPU's time per frame shows that in its three rows
  local work = not test and r and r.work
  if work then runs = work end
  if f then
    -- a search: the two numbers of the test before it, and this run's, which lands on one of them or between
    labels[3], runs, at = "This half off", { first = f.on, off = f.off, back = f.fps }, "back"
  elseif r and (r.kind == "spread" or r.kind == "drift") then
    labels[3] = "That half off"
  end
  for i, phase in ipairs(PHASES) do
    local text = runs[phase] and format(work and "%.2f ms" or "%.1f FPS", runs[phase]) or ""
    if test and at == phase and not runs[phase] then
      text = state == "run" and format("measuring, %d s", ceil(left))
        or state == "wait" and format("starts in %d s", ceil(left)) or "waiting"
    end
    v.rows[i] = { label = labels[i], text = text, done = runs[phase] ~= nil, fps = runs[phase],
      without = phase == "off" }
  end

  -- what is, or was, switched off
  local stopped = (test and test.stopped) or (r and r.stopped)
  local missing = (test and test.missing) or (r and r.missing)
  if f then
    v.what = format("Run %d of the search. Off in it: %s.", f.step, f.half or Called(f, f.cut))
  elseif stopped then
    v.what = "Not loaded in the second run: " .. (all and (#stopped .. " addons") or Names(stopped)) .. "."
    if missing and #missing > 0 then
      v.what = v.what .. " Not loaded again in the third run: " .. Names(missing) .. "."
    end
  elseif t.addons and #t.addons > 0 then
    v.what = all and format("Switches off %d addons, for this character only. PerfWatch stays on.", #t.addons)
      or format("Switches off %s, for this character only.", Names(t.addons))
    if t.also and #t.also > 0 then
      v.what = v.what .. format(" %s need%s it and won't load either.", Names(t.also), #t.also == 1 and "s" or "")
    end
  end

  if test then
    if state == "ready" and f then
      local numbers = format("%.1f FPS with that half off. %.1f with all of them on, %.1f with all of them off.",
        f.fps, f.on, f.off)
      v.primary, v.enabled = "Switch on and reload", not InCombat()
      if f.said == "drift" then
        Fill(v, "Can't tell here.", numbers .. " Your FPS changed since that test, so the search stops. Next: "
          .. "everything is switched back on.")
      elseif f.said == "both" then
        Fill(v, "The cost didn't go with either half.", numbers .. " That's in between: either several addons "
          .. "share the cost, or your FPS isn't steady here. Next: everything is switched back on.")
      elseif #f.left == 1 then
        local one = Joined(f.names[1])
        Fill(v, format("It points at %s.", one), numbers .. format(" Next: everything is switched back on and "
          .. "%s is tested on its own.", one))
      else
        Fill(v, f.said == "off" and "The cost went with the half that was off."
          or "The cost stayed with the half that was on.",
          numbers .. " Next: half of that half is switched off.")
        v.primary = "Next half and reload"
      end
      if not v.enabled then v.warn = "Not while you're in combat." end
    elseif state == "ready" then
      local first = test.phase == "first"
      Fill(v, first and "First run done." or "Second run done.",
        format("Next: %s switched %s and the game reloads.", Is(test), first and "off" or "back on"))
      v.primary, v.enabled = first and "Switch off and reload" or "Switch on and reload", not InCombat()
      if not v.enabled then
        v.warn = "Not while you're in combat."
      elseif first then
        local text, fine = T.FirstRun(test)
        if fine then
          v.note = text
        elseif text then
          v.warn, v.note = text, "Cancel stops here. Nothing has been switched off yet."
        end
      end
    elseif state == "stuck" then
      Fill(v, "The game didn't reload.", "Type /reload to go on.")
    elseif state == "hold" then
      if why == "combat" then
        Fill(v, "In combat.", "This run starts again when the fight is over.")
      elseif why == "loading" then
        Fill(v, "Loading screen.", "This run starts again when you're back in the world.")
      else
        Fill(v, "You moved.", "This run starts again once you stand still.")
      end
    elseif state == "wait" and settling then
      Fill(v, "Letting the game settle.", "Stand still and leave the camera alone. Measuring starts on its own.")
    elseif state == "wait" then
      Fill(v, "Get ready.", "Stand still and leave the camera alone.")
    else
      Fill(v, "Measuring.", "Stand still and leave the camera alone.")
    end
  elseif r then
    Fill(v, T.Headline(r), T.Detail(r))
    if Tellable(r) and OpenChat() then v.primary, v.enabled = "Put it in chat", true end
    local reloads = T.CanFind()
    if reloads then
      v.second, v.secondEnabled = "Find which one", not InCombat()
      v.note = format("Find which one: half of them off at a time, about %d more reloads.", reloads)
    end
  elseif plan.blocked then
    Fill(v, "Can't test this.", plan.blocked)
  else
    Fill(v, format("What %s cost you in FPS?", all and "do your addons" or ("does " .. plan.label)),
      format("Your FPS is measured with %s on, off and on again, %d seconds each. The game reloads twice, all of "
        .. "it takes about two minutes. Stand still somewhere your FPS is low, leave the camera alone and keep "
        .. "the game window in front.",
        It(plan), RUN))
    v.note = "If you quit halfway, everything is switched back on the next time you log in."
    v.primary, v.enabled = "Start", not InCombat()
    v.warn = not v.enabled and "You're in combat. Start it after the fight." or LimitWarning()
  end
  return v
end
