local _,M=...
-- Character whispers and verified cross-realm Battle.net game data only. Never send these packets
-- through the public channel, normal chat or Blizzard's active edit box.
local G={prefix="MUGEGRP1",limit=16}
M.Groups=G
local queue,assembly,seen={},{},{}
local busy,open=false,0
local ring,cursor={},0

function G.validPlayer(n)
    return type(n)=="string" and #n>0 and #n<=96 and not n:find("[:#|/%c%[%]]")
        and not n:match("^%s") and not n:match("%s$") and not M.invalidRoute(n)
end

function G.nonce()
    local d=M.db
    d.groupSerial=((d.groupSerial or 0)+1)%16777216
    return ("%08x%06x"):format(time()%4294967296,d.groupSerial)
end
function G.available()
    return G.ready and not M.read(C_ChatInfo.InChatMessagingLockdown or InChatMessagingLockdown)
end

local function dispatch(to,packet)
    if not G.available() then return false end
    local ok,r
    if M.remoteRealm(to) then
        local id=M.bnetDestination(to)
        if not id then return false end
        ok,r=pcall(C_BattleNet.SendGameData,id,G.prefix,packet)
    else
        ok,r=pcall(C_ChatInfo.SendAddonMessage,G.prefix,packet,"WHISPER",to)
    end
    if not ok then return false end
    r=M.clean(r)
    local codes=Enum and Enum.SendAddonMessageResult
    return r==true or r==(codes and codes.Success or 0)
end

-- One ordered, bounded queue. Check current membership again on every
-- delayed fragment so a removed member cannot receive queued messages.
local function pump()
    local item=queue[1]
    if not item then busy=false return end
    busy=true
    local valid=not item.guard or item.guard()
    local ok=valid and dispatch(item.to,item.parts[item.i])
    if ok then item.i=item.i+1 end
    if not ok or item.i>#item.parts then
        table.remove(queue,1)
        if ok and item.submitted then item.submitted() end
        if valid and not ok then
            item.failed=true
            if item.fail then item.fail() end
        end
    end
    C_Timer.After(.22,pump)
end

function G.post(to,op,id,data,guard,fail,submitted)
    to=M.fullCharacter(to)
    if not G.available() or not G.validPlayer(to) or M.key(to)==M.key(M.player)
        or #queue>=96 or #data>1800 or data:find("[%c]") then return false end
    local parts={}
    local first=1
    while first<=#data do
        local last=math.min(first+184,#data)
        while last>first and last<#data and data:byte(last+1)>=128 and data:byte(last+1)<192 do last=last-1 end
        if last==first and last<#data then return false end
        parts[#parts+1]=data:sub(first,last)
        first=last+1
    end
    if #parts==0 then return false end
    local tag=op..id..":"..G.nonce()..":"
    for i,part in ipairs(parts) do parts[i]=tag..i.."/"..#parts..":"..part end
    local item={to=to,parts=parts,i=1,guard=guard,fail=fail,submitted=submitted}
    queue[#queue+1]=item
    if not busy then pump() end
    return not item.failed
end

local function receive(_,event,prefix,msg,kind,sender)
    if M.clean(prefix)~=G.prefix then return end
    sender,msg=M.clean(sender),M.clean(msg)
    if event=="BN_CHAT_MSG_ADDON" then
        sender=M.bnetSender(sender)
    elseif M.clean(kind)~="WHISPER" or M.remoteRealm(sender) then return
    else sender=M.fullCharacter(sender) end
    if not G.validPlayer(sender) or M.key(sender)==M.key(M.player) or type(msg)~="string"
        or #msg>228 or msg:find("[%c]") then return end
    local op,id,seq,i,n,part=msg:match("^([A-Z])(%x+):(%x+):(%d%d?)/(%d%d?):(.+)$")
    if not id or #id~=14 or #seq~=14 or #part>185 then return end
    i,n=tonumber(i),tonumber(n)
    if i<1 or n>10 or i>n then return end
    local key=M.key(sender)..":"..op..id..seq
    if seen[key] then return end
    local job=assembly[key]
    if not job then
        if open>=32 then return end
        job={parts={},count=0,n=n}
        assembly[key]=job
        open=open+1
        C_Timer.After(12,function()
            if assembly[key]==job then assembly[key]=nil open=open-1 end
        end)
    end
    if job.n~=n or job.parts[i] then return end
    job.parts[i]=part
    job.count=job.count+1
    if job.count<n then return end
    local body=table.concat(job.parts)
    assembly[key]=nil
    open=open-1
    if #body>1800 then return end
    cursor=cursor%512+1
    if ring[cursor] then seen[ring[cursor]]=nil end
    seen[key],ring[cursor]=true,key
    G.receive(sender,op,id,body)
end

function G.init()
    if not C_ChatInfo or type(C_ChatInfo.RegisterAddonMessagePrefix)~="function"
        or type(C_ChatInfo.SendAddonMessage)~="function" then return end
    local r=M.read(C_ChatInfo.RegisterAddonMessagePrefix,G.prefix)
    local codes=Enum and Enum.RegisterAddonMessagePrefixResult
    if r~=true and r~=(codes and codes.Success or 0)
        and not M.read(C_ChatInfo.IsAddonMessagePrefixRegistered,G.prefix) then return end
    local f=CreateFrame("Frame")
    local ok,value=pcall(f.RegisterEvent,f,"CHAT_MSG_ADDON")
    if not ok or value==false then return end
    if C_BattleNet and type(C_BattleNet.SendGameData)=="function" and type(C_BattleNet.GetGameAccountInfoByID)=="function" then
        local registered,accepted=pcall(f.RegisterEvent,f,"BN_CHAT_MSG_ADDON")
        G.bnReady=registered and accepted~=false
    end
    f:SetScript("OnEvent",receive)
    G.ready=true
end
