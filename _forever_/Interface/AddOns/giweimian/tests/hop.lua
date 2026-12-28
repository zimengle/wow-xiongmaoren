-- Run from AddOns in a standalone Lua 5.1 interpreter. No live game calls.
local clock, timers, channels, sends = 100, {}, {}, {}
local function advance(seconds)
    local stop = clock + seconds
    while true do
        local first
        for i, q in ipairs(timers) do
            if q.at <= stop and (not first or q.at < timers[first].at) then first = i end
        end
        if not first then break end
        local q = table.remove(timers, first)
        clock = q.at
        q.fn()
    end
    clock = stop
end
function GetTime() return clock end
function time() return 1800000000 + math.floor(clock) end
date = os.date
C_Timer = { After = function(d, fn) timers[#timers+1] = {at=clock+d, fn=fn} end }
local map, player = 1411, "Test"
C_Map = { GetBestMapForUnit = function() return map end }
function UnitName() return player end
function GetLocale() return "zhCN" end
function GetChannelName(n) return channels[n] or 0 end
function GetChannelList()
    local t = {}
    for name, id in pairs(channels) do
        t[#t+1], t[#t+2], t[#t+3] = id, name, false
    end
    return unpack(t)
end
function JoinTemporaryChannel(n) channels[n] = 5 end
function LeaveChannelByName(n) channels[n] = nil end
function SendAddonMessage(prefix, msg, dist, to)
    assert(prefix == "GIFLY1")
    sends[#sends+1] = {msg=msg, dist=dist, to=to}
    return 0
end
function CreateFrame()
    return {RegisterEvent=function() end, UnregisterEvent=function() end,
        SetScript=function(self,k,v) self[k]=v end}
end
SlashCmdList, DEFAULT_CHAT_FRAME = {}, {AddMessage=function() end}
local gi = {modules={}, L=function(c) return c end, db={layer={on=false, pub=true, pubV=3}}}
GearInsightForever = gi
local function loadPart(dir, name, ns)
    assert(loadfile(dir .. "/" .. name .. ".lua"))(dir, ns)
end
loadPart("GearInsight_Forever", "Layer", gi)
loadPart("GearInsight_Forever", "LayerHop", gi)
loadPart("GearInsight_Forever_LayerUI", "LayerCredit", gi)
loadPart("GearInsight_Forever_LayerUI", "LayerLx", gi)
local ns = {LayerOrb={Start=function() end, Update=function() end}}
for _, k in ipairs({"Core","Layer","LayerGuild","LayerHop","LayerStats","LayerLx","LayerPub"}) do
    loadPart("giweimian", k, ns)
end
local loader = CreateFrame()
local frame = CreateFrame
CreateFrame = function() return loader end
loadPart("giweimian", "Init", ns)
CreateFrame = frame
giweimianDB = {layer={pub=true, autoHelp=false, hopPop=false}}
loader:OnEvent("ADDON_LOADED", "giweimian")
loader:OnEvent("PLAYER_LOGIN")
local ly, h = ns.Layer, ns.LayerHop
local function here(z) ly.cur = {map=map,z=z,conf=2,npcs={}} end
here(10)
assert(ly.SyncPub())
gi.Layer.SyncPub()
assert(channels.GIFM1411, "Disabled GearInsight removed the active giweimian channel")
gi.Layer.OnNotice("NOT_ALLOWED_IN_CHANNEL", "5. GIFM1411")
assert(channels.GIFM1411)
gi.db.layer.on = true
assert(gi.Layer.IsOurChannel("GIFM1411"))
gi.db.layer.on = false
map = 1434
here(10)
assert(ly.SyncPub())
gi.Layer.SyncPub()
assert(channels.GIFM1434 and not channels.GIFM1411)
ly.OnNotice("YOU_LEFT", "GIFM1458")
assert(not ly.PubPaused())
channels.GIFM1434 = nil
ly.OnNotice("YOU_LEFT", "GIFM1434")
assert(ly.PubPaused() and not h.Request())
ly.SetPub(true)
assert(ly.SyncPub())
print("channel ownership OK")

local function peer(name, extra)
    ly.Handle("H|m=1434|z=20|c=2|" .. (extra or "hp=1"), name.."-Realm", "pub")
end
local function reset()
    ly.peers, h.pending, h.ctx, h.round, sends, timers = {}, nil, nil, nil, {}, {}
end
peer("Other", "hp=1|g=1")
peer("Busy", "hc=2")
peer("Help Family")
assert(h.FreeHelpers() == 1)
assert(h.Request() and #sends == 1 and sends[1].dist == "WHISPER")
assert(sends[1].to == "Help Family-Realm")
local msg = sends[1].msg
local request = gi.Layer.Decode(msg)
assert(request.to == "Help" and request.h7 == "0" and request.hp == "1")
assert(not ly.Heartbeat("pub").hp)
ly.DB().helper = false
assert(not ly.Decode(ly.Encode("R", {n="off"})).hp)
ly.DB().helper = true
assert(h.AskLeft("Help Family") == 7200)
ns.LayerStats.AskSave()
h.askedAt = {}
ns.LayerStats.AskRestore()
assert(h.FreeHelpers() == 0 and h.AskLeft("Help Family") == 7200)
assert(not h.Request())
-- Feed the actual outgoing packet into the installed GearInsight helper.
local invited
function InviteUnit(name) invited = name end
gi.Print = function() end
gi.LayerLxBuiltin = {}
gi.db.layer.on, gi.db.layer.autoHelp = true, true
gi.Layer.cur = {map=map,z=20,conf=2,npcs={}}
player = "Help"
gi.Layer.handlers.R(request, "Test", "whisper", "Test-Realm")
assert(gi.LayerHop.popups[request.n])
advance(8)
assert(invited == "Test-Realm" and h.pending)
player, gi.db.layer.on = "Test", false
local claim = gi.Layer.Encode("C", {n=request.n, h="Help"})
ly.Handle(claim, "Help Family-Realm", "whisper")
assert(h.ctx.a["Help Family"])
advance(3)
assert(h.pending and not h.Request())
ly.OnInvite("Help Family")
assert(h.ctx.miss and not ly.lastAccept)
print("direct request, cooldown, GearInsight auto-invite and manual accept OK")

reset()
local send = SendAddonMessage
local attempts = 0
SendAddonMessage = function(...)
    attempts = attempts + 1
    if attempts == 1 then return 7 end
    return send(...)
end
assert(h.Request() and not h.pending.sent)
advance(7)
assert(h.pending.sent and attempts == 2 and sends[1].dist == "CHANNEL")
peer("Late")
advance(1)
assert(h.pending and h.WaitingFor(h.pending) == "Late" and sends[2].dist == "WHISPER")
assert(ly.Decode(sends[2].msg).n == ly.Decode(sends[1].msg).n)
advance(22)
assert(not h.pending and #sends == 2)
reset()
attempts = 0
assert(h.Request())
here(15)
advance(31)
assert(attempts == 1 and not h.pending)
here(10)
SendAddonMessage = send
print("reconnect, late heartbeat and stale request cancellation OK")

reset()
ly.DB().autoHelp = true
for i = 1,5 do
    h.myInvites = {x="Guest"}
    ly.Handle("D|ok=1|n=x|h=Test", "Guest", "whisper")
    ly.Handle("D|ok=1|n=x|h=Test", "Guest", "pub")
end
assert(h.HelpWeek()==5 and ly.Heartbeat("pub").h7 == 5)
peer("Reciprocal", "rb=1")
assert(h.Request() and sends[1].dist == "CHANNEL")
local r = gi.Layer.Decode(sends[1].msg)
assert(r.h7=="5" and r.hp=="1" and r.hn=="5" and not r.rc)
advance(31)
assert(sends[2].dist=="WHISPER" and gi.Layer.Decode(sends[2].msg).rc=="1")
reset()
advance(7*86400+1)
assert(h.HelpWeek()==0 and not ly.Heartbeat("pub").h7)
assert(ns.LayerStats.Pub())
print("confirmed receipts, reciprocal fallback, weekly expiry and diagnostics OK")

local before = ns.LayerStats.Sum()
attempts = 0
SendAddonMessage = function() attempts=attempts+1; return 3 end
assert(h.Request())
advance(8)
local after = ns.LayerStats.Sum()
assert(attempts==4 and not h.pending and h.last.ok==false)
assert(before.r==after.r and before.t==after.t)
SendAddonMessage = send
reset()
local combat = true
function InCombatLockdown() return combat end
map = 1458
assert(ly.SyncPub() and channels.GIFM1434)
combat = false
ly._ev:OnEvent("PLAYER_REGEN_ENABLED")
assert(not channels.GIFM1434 and channels.GIFM1458)
map = 1434
assert(ly.SyncPub())
print("permanent transport failure and deferred combat cleanup OK")

reset()
-- Same tick, same ID, distinct recipients, single timeout and no cross-round receipts.
before = ns.LayerStats.Sum()
peer("A")
peer("B")
peer("C")
ly.Handle("H|m=1434|z=10|c=2|hp=1", "Same-Realm", "pub")
assert(h.Request() and #sends==3 and #h.pending.names==3 and not h.pending.helper)
local asked = {}
for _, out in ipairs(sends) do
    local req=ly.Decode(out.msg)
    assert(out.dist=="WHISPER" and req.n==h.pending.n and req.z=="20")
    assert(out.to==req.to.."-Realm" and not asked[req.to])
    assert(h.AskLeft(req.to)==7200)
    asked[req.to]=true
end
assert(asked.A and asked.B and asked.C and #h.round.ns==1)
advance(29)
assert(h.pending and not h.Request())
advance(1)
after=ns.LayerStats.Sum()
assert(not h.pending and #sends==3 and after.r-before.r==1 and after.t-before.t==1)
peer("D")
assert(h.Request() and #sends==4 and sends[4].to=="D-Realm")
assert(not h.round.to["A-Realm"])
print("immediate three-way batch, one timeout and isolated rounds OK")

reset()
for i=1,5 do peer("Batch"..i) end
assert(h.Request() and #sends==4 and sends[1].dist=="CHANNEL")
for i=2,4 do
    assert(sends[i].dist=="WHISPER" and ly.Decode(sends[i].msg).n==ly.Decode(sends[1].msg).n)
end
advance(5)
assert(#sends==4 and #h.pending.names==3 and #h.round.ns==1)
assert(not h.Supplement(h.pending))
advance(25)
assert(not h.pending and #sends==4)
print("same-tick broadcast and three direct requests share one deadline OK")

reset()
peer("Retry")
peer("Claim")
local retries=0
SendAddonMessage=function(prefix, msg, dist, to)
    if to=="Retry-Realm" then retries=retries+1; return 3 end
    return send(prefix, msg, dist, to)
end
assert(h.Request() and #sends==1 and retries==1)
assert(h.AskLeft("Retry")==0 and h.AskLeft("Claim")>0)
ly.Handle("C|n="..h.pending.n.."|h=Claim", "Claim-Realm", "whisper")
advance(8)
assert(retries==1 and h.pending.claimed=="Claim")
SendAddonMessage=send
print("per-recipient retry and stop on claim OK")

reset()
peer("Left")
peer("Right")
ly.Handle("H|m=1434|z=30|c=2|hp=1", "Outside-Realm", "pub")
assert(h.AskChain(ly.Peers("pub"),nil,20))
assert(#sends==2 and h.pending.z==20 and h.AskLeft("Outside")==0)
assert(ly.Decode(sends[1].msg).n==ly.Decode(sends[2].msg).n)
print("target layer filtering OK")

-- A claim from one player cancels another client's queued automatic invite.
local one, two=gi.Layer.Decode(sends[1].msg),gi.Layer.Decode(sends[2].msg)
player, gi.db.layer.on, invited=two.to,true,nil
gi.Layer.handlers.R(two, "Test", "whisper", "Test-Realm")
assert(gi.LayerHop.popups[one.n])
gi.Layer.handlers.C({n=one.n,h=one.to},one.to,"pub")
advance(8)
assert(not gi.LayerHop.popups[one.n] and not invited)
player, gi.db.layer.on="Test",false
print("GearInsight cancels a pending parallel invitation on another helper's claim OK")

reset()
for i=1,4 do peer("Card"..i) end
local card={key=20,list=ly.Peers("pub"),far={}}
assert(h.AskChain(card.list,card.far,card.key) and #sends==4)
h.pending.cardKey=card.key
assert(not h.Supplement(h.pending))
assert(not ns.LayerPub.CardState(card,"pending"))
advance(30)
assert(not h.pending and #sends==4)
reset()
assert(h.Request() and #sends==1)
advance(2)
for i=1,4 do peer("Quick"..i) end
ly.OnInvite("Quick2")
advance(8)
assert(h.pending and #sends==1 and h.WaitingFor(h.pending)=="Quick2")
print("immediate card action and early real invitation suppress automatic supplement OK")

reset()
local inGroup = false
function IsInGroup() return inGroup end
function IsInGuild() return true end
function UnitIsGroupLeader(u) return u=="party1" end
function GetUnitName(u) return u=="party1" and "Leader" or player end
ly.DB().autoLeave=false
peer("Leader")
peer("Second")
peer("Third")
peer("Fourth")
before = ns.LayerStats.Sum()
assert(h.Request() and #sends==5 and sends[1].dist=="GUILD" and sends[2].dist=="CHANNEL")
assert(sends[1].msg==sends[2].msg)
ly.Handle("C|h=Leader|n="..h.pending.n, "Leader", "pub")
assert(h.pending.helper=="Leader")
advance(12)
ly.OnInvite("Leader")
inGroup=true
ly._ev:OnEvent("GROUP_ROSTER_UPDATE")
assert(h.pending.joinedAt)
here(20)
advance(32)
after=ns.LayerStats.Sum()
assert(not h.pending and h.ctx.res=="o" and #sends==5)
assert(after.r-before.r==1 and after.o-before.o==1 and after.i-before.i==1)
print("one count for dual broadcast, delayed invitation, group join and confirmed move OK")

reset()
inGroup=false
here(10)
h.recent={}
h.askedAt.Leader=nil
peer("Leader")
peer("Rival")
peer("Backup")
assert(h.Request() and #sends==3)
local id=h.pending.n
ly.Handle("C|n="..id.."|h=Rival", "Rival-Realm", "whisper")
ly.Handle("C|n="..id.."|h=Backup", "Backup-Realm", "pub")
assert(h.pending.helper=="Rival")
ly.OnInvite("Leader")
assert(h.pending.helper=="Leader" and not ly.lastAccept)
inGroup=true
ly._ev:OnEvent("GROUP_ROSTER_UPDATE")
here(20)
advance(31)
assert(h.ctx.res=="o" and h.round.who=="Leader")
local replies=0
for _, packet in ipairs(ly._queue) do
    local d=ly.Decode(packet[2])
    if d.kind=="D" and d.n==id then
        assert(d.h=="Leader" and d.ok=="1" and not d.ns)
        if packet[1]:match("^WHISPER:") then replies=replies+1 end
    end
end
assert(replies==3)
print("competing claims and actual leader receipt for all three OK")

-- The first guest can accept before the remaining timers fire.
reset()
here(10)
local guests, invites, leader, raid = {}, {}, true, false
function UnitName(u)
    if u=="player" then return player end
    return guests[tonumber(u:match("^party(%d+)$") or u:match("^raid(%d+)$"))]
end
function GetNumGroupMembers() return #guests+1 end
function UnitIsGroupLeader(u) return u=="player" and leader end
function IsInRaid() return raid end
local function roster(...)
    guests={...}
    inGroup=#guests>0
    ly._ev:OnEvent("GROUP_ROSTER_UPDATE")
end
local function incoming(n, name)
    ly.Handle("R|m=1434|f=20|z=10|n="..n,name.."-Realm","pub")
end
function InviteUnit(name)
    invites[#invites+1]=name
    if #invites==1 then roster(ly.Short(name)) end
end
roster()
ly.DB().autoHelp=true
before=ns.LayerStats.Sum()
incoming("a1","First")
incoming("a2","Second")
incoming("a3","Third")
incoming("duplicate","First")
incoming("claimed","Taken")
ly.Handle("C|n=claimed|h=Other","Other-Realm","pub")
advance(4)
assert(#invites==3 and #sends==3 and inGroup)
local unique={}
for i,name in ipairs(invites) do
    local c=ly.Decode(sends[i].msg)
    assert(c.kind=="C" and sends[i].to==name and h.myInvites[c.n]==ly.Short(name))
    assert(not unique[name])
    unique[name]=true
end
assert(unique["First-Realm"] and unique["Second-Realm"] and unique["Third-Realm"])
incoming("a4","Fourth")
incoming("a5","Fifth")
advance(4)
assert(#invites==4 and ns.LayerStats.Sum().a-before.a==4)
assert(h.InviteRoom()==0 and not ly.Heartbeat("pub").hp)
local receipt=ly.Decode(sends[2].msg)
ly.Handle("D|ok=0|h=Other|n="..receipt.n,invites[2],"whisper")
assert(not h.myInvites[receipt.n] and not ly.invited[ly.Short(invites[2])])
incoming("a6","Replacement")
advance(4)
assert(#invites==5 and invites[5]=="Replacement-Realm")
print("parallel auto-invites, fast join, deduplication, claim, slot limit and release OK")

-- Ordinary groups, non-leaders, raids and old invites cannot start a new auto batch.
h.helped={}
local first=guests[1]
roster(first,ly.Short(invites[3]),ly.Short(invites[4]),"Unrelated")
assert(h.InviteRoom()==0)
roster(first,"Unrelated")
assert(h.InviteRoom()>0)
incoming("b1","Ordinary")
assert(not h.popups.b1)
roster(first)
leader=false
incoming("b2","Follower")
assert(not h.popups.b2)
leader,raid=true,true
incoming("b3","Raid")
assert(not h.popups.b3)
raid=false
incoming("b5","LostLead")
assert(h.popups.b5)
leader=false
advance(4)
assert(not h.popups.b5 and #invites==5)
leader=true
advance(31)
incoming("b4","LateGuest")
advance(4)
assert(#invites==5 and not next(ly.invited))
print("ordinary party, leader, raid and expired batch protections OK")

-- Manual batch uses the same live requests for the orb and popup.
reset()
roster()
ly.DB().autoHelp=false
ly.DB().hopPop=true
loadPart("giweimian","LayerOrb",ns)
local orb=ns.LayerOrb
orb.Update=function() end
local function widget()
    local w={shown=true, Show=function(self) self.shown=true end, Hide=function(self) self.shown=false end,
        IsShown=function(self) return self.shown end, SetShown=function(self,v) self.shown=v end,
        SetScript=function(self,k,fn) self[k]=fn end,
        SetText=function(self,v) self.textValue=v end, GetStringWidth=function() return 300 end,
        CreateFontString=widget}
    return setmetatable(w,{__index=function() return function() end end})
end
CreateFrame=widget
ns.Button=function(_,_,_,_,fn) local w=widget(); w.click=fn; return w end
invites={}
function InviteUnit(name)
    if name=="Fail-Realm" then return false end
    invites[#invites+1]=name
end
before=ns.LayerStats.Sum()
incoming("m1","ManualOne")
incoming("m2","ManualTwo")
incoming("m3","Fail")
advance(5)
local pop=h._pop()
assert(pop and pop.batch:IsShown() and orb.Asks()==3)
GameTooltip=widget()
pop.batch:OnEnter()
assert(GameTooltip.textValue:find("ManualOne") and GameTooltip.textValue:find("ManualTwo"))
pop.batch:OnLeave()
assert(not GameTooltip:IsShown())
assert(pop.batch.click() and #invites==2 and #sends==2 and not h.myInvites.m3)
assert(not pop:IsShown() and orb.Asks()==0)
incoming("m4","OrbOne")
incoming("m5","OrbTwo")
advance(5)
assert(orb.Asks()==2 and orb.Click(nil,"LeftButton")=="invite")
assert(#invites==4 and #sends==4 and ns.LayerStats.Sum().c-before.c==4)
assert(orb.Pulling():find("OrbOne") and orb.Pulling():find("ManualOne"))
assert(not orb.Invite())
print("popup and orb invite a batch in one click, failed invite does not claim OK")

advance(31)
assert(not orb.Pulling() and h.InviteRoom()==4)
for i=1,6 do incoming("multi"..i,"Guest"..i) end
advance(5)
local selected=pop.n
assert(orb.Asks()==4 and pop.batch.click())
assert(#invites==8 and h.myInvites[selected].."-Realm"==invites[5] and orb.Asks()==0)
assert(not orb.Invite())
print("manual batch respects available slots and keeps the visible guest first OK")
