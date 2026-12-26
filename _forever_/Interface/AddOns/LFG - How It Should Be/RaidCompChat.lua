local addon = LFGEnhanced
local Share, Readable = addon.RaidCompShare, addon.Filters.Readable
local Chat = {}
addon.RaidCompChat = Chat
local enabled, filtersRegistered = false, false

local LINK = "addon:LFGHISBRCCHAT:"
local channels = { PARTY=true, RAID=true, GUILD=true, WHISPER=true }
local events = {
    CHAT_MSG_PARTY = "PARTY", CHAT_MSG_PARTY_LEADER = "PARTY",
    CHAT_MSG_RAID = "RAID", CHAT_MSG_RAID_LEADER = "RAID",
    CHAT_MSG_GUILD = "GUILD", CHAT_MSG_WHISPER = "WHISPER", CHAT_MSG_WHISPER_INFORM = "WHISPER",
}
local function T(text) return addon.Locale.Text(text) end
local function F(text, ...) return addon.Locale.Format(text, ...) end
local function Message(key, ...)
    print("|cffffd100LFG - How It Should Be:|r " .. F(key, ...))
end
local function Name(value)
    value = Readable(value, "string")
    return value and #value > 0 and #value <= 160 and not value:find("[%c|]") and value or nil
end
local function ShareID(value)
    value = Readable(value, "string")
    return value and #value <= 24 and value:match("^%d+%.%d+$") and value or nil
end
local function Hex(value)
    return (value:gsub(".", function(byte) return string.format("%02X", byte:byte()) end))
end
local function Unhex(value)
    if #value > 320 or #value % 2 ~= 0 or value:find("[^0-9A-F]") then return nil end
    return (value:gsub("..", function(byte) return string.char(tonumber(byte, 16)) end))
end
local function Clickable(link)
    return "|cffffd100|H" .. link .. "|h[" .. T("Click") .. "]|h|r"
end
local function LocalNotice(snapshot)
    local link = Share:GetSharedLink(snapshot)
    if link then Message("%s: Here is the raid comp %s", snapshot.sender, Clickable(link))
    else Message("%s shared a raid composition. Open Raid Comp to import it.", snapshot.sender) end
end

function Chat:OnShared(snapshot, own)
    if not enabled then return end
    if not own then
        -- Older senders only emitted a local notice; preserve that path. New
        -- senders announce in normal chat, which the filter below decorates.
        if snapshot.legacy then LocalNotice(snapshot) end
        return
    end
    self.ownSender = Name(snapshot.sender)
    local id, channel = ShareID(snapshot.shareID), Readable(snapshot.channel, "string")
    local target = channel == "WHISPER" and Name(snapshot.target) or nil
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if not id or not self.ownSender or not channels[channel]
        or channel == "WHISPER" and not target or type(send) ~= "function" or not self.ready then
        LocalNotice(snapshot)
        Message("Unable to announce this composition in chat.")
        return
    end
    -- Plain text crosses the server. Native chat filters create client-local
    -- addon hyperlinks; no arbitrary hyperlink is sent through chat.
    local ok, result = pcall(send, F("Here is the raid comp %s", "[LFGRC:" .. id .. "]"), channel, nil, target)
    if not ok or result == false then
        LocalNotice(snapshot)
        Message("Unable to announce this composition in chat.")
    end
end

function Chat:Filter(event, text, sender, ...)
    if not enabled then return end
    text = Readable(text, "string")
    if not text or not text:find("[LFGRC:", 1, true) or #text > 1024 then return end
    local channel, author, target = events[event], Name(sender), ""
    if not channel or not author then return end
    if event == "CHAT_MSG_WHISPER_INFORM" then
        target, author = author, self.ownSender
        if not author then return end
    end
    local first, last, id = text:find("%[LFGRC:(%d+%.%d+)%]")
    if not first or not ShareID(id) then return end
    local link = LINK .. channel .. ":" .. id .. ":" .. Hex(author) .. ":" .. Hex(target)
    return false, text:sub(1, first - 1) .. Clickable(link) .. text:sub(last + 1), sender, ...
end

function Chat:FindLink(link)
    if not enabled then return nil, false end
    link = Readable(link, "string")
    if not link or link:sub(1, #LINK) ~= LINK then return Share:FindSharedLink(link) end
    if #link > 1024 then return nil, true end
    local channel, id, sender, target = link:match("^addon:LFGHISBRCCHAT:([A-Z]+):(%d+%.%d+):([0-9A-F]+):([0-9A-F]*)$")
    if not channel or not channels[channel] or not ShareID(id) then return nil, true end
    sender, target = Unhex(sender), Unhex(target)
    if not Name(sender) or not target or target ~= "" and not Name(target)
        or channel ~= "WHISPER" and target ~= "" then return nil, true end
    return Share:FindAnnouncement(id, sender, channel, target ~= "" and target or nil), true
end

local addFilter = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
local removeFilter = ChatFrameUtil and ChatFrameUtil.RemoveMessageEventFilter or ChatFrame_RemoveMessageEventFilter
local function FilterMessage(_, event, text, sender, ...)
    return Chat:Filter(event, text, sender, ...)
end

function Chat:SetEnabled(value)
    value = value == true
    if value == enabled then return end
    enabled = value
    if enabled and not filtersRegistered and type(addFilter) == "function" then
        for event in pairs(events) do addFilter(event, FilterMessage) end
        filtersRegistered = true
    elseif not enabled and filtersRegistered and type(removeFilter) == "function" then
        for event in pairs(events) do removeFilter(event, FilterMessage) end
        filtersRegistered = false
    end
    self.ready = enabled and filtersRegistered == true
end

Chat:SetEnabled(not (addon.Options and addon.Options.IsFeatureEnabled) or addon.Options:IsFeatureEnabled("raidComp"))
