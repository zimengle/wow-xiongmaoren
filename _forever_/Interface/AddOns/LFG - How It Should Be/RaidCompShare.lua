local addon = LFGEnhanced
local Readable = addon.Filters.Readable
local Plan, Data = addon.RaidCompPlan, addon.RaidCompData
local Share = {}
addon.RaidCompShare = Share

local PREFIX, LIMIT, CHUNK, MAX_CHUNKS = "LFGHISBRC", 12288, 200, 64
local FAILURE = "Unable to share this composition."
local HOME = LE_PARTY_CATEGORY_HOME or 1
local sending, incoming, pending, pendingIdentity, pendingTransfer, pendingUntil, pendingSender, pendingPayload, pendingChannel
local lastSent, lastReceived = -math.huge, -math.huge
local enabled, registered = false, false
local LINK = "addon:" .. PREFIX
local SNAPSHOT_LIMIT, MAX_KEY = 10, 2147483647
local snapshots, snapshotKeys, snapshotRecords, nextSnapshot = {}, {}, {}, 0
local namespace, MakeNamespace, snapshotsLoaded
local cachedRealm, cachedRegional

local function Changed()
    if type(Share.OnChanged) == "function" then Share.OnChanged() end
end
local function Message(key, ...)
    if type(Share.OnMessage) == "function" then Share.OnMessage(key, ...) end
end
local function Now() return GetTime() end
local function ValidChannel(channel)
    return channel == "PARTY" or channel == "RAID" or channel == "GUILD" or channel == "WHISPER"
end
local function ValidShareID(id)
    return id and #id <= 24 and id:match("^%d+%.%d+$") ~= nil
end
local function PlainName(name)
    name = Readable(name, "string")
    return name and #name > 0 and #name <= 160 and not name:find("[%c|]")
        and not name:match("^%s") and not name:match("%s$") and name or nil
end
local function NameKey(name, realm, regional)
    name = PlainName(name)
    if not name then return end
    name = name:lower()
    local base, suffix = name:match("^(.+)%-([^%-]+)$")
    if regional then return base or name end
    if not base and realm == nil then return name end
    return (base or name) .. "-" .. (suffix and suffix:gsub("%s", "") or realm)
end
local function SameName(left, right, realm, regional)
    left, right = PlainName(left), PlainName(right)
    if not left or not right then return false end
    return NameKey(left, realm, regional) == NameKey(right, realm, regional)
end

local function HonestSnapshot(record)
    local snapshot = record and record.snapshot
    return snapshot and Readable(snapshot.sender, "string") == record.sender
        and Readable(snapshot.count, "number") == record.count
        and Readable(snapshot.payload, "string") == record.payload
        and Readable(snapshot.shareID, "string") == record.shareID
        and Readable(snapshot.channel, "string") == record.channel
        and Readable(snapshot.target, "string") == record.target
end

local function LinkKey(link)
    if not link or #link > 1024 then return end
    local session, key = link:match("^addon:LFGHISBRC:([A-Za-z0-9%.%-]+):(%d+)$")
    if session and key and #key <= 10 and tonumber(key) and tonumber(key) >= 1
        and tonumber(key) <= MAX_KEY and tostring(tonumber(key)) == key then return tonumber(key) end
end

local function SavedTable(value)
    value = Readable(value, "table")
    return value and getmetatable(value) == nil and value or nil
end

local function LoadSnapshots()
    if snapshotsLoaded then return end
    snapshotsLoaded = true
    local saved = SavedTable(LFGEnhancedAccountDB)
    saved = saved and SavedTable(saved.raidCompShares)
    if not saved or Readable(saved.version, "number") ~= 1 then return end
    local entries = SavedTable(saved.entries)
    if not entries then return end
    local serial = Readable(saved.serial, "number")
    if serial and serial >= 0 and serial <= MAX_KEY and serial == math.floor(serial) then nextSnapshot = serial end
    -- SavedVariables are available after addon loading. Restore only on the
    -- first share/link action, and inspect at most ten already received comps.
    for index = math.max(1, #entries - SNAPSHOT_LIMIT + 1), #entries do
        local entry = SavedTable(entries[index])
        local link = entry and Readable(entry.link, "string")
        local key = LinkKey(link)
        local sender = entry and Readable(entry.sender, "string")
        local payload = entry and Readable(entry.payload, "string")
        local count = entry and Readable(entry.count, "number")
        local shareID = entry and Readable(entry.shareID, "string")
        local channel = entry and Readable(entry.channel, "string")
        local target = entry and Readable(entry.target, "string")
        local realm = entry and Readable(entry.realm, "string")
        local regional = entry and Readable(entry.regional, "boolean")
        if key and not snapshotKeys[link] and sender and #sender > 0 and #sender <= 160 and not sender:find("[%c|]")
            and count and count >= 1 and count <= 40 and count == math.floor(count)
            and (not shareID and not channel or ValidShareID(shareID) and ValidChannel(channel))
            and (not target or channel == "WHISPER" and PlainName(target))
            and (not realm or #realm <= 96 and not realm:find("[%c|]")) then
            local slots, actualCount = Share.Decode(payload)
            if slots and count == actualCount then
                local snapshot = { sender=sender, count=count, payload=payload, shareID=shareID, channel=channel, target=target }
                local record = { snapshot=snapshot, sender=sender, count=count, payload=payload, link=link,
                    shareID=shareID, channel=channel, target=target, realm=realm, regional=regional }
                snapshots[#snapshots + 1] = record
                snapshotKeys[link], snapshotRecords[snapshot] = record, record
                nextSnapshot = math.max(nextSnapshot, key)
            end
        end
    end
end

local function SaveSnapshots(serialOnly)
    if canaccessvalue and not canaccessvalue(LFGEnhancedAccountDB) then return end
    if LFGEnhancedAccountDB == nil then LFGEnhancedAccountDB = {} end
    local saved = SavedTable(LFGEnhancedAccountDB)
    if not saved then return end
    local archive = serialOnly and SavedTable(saved.raidCompShares)
    if archive and Readable(archive.version, "number") == 1 and SavedTable(archive.entries) then
        archive.serial = nextSnapshot
        return
    end
    local entries = {}
    for _, record in ipairs(snapshots) do
        if record.link then
            entries[#entries + 1] = { link=record.link, sender=record.sender, count=record.count, payload=record.payload,
                shareID=record.shareID, channel=record.channel, target=record.target, realm=record.realm, regional=record.regional }
        end
    end
    saved.raidCompShares = { version=1, serial=nextSnapshot, entries=entries }
end

local function Remember(snapshot)
    LoadSnapshots()
    if not namespace then namespace = MakeNamespace() end
    -- Persist the counter as well as full links: even a repeated namespace
    -- after reload must never retarget an older link to a different comp.
    if nextSnapshot >= MAX_KEY then return end
    nextSnapshot = nextSnapshot + 1
    if #snapshots >= SNAPSHOT_LIMIT then
        local oldest = table.remove(snapshots, 1)
        if oldest.link then snapshotKeys[oldest.link] = nil end
        snapshotRecords[oldest.snapshot] = nil
    end
    local record = { snapshot=snapshot, sender=snapshot.sender, count=snapshot.count,
        payload=snapshot.payload, link=namespace and LINK .. ":" .. namespace .. ":" .. nextSnapshot or nil,
        shareID=snapshot.shareID, channel=snapshot.channel, target=snapshot.target, realm=cachedRealm, regional=cachedRegional }
    snapshots[#snapshots + 1] = record
    if record.link then snapshotKeys[record.link] = record end
    snapshotRecords[snapshot] = record
    SaveSnapshots()
end

local function SnapshotRecord(snapshot)
    snapshot = Readable(snapshot, "table")
    local record = snapshot and snapshotRecords[snapshot]
    return HonestSnapshot(record) and record or nil
end

function Share:GetSharedLink(snapshot)
    if not enabled then return end
    local record = SnapshotRecord(snapshot)
    return record and record.link or nil
end

function Share:FindSharedLink(link)
    if not enabled then return nil, false end
    link = Readable(link, "string")
    if not link or link ~= LINK and link:sub(1, #LINK + 1) ~= LINK .. ":" then return nil, false end
    if not LinkKey(link) then return nil, true end
    LoadSnapshots()
    local record = snapshotKeys[link]
    return HonestSnapshot(record) and record.snapshot or nil, true
end

function Share:FindAnnouncement(id, sender, channel, target)
    if not enabled then return end
    id, channel = Readable(id, "string"), Readable(channel, "string")
    if not ValidShareID(id) or not ValidChannel(channel) or not PlainName(sender) then return end
    LoadSnapshots()
    for index = #snapshots, 1, -1 do
        local record = snapshots[index]
        if record.shareID == id and record.channel == channel and SameName(record.sender, sender, record.realm, record.regional)
            and (channel ~= "WHISPER" or not target or not record.target or SameName(record.target, target, record.realm, record.regional))
            and HonestSnapshot(record) then return record.snapshot end
    end
end

function Share:ViewSnapshot(snapshot)
    if not enabled then return nil, "Composition sharing is unavailable." end
    local record = SnapshotRecord(snapshot)
    if not record then return nil, "Shared composition is no longer available." end
    return Share.Decode(record.payload)
end

local function Hex(value)
    return (value:gsub(".", function(byte) return string.format("%02X", byte:byte()) end))
end
local function Unhex(value)
    if #value > 240 or #value % 2 ~= 0 or value:find("[^0-9A-F]") then return nil end
    return (value:gsub("..", function(byte) return string.char(tonumber(byte, 16)) end))
end

function Share.Encode(slots)
    slots = Readable(slots, "table")
    if not slots then return nil, FAILURE end
    -- The constructor already owns normalized copies of all supplied slots.
    local normalized = Plan.New(slots).slots
    local records, count = { "RC1;" }, 0
    for index = 1, 40 do
        local member = normalized[index]
        if member then
            records[#records + 1] = index .. "," .. member.class .. "," .. (member.spec or "")
                .. "," .. Hex(member.name or "") .. ";"
            count = count + 1
        end
    end
    if count == 0 then return nil, "No composition to share." end
    local payload = table.concat(records)
    if #payload > LIMIT then return nil, FAILURE end
    return payload, count
end

function Share.Decode(payload)
    payload = Readable(payload, "string")
    if not payload or #payload > LIMIT or payload:sub(1, 4) ~= "RC1;" then return nil, FAILURE end
    local model, count, position = Plan.New(), 0, 5
    while position <= #payload do
        if count >= 40 then return nil, FAILURE end
        local finish = payload:find(";", position, true)
        if not finish or finish - position > 300 then return nil, FAILURE end
        local indexText, class, spec, encoded = payload:sub(position, finish - 1):match("^(%d%d?),([A-Z]+),([a-z_]*),([0-9A-F]*)$")
        local index = indexText and tonumber(indexText)
        if not index or index < 1 or index > 40 or tostring(index) ~= indexText or model.slots[index]
            or not Data.classes[class] or spec ~= "" and (not Data.specs[spec] or Data.specs[spec].class ~= class) then
            return nil, FAILURE
        end
        local name = Unhex(encoded)
        if not name or not model:SetClass(index, class, spec ~= "" and spec or nil) then return nil, FAILURE end
        if name ~= "" then
            model:Rename(index, name)
            -- Plan performs the shared UTF-8 and plain-label validation. Wire
            -- input must already be canonical, never silently lose a bad name.
            if model.slots[index].name ~= name then return nil, FAILURE end
        end
        count, position = count + 1, finish + 1
    end
    if count == 0 then return nil, FAILURE end
    return model:Serialize(), count
end

local function Channel()
    if type(IsInRaid) == "function" and Readable(IsInRaid(HOME), "boolean") == true then return "RAID" end
    if type(IsInGroup) == "function" and Readable(IsInGroup(HOME), "boolean") == true then return "PARTY" end
end

local function Identity(unit)
    local name, realm = UnitFullName(unit)
    name, realm = Readable(name, "string"), Readable(realm, "string")
    if not name then return nil end
    -- Forever's native helper preserves first name + surname. Never authorize
    -- a sender through a shortened first-name alias.
    if NameUtil and type(NameUtil.GetUnmodifiedUnitFullName) == "function" then
        local ok, complete = pcall(NameUtil.GetUnmodifiedUnitFullName, unit)
        complete = ok and Readable(complete, "string") or nil
        if not complete or complete == "" then return nil end
        name = complete
    end
    if not name or name == "" or #name > 128 or name:find("[%c|]") then return nil end
    if realm and (#realm > 96 or realm:find("[%c|]")) then return nil end
    return name:lower(), realm and realm:lower():gsub("%s", "") or ""
end

local function CaptureNames()
    if type(UnitFullName) ~= "function" then return end
    local player, realm = Identity("player")
    if not player then return end
    cachedRealm = realm
    cachedRegional = type(RegionalUniqueNamesEnabled) == "function"
        and Readable(RegionalUniqueNamesEnabled(), "boolean") == true or false
    return player, realm, cachedRegional
end

local function GuildIdentity()
    if type(IsInGuild) ~= "function" or Readable(IsInGuild(), "boolean") ~= true
        or type(GetGuildInfo) ~= "function" then return end
    local guild = Readable(GetGuildInfo("player"), "string")
    return guild and #guild > 0 and #guild <= 160 and not guild:find("[%c|]") and guild or nil
end

local function SenderIdentity(sender, channel)
    sender = Readable(sender, "string")
    if not sender or sender == "" or #sender > 160 or sender:find("[%c|]")
        or type(UnitFullName) ~= "function" then return nil end
    if not ValidChannel(channel) then return nil end
    local player, ownRealm, regional = CaptureNames()
    if not player then return nil end
    local key = sender:lower()
    local function Matches(name, realm)
        if not name then return false end
        -- Regional names include the complete surname and are unique across
        -- internal realms; native chat may append a different routing realm.
        if regional then return (key:match("^(.+)%-[^%-]+$") or key) == name end
        realm = realm ~= "" and realm or ownRealm
        return key == name .. "-" .. realm
            or key == name and realm == ownRealm
    end
    if Matches(player, ownRealm) then return nil end
    if channel == "WHISPER" then return "whisper:" .. key end
    if channel == "GUILD" then
        local guild = GuildIdentity()
        return guild and "guild:" .. guild .. ":" .. key or nil
    end
    if Channel() ~= channel then return nil end
    local size = type(GetNumGroupMembers) == "function" and Readable(GetNumGroupMembers(HOME), "number")
    if not size or size < 1 or size > 40 or size ~= math.floor(size) then return nil end
    local maximum = channel == "RAID" and size or math.min(4, size - 1)
    for index = 1, maximum do
        local unit = (channel == "RAID" and "raid" or "party") .. index
        local member
        if channel == "RAID" and type(UnitInRaid) == "function" then
            member = Readable(UnitInRaid(unit, HOME), "number") ~= nil
        elseif channel == "PARTY" and type(UnitInParty) == "function" then
            member = Readable(UnitInParty(unit, HOME), "boolean") == true
        end
        if member then
            local name, realm = Identity(unit)
            if Matches(name, realm) then return name .. "-" .. (realm ~= "" and realm or ownRealm) end
        end
    end
end

function Share:CanSend(channel, target)
    if not enabled then return false, "Composition sharing is unavailable." end
    if channel == nil then
        channel = Channel()
        if not channel then return false, "Join a party or raid to share a composition." end
    else
        channel = Readable(channel, "string")
        if not ValidChannel(channel) then return false, "Choose a valid sharing destination." end
    end
    if channel == "PARTY" and Channel() ~= "PARTY" then return false, "Join a party to share a composition." end
    if channel == "RAID" and Channel() ~= "RAID" then return false, "Join a raid to share a composition." end
    if channel == "GUILD" and not GuildIdentity() then return false, "Join a guild to share a composition." end
    if channel == "WHISPER" then
        target = PlainName(target)
        if not target then return false, "Enter a player name to whisper." end
        local player, realm, regional = CaptureNames()
        if not player then return false, "Composition sharing is unavailable." end
        if SameName(target, player, realm, regional) then return false, "Choose another player to share with." end
    end
    if not registered or not C_ChatInfo or type(C_ChatInfo.SendAddonMessage) ~= "function"
        or not C_Timer or type(C_Timer.NewTimer) ~= "function" then
        return false, "Composition sharing is unavailable."
    end
    return true
end

local function ClearPending()
    if not pending then return end
    pending, pendingIdentity, pendingTransfer, pendingUntil, pendingSender, pendingPayload, pendingChannel = nil, nil, nil, nil, nil, nil, nil
    Changed()
end
local function Expire()
    if not incoming and not pending then return end
    local now = Now()
    if incoming and now >= incoming.deadline then incoming = nil end
    if pending and now >= pendingUntil then ClearPending() end
end

function Share:IsSending() return sending ~= nil end
function Share:GetPending()
    Expire()
    return pending
end
function Share:TakePending(expected)
    if not pending then return nil, "No shared composition to import." end
    if expected ~= pending then return nil, "Shared composition is no longer available." end
    Expire()
    if not pending then return nil, "Shared composition is no longer available." end
    if Readable(pending.sender, "string") ~= pendingSender or Readable(pending.payload, "string") ~= pendingPayload
        or SenderIdentity(pendingSender, pendingChannel) ~= pendingIdentity then
        ClearPending()
        return nil, "Shared composition is no longer available."
    end
    local slots, count = Share.Decode(pendingPayload)
    ClearPending()
    if not slots then return nil, count end
    return slots
end

function Share:TakeSnapshot(snapshot)
    if not enabled then return nil, "Composition sharing is unavailable." end
    local record = SnapshotRecord(snapshot)
    if not record then return nil, "Shared composition is no longer available." end
    -- Fully validated copies remain usable after their sender leaves. Import
    -- still requires the planner's native replacement confirmation.
    local slots, count = Share.Decode(record.payload)
    if pending == snapshot then ClearPending() end
    if not slots then return nil, count end
    return slots
end

local function OutgoingName()
    local ok, name
    if NameUtil and type(NameUtil.GetUnmodifiedUnitFullName) == "function" then
        ok, name = pcall(NameUtil.GetUnmodifiedUnitFullName, "player")
        name = ok and Readable(name, "string") or nil
    end
    if not name and type(UnitFullName) == "function" then
        ok, name = pcall(UnitFullName, "player")
        name = ok and Readable(name, "string") or nil
    end
    if not name or name == "" or #name > 160 or name:find("[%c|]") then return "You" end
    return name
end

MakeNamespace = function()
    -- A counter alone can retarget an old/copied link in another client or
    -- after Reload UI. Bind it to this own-player identity and first-snapshot
    -- absolute + precise client time; view/lookups never query identity again.
    local identity
    if type(UnitGUID) == "function" then
        local ok, guid = pcall(UnitGUID, "player")
        guid = ok and Readable(guid, "string") or nil
        if guid and #guid <= 64 and guid:match("^[A-Za-z0-9%-]+$") then identity = "g" .. guid end
    end
    if not identity and type(UnitFullName) == "function" then
        local ok, name, realm = pcall(UnitFullName, "player")
        name, realm = ok and Readable(name, "string") or nil, Readable(realm, "string")
        if NameUtil and type(NameUtil.GetUnmodifiedUnitFullName) == "function" then
            local valid, complete = pcall(NameUtil.GetUnmodifiedUnitFullName, "player")
            name = valid and Readable(complete, "string") or nil
        end
        if name and name ~= "" and #name <= 128 and not name:find("[%c|]")
            and realm and #realm <= 96 and not realm:find("[%c|]") then
            identity = "n" .. Hex(name .. "\000" .. realm)
        end
    end
    local clock = GetTimePreciseSec or GetTime
    local absolute = GetServerTime or time
    if not identity or type(clock) ~= "function" or type(absolute) ~= "function" then return nil end
    local clockOK, precise = pcall(clock)
    local absoluteOK, epoch = pcall(absolute)
    precise, epoch = clockOK and Readable(precise, "number") or nil,
        absoluteOK and Readable(epoch, "number") or nil
    if not precise or not epoch or precise ~= precise or epoch ~= epoch
        or precise < 0 or precise > 9007199254 or epoch < 0 or epoch > 9007199254 then return nil end
    return identity .. "." .. string.format("%.0f", math.floor(epoch)) .. "."
        .. string.format("%.0f", math.floor(precise * 1000000))
end

local function Finish(transfer, success)
    if sending ~= transfer then return end
    sending = nil
    if transfer.timer then transfer.timer:Cancel(); transfer.timer = nil end
    local snapshot
    if success then
        snapshot = { sender=transfer.sender, count=transfer.count, payload=transfer.payload,
            shareID=transfer.id, channel=transfer.channel, target=transfer.target, legacy=false }
        Remember(snapshot)
    end
    Changed()
    if success and type(Share.OnShared) == "function" then Share.OnShared(snapshot, true)
    else Message(success and "Composition sent to your group." or FAILURE) end
end

local SendNext
local function Schedule(transfer, delay)
    local ok, timer = pcall(C_Timer.NewTimer, delay, function()
        transfer.timer = nil
        SendNext(transfer)
    end)
    if not ok or not timer then Finish(transfer, false) else transfer.timer = timer end
end
SendNext = function(transfer)
    if sending ~= transfer then return end
    if Now() >= transfer.deadline
        or (transfer.channel == "PARTY" or transfer.channel == "RAID") and Channel() ~= transfer.channel
        or transfer.channel == "GUILD" and GuildIdentity() ~= transfer.guild then Finish(transfer, false); return end
    local text = "1:" .. transfer.id .. ":" .. transfer.index .. ":" .. transfer.total .. ":"
        .. transfer.payload:sub((transfer.index - 1) * CHUNK + 1, transfer.index * CHUNK)
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, transfer.channel, transfer.target)
    result = ok and Readable(result, "number") or nil
    if result == 0 then
        transfer.index, transfer.retries = transfer.index + 1, 0
        if transfer.index > transfer.total then Finish(transfer, true) else Schedule(transfer, .2) end
    elseif (result == 3 or result == 8) and transfer.retries < 8 then
        transfer.retries = transfer.retries + 1
        Schedule(transfer, .4)
    else Finish(transfer, false) end
end

function Share:Send(slots, channel, target)
    if sending then return false, "Sharing is already in progress." end
    local available, reason = self:CanSend(channel, target)
    if not available then return false, reason end
    channel = channel or Channel()
    target = channel == "WHISPER" and PlainName(target) or nil
    local now = Now()
    if now - lastSent < 10 then return false, "Please wait before sharing again." end
    local payload, count = Share.Encode(slots)
    if not payload then return false, count end
    local absolute = GetServerTime or time
    local ok, epoch
    if type(absolute) == "function" then ok, epoch = pcall(absolute) end
    epoch = ok and Readable(epoch, "number") or nil
    if not epoch or epoch ~= epoch or epoch < 1000000000 or epoch > 9999999999 then return false, FAILURE end
    LoadSnapshots()
    if nextSnapshot >= MAX_KEY then return false, FAILURE end
    nextSnapshot = nextSnapshot + 1
    SaveSnapshots(true)
    CaptureNames()
    local transfer = { payload=payload, count=count, channel=channel, target=target, index=1, retries=0,
        total=math.ceil(#payload / CHUNK), id=string.format("%.0f", math.floor(epoch)) .. "." .. nextSnapshot,
        deadline=now + 30, sender=OutgoingName(), guild=channel == "GUILD" and GuildIdentity() or nil }
    if transfer.total > MAX_CHUNKS then return false, FAILURE end
    lastSent, sending = now, transfer
    Changed()
    SendNext(transfer)
    return true
end

local function Receive(prefix, text, channel, sender)
    prefix = Readable(prefix, "string")
    if not registered or prefix ~= PREFIX then return end
    text, channel, sender = Readable(text, "string"), Readable(channel, "string"), Readable(sender, "string")
    if not text or #text > 240 or not PlainName(sender) or not ValidChannel(channel) then return end
    Expire()
    local id, partText, totalText, chunk = text:match("^1:([%d%.]+):(%d%d?):(%d%d?):(.+)$")
    local part, total = tonumber(partText), tonumber(totalText)
    if not ValidShareID(id) or not part or not total
        or part < 1 or total < 1 or part > total or total > MAX_CHUNKS or #chunk > CHUNK then return end
    if pending and sender == pendingSender and id == pendingTransfer and channel == pendingChannel then return end
    if incoming and (incoming.id ~= id or incoming.sender ~= sender or incoming.channel ~= channel) then return end
    if not incoming then
        if Now() - lastReceived < 10 then return end
        local identity = SenderIdentity(sender, channel)
        if not identity then return end
        -- Bound validated receive starts even when a later chunk conflicts or
        -- the completed payload is malformed. Same-buffer packets bypass it.
        lastReceived = Now()
        incoming = { id=id, sender=sender, identity=identity, channel=channel,
            total=total, parts={}, bytes=0, received=0, deadline=Now() + 30 }
    end
    local buffer = incoming
    if buffer.total ~= total then incoming = nil; return end
    local previous = buffer.parts[part]
    if previous then
        if previous ~= chunk then incoming = nil end
        return
    end
    if buffer.bytes + #chunk > LIMIT then incoming = nil; return end
    buffer.parts[part], buffer.bytes, buffer.received = chunk, buffer.bytes + #chunk, buffer.received + 1
    if buffer.received ~= total then return end
    incoming = nil
    if buffer.channel == "GUILD" and SenderIdentity(buffer.sender, buffer.channel) ~= buffer.identity then return end
    local payload = table.concat(buffer.parts)
    local slots, count = Share.Decode(payload)
    if not slots then return end
    pending = { sender=sender, count=count, payload=payload, shareID=id, channel=channel,
        legacy=tonumber(id:match("^(%d+)%.")) < 1000000000 }
    pendingIdentity, pendingTransfer, pendingUntil = buffer.identity, id, Now() + 300
    pendingSender, pendingPayload, pendingChannel = sender, payload, channel
    Remember(pending)
    Changed()
    if type(Share.OnShared) == "function" then Share.OnShared(pending, false)
    else Message("%s shared a raid composition. Open Raid Comp to import it.", sender) end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
    if not enabled then return end
    if event == "CHAT_MSG_ADDON" then Receive(...); return end
    local groupIncoming = incoming and (incoming.channel == "PARTY" or incoming.channel == "RAID")
    local groupSending = sending and (sending.channel == "PARTY" or sending.channel == "RAID")
    local groupPending = pending and (pendingChannel == "PARTY" or pendingChannel == "RAID")
    if not groupIncoming and not groupSending and not groupPending then return end
    if groupIncoming then incoming = nil end
    Expire()
    -- A coalesced leave/join can keep the same PARTY/RAID channel. Never let a
    -- partial transfer continue into a different membership after this event.
    if groupSending then Finish(sending, false) end
    if groupPending and SenderIdentity(pendingSender, pendingChannel) ~= pendingIdentity then ClearPending() end
end)

function Share:SetEnabled(value)
    value = value == true
    if value == enabled then return end
    enabled = value
    if enabled then
        -- Prefix registration does not inspect the roster or send data.
        if not registered and C_ChatInfo and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
            local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
            registered = ok and (Readable(result, "number") == 0 or Readable(result, "number") == 1)
        end
        events:RegisterEvent("CHAT_MSG_ADDON")
        events:RegisterEvent("GROUP_ROSTER_UPDATE")
    else
        events:UnregisterEvent("CHAT_MSG_ADDON")
        events:UnregisterEvent("GROUP_ROSTER_UPDATE")
        local transfer = sending
        sending, incoming = nil, nil
        if transfer and transfer.timer then transfer.timer:Cancel(); transfer.timer = nil end
        -- Completed snapshots stay available the next time the feature is enabled.
        if pending then ClearPending()
        elseif transfer then Changed() end
    end
end

Share:SetEnabled(not (addon.Options and addon.Options.IsFeatureEnabled) or addon.Options:IsFeatureEnabled("raidComp"))
