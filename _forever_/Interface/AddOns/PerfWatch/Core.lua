-- PerfWatch - which addon costs you fps or makes the game stutter. reads the game's own addon profiler
-- Core: saved settings, events, slash commands

local ADDON, ns = ...

ns.VERSION = "2.4"

local DEFAULTS = { sort = "recent", group = true, chat = true }
local SORT_KEYS = { name = true, recent = true, session = true, peak = true, over5 = true, over50 = true }

-- an invisible 1 pixel gap, the colour of the window
local GAP = "|TInterface\\Buttons\\WHITE8x8:1:1:0:0:8:8:0:8:0:8:17:17:19|t"

-- some fonts pull the digit after a decimal point back on top of the point, and 0.40 reads as 040.
-- a gap after the point stops that. for text on screen only, not for text you copy
function ns.Decimals(text)
  return (text:gsub("%.(%d)", "." .. GAP .. "%1"))
end

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffdbdee0PerfWatch|r: " .. ns.Decimals(msg))
end

local function LoadSettings()
  PerfWatchDB = PerfWatchDB or {}
  local db = PerfWatchDB
  for k, v in pairs(DEFAULTS) do
    if db[k] == nil then db[k] = v end
  end
  -- 1.x had a memory column, you could be sorted by it
  if not SORT_KEYS[db.sort] then db.sort = DEFAULTS.sort end
  db.mem = nil
  db.probe = nil -- left by a test build
  ns.db = db
  ns.Session.Restore(db) -- the stutter list is kept between sessions
end

SLASH_PERFWATCH1 = "/perf"
SLASH_PERFWATCH2 = "/perfwatch"
SlashCmdList.PERFWATCH = function(msg)
  if not ns.db then return end
  local cmd = (msg or ""):lower():match("^%s*(%S*)") or ""
  if cmd == "" or cmd == "show" then
    ns.Window.Toggle()
  elseif cmd == "report" then
    for _, line in ipairs(ns.Session:Report(true)) do ns.Print(line) end
  elseif cmd == "mark" or cmd == "reset" then
    ns.Session:Mark()
    ns.Window.Refresh()
    ns.Print("counting from now.")
  elseif cmd == "test" then
    if msg:lower():find("cancel", 1, true) then
      ns.Test.Cancel()
      ns.Window.Refresh()
    else
      ns.Window.ShowTest()
    end
  else
    ns.Print("/perf opens the window, /perf report prints a summary, /perf mark starts the counts again, "
      .. "/perf test measures what your addons cost in FPS.")
  end
end

-- the key binding, see Bindings.xml. this is its line in the game's key binding list
BINDING_NAME_PERFWATCH_TOGGLE = "Open or close the window"
function PerfWatch_Toggle()
  if ns.db then ns.Window.Toggle() end
end

-- addon compartment, hooked up in the TOC
function PerfWatch_OnAddonCompartmentClick()
  if ns.db then ns.Window.Toggle() end
end

function PerfWatch_OnAddonCompartmentEnter(_, button)
  if ns.db and button then ns.Window.Summary(button) end
end

function PerfWatch_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LEAVING_WORLD")
events:RegisterEvent("PLAYER_LOGOUT")
-- boss fights. a client without these events throws when asked for them, and then there's just no boss line
pcall(events.RegisterEvent, events, "ENCOUNTER_START")
pcall(events.RegisterEvent, events, "ENCOUNTER_END")
events:SetScript("OnEvent", function(self, event, arg1, arg2)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    LoadSettings()
    ns.History.Prune()
    -- the one thing that runs while the window is closed
    C_Timer.NewTicker(1, function() ns.Session:Poll() end)
  elseif event == "PLAYER_LOGIN" then
    if not ns.db.hinted then
      ns.Print("type /perf to see which addons cost you FPS.")
      ns.db.hinted = true
    end
    -- a number for bars like Titan Panel, only when one of them brought the library. the text is set by the
    -- poll from a number it reads anyway
    local broker = LibStub and LibStub("LibDataBroker-1.1", true)
    if broker then
      ns.feed = broker:NewDataObject("PerfWatch", {
        type = "data source", label = "Addons", text = "", icon = "Interface\\AddOns\\PerfWatch\\Icon.tga",
        OnClick = function() ns.Window.Toggle() end,
        OnTooltipShow = function(tip) ns.Window.SummaryLines(tip) end,
      })
    end
  elseif event == "PLAYER_LOGOUT" then
    -- also a /reload: the session's slow frames go in the history before the game forgets them
    ns.History.Flush()
  elseif event == "ENCOUNTER_START" then
    ns.Session.FightStart(arg2) -- arg1 is its number, arg2 its name
  elseif event == "ENCOUNTER_END" then
    ns.Session:FightEnd()
  elseif event == "PLAYER_LEAVING_WORLD" then
    ns.Session:LeftWorld()
  elseif event == "PLAYER_ENTERING_WORLD" then
    ns.Session:EnteredWorld()
    -- arg1: logging in, arg2: a /reload
    ns.Test.EnteredWorld(arg1, arg2)
  end
end)
