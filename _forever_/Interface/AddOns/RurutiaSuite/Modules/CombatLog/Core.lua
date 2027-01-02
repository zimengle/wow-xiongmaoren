local _, ns = ...
if not ns.Build.HasModule("CombatLog") then return end

local API = ns.CombatLogAdapter
local defaults = {
    logParty = false, logMythic = false, logBoss = false,
    trRaid = true, trParty = false, trMythic = false, trBoss = true,
    prePull = true, notify = true,
}
local Definition = { defaultEnabled = true, defaults = { profile = defaults } }

local function MigrateModes(p, prefix, dest, raid, party)
    -- Sparse Forever profiles omit the default TR raid mode ("boss").
    if prefix == "tr" and raid == true then raid = "boss" end
    p[dest.."Raid"] = raid == true or raid == "full" or raid == "boss"
    p[dest.."Party"] = party == true or party == "full" or party == "boss"
    p[prefix.."Boss"] = raid ~= "full" and party ~= "full"
        and (raid == "boss" or party == "boss" or defaults[prefix.."Boss"])
    -- Preserve the one exception until the player sets a common mode.
    p[prefix.."BossScope"] = raid == "boss" and party == "full" and "Raid"
        or party == "boss" and raid == "full" and "Party" or nil
end

local function Selected(p, prefix)
    return p[prefix.."Raid"] or p[prefix.."Party"] or API.mythic and p[prefix.."Mythic"]
end

local function Normalize(p, prefix)
    local raid, party = p[prefix.."Raid"], p[prefix.."Party"]
    if type(raid) == "string" or type(party) == "string" then
        MigrateModes(p, prefix, prefix, raid, party)
    end
    if prefix == "log" and (p.resumeRaid or p.resumeParty) then
        if not p.logRaid and not p.logParty and p.lastRaid == nil then
            MigrateModes(p, prefix, "last", p.resumeRaid, p.resumeParty)
        end
        p.resumeRaid, p.resumeParty = nil, nil
    end
    -- Keep explicit booleans outside the sparse defaults. Only old profiles
    -- used the presence of a selected instance type as their master switch.
    local auto = prefix.."Auto"
    if p[auto] == nil then
        p[auto] = not not Selected(p, prefix)
        local saved = prefix == "log" and "last" or "trLast"
        for _, suffix in ipairs({"Raid", "Party", "Mythic"}) do
            local key = saved..suffix
            if not p[auto] and p[key] ~= nil then p[prefix..suffix] = p[key] end
            p[key] = nil
        end
    end
    -- 5.2.8 had no log settings. Seed the range only after reading legacy
    -- automation. Keep false explicit so a cleared raid stays cleared.
    if prefix == "log" and p.logRaid == nil then
        p.logRaid = not (p.logAuto or p.logParty or p.logMythic or p.logEmpty)
    end
end

function Definition:Initialize()
    self.log = { prefix = "log", title = "战斗日志", status = API.LogStatus, set = API.SetLog }
    self.tr = { prefix = "tr", title = "TR", status = API.TRStatus, set = API.SetTR }
    ns.CombatLogSettings:Register(self)
end

function Definition:GetTRStatus()
    return (API.TRStatus())
end

function Definition:GetExternalStatus()
    return API.ExternalStatus()
end

function Definition:RefreshSettings()
    if self.visiblePage then ns.CombatLogSettings:Refresh(self.visiblePage, self) end
end

function Definition:SetAdvanced(on)
    if not self:IsEnabled() then return end
    if API.SetAdvanced(on) then self.db.global.advancedInitialized = true end
    self:RefreshSettings()
end

local function OnCVar(self, _, name)
    if name and name:lower() == "advancedcombatlogging" then self:RefreshSettings() end
end

function Definition:SetVisiblePage(page)
    self.visiblePage = page
    if page and self:IsEnabled() then
        self:RegisterEvent("CVAR_UPDATE", OnCVar)
    else
        self:UnregisterEvent("CVAR_UPDATE")
    end
    self:RefreshSettings()
end

function Definition:IsAutoLogging(channel)
    local prefix = (channel or self.log).prefix
    if not self:IsEnabled() and self:GetState() ~= "enabling" then return false end
    local other = API.Controller(prefix)
    return self.db.profile[prefix.."Auto"] and not other, other
end

local function Mode(self, channel)
    if not self.zone or channel == self.tr and not self.trBound then return end
    local p, key = self.db.profile, channel.prefix
    if p[key.."Auto"] and p[key..self.zone] then
        return (p[key.."Boss"] or p[key.."BossScope"] == self.zone) and "boss" or "full"
    end
end

local function Print(text)
    print("|cffc4a2ff[RS]|r " .. text)
end

-- Ignore existing sessions. TR also has an identity we can check before stop.
local function Change(channel, start)
    if start and channel.manual or not start and not channel.owned then return end
    local status, target, current = channel.status()
    if start then
        if status ~= "idle" then return end
        channel.owned = nil
    elseif status ~= "recording" or channel.owned ~= (current or true) then
        channel.owned = nil
        return
    end
    channel.writing = true
    local ok, name = channel.set(start, target)
    channel.writing = nil
    local after, _, id = channel.status()
    if ok and start and after == "recording" and (not target or id == name) then
        channel.owned = id or true
        return channel.title .. " 开"
    elseif not start and after == "idle" then
        channel.owned = nil
        return channel.title .. " 关"
    end
    Print(channel.title .. " 切换失败")
end

local function SyncOne(self, channel, stop)
    local mode = not stop and not channel.wait and Mode(self, channel)
    local start = mode == "full" or mode == "boss" and (self.encounter or self.tail and channel.owned
        or channel == self.tr and self.preparing)
    -- A controller setting blocks new starts. Only a recorder write (or
    -- a changed TR identity) transfers a session already started by RS.
    if start and API.Controller(channel.prefix) then return end
    return Change(channel, not not start)
end

function Definition:Sync(stop)
    local a, b = SyncOne(self, self.log, stop), SyncOne(self, self.tr, stop)
    if self.db.profile.notify and (a or b) then Print(a and b and a .. " ｜ " .. b or a or b) end
    self:RefreshSettings()
    return a or b
end

local function Cancel(self, key)
    if self[key] then self:CancelSchedule(self[key]); self[key] = nil end
end

local function ClearPull(self, keepManual)
    Cancel(self, "pull")
    if self.preparing and not keepManual then self.tr.manual = nil end
    self.preparing, self.cancelPending = nil, nil
end

local function EndTail(self)
    self.tail = nil
    self:Sync()
end

local function BeginPrePull(self)
    self.pull = nil
    if self.encounter or Mode(self, self.tr) ~= "boss" or API.Controller("tr") then return end
    self.preparing = true
    self:Sync()
    self.pull = self:Schedule(10, self.CancelPull)
end

function Definition:CancelPull()
    ClearPull(self)
    self:Sync()
end

function Definition:OnCountdown(_, _, seconds)
    if not self.db.profile.prePull or self.encounter or Mode(self, self.tr) ~= "boss" then return end
    if issecretvalue and issecretvalue(seconds) or type(seconds) ~= "number" or seconds <= 0
        or API.Controller("tr") then
        if self.pull then self:CancelPull() end
        return
    end
    -- A duplicate countdown must not override a manual stop on this pull.
    ClearPull(self, not self.cancelPending and seconds <= 5)
    if seconds <= 5 then
        BeginPrePull(self)
    else
        self:Sync()
        self.pull = self:Schedule(seconds - 5, BeginPrePull)
    end
end

function Definition:OnCancelCountdown()
    if not self.pull then return end
    Cancel(self, "pull")
    -- Blizzard also cancels on pull. Let ENCOUNTER_START claim the pre-roll.
    if self.preparing then
        self.cancelPending = true
        self.pull = self:Schedule(1, self.CancelPull)
    end
end

function Definition:OnStart(_, id)
    if not self.zone then self:OnWorld() end
    if not self.zone then return end
    Cancel(self, "tail")
    ClearPull(self, true)
    if issecretvalue and issecretvalue(id) then id = nil end
    self.encounterID = id
    if id then self.boss = nil end
    self.encounter = true
    self:Sync()
end

function Definition:OnEnd(_, id, _, _, _, success)
    if not self.encounter then return end
    if issecretvalue and issecretvalue(id) then id = nil end
    if self.encounterID and id and self.encounterID ~= id then return end
    if issecretvalue and issecretvalue(success) then success = nil end
    self.encounter, self.encounterID, self.boss = false, nil, nil
    local logBoss, trBoss = Mode(self, self.log) == "boss", Mode(self, self.tr) == "boss"
    if logBoss then self.log.manual = nil end
    if trBoss then self.tr.manual = nil end
    if self.log.owned and logBoss or self.tr.owned and trBoss then
        self.tail = self:Schedule(success == 1 and 12 or 5, EndTail)
    end
end

function Definition:OnBossMessage(event, boss)
    if not self.zone or not boss or not boss.GetEncounterID or boss:GetEncounterID() then return end
    if event == "BigWigs_OnBossEngage" then
        if not self.encounter then self.boss = boss; self:OnStart() end
    elseif self.boss == boss then
        self.boss = nil
        self:OnEnd(nil, nil, nil, nil, nil, event == "BigWigs_OnBossWin" and 1 or 0)
    end
end

local function Apply(self, channel)
    local p, prefix = self.db.profile, channel.prefix
    if channel == self.tr and not Selected(p, prefix) and not p.trEmpty then p.trRaid = true end
    p[prefix.."Auto"] = true
    channel.manual = nil
    if channel == self.log and not self.db.global.advancedInitialized then self:SetAdvanced(true) end
    if not self:Sync() and p.notify then Print(channel.title .. " 自动记录 开") end
end

local function StillWanted(self, request)
    return request.allowEmpty or Selected(self.db.profile, request.channel.prefix)
end

local function FinishHandoff(self)
    self.log.wait, self.log.deadline = nil, nil
    self:Sync()
end

-- The deadline belongs to the outgoing controller, not to an RS profile.
-- Disable releases our timer, but cannot cancel that controller's callback.
local function WaitForHandoff(self, delay)
    local log = self.log
    local now = GetTime and GetTime() or 0
    if delay and delay > 0 then log.deadline = math.max(log.deadline or 0, now + delay) end
    if not log.deadline then return end
    if log.wait then self:CancelSchedule(log.wait); log.wait = nil end
    if log.deadline > now then
        log.wait = self:Schedule(log.deadline - now, FinishHandoff)
    else
        log.deadline = nil
    end
end

function Definition:CheckChoice()
    local request = self.request
    if not request or request.shown then return end
    if not StillWanted(self, request) then self:ClearChoice(); return end
    if InCombatLockdown and InCombatLockdown() then
        self:RegisterEvent("PLAYER_REGEN_ENABLED", self.CheckChoice)
        return
    end
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local channel = request.channel
    local other = API.Controller(channel.prefix)
    if not other then
        self.request = nil
        Apply(self, channel)
    elseif channel.status() == "idle" then
        request.other, request.shown = other, true
        if not ns.CombatLogSettings:Confirm(self, request) then
            self.request = nil
            Print("请先关闭 " .. other .. " 的自动记录")
        end
    end
end

function Definition:Choose(request, accept)
    if request ~= self.request or not self:IsEnabled() then return end
    self.request = nil
    if not StillWanted(self, request) then self:RefreshSettings(); return end
    local channel, p = request.channel, self.db.profile
    if accept then
        if InCombatLockdown and InCombatLockdown() or channel.status() ~= "idle"
            or request.other ~= API.Controller(channel.prefix) then
            request.shown, self.request = nil, request
            self:CheckChoice()
            return
        end
        local ok, delay = API.TakeOver(channel.prefix)
        if not ok then
            Print("切换失败，请先关闭 " .. request.other .. " 的自动记录")
            self:RefreshSettings()
            return
        end
        if delay and delay > 0 then
            WaitForHandoff(self, delay)
            if p.notify then Print("等待 " .. request.other .. " 结束自动记录，稍后接管") end
        end
        if channel == self.tr then p.trChoice = "RS" end
        Apply(self, channel)
    else
        p[channel.prefix.."Auto"] = false
        if channel == self.tr then p.trChoice = "BW_TR" end
        self:RefreshSettings()
    end
    self:CheckTR()
end

function Definition:CheckTR()
    local p = self.db.profile
    if self.trBound and p.trAuto and not p.trChoice and not self.request and Selected(p, "tr") and API.Controller("tr") then
        self.request = { channel = self.tr }
    end
    self:CheckChoice()
end

local function Activate(self, channel)
    local request = self.request
    if API.Controller(channel.prefix) or request and request.channel == channel then
        if request and request.channel ~= channel then
            Print("请先选择自动记录插件")
        else
            self.request = request or { channel = channel, allowEmpty = not Selected(self.db.profile, channel.prefix) }
            self:CheckChoice()
            if self.request and not self.request.shown then Print("战斗或录制结束后再选择自动记录插件") end
        end
        self:RefreshSettings()
        return false
    end
    Apply(self, channel)
    return true
end

function Definition:ToggleAutoLogging(channel, desired)
    channel = channel or self.log
    if not self:IsEnabled() then Print("请先启用战斗日志模块"); return false end
    local p = self.db.profile
    if self.request and self.request.channel == channel and not self.request.shown then
        self:ClearChoice()
        self:RefreshSettings()
        return false
    end
    if channel == self.tr and not self.trBound then self:RefreshSettings(); return false end
    local active = self:IsAutoLogging(channel)
    if desired == active then self:RefreshSettings(); return false end
    if not active then return Activate(self, channel) end
    p[channel.prefix.."Auto"] = false
    if channel == self.tr then ClearPull(self) end
    if not self:Sync() and p.notify then Print(channel.title .. " 自动记录 关") end
    return true
end

function Definition:SetOption(key, value)
    if not self:IsEnabled() then self:RefreshSettings(); return end
    local p = self.db.profile
    if key == "notify" then p.notify = value; return end
    local channel = key:sub(1, 3) == "log" and self.log or self.tr
    local modeKey = channel.prefix.."Boss"
    p[key] = value
    if key == modeKey then
        p[modeKey.."Scope"] = nil
    elseif key ~= "prePull" then
        -- An explicitly emptied range stays empty across pause and resume.
        local empty = not Selected(p, channel.prefix)
        p[channel.prefix.."Empty"] = empty or nil
        if empty and self.request and self.request.channel == channel then self:ClearChoice() end
    end
    if not p[channel.prefix.."Auto"] then self:RefreshSettings(); return end
    if channel == self.tr and (not p.prePull or Mode(self, channel) ~= "boss") then ClearPull(self) end
    self:Sync()
end

function Definition:ClearChoice()
    local request = self.request
    self.request = nil
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    if request and request.shown and StaticPopup_Hide then StaticPopup_Hide(request.dialog) end
end

function Definition:ResetDefaults()
    if not self:IsEnabled() then return end
    self:ClearChoice()
    self.db:ResetProfile()
    Normalize(self.db.profile, "log")
    Normalize(self.db.profile, "tr")
    ClearPull(self)
    self:SetAdvanced(true)
    if self:IsEnabled() then self:CheckTR(); self:Sync() end
end

local function ExternalChange(self, channel, stopped)
    if channel.writing then return end
    channel.owned = nil
    local mode = stopped and Mode(self, channel)
    local active = mode == "full" or mode == "boss" and (self.encounter or channel == self.tr and self.preparing)
    channel.manual = active and not API.Controller(channel.prefix) or nil
    self:RefreshSettings()
    if self.request and stopped and self.request.channel == channel then
        self:RequestRefresh("choice", self.CheckChoice)
    end
end

local function OnLogChange(self, value)
    if issecretvalue and issecretvalue(value) then return end
    if value ~= nil then ExternalChange(self, self.log, not value) end
end

local function OnTRStart(self) ExternalChange(self, self.tr, false) end
local function OnTRStop(self) ExternalChange(self, self.tr, true) end

function Definition:BindTR()
    local state, tr = API.TRStatus()
    if tr and not self.trBound then
        self:HookSecureFunction(tr, "StartLog", OnTRStart)
        self:HookSecureFunction(tr, "StopLog", OnTRStop)
        self.trBound = true
        if not pcall(self.RegisterEvent, self, "START_PLAYER_COUNTDOWN", self.OnCountdown)
            or not pcall(self.RegisterEvent, self, "CANCEL_PLAYER_COUNTDOWN", self.OnCancelCountdown) then
            self:UnregisterEvent("START_PLAYER_COUNTDOWN")
            self:UnregisterEvent("CANCEL_PLAYER_COUNTDOWN")
        end
    elseif state == "unloaded" then
        self:RegisterEvent("ADDON_LOADED", self.OnAddonLoaded)
    end
end

function Definition:OnAddonLoaded(_, name)
    if name ~= "Transcriptor" then return end
    self:UnregisterEvent("ADDON_LOADED")
    self:BindTR()
    if self.world then self:CheckTR(); self:Sync() end
end

function Definition:OnWorld(event)
    self.world = true
    local zone, id = API.Instance()
    API.BindBossMessages(self, zone ~= nil)
    if event == "CHALLENGE_MODE_START" and zone == "Party" then zone = "Mythic" end
    if event == "CHALLENGE_MODE_RESET" and zone == "Mythic" then zone = "Party" end
    if self.zone ~= zone or self.instanceID ~= id then
        Cancel(self, "tail")
        ClearPull(self)
        self:Sync(true)
        self.zone, self.instanceID, self.boss, self.encounterID = zone, id, nil, nil
        self.log.manual, self.tr.manual = nil, nil
        self.encounter = zone and API.InEncounter() or false
    end
    self:CheckTR()
    self:Sync()
end

function Definition:Enable()
    Normalize(self.db.profile, "log")
    Normalize(self.db.profile, "tr")
    WaitForHandoff(self)
    self:RegisterEvent("PLAYER_ENTERING_WORLD", self.OnWorld)
    self:RegisterEvent("ENCOUNTER_START", self.OnStart)
    self:RegisterEvent("ENCOUNTER_END", self.OnEnd)
    if API.mythic then
        self:RegisterEvent("CHALLENGE_MODE_START", self.OnWorld)
        self:RegisterEvent("CHALLENGE_MODE_RESET", self.OnWorld)
    end
    if LoggingCombat then self:HookSecureFunction("LoggingCombat", OnLogChange) end
    self:BindTR()
    if self.visiblePage then self:RegisterEvent("CVAR_UPDATE", OnCVar) end
    if ns.Bootstrap.initialized then self:OnWorld() end
end

function Definition:Disable()
    self:ClearChoice()
    self.world, self.log.wait = nil, nil
    Cancel(self, "tail")
    ClearPull(self)
    API.BindBossMessages(self, false)
    self:Sync(true)
    self.zone, self.instanceID, self.encounter, self.trBound = nil, nil, nil, nil
    self.boss, self.encounterID = nil, nil
end

ns.CombatLog = ns.RegisterModule("CombatLog", Definition)
