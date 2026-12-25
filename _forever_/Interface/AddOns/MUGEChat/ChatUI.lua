local _, M = ...
local W,u = M.W,M.ui
local nav = {
    {"chat","聊天"},{"contacts","通讯录"},{"raid","团队","RAID"},{"party","小队","PARTY"},
    {"guild","公会","GUILD"},{"whispers","私聊"},{"clubs","群聊"},{"stars","收藏"},{"city","主城问路"},{"markers","地面光柱"},{"settings","设置"},
}
local side = {{"raid","成员"},{"contacts","联系人"},{"stars","收藏"},{"bell","消息提醒"},{"volume","游戏音量"},{"settings","设置"}}

-- Only direct clicks may focus a conversation. A render, incoming message
-- or passive change of selection must never take over the keyboard.
local function chooseConversation(id,mode)
    if not M.select(id,mode) then return end
    local t=M.current()
    if not t or t.id~=id or M.Overlay.selected then return end
    if t.kind=="SYSTEM" or mode=="stars"
        or (t.kind=="CHANNEL" and not M.joined[id] and t.name~=M.ChannelBar.world)
        or (t.kind=="GROUP" and not M.Groups.active(t))
        or (t.kind=="WHISPER" and not t.bn and M.remoteRealm(t.name)) then
        u.input:ClearFocus()
        return
    end
    M.focusInput()
end

local function navigate(item)
    local mode,id=item[1],item[3]
    if mode=="city" then M.City.open() return end
    if mode=="settings" or mode=="volume" then M.popup(mode) return end
    M.closePopup()
    u.search:SetText("")
    M.listOffset=0
    if id then chooseConversation(id,mode) return end
    if M.mode=="stars" or mode=="stars" then
        M.redraw,M.offset,M.scrollPixels=true,0,0
    end
    M.mode=mode
    if mode=="whispers" then M.requestWhispers() end
    M.battleOnly,M.bnOnly=false,false
    u.search.hint:SetText(mode=="whispers" and "搜索私聊或战网昵称" or mode=="clubs" and "搜索群聊" or mode=="contacts" and "搜角色或战网昵称" or mode=="members" and "搜索队伍成员" or "搜索玩家或频道")
    M.render()
end

function M.showWhispers()
    if M.db.hidden or M.compact then M.expand() end
    navigate({"whispers"})
    u.search:SetFocus()
end

local function members()
    if M.Groups.active(M.current()) then M.popup("clubMembers",M.current()) return end
    if u.root:GetWidth()<760 then
        navigate({M.mode=="members" and "chat" or "members"})
    else
        M.db.members=not M.db.members
        M.layout()
    end
end

-- A toast can outlive a friend switching characters. Revalidate the
-- selected character on the hardware click, not just when drawing the menu.
function M.playerContact(value)
    local name=M.fullCharacter(value.name)
    if not M.Groups.validPlayer(name) or M.key(name)==M.key(M.player) then return nil,"请选择其他玩家" end
    local friend=value.friend
    if M.remoteRealm(name) then
        friend=friend or M.bnetList(true)[M.key(name)]
        if not friend or not friend.remote or not friend.bnetID then return nil,"跨服好友已离线或切换角色" end
    elseif name:find("@",1,true) then return nil,"请核对角色名" end
    if friend and not M.checkBnet({[M.key(name)]=friend}) then return nil,"好友已离线或切换角色" end
    return {name=name,friend=friend}
end

function M.invitePlayer(value,guild)
    local contact,reason=M.playerContact(value)
    if not contact then return nil,reason end
    local target=contact.name
    local invite
    if guild then
        if M.remoteRealm(target) then return nil,"请通过游戏角色菜单核对跨服公会邀请" end
        if M.read(IsInGuild)==false then return nil,"你还没有加入公会" end
        if M.read(CanGuildInvite or (C_GuildInfo and C_GuildInfo.CanInvite))==false then return nil,"你没有公会邀请权限" end
        return M.nativeGuildInvite(target)
    elseif M.remoteRealm(target) then
        invite=C_BattleNet and C_BattleNet.InviteFriend or BNInviteFriend
        target=contact.friend.bnetID
        if not invite then return nil,"当前客户端不支持战网组队邀请" end
    else
        invite=C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit or InviteByName
        if not invite then return nil,"请通过游戏角色菜单邀请入队" end
    end
    local ok,result=pcall(invite,target)
    if not ok or M.clean(result)==false then
        return nil,"邀请失败，请检查组队权限"
    end
    return true
end

-- Do not register MENU_UNIT_* modifiers. Blizzard's own copy and invite
-- actions require an unmodified secure player menu.
local function nativePlayer(name)
    local link="player:"..name
    SetItemRef(link,"|H"..link.."|h["..name.."]|h","RightButton",DEFAULT_CHAT_FRAME or ChatFrame1)
end

function M.playerMenu(value)
    local contact,reason=M.playerContact(value)
    if not contact then
        -- A historical character name is still useful after leaving the
        -- group. Never treat a BattleTag or an unverified account as one.
        if not value.friend and M.Copy:offerName(value.name) then return end
        u.status:SetText(reason)
        return
    end
    if GameTooltip then GameTooltip:Hide() end
    if M.Copy.offerPanel then M.Copy.offerPanel:Hide() end
    M.popup("playerActions",contact)
end

function M.playerActions(contact,row,cell)
    local thread=contact.thread
    local function finish(i)
        if thread then
            local remove=cell(i,1,12,136,"删除会话",function() M.popup("deleteWhisper",thread) end)
            W.tint(remove.text,W.red)
            cell(i,2,152,138,"取消",M.closePopup)
        else row(i,"取消",M.closePopup) end
        u.dialog:SetHeight(45+i*35)
    end
    if thread then
        contact=contact.player
        -- An offline account, our own character or a stale contact can
        -- still have a local conversation. Don't infer a character from a tag.
        if not contact then
            u.dialog.heading:SetText(M.chatTitle(thread))
            local copy=not thread.bn and thread~=M.Live.inbox
            if copy then row(1,"复制角色名",function() M.closePopup() M.Copy:offerName(thread.name) end,true) end
            finish(copy and 2 or 1)
            return
        end
    end
    local name=contact.name
    local remote=M.remoteRealm(name)
    u.dialog.heading:SetText(remote and name:gsub("@%d+$","") or name)
    local function invite(guild)
        local ok,reason=M.invitePlayer(contact,guild)
        if not ok then u.dialog.heading:SetText(reason) return end
        M.closePopup()
    end
    row(1,"邀请入队",function() invite(false) end)
    row(2,"邀请进群",function() M.popup("clubTarget",contact) end)
    row(3,"复制角色名",function() M.closePopup() M.Copy:offerName(name) end,true)
    if remote then
        row(4,"战网悄悄话",function() M.closePopup() M.BN.openFriend(contact.friend) end)
        finish(5)
        return
    end
    row(4,"悄悄话",function() M.closePopup() M.whisper(name) end)
    row(5,"邀请加入公会",function() invite(true) end)
    if SetItemRef then
        row(6,"游戏角色菜单",function() M.closePopup() nativePlayer(name) end)
    end
    finish(SetItemRef and 7 or 6)
end

local function makeRow(parent)
    local r=W.button(parent,nil,function(b,button)
        local v=b.value
        local pressed=b.pressedWhisper
        b.pressedWhisper=nil
        if pressed and (not v or pressed~=(b.liveSerial or v.id)) then return end
        if not v then return end
        if button=="RightButton" and v.kind=="WHISPER" and (v==M.Live.inbox or M.db.threads[v.id]==v) then
            if GameTooltip then GameTooltip:Hide() end
            if M.Copy.offerPanel then M.Copy.offerPanel:Hide() end
            local player
            if v.bn then player=M.BN.contact(v)
            elseif v~=M.Live.inbox then player={name=v.name} end
            M.popup("playerActions",{thread=v,player=player and M.playerContact(player)})
            return
        end
        if v==M.Live.inbox then M.Live.open(v,b.liveSerial) return end
        if v.bnet and M.battleOnly and button~="RightButton" then M.BN.openFriend(v) return end
        if v.locked then u.status:SetText(v.locked.." · 暂不可邀请") return end
        if button=="RightButton" or v.remote then
            if button=="RightButton" and (v.kind=="WHISPER" or not v.id) and M.key(v.name)==M.key(M.player) then
                M.Copy:offerName(M.player)
                return
            end
            if (v.kind=="WHISPER" or not v.id) and M.key(v.name)~=M.key(M.player) then
                if GameTooltip then GameTooltip:Hide() end
                local contact={name=v.name,friend=v.bnet and v or nil}
                if button=="RightButton" then M.playerMenu(contact)
                else M.popup("clubTarget",contact) end
            end
            return
        end
        if b.mugeHover then return end
        if v.bnet and not M.checkBnet({[M.key(v.name)]=v}) then
            u.status:SetText("好友已离线或切换角色") M.invalidate() return
        end
        if v.id then
            chooseConversation(v.id,M.mode)
        else M.whisper(v.name) end
    end)
    r:SetScript("OnMouseDown",function(b)
        local v=b.value
        b.pressedWhisper=v and v.kind=="WHISPER" and (b.liveSerial or v.id) or nil
    end)
    r:RegisterForClicks("LeftButtonUp","RightButtonUp")
    r.avatar=W.avatar(r)
    r.name=W.text(r,13)
    r.time=W.text(r,10,W.subtle,"RIGHT")
    r.preview=W.text(r,11,W.muted)
    M.Links:attach(r)
    r.badge=W.badge(r)
    -- Avatar and badge are sibling frames. Raise the entire badge, including
    -- its background, above both the icon and the masked character portrait.
    r.badge:SetFrameLevel(r.avatar:GetFrameLevel()+3)
    r.mark=W.icon(r,"mute",12)
    r.pin=W.icon(r,"pin",11)
    return r
end

local function renderRows(area,items,offsetKey)
    local w=area:GetWidth()
    local count=math.floor(area:GetHeight()/53)
    local start=M.clamp(M[offsetKey],0,math.max(0,#items-count))
    M[offsetKey]=start
    for i=1,math.max(count,#area.rows) do
        local v=i<=count and items[i+start]
        local r=area.rows[i]
        if v then
            if not r then r=makeRow(area) area.rows[i]=r end
            r.value=v
            local t=v.id and v
            local last=t and M.Ads.latest(t)
            local live=t and M.Live.latest(t)
            if t==M.Live.inbox then live=M.Live.latestPrivate(M.bnOnly) end
            if live and (not last or live.after>=(last.seq or 0)) then last=live end
            local n=t and M.Live.unread(t) or 0
            W.at(r,0,(i-1)*53,w,53):Show()
            local active=v.id==(M.Live.view and M.Live.inbox.id or M.active)
            W.color(r,active and W.line or v.pinned and W.incoming or W.list)
            local icon,c
            if t then icon,c=W.channelArt(t) end
            if t==M.Live.inbox then icon,c="whispers",live and live.bn and {.38,.85,1} or W.mint end
            W.showAvatar(r.avatar,v.name,icon,c,v.class)
            W.at(r.avatar,9,10,33,33)
            W.at(r.name,51,7,w-(last and 94 or 58)-(v.pinned and 10 or 0),18)
            r.name:SetText(v.char or v.kind=="CHANNEL" and M.groupName(v.name) and ("公开 · "..(v.groupRemark or v.groupTitle or M.groupName(v.name))) or M.chatTitle(v))
            W.tint(r.preview,last and last.channel=="SYSTEM" and W.systemYellow or W.muted)
            W.tint(r.name,v.kind=="SYSTEM" and W.systemYellow or v.bn and {.38,.85,1} or v.locked and W.subtle or W.white)
            W.at(r.time,w-44,9,36,14)
            r.time:SetText(last and date("%H:%M",last.timestamp) or "")
            local size=M.clamp(M.db.fontSize-2,10,16)
            W.font(r.preview,size)
            W.at(r.preview,51,27,w-59-(v.muted and 14 or 0),math.max(17,size+5))
            local restricted=last and last.liveRow
            local preview=restricted and (v.kind=="WHISPER" and "本次登录可见" or "临时消息 · 仅本场可见")
            M.Live.listPreview(r,v==M.Live.inbox and live or nil)
            M.Links:write(r,r.preview,preview or last and M.preview(last,t) or v.detail or v.desc or "")
            r.tip=v.kind=="CHANNEL" and M.groupName(v.name) and (M.chatTitle(v).."  ·  "..v.name) or (#v.name>18 or v.detail) and (v.name.."  "..(v.detail or v.desc or "")) or nil
            if v.kind=="WHISPER" then
                r.tip=(r.tip and r.tip.."\n" or "")..(v==M.Live.inbox and "右键清空未归档的私聊" or "右键管理或删除会话")
            elseif not v.locked and not v.id and M.key(v.name)~=M.key(M.player) then
                r.tip=(r.tip and r.tip.."\n" or "").."右键邀请入队或邀请进群"
            end
            W.color(r.badge,v.muted and {0.31,0.34,0.35} or W.red)
            W.count(r.badge,n)
            if n>0 then W.at(r.badge,47-r.badge:GetWidth(),3,nil,14) end
            W.at(r.mark,w-20,29):SetShown(v.muted==true)
            W.at(r.pin,w-(last and 53 or 18),9):SetShown(v.pinned==true)
        elseif r then r:Hide() end
    end
    area.empty:SetShown(#items==0)
    area.empty:SetText(area==u.panelList and "暂无队伍成员" or
        M.mode=="clubs" and "点 ＋ 发起群聊" or M.mode=="contacts" and (M.battleOnly and "无匹配的在线好友" or "输入名字后点 +") or M.mode=="stars" and "右键消息收藏" or
        M.mode=="whispers" and (M.bnOnly and "暂无匹配的战网会话" or "点 + 开始私聊") or "暂无匹配会话")
end

local function list(parent,key)
    local f=W.frame(parent,W.list)
    f.empty=W.text(f,12,W.muted,"CENTER")
    f.empty:SetAllPoints()
    f.rows={}
    W.wheel(f,function(delta)
        M[key]=M[key]-delta*2
        M.repanel=true
        M.render()
    end)
    return f
end

function M.render()
    local t=M.current()
    local showBar=M.db.overlay.bar or M.db.overlay.chip
    if showBar then M.ChannelBar:counts() end
    u.chip:SetShown(M.db.overlay.chip)
    M.ChannelBar.frame:SetShown(showBar)
    if M.LootFeed then M.LootFeed:refresh() end
    if not u.root:IsShown() then return end
    local _,counts=M.unreadCounts()
    for i,item in ipairs(nav) do
        local b=u.nav[i]
        local active=M.mode==item[1]
        W.glyph(b.icon,item[1],(active or item[1]=="city") and W.mint or W.muted)
        W.color(b,W.mint,active and 0.12 or 0)
        b.indicator:SetShown(active)
        W.count(b.badge,counts[item[1]=="clubs" and "GROUP" or item[3] or item[1]] or 0)
    end
    if not M.compact then
        local contacts=M.mode=="contacts"
        local w=u.center:GetWidth()
        local whispers=M.mode=="whispers"
        local y=(contacts or whispers or M.mode=="clubs") and 78 or 48
        u.allPrivate:SetShown(whispers)
        u.bnFilter:SetShown(whispers)
        if whispers then
            local half=math.floor((w-19)/2)
            W.at(u.allPrivate,8,43,half,27)
            W.at(u.bnFilter,11+half,43,half,27)
            W.color(u.allPrivate,M.bnOnly and W.line or W.active)
            W.color(u.bnFilter,M.bnOnly and W.active or W.line)
            W.tint(u.allPrivate.text,M.bnOnly and W.white or W.mint)
            W.tint(u.bnFilter.text,M.bnOnly and W.mint or W.white)
        end
        W.at(u.invitations,8,43,w-16,27):SetShown(M.mode=="clubs")
        W.at(u.list,0,y,w,u.root:GetHeight()-y)
        W.at(u.battle,8,43,w-77,27):SetShown(contacts)
        W.at(u.friend,w-65,43,58,27):SetShown(contacts)
        W.color(u.battle,M.battleOnly and W.active or W.line)
        W.tint(u.battle.text,M.battleOnly and W.mint or W.white)
        u.battle.text:SetText(M.battleOnly and "全部好友" or "战网好友")
        u.add.tip=M.mode=="clubs" and "发起群聊" or nil
        renderRows(u.list,M.listItems(u.search:GetText()),"listOffset")
    end
    if M.repanel and u.panel:IsShown() then
        renderRows(u.panelList,M.people(true,u.memberSearch:GetText()),"panelOffset")
    end
    local icon,accent=W.channelArt(t)
    W.showAvatar(u.headAvatar,t.name,icon,accent,t.class)
    local private=M.Groups.active(t)
    local legacy=t.kind=="CHANNEL" and M.groupName(t.name)~=nil
    u.invite:SetShown(private==true or legacy)
    u.invite.tip=legacy and "另建同名邀请群 · 旧频道仍然公开" or "邀请群成员"
    local width=u.chat:GetWidth()
    local spare=(private or legacy) and 30 or 0
    W.at(u.invite,width-142,10,26,27)
    local crafting=t.kind=="SYSTEM" and not M.lootOnly
    u.craftSwitch:SetShown(crafting)
    if crafting then
        W.at(u.craftSwitch,width-211,4,92,21)
        u.craftSwitch:refresh()
    end
    u.title:SetWidth(math.max(35,width-169-spare-(crafting and 98 or 0)))
    u.sub:SetWidth(math.max(35,width-169-spare))
    u.title:SetText(M.chatTitle(t)..M.memberCount(t))
    u.sub:SetText(M.description(t))
    local remoteCard=t.kind=="WHISPER" and not t.bn and M.remoteRealm(t.name)
    local waiting=remoteCard or t.kind=="CHANNEL" and (t.name==M.ChannelBar.world or M.groupName(t.name)) and not M.joined[t.id]
    u.target:SetText((waiting and "正在查看  " or "发送至  ")..M.chatTitle(t))
    local native=M.useNative(t)
    u.slot:SetShown(native)
    u.inputScroll:SetShown(not native)
    if native and u.input:HasFocus() then u.input:ClearFocus() end
    if native then
        local join=t.kind=="CHANNEL" and not M.joined[t.id] and (M.ChannelBar:isPublic(t.name) or M.groupName(t.name))
        local pending=join and M.ChannelBar.pending and M.ChannelBar.pending.name==t.name
        local fallback=join and t.name==M.ChannelBar.world and M.ChannelBar.offerJoin
        u.send.text:SetText(t.kind=="SYSTEM" and "只读" or pending and "加入中…" or fallback and "原生加入" or join and "加入频道" or "发送")
        u.placeholder:SetText(t.kind=="SYSTEM" and "系统通知仅供阅读" or pending and "等待游戏确认…" or fallback and "点击填入加入命令，回车确认" or
            join and "点击加入频道" or "输入消息…")
    end
    if t.kind=="SYSTEM" then
        u.send.text:SetText(M.lootOnly and "全部系统" or "掉落记录")
        u.target:SetText("只读  ·  系统")
        if M.lootOnly then
            u.title:SetText("掉落记录")
            local count=(M.counters.LOOT or 0)+(M.counters.MONEY or 0)+(M.counters.CURRENCY or 0)
            u.sub:SetText("本次预览 "..(M.counters.lootItems or 0).." 项  ·  收到 "..count.." 条")
        end
    end
    if t.bn and not native then u.send.text:SetText("发送") end
    if t.kind=="GROUP" then
        u.send.text:SetText(t.group.closed and "只读" or u.input:GetText():find("\n",1,true) and "发首行" or "发送")
        if t.group.closed then u.target:SetText("已退出 · 仅查看") end
    end
    if remoteCard then
        u.send.text:SetText("只读")
        u.placeholder:SetText("战网邀请请点卡片，私聊请用战网")
    end
    M.worldInput(t)
    W.tint(u.target,waiting and W.gold or W.mint)
    u.targetBtn.tip=u.target:GetText().." · "..M.description(t)
    W.glyph(u.pin.icon,"pin",t.pinned and W.mint or W.muted)
    u.mute.tip=t.kind=="SYSTEM" and "切换系统未读角标 · 滚动消息始终静音" or nil
    W.glyph(u.mute.icon,t.muted and "mute" or "bell",t.muted and W.mint or W.muted)
    if M.redraw then M.renderTimeline() end
    if M.Live.view and M.redraw then M.Live.renderInbox() end
    if t.kind=="CHANNEL" and t.name==M.ChannelBar.world and u.empty:IsShown() and
        u.find:GetText()=="" and M.mode~="stars" then
        u.empty:SetText(M.joined[t.id] and "等待新消息  ·  右键「世」查询成员" or M.description(t))
    end
    M.redraw,M.repanel=false,false
end

-- Chat and channel bar are independent UIParent children. Positions here
-- are in UIParent units, including when the chat has its own zoom.
local function positionKey()
    return M.compact and "compactPosition" or "chatPosition"
end

function M.rememberChatPosition()
    local key=positionKey()
    if not M.db[key] and u.chatRect then
        M.db[key]={x=u.chatRect.x,y=u.chatRect.y}
    end
end

local function beginMove(resize)
    if u.moving or not u.chatRect then return end
    u.moving={key=positionKey(),scale=u.chatRect.scale,resize=resize}
    if resize then u.root:StartSizing("BOTTOMRIGHT") else u.root:StartMoving() end
end

local function saveRect()
    local move=u.moving
    if not move then return end
    u.moving=nil
    local r,d=u.root,M.db
    r:StopMovingOrSizing()
    local x,y=r:GetLeft(),r:GetBottom()
    if r.SetUserPlaced then r:SetUserPlaced(false) end
    if x and y then
        d[move.key]={x=x*move.scale,y=y*move.scale}
    end
    if move.resize then d.width,d.height=r:GetWidth(),r:GetHeight() end
end

local function finishMove()
    if not u.moving then return end
    saveRect()
    M.place()
end

local function dragHandle(f)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function() beginMove(false) end)
    f:SetScript("OnDragStop",finishMove)
end

-- Cut a reserved rectangle out of each candidate. Overlapping candidates
-- keep the entire usable width above it and the entire height beside it.
local edge=6
local function avoid(areas,x,y,w,h)
    local result={}
    local function add(l,b,r,t)
        if r>l and t>b then result[#result+1]={l=l,b=b,r=r,t=t} end
    end
    for _,a in ipairs(areas) do
        if a.r<=x-edge or a.l>=x+w+edge or a.t<=y-edge or a.b>=y+h+edge then
            result[#result+1]=a
        else
            add(a.l,y+h+edge,a.r,a.t)
            add(a.l,a.b,a.r,y-edge)
            add(x+w+edge,a.b,a.r,a.t)
            add(a.l,a.b,x-edge,a.t)
        end
    end
    return result
end

local function fit(areas,x,y,width,height,minW,minH,zoom)
    -- Prefer the chosen zoom and window size. Then choose the nearest
    -- legal position. A temporary adjustment never rewrites user settings.
    local best
    for _,a in ipairs(areas) do
        local aw,ah=a.r-a.l,a.t-a.b
        local scale=math.min(zoom,aw/minW,ah/minH)
        local w,h=math.min(width,aw/scale),math.min(height,ah/scale)
        local px,py=M.clamp(x,a.l,a.r-w*scale),M.clamp(y,a.b,a.t-h*scale)
        local distance=(px-x)^2+(py-y)^2
        local area=w*h
        if not best or scale>best.scale or (scale==best.scale and
            (area>best.area or (area==best.area and distance<best.distance))) then
            best={x=px,y=py,w=w,h=h,scale=scale,area=area,distance=distance}
        end
    end
    return best
end

-- The feed may move aside temporarily, but cannot displace a manually
-- positioned chat. Never use its temporary location as a new preference.
function M.fitFeed(x,y,w,h,minW,minH,up)
    local chat=u.chatRect
    if M.db.hidden or not chat or x+w+edge<=chat.x or y+h+edge<=chat.y
        or x>=chat.x+chat.w*chat.scale+edge or y>=chat.y+chat.h*chat.scale+edge then
        return x,y,w,h
    end
    -- Keep adjacent windows where they were dropped. A short stack or a
    -- narrower line can fit even when the maximum footprint intersects.
    local room=up and chat.y-y or y+h-(chat.y+chat.h*chat.scale)
    if room>=minH then
        local height=math.max(minH,room-edge)
        return x,up and y or y+h-height,w,height
    end
    if chat.x-x>=minW then return x,y,math.max(minW,chat.x-x-edge),h end
    local bar=M.ChannelBar.frame
    local areas={{l=0,b=0,r=UIParent:GetWidth(),t=UIParent:GetHeight()}}
    areas=avoid(areas,chat.x,chat.y,chat.w*chat.scale,chat.h*chat.scale)
    areas=avoid(areas,bar:GetLeft() or 0,bar:GetBottom() or 0,bar:GetWidth(),bar:GetHeight()+M.ChannelBar.badgeHeight)
    local r=fit(areas,x,y,w,h,minW,minH,1)
    if r and r.scale==1 then return r.x,r.y,r.w,r.h end
end

local function chatRect()
    local d,B=M.db,M.ChannelBar
    local sw,sh=UIParent:GetWidth(),UIParent:GetHeight()
    local bar=B.frame
    -- Keep the full voice control visible in the compact composer (348+).
    local minW,minH=M.compact and 352 or 544,M.compact and 300 or 328
    local width=M.compact and math.max(376,bar:GetWidth()/d.scale) or math.max(minW,d.width)
    local height=M.compact and 355 or math.max(minH,d.height)
    local pos=d[positionKey()]
    local screen={{l=0,b=0,r=sw,t=sh}}
    if type(pos)=="table" and type(pos.x)=="number" and type(pos.y)=="number" then
        -- The only hard limit after a drag is the screen itself.
        return fit(screen,pos.x,pos.y,width,height,minW,minH,d.scale),minW,minH
    end
    local areas={{l=edge,b=edge,r=sw-edge,t=sh-edge}}
    local x,y
    if d.overlay.chip or d.overlay.bar then
        local bx,by=bar:GetLeft() or 0,bar:GetBottom() or 0
        areas=avoid(areas,bx,by,bar:GetWidth(),bar:GetHeight()+B.badgeHeight)
        local fx,fy,fw,fh,up=M.LootFeed:preferredBounds()
        -- Leave room for five normal lines, not a screen-height-dependent
        -- gap sized for the longest wrapped announcement.
        local reserve=math.min(fh,24+M.LootFeed.max*math.max(20,d.fontSize+6))
        if not up then fy=fy+fh-reserve end
        fh=reserve
        areas=avoid(areas,fx,fy,fw,fh)
        x=bx
        if d.feedPosition then
            y=B:popupSpace(90) and by+bar:GetHeight()+B.badgeHeight+edge or by-height*d.scale-edge
        else
            y=up and fy+fh+edge or fy-height*d.scale-edge
        end
    else
        local _,left,top=B:originalAnchor()
        x=tonumber(d.x) or left or edge
        y=tonumber(d.y) or (top and top+54) or 40
    end
    local rect=fit(areas,x,y,width,height,minW,minH,d.scale)
    return rect or fit(screen,x,y,width,height,minW,minH,d.scale),minW,minH
end

function M.place()
    if u.moving then
        if u.moving.key==positionKey() then return end
        saveRect()
    end
    M.ChannelBar:place(true)
    local r=u.root
    local rect,minW,minH=chatRect()
    if not rect then return end
    u.chatRect=rect
    local scale=rect.scale
    local mw,mh=UIParent:GetWidth()/scale,UIParent:GetHeight()/scale
    r:SetScale(scale)
    if r.SetResizeBounds then r:SetResizeBounds(minW,minH,mw,mh)
    elseif r.SetMinResize then r:SetMinResize(minW,minH) r:SetMaxResize(mw,mh) end
    r:SetSize(rect.w,rect.h)
    r:SetAlpha(M.db.alpha)
    r:ClearAllPoints()
    r:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",rect.x/scale,rect.y/scale)
    M.LootFeed:refresh(true)
    M.Overlay:layout()
    M.layout()
end

function M.layout()
    M.Copy:close()
    local w,h=u.root:GetWidth(),u.root:GetHeight()
    local left=w<620 and 151 or 182
    local x=M.compact and 0 or left+45
    local panel=not M.compact and M.db.members and w>=760 and 172 or 0
    local body=M.compact and w or w-x-35-panel
    for _,area in ipairs({u.rail,u.center,u.tools,u.more}) do area:SetShown(not M.compact) end
    W.at(u.miniClose,body-32,10,26,27):SetShown(M.compact==true)
    W.at(u.rail,0,0,44,h)
    W.at(u.center,45,0,left,h)
    W.at(u.search,8,10,left-45,27)
    W.at(u.add,left-32,10,25,27)
    W.at(u.list,0,48,left,h-48)
    W.at(u.chat,x,0,body,h)
    W.at(u.drag,0,0,body-113,46)
    W.at(u.headAvatar,13,9,30,30)
    W.at(u.title,52,5,body-169,21)
    W.at(u.sub,52,25,body-169,15)
    for i,b in ipairs(u.actions) do W.at(b,body-113+(i-1)*27,10,26,27) end
    local f=u.find:IsShown() and 30 or 0
    W.at(u.find,9,46,body-18,26)
    local footer=M.db.native and 109 or 101
    u.timelineTop,u.timelineRoom=47+f,h-47-footer-f
    W.at(u.timeline,0,u.timelineTop,body,u.timelineRoom)
    W.at(u.empty,0,u.timelineTop,body,u.timelineRoom)
    W.at(u.latest,body-92,h-footer-27,84,22)
    W.at(u.panel,x+body,0,math.max(1,panel),h):SetShown(panel>0)
    W.at(u.memberSearch,7,9,158,28)
    W.at(u.panelList,0,46,172,h-46)
    W.at(u.tools,w-35,0,35,h)
    W.at(u.grip,10,h-24,23,23)
    W.at(u.sep,0,46,body,1)
    for i,b in ipairs(u.nav) do
        local step=math.min(43,(h-91)/(#u.nav-1))
        local y=i==#u.nav and h-42 or 49+(i-1)*step
        local height=math.min(step,37)
        W.at(b,2,y,40,height)
        W.at(b.indicator,0,(height-19)/2,2,19)
    end
    M.layoutInput(body,h)
    M.redraw,M.repanel=true,true
    M.render()
end

function M.buildUI()
    local r=W.round(W.frame(UIParent),9,W.base)
    u.root=r
    r:SetFrameStrata("DIALOG")
    r:SetFrameLevel(W.chatLevel)
    r:SetMovable(true)
    r:SetResizable(true)
    r:SetClampedToScreen(true)
    r:EnableMouse(true)
    r:SetShown(not M.db.hidden)
    M.ChannelBar:build()
    if M.LootFeed then M.LootFeed:build() end
    u.rail,u.center,u.chat=W.frame(r,W.dark),W.frame(r,W.list),W.frame(r)
    u.panel,u.tools=W.frame(r,W.list),W.frame(r,W.dark)
    u.me=W.at(W.avatar(u.rail),7,11,30,30)
    dragHandle(u.me)
    W.showAvatar(u.me,M.player,nil,W.mint)
    u.nav={}
    for i,item in ipairs(nav) do
        local b=W.button(u.rail,item[2],function(self)
            if item[1]=="markers" then M.Ground:toggle(self) else navigate(item) end
        end,item[1])
        b.indicator=W.at(W.frame(b,W.mint),0,9,2,19)
        b.badge=W.at(W.badge(b),23,0,19,13)
        b.icon:SetSize(21,21)
        u.nav[i]=b
    end
    u.search=W.field(u.center,"搜索玩家或频道",function() M.listOffset=0 M.invalidate() end)
    local function contactSearch()
        local term=u.search:GetText()
        if term=="" then return end
        if M.mode=="contacts" then
            local people=M.listItems(term)
            if #people==1 then
                local v=people[1]
                if M.battleOnly and v.bnet then M.BN.openFriend(v)
                elseif v.locked then u.status:SetText(v.locked.." · 暂不可邀请")
                elseif v.bnet and not M.checkBnet({[M.key(v.name)]=v}) then u.status:SetText("好友状态已变化，请重选")
                elseif v.remote then M.popup("clubTarget",{name=v.name,friend=v})
                else M.whisper(v.name) end
                return
            end
            if M.battleOnly or #people>1 or term:find("#",1,true) then
                u.status:SetText("请点击列表中的角色名") return
            end
        end
        if M.mode=="whispers" then
            local results=M.listItems(term)
            if #results==1 and results[1].bn then M.BN.open(results[1]) return end
            if M.bnOnly and #results==0 then u.status:SetText("请到通讯录搜索战网好友") return end
            for _,v in ipairs(results) do
                if v.bn or v==M.Live.inbox then u.status:SetText("请选择要回复的会话") return end
            end
        end
        if term:find("#",1,true) then u.status:SetText("请到通讯录搜索战网好友") return end
        M.whisper(term)
    end
    u.search:SetScript("OnEnterPressed",function(self)
        if M.mode=="contacts" or M.mode=="whispers" then contactSearch() end
    end)
    local function privateFilter(only)
        M.Live.hideInbox()
        M.bnOnly,M.listOffset=only,0
        u.search:SetText("")
        u.search.hint:SetText(only and "搜索战网昵称" or "搜索私聊或战网昵称")
        M.render()
    end
    u.allPrivate=W.round(W.button(u.center,"全部私聊",function() privateFilter(false) end),5,W.active)
    u.bnFilter=W.round(W.button(u.center,"战网",function() privateFilter(true) end),5,W.line)
    u.battle=W.round(W.button(u.center,"战网好友",function()
        M.battleOnly=not M.battleOnly
        M.listOffset=0
        u.search:SetText("")
        if M.battleOnly then M.bnetList(true) end
        M.render()
    end),5,W.line)
    u.battle.tip="查看战网好友 · 左键战网私聊，右键选角色邀请"
    u.friend=W.round(W.button(u.center,"加好友",M.addBattleFriend),5,W.line)
    u.friend.tip="打开游戏的添加好友窗口"
    u.invitations=W.round(W.button(u.center,"收到的邀请",function() M.popup("clubInbox") end),5,W.active)
    W.tint(u.invitations.text,W.mint)
    u.add=W.button(u.center,"新建私聊 · 右键发起群聊",function(_,key)
        if key=="RightButton" or M.mode=="clubs" then M.popup("clubNew") return end
        if u.search:GetText()~="" then contactSearch()
        else navigate({"contacts"}) u.search:SetFocus() end
    end,"plus")
    u.add:RegisterForClicks("LeftButtonUp","RightButtonUp")
    W.round(u.add,5,W.line)
    u.list=list(u.center,"listOffset")
    u.drag=W.frame(u.chat)
    dragHandle(u.drag)
    u.headAvatar=W.avatar(u.chat)
    u.title=W.text(u.chat,14,W.white)
    u.sub=W.text(u.chat,10,W.subtle)
    u.craftSwitch=M.Notices.craftButton(u.chat)
    u.craftSwitch:SetFrameLevel(u.drag:GetFrameLevel()+2)
    u.craftSwitch:Hide()
    u.find=W.field(u.chat,"搜索本会话的消息或玩家",function() M.offset,M.scrollPixels=0,0 M.invalidate(true) end)
    u.find:Hide()
    u.findBtn=W.button(u.chat,"搜索记录",function()
        u.find:SetShown(not u.find:IsShown())
        if u.find:IsShown() then u.find:SetFocus() else u.find:SetText("") u.find:ClearFocus() end
        M.layout()
    end,"find")
    u.pin=W.button(u.chat,"置顶或取消置顶",function()
        local t=M.current() t.pinned=not t.pinned M.listOffset=0 M.render()
    end,"pin")
    u.mute=W.button(u.chat,"切换免打扰",function()
        local t=M.current() t.muted=not t.muted M.render()
        if t.muted then M.Overlay:clear(t.id) end
    end,"bell")
    u.invite=W.round(W.button(u.chat,"邀请群成员",function()
        local t=M.current()
        if M.Groups.active(t) then M.popup("addGroup",t)
        elseif t.kind=="CHANNEL" and M.groupName(t.name) then M.popup("clubNew",t.groupTitle or M.groupName(t.name)) end
    end,"plus"),6,W.active)
    u.invite:SetFrameLevel(u.drag:GetFrameLevel()+2)
    W.glyph(u.invite.icon,"plus",W.mint)
    u.more=W.button(u.chat,"更多选项",function() M.popup(M.Groups.active(M.current()) and "club" or "more") end,"more")
    u.miniClose=W.button(u.chat,"收起会话",M.collapse,"close")
    u.actions={u.findBtn,u.pin,u.mute,u.more}
    u.memberSearch=W.field(u.panel,"搜索成员",function() M.panelOffset=0 M.invalidate(false,true) end)
    u.panelList=list(u.panel,"panelOffset")
    W.at(W.button(u.tools,"收起 MUGE Chat",M.toggle,"close"),2,7,31,31)
    for i,item in ipairs(side) do
        W.at(W.button(u.tools,item[2],i==1 and members or function() navigate(item) end,item[1]),2,50+(i-1)*37,31,31)
    end
    u.grip=W.button(u.tools,"拖动调整大小",nil,"grip")
    u.grip:SetScript("OnMouseDown",function(_,button) if button=="LeftButton" then beginMove(true) end end)
    u.grip:SetScript("OnMouseUp",function(_,button)
        if not button or button=="LeftButton" then finishMove() end
    end)
    u.sep=W.frame(u.chat,W.line)
    M.buildTimeline()
    M.buildInput()
    M.Copy:build()
    M.buildPopup()
    r:SetScript("OnHide",function()
        saveRect()
        if M.NoticeHistory.kind then M.NoticeHistory:close() end
        M.Copy:close()
        M.Dock:release(true)
        M.closePopup()
        for _,e in ipairs({u.input,u.search,u.find,u.memberSearch,u.worldDraft}) do e:ClearFocus() end
    end)
    M.place()
end
