local _,M=...
local P={cache={},prefix="MUGEPIC1"}
M.Pictures=P
local ABC="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local index={}
for i=1,#ABC do index[ABC:sub(i,i)]=i-1 end
local chunk,maxLength=205,5340
P.limit=128250
function P.estimate(bytes)
    return math.ceil(math.ceil(bytes/chunk)*.36)
end

local function checksum(raw)
    local a,b=1,0
    for i=1,#raw do a=(a+raw:byte(i))%65521 b=(b+a)%65521 end
    return b*65536+a
end

-- The optional lossless image follows the palette preview. The viewer
-- independently validates the checksum, file type, dimensions and size.
function P.parts(s)
    if type(s)~="string" or #s>P.limit then return end
    local pos=s:find(":W",145,true)
    if not pos then return s end
    local ext=s:sub(pos+2)
    local sum,data=ext:match("^(%x%x%x%x%x%x%x%x):([%w_%-]+)$")
    if not sum or #data>122880 or #data<28 or data:sub(1,5)~="UklGR" or checksum(data)~=tonumber(sum,16) then return end
    return s:sub(1,pos-1),"MGV1:"..ext
end

-- MGP1 is a small palette picture. Never interpret a payload as a path,
-- a chat command, executable Lua, a hyperlink or a texture file.
function P.decode(s)
    s=P.parts(s)
    if not s or #s>maxLength or #s<145 then return end
    local check,raw=s:match("^MGP1:(%x%x%x%x%x%x%x%x):(.+)$")
    if not raw then return end
    local w,h,pixels=raw:match("^(%d%d?%d?):(%d%d?%d?):([%w_~%-]+)$")
    w,h=tonumber(w),tonumber(h)
    if not w or w<1 or w>144 or h<1 or h>144 or w*h>5184 or #pixels<=128 then return end
    if checksum(raw)~=tonumber(check,16) then return end
    local colors={}
    for i=1,128,2 do
        local high,low=index[pixels:sub(i,i)],index[pixels:sub(i+1,i+1)]
        if not high or not low then return end
        local c=high*64+low
        colors[ABC:sub((i+1)/2,(i+1)/2)]={math.floor(c/256)/15,math.floor(c/16)%16/15,c%16/15}
    end
    local out,i,count={},129,0
    while i<=#pixels do
        local c,n=pixels:sub(i,i),1
        if c=="~" then
            n=(index[pixels:sub(i+1,i+1)] or -1)+1
            if n<4 then return end
            c=pixels:sub(i+2,i+2)
            i=i+2
        end
        if not colors[c] or count+n>w*h then return end
        count=count+n
        out[#out+1]=c:rep(n)
        i=i+1
    end
    if count==w*h then return {w=w,h=h,colors=colors,data=table.concat(out)} end
end

local function allowed()
    return P.ready and not M.read(C_ChatInfo.InChatMessagingLockdown or InChatMessagingLockdown)
end
local function send(job,packet)
    if not allowed() or #packet>230 or M.invalidRoute(job.peer) then return false end
    local ok,v=pcall(C_ChatInfo.SendAddonMessage,P.prefix,packet,"WHISPER",job.peer)
    if not ok then return false end
    v=M.clean(v)
    local result=Enum and Enum.SendAddonMessageResult
    return v==true or v==(result and result.Success or 0)
end

local function update(j,label)
    j.label=label
    if j.msg then
        j.msg.message="[截图] "..label
        M.invalidate(M.active==j.msg.conversationId)
    end
    if P.onChange then P.onChange(j) end
    if j.done and j.msg then
        local status=M.ui.status
        if M.active==j.msg.conversationId and M.ui.root:IsVisible() then status:SetText("截图 · "..label) end
        if not j.quiet then M.print("截图 · "..label) end
    end
end

local function endJob(j,label,success)
    if P.tx==j then P.tx=nil end
    if P.rx==j then P.rx=nil end
    j.parts,j.wait,j.receiving,j.done=nil,nil,nil,true
    if not success then j.token=nil end
    update(j,label)
end

local function remember(j,own,label)
    local t=M.private(j.peer)
    if not t then return false end
    local active=M.active==t.id and M.ui.root:IsVisible() and not M.ui.dialog:IsShown() and M.offset==0
    local m={sender=own and M.player or j.peer,channel=own and "WHISPER_INFORM" or "WHISPER",
        conversationId=t.id,timestamp=time(),picture=true,selfTell=j.localOnly or nil,isSelf=own,message="[截图] "..label}
    j.msg,j.label=m,label
    local priority=(not own or j.localOnly) and M.Overlay:priority(t,m,active)
    m.notice=priority and true or nil
    m.isUnread=not own and (not active or m.notice or false)
    M.append(t,m)
    P.cache[#P.cache+1]=j
    if #P.cache>12 then
        for i,old in ipairs(P.cache) do
            if old~=P.tx and old~=P.rx then
                old.token,old.wait=nil,nil
                old.msg.message="[截图] 已过期"
                table.remove(P.cache,i)
                break
            end
        end
    end
    if priority then M.Overlay:push(t,m,priority) M.Sound:notify(t,m) end
    M.invalidate(true)
    return true
end

local function matches(j,id,peer)
    return j and j.id==id and M.key(j.peer)==M.key(peer)
end
local serial=0
function P.start(t,token)
    if not t or t.kind~="WHISPER" or M.db.threads[t.id]~=t or t.id~="dm:"..M.key(t.name) then return nil,"请重新选择私聊对象" end

    if not P.decode(token) then return nil,"图片无效，请重新框选" end
    local full=select(2,P.parts(token))~=nil
    if M.remoteRealm(t.name) then return nil,"战网邀请会话不支持发送截图" end
    if M.key(t.name)==M.key(M.player) then
        local own={peer=t.name,token=token,full=full,done=true,localOnly=true}
        local label=full and "本人会话 · 查看原图" or "本人会话 · 查看小图"
        remember(own,true,label)
        M.print("已放入本人会话 · "..(full and "可看原图" or "仅小图"))
        return own
    end
    if P.tx then return nil,"上一张仍在等待接收，可点击气泡取消" end
    if not allowed() then return nil,"当前客户端不支持或暂时限制插件私聊" end
    serial=(serial+1)%65536
    local id=("%04x%04x"):format(time()%65536,(math.floor(GetTime()*100)+serial)%65536)
    local j={id=id,peer=t.name,token=token,full=full,count=math.ceil(#token/chunk),wait=true}
    P.tx=j
    if not send(j,(full and "F" or "O")..id..":"..#token) then P.tx=nil return nil,"游戏拒绝插件私聊，请检查目标与权限" end
    remember(j,true,"已邀请，等待对方接收")
    M.print("已发出截图邀请，等待对方接收")
    C_Timer.After(90,function()
        if P.tx==j and j.wait then endJob(j,"未接收，请确认双方已更新并在线") end
    end)
    return j
end

function P.cancel(j)
    if j and (P.tx==j or P.rx==j or j.wait) then
        send(j,"X"..j.id)
        endJob(j,"已取消")
    end
end

function P.accept(j)
    if not j or not j.wait or j.msg.isSelf or P.rx then return false end
    if not allowed() or not send(j,"R"..j.id) then return false end
    P.rx,j.wait,j.receiving,j.parts,j.got=j,nil,true,{},0
    j.quiet=nil
    update(j,"正在接收")
    C_Timer.After(20+P.estimate(j.len)*1.6,function()
        if P.rx==j then endJob(j,"接收超时，请让对方重发") end
    end)
    return true
end

local function push(j,i)
    if P.tx~=j then return end
    local packet=("D%s%02d:"):format(j.id,i)..j.token:sub((i-1)*chunk+1,i*chunk)
    if not send(j,packet) then endJob(j,"游戏限制了传输，请稍后重试") return end
    if i<j.count then
        if i==1 or i%10==0 then update(j,"发送中 "..i.."/"..j.count) end
        C_Timer.After(.36,function() push(j,i+1) end)
    else
        j.sent=true
        update(j,"等待对方校验")
        C_Timer.After(12,function() if P.tx==j then endJob(j,"未收到完整回执") end end)
    end
end

local nextOffer=0
local function receive(_,_,prefix,msg,channel,peer)
    if M.clean(prefix)~=P.prefix or M.clean(channel)~="WHISPER" then return end
    msg,peer=M.clean(msg),M.clean(peer)
    if type(msg)~="string" or #msg>230 or type(peer)~="string" or #peer>120 or peer=="" or peer:find("[|/%c]") then return end
    local op,id,body=msg:match("^([OFRDKX])(%x%x%x%x%x%x%x%x)(.*)$")
    if not id then return end
    local tx,rx=P.tx,P.rx
    if op=="O" or op=="F" then
        local len=tonumber(body:match("^:(%d%d%d%d?%d?%d?)$"))
        if not len or len<145 or len>(op=="F" and P.limit or maxLength) or GetTime()<nextOffer then return end
        for _,prev in ipairs(P.cache) do
            if not prev.msg.isSelf and matches(prev,id,peer) then return end
        end
        nextOffer=GetTime()+2
        local j={peer=peer,id=id,len=len,full=op=="F",quiet=true,count=math.ceil(len/chunk),wait=true}
        if not remember(j,false,j.full and ((M.Desktop and "接收原图" or "查看小图").." · 约 "..P.estimate(len).." 秒") or "点击接收小图") then return end
        C_Timer.After(90,function() if j.wait then endJob(j,"邀请已过期") end end)
    elseif op=="R" and body=="" and matches(tx,id,peer) and tx.wait then
        tx.wait=nil
        push(tx,1)
    elseif op=="D" and matches(rx,id,peer) then
        local number,data=body:match("^(%d%d%d?):([%w_:~%-]+)$")
        number=tonumber(number)
        if not number or number<1 or number>rx.count or rx.parts[number]
            or #data~=math.min(chunk,rx.len-(number-1)*chunk) then return end
        rx.parts[number]=data
        rx.got=rx.got+1
        if rx.got==rx.count then
            local token=table.concat(rx.parts)
            if not P.decode(token) or rx.full~=(select(2,P.parts(token))~=nil) then endJob(rx,"校验失败，图片未打开") return end
            rx.token=token
            if rx.full and not M.Desktop then rx.token=P.parts(token) end
            endJob(rx,rx.full and M.Desktop and "已收到 · 查看原图" or "点击查看小图",true)
            send(rx,"K"..id)
        elseif rx.got%10==0 then update(rx,"接收中 "..rx.got.."/"..rx.count) end
    elseif op=="K" and body=="" and matches(tx,id,peer) and tx.sent then
        endJob(tx,"已送达 · 点击查看",true)
    elseif op=="X" and body=="" then
        if matches(tx,id,peer) then endJob(tx,"对方已取消") end
        if matches(rx,id,peer) then endJob(rx,"对方已取消") end
        for _,j in ipairs(P.cache) do
            if j.wait and matches(j,id,peer) then endJob(j,"邀请已取消") end
        end
    end
end

function P.init()
    if not C_ChatInfo or type(C_ChatInfo.RegisterAddonMessagePrefix)~="function"
        or type(C_ChatInfo.SendAddonMessage)~="function" then return end
    local r=M.read(C_ChatInfo.RegisterAddonMessagePrefix,P.prefix)
    local e=Enum and Enum.RegisterAddonMessagePrefixResult
    if r~=true and r~=(e and e.Success or 0) and not M.read(C_ChatInfo.IsAddonMessagePrefixRegistered,P.prefix) then return end
    local frame=CreateFrame("Frame")
    local ok,value=pcall(frame.RegisterEvent,frame,"CHAT_MSG_ADDON")
    if not ok or value==false then return end
    frame:SetScript("OnEvent",receive)
    P.ready=true
end
