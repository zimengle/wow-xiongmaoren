local addon = LFGEnhanced
local Readable = addon.Filters.Readable
local Inbox = {}
addon.WhisperInbox = Inbox

local MAX_SENDERS = 50
local MAX_MESSAGES = 50
local contacts = {}
local pendingContacts = {}
-- Native chat-line IDs are session-only and must never enter saved history.
local reportContexts = setmetatable({}, { __mode = "k" })
local earlyWhispers = {}
local database
local activityNamesByID = {}
local profiles, groupListings, trackedGroups = {}, {}, {}
local listingProfiles, profileOrder = {}, {}
local profileRealm, profileRegionalNames
local listingActivityNames = {}
local nativeActivityPhrases, nativeDungeonPhrases
local activityPhrases, dungeonPhrases
local mentionsByContact = setmetatable({}, { __mode = "k" })
local IsLFGWhisper
-- Phrase catalogs are replaced, never edited after publication. Weak keys let
-- their prepared search strings expire with the catalog that owns them.
local preparedPhrases = setmetatable({}, { __mode = "k" })
local lfgTargets = {}
-- Session-only. A saved conversation or player name alone never marks a search result.
-- Search result numbers can change between batches. Use party identity for
-- continuity and keep the current numeric key for row and delist events.
local whisperedListings, whisperedParties = {}, {}

local function ForgetMark(mark)
    whisperedListings[mark.id] = nil
    if mark.partyGUID then whisperedParties[mark.partyGUID] = nil end
end

local function RememberMark(mark, resultID)
    local previous = whisperedListings[resultID]
    if previous and previous ~= mark then ForgetMark(previous) end
    if mark.partyGUID then
        local party = whisperedParties[mark.partyGUID]
        if party then whisperedListings[party.id] = nil end
        whisperedParties[mark.partyGUID] = mark
    end
    mark.id = resultID
    whisperedListings[resultID] = mark
end

local function ForgetListingWhispers(sender)
    for _, mark in pairs(whisperedListings) do
        if mark.sender == sender then ForgetMark(mark) end
    end
end

local function SameContactListing(mark, entry, activityID)
    local guid = entry.partyGUID
    return not entry.isDelisted and mark.name == entry.name
        and (not guid or guid == "" or not mark.partyGUID or guid == mark.partyGUID)
        and mark.isGroup == entry.isGroup and mark.activityID == (activityID or entry.activityIDs and entry.activityIDs[1])
end

-- A button validates the action against a newer native read than the row on
-- screen. Painting that older snapshot must never retire or re-key a mark.
function Inbox:GetListingContact(entry)
    local mark = whisperedListings[entry.id]
    return mark and SameContactListing(mark, entry) and mark.label or nil
end

local function ObserveListingContact(entry)
    local mark = whisperedParties[entry.partyGUID] or whisperedListings[entry.id]
    if not mark then return end
    -- Only fresh search data can establish a reset in listing age.
    if not SameContactListing(mark, entry) or (mark.age and entry.age and entry.age + 2 < mark.age) then
        ForgetMark(mark)
        return
    end
    if entry.age and (not mark.age or entry.age > mark.age) then mark.age = entry.age end
    if mark.id ~= entry.id then RememberMark(mark, entry.id) end
end

local DUNGEON_ALIASES = {
    rfc = "Ragefire Chasm",
    wc = "Wailing Caverns",
    vc = "Deadmines",
    dm = false, -- Deadmines or Dire Maul.
    sfk = "Shadowfang Keep",
    bfd = "Blackfathom Deeps",
    stocks = "The Stockade",
    rfk = "Razorfen Kraul",
    gnomer = "Gnomeregan",
    sm = false, -- Several Scarlet Monastery wings.
    ["sm gy"] = "Scarlet Graveyard",
    ["sm graveyard"] = "Scarlet Graveyard",
    smgy = "Scarlet Graveyard",
    ["sm lib"] = "Scarlet Library",
    ["sm library"] = "Scarlet Library",
    smlib = "Scarlet Library",
    ["sm arm"] = "Scarlet Armory",
    ["sm armory"] = "Scarlet Armory",
    smarm = "Scarlet Armory",
    ["sm cath"] = "Scarlet Cathedral",
    ["sm cathedral"] = "Scarlet Cathedral",
    smcath = "Scarlet Cathedral",
    rfd = "Razorfen Downs",
    ulda = "Uldaman",
    zf = "Zul'Farrak",
    mara = "Maraudon",
    st = "Sunken Temple",
    brd = "Blackrock Depths",
    dme = "Dire Maul East",
    ["dm e"] = "Dire Maul East",
    ["dm east"] = "Dire Maul East",
    dmn = "Dire Maul North",
    ["dm n"] = "Dire Maul North",
    ["dm north"] = "Dire Maul North",
    dmw = "Dire Maul West",
    ["dm w"] = "Dire Maul West",
    ["dm west"] = "Dire Maul West",
    lbrs = "Lower Blackrock Spire",
    ubrs = "Upper Blackrock Spire",
    scholo = "Scholomance",
    strat = false, -- Main Gate or Service Gate.
    ["strat live"] = "Stratholme Main Gate",
    ["live strat"] = "Stratholme Main Gate",
    ["strat ud"] = "Stratholme Service Gate",
    ["strat undead"] = "Stratholme Service Gate",
    ["undead strat"] = "Stratholme Service Gate",
    rol = "Ruins of Lordaeron",
    esw = "Excavation Site: Wetlands",
    cod = "City of Dalaran",
    bmh = "Blackmaw Hold",
}

-- Preferred outgoing aliases are also understood when another player sends
-- them. Keep existing ambiguous abbreviations (such as DM) ambiguous.
if addon.ActivityAliases then
    for alias, name in pairs(addon.ActivityAliases:GetWhisperAliases()) do
        if DUNGEON_ALIASES[alias] == nil then DUNGEON_ALIASES[alias] = name end
    end
end

local ALTERNATE_DUNGEON_NAMES = {
    ["Deadmines"] = "The Deadmines",
    ["Scarlet Graveyard"] = "Scarlet Monastery Graveyard",
    ["Scarlet Library"] = "Scarlet Monastery Library",
    ["Scarlet Armory"] = "Scarlet Monastery Armory",
    ["Scarlet Cathedral"] = "Scarlet Monastery Cathedral",
    ["The Stockade"] = "Stormwind Stockades",
}

local FOREVER_DUNGEON_NAMES = {
    "Hall of Thanes", "The Drowned City", "Krol'dok Stronghold", "Alcaz Prison", "Shaper's Terrace",
}

local INVITE_REQUESTS = {
    inv = true,
    invite = true,
    ["inv me"] = true,
    ["invite me"] = true,
    ["can i join"] = true,
    ["can i join your group"] = true,
    ["can i get inv"] = true,
    ["can i get invite"] = true,
    ["can i get an invite"] = true,
    ["could i get an invite"] = true,
}

local function ActivityPhrase(value)
    return value:lower():gsub("’", "'"):gsub("[^%w\128-\255]+", " "):match("^%s*(.-)%s*$")
end

local function ReadActivityNames(id)
    local names = activityNamesByID[id]
    if names then
        return names
    end
    if C_LFGList and C_LFGList.GetActivityInfoTable then
        local info = Readable(C_LFGList.GetActivityInfoTable(id), "table")
        local short = info and Readable(info.shortName, "string")
        local full = info and Readable(info.fullName, "string")
        local label = full and full ~= "" and full or short
        if label and label ~= "" then
            names = { short = short, full = full, label = label, isDungeon = Readable(info.useDungeonRoleExpectations, "boolean") }
            activityNamesByID[id] = names
            return names
        end
    end
end

local function ReadActiveActivityIDs()
    if C_LFGList and C_LFGList.GetActiveEntryInfo then
        local entry = Readable(C_LFGList.GetActiveEntryInfo(), "table")
        return entry and Readable(entry.activityIDs, "table")
    end
end

function Inbox:HasActiveListing()
    if C_LFGList and C_LFGList.HasActiveEntryInfo then
        return Readable(C_LFGList.HasActiveEntryInfo(), "boolean")
    end
end

local function InviteContext(message)
    if not message then
        return nil, false
    end
    local request = ActivityPhrase(message):gsub("^please ", ""):gsub(" please$", ""):gsub(" pl[sz]$", "")
    if not INVITE_REQUESTS[request] then
        return nil, false
    end
    local activityIDs = ReadActiveActivityIDs()
    if activityIDs and #activityIDs == 1 then
        local id = Readable(activityIDs[1], "number")
        local names = id and ReadActivityNames(id)
        return names and names.label, true
    end
    return nil, (activityIDs ~= nil and #activityIDs > 0) or Inbox:HasActiveListing() == true
end

local function LocalRealm()
    local realm = GetNormalizedRealmName and Readable(GetNormalizedRealmName(), "string")
    return realm and realm:lower()
end

local function UsesRegionalNames()
    return RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() == true
end

local function ContactTarget(name, regionalNames)
    name = Readable(name, "string")
    if not name or name == "" or name:find("[|%c]") then
        return nil
    end
    if regionalNames == nil then regionalNames = UsesRegionalNames() end
    if regionalNames then
        -- Forever identifies players by First Last. Addon events can append
        -- an internal realm suffix that the whisper address cannot use.
        return name:match("^([^-]+)%-.+$") or name
    end
    return name
end

function Inbox:ContactTarget(name)
    return ContactTarget(name)
end

local function SenderID(name, localRealm, regionalNames)
    name = ContactTarget(name, regionalNames)
    if not name then
        return nil
    end
    name = name:lower()
    local player, realm = name:match("^([^-]+)%-(.+)$")
    if realm then
        realm = realm:gsub("%s", "")
        name = realm == localRealm and player or player .. "-" .. realm
    end
    return "whisper:" .. name
end

function Inbox:ConversationID(fullName)
    return SenderID(fullName, LocalRealm())
end

local function CleanMessage(message)
    if not message then
        return nil
    end
    local text = message:gsub("|H[^|]*|h(.-)|h", "%1")
        :gsub("|T.-|t", "")
        :gsub("|A.-|a", "")
        :gsub("|K.-|k", "")
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")
        :gsub("|n", " ")
        :gsub("|", "||")
        :gsub("%c", " ")
        :match("^%s*(.-)%s*$")
    return text ~= "" and text or nil
end

local function PlayerInfo(guid)
    if not GetPlayerInfoByGUID or not guid or not guid:match("^Player%-") then
        return nil
    end
    local ok, className, class, _, _, _, _, _, level = pcall(GetPlayerInfoByGUID, guid)
    if ok then
        return Readable(className, "string"), Readable(class, "string"), Readable(level, "number")
    end
end

local function FindContact(list, id)
    for index, contact in ipairs(list) do
        if contact.id == id then
            return contact, index
        end
    end
end

local function TakeContact(list, id)
    local _, index = FindContact(list, id)
    return index and table.remove(list, index)
end

local function TrimContacts(list)
    local qualified, hidden = 0, 0
    local index = 1
    while list[index] do
        local contact = list[index]
        if contact.isLFG then
            qualified = qualified + 1
        else
            hidden = hidden + 1
        end
        if (contact.isLFG and qualified > MAX_SENDERS) or (not contact.isLFG and hidden > MAX_SENDERS) then
            trackedGroups[contact.id] = nil
            ForgetListingWhispers(contact.id)
            table.remove(list, index)
        else
            index = index + 1
        end
    end
end

local function AddMessage(contact, text, outgoing, fromFinder)
    if text then
        local messages = contact.messages
        messages[#messages + 1] = { text = text, outgoing = outgoing, fromFinder = fromFinder == true or nil }
        if #messages > MAX_MESSAGES then
            table.remove(messages, 1)
        end
    end
end

local function FinderContext(id)
    local target = id and lfgTargets[id]
    if target and target.expires and target.expires < GetTime() then
        lfgTargets[id] = nil
        return nil
    end
    return target
end

local function ApplyFinderMetadata(contact, profile, context)
    local member = profile and profile.member
    local listing = profile and profile.listing
    contact.className = (context and context.className) or (member and member.className) or contact.className
    contact.class = (context and context.class) or (member and member.class) or contact.class
    local level = (context and context.level) or (member and member.level)
    if level and level > 0 then
        contact.level = level
    end
    contact.lastActivity = (context and context.activity) or (listing and listing.activity) or contact.lastActivity
end

local function RecordWhisper(whisper)
    local id = SenderID(whisper.name, LocalRealm())
    local profile, context = profiles[id], whisper.finderContext
    if whisper.outgoing then
        local contact, index = FindContact(contacts, id)
        local fromFinder = context ~= nil or profile ~= nil
        local qualified = fromFinder or (contact and contact.isLFG) or false
        contact = contact or TakeContact(pendingContacts, id) or { id = id, messages = {} }
        contact.name = whisper.name
        if qualified then
            if index then
                table.remove(contacts, index)
            end
            contact.isLFG = true
            contact.listCleared = nil
            contact.hasLFGOutgoing = fromFinder or contact.hasLFGOutgoing
            contact.unread = math.max(contact.unread or 0, contact.waitingUnread and 1 or 0)
            contact.waitingUnread = nil
            ApplyFinderMetadata(contact, profile, context)
            table.insert(contacts, 1, contact)
            TrimContacts(contacts)
        elseif not index then
            table.insert(pendingContacts, 1, contact)
            TrimContacts(pendingContacts)
        end
        AddMessage(contact, whisper.text, true, fromFinder)
        return id, qualified, qualified
    end

    if not whisper.text then
        local contact = FindContact(contacts, id)
        if contact and contact.listCleared then
            return id, false
        end
    end
    local contact = TakeContact(contacts, id) or TakeContact(pendingContacts, id) or { id = id, messages = {} }
    contact.name = whisper.name
    contact.listCleared = nil
    if not contact.hasLFGOutgoing then
        contact.lastActivity = nil
    end
    ApplyFinderMetadata(contact, profile, context)
    contact.className = whisper.className or contact.className
    contact.class = whisper.class or contact.class
    contact.level = whisper.level or contact.level
    reportContexts[contact] = whisper.lineID and whisper.guid
        and { lineID = whisper.lineID, guid = whisper.guid } or nil
    contact.comment = whisper.text
    contact.inviteActivity = whisper.inviteActivity
    if contact.isLFG or contact.hasLFGOutgoing or profile or context or whisper.hasInviteContext or IsLFGWhisper(whisper.text) then
        contact.isLFG = true
        contact.waitingUnread = nil
        contact.unread = (contact.unread or 0) + 1
    else
        contact.waitingUnread = true
        contact.unread = 0
    end
    AddMessage(contact, contact.comment, false)
    table.insert(contacts, 1, contact)
    TrimContacts(contacts)
    return id, contact.isLFG == true
end

local function SaveWhisper(whisper)
    if earlyWhispers then
        earlyWhispers[#earlyWhispers + 1] = whisper
        if #earlyWhispers > MAX_SENDERS * MAX_MESSAGES then
            table.remove(earlyWhispers, 1)
        end
    else
        return RecordWhisper(whisper)
    end
end

local function ReadSavedText(value)
    local text = Readable(value, "string")
    -- Messages are already escaped. Avoid escaping them again on each reload.
    if text and text ~= "" and not text:find("%c") and not text:gsub("||", ""):find("|", 1, true) then
        return text
    end
end

local function ReadSavedNumber(value)
    local number = Readable(value, "number")
    if number and number >= 0 and number < math.huge then
        return math.floor(number)
    end
end

local function RestoreContact(value, pending, regionalNames)
    local saved = Readable(value, "table")
    local id = saved and Readable(saved.id, "string")
    local name = saved and Readable(saved.name, "string")
    if not id or not id:match("^whisper:[^|%c]+$") then
        return nil
    end
    if not pending and (not name or name == "" or name:find("[|%c]")) then
        return nil
    end

    if regionalNames then
        id = SenderID(pending and id:sub(#"whisper:" + 1) or name)
        if not id then
            return nil
        end
        name = ContactTarget(name)
    end
    local contact = { id = id, messages = {} }
    contact.hasLFGOutgoing = Readable(saved.hasLFGOutgoing, "boolean") == true or nil
    local messages = Readable(saved.messages, "table") or {}
    for index = math.max(1, #messages - MAX_MESSAGES + 1), #messages do
        local message = Readable(messages[index], "table")
        if message then
            local outgoing = Readable(message.outgoing, "boolean")
            if outgoing ~= nil and (not pending or outgoing) then
                local fromFinder = outgoing and Readable(message.fromFinder, "boolean")
                local text = ReadSavedText(message.text)
                if text and fromFinder then
                    contact.hasLFGOutgoing = true
                end
                AddMessage(contact, text, outgoing, fromFinder)
            end
        end
    end
    contact.name = ContactTarget(name)
    if pending then
        return #contact.messages > 0 and contact or nil
    end

    contact.className = ReadSavedText(saved.className)
    contact.class = ReadSavedText(saved.class)
    contact.level = ReadSavedNumber(saved.level)
    contact.comment = ReadSavedText(saved.comment)
    contact.inviteActivity = ReadSavedText(saved.inviteActivity)
    contact.lastActivity = ReadSavedText(saved.lastActivity)
    contact.isLFG = Readable(saved.isLFG, "boolean") == true
    contact.listCleared = contact.isLFG and Readable(saved.listCleared, "boolean") == true or nil
    local unread = ReadSavedNumber(saved.unread) or 0
    contact.unread = contact.isLFG and not contact.listCleared and unread or 0
    contact.waitingUnread = not contact.isLFG and (Readable(saved.waitingUnread, "boolean") == true or unread > 0)
    return contact
end

local function MergeRestoredContact(newer, older)
    -- Saved contacts are newest first. Keep the recent contact's metadata
    -- and append its history after the history known under the older key.
    local newerMessages = newer.messages
    newer.messages = older.messages
    for _, message in ipairs(newerMessages) do
        AddMessage(newer, message.text, message.outgoing, message.fromFinder)
    end
    newer.hasLFGOutgoing = newer.hasLFGOutgoing or older.hasLFGOutgoing
    if newer.name then
        newer.className = newer.className or older.className
        newer.class = newer.class or older.class
        newer.level = newer.level or older.level
        newer.comment = newer.comment or older.comment
        newer.inviteActivity = newer.inviteActivity or older.inviteActivity
        newer.lastActivity = newer.lastActivity or older.lastActivity
        newer.isLFG = newer.isLFG or older.isLFG or false
        local waitingUnread = newer.waitingUnread or older.waitingUnread
        newer.unread = newer.listCleared and 0 or (newer.unread or 0) + (older.unread or 0)
        if newer.isLFG and waitingUnread and not newer.listCleared then
            newer.unread = math.max(1, newer.unread)
        end
        newer.waitingUnread = not newer.isLFG and waitingUnread or nil
    end
end

local function RestoreContacts(values, pending, seen, regionalNames)
    local result = {}
    for _, value in ipairs(Readable(values, "table") or {}) do
        local contact = RestoreContact(value, pending, regionalNames)
        if contact then
            local previous = seen[contact.id]
            if not previous then
                seen[contact.id] = contact
                result[#result + 1] = contact
            elseif regionalNames then
                MergeRestoredContact(previous, contact)
            end
        end
    end
    TrimContacts(result)
    return result
end

function Inbox:Initialize()
    if not earlyWhispers then
        return
    end
    local saved = Readable(LFGEnhancedWhisperDB, "table") or {}
    local seen = {}
    local regionalNames = UsesRegionalNames()
    contacts = RestoreContacts(saved.contacts, false, seen, regionalNames)
    pendingContacts = RestoreContacts(saved.pendingContacts, true, seen, regionalNames)
    local pendingIndex = 1
    while pendingContacts[pendingIndex] do
        local contact = pendingContacts[pendingIndex]
        if contact.hasLFGOutgoing then
            table.remove(pendingContacts, pendingIndex)
            contact.name = contact.name or ContactTarget(contact.id:sub(#"whisper:" + 1))
            contact.isLFG = true
            contact.unread = 0
            contacts[#contacts + 1] = contact
        else
            pendingIndex = pendingIndex + 1
        end
    end
    database = {
        contacts = contacts,
        pendingContacts = pendingContacts,
        wasListed = Readable(saved.wasListed, "boolean") == true or nil,
    }
    LFGEnhancedWhisperDB = database

    local queued = earlyWhispers
    earlyWhispers = nil
    for _, whisper in ipairs(queued) do
        RecordWhisper(whisper)
    end
    self:UpdateListings(nil, true)
end

function Inbox:UpdateListingSession()
    local active = database and self:HasActiveListing()
    if active == nil then
        return nil
    end
    local ended = database.wasListed and not active
    database.wasListed = active or nil
    if not ended then
        return nil
    end

    local cleared = {}
    for _, contact in ipairs(contacts) do
        cleared[#cleared + 1] = contact.id
    end
    for _, contact in ipairs(pendingContacts) do
        cleared[#cleared + 1] = contact.id
    end
    wipe(contacts)
    wipe(pendingContacts)
    wipe(trackedGroups)
    wipe(whisperedListings)
    wipe(whisperedParties)
    wipe(lfgTargets)
    return cleared
end

function Inbox:HandleWhisper(message, sender, ...)
    sender = ContactTarget(sender)
    if not sender then
        return false
    end

    -- The twelfth chat event argument is the player's GUID.
    local guid = Readable(select(10, ...), "string")
    if guid and UnitGUID and guid == Readable(UnitGUID("player"), "string") then
        return false
    end
    local className, class, level = PlayerInfo(guid)
    local lineID = Readable(select(9, ...), "number")
    if not lineID or lineID <= 0 or lineID >= math.huge or lineID ~= math.floor(lineID) then lineID = nil end
    local text = CleanMessage(Readable(message, "string"))
    local inviteActivity, hasInviteContext = InviteContext(text)
    local _, qualified = SaveWhisper({
        name = sender,
        text = text,
        className = className,
        class = class,
        level = level and level > 0 and level or nil,
        lineID = lineID,
        guid = guid and guid:match("^Player%-") and guid or nil,
        inviteActivity = inviteActivity,
        hasInviteContext = hasInviteContext,
        finderContext = FinderContext(self:ConversationID(sender)),
        outgoing = false,
    })
    return true, qualified == true
end

local function ExistingContact(mark)
    return whisperedParties[mark.partyGUID] or whisperedListings[mark.id]
end

local function ListingMark(listing, sender, activityID, action)
    local resultID = Readable(listing.id, "number")
    local guid = Readable(listing.partyGUID, "string")
    if guid == "" then guid = nil end
    local age = Readable(listing.age, "number")
    local leader = Readable(listing.name, "string")
    if not resultID or resultID <= 0 or resultID >= math.huge or resultID % 1 ~= 0
        or not (guid or age) or listing.isDelisted or listing.isPreview or listing.isWhisper
        or not leader then return end
    local leaderID = Inbox:ConversationID(leader)
    if not leaderID or sender and sender ~= leaderID then return end
    return { id = resultID, partyGUID = guid, age = age, name = leader, action = action,
        isGroup = listing.isGroup, activityID = activityID, sender = leaderID }
end

local contactLabels = {
    ["Invite"] = { "Already invited", "Already whispered + invited" },
    ["Suggest Invite"] = { "Already suggested an invite", "Already whispered + suggested an invite" },
    ["Request to join"] = { "Already requested to join", "Already whispered + requested to join" },
}

-- Merge only when an action succeeds or an outgoing whisper is confirmed.
local function RecordContact(mark, beforeSend)
    if not mark then return end
    local previous = ExistingContact(mark)
    local same = previous and SameContactListing(previous, mark, mark.activityID)
    if mark.action then
        if same and not (previous.age and mark.age and mark.age + 2 < previous.age) then
            if previous.action == mark.action and previous.id == mark.id and previous.partyGUID == mark.partyGUID then
                previous.age = mark.age or previous.age
                return
            end
            mark.whispered = previous.whispered
        end
    else
        -- A refresh may renumber the listing or replace it while chat is in flight.
        if same then
            if previous.whispered then return end -- Already displayed, no row refresh needed.
            mark = previous
        elseif previous ~= beforeSend then
            return
        end
        mark.whispered = true
    end
    local labels = contactLabels[mark.action]
    mark.label = labels and labels[mark.whispered and 2 or 1] or "Already whispered"
    if mark ~= previous then RememberMark(mark, mark.id) end
    return mark
end

function Inbox:RecordListingAction(listing, action)
    return RecordContact(ListingMark(listing, nil, listing.activityIDs and listing.activityIDs[1], action))
end

function Inbox:HandleOutgoingWhisper(message, recipient)
    recipient = ContactTarget(recipient)
    local raw = Readable(message, "string")
    local text = CleanMessage(raw)
    if not recipient or not text then
        return false
    end
    local id = self:ConversationID(recipient)
    local target = FinderContext(id)
    lfgTargets[id] = nil
    local storedID, qualified, changed = SaveWhisper({
        name = recipient, text = text, outgoing = true, finderContext = target,
    })
    if storedID then
        local mark = target and RecordContact(target.listing, target.beforeSend)
        return true, storedID, raw, text, changed, qualified, mark
    end
    return true
end

function Inbox:MarkLFGTarget(name, listing, isJoinRequest)
    if name == nil then
        wipe(lfgTargets)
        return
    end
    local id = self:ConversationID(name)
    if not id then
        return
    end
    local now = GetTime and GetTime()
    if now then
        for pendingID, target in pairs(lfgTargets) do
            if target.expires and target.expires < now then
                lfgTargets[pendingID] = nil
            end
        end
    end
    listing = Readable(listing, "table")
    local member = listing and (Readable(listing.leader, "table") or listing)
    local activity = listing and Readable(listing.activity, "string")
    local activities = listing and Readable(listing.activityIDs, "table")
    local activityID = activities and Readable(activities[1], "number")
    if not activity and activityID then
        local names = ReadActivityNames(activityID)
        activity = names and names.label
    end
    local mark = not isJoinRequest and listing and ListingMark(listing, id, activityID) or nil
    lfgTargets[id] = {
        listing = mark,
        beforeSend = mark and ExistingContact(mark),
        expires = now and now + 120,
        activity = activity,
        className = member and Readable(member.className, "string"),
        class = member and Readable(member.class, "string"),
        level = member and Readable(member.level, "number"),
    }
end

function Inbox:ClearLFGTarget(name)
    local id = self:ConversationID(name)
    if id then
        lfgTargets[id] = nil
    end
end

function Inbox:GetMessages(id, includePending)
    id = Readable(id, "string")
    local messages = {}
    local contact = FindContact(contacts, id)
    if not contact and includePending == true then
        contact = FindContact(pendingContacts, id)
    end
    if contact then
        for _, message in ipairs(contact.messages) do
            if contact.isLFG or (includePending == true and message.fromFinder) then
                messages[#messages + 1] = { text = message.text, outgoing = message.outgoing }
            end
        end
    end
    return messages
end

function Inbox:GetRecipient(id)
    local contact = FindContact(contacts, Readable(id, "string"))
    if contact and contact.isLFG then
        return ContactTarget(contact.name)
    end
end

function Inbox:HasEntry(id, name)
    local recipient = self:GetRecipient(id)
    return recipient ~= nil and self:ConversationID(recipient) == self:ConversationID(name)
end

local function ReportContext(id, name)
    local contact = FindContact(contacts, Readable(id, "string"))
    local context = contact and reportContexts[contact]
    local realm = LocalRealm()
    if not context or not contact.isLFG or contact.listCleared or SenderID(name, realm) ~= contact.id then return end
    if not (C_ChatInfo and C_ChatInfo.IsValidChatLine and C_ChatInfo.GetChatLineSenderGUID
        and C_ChatInfo.GetChatLineSenderName and PlayerLocation and PlayerLocation.CreateFromChatLineID
        and C_ReportSystem and C_ReportSystem.CanReportPlayer and Enum and Enum.ReportType and Enum.ReportType.Chat
        and UnitPopupSharedUtil and UnitPopupSharedUtil.CreateUnitPopupReport
        and ReportInfo and ReportInfo.CreateReportInfoFromType and ReportFrame and ReportFrame.InitiateReport) then return end
    if Readable(C_ChatInfo.IsValidChatLine(context.lineID), "boolean") ~= true then return end
    local guid = Readable(C_ChatInfo.GetChatLineSenderGUID(context.lineID), "string")
    if guid ~= context.guid then return end
    local sender = ContactTarget(C_ChatInfo.GetChatLineSenderName(context.lineID))
    if not sender or SenderID(sender, realm) ~= contact.id then return end
    local location = PlayerLocation:CreateFromChatLineID(context.lineID)
    if location and location:IsValid() and Readable(C_ReportSystem.CanReportPlayer(location), "boolean") == true then
        return sender, guid, location
    end
end

function Inbox:CanReport(id, name)
    return ReportContext(id, name) ~= nil
end

function Inbox:Report(id, name)
    local sender, guid, location = ReportContext(id, name)
    if not sender then return false end
    UnitPopupSharedUtil.CreateUnitPopupReport(Enum.ReportType.Chat, sender, guid, location)
    return true
end

function Inbox:DeleteEntry(id)
    id = Readable(id, "string")
    local contact, index = FindContact(contacts, id)
    if not contact or not contact.isLFG then
        return false
    end

    table.remove(contacts, index)
    TakeContact(pendingContacts, id)
    trackedGroups[id] = nil
    ForgetListingWhispers(id)
    lfgTargets[id] = nil
    return true
end

function Inbox:ClearList()
    local changed = false
    for _, contact in ipairs(contacts) do
        if contact.isLFG and not contact.listCleared then
            contact.listCleared = true
            contact.unread = 0
            changed = true
        end
    end
    return changed
end

function Inbox:GetUnreadCount()
    local count = 0
    for _, contact in ipairs(contacts) do
        if contact.isLFG and not contact.listCleared and contact.unread > 0 then
            count = count + 1
        end
    end
    return count
end

function Inbox:MarkRead(id)
    local contact = FindContact(contacts, id)
    if contact and contact.isLFG and contact.unread > 0 then
        contact.unread = 0
        return true
    end
    return false
end

local function AddActivity(phrases, name, label, supplemental)
    if not name then
        return
    end
    local phrase = ActivityPhrase(name)
    if phrase ~= "" then
        if phrases[phrase] == nil then
            phrases[phrase] = label
        elseif not supplemental and phrases[phrase] ~= label then
            phrases[phrase] = false
        end
    end
end

local function AddActivityIDs(phrases, dungeons, activityIDs)
    for _, value in ipairs(activityIDs or {}) do
        local id = Readable(value, "number")
        local names = id and ReadActivityNames(id)
        if names then
            AddActivity(phrases, names.short, names.label)
            AddActivity(phrases, names.full, names.label)
            if names.isDungeon then
                AddActivity(dungeons, names.short, names.label)
                AddActivity(dungeons, names.full, names.label)
            end
        end
    end
end

local function AddNativeActivities(phrases, dungeons)
    if not C_LFGList or not C_LFGList.GetActivityInfoTable then
        return
    end
    if C_LFGList.GetAvailableCategories and C_LFGList.GetAvailableActivities then
        local categories = Readable(C_LFGList.GetAvailableCategories(), "table")
        for _, value in ipairs(categories or {}) do
            local category = Readable(value, "number")
            if category then
                AddActivityIDs(phrases, dungeons, Readable(C_LFGList.GetAvailableActivities(category), "table"))
            end
        end
    end
    AddActivityIDs(phrases, dungeons, ReadActiveActivityIDs())
end

local function MentionedActivity(message, phrases)
    if not message then
        return nil
    end
    local text = " " .. ActivityPhrase(message) .. " "
    local prepared = preparedPhrases[phrases]
    if not prepared then
        prepared = {}
        for phrase, label in pairs(phrases) do
            prepared[#prepared + 1] = { needle = " " .. phrase .. " ", label = label }
        end
        preparedPhrases[phrases] = prepared
    end
    local matches = {}
    for _, phrase in ipairs(prepared) do
        local needle, label = phrase.needle, phrase.label
        local first, last = text:find(needle, 1, true)
        while first do
            matches[#matches + 1] = { first = first, last = last, label = label }
            first, last = text:find(needle, last, true)
        end
    end
    -- A longer name can disambiguate an overlapping short name.
    if #matches > 1 then
        table.sort(matches, function(left, right)
            if left.first == right.first then
                return left.last > right.last
            end
            return left.first < right.first
        end)
    end
    local activity, last = nil, 0
    for _, match in ipairs(matches) do
        if match.last > last then
            if not match.label or (activity and activity ~= match.label) then
                return nil, true
            end
            activity, last = match.label, match.last
        end
    end
    return activity
end

local function ListingProfiles(listing, realm, regionalNames)
    local fragment = { name = listing.name, isGroup = listing.isGroup, isDelisted = listing.isDelisted,
        leader = listing.leader, members = listing.members, entries = {} }
    local function AddProfile(name, member, regionalNames)
        local id = SenderID(name, realm, regionalNames)
        if id then fragment.entries[#fragment.entries + 1] = { id = id, member = member, listing = listing } end
    end
    if not listing.isDelisted then
        if listing.isGroup then
            local leaderAdded = false
            local owned = listing._nativeCacheSafe == true
            for _, member in ipairs(listing.members or {}) do
                AddProfile(member.name, member, regionalNames)
                if owned and member == listing.leader and member.name == listing.name then leaderAdded = true end
            end
            if not leaderAdded then AddProfile(listing.name, listing.leader, regionalNames) end
        elseif listing.isGroup == false then
            AddProfile(listing.name or (listing.leader and listing.leader.name), listing.leader or listing, regionalNames)
        end
    end
    return fragment
end

local function IndexProfiles(fragment)
    for _, profile in ipairs(fragment.entries) do
        local id = profile.id
        if fragment.isGroup and profile.member and not groupListings[id] then groupListings[id] = profile.listing end
        if not profiles[id] or fragment.isGroup == false then profiles[id] = profile end
    end
end

local function CacheListings(listings)
    local realm, regionalNames = LocalRealm(), UsesRegionalNames()
    if realm ~= profileRealm or regionalNames ~= profileRegionalNames then
        listingProfiles = {}
        profileRealm, profileRegionalNames = realm, regionalNames
    end
    local currentProfiles = {}
    local profilesChanged = #profileOrder ~= #listings
    if profilesChanged then profiles, groupListings = {}, {} end
    local activityNames, seenActivities = {}, {}
    local function AddActivityName(name)
        if name and not seenActivities[name] then
            seenActivities[name] = true
            activityNames[#activityNames + 1] = name
        end
    end
    for index, listing in ipairs(listings) do
        for _, name in ipairs(listing.activities or {}) do
            AddActivityName(name)
        end
        AddActivityName(listing.activity)
        -- Browse replaces dirty native entries. Reuse only that owned, proven
        -- snapshot; mutable/unproven entries must always rebuild their bindings.
        local fragment = listing._nativeCacheSafe == true and listingProfiles[listing]
        if not fragment then ObserveListingContact(listing) end
        if not fragment or fragment.name ~= listing.name or fragment.isGroup ~= listing.isGroup
            or fragment.isDelisted ~= listing.isDelisted or fragment.leader ~= listing.leader
            or fragment.members ~= listing.members then
            -- Reuse this synchronous batch's naming mode; ordinary contacts still read it live.
            fragment = ListingProfiles(listing, realm, regionalNames == true)
        end
        if listing._nativeCacheSafe == true then currentProfiles[listing] = fragment end
        if profileOrder[index] ~= fragment then
            if not profilesChanged then
                profiles, groupListings = {}, {}
                -- Earlier fragments were already validated unchanged. Index
                -- that prefix once before adding the rest of this batch.
                for previous = 1, index - 1 do IndexProfiles(profileOrder[previous]) end
                profilesChanged = true
            end
            profileOrder[index] = fragment
        end
        if profilesChanged then IndexProfiles(fragment) end
    end
    for index = #listings + 1, #profileOrder do profileOrder[index] = nil end
    -- Retain fragments for this batch only, even when all entries disappeared.
    listingProfiles = currentProfiles
    -- Listing order does not change the catalog. Keep its published identity
    -- while the unique names match, so cached whisper classifications survive.
    local activitiesChanged = #activityNames ~= #listingActivityNames
    if not activitiesChanged then
        for _, name in ipairs(listingActivityNames) do
            if not seenActivities[name] then
                activitiesChanged = true
                break
            end
        end
    end
    if activitiesChanged then
        listingActivityNames = activityNames
        activityPhrases, dungeonPhrases = nil, nil
    end
end

function Inbox:InvalidateActivityCatalog()
    nativeActivityPhrases, nativeDungeonPhrases = nil, nil
    activityPhrases, dungeonPhrases = nil, nil
end

local function GetActivityPhrases()
    if activityPhrases then
        return activityPhrases, dungeonPhrases
    end
    if not nativeActivityPhrases then
        nativeActivityPhrases, nativeDungeonPhrases = {}, {}
        AddNativeActivities(nativeActivityPhrases, nativeDungeonPhrases)
    end
    local phrases, dungeons = {}, {}
    for phrase, label in pairs(nativeActivityPhrases) do
        phrases[phrase] = label
    end
    for phrase, label in pairs(nativeDungeonPhrases) do
        dungeons[phrase] = label
    end
    for _, name in ipairs(listingActivityNames) do
        AddActivity(phrases, name, name, true)
    end
    for alias, name in pairs(DUNGEON_ALIASES) do
        local label = false
        if name then
            label = phrases[ActivityPhrase(name)]
            local alternate = ALTERNATE_DUNGEON_NAMES[name]
            if label == nil and alternate then
                label = phrases[ActivityPhrase(alternate)]
            end
            if label == nil then
                label = name
            end
            AddActivity(phrases, name, label, true)
            AddActivity(phrases, alternate, label, true)
            AddActivity(dungeons, name, label, true)
            AddActivity(dungeons, alternate, label, true)
        end
        AddActivity(phrases, alias, label)
        AddActivity(dungeons, alias, label)
    end
    for _, name in ipairs(FOREVER_DUNGEON_NAMES) do
        AddActivity(phrases, name, name, true)
        AddActivity(dungeons, name, name, true)
    end
    activityPhrases, dungeonPhrases = phrases, dungeons
    return phrases, dungeons
end

local GROUP_INTENT_WORDS = { "inv", "invite", "join", "lf", "lfm", "need", "spot", "room" }

local function HasGroupIntent(request, words)
    for _, word in ipairs(GROUP_INTENT_WORDS) do
        if words:find(" " .. word .. " ", 1, true) then
            return true
        end
    end
    return request:match("^tank ") ~= nil or request:match("^healer ") ~= nil or request:match("^dps ") ~= nil
        or words:find(" looking for ", 1, true) ~= nil
        or words:find(" can tank ", 1, true) ~= nil or words:find(" can heal ", 1, true) ~= nil
        or words:find(" you running ", 1, true) ~= nil
end

IsLFGWhisper = function(message)
    if not message then
        return false
    end
    local request = ActivityPhrase(message)
    local words = " " .. request .. " "
    if words:find(" lfg ", 1, true) or words:find(" lfm ", 1, true) or words:find(" looking for group ", 1, true) then
        return true
    end
    local _, phrases = GetActivityPhrases()
    if phrases[request] ~= nil then
        return true
    end
    if not HasGroupIntent(request, words) then
        return false
    end
    local activity, ambiguous = MentionedActivity(message, phrases)
    return activity ~= nil or ambiguous == true
end

local function HasStoredRequest(contact)
    for _, message in ipairs(contact.messages) do
        if not message.outgoing and IsLFGWhisper(message.text) then
            return true
        end
    end
    return false
end

local function SearchResultInfo(id)
    if id and C_LFGList and C_LFGList.GetSearchResultInfo then
        local info = Readable(C_LFGList.GetSearchResultInfo(id), "table")
        if info then
            local reportedID = Readable(info.searchResultID, "number")
            if not reportedID or reportedID == id then
                return info
            end
        end
    end
end

local function IsMatchingDelist(info, group, realm)
    if not info or Readable(info.isDelisted, "boolean") ~= true then
        return false
    end
    local partyGUID = Readable(info.partyGUID, "string")
    if partyGUID and partyGUID ~= "" and group.partyGUID then
        return partyGUID == group.partyGUID
    end
    return group.leader and group.leader == SenderID(Readable(info.leaderName, "string"), realm)
end

local function CheckTrackedGroups(resultID, checked, realm)
    local changed = false
    for _, group in pairs(trackedGroups) do
        if not group.isDelisted and (not resultID or group.id == resultID) then
            if checked[group.id] == nil then
                checked[group.id] = SearchResultInfo(group.id) or false
            end
            if IsMatchingDelist(checked[group.id], group, realm) then
                group.isDelisted = true
                local mark = whisperedListings[group.id]
                if mark and mark.sender == group.leader then ForgetMark(mark) end
                changed = true
            end
        end
    end
    return changed
end

function Inbox:UpdateGroupStatus(resultID)
    local id = Readable(resultID, "number")
    local checked = {}
    local changed = CheckTrackedGroups(id, checked, LocalRealm())
    -- Share only this dispatch's guarded single-result read. A false value is
    -- also a completed read, so callers must distinguish it from an absent ID.
    if id and id > 0 and id < math.huge and id % 1 == 0 and checked[id] ~= nil then
        return changed, checked
    end
    return changed
end

local classificationsByContact = setmetatable({}, { __mode = "k" })

local function HasLFGComment(contact)
    local cached = classificationsByContact[contact]
    if not cached or cached.message ~= contact.comment or cached.phrases ~= activityPhrases then
        local qualified = IsLFGWhisper(contact.comment)
        -- The classifier can build the catalog. Capture its identity afterward
        -- without making nil comments or the simple LFG path load it first.
        cached = { message = contact.comment, phrases = activityPhrases, qualified = qualified }
        classificationsByContact[contact] = cached
    end
    return cached.qualified
end

function Inbox:UpdateListings(listings, checkHistory)
    if listings then
        CacheListings(listings)
    end
    local changed = false
    local realm = LocalRealm()
    local checked = {}
    for _, contact in ipairs(contacts) do
        if not contact.isLFG and (contact.hasLFGOutgoing or profiles[contact.id] or contact.inviteActivity or HasLFGComment(contact)
            or (checkHistory and HasStoredRequest(contact))) then
            contact.isLFG = true
            contact.unread = contact.waitingUnread and 1 or 0
            contact.waitingUnread = nil
            changed = true
        end
        if contact.isLFG then
            classificationsByContact[contact] = nil
        end
        local listing = groupListings[contact.id]
        if listing and type(listing.id) == "number" then
            if checked[listing.id] == nil then
                checked[listing.id] = SearchResultInfo(listing.id) or false
            end
            local info = checked[listing.id]
            local leader = SenderID(listing.name, realm)
            local reportedLeader = info and SenderID(Readable(info.leaderName, "string"), realm)
            local partyGUID = info and (not leader or not reportedLeader or reportedLeader == leader)
                and Readable(info.partyGUID, "string")
            local group = trackedGroups[contact.id]
            if not group or group.id ~= listing.id or (partyGUID and group.partyGUID and partyGUID ~= group.partyGUID) then
                group = { id = listing.id }
                trackedGroups[contact.id] = group
            end
            group.leader = leader or group.leader
            group.partyGUID = partyGUID and partyGUID ~= "" and partyGUID or group.partyGUID
            group.listing = listing
            if info and (partyGUID and partyGUID == group.partyGUID or leader and leader == reportedLeader)
                and Readable(info.isDelisted, "boolean") == false then
                group.isDelisted = false
            end
        end
    end
    TrimContacts(contacts)
    local delisted = CheckTrackedGroups(nil, checked, realm)
    return changed, delisted
end

local function ContactMention(contact, phrases)
    local cached = mentionsByContact[contact]
    if not cached or cached.phrases ~= phrases or cached.message ~= contact.comment then
        local activity, ambiguous = MentionedActivity(contact.comment, phrases)
        cached = { phrases = phrases, message = contact.comment, activity = activity, ambiguous = ambiguous }
        mentionsByContact[contact] = cached
    end
    return cached.activity, cached.ambiguous
end

local function WhisperEntry(contact, phrases, order)
    local profile = profiles[contact.id]
    local listing = profile and profile.listing
    local member = profile and profile.member
    local tracked = trackedGroups[contact.id]
    local isDelisted = tracked and tracked.isDelisted == true or false
    local areaName = member and (not isDelisted or listing ~= tracked.listing) and member.areaName or nil
    local level = member and member.level
    contact.class = member and member.class or contact.class
    contact.className = member and member.className or contact.className
    contact.level = level and level > 0 and level or contact.level
    local leader = {
        name = contact.name,
        class = contact.class,
        className = contact.className,
        level = contact.level,
        areaName = areaName,
        roles = member and member.roles,
    }
    local mentioned, ambiguous = ContactMention(contact, phrases)
    local activity, activities
    if not ambiguous then
        activity = mentioned or contact.inviteActivity
        if activity then
            activities = { activity }
        elseif listing and listing.activity then
            activity, activities = listing.activity, listing.activities
        else
            activity = contact.lastActivity
        end
    end
    contact.lastActivity = activity
    local groupListing = isDelisted and tracked.listing or groupListings[contact.id]
    local listingMetadata = groupListing or listing
    local latest = contact.messages[#contact.messages]
    return {
        id = contact.id,
        name = contact.name,
        order = order,
        unread = contact.unread,
        isWhisper = true,
        isGroup = false,
        groupListing = groupListing,
        isDelisted = isDelisted,
        leader = leader,
        class = leader.class,
        className = leader.className,
        level = leader.level,
        areaName = areaName,
        roles = leader.roles,
        activity = activity,
        activities = activities or (activity and { activity }) or {},
        comment = latest and latest.text or contact.comment,
        listingComment = listingMetadata and listingMetadata.comment,
        playstyle = listingMetadata and listingMetadata.playstyle,
        playstyleID = listingMetadata and listingMetadata.playstyleID,
        newPlayerFriendly = listingMetadata and listingMetadata.newPlayerFriendly,
    }
end

function Inbox:GetEntries()
    local rows, phrases = {}, nil
    for _, contact in ipairs(contacts) do
        if contact.isLFG and not contact.listCleared then
            phrases = phrases or GetActivityPhrases()
            rows[#rows + 1] = WhisperEntry(contact, phrases, #rows + 1)
        end
    end
    return rows
end

