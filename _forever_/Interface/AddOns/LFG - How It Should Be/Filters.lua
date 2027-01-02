LFGEnhanced = LFGEnhanced or {}

local Filters = {}
LFGEnhanced.Filters = Filters

-- First-run guidance is enabled; Finish/Skip is remembered account-wide.
function LFGEnhanced.IsTutorialEnabled() return true end

local ROLES = {
    { key = "TANK", listingKey = "tank", fivePlayerLimit = 1, tenPlayerLimit = 2, twentyPlayerLimit = 2 },
    { key = "HEALER", listingKey = "healer", fivePlayerLimit = 1, tenPlayerLimit = 2, twentyPlayerLimit = 4 },
    { key = "DAMAGER", listingKey = "dps", fivePlayerLimit = 3, tenPlayerLimit = 6, twentyPlayerLimit = 14 },
}
local ROLES_BY_KEY = { TANK = ROLES[1], HEALER = ROLES[2], DAMAGER = ROLES[3] }

-- Forever can restrict group-finder data while chat messaging is locked down.
-- Check a value before comparing it, indexing it, or using it as a table key.
function Filters.Readable(value, expectedType)
    if canaccessvalue and not canaccessvalue(value) then
        return nil
    end
    if expectedType and type(value) ~= expectedType then
        return nil
    end
    return value
end

local Readable = Filters.Readable

function Filters.GetCompletedEncounters(resultID)
    resultID = Readable(resultID, "number")
    if not resultID or resultID <= 0 or resultID >= math.huge or resultID % 1 ~= 0 then return end
    local getEncounters = C_LFGList and C_LFGList.GetSearchResultEncounterInfo
    if type(getEncounters) ~= "function" then return end
    local success, encounters = pcall(getEncounters, resultID)
    if success then return Readable(encounters, "table") end
end

function Filters.HasDefeatedRaidBosses(listing, readProgress)
    if listing.isGroup ~= true or listing.isDelisted ~= false
        or listing._nativeCacheSafe ~= true or #listing.activityIDs ~= 1 then return false end
    -- A parsed listing is replaced when its native result changes. When showing
    -- an older snapshot, reuse its observation without querying a stale ID.
    if listing._hasDefeatedRaidBosses ~= nil or not readProgress then
        return listing._hasDefeatedRaidBosses == true
    end
    local encounters = Filters.GetCompletedEncounters(listing.id)
    if encounters then
        for _, name in ipairs(encounters) do
            name = Readable(name, "string")
            if name and name:find("%S") then
                listing._hasDefeatedRaidBosses = true
                return true
            end
        end
    end
    listing._hasDefeatedRaidBosses = false
    return false
end

-- Local to this UI session: never blacklist a character or save hidden names.
local hiddenListings = {}
local hiddenListingCounts = { [true] = 0, [false] = 0 }
local LISTING_AGE_TOLERANCE = 2

local function ListingAge(info)
    local age = Readable(info.age, "number")
    if age and age >= 0 and age < math.huge then return age end
end

function Filters.CanHideListing(entry)
    entry = Readable(entry, "table")
    if not entry then return false end
    local guid, id = Readable(entry.partyGUID, "string"), Readable(entry.id, "number")
    local age = ListingAge(entry)
    return guid ~= nil and guid:find("%S") ~= nil and id ~= nil and id > 0 and id < math.huge and id % 1 == 0
        and age ~= nil
        and Readable(entry.isGroup, "boolean") ~= nil and Readable(entry.isDelisted, "boolean") == false
        and Readable(entry.hasSelf, "boolean") == false
        and Readable(entry.isWhisper, "boolean") ~= true and Readable(entry.isPreview, "boolean") ~= true
end

function Filters.HideListing(entry, info)
    info = Readable(info, "table")
    if not Filters.CanHideListing(entry) or not info then return false end
    local members = Readable(info.numMembers, "number")
    local age = ListingAge(info)
    if Readable(info.partyGUID, "string") ~= entry.partyGUID or Readable(info.searchResultID, "number") ~= entry.id
        or Readable(info.isDelisted, "boolean") ~= false or Readable(info.hasSelf, "boolean") ~= false
        or not members or members ~= members or members < 1 or members >= math.huge or members % 1 ~= 0
        or (members > 1) ~= entry.isGroup or not age or age + LISTING_AGE_TOLERANCE < entry.age then return false end
    local previous = hiddenListings[entry.partyGUID]
    if not previous or previous.isGroup ~= entry.isGroup then
        if previous then hiddenListingCounts[previous.isGroup] = hiddenListingCounts[previous.isGroup] - 1 end
        hiddenListingCounts[entry.isGroup] = hiddenListingCounts[entry.isGroup] + 1
    end
    hiddenListings[entry.partyGUID] = { isGroup = entry.isGroup, age = age }
    return true
end

-- Call only for fresh native data, not cached rows or retained snapshots.
function Filters.ObserveHiddenListing(info)
    if not next(hiddenListings) then return end
    info = Readable(info, "table")
    if not info then return end
    local guid = Readable(info.partyGUID, "string")
    local hidden = guid and hiddenListings[guid]
    if not hidden then return end
    if Readable(info.isDelisted, "boolean") == true then
        hidden.ended = true -- Keep the old faded row hidden until a new active entry arrives.
        return
    end
    if Readable(info.isDelisted, "boolean") ~= false then return end
    local group = Readable(info.isGroup, "boolean")
    local members = Readable(info.numMembers, "number")
    if group == nil and members and members >= 1 and members < math.huge then group = members > 1 end
    local age = ListingAge(info)
    -- Fresh age can stay frozen; only a decrease suggests a missed repost.
    if hidden.ended or Readable(info.hasSelf, "boolean") == true or group ~= nil and group ~= hidden.isGroup
        or age and age + LISTING_AGE_TOLERANCE < hidden.age then
        hiddenListings[guid] = nil
        hiddenListingCounts[hidden.isGroup] = hiddenListingCounts[hidden.isGroup] - 1
        return true
    end
    if age and age > hidden.age then hidden.age = age end
end

function Filters.IsListingHidden(entry)
    if not next(hiddenListings) or not entry or entry.isWhisper or entry.hasSelf then return false end
    local guid = Readable(entry.partyGUID, "string")
    local hidden = guid and hiddenListings[guid]
    return hidden ~= nil and hidden.isGroup == entry.isGroup
end

function Filters.GetHiddenListingCount(isGroup)
    if isGroup ~= nil then return hiddenListingCounts[isGroup] or 0 end
    return hiddenListingCounts[true] + hiddenListingCounts[false]
end
function Filters.HasHiddenListings() return Filters.GetHiddenListingCount() > 0 end
function Filters.ClearHiddenListings() hiddenListings, hiddenListingCounts = {}, { [true] = 0, [false] = 0 } end

-- Native LFGEntryGeneralPlaystyle IDs; labels resolve when Group Finder loads.
local PLAYSTYLES = {
    { id = 1, label = "Learning" },
    { id = 2, label = "Relaxed" },
    { id = 3, label = "Serious" },
    { id = 4, label = "Expert" },
}
local nativePlaystyleLabels = {}

function Filters.GetPlaystyles()
    for _, style in ipairs(PLAYSTYLES) do
        if not nativePlaystyleLabels[style.id] then
            local name
            if type(GetGeneralPlaystyleString) == "function" then
                local ok, value = pcall(GetGeneralPlaystyleString, style.id)
                name = ok and Readable(value, "string") or nil
            end
            if not name or name == "" then
                name = Readable(_G["GROUP_FINDER_GENERAL_PLAYSTYLE" .. style.id], "string")
            end
            if name and name ~= "" then
                style.label = name
                nativePlaystyleLabels[style.id] = true
            end
        end
    end
    return PLAYSTYLES
end

function Filters.IsPlaystyleSelected(selection, id)
    id = Readable(id, "number")
    if not id or not PLAYSTYLES[id] then return false end
    selection = Readable(selection, "table")
    return not selection or Readable(selection[id], "boolean") == true
end

function Filters.NormalizePlaystyles(selection)
    selection = Readable(selection, "table")
    local normalized = {}
    for _, style in ipairs(PLAYSTYLES) do
        normalized[style.id] = not selection or Readable(selection[style.id], "boolean") == true
    end
    return normalized
end

function Filters.AllPlaystylesSelected(selection)
    selection = Readable(selection, "table")
    if not selection then return true end
    for _, style in ipairs(PLAYSTYLES) do
        if Readable(selection[style.id], "boolean") ~= true then return false end
    end
    return true
end

local function MatchesPlaystyle(listing, selection, allSelected)
    if allSelected == nil then allSelected = Filters.AllPlaystylesSelected(selection) end
    if allSelected then return true end
    local id = Readable(listing.playstyleID, "number")
    if id ~= nil then return Filters.IsPlaystyleSelected(selection, id) end
    local name = Readable(listing.playstyle, "string")
    if name then
        for _, style in ipairs(Filters.GetPlaystyles()) do
            if name == style.label then return Filters.IsPlaystyleSelected(selection, style.id) end
        end
    end
    return false
end

local function ReadListingNote(entry)
    local text = Readable(entry.listingComment, "string")
    if text and text:find("%S") then return text end
    if Readable(entry.isWhisper, "boolean") ~= true then
        text = Readable(entry.comment, "string")
        if text and text:find("%S") then return text end
    end
end

function Filters.GetListingNote(entry)
    entry = Readable(entry, "table")
    if not entry then return nil end
    if Readable(entry.isGroup, "boolean") ~= true then
        local group = Readable(entry.groupListing, "table")
        local text = group and ReadListingNote(group)
        if text then return text end
    end
    return ReadListingNote(entry)
end

local function ReadPlaystyle(info)
    local playstyle = Readable(info.generalPlaystyle, "number")
    if playstyle ~= nil and GetGeneralPlaystyleString then
        local name = Readable(GetGeneralPlaystyleString(playstyle), "string")
        if name and name ~= "" then
            return name
        end
    end
end

local function ReadMember(info, isGroup)
    info = Readable(info, "table")
    if not info then
        return nil
    end

    local roles = {}
    if isGroup == false then
        local advertisedRoles = Readable(info.lfgRoles, "table")
        if advertisedRoles then
            for _, role in ipairs(ROLES) do
                roles[role.key] = Readable(advertisedRoles[role.listingKey], "boolean")
            end
        end
    elseif isGroup then
        local assignedRole = Readable(info.assignedRole, "string")
        for _, role in ipairs(ROLES) do
            if assignedRole == role.key then
                roles[role.key] = true
                break
            end
        end
    end

    local areaName = Readable(info.areaName, "string")
    return {
        name = Readable(info.name, "string"),
        class = Readable(info.classFilename, "string"),
        className = Readable(info.className, "string"),
        level = Readable(info.level, "number"),
        areaName = areaName and areaName ~= "" and areaName or nil,
        isLeader = Readable(info.isLeader, "boolean"),
        roles = roles,
    }
end

function Filters.ReadListing(resultID, info)
    resultID = Readable(resultID, "number")
    if not resultID or not C_LFGList then
        return nil
    end
    info = Readable(info, "table") or Readable(C_LFGList.GetSearchResultInfo(resultID), "table")
    if not info then
        return nil
    end

    local listing = {
        id = resultID,
        name = Readable(info.leaderName, "string"),
        partyGUID = Readable(info.partyGUID, "string"),
        age = ListingAge(info),
        numMembers = Readable(info.numMembers, "number"),
        title = Readable(info.name, "string"),
        comment = Readable(info.comment, "string"),
        playstyle = ReadPlaystyle(info),
        playstyleID = Readable(info.generalPlaystyle, "number"),
        isDelisted = Readable(info.isDelisted, "boolean"),
        hasSelf = Readable(info.hasSelf, "boolean"),
        newPlayerFriendly = Readable(info.newPlayerFriendly, "boolean"),
        activityIDs = {},
        members = {},
        roleCounts = {},
        openings = {},
    }
    -- Internal reuse proof for Browse's parsed-result cache. Missing native
    -- identity metadata may still display, but must be retried on later events.
    listing._nativeCacheSafe = Readable(info.searchResultID, "number") == resultID
        and listing.name ~= nil and listing.name:find("%S") ~= nil

    local activities = Readable(info.activityIDs, "table")
    if not activities or #activities == 0 then listing._nativeCacheSafe = false end
    if activities then
        for _, activityID in ipairs(activities) do
            activityID = Readable(activityID, "number")
            if not activityID or activityID <= 0 or activityID >= math.huge or activityID % 1 ~= 0 then
                listing._nativeCacheSafe = false
            end
            if activityID then
                table.insert(listing.activityIDs, activityID)
            end
        end
    end

    if not listing.numMembers or listing.numMembers < 1 then
        return listing
    end

    listing.isGroup = listing.numMembers > 1
    for index = 1, listing.numMembers do
        local member = ReadMember(C_LFGList.GetSearchResultPlayerInfo(resultID, index), listing.isGroup)
        if not member or not member.name or not member.name:find("%S") then listing._nativeCacheSafe = false end
        if member then
            table.insert(listing.members, member)
            if member.isLeader or (listing.name and member.name == listing.name) then
                listing.leader = member
            end
        end
    end

    if listing.isGroup == false then
        listing.leader = listing.members[1]
    end
    if not listing.leader and C_LFGList.GetSearchResultLeaderInfo then
        listing.leader = ReadMember(C_LFGList.GetSearchResultLeaderInfo(resultID), listing.isGroup)
        if listing.leader then
            listing.fallbackLeader = listing.leader
            table.insert(listing.members, listing.leader)
        end
    end
    if not listing.leader or not listing.leader.name or not listing.leader.name:find("%S") then
        listing._nativeCacheSafe = false
    end

    listing.areaName = listing.leader and listing.leader.areaName
    if listing.isGroup == false and listing.leader then
        listing.roles = listing.leader.roles
        listing.class = listing.leader.class
        listing.level = listing.leader.level
    end

    if listing.isGroup and C_LFGList.GetSearchResultMemberCounts then
        local counts = Readable(C_LFGList.GetSearchResultMemberCounts(resultID), "table")
        if counts then
            for _, role in ipairs(ROLES) do
                local key = role.key
                local remaining = Readable(counts[key .. "_REMAINING"], "number")
                listing.roleCounts[key] = Readable(counts[key], "number")
                if remaining then
                    listing.openings[key] = math.max(0, remaining)
                end
            end
        end
    end

    return listing
end

local function AnySelected(selection)
    for _, selected in pairs(selection or {}) do
        if selected == true then
            return true
        end
    end
    return false
end

local function ParseLevel(value)
    local level = tonumber(value)
    if level and level >= 1 and level < math.huge then
        return math.floor(level)
    end
end

function Filters.NormalizeLevels(minLevel, maxLevel)
    local minimum = ParseLevel(minLevel)
    local maximum = ParseLevel(maxLevel)
    if minimum and maximum and minimum > maximum then
        return maximum, minimum
    end
    return minimum, maximum
end

local function OffersSelectedRole(roles, selectedRoles)
    for _, role in ipairs(ROLES) do
        local key = role.key
        if selectedRoles[key] == true and roles and roles[key] == true then
            return true
        end
    end
    return false
end

local function GroupHasRole(listing, key)
    if listing.roleCounts and (listing.roleCounts[key] or 0) > 0 then
        return true
    end
    for _, member in ipairs(listing.members or {}) do
        if member.roles and member.roles[key] == true then
            return true
        end
    end
    return false
end

local function GroupHasSelectedRoles(listing, selectedRoles)
    local matched = false
    for _, role in ipairs(ROLES) do
        local key = role.key
        if selectedRoles[key] == true then
            if not GroupHasRole(listing, key) then
                return false
            end
            matched = true
        end
    end
    return matched
end

local function GroupMatchesClasses(listing, selectedClasses)
    local present, names = {}, {}
    local indexedMembers, knownClasses = 0, 0
    for _, member in ipairs(listing.members or {}) do
        local class = member.class
        local knownClass = class and class ~= ""
        if knownClass then
            present[class] = true
        end
        -- The separate leader lookup may repeat a member from an indexed slot.
        if member ~= listing.fallbackLeader then
            indexedMembers = indexedMembers + 1
            local name = member.name
            local duplicate = name and name ~= "" and names[name]
            if knownClass and not duplicate then
                knownClasses = knownClasses + 1
            end
            if name and name ~= "" then
                names[name] = true
            end
        end
    end
    local complete = indexedMembers == listing.numMembers and indexedMembers == knownClasses
    for class, selected in pairs(selectedClasses) do
        if selected == true and not present[class] then
            return false
        end
        if selected == false and (not complete or present[class]) then
            return false
        end
    end
    return true
end

local function PlayerMatchesClasses(class, selectedClasses, hasIncludedClass)
    if class and class ~= "" then
        local selected = selectedClasses[class]
        if hasIncludedClass == nil then hasIncludedClass = AnySelected(selectedClasses) end
        return selected == true or (selected ~= false and not hasIncludedClass)
    end
    for _, selected in pairs(selectedClasses) do
        if type(selected) == "boolean" then
            return false
        end
    end
    return true
end

Filters.PlayerMatchesClasses = PlayerMatchesClasses

local function MemberMatches(member, filterRoles, selectedRoles, minimum, maximum)
    if filterRoles and not OffersSelectedRole(member.roles, selectedRoles) then
        return false
    end
    if (minimum or maximum) and not member.level then
        return false
    end
    return (not minimum or member.level >= minimum) and (not maximum or member.level <= maximum)
end

-- Build once per filtering pass. Nothing is cached across changes to settings.
function Filters.Prepare(settings)
    local minimum, maximum = Filters.NormalizeLevels(settings.minLevel, settings.maxLevel)
    return { minimum = minimum, maximum = maximum,
        groupRoles = AnySelected(settings.roles), playerRoles = AnySelected(settings.playerRoles),
        includedClasses = AnySelected(settings.classFilters),
        allPlaystyles = Filters.AllPlaystylesSelected(settings.playstyles) }
end

-- Pure snapshot policy shared by Needs filters and message-role selection.
-- nil means neither an authoritative count nor a native opening was readable.
function Filters.HasRoleOpening(listing, key)
    listing, key = Readable(listing, "table"), Readable(key, "string")
    local role = key and ROLES_BY_KEY[key]
    if not listing or not role or Readable(listing.isGroup, "boolean") ~= true then return nil end
    local capacity, limit
    if Readable(listing.fivePlayerActivity, "boolean") == true then
        capacity, limit = 5, role.fivePlayerLimit
    elseif Readable(listing.tenPlayerActivity, "boolean") == true then
        capacity, limit = 10, role.tenPlayerLimit
    elseif Readable(listing.twentyPlayerActivity, "boolean") == true then
        capacity, limit = 20, role.twentyPlayerLimit
    end
    if capacity then
        local counts = Readable(listing.roleCounts, "table")
        local count = counts and Readable(counts[key], "number")
        if count and count >= 0 and count <= capacity and count % 1 == 0 then return count < limit end
    end
    local openings = Readable(listing.openings, "table")
    local remaining = openings and Readable(openings[key], "number")
    if remaining and remaining >= 0 and remaining < math.huge and remaining % 1 == 0 then return remaining > 0 end
end

function Filters.Matches(listing, settings, prepared)
    if not listing then
        return false
    end
    if not settings then
        return true
    end
    if not MatchesPlaystyle(listing, settings.playstyles, prepared and prepared.allPlaystyles) then return false end
    if listing.isGroup then
        for _, role in ipairs(ROLES) do
            local key = role.key
            if settings.openings and settings.openings[key] == true
                and Filters.HasRoleOpening(listing, key) ~= true then return false end
        end
    end

    local classFilters = settings.classFilters
    if classFilters and next(classFilters) then
        if listing.isGroup then
            if not GroupMatchesClasses(listing, classFilters) then
                return false
            end
        elseif not PlayerMatchesClasses(listing.class, classFilters, prepared and prepared.includedClasses) then
            return false
        end
    end

    local selectedRoles = settings.roles
    if listing.isGroup == false then
        selectedRoles = settings.playerRoles
    end
    local filterRoles, minimum, maximum
    if prepared then
        if listing.isGroup == false then filterRoles = prepared.playerRoles else filterRoles = prepared.groupRoles end
        minimum, maximum = prepared.minimum, prepared.maximum
    else
        filterRoles = AnySelected(selectedRoles)
        minimum, maximum = Filters.NormalizeLevels(settings.minLevel, settings.maxLevel)
    end
    if not filterRoles and not minimum and not maximum then
        return true
    end

    if listing.isGroup == false then
        return MemberMatches(listing, filterRoles, selectedRoles, minimum, maximum)
    end
    if not listing.isGroup then
        return false
    end

    if filterRoles and not GroupHasSelectedRoles(listing, settings.roles) then
        return false
    end
    if not minimum and not maximum then
        return true
    end
    for _, member in ipairs(listing.members or {}) do
        if MemberMatches(member, filterRoles, selectedRoles, minimum, maximum) then
            return true
        end
    end
    return false
end

