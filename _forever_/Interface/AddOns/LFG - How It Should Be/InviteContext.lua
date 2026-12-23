local addon = LFGEnhanced
local InviteContext = {}
addon.InviteContext = InviteContext

local MAX_MEMBERS = 40
local ROLES = { "TANK", "HEALER", "DAMAGER" }

-- All information here comes from the existing Browse cache. Reading invite
-- context must never start a search, a /who request, or a whisper conversation.
local function Readable(value, expectedType)
    if type(canaccessvalue) == "function" then
        local ok, accessible = pcall(canaccessvalue, value)
        if not ok or accessible ~= true then return nil end
    end
    if expectedType and type(value) ~= expectedType then return nil end
    return value
end

local function Call(func, ...)
    if type(func) ~= "function" then return nil end
    local ok, first, second = pcall(func, ...)
    if ok then return first, second end
end

local function Integer(value, minimum, maximum)
    value = Readable(value, "number")
    if value and value >= minimum and value <= maximum and value % 1 == 0 then return value end
end

local function Text(value)
    value = Readable(value, "string")
    if value and value:find("%S") and not value:find("[|%c]") then return value end
end

local function NameID(name)
    name = Text(name)
    local inbox = addon.WhisperInbox
    if not name or not inbox or type(inbox.ConversationID) ~= "function" then return nil end
    return Text(Call(inbox.ConversationID, inbox, name))
end

local function ReadHeader(resultID)
    local info = Readable(Call(C_LFGList.GetSearchResultInfo, resultID), "table")
    if not info or Readable(info.isDelisted, "boolean") ~= false
        or Integer(info.searchResultID, 1, math.huge) ~= resultID then return nil end
    local partyGUID = Text(info.partyGUID)
    local numMembers = Integer(info.numMembers, 1, MAX_MEMBERS)
    if not partyGUID or not numMembers then return nil end
    return info, partyGUID, numMembers
end

local function ReadMember(info)
    info = Readable(info, "table")
    if not info then return nil end
    local assigned = Readable(info.assignedRole, "string")
    local roles = {}
    for _, role in ipairs(ROLES) do
        if assigned == role then roles[role] = true end
    end
    return {
        name = Text(info.name),
        class = Text(info.classFilename),
        className = Text(info.className),
        level = Integer(info.level, 1, 1000),
        areaName = Text(info.areaName),
        isLeader = Readable(info.isLeader, "boolean"),
        roles = roles,
    }
end

local function ReadListing(resultID, inviterID)
    local info, partyGUID, numMembers = ReadHeader(resultID)
    if not info then return nil end
    local listing = {
        id = resultID,
        name = Text(info.leaderName),
        partyGUID = partyGUID,
        numMembers = numMembers,
        title = Text(info.name),
        comment = Text(info.comment),
        isGroup = numMembers > 1,
        isDelisted = false,
        activityIDs = {},
        members = {},
        roleCounts = {},
        openings = {},
    }
    local leaderID = NameID(listing.name)
    local matches = leaderID ~= nil and leaderID == inviterID
    for index = 1, numMembers do
        local member = ReadMember(Call(C_LFGList.GetSearchResultPlayerInfo, resultID, index))
        if member then
            listing.members[#listing.members + 1] = member
            local memberID = NameID(member.name)
            if memberID and memberID == inviterID then matches = true end
            if member.isLeader == true or (leaderID and memberID == leaderID) then listing.leader = member end
        end
    end
    if not listing.leader then
        local leader = ReadMember(Call(C_LFGList.GetSearchResultLeaderInfo, resultID))
        local fallbackID = leader and NameID(leader.name)
        -- The leader API can remain available while the indexed roster is
        -- incomplete. Never use it when it contradicts the header identity.
        if fallbackID and (not leaderID or fallbackID == leaderID) then
            listing.leader = leader
            if fallbackID == inviterID then matches = true end
        end
    end
    if not matches then return nil end

    -- Optional display metadata is only needed for an actual inviter match.
    listing.playstyleID = Integer(info.generalPlaystyle, 1, math.huge)
    if listing.playstyleID then
        listing.playstyle = Text(Call(GetGeneralPlaystyleString, listing.playstyleID))
        if not listing.playstyle then
            local styles = Readable(Call(addon.Filters and addon.Filters.GetPlaystyles), "table")
            for index = 1, styles and #styles or 0 do
                local style = Readable(styles[index], "table")
                if style and Readable(style.id, "number") == listing.playstyleID then
                    listing.playstyle = Text(style.label)
                    break
                end
            end
        end
    end
    local activities = Readable(info.activityIDs, "table")
    if activities then
        for index = 1, #activities do
            local activityID = Integer(activities[index], 1, math.huge)
            if activityID then listing.activityIDs[#listing.activityIDs + 1] = activityID end
        end
    end
    local counts = Readable(Call(C_LFGList.GetSearchResultMemberCounts, resultID), "table")
    if counts then
        for _, role in ipairs(ROLES) do
            listing.roleCounts[role] = Integer(counts[role], 0, MAX_MEMBERS)
            listing.openings[role] = Integer(counts[role .. "_REMAINING"], 0, MAX_MEMBERS)
        end
    end
    return listing, matches
end

local function FindInviterParty(resultID, inviterID)
    local info, partyGUID, numMembers = ReadHeader(resultID)
    if not info then return nil end
    local leaderID = NameID(info.leaderName)
    if leaderID and leaderID == inviterID then return partyGUID end
    local hasLeader = false
    for index = 1, numMembers do
        local member = Readable(Call(C_LFGList.GetSearchResultPlayerInfo, resultID, index), "table")
        if member then
            local memberID = NameID(member.name)
            if memberID and memberID == inviterID then return partyGUID end
            if Readable(member.isLeader, "boolean") == true or (leaderID and memberID == leaderID) then
                hasLeader = true
            end
        end
    end
    if not hasLeader then
        local leader = Readable(Call(C_LFGList.GetSearchResultLeaderInfo, resultID), "table")
        local fallbackID = leader and NameID(leader.name)
        if fallbackID and (not leaderID or fallbackID == leaderID) and fallbackID == inviterID then
            return partyGUID
        end
    end
end

local function CachedResultIDs()
    local ids, seen = {}, {}
    local function AddResults(reader)
        local _, results = Call(reader)
        results = Readable(results, "table")
        for index = 1, results and #results or 0 do
            local id = Integer(results[index], 1, math.huge)
            if id and not seen[id] then
                seen[id] = true
                ids[#ids + 1] = id
            end
        end
    end
    -- A valid inviter may be hidden by native Browse filters. Both APIs only
    -- read loaded results; neither issues a search or changes the user's filters.
    AddResults(C_LFGList.GetSearchResults)
    AddResults(C_LFGList.GetFilteredSearchResults)
    return ids
end

function InviteContext.Resolve(inviter)
    local inviterID = NameID(inviter)
    if not inviterID or type(C_LFGList) ~= "table" then return nil end
    if C_ChatInfo and type(C_ChatInfo.InChatMessagingLockdown) == "function" then
        if Readable(Call(C_ChatInfo.InChatMessagingLockdown), "boolean") ~= false then return nil end
    end
    local results = CachedResultIDs()

    local candidateID, candidateParty
    for _, resultID in ipairs(results) do
        local partyGUID = FindInviterParty(resultID, inviterID)
        if partyGUID then
            if candidateParty and candidateParty ~= partyGUID then return nil end
            candidateID, candidateParty = candidateID or resultID, candidateParty or partyGUID
        end
    end
    if not candidateID then return nil end

    -- Revalidate the matching identity and party while materializing its roster.
    local current, matches = ReadListing(candidateID, inviterID)
    if not current or not matches or current.partyGUID ~= candidateParty then return nil end
    return current
end

function InviteContext.GetActivityText(listing)
    listing = Readable(listing, "table")
    local activities = listing and Readable(listing.activityIDs, "table")
    if not activities or type(C_LFGList) ~= "table" then return nil end
    local names, seen = {}, {}
    for index = 1, #activities do
        local id = Integer(activities[index], 1, math.huge)
        if id and not seen[id] then
            seen[id] = true
            local info = Readable(Call(C_LFGList.GetActivityInfoTable, id), "table")
            local name = info and (Text(info.shortName) or Text(info.fullName))
            if name then names[#names + 1] = name end
        end
    end
    if #names > 0 then return table.concat(names, ", ") end
end
