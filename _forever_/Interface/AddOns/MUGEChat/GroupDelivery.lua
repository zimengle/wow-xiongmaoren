local _,M=...
local G,u=M.Groups,M.ui
local labels={
    queue="排队发送", relay="等待群主转交", waiting="等待送达回执", delivered="已送达对方插件，等同意",
    timeout="未确认送达", failed="邀请未发出", joined="对方已加入", declined="对方已拒绝", replaced="已重新邀请",
}
local function latest(t,player,seq)
    local dm=M.db.threads["dm:"..M.key(player)]
    if not dm then return end
    for i=#dm.messages,1,-1 do
        local m=dm.messages[i]
        if m.groupOut and m.groupOut.thread==t.id and (not seq or m.seq==seq) then return m end
    end
end

function G.deliveryLabel(m)
    local o=m.groupOut
    if not o then return end
    if o.state=="joined" or o.state=="declined" or o.state=="replaced" then return labels[o.state] end
    local t=M.db.threads[o.thread]
    if not G.active(t) then return "已失效" end
    if t.group.members[M.key(o.player)] then return labels.joined end
    if o.expires<=time() then return "已过期" end
    if (o.state=="waiting" or o.state=="relay" or o.state=="queue") and time()>=o.deadline then
        return labels.timeout
    end
    return labels[o.state] or labels.timeout
end

local function set(t,m,code)
    local o=m.groupOut
    if not labels[code] or not o or o.state==code then return end
    if o.state=="joined" or o.state=="declined" or o.state=="replaced" then return end
    if code=="timeout" and o.state~="waiting" and o.state~="relay" then return end
    o.state=code
    if code=="timeout" and G.active(t) then
        local msg=o.player.." · 未确认送达，点私聊邀请卡查看"
        if u.root:IsVisible() and (M.current()==t or M.active==m.conversationId) then u.status:SetText(msg)
        else M.print(msg) end
    end
    if u.dialog.outgoing==m and u.dialog:IsShown() then
        u.dialog.rows[3][1].text:SetText(G.deliveryLabel(m))
    end
    M.invalidate(M.active==m.conversationId,true)
end

-- Store a local display card, never the invitation credential or a BattleTag.
function G.track(t,player,expires,record)
    local dm=M.private(player)
    if not dm then return end
    local old=latest(t,player)
    if old then set(t,old,"replaced") end
    local m=record(dm,M.player,"邀请加入「"..t.name.."」",true)
    m.groupOut={thread=t.id,title=t.name,player=player,state="queue",expires=expires,deadline=time()+120}
    return m.seq
end

function G.updateDelivery(t,player,seq,code)
    local m=latest(t,player,seq)
    if not m or not labels[code] then return end
    if code=="waiting" or code=="relay" then
        m.groupOut.deadline=time()+12
        C_Timer.After(12,function()
            if G.active(t) and latest(t,player)==m then set(t,m,"timeout") end
        end)
    end
    set(t,m,code)
end

-- Read only on opening the inbox. Invitations remain in their original
-- private threads and share those threads' history limits.
function G.inbox()
    local result={}
    for _,t in pairs(M.db.threads) do
        if t.kind=="WHISPER" then
            for _,m in ipairs(t.messages) do
                local x=m.groupInvite
                if x and not x.state and x.recipient==M.key(M.player) and x.expires>time()
                    and not G.active(M.db.threads["gp:"..M.key(x.owner).."/"..x.id]) then
                    result[#result+1]=m
                end
            end
        end
    end
    table.sort(result,function(a,b) return a.seq>b.seq end)
    return result
end

function G.inboxPanel(cell,row)
    local p=u.dialog
    local page=1
    local function paint()
        local entries=G.inbox()
        p.heading:SetText("收到的群聊邀请  ·  "..#entries)
        local pages=math.max(1,math.ceil(#entries/5))
        page=M.clamp(page,1,pages)
        for i=1,6 do for _,b in ipairs(p.rows[i]) do b:Hide() end end
        for i=1,5 do
            local m=entries[(page-1)*5+i]
            if m then
                local x=m.groupInvite
                row(i,x.title.."  ·  "..x.by,function()
                    local dm=M.db.threads[m.conversationId]
                    if dm and m.isUnread then
                        dm.unread=math.max(0,dm.unread-1)
                        if m.notice then dm.notices=math.max(0,(dm.notices or 0)-1) end
                        m.isUnread=false
                        for _,c in ipairs(M.Overlay.cards) do
                            if c.entry and c.entry.m==m then M.Overlay:remove(c) end
                        end
                        M.invalidate(false,true)
                    end
                    M.openAttachment(m)
                end,m.isUnread)
            end
        end
        if #entries==0 then
            row(2,"暂时没有待处理的邀请")
            row(3,"双方在线并启用插件后，请好友补发")
        end
        if page>1 then cell(6,1,12,80,"上一页",function() page=page-1 paint() end) end
        cell(6,2,96,110,page.." / "..pages)
        if page<pages then cell(6,3,210,80,"下一页",function() page=page+1 paint() end) end
        row(7,"关闭",M.closePopup)
    end
    p.refreshInbox=paint
    paint()
end

-- A normal whisper needs a separate, explicit player send. Never place
-- a group key, ticket, addon packet, or command in the public chat editor.
function G.remind(t,player,m)
    local p=u.dialog
    if not G.active(t) or not G.validPlayer(player) or M.remoteRealm(player) or t.group.members[M.key(player)]
        or (m and (latest(t,player)~=m or m.groupOut.state=="declined" or m.groupOut.expires<=time())) then
        p.heading:SetText("邀请已变化，请重新核对") return
    end
    local dm=M.private(player)
    if not dm then p.heading:SetText("请先确认私聊对象") return end
    local box=M.nativeEditor()
    if (M.current()~=dm and M.drafts[dm.id]) or (M.current()==dm and u.input:GetText()~="") or not M.Dock:canSwitch(dm)
        or (box and M.read(box.GetText,box)~="") then
        p.heading:SetText("请先处理原有草稿") return
    end
    local text="想邀请你加入「"..t.name.."」。请安装并启用 MUGEChat，上线后告诉我，我再发群邀请。"
    if m then text="邀请你加入「"..t.name.."」。请启用 MUGEChat，在「群聊 → 收到的邀请」查看。没看到请告诉我补发。" end
    if not M.select(dm.id,"whispers") then return end
    if M.useNative() then
        local edit=M.nativeCompose()
        if not edit or not M.nativeMatches(edit,"WHISPER",player)
            or M.read(edit.GetText,edit)~="" or not pcall(edit.Insert,edit,text) then
            u.status:SetText("未填入，请检查私聊目标和草稿") return
        end
    elseif u.input:GetText()=="" then u.input:SetText(text) u.input:SetFocus()
    else u.status:SetText("草稿已保留") return end
    u.status:SetText("普通私聊提醒 · 核对后手动发送")
end

function G.outPanel(m,row)
    local p,o=u.dialog,m and m.groupOut
    if not o then M.closePopup() return end
    local t=M.db.threads[o.thread]
    p.outgoing=m
    p.heading:SetText("邀请详情")
    row(1,"群聊  ·  "..o.title)
    row(2,"收件人  ·  "..o.player)
    row(3,G.deliveryLabel(m))
    if G.active(t) and not t.group.members[M.key(o.player)] and latest(t,o.player)==m
        and o.state~="declined" then
        row(4,"重新核对并补发邀请",function()
            M.popup("clubConfirm",{thread=t,player=o.player,contact={name=o.player}})
        end,true)
        if not M.remoteRealm(o.player) and o.expires>time() then
            row(5,"填入普通私聊提醒  ·  不发送",function() G.remind(t,o.player,m) end)
        end
        row(6,"回执需双方启用 MUGEChat 0.6.3+")
    end
    row(7,"关闭",M.closePopup)
end
