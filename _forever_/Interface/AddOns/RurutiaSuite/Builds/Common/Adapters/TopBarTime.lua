local _, ns = ...

-- Shared modern clock details; active client supplies its native menu actions.
if not (ns.Build and ns.Build.GetCapability and ns.Build.GetCapability("topBarTimeDetails", false)) then return end
local Adapter = ns.TopBarAdapter
if not Adapter then return end

local WEEKDAYS = { "日", "一", "二", "三", "四", "五", "六" }
local MONTHS = { "一月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "十一月", "十二月" }


local function Join(parts)
    return table.concat(parts, " · ")
end

local function SafeFinite(adapter, value)
    if adapter:IsSecretValue(value) then return nil end
    value = tonumber(value)
    if not value or value ~= value or value == math.huge or value == -math.huge then return nil end
    return value
end

local function SafeText(adapter, value)
    if adapter:IsSecretValue(value) or type(value) ~= "string" or value == "" then return nil end
    return value
end

local function FormatClock(adapter, hour, minute)
    hour, minute = SafeFinite(adapter, hour), SafeFinite(adapter, minute)
    if not hour or not minute then return "--:--" end
    if type(_G.GetCVarBool) ~= "function" or _G.GetCVarBool("timeMgrUseMilitaryTime") then
        return string.format("%02d:%02d", hour, minute)
    end
    local suffix = hour < 12 and "AM" or "PM"
    hour = hour % 12
    if hour == 0 then hour = 12 end
    return string.format("%d:%02d %s", hour, minute, suffix)
end

if not Adapter.IsSecretValue then
    function Adapter:IsSecretValue(value)
        local callback = _G.issecretvalue
        if type(callback) ~= "function" then return false end
        local ok, secret = pcall(callback, value)
        return not ok or secret == true
    end
end
if not Adapter.GetTime then
    function Adapter:GetTime()
        if type(_G.GetTime) ~= "function" then return 0 end
        local ok, value = pcall(_G.GetTime)
        return ok and SafeFinite(self, value) or 0
    end
end

function Adapter:IsTimeTooltipReadBlocked()
    if ns.Build.GetCapability("topBarTimeRestrictCombat", false) and self:IsInCombat() then return true end
    local challenge = _G.C_ChallengeMode
    if challenge and type(challenge.IsChallengeModeActive) == "function" then
        local ok, active = pcall(challenge.IsChallengeModeActive)
        if not ok or self:IsSecretValue(active) or active == true then return true end
    end
    if not self:IsInCombat() or type(_G.IsInInstance) ~= "function" then return false end
    local ok, _, instanceType = pcall(_G.IsInInstance)
    if not ok or self:IsSecretValue(instanceType) then return true end
    return instanceType == "raid" or instanceType == "pvp" or instanceType == "arena"
end
function Adapter:RequestTimeTooltipInfo()
    if self:IsTimeTooltipReadBlocked() or type(_G.RequestRaidInfo) ~= "function" then return false end
    return pcall(_G.RequestRaidInfo)
end
function Adapter:FormatReset(seconds)
    seconds = SafeFinite(self, seconds)
    if not seconds or seconds <= 0 then return "" end
    if type(_G.SecondsToTime) == "function" then
        local ok, text = pcall(_G.SecondsToTime, seconds, true, nil, 3)
        if ok and type(text) == "string" then return text end
    end
    return string.format("%d小时", math.floor(seconds / 3600))
end
function Adapter:GetCalendarDateText()
    local api = _G.C_DateAndTime
    local current
    if api and type(api.GetCurrentCalendarTime) == "function" then
        local ok, value = pcall(api.GetCurrentCalendarTime)
        if ok and not self:IsSecretValue(value) and type(value) == "table" then current = value end
    end
    if current then
        local year = SafeFinite(self, current.year)
        local month = SafeFinite(self, current.month)
        local day = SafeFinite(self, current.monthDay)
        local weekday = SafeFinite(self, current.weekday)
        local localizedWeekdays = _G.CALENDAR_WEEKDAY_NAMES
        local localizedMonths = _G.CALENDAR_FULLDATE_MONTH_NAMES
        local fullDate = SafeText(self, _G.FULLDATE)
        if year and month and day and weekday and fullDate
            and type(localizedWeekdays) == "table" and type(localizedMonths) == "table"
            and SafeText(self, localizedWeekdays[weekday]) and SafeText(self, localizedMonths[month]) then
            local ok, text = pcall(string.format, fullDate, localizedWeekdays[weekday],
                localizedMonths[month], day, year)
            if ok and type(text) == "string" then return text end
        end
        if year and month and day and weekday and MONTHS[month] and WEEKDAYS[weekday] then
            return string.format("%d年%s%d日 星期%s", year, MONTHS[month], day, WEEKDAYS[weekday])
        end
    end
    if type(_G.date) == "function" then
        local ok, text = pcall(_G.date, "%Y-%m-%d")
        if ok and type(text) == "string" then return text end
    end
    return ""
end
function Adapter:CollectTimeTooltipEntries()
    local entries = {}
    if self:IsTimeTooltipReadBlocked() then return entries, false end
    local readable = false
    if type(_G.GetNumSavedWorldBosses) == "function" and type(_G.GetSavedWorldBossInfo) == "function" then
        local ok, count = pcall(_G.GetNumSavedWorldBosses)
        count = ok and SafeFinite(self, count) or nil
        local index
        for index = 1, count or 0 do
            local read, name, _, reset = pcall(_G.GetSavedWorldBossInfo, index)
            name = read and SafeText(self, name) or nil
            if name then entries[#entries + 1] = {
                order = 1, section = "世界首领", name = name, detail = self:FormatReset(reset),
            } end
        end
    end
    if type(_G.GetNumSavedInstances) == "function" and type(_G.GetSavedInstanceInfo) == "function" then
        local ok, count = pcall(_G.GetNumSavedInstances)
        count = ok and SafeFinite(self, count) or nil
        readable = count ~= nil
        local index
        for index = 1, count or 0 do
            local read, name, _, reset, difficultyID, locked, extended, _, isRaid, _, difficultyName, numEncounters, progress =
                pcall(_G.GetSavedInstanceInfo, index)
            name = read and SafeText(self, name) or nil
            if not name then readable = false end
            local safeLocked = not self:IsSecretValue(locked) and locked == true
            local safeExtended = not self:IsSecretValue(extended) and extended == true
            local safeRaid = not self:IsSecretValue(isRaid) and type(isRaid) == "boolean"
            local difficulty = SafeFinite(self, difficultyID)
            numEncounters = SafeFinite(self, numEncounters)
            progress = SafeFinite(self, progress)
            local isDungeon = safeRaid and not isRaid and (ns.Build.GetCapability("topBarTimeIncludeLockedDungeons", false)
                or difficulty == 23 or numEncounters and numEncounters > 0)
            if name and safeRaid and (safeLocked or safeExtended) and (isRaid or isDungeon) then
                local parts = {}
                local difficultyText = SafeText(self, difficultyName)
                if difficultyText then parts[#parts + 1] = difficultyText end
                if progress and numEncounters and numEncounters > 0 then
                    parts[#parts + 1] = string.format("%d/%d", progress, numEncounters)
                end
                local resetText = self:FormatReset(reset)
                if resetText ~= "" then parts[#parts + 1] = resetText end
                if safeExtended then parts[#parts + 1] = "已延长" end
                entries[#entries + 1] = {
                    order = isRaid and 3 or 2,
                    section = isRaid and "团队副本" or "地下城",
                    name = name,
                    detail = Join(parts),
                }
            end
        end
    end
    table.sort(entries, function(left, right)
        if left.order ~= right.order then return left.order < right.order end
        if left.name ~= right.name then return left.name < right.name end
        return left.detail < right.detail
    end)
    return entries, readable
end
function Adapter:GetTimeTooltipData()
    local localTime
    if type(_G.date) == "function" then
        local ok, value = pcall(_G.date, "*t")
        if ok and not self:IsSecretValue(value) and type(value) == "table" then localTime = value end
    end
    local realmHour, realmMinute
    if type(_G.GetGameTime) == "function" then
        local ok, hour, minute = pcall(_G.GetGameTime)
        if ok then realmHour, realmMinute = hour, minute end
    end
    local weeklyReset = ""
    local api = _G.C_DateAndTime
    if api and type(api.GetSecondsUntilWeeklyReset) == "function" then
        local ok, seconds = pcall(api.GetSecondsUntilWeeklyReset)
        if ok then weeklyReset = self:FormatReset(seconds) end
    end
    local entries, readable = self:CollectTimeTooltipEntries()
    return {
        dateText = self:GetCalendarDateText(),
        localTime = localTime and FormatClock(self, localTime.hour, localTime.min) or "--:--",
        realmTime = FormatClock(self, realmHour, realmMinute),
        blocked = self:IsTimeTooltipReadBlocked(),
        entries = entries,
        entriesAvailable = readable,
        showVaultAction = ns.Build.GetCapability("topBarTimeVault", false),
        weeklyReset = weeklyReset,
    }
end
