local _,M=...
local u,G=M.ui,M.Groups

local function editTitle(t,row,preset,person)
    local p=u.dialog
    local e=p.edit
    p.heading:SetText(t and "修改群名" or "发起邀请制群聊")
    e.hint:SetText("群名，最多 16 个汉字")
    e:SetMaxLetters(48)
    e:SetText(t and t.name or preset or "")
    e:Show()
    e:SetFocus()
    if t then e:HighlightText() end
    local function submit()
        if M.read(e.IsInIMECompositionMode,e) then return end
        local title=e:GetText():match("^%s*(.-)%s*$")
        if not M.validGroupTitle(title) then p.heading:SetText("请填写群名，最多 16 个汉字") return end
        if t then
            if M.current()==t and G.rename(t,title) then M.popup("club")
            else p.heading:SetText("仅群主可以改名，请检查群状态") end
            return
        end
        local new,why=G.create(title)
        if not new then p.heading:SetText(why) return end
        u.search:SetText("")
        M.listOffset=0
        if M.select(new.id,"clubs") then
            if person then M.popup("clubConfirm",{thread=new,player=person.name,contact=person})
            else M.popup("addGroup",new) end
        end
    end
    e:SetScript("OnEnterPressed",submit)
    row(3,t and "保存群名" or person and "建群并核对邀请" or "建群并选择好友",submit,true)
    row(4,"仅限受邀角色 · 同名群互不相通")
    row(5,"双方需更新 MUGEChat · 最多 "..G.limit.." 人")
    row(6,"群主在线时可邀请、入群和收发消息")
    if t then row(7,"返回",function() M.popup("club") end)
    else row(7,"旧版公开频道管理",function() M.popup("groups") end) end
end

local function roster(t,cell,row)
    local p=u.dialog
    p.heading:SetText("群成员  ·  "..#G.names(t).." 人")
    p.edit.hint:SetText("搜索群成员")
    p.edit:Show()
    p.edit:SetFocus()
    local page=1
    local function paint()
        local names={}
        for _,n in ipairs(G.names(t)) do
            if M.matches(n,p.edit:GetText()) then names[#names+1]=n end
        end
        for i=3,7 do for _,b in ipairs(p.rows[i]) do b:Hide() end end
        local pages=math.max(1,math.ceil(#names/3))
        page=M.clamp(page,1,pages)
        for i=1,3 do
            local name=names[(page-1)*3+i]
            if name then
                local self=M.key(name)==M.key(M.player)
                local label=(M.key(name)==M.key(t.group.owner) and "群主  " or "")..name..(self and "  (我)" or "")
                local canKick=G.owner(t) and not self
                cell(2+i,1,12,canKick and 200 or 278,label,function()
                    if not self then M.whisper(name) end
                end)
                if canKick then
                    cell(2+i,2,216,74,"移除",function() M.popup("clubKick",{t=t,name=name}) end)
                end
            end
        end
        if #names==0 then row(3,"没有匹配的群成员") end
        if page>1 then cell(6,1,12,80,"上一页",function() page=page-1 paint() end) end
        cell(6,2,96,110,page.." / "..pages)
        if page<pages then cell(6,3,210,80,"下一页",function() page=page+1 paint() end) end
        cell(7,1,12,100,"返回",function() M.popup("club") end)
        cell(7,2,116,174,"＋  邀请好友",function() M.popup("addGroup",t) end,true)
    end
    p.onSearch=function() page=1 paint() end
    paint()
end

local function invitation(m,row)
    local p,inv=u.dialog,m.groupInvite
    if not inv then M.closePopup() return end
    p.invite=inv
    p.heading:SetText("群聊邀请")
    row(1,"群聊  ·  "..inv.title)
    row(2,"邀请人  ·  "..inv.by)
    row(3,"群主  ·  "..inv.owner)
    local t=M.db.threads["gp:"..M.key(inv.owner).."/"..inv.id]
    if G.active(t) then
        row(5,"进入群聊",function() if M.select(t.id,"chat") then M.focusInput() end end,true)
    elseif inv.state or inv.expires<=time() then row(5,inv.state or "邀请已过期，请好友重新邀请")
    else
        row(4,"仅限本人 · 一天内有效 · 群主需在线")
        local function answer(join)
            local ok,msg=G.answer(m,join)
            if not ok then p.heading:SetText(msg) return end
            if not join then M.closePopup() return end
            p.heading:SetText("等待群主确认…")
            p.rows[6][1]:Hide()
        end
        row(5,"加入群聊",function() answer(true) end,true)
        if not inv.accepted then row(6,"拒绝邀请",function() answer(false) end) end
    end
    row(7,"关闭",M.closePopup)
end

function G.panel(kind,arg,cell,row)
    local t,p=M.current(),u.dialog
    if kind=="clubSent" then return G.outPanel(arg,row) end
    if kind=="clubInbox" then return G.inboxPanel(cell,row) end
    if kind=="clubCard" then return invitation(arg,row) end
    if kind=="clubTarget" then
        local name=arg.name
        if not G.validPlayer(name) or M.key(name)==M.key(M.player) then M.closePopup() return end
        local list={}
        for _,v in pairs(M.db.threads) do
            if G.active(v) and (G.owner(v) or not (M.remoteRealm(name) or M.remoteRealm(v.group.owner))) and not v.group.members[M.key(name)] and #G.names(v)<G.limit then list[#list+1]=v end
        end
        table.sort(list,function(a,b)
            if a.recent==b.recent then return a.id<b.id end
            return (a.recent or 0)>(b.recent or 0)
        end)
        local page=1
        local pages=math.max(1,math.ceil(#list/4))
        p.heading:SetText("邀请进群  ·  "..name)
        row(1,"＋  发起新群聊并邀请",function() M.popup("clubNew",arg) end,true)
        local function draw()
            for i=2,6 do for _,b in ipairs(p.rows[i]) do b:Hide() end end
            for i=1,4 do
                local target=list[(page-1)*4+i]
                if target then
                    local label=target.name.."  ·  "..target.group.owner.."  ·  "..#G.names(target).." 人"
                    row(i+1,label,function()
                        M.popup("clubConfirm",{thread=target,player=name,contact=arg})
                    end)
                end
            end
            if #list==0 then
                row(3,"暂时没有可邀请的群聊")
                row(4,"已加入的群和已满的群不在这里显示")
            end
            if page>1 then cell(6,1,12,80,"上一页",function() page=page-1 draw() end) end
            cell(6,2,96,110,page.." / "..pages)
            if page<pages then cell(6,3,210,80,"下一页",function() page=page+1 draw() end) end
        end
        draw()
        row(7,"取消",M.closePopup)
        return
    end
    if kind=="clubNew" then return editTitle(nil,row,type(arg)=="string" and arg or "",type(arg)=="table" and arg or nil) end
    if kind=="club" then
        if not G.active(t) then return editTitle(nil,row,"") end
        G.refresh(t)
        p.heading:SetText("群聊管理  ·  "..t.name)
        row(1,"＋  邀请群成员",function() M.popup("addGroup",t) end,true)
        row(2,"查看群成员  ·  "..#G.names(t).." / "..G.limit,function() M.popup("clubMembers",t) end)
        row(3,"群主  ·  "..t.group.owner)
        if G.owner(t) then
            row(4,"修改群名",function() M.popup("clubRename",t) end)
        else row(4,"刷新成员  ·  群主需在线",function() G.refresh(t,true) M.closePopup() end) end
        if G.unsent[t.id] then
            row(5,"取回未确认的消息",function()
                if M.current()==t and G.unsent[t.id] then
                    local old=u.input:GetText()
                    local combined=G.unsent[t.id]..(old~="" and ("\n"..old) or "")
                    if #combined>1024 then p.heading:SetText("请先复制并清空输入框") return end
                    M.closePopup()
                    u.input:SetText(combined)
                    u.input:SetFocus()
                    G.unsent[t.id]=nil
                end
            end,true)
        else row(5,"发起另一个群聊",function() M.popup("clubNew") end) end
        row(6,G.owner(t) and "解散群聊" or "退出群聊",function() M.popup("clubLeave",t) end)
        row(7,"更多会话设置",function() M.popup("more") end)
        return
    end
    local original=t
    if kind=="clubConfirm" and arg.contact then t=arg.thread end
    if not G.active(t) or not arg or (arg~=t and arg.t~=t and arg.thread~=t) then M.closePopup() return end
    if kind=="clubMembers" then return roster(t,cell,row) end
    if kind=="clubRename" then return editTitle(t,row) end
    if kind=="clubConfirm" then
        local title,names=t.name,arg.players or {arg.player}
        local submitted=false
        local checks=arg.checks or {}
        if arg.contact and arg.contact.friend then checks[M.key(arg.player)]=arg.contact.friend end
        p.heading:SetText("邀请群成员")
        row(1,"群聊  ·  "..title)
        if #names==1 then row(2,"收件人  ·  "..names[1])
        else
            local part=1
            local function recipients()
                row(2,"收件人 "..part.."/"..#names.." · "..names[part],function()
                    part=part%#names+1 recipients()
                end,true)
            end
            recipients()
        end
        row(3,"仅安装 MUGEChat 的玩家能收到邀请卡")
        row(4,#names==1 and "发送群聊邀请" or "分别邀请 "..#names.." 人",function()
            if submitted then return end
            if original~=M.current() or not G.active(t) or t.name~=title then p.heading:SetText("当前群聊已改变") return end
            if not M.checkBnet(checks) then p.heading:SetText("好友已离线或换角色，请重新选择") return end
            local sent,msg=0,nil
            for _,name in ipairs(names) do
                local ok,result=G.invite(t,name)
                if ok then sent=sent+1 end
                msg=result
            end
            if sent==0 then p.heading:SetText(msg) return end
            submitted=true
            if #names>1 then msg="已提交 "..sent.." / "..#names.." 份邀请，等待确认" end
            M.closePopup()
            u.status:SetText(msg)
            M.print(msg)
        end,true)
        local cross=false
        for _,name in ipairs(names) do if M.remoteRealm(name) then cross=true break end end
        if cross then row(5,"战网邀请 · 双方需启用 0.6.3 或更新版")
        elseif #names>1 then row(5,"点击收件人一栏可逐一核对角色名")
        else
            row(5,"对方没装？填入普通私聊提醒",function()
                if original~=M.current() or not G.active(t) or t.name~=title or not M.checkBnet(checks) then
                    p.heading:SetText("好友或群聊已变化，请重选") return
                end
                G.remind(t,names[1])
            end)
        end
        row(6,"群主  ·  "..t.group.owner.."  ·  需在线")
        if arg.contact then row(7,"返回选择群聊",function() M.popup("clubTarget",arg.contact) end)
        else row(7,"返回选择好友",function() M.popup("addGroup",t) end) end
        return
    end
    local kick=kind=="clubKick"
    local action=kick and "移除成员" or G.owner(t) and "解散群聊" or "退出群聊"
    p.heading:SetText(action)
    row(1,"群聊  ·  "..t.name)
    row(2,kick and ("成员  ·  "..arg.name) or "保留本地记录，停止接收新消息")
    row(4,"确认"..action,function()
        if M.current()~=t or not G.active(t) then M.closePopup() return end
        local ok
        if kick then ok=G.kick(t,arg.name) else ok=G.leave(t) end
        if ok then M.closePopup() M.invalidate(true,true)
        else p.heading:SetText("暂时无法操作，请检查群状态") end
    end)
    row(5,"取消",function() M.popup("club") end,true)
end
