
local addonName = ...
local addon = LFGEnhanced
local Readable = addon.Filters.Readable
local inbox = addon.WhisperInbox
local RosterWho = {}
addon.RosterWho = RosterWho

local WHO_EVENT = "WHO_LIST_UPDATE"
local COOLDOWN, TIMEOUT, CACHE_DURATION = 5, 8, 15 * 60
local locations = {}
local readyAt = 0
local pending, interception
local submitting, settingRoute, observedRoute
local worldSuspended = false
local listeners = {}

function RosterWho:AddListener(listener)
    if type(listener) == "function" then listeners[listener] = true end
end

function RosterWho:RemoveListener(listener)
    if type(listener) == "function" then listeners[listener] = nil end
end

local function Changed()
    if RosterWho.OnChanged then
        RosterWho:OnChanged()
    end
    for listener in pairs(listeners) do listener(RosterWho) end
end

local function NativeWhoVisible()
    return (LFGWhoListFrame and LFGWhoListFrame:IsVisible() == true)
        or (WhoFrame and WhoFrame:IsVisible() == true) or false
end

local function SetRoute(toUI)
    settingRoute = true
    local ok = pcall(C_FriendList.SetWhoToUi, toUI)
    settingRoute = false
    return ok
end

local function Restore(operation)
    if interception ~= operation then
        return
    end
    interception = nil
    if operation.routeChanged then
        SetRoute(NativeWhoVisible() or operation.previousRoute)
    end
    for _, frame in ipairs(operation.listeners) do
        pcall(frame.RegisterEvent, frame, WHO_EVENT)
    end
end

local function End(operation, waitForDispatch)
    if pending ~= operation then
        return
    end
    pending = nil
    if waitForDispatch then
        -- Keep Blizzard's listeners out of dispatch of our own result.
        C_Timer.After(0, function()
            if interception == operation then
                Restore(operation)
                Changed()
            end
        end)
    else
        Restore(operation)
        Changed()
    end
end

local function StartCooldown()
    readyAt = GetTime() + COOLDOWN
    local deadline = readyAt
    C_Timer.After(COOLDOWN, function()
        if readyAt == deadline then
            Changed()
        end
    end)
end

local function MuteListener(operation, frame)
    if not frame or not frame:IsEventRegistered(WHO_EVENT) then
        return true
    end
    operation.listeners[#operation.listeners + 1] = frame
    return pcall(frame.UnregisterEvent, frame, WHO_EVENT) and not frame:IsEventRegistered(WHO_EVENT)
end

local function InitialRoute()
    if C_FriendList.GetWhoToUi then
        local ok, route = pcall(C_FriendList.GetWhoToUi)
        if ok and Readable(route, "boolean") ~= nil then
            return route
        end
    end
    if observedRoute ~= nil then
        return observedRoute
    end
    return NativeWhoVisible()
end

local function AbortForNativeWho()
    if pending then
        End(pending, false)
    elseif interception then
        Restore(interception)
        Changed()
    end
end

function RosterWho:Get(name)
    return locations[inbox:ConversationID(name)]
end

-- Exact local throttle timing for the button animation; pending WHO replies
-- remain a separate availability gate in CanCheck and GetCheckCountdown.
function RosterWho:GetCheckCooldown()
    return math.max(0, readyAt - GetTime()), COOLDOWN
end

function RosterWho:GetCheckCountdown()
    local deadline = math.max(readyAt, pending and pending.timeoutAt or 0)
    local seconds = math.ceil(deadline - GetTime())
    return seconds > 0 and seconds or nil
end

function RosterWho:CanCheck()
    return not worldSuspended and not pending and not interception and GetTime() >= readyAt and not NativeWhoVisible()
        and not InCombatLockdown()
        and not (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown())
        and C_FriendList ~= nil and C_FriendList.SendWho ~= nil and C_FriendList.SetWhoToUi ~= nil
        and C_FriendList.GetNumWhoResults ~= nil and C_FriendList.GetWhoInfo ~= nil
        and C_NameUtil ~= nil and C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator ~= nil
        and Readable(WHO_TAG_EXACT, "string") ~= nil
end

local function LakeZones(areaName)
    local subzones = addon.SubzoneLocations
    if not subzones or type(subzones.GetZoneIDs) ~= "function" then return nil end
    local ids = subzones:GetZoneIDs(areaName)
    -- These are verified current UI map IDs as well as our private zone keys.
    if ids and #ids == 2 and ids[1] == 1416 and ids[2] == 1421 then return ids end
end

local function PreserveCoarseLocation(operation)
    local previous = operation.previousCache
    if not operation.zoneID or not previous or locations[operation.key] ~= previous then return end
    -- A failed restricted lookup says nothing about the other side of the lake.
    -- Keep the original object so its existing expiry cannot be extended.
    previous.zoneID = nil
    previous.attemptedAt = operation.checkedAt
    previous.zoneCheckAttempts = (operation.zoneCheckAttempts or 0) + 1
    previous.zoneCheckIndex = operation.zoneCheckIndex == 1 and 2 or 1
    previous.needsZoneCheck = previous.zoneCheckAttempts < 2
end

local function CacheResult(operation, areaName)
    if operation.zoneID and not areaName then
        PreserveCoarseLocation(operation)
    end
    local previous = operation.previousCache
    if not areaName and previous and previous.areaName and locations[operation.key] == previous then
        -- Retain the observation and its original expiry; a failed check does
        -- not make the old location current or extend how long we keep it.
        previous.lastKnown = true
        previous.attemptedAt = operation.checkedAt
        return
    end
    if operation.zoneID and not areaName and not operation.reportedAreaName then return end
    local result = { areaName = areaName, checkedAt = operation.checkedAt, attemptedAt = operation.checkedAt }
    if not areaName and operation.reportedAreaName then
        result.areaName = operation.reportedAreaName
        result.lastKnown = true
    end
    if LakeZones(areaName) then
        result.zoneID = operation.zoneID
        result.needsZoneCheck = operation.zoneID == nil
        result.zoneCheckIndex = operation.zoneCheckIndex or 1
        result.zoneCheckAttempts = 0
    end
    local key = operation.key
    locations[key] = result
    C_Timer.After(CACHE_DURATION, function()
        if locations[key] == result then
            locations[key] = nil
            Changed()
        end
    end)
end

function RosterWho:Check(name, reportedAreaName)
    local target = inbox:ContactTarget(name)
    local key = target and inbox:ConversationID(target)
    if not key or not self:CanCheck() then
        return false
    end
    local ok, exactName = pcall(C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator, target)
    exactName = ok and Readable(exactName, "string")
    if not exactName or exactName == "" then
        return false
    end

    local previous = locations[key]
    local lakeZones = previous and LakeZones(previous.areaName)
    local zoneCheckIndex
    if lakeZones then
        if previous.zoneID == lakeZones[1] then zoneCheckIndex = 1
        elseif previous.zoneID == lakeZones[2] then zoneCheckIndex = 2
        elseif previous.needsZoneCheck then zoneCheckIndex = previous.zoneCheckIndex or 1 end
    end
    local operation = { key = key, listeners = {}, previousRoute = InitialRoute(), checkedAt = GetTime(),
        previousCache = previous, zoneCheckIndex = zoneCheckIndex,
        zoneCheckAttempts = previous and previous.zoneCheckAttempts or 0,
        zoneID = zoneCheckIndex and lakeZones[zoneCheckIndex] or nil }
    reportedAreaName = Readable(reportedAreaName, "string")
    operation.reportedAreaName = reportedAreaName and reportedAreaName:find("%S") and reportedAreaName or nil
    pending, interception = operation, operation
    submitting = true
    local muted = MuteListener(operation, LFGWhoListFrame) and MuteListener(operation, FriendsFrame)
        and MuteListener(operation, WhoFrame)
    local sent = false
    if muted and not operation.blocked then
        operation.routeChanged = not operation.previousRoute
        if SetRoute(true) and not operation.blocked then
            StartCooldown()
            local origin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social
            if operation.zoneID then
                local filters = { classIDs = {}, raceIDs = {}, uiMapIDs = { operation.zoneID } }
                sent = pcall(C_FriendList.SendWho, WHO_TAG_EXACT .. exactName, origin, filters)
            else
                sent = pcall(C_FriendList.SendWho, WHO_TAG_EXACT .. exactName, origin)
            end
        end
    end
    submitting = false
    if not sent or operation.blocked then
        PreserveCoarseLocation(operation)
        End(operation, false)
        return false
    end
    if pending == operation then
        operation.timeoutAt = GetTime() + TIMEOUT
        C_Timer.After(TIMEOUT, function()
            if pending == operation then
                CacheResult(operation)
                End(operation, false)
            end
        end)
        Changed()
    end
    return true
end

local function ReadResult(operation)
    local ok, count, total = pcall(C_FriendList.GetNumWhoResults)
    count, total = ok and Readable(count, "number"), ok and Readable(total, "number")
    if count == 0 and (not total or total == 0) then
        return true
    end
    if count ~= 1 then
        return false
    end
    local success, info = pcall(C_FriendList.GetWhoInfo, 1)
    info = success and Readable(info, "table")
    if not info or inbox:ConversationID(Readable(info.fullName, "string")) ~= operation.key then
        return false
    end
    local areaName = Readable(info.area, "string")
    return true, areaName and areaName ~= "" and areaName or nil
end

local events = CreateFrame("Frame")
events:RegisterEvent(WHO_EVENT)
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:RegisterEvent("PLAYER_LEAVING_WORLD")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_, event, owner, action)
    if event == "PLAYER_LEAVING_WORLD" then
        -- Cleanup can notify the drawer synchronously; block queued lookups first.
        worldSuspended = true
        AbortForNativeWho()
    elseif event == "PLAYER_ENTERING_WORLD" then
        worldSuspended = false
        Changed()
    elseif event == WHO_EVENT and pending then
        local operation = pending
        local ours, areaName = ReadResult(operation)
        if ours then
            CacheResult(operation, areaName)
        elseif operation.zoneID then
            PreserveCoarseLocation(operation)
        end
        End(operation, true)
    elseif pending and Readable(owner, "string") == addonName then
        action = Readable(action, "string")
        if submitting then
            pending.blocked = true
        elseif action and (action:find("SendWho", 1, true) or action:find("SetWhoToUi", 1, true)) then
            PreserveCoarseLocation(pending)
            End(pending, false)
        end
    end
end)

if C_FriendList and C_FriendList.SendWho and C_FriendList.SetWhoToUi then
    hooksecurefunc(C_FriendList, "SendWho", function()
        if not submitting then
            StartCooldown()
            if interception then
                AbortForNativeWho()
            else
                Changed()
            end
        end
    end)
    hooksecurefunc(C_FriendList, "SetWhoToUi", function(toUI)
        observedRoute = Readable(toUI, "boolean")
        if interception and not settingRoute then
            interception.routeChanged = false
            AbortForNativeWho()
        end
    end)
end

