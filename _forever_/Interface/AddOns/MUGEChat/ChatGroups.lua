local _,M=...
local u=M.ui
-- These are ordinary WoW custom channels. No account service or hidden party.
local function valid(name)
    if #name<2 or #name>18 then return false end
    local rest=name:gsub("[\228-\233][\128-\191][\128-\191]","")
    return not rest:find("[^a-zA-Z0-9]")
end
function M.groupName(channel)
    if type(channel)~="string" or channel:sub(1,4):lower()~="muge" then return end
    local name=channel:sub(5)
    if valid(name) then return name end
end
-- A public custom channel has no server-side rename. Keep its immutable
-- routing key in t.name and a separately visible, chat-confirmed title.
local function validTitle(title)
    if type(title)~="string" or #title>48 or #title<1 or title:match("^%s") or title:match("%s$") then return false end
    local rest=title:gsub("[\228-\233][\128-\191][\128-\191]","")
    return not rest:find("[^a-zA-Z0-9 _%-]")
end

M.validGroupTitle=validTitle
function M.chatTitle(t)
    if t.bn then return "战网 · "..t.name end
    if t.kind=="GROUP" then return (t.group.closed and "已退 · " or "群 · ")..t.name end
    if t.kind~="CHANNEL" then return t.name end
    local base=M.groupName(t.name)
    if not base then return t.name end
    return "群 · "..(t.groupRemark or t.groupTitle or base)
end

function M.groupNotice(t,body,sender,index,base)
    if t.kind~="CHANNEL" or not M.groupName(t.name) or not M.joined[t.id] or not sender then return end
    local title=body:match("^%[MUGE群名%] (.+)$")
    if not validTitle(title) or tonumber(index)~=M.joined[t.id] or type(base)~="string"
        or t.name:lower()~=base:lower() or M.byNumber[tonumber(index)]~=t.id then return end
    t.groupTitle,t.groupEditor=title,sender
    if M.ChannelBar.menu and M.ChannelBar.menu:IsShown() then M.ChannelBar:page(0) end
end

function M.groupInvite(text)
    if type(text)~="string" or #text>120 then return end
    local name,title=text:match("^%[MUGE群邀请%] ([^ ]+) (.+)$")
    if name and valid(name) and validTitle(title) then return name,title end
end

local function join(name)
    name=name:match("^%s*(.-)%s*$")
    if not valid(name) then u.dialog.heading:SetText("请用汉字或字母数字，最多18字节") return end
    local channel="MUGE"..name
    local id="ch:"..channel:lower()
    M.scanChannels()
    local t=M.db.threads[id] or M.thread(id,channel,"CHANNEL")
    if not t then u.dialog.heading:SetText("会话已满，请释放置顶会话") return end
    if not M.Dock:canSwitch(t) then u.dialog.heading:SetText("请先处理当前草稿") return end
    t.desc,t.icon="群聊 · 游戏自定义频道","party"
    if t.notifyRule==nil then t.notifyRule=1 end
    if not M.select(t.id) then return end
    if not M.ChannelBar:joinIfMissing(t) then M.focusInput() end
end
local function current(t)
    return t==M.current() and M.db.threads[t.id]==t and t.kind=="CHANNEL" and M.groupName(t.name)
        and M.target(t)=="CHANNEL"
end

local function rename(t,cell,row)
    local p=u.dialog
    local base=M.groupName(t.name)
    p.edit.hint:SetText("请输入群名，最多 16 个汉字")
    p.edit:SetMaxLetters(48)
    p.edit:Show()
    p.edit:SetText(t.groupRemark or t.groupTitle or base)
    p.edit:SetFocus()
    p.edit:HighlightText()
    row(3,"频道不变  ·  "..t.name)
    row(4,"改群名会发群通知，在线新版成员同步")
    local function save(public)
        local title=p.edit:GetText()
        if M.read(p.edit.IsInIMECompositionMode,p.edit) or M.current()~=t then return end
        if not validTitle(title) then p.heading:SetText("请用汉字、字母、数字或空格") return end
        if not public then
            t.groupRemark=title
            M.closePopup() M.invalidate()
            return
        end
        if not current(t) then p.heading:SetText("频道未确认，无法通知群友") return end
        local ok,why=M.sendLine(t,"[MUGE群名] "..title)
        if not ok then p.heading:SetText(why or "请检查发言权限") return end
        t.groupRemark=nil
        M.closePopup()
        u.status:SetText("已请求改名，以群内回执为准")
        M.invalidate()
    end
    row(5,"改群名并发群通知",function() save(true) end,true)
    cell(6,1,12,136,"只改我的备注",function() save(false) end)
    cell(6,2,152,138,"清除我的备注",function()
        if t==M.current() then t.groupRemark=nil M.closePopup() M.invalidate() end
    end)
    row(7,"返回群聊管理",function() M.popup("groups") end)
end

local function invitePicker(t,cell,row)
    local p=u.dialog
    p.edit:Show()
    p.edit:SetMaxLetters(120)
    p.edit.hint:SetText("搜好友或输入角色全名，保留空格")
    p.edit:SetFocus()
    local page=1
    local multi,paint=false,nil
    local chosen,byKey,checks={},{},{}
    local battle=false
    local function choose(name,contact)
        if t~=M.current() or M.read(p.edit.IsInIMECompositionMode,p.edit) then return end
        name=name:match("^%s*(.-)%s*$")
        if contact and contact.locked then p.heading:SetText(contact.locked.." · 暂不可邀请") return end
        if (battle and not contact) or name:find("#",1,true) or (name:find("@",1,true)
            and not (t.kind=="GROUP" and contact and contact.remote)) then p.heading:SetText("请点击下方的战网好友角色") return end
        local limit=Constants and Constants.ChatFrameConstants and Constants.ChatFrameConstants.MaxCharacterNameBytes
        if name=="" or #(contact and contact.char or name)>(limit or 120) or name:find("[|/%c%[%]]") or M.key(name)==M.key(M.player) then
            p.heading:SetText("请核对对方的角色全名") return
        end
        if multi then
            local k=M.key(name)
            if byKey[k] then
                for i,n in ipairs(chosen) do if M.key(n)==k then table.remove(chosen,i) break end end
                byKey[k],checks[k]=nil,nil
            else
                if not M.Groups.validPlayer(name) or t.group.members[k] then p.heading:SetText("无效的角色名或已是群成员") return end
                if #chosen+#M.Groups.names(t)>=M.Groups.limit then p.heading:SetText("已达到群人数上限") return end
                chosen[#chosen+1]=name
                byKey[k]=true
                if contact and contact.bnet then checks[k]=contact end
            end
            p.heading:SetText("已选 "..#chosen.." 人 · 输入全名回车可添加")
            p.edit:SetText("")
            paint()
        else
            if contact and contact.bnet then checks[M.key(name)]=contact end
            M.popup(t.kind=="GROUP" and "clubConfirm" or "confirmInvite",{thread=t,player=name,checks=checks})
        end
    end
    paint=function()
        local list={}
        if t.kind=="GROUP" then
            local function tab(n,label,on)
                local b=cell(2,n,n==1 and 12 or 152,138,label,function()
                    battle=on
                    page=1
                    if battle then M.bnetList(true) end
                    p.edit.hint:SetText(battle and "搜索战网昵称或角色名" or "搜好友或输入角色全名，保留空格")
                    p.edit:SetText("")
                    paint()
                end,battle==on)
                M.W.at(b,n==1 and 12 or 152,82,138,24)
            end
            tab(1,"全部联系人",false)
            tab(2,"战网好友",true)
        end
        for _,person in ipairs(M.people(false,p.edit:GetText(),battle)) do
            if battle or ((not person.remote or t.kind=="GROUP") and M.key(person.name)~=M.key(M.player)
                and not (t.group and t.group.members[M.key(person.name)])) then list[#list+1]=person end
        end
        local pages=math.max(1,math.ceil(#list/3))
        page=M.clamp(page,1,pages)
        for i=3,7 do for _,b in ipairs(p.rows[i]) do b:Hide() end end
        for i=1,3 do
            local person=list[(page-1)*3+i]
            if person then
                local name=person.name
                local label=person.char or name
                if person.alias and person.alias~=label then label=label.." · "..person.alias end
                local picked=byKey[M.key(name)]
                local reason=person.locked or (t.group and t.group.members[M.key(name)] and "已在群内")
                    or (t.group and not M.Groups.owner(t) and (person.remote or M.remoteRealm(t.group.owner)) and "需群主邀请")
                local function selectPlayer()
                    if reason and not picked then p.heading:SetText(reason.." · 暂不可邀请") return end
                    choose(name,person)
                end
                local caption=(multi and not reason and (picked and "[已选]  " or "＋  ") or "")..label
                if person.bnet and t.group then
                    local w=reason and 104 or person.remote and 74 or 60
                    local b=cell(2+i,1,12,274-w,caption,selectPlayer,picked)
                    cell(2+i,2,290-w,w,reason or person.status,selectPlayer,not reason)
                    b.tip=label.." · "..(reason or person.detail)
                else
                    row(2+i,caption,selectPlayer,picked)
                end
            end
        end
        if #list==0 then
            local _,hint=M.bnetList()
            row(3,battle and (p.edit:GetText()=="" and hint or "未找到匹配的在线好友") or "无匹配联系人，可直接输入全名")
        end
        if page>1 then cell(6,1,12,80,"上一页",function() page=page-1 paint() end) end
        if t.kind=="GROUP" then
            cell(6,2,96,110,(multi and "单选 " or "多选 ")..page.."/"..pages,function()
                multi=not multi
                chosen,byKey,checks={},{},{}
                p.heading:SetText(multi and "勾选好友 · 输入全名回车可添加" or "邀请成员 · "..t.name)
                paint()
            end,true)
        else cell(6,2,96,110,page.." / "..pages) end
        if page<pages then cell(6,3,210,80,"下一页",function() page=page+1 paint() end) end
        cell(7,1,12,82,"返回",function() M.popup(t.kind=="GROUP" and "club" or "groups") end)
        if multi then
            cell(7,2,98,192,"下一步 · 已选 "..#chosen.." 人",function()
                if #chosen==0 then p.heading:SetText("请先选择好友") return end
                M.popup("clubConfirm",{thread=t,players=chosen,checks=checks})
            end,true)
        elseif battle then
            cell(7,2,98,112,"添加战网好友",M.addBattleFriend,true)
            cell(7,3,214,76,"刷新",function() M.bnetList(true) page=1 paint() end)
        else cell(7,2,98,192,"按输入的全名邀请",function() choose(p.edit:GetText()) end,true) end
    end
    p.edit:SetScript("OnEnterPressed",function() choose(p.edit:GetText()) end)
    p.onSearch=function() page=1 paint() end
    p.refreshContacts=paint
    paint()
end

local function confirmInvite(arg,base,row)
    local p,t,name=u.dialog,arg.thread,arg.player
    local title=t.groupTitle or base
    local done=false
    row(1,"群聊  ·  "..title)
    row(2,"公开频道  ·  "..t.name)
    row(3,"邀请  ·  "..name)
    local function send(card)
        if done then return end
        if not current(t) or (t.groupTitle or base)~=title then p.heading:SetText("群聊已变化，请重新选择") return end
        if not M.checkBnet(arg.checks) then p.heading:SetText("好友已离线或换角色") return end
        local ok,result
        if card then
            local dm=M.private(name)
            if not dm then p.heading:SetText("请检查角色全名和会话上限") return end
            ok,result=M.sendLine(dm,"[MUGE群邀请] "..base.." "..title,name)
            if not ok then p.heading:SetText(result or "私聊不可用") return end
        else
            if type(ChannelInvite)~="function" or M.read(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown or InChatMessagingLockdown) then
                p.heading:SetText("原生邀请暂不可用") return
            end
            ok,result=pcall(ChannelInvite,t.name,name)
            if not ok or M.clean(result)==false then p.heading:SetText("游戏未接受邀请，可选私聊卡") return end
        end
        done=true
        M.closePopup()
        u.status:SetText("已提交邀请，等待对方同意")
    end
    row(4,"确认邀请  ·  游戏频道邀请",function() send(false) end,true)
    row(5,"改用私聊发送邀请卡",function() send(true) end)
    row(6,"对方需要确认加入，私聊卡需新版插件")
    row(7,"返回",function() M.popup("addGroup",t) end)
end

function M.groupPanel(kind,cell,row,arg)
    local p,t=u.dialog,M.current()
    if kind=="addGroup" and arg==t and M.Groups.active(t) then
        p.heading:SetText("邀请成员 · "..t.name)
        return invitePicker(t,cell,row)
    end
    local name=t.kind=="CHANNEL" and M.groupName(t.name)
    if kind=="joinCard" then
        local base,title=M.groupInvite(arg.message)
        if not base then M.closePopup() return end
        row(1,"邀请人  ·  "..arg.sender)
        row(2,"群名  ·  "..title)
        row(3,"实际频道  ·  MUGE"..base)
        row(4,"这是游戏自定义频道，知道名称可加入")
        if not arg.isSelf then
            row(5,"确认申请加入",function()
                join(base)
                local joined=M.current()
                if joined.id=="ch:muge"..base:lower() and not joined.groupTitle and not p:IsVisible() then
                    joined.groupTitle=title
                    M.invalidate()
                end
            end,true)
        end
        row(7,"关闭",M.closePopup)
        return
    end
    if kind=="groups" then
        p.heading:SetText("旧版公开频道")
        p.edit.hint:SetText("群名，如 黑翼亲友团")
        p.edit:SetMaxLetters(18)
        p.edit:Show()
        p.edit:SetText(type(arg)=="string" and arg or "")
        p.edit:SetFocus()
        local function submit()
            if not M.read(p.edit.IsInIMECompositionMode,p.edit) then join(p.edit:GetText()) end
        end
        p.edit:SetScript("OnEnterPressed",submit)
        row(3,"创建或加入公开频道",submit,true)
        row(4,"游戏自定义频道，知道名称的人可加入")
        row(5,"群名最多 6 个汉字或 18 个字母数字")
        if name then
            cell(6,1,12,136,"修改群名",function() M.popup("renameGroup",t) end)
            if M.joined[t.id] then
                cell(6,2,152,138,"邀请群成员",function() M.popup("addGroup",t) end,true)
            end
            if M.joined[t.id] then
                cell(7,1,12,136,"分享群名",function() M.popup("inviteGroup",t) end,true)
                cell(7,2,152,138,"退出群聊",function() M.popup("leaveGroup",t) end)
            else row(7,"重新申请加入",function() join(name) end) end
        else row(7,"返回",function() M.popup("attach") end) end
        return
    end
    if not name or t~=(kind=="confirmInvite" and arg.thread or arg) then M.closePopup() return end
    if kind=="renameGroup" then return rename(t,cell,row) end
    if kind=="addGroup" then return invitePicker(t,cell,row) end
    if kind=="confirmInvite" then return confirmInvite(arg,name,row) end
    if kind=="inviteGroup" then
        p.edit:Show()
        p.edit:SetText("/muge channel "..name)
        p.edit:SetFocus()
        p.edit:HighlightText()
        row(3,"Ctrl+C 复制加入命令，分享给好友")
        row(4,"好友执行后还需确认加入")
        row(5,"原生频道名  ·  "..t.name)
        row(7,"完成",M.closePopup)
    else
        row(1,"退出「"..name.."」？")
        row(2,"只退出这个频道，保留本地记录")
        row(4,"确认退出",function()
            if M.current()~=arg or not M.groupName(arg.name) or M.target(arg)~="CHANNEL" then
                p.heading:SetText("群聊状态已变化，请重试") return
            end
            if M.Dock.live and M.Dock.live.t==arg and M.Dock.live.box:GetText()~="" then
                p.heading:SetText("请先处理当前草稿") return
            end
            local ok,r=pcall(LeaveChannelByName,arg.name)
            if not ok or M.clean(r)==false then p.heading:SetText("游戏未允许退出") return end
            M.closePopup()
            M.scanChannels()
            M.invalidate(true)
        end)
        row(5,"取消",M.closePopup,true)
    end
end
