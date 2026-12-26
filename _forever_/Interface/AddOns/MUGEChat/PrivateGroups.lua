local _,M=...
local G,u=M.Groups,M.ui
G.unsent={}
local pending,waiting,refresh,invited,leaving={},{},{},{},{}
local function key(name) return M.key(name) end
local function uid(owner,id) return "gp:"..key(owner).."/"..id end
local function lookup(owner,id) return M.db.threads[uid(owner,id)] end
local function stamp(v) return v and #v==14 and v:match("^%x+$") end
local function validText(v)
    return v and #v<=255 and v:find("%S") and not v:find("[%c]") and not v:match("^%s*/")
end
function G.active(t)
    return t and t.kind=="GROUP" and t.group and not t.group.closed and M.db.threads[t.id]==t
end
function G.owner(t) return G.active(t) and key(t.group.owner)==key(M.player) end
function G.names(t)
    local names={}
    for _,name in pairs(t.group.members) do names[#names+1]=name end
    table.sort(names,function(a,b)
        if key(a)==key(b) then return false end
        if key(a)==key(t.group.owner) then return true end
        if key(b)==key(t.group.owner) then return false end
        return a<b
    end)
    return names
end
local function tip(t,text)
    if t==M.current() and u.root:IsVisible() then u.status:SetText(text)
    else M.print(text) end
end
local function record(t,sender,body,own,invite,system)
    local active=M.active==t.id and u.root:IsVisible()
    local watching=active and not M.autoCompact and not u.dialog:IsShown() and M.mode~="stars"
        and u.find:GetText()=="" and M.offset==0 and (M.scrollPixels or 0)==0
    local person=M.units[key(sender)]
    local m={sender=sender,channel=t.kind,conversationId=t.id,timestamp=time(),message=body,isSelf=own,
        senderClass=person and person.class,senderLevel=person and person.level,groupInvite=invite,
        system=system,mention=not own and not system and M.Overlay:mentions(body)}
    local priority=not own and not system and M.Overlay:priority(t,m,watching)
    m.notice=priority and true or nil
    m.isUnread=not own and not system and (m.notice or not watching) or false
    M.append(t,m)
    if priority then M.Overlay:push(t,m,priority) M.Sound:notify(t,m) end
    if active and M.offset>0 then M.offset=M.offset+1 end
    M.invalidate(active,true)
    return m
end
local function notice(t,body) record(t,"群通知",body,false,nil,true) end
local function start(owner,id,title,ticket)
    local t=M.thread(uid(owner,id),title,"GROUP")
    if not t then return end
    t.name,t.icon,t.desc=title,"party","邀请制群聊"
    t.group={owner=owner,id=id,ticket=ticket,rev=0,members={},tickets={},offers={}}
    if t.notifyRule==nil then t.notifyRule=1 end
    t.recent=time()
    return t
end
function G.create(title)
    if not M.validGroupTitle(title) then return nil,"请填写群名，最多 16 个汉字" end
    if not G.available() then return nil,"游戏暂不能发送插件私聊" end
    if not M.Dock:canSwitch(nil) then return nil,"请先处理原生输入框的草稿" end
    local id=G.nonce()
    while lookup(M.player,id) do id=G.nonce() end
    local t=start(M.player,id,title,G.nonce())
    if not t then return nil,"会话已满" end
    t.group.members[key(M.player)]=M.player
    t.group.rev=1
    notice(t,"群聊已创建，点右上角 ＋ 邀请好友")
    return t
end

local function toMember(t,k,op,body)
    local g=t.group
    local ticket,name=g.tickets[k],g.members[k]
    if not ticket or not name then return false end
    return G.post(name,op,g.id,ticket..":"..body,function()
        return G.owner(t) and g==t.group and g.tickets[k]==ticket and g.members[k]~=nil
    end,function() tip(t,"群消息发送受限，请稍后重试") end)
end
local function sync(t,only)
    local g=t.group
    local list=G.names(t)
    local base=g.rev..":"..t.name..":"
    local body=base..table.concat(list,"/")
    local ok=true
    for k in pairs(g.tickets) do
        if not only or only==k then
            local payload=body
            local member=g.members[k]
            if M.remoteRealm(member) then
                local names={}
                for i,name in ipairs(list) do names[i]=M.nameForMember(name,member) end
                payload=base..table.concat(names,"/")
            end
            if not toMember(t,k,"S",payload) then ok=false end
        end
    end
    M.invalidate(true,true)
    return ok
end
local function request(t,op,arg,fail)
    local g=t.group
    return G.post(g.owner,op,g.id,g.ticket..":"..arg,function()
        return G.active(t) and t.group==g
    end,fail)
end
function G.refresh(t,force)
    if not G.active(t) or G.owner(t) or not G.available() then return end
    if not force and refresh[t.id] and GetTime()-refresh[t.id]<30 then return end
    refresh[t.id]=GetTime()
    request(t,"Q","1")
end

-- A delivery receipt is not acceptance. It only acknowledges a card
-- already appended on the recipient's client. Older clients can still join.
local function delivery(t,offer,code)
    if not offer or not offer.player then return end
    if offer.seq then G.updateDelivery(t,offer.player,offer.seq,code) end
    local k=key(offer.by)
    if k~=key(M.player) and t.group.tickets[k] then
        toMember(t,k,"H",code..":"..offer.player)
    end
end

local function issue(t,player,by)
    local g=t.group
    local who=key(player)
    if g.members[who] then return false,"对方已在群内" end
    if #G.names(t)>=G.limit then return false,"群人数已满" end
    local count=0
    for k,offer in pairs(g.offers) do
        if offer.expires<=time() then g.offers[k]=nil else count=count+1 end
    end
    local previous=g.offers[who]
    if previous and previous.expires-time()>86390 then return false,"邀请刚刚发出，请等待对方确认" end
    if count>=32 and not previous then return false,"待确认邀请过多" end
    local offer={ticket=G.nonce(),by=by,player=player,expires=time()+86400}
    offer.seq=G.track(t,player,offer.expires,record)
    g.offers[who]=offer
    local data=offer.ticket..":"..offer.expires..":"..M.nameForMember(by,player)..":"..t.name
    local function failed()
        if g.offers[who]==offer then g.offers[who]=nil delivery(t,offer,"failed") end
        tip(t,"邀请未发出，请确认对方在线")
    end
    if not G.post(player,"I",g.id,data,function()
        return G.owner(t) and g.offers[who]==offer and g.members[key(by)]~=nil
    end,failed,function()
        delivery(t,offer,"waiting")
    end) then
        if g.offers[who]==offer then delivery(t,offer,"failed") end
        g.offers[who]=previous
        return false,"游戏暂时无法发送邀请"
    end
    return true,"邀请已提交 · 私聊查看送达状态"
end
function G.invite(t,name)
    if not G.active(t) or not G.validPlayer(name) or not G.available() then return false,"请检查群聊和角色全名" end
    if t.group.members[key(name)] then return false,"对方已在群内" end
    if M.remoteRealm(name) or M.remoteRealm(t.group.owner) then
        if not G.owner(t) then return false,"战网专用通道请由群主直接邀请" end
        if not M.bnetDestination(name) then return false,"请先确认战网好友在线和当前角色" end
    end
    if G.owner(t) then return issue(t,name,M.player) end
    local seq=G.track(t,name,time()+86400,record)
    if seq then G.updateDelivery(t,name,seq,"relay") end
    local function failed() if seq then G.updateDelivery(t,name,seq,"failed") end end
    if not request(t,"F",name,failed) then failed() return false,"邀请未发出" end
    return true,"已请群主转交邀请，群主需在线"
end

local function findCard(owner,id,ticket)
    local t=M.db.threads["dm:"..key(owner)]
    if not t then return end
    for i=#t.messages,1,-1 do
        local m=t.messages[i]
        local inv=m.groupInvite
        if inv and inv.id==id and inv.ticket==ticket and key(inv.owner)==key(owner) then return m end
    end
end
function G.answer(m,join)
    local inv=m and m.groupInvite
    if not inv or findCard(inv.owner,inv.id,inv.ticket)~=m or inv.state or inv.expires<=time()
        or inv.recipient~=key(M.player) or G.active(lookup(inv.owner,inv.id)) then return false,"邀请已失效或已经加入" end
    if join and waiting[inv] then return false,"正在等待群主确认" end
    if not G.post(inv.owner,join and "A" or "D",inv.id,inv.ticket) then return false,"暂时无法回复群主" end
    if not join then
        waiting[inv]=nil
        inv.state="已拒绝"
        M.invalidate(true)
        return true
    end
    inv.accepted=true
    local token={}
    waiting[inv]=token
    C_Timer.After(18,function()
        if waiting[inv]~=token then return end
        waiting[inv]=nil
        if u.dialog.invite==inv and u.dialog:IsShown() then u.dialog.heading:SetText("未收到确认，请稍后重试")
        else M.print("未收到群主确认，可重新点击邀请卡") end
    end)
    return true
end

local function state(peer,id,data)
    local ticket,rev,title,list=data:match("^(%x+):(%d+):([^:]+):(.+)$")
    rev=tonumber(rev)
    if not stamp(ticket) or not rev or rev<1 or rev>2147483647 or not M.validGroupTitle(title) then return end
    local members,count={},0
    for name in list:gmatch("[^/]+") do
        if not G.validPlayer(name) or members[key(name)] then return end
        count=count+1
        if count>G.limit then return end
        members[key(name)]=name
    end
    if not members[key(peer)] or not members[key(M.player)] then return end
    local t=lookup(peer,id)
    local inv
    if G.active(t) then
        if t.group.ticket~=ticket or rev<t.group.rev then return end
    else
        local m=findCard(peer,id,ticket)
        inv=m and m.groupInvite
        if not inv or inv.state or not inv.accepted or inv.recipient~=key(M.player) then return end
        t=start(peer,id,title,ticket)
        if not t then M.print("会话已满，请腾出空间后重试") return end
        waiting[inv]=nil
        inv.state="已加入"
    end
    local g=t.group
    if t.name~=title then notice(t,"群名改为「"..title.."」") end
    t.name,g.rev,g.members=title,rev,members
    if inv then
        notice(t,"已加入「"..title.."」")
        if u.dialog.invite==inv and u.dialog:IsShown() and not M.db.hidden and M.select(t.id,"chat") then
            M.focusInput()
        else M.print("已加入「"..title.."」，可从聊天列表打开") end
    end
    M.invalidate(true,true)
end

local function close(t,reason)
    t.group.closed=reason
    t.group.offers,t.group.tickets,t.group.members={},{},{}
    pending[t.id],G.unsent[t.id]=nil,nil
    M.Overlay:clear(t.id)
    notice(t,reason.."，本地记录已保留")
end
local function remove(t,k)
    local g=t.group
    local name,gone=g.members[k],g.tickets[k]
    if not name or not gone then return false end
    g.members[k],g.tickets[k]=nil,nil
    for to,offer in pairs(g.offers) do if key(offer.by)==k then g.offers[to]=nil end end
    g.rev=g.rev+1
    G.post(name,"X",g.id,gone)
    sync(t)
    notice(t,name.." 已离开群聊")
    return true
end
function G.kick(t,name)
    if not G.owner(t) or not G.available() then return false end
    return remove(t,key(name))
end
function G.leave(t)
    if not G.active(t) or not G.available() then return false end
    local g=t.group
    if G.owner(t) then
        for k,ticket in pairs(g.tickets) do G.post(g.members[k],"X",g.id,ticket) end
        close(t,"群聊已解散")
    else
        if leaving[t] or not G.post(g.owner,"L",g.id,g.ticket) then return false end
        leaving[t]=true
        tip(t,"等待群主确认退出")
        C_Timer.After(16,function()
            if leaving[t] then
                leaving[t]=nil
                tip(t,"退出未确认，请在群主在线时重试")
            end
        end)
    end
    return true
end
function G.rename(t,title)
    if not G.owner(t) or not G.available() or not M.validGroupTitle(title) then return false end
    t.name=title
    t.group.rev=t.group.rev+1
    notice(t,"群名改为「"..title.."」")
    sync(t)
    return true
end

local function broadcast(t,author,req,text)
    local all=true
    for k in pairs(t.group.tickets) do
        if not toMember(t,k,"B",req..":"..M.nameForMember(author,t.group.members[k])..":"..text) then all=false end
    end
    record(t,author,text,key(author)==key(M.player))
    if not all then tip(t,"部分成员未能投递，请稍后核对") end
end
function G.send(t,text)
    if not G.active(t) or leaving[t] then return false,"已退出或正在退出群聊" end
    if not validText(text) or not G.available() then return false,"群聊暂时不可用，草稿已保留" end
    if pending[t.id] then return false,"上一条仍在等待群主回执" end
    if G.unsent[t.id] then return false,"请在群聊管理取回未确认消息" end
    local req=G.nonce()
    if G.owner(t) then broadcast(t,M.player,req,text) return true end
    local p={text=text,req=req}
    pending[t.id]=p
    if not request(t,"T",req..":"..text) then pending[t.id]=nil return false,"群聊发送受限" end
    C_Timer.After(18,function()
        if pending[t.id]~=p then return end
        pending[t.id]=nil
        G.unsent[t.id]=text
        if M.current()==t and u.input:GetText()=="" then u.input:SetText(text) G.unsent[t.id]=nil
        elseif M.current()~=t and not M.drafts[t.id] then M.drafts[t.id]=text G.unsent[t.id]=nil end
        tip(t,"未收到群主回执，发送前请核对记录")
    end)
    return true,"正在等待群主回执"
end

local function accept(t,peer,ticket)
    local g,k=t.group,key(peer)
    if g.tickets[k]==ticket then sync(t,k) return end
    local offer=g.offers[k]
    if not offer or offer.ticket~=ticket or offer.expires<=time() or not g.members[key(offer.by)]
        or g.members[k] or #G.names(t)>=G.limit then return end
    g.offers[k]=nil
    g.members[k],g.tickets[k],g.rev=peer,ticket,g.rev+1
    if not sync(t,k) then
        g.members[k],g.tickets[k],g.offers[k]=nil,nil,offer
        return
    end
    for other in pairs(g.tickets) do if other~=k then sync(t,other) end end
    delivery(t,offer,"joined")
    notice(t,peer.." 加入了群聊")
    tip(t,peer.." 已加入")
end

function G.receive(peer,op,id,data)
    local k=key(peer)
    if op=="I" then
        local throttle=k.."/"..id
        local ticket,expires,by,title=data:match("^(%x+):(%d+):([^:]+):(.+)$")
        expires=tonumber(expires)
        if not stamp(ticket) or not expires or expires<=time() or expires>time()+86700
            or not G.validPlayer(by) or not M.validGroupTitle(title) or G.active(lookup(peer,id))
            or findCard(peer,id,ticket) or (invited[throttle] or 0)>GetTime() then return end
        local deadline=GetTime()+2
        invited[throttle]=deadline
        C_Timer.After(2,function() if invited[throttle]==deadline then invited[throttle]=nil end end)
        local t=M.private(peer)
        if t then
            local inv={owner=peer,by=by,title=title,id=id,ticket=ticket,expires=expires,recipient=key(M.player)}
            for _,prior in ipairs(t.messages) do
                local old=prior.groupInvite
                if old and old.id==id and key(old.owner)==k and not old.state then old.state="已被新邀请替代" end
            end
            record(t,peer,by.." 邀请你加入「"..title.."」",false,inv)
            if u.dialog:IsShown() and u.dialog.refreshInbox then u.dialog.refreshInbox() end
            G.post(peer,"K",id,ticket)
        end
        return
    end
    if op=="S" then state(peer,id,data) return end
    if op=="B" or op=="X" or op=="H" then
        local t=lookup(peer,id)
        if not G.active(t) or G.owner(t) then return end
        if op=="H" then
            local ticket,code,player=data:match("^(%x+):(%a+):([^:]+)$")
            if ticket==t.group.ticket and G.validPlayer(player) and
                (code=="waiting" or code=="delivered" or code=="joined" or code=="declined" or code=="failed") then
                G.updateDelivery(t,player,nil,code)
            end
            return
        end
        if op=="X" then
            if data==t.group.ticket then
                close(t,leaving[t] and "已退出群聊" or "已不在群内")
                leaving[t]=nil
            end
            return
        end
        local ticket,req,author,body=data:match("^(%x+):(%x+):([^:]+):(.+)$")
        if ticket~=t.group.ticket or not stamp(req) or not G.validPlayer(author) or not validText(body) then return end
        local own=key(author)==key(M.player)
        if own and pending[t.id] and pending[t.id].req==req then
            pending[t.id]=nil
            if M.current()==t and u.status:GetText()=="正在等待群主回执" then u.status:SetText("已发到群聊") end
        end
        record(t,author,body,own)
        return
    end

    -- Only the group owner processes requests. Derive the author from
    -- CHAT_MSG_ADDON, never from a name in an invitation or chat payload.
    local t=lookup(M.player,id)
    if not G.owner(t) then
        if t and t.group.closed and (op=="Q" or op=="L") then
            local old=data:match("^(%x+)")
            if stamp(old) then G.post(peer,"X",id,old) end
        end
        return
    end
    local g=t.group
    if op=="K" then
        local offer=g.offers[k]
        if offer and not offer.delivered and offer.ticket==data and offer.expires>time() then
            offer.delivered=true
            delivery(t,offer,"delivered")
        end
        return
    end
    if op=="A" and stamp(data) then accept(t,peer,data) return end
    if op=="D" and g.offers[k] and g.offers[k].ticket==data then
        delivery(t,g.offers[k],"declined") g.offers[k]=nil tip(t,peer.." 拒绝了邀请") return
    end
    if op=="L" and stamp(data) then
        if g.tickets[k]==data then remove(t,k) else G.post(peer,"X",id,data) end
        return
    end
    local ticket,arg=data:match("^(%x+):(.+)$")
    if not ticket or not stamp(ticket) then return end
    if not g.members[k] or g.tickets[k]~=ticket then
        if op=="Q" then G.post(peer,"X",id,ticket) end
        return
    end
    if op=="F" and G.validPlayer(arg) and not M.remoteRealm(peer) and not M.remoteRealm(arg) then
        if not issue(t,arg,peer) then toMember(t,k,"H","failed:"..arg) end
    elseif op=="Q" then sync(t,k)
    elseif op=="T" then
        local req,body=arg:match("^(%x+):(.+)$")
        if stamp(req) and validText(body) then broadcast(t,peer,req,body) end
    end
end
