-- History: what each addon did per version, kept between sessions, so an update that made one heavier shows

local _, ns = ...
local P = ns.Profiler

local H = { looks = 0, size = {} }
ns.History = H

local format, ipairs, pairs, next, wipe = string.format, ipairs, pairs, next, wipe

local EVERY = 30   -- seconds of play between two looks at every addon
local ENOUGH = 60  -- looks before a version is compared with the one before: half an hour of play
local SHOWN = 10   -- looks before a version shows in the tooltip
local STALE = 60 * 24 * 3600 -- an addon not seen for this long is forgotten
H.EVERY, H.ENOUGH = EVERY, ENOUGH

-- ns.db.history[key] = { version, since, n, sum, over5, over50, last, told, prev = { version, n, sum, over5, over50 } }
--   key     an addon, or a suite's name with its modules added up
--   n, sum  looks, and the ms per frame of every look added up: sum / n is the average in play
--   over5   frames over 5 ms in play, over50: stutters. added when a session ends
local counted = {}            -- [key] = { over5, over50 } already added this session
local running = {}            -- [key] = the version that's running, read once a session
local sums, lead = {}, {}     -- scratch: per key, and the addon whose version stands for the key

local function Store()
  local t = ns.db.history
  if not t then
    t = {}
    ns.db.history = t
  end
  return t
end

-- every loaded addon's key, how many addons share it, and the addon that gives the key its version
local function Keys()
  local list = P.Loaded()
  local suites = P.Suites(list)
  wipe(lead)
  wipe(H.size)
  for _, name in ipairs(list) do
    local key = suites[name]
    H.size[key] = (H.size[key] or 0) + 1
    if name == key or not lead[key] then lead[key] = name end
  end
  return list, suites
end

-- the entry for a key. a new version starts counting from nothing and keeps the one before to compare with
local function Entry(key)
  local store = Store()
  local h, version = store[key], running[key]
  if not version then
    version = P.Version(lead[key])
    running[key] = version
  end
  if not h then
    h = { version = version, since = date("%d %b"), n = 0, sum = 0, over5 = 0, over50 = 0 }
    store[key] = h
  elseif h.version ~= version then
    -- a version that was hardly played is nothing to compare with, the one before it stays
    local prev = h.n >= SHOWN and { version = h.version, n = h.n, sum = h.sum, over5 = h.over5, over50 = h.over50 }
      or h.prev
    h.version, h.since, h.n, h.sum, h.over5, h.over50, h.told, h.prev = version, date("%d %b"), 0, 0, 0, 0, nil, prev
  end
  h.last = time()
  return h
end

local function Played(n)
  return ns.Session.Span(n * EVERY)
end

-- once per version, when there's half an hour of play on it and on the one before: say it if it got heavier
local function Compare(key, h)
  local p = h.prev
  if h.told or not p or p.n < ENOUGH then return end
  h.told = true
  if not ns.db.chat or (ns.db.quiet and ns.db.quiet[key]) then return end
  local now, was = h.sum / h.n, p.sum / p.n
  if now >= was * 1.5 and now - was >= 0.05 then
    ns.Print(format("%s %s takes %.2f ms per frame on average, in %s of play. %s took %.2f.", key, h.version, now,
      Played(h.n), p.version, was))
  elseif h.over50 >= 3 and h.over50 / h.n >= 2 * p.over50 / p.n then
    ns.Print(format("%s %s made the game stutter %d times in %s of play. %s did %d time%s in %s.", key, h.version,
      h.over50, Played(h.n), p.version, p.over50, p.over50 == 1 and "" or "s", Played(p.n)))
  end
end

-- slow frames in play since the last time this ran. reset: the counts are about to start from zero again
function H.Flush(reset)
  if not (ns.db and P.Available()) then return end
  -- on a loading screen the counts still hold what the loading screen did. leave them
  if not ns.Session.Loading() then
    local list, suites = Keys()
    wipe(sums)
    for _, name in ipairs(list) do
      local key = suites[name]
      local s = sums[key]
      if not s then
        s = { 0, 0 }
        sums[key] = s
      end
      s[1], s[2] = s[1] + ns.Session.Counted(name, 5), s[2] + ns.Session.Counted(name, 50)
    end
    for key, s in pairs(sums) do
      local h, was = Entry(key), counted[key]
      h.over5 = h.over5 + s[1] - (was and was[1] or 0)
      h.over50 = h.over50 + s[2] - (was and was[2] or 0)
      counted[key] = s
    end
    wipe(sums)
  end
  if reset then wipe(counted) end
end

-- one look at every loaded addon. the session calls this every EVERY seconds of play
function H.Look()
  -- not during an fps test: its runs should all cost the same, and what's loaded then isn't how you play
  if ns.Test.Active() then return end
  H.looks = H.looks + 1
  local list, suites = Keys()
  wipe(sums)
  for _, name in ipairs(list) do
    local key = suites[name]
    sums[key] = (sums[key] or 0) + (P.AddOn(name, P.RECENT) or 0)
  end
  local due
  for key, ms in pairs(sums) do
    local h = Entry(key)
    h.n, h.sum = h.n + 1, h.sum + ms
    if h.n == ENOUGH and h.prev and not h.told then due = true end
  end
  wipe(sums)
  if not due then return end
  -- the stutter counts are only added up when a session ends. bring them up to date first
  H.Flush()
  for key, h in pairs(Store()) do
    if h.n == ENOUGH then Compare(key, h) end
  end
end

-- once a session: forget addons that haven't been loaded for two months
function H.Prune()
  local now = time()
  for key, h in pairs(Store()) do
    if not h.last or now - h.last > STALE then ns.db.history[key] = nil end
  end
end

local function Line(label, h)
  return label, format("%.2f ms avg, %d stutter%s, %s of play", h.sum / h.n, h.over50, h.over50 == 1 and "" or "s",
    Played(h.n))
end

-- for a row's tooltip: the version it's on, and the one before if there is one. each: left text, right text
function H.Lines(row)
  local h = ns.db.history and ns.db.history[row.name]
  if not h or h.n < SHOWN then return nil end
  -- a suite's history is all its modules together. don't show that for one of them on its own
  if not next(H.size) then Keys() end
  if #row.members ~= (H.size[row.name] or #row.members) then return nil end
  local lines = {}
  lines[1], lines[2] = Line(h.version ~= "" and format("%s, since %s", h.version, h.since) or "All sessions", h)
  local p = h.prev
  if p and p.n >= SHOWN then lines[3], lines[4] = Line(p.version .. " before", p) end
  return lines
end
