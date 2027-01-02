local addon = LFGEnhanced
local Readable = addon.Filters.Readable
local inbox = addon.WhisperInbox
local Requests = {}
addon.Requests = Requests

local roleLabels = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }
local roleFlags = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }
local requestRolePriority = { "TANK", "HEALER", "DAMAGER" }

local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return Readable(value) end
end

local function Text(value)
    value = Readable(value, "string")
    return value and value:match("%S") and value or nil
end

function Requests.UsesLocation(template)
    template = Text(template)
    return template ~= nil and template:lower():find("%[%s*location%s*%]") ~= nil
end

function Requests.PlayerLocation(template)
    if not Requests.UsesLocation(template) then return end
    -- The native parent zone only; never a subzone, WHO query or proximity lookup.
    return Text(Call(GetRealZoneText))
end

local function Report(message)
    if UIErrorsFrame then UIErrorsFrame:AddMessage(message, 1, 0.35, 0.22) end
    return false, message
end

function Requests.ActivityName(id)
    id = Readable(id, "number")
    local info = id and C_LFGList and Readable(Call(C_LFGList.GetActivityInfoTable, id), "table")
    return info and (Text(info.fullName) or Text(info.shortName)) or nil
end

function Requests.ShowUnavailable()
    return Report("This listing is unavailable for join whispers.")
end

function Requests.GetState(listing, state)
    listing = Readable(listing, "table")
    if not listing or Readable(listing.isGroup, "boolean") ~= true
        or Readable(listing.hasSelf, "boolean") == true
        or Readable(listing.isDelisted, "boolean") == true or not Text(listing.name) then
        return nil
    end
    local grouped
    if state then grouped = Readable(state.grouped, "boolean")
    else grouped = Readable(Call(IsInGroup, LE_PARTY_CATEGORY_HOME), "boolean") end
    if grouped == true then return "grouped" end
    if grouped ~= false then return "unavailable" end
    return "available"
end

function Requests.UsesRole(template)
    template = Text(template)
    return template ~= nil and template:lower():find("%[%s*role%s*%]") ~= nil
end

function Requests.PlayerRole(requested, listing)
    requested = Text(requested)
    if requested and roleLabels[requested] then return roleLabels[requested] end
    local options = addon.Options
    local preferred = options and Text(Call(options.GetRequestMessageRole, options))
    preferred = roleFlags[preferred] and preferred or nil
    listing = Readable(listing, "table")
    local targeted = listing and type(addon.Filters.HasRoleOpening) == "function"
    local current, needed
    if preferred or targeted then
        current = C_LFGListRoles and Readable(Call(C_LFGListRoles.GetRoles), "table")
    end
    if targeted and current then
        local available, count, known = {}, 0, true
        for role, flag in pairs(roleFlags) do
            local selected = Readable(current[flag], "boolean")
            if selected == nil then known = false
            elseif selected then
                local opening = addon.Filters.HasRoleOpening(listing, role)
                if opening == nil then known = false
                else
                    available[role] = opening
                    if opening then count = count + 1 end
                end
            end
        end
        if known and count > 0 then
            if count == 1 then
                for role in pairs(roleFlags) do if available[role] then return roleLabels[role] end end
            end
            if preferred and available[preferred] then return roleLabels[preferred] end
            needed = available
        end
    end
    if not needed and preferred and current and Readable(current[roleFlags[preferred]], "boolean") == true then
        return roleLabels[preferred]
    end
    local assigned = Text(Call(UnitGroupRolesAssigned, "player"))
    if assigned and roleLabels[assigned] and (not needed or needed[assigned]) then return roleLabels[assigned] end
    if not preferred and not targeted then current = C_LFGListRoles and Readable(Call(C_LFGListRoles.GetRoles), "table") end
    for _, role in ipairs(requestRolePriority) do
        if needed then
            if needed[role] then return roleLabels[role] end
        elseif current and Readable(current[roleFlags[role]], "boolean") == true then
            return roleLabels[role]
        end
    end
    return roleLabels.DAMAGER
end

local function Activity(listing, activityID)
    activityID = Readable(activityID, "number")
    local ids = Readable(listing.activityIDs, "table")
    if not activityID and ids then activityID = Readable(ids[1], "number") end
    local names = Readable(listing.activities, "table")
    return Requests.ActivityName(activityID) or Text(listing.activity)
        or (names and Text(names[1])), activityID
end

function Requests.BuildMessage(listing, activityID, role)
    listing = Readable(listing, "table")
    if not listing then return nil, "This conversation is unavailable." end
    local options = addon.Options
    if not options or type(options.FormatInvite) ~= "function" then
        return nil, "Invite message settings are not available right now."
    end
    local ok, className, classToken = pcall(UnitClass, "player")
    className = ok and Text(className)
    local level = Readable(Call(UnitLevel, "player"), "number")
    if not className or not level or level < 1 then
        return nil, "Couldn't read your character details to send the whisper."
    end
    local group = Readable(listing.isGroup, "boolean") ~= true and Readable(listing.groupListing, "table")
    local activity, selectedActivityID = Activity(group or listing, activityID)
    if not activity and group then activity, selectedActivityID = Activity(listing, activityID) end
    local template = Text(Call(options.GetInviteTemplate, options))
    local context = {
        level = tostring(level), class = className, classToken = Text(classToken),
        role = (not template or Requests.UsesRole(template)) and Requests.PlayerRole(role, group or listing) or nil,
        activity = activity or "your group", activityID = selectedActivityID,
        location = Requests.PlayerLocation(template),
    }
    local formatted, text, formatError = pcall(options.FormatInvite, options, context, template)
    if not formatted or not Text(text) then
        return nil, Text(formatError) or "Couldn't prepare your invite whisper. Check the message in /lfgoptions."
    end
    return text
end

function Requests.Start(listing, activityID, role)
    if Requests.GetState(listing) ~= "available" then return Requests.ShowUnavailable() end
    if C_ChatInfo and Call(C_ChatInfo.InChatMessagingLockdown) == true then
        return Report("Whispers are restricted right now.")
    end
    if not inbox or not inbox:ContactTarget(Text(listing.name)) then return Requests.ShowUnavailable() end
    local text, formatError = Requests.BuildMessage(listing, activityID, role)
    if not text then return Report(formatError) end
    if type(Requests.onSendWhisper) ~= "function" then
        return Report("Whisper sending is not available right now.")
    end
    -- The request is itself a whisper. Only a separate message counts as another contact.
    local sent, accepted, sendError = pcall(Requests.onSendWhisper, listing, text, true)
    if not sent or accepted ~= true then
        return Report(Text(sendError) or "Couldn't send your invite whisper. Try again.")
    end
    return true
end

local RECRUIT_ROLES = { "TANK", "HEALER", "DAMAGER" }
local RECRUIT_WORDS = { TANK = "tank", HEALER = "heals", DAMAGER = "dps" }
local HOME = LE_PARTY_CATEGORY_HOME or 1

local function MemberCount(value)
    value = Readable(value, "number")
    return value and value >= 0 and value <= 40 and value % 1 == 0 and value or nil
end

local function UsesRecruitToken(template, token)
    template = Text(template)
    return template ~= nil and template:lower():find("%[%s*" .. token .. "%s*%]") ~= nil
end

function Requests.UsesGroupSize(template)
    return UsesRecruitToken(template, "groupsize")
end

local function GroupSize(size)
    return size and math.max(1, size) or nil
end

local function ReadGroupSize()
    return GroupSize(MemberCount(Call(GetNumGroupMembers, HOME)))
end

local function AssignedRole(unit, isPlayer)
    local assigned = Text(Call(UnitGroupRolesAssigned, unit))
    if RECRUIT_WORDS[assigned] then return assigned end
    if not isPlayer then return nil end
    local selected = Readable(Call(C_LFGListRoles and C_LFGListRoles.GetRoles), "table")
    local flags = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }
    local single
    for _, role in ipairs(RECRUIT_ROLES) do
        local enabled = selected and Readable(selected[flags[role]], "boolean")
        if enabled == nil then return nil end
        if enabled then
            if single then return nil end
            single = role
        end
    end
    return single
end

local function PartyCounts()
    local size = MemberCount(Call(GetNumGroupMembers, HOME))
    if not size then return nil end
    local raid = Readable(Call(IsInRaid, HOME), "boolean")
    if size > 5 and raid ~= true then return nil, size end
    local counts = { TANK = 0, HEALER = 0, DAMAGER = 0, unknown = 0 }
    local function Add(unit, isPlayer)
        local exists = isPlayer or Readable(Call(UnitExists, unit), "boolean") == true
        local role = exists and AssignedRole(unit, isPlayer)
        if role then counts[role] = counts[role] + 1
        else counts.unknown = counts.unknown + 1 end
    end
    if raid == true and size > 0 then
        -- The raid roster includes the player. Do not add "player" a second time.
        for index = 1, size do
            local unit = "raid" .. index
            Add(unit, Readable(Call(UnitIsUnit, unit, "player"), "boolean") == true)
        end
    else
        Add("player", true)
        for index = 1, math.max(0, size - 1) do Add("party" .. index, false) end
    end
    return counts, size
end

local function ActivityIDs(value)
    local ids = {}
    value = Readable(value, "table")
    for _, id in ipairs(value or {}) do
        id = Readable(id, "number")
        if id and id > 0 and id < 2147483647 and id % 1 == 0 then ids[#ids + 1] = id end
    end
    return ids
end

local function RecruitActivity(listing)
    local active = Readable(Call(C_LFGList and C_LFGList.GetActiveEntryInfo), "table")
    local wanted = ActivityIDs(active and active.activityIDs)
    local candidate = ActivityIDs(listing and listing.activityIDs)
    -- Several player activities need one clear activity from our own listing.
    if #candidate > 1 and #wanted ~= 1 then return nil, nil, true end
    -- A player listing one activity resolves our multi-activity invitation.
    if #wanted > 1 and #candidate == 1 then
        return Requests.ActivityName(candidate[1]), candidate[1]
    end
    -- Without our own listing, use the invited player's single activity.
    if #wanted == 0 then
        wanted = candidate
    end
    local fallbackID
    for _, id in ipairs(wanted) do
        local matches = #candidate == 0
        for _, candidateID in ipairs(candidate) do
            if candidateID == id then matches = true; break end
        end
        if matches then
            local name = Requests.ActivityName(id)
            if name then return name, id end
        elseif not fallbackID then
            fallbackID = id
        end
    end
    -- A different player activity must not suppress our group's own activity.
    if fallbackID then return Requests.ActivityName(fallbackID), fallbackID end
end

local function RecruitRole(listing, activityID, counts)
    local offered = Readable(listing and listing.roles, "table")
    local leader = Readable(listing and listing.leader, "table")
    offered = offered or leader and Readable(leader.roles, "table")
    local activity = activityID and Readable(Call(C_LFGList and C_LFGList.GetActivityInfoTable, activityID), "table")
    local capacities = activity and Readable(activity.useDungeonRoleExpectations, "boolean") == true
        and Readable(activity.maxNumPlayers, "number") == 5 and counts and counts.unknown == 0
        and { TANK = 1, HEALER = 1, DAMAGER = 3 }
    local roles = {}
    for _, role in ipairs(RECRUIT_ROLES) do
        if offered and Readable(offered[role], "boolean") == true
            and (not capacities or counts[role] < capacities[role]) then
            roles[#roles + 1] = RECRUIT_WORDS[role]
        end
    end
    -- An explicit invite can intentionally exceed the usual role slots.
    -- Keep its whisper meaningful using only roles the player actually offers.
    if #roles == 0 and capacities and offered then
        for _, role in ipairs(RECRUIT_ROLES) do
            if Readable(offered[role], "boolean") == true then
                roles[#roles + 1] = RECRUIT_WORDS[role]
            end
        end
    end
    return #roles > 0 and table.concat(roles, " or ") or nil
end

function Requests.BuildRecruitContext(listing, template)
    listing = Readable(listing, "table")
    local wantsSize = Requests.UsesGroupSize(template)
    local wantsRole = not wantsSize or UsesRecruitToken(template, "role")
    -- A size-only message needs no activity, role, location or target-member scan.
    if wantsSize and not wantsRole and not UsesRecruitToken(template, "activity") then
        return { groupsize = ReadGroupSize() }
    end
    local activity, id, omitActivity = RecruitActivity(listing)
    if not activity and not omitActivity then
        return wantsSize and { groupsize = ReadGroupSize() } or {}
    end
    local counts, size
    local counted = wantsRole and id ~= nil
    if counted then counts, size = PartyCounts() end
    local context = { activity = activity, activityID = id,
        role = wantsRole and RecruitRole(listing, id, counts) or nil }
    if wantsSize then
        if counted then context.groupsize = GroupSize(size)
        else context.groupsize = ReadGroupSize() end
    end
    return context, omitActivity
end

function Requests.BuildRecruitMessage(listing)
    listing = Readable(listing, "table")
    if not listing or Readable(listing.isPreview, "boolean") == true
        or Readable(listing.isGroup, "boolean") ~= false
        or Readable(listing.hasSelf, "boolean") == true or not Text(listing.name) then
        return nil, "This player is unavailable for a recruitment whisper."
    end
    local options = addon.Options
    if not options or type(options.FormatRecruit) ~= "function" then
        return nil, "Recruitment message settings are not available right now."
    end
    local template = Text(Call(options.GetRecruitTemplate, options))
    local context, omitActivity = Requests.BuildRecruitContext(listing, template)
    -- Size-only custom messages do not require a listing activity.
    if not context.activity and not omitActivity
        and not (Requests.UsesGroupSize(template) and not UsesRecruitToken(template, "activity")) then return nil, nil end
    local formatted, message, problem = pcall(options.FormatRecruit, options, context, template, omitActivity)
    if not formatted or not Text(message) then
        return nil, Text(problem) or "Couldn't prepare the recruitment whisper. Check its template in /lfgoptions."
    end
    return message
end

function Requests.SendRecruitWhisper(listing, message, problem)
    if not Text(message) then return Report(problem or "Couldn't prepare the recruitment whisper.") end
    if type(Requests.onSendWhisper) ~= "function" then return Report("Whisper sending is not available right now.") end
    local sent, accepted, sendError = pcall(Requests.onSendWhisper, listing, message)
    if not sent or accepted ~= true then
        return Report(Text(sendError) or "Couldn't send the recruitment whisper.")
    end
    return true
end
