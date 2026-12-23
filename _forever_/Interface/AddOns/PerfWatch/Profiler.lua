-- Profiler: the only file that talks to C_AddOnProfiler, the addon list and the game's console

local _, ns = ...

local P = {}
ns.Profiler = P

local pcall, type, ipairs, wipe, insert = pcall, type, ipairs, wipe, table.insert

local api = C_AddOnProfiler
local metric = (Enum and Enum.AddOnProfilerMetric) or {}

-- the numbers are the documented enum values, in case the enum is missing
P.SESSION = metric.SessionAverageTime or 0
P.RECENT = metric.RecentAverageTime or 1 -- last 60 frames
P.PEAK = metric.PeakTime or 4
-- frames that took longer than this many ms
P.THRESHOLDS = { 1, 5, 10, 50, 100, 500, 1000 }
P.OVER = {
  [1] = metric.CountTimeOver1Ms or 5,
  [5] = metric.CountTimeOver5Ms or 6,
  [10] = metric.CountTimeOver10Ms or 7,
  [50] = metric.CountTimeOver50Ms or 8,
  [100] = metric.CountTimeOver100Ms or 9,
  [500] = metric.CountTimeOver500Ms or 10,
  [1000] = metric.CountTimeOver1000Ms or 11,
}

function P.Available()
  return api ~= nil and api.GetAddOnMetric ~= nil
end

-- the docs say it can't be switched off. if that ever changes every number would read 0
function P.Off()
  if not (api and api.IsEnabled) then return false end
  local ok, on = pcall(api.IsEnabled)
  return ok and on == false
end

function P.AddOn(name, m)
  if not (api and api.GetAddOnMetric) then return nil end
  local ok, v = pcall(api.GetAddOnMetric, name, m)
  if ok and type(v) == "number" then return v end
  return nil
end

-- all addons together
function P.Overall(m)
  if not (api and api.GetOverallMetric) then return nil end
  local ok, v = pcall(api.GetOverallMetric, m)
  if ok and type(v) == "number" then return v end
  return nil
end

-- the whole game, not just addons
function P.Application(m)
  if not (api and api.GetApplicationMetric) then return nil end
  local ok, v = pcall(api.GetApplicationMetric, m)
  if ok and type(v) == "number" then return v end
  return nil
end

-- the time the CPU worked on a frame, from the game's console command GxFrameStats. unlike the frame's
-- length it leaves out the waiting when something holds fps, and an addon's time is in it. the answer
-- comes as console messages a moment after asking. nothing listens unless a test asked for it

local listener, sink, lastFrame, seen, probed, pending

local function Ms(text)
  return tonumber((text:gsub(",", ".")))
end

local function OnConsole(_, _, message)
  if type(message) ~= "string" or (issecretvalue ~= nil and issecretvalue(message)) then return end
  message = message:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  local frame = message:match("Frame Time:%s*([%d%.,]+)%s*ms")
  if frame then lastFrame = Ms(frame) end
  local cpu, update, render = message:match(
    "CpuFrameTime:%s*([%d%.,]+)%s*ms%s*%(%s*Update:%s*([%d%.,]+)%s*ms%s*%+%s*Render:%s*([%d%.,]+)%s*ms")
  cpu = cpu and Ms(cpu)
  if not cpu or cpu <= 0 then return end
  seen = { cpu = cpu, update = Ms(update), render = Ms(render), frame = lastFrame }
  lastFrame = nil
  if sink then sink(seen) end
end

-- on: a function that gets every answer, nil to stop listening
function P.WatchFrames(on)
  sink = on
  if not listener then
    if not on then return end
    listener = CreateFrame("Frame")
    listener:SetScript("OnEvent", OnConsole)
  end
  pcall(on and listener.RegisterEvent or listener.UnregisterEvent, listener, "CONSOLE_MESSAGE")
end

-- false if this client has no way to ask
function P.AskFrames()
  if type(ConsoleExec) ~= "function" then return false end
  return (pcall(ConsoleExec, "GxFrameStats"))
end

-- the last answer the game gave, nil if it never did
function P.Frames()
  return seen
end

-- asks once per session whether the game answers at all. true while that answer is still awaited
function P.ProbeFrames()
  if probed or sink then return pending == true end
  probed, pending = true, true
  local function Done()
    if sink == Done then P.WatchFrames(nil) end
    pending = nil
  end
  P.WatchFrames(Done)
  if not P.AskFrames() or not (C_Timer and C_Timer.After) then
    Done()
  else
    C_Timer.After(2, Done)
  end
  return pending == true
end

local GetNumAddOns = (C_AddOns and C_AddOns.GetNumAddOns) or GetNumAddOns
local GetAddOnInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
local IsAddOnLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
local GetDependencies = (C_AddOns and C_AddOns.GetAddOnDependencies) or GetAddOnDependencies

-- names of the loaded addons. same table every call, don't keep it
local loaded = {}
function P.Loaded()
  wipe(loaded)
  for i = 1, GetNumAddOns and GetNumAddOns() or 0 do
    local name = GetAddOnInfo(i)
    if name and IsAddOnLoaded(i) then loaded[#loaded + 1] = name end
  end
  return loaded
end

local GetMetadata = C_AddOns and C_AddOns.GetAddOnMetadata

-- what its TOC gives as its version, "" when it gives none
function P.Version(name)
  if not GetMetadata then return "" end
  local ok, v = pcall(GetMetadata, name, "Version")
  return (ok and type(v) == "string") and v or ""
end

-- switching addons off and on, for the fps test. done the way the game's own addon list does it:
-- for one character, named by its GUID, and saved before the reload or the reload brings everything back

local EnableAddOn = C_AddOns and C_AddOns.EnableAddOn
local DisableAddOn = C_AddOns and C_AddOns.DisableAddOn
local GetEnableState = C_AddOns and C_AddOns.GetAddOnEnableState
local SaveAddOns = C_AddOns and C_AddOns.SaveAddOns

function P.CanSwitch()
  return EnableAddOn ~= nil and DisableAddOn ~= nil and GetEnableState ~= nil
end

function P.Enabled(name, character)
  local ok, state = pcall(GetEnableState, name, character)
  return ok and type(state) == "number" and state > 0
end

-- no character would mean every character. that is never wanted here
function P.Switch(name, character, on)
  if type(character) ~= "string" then return false end
  return (pcall(on and EnableAddOn or DisableAddOn, name, character))
end

function P.Save()
  if SaveAddOns then pcall(SaveAddOns) end
end

-- loaded addons outside the set that can't load without one that's in it
function P.Dependents(set)
  local out, inSet = {}, {}
  for _, name in ipairs(set) do inSet[name] = true end
  if not GetDependencies then return out end
  local list = P.Loaded()
  local found = true
  while found do
    found = false
    for _, name in ipairs(list) do
      if not inSet[name] then
        for _, dep in ipairs({ GetDependencies(name) }) do
          if inSet[dep] then
            inSet[name], found = true, true
            out[#out + 1] = name
            break
          end
        end
      end
    end
  end
  return out
end

-- does a new word start after the first len characters: EnhanceQoL|Bags yes, Auction|ator no
local function WordStartsAfter(name, len)
  return name:sub(len + 1, len + 1):match("[%u%d_%-%.]") ~= nil
end

-- "DBM" for DBM-Core, nil when there's no dash or underscore
local function Family(name)
  local token = name:match("^(.-)[-_]")
  return token and #token >= 3 and token or nil
end

-- which suite an addon belongs to, so its modules can be shown as one line.
-- EnhanceQoLBags goes under EnhanceQoL because that's loaded too and the name starts with it.
-- DBM-Party-X goes with DBM-Core under DBM: same family name and one needs the other.
local suites, suitesFor = {}, -1
function P.Suites(list)
  if suitesFor == #list then return suites end
  suitesFor = #list
  wipe(suites)
  local isLoaded, pulled = {}, {}
  for _, name in ipairs(list) do isLoaded[name] = true end
  for _, name in ipairs(list) do
    local root
    for _, other in ipairs(list) do
      local n = #other
      if n >= 4 and n < #name and name:sub(1, n) == other and WordStartsAfter(name, n) and (not root or n < #root) then
        root = other
      end
    end
    local family = not root and GetDependencies and Family(name)
    if family then
      for _, dep in ipairs({ GetDependencies(name) }) do
        if isLoaded[dep] and Family(dep) == family then
          root = family
          pulled[dep] = family
        end
      end
    end
    suites[name] = root or name
  end
  -- the addon the others need is part of the family too
  for dep, family in pairs(pulled) do
    if suites[dep] == dep then suites[dep] = family end
  end
  return suites
end

-- the addons in a list, in groups that can only be switched off together: a suite's modules, and addons
-- where one needs the other. each group is a list of names, in the order they came. the second list is
-- what to call each group: its suites
function P.Groups(names)
  local of = P.Suites(P.Loaded())
  local parent, first = {}, {}
  local function Root(name)
    while parent[name] ~= name do name = parent[name] end
    return name
  end
  for _, name in ipairs(names) do parent[name] = name end
  for _, name in ipairs(names) do
    local key = of[name] or name
    if first[key] then parent[Root(name)] = Root(first[key]) else first[key] = name end
    if GetDependencies then
      for _, dep in ipairs({ GetDependencies(name) }) do
        if parent[dep] then parent[Root(name)] = Root(dep) end
      end
    end
  end
  local groups, labels, at = {}, {}, {}
  for _, name in ipairs(names) do
    local i = at[Root(name)]
    if not i then
      i = #groups + 1
      at[Root(name)], groups[i], labels[i] = i, {}, {}
    end
    insert(groups[i], name)
    local key, known = of[name] or name, false
    for _, k in ipairs(labels[i]) do known = known or k == key end
    if not known then insert(labels[i], key) end
  end
  return groups, labels
end
