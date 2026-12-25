local _,M=...
local W,u=M.W,M.ui
local O={cards={},drafts={},max=3,lanes={},byZone={}}
-- Each area has its own three reusable slots. The actual reply editor is
-- shared so two cards cannot claim the single Blizzard chat edit box.
-- Last field is the first card's horizontal center in the reference UI.
local REF_WIDTH,REF_CARD=1920,338
O.zones={
    {"social","公会","公会、官员、MUGE 群聊",301},
    {"near","附近","说、喊",652},
    {"direct","私聊","私聊",994},
    {"team","队伍","小队、团队、副本及领袖",1336},
    {"public","公共","公共及自定义频道",1676},
}
local destinations={GROUP="social",WHISPER="direct",PARTY="team",RAID="team",INSTANCE_CHAT="team",
    GUILD="social",OFFICER="social",SAY="near",YELL="near"}
function O:zone(t)
    if not M.db.overlay.split then return self.lanes[1] end
    if t.kind=="CHANNEL" and M.groupName(t.name) then return self.byZone.social end
    return self.byZone[destinations[t.kind] or "public"]
end
M.Overlay=O

-- rule key, display label, default (0 silent, 1 out of combat, 2 always), priority
O.rules={
    {"WHISPER","私聊",2,5},{"MENTION","@我",2,6},{"GUILD","公会",2,2},
    {"OFFICER","官员",2,2},{"INSTANCE_CHAT","副本队伍",2,3},
    {"PARTY","小队",2,3},{"PARTY_LEADER","小队队长",2,3,"PARTY"},{"RAID","团队",2,3},
    {"RAID_LEADER","团队领袖",2,4},{"RAID_WARNING","团队警报",2,4,"RAID_LEADER"},
    {"BIGFOOT","大脚世界",0,1,"WORLD"},{"LFG","寻求组队",0,1,"PUBLIC"},
    {"GENERAL","综合",0,1},{"TRADE","交易",0,1},{"WORLD","其他世界",0,1},
    {"SAY","说",2,1},{"YELL","喊",2,1},{"PUBLIC","其他及自定义",2,1},
}
local groups={["综合"]="GENERAL",["交易"]="TRADE",["世界"]="WORLD",["寻求组队"]="LFG"}
local rank={}
for _,r in ipairs(O.rules) do rank[r[1]]=r[4] end
local labels={RAID="团队",RAID_LEADER="团长",RAID_WARNING="警报",PARTY="小队",PARTY_LEADER="队长",
    GUILD="公会",OFFICER="官员",BN_WHISPER="战网",WHISPER="私聊",INSTANCE_CHAT="副本",INSTANCE_CHAT_LEADER="副本",SAY="说",YELL="喊",SYSTEM="系统"}
local function limit(value,min,max,fallback)
    return type(value)=="number" and M.clamp(value,min,max) or fallback
end

function O:settings(old)
    local d=type(old)=="table" and old or {}
    d.enabled=d.enabled~=false
    M.Sound:init(d)
    d.chip=d.chip~=false
    d.bar=d.bar~=false
    -- Game events always use the silent feed, including upgrades from cards.
    d.lootFeed,d.lootDismissed=nil,nil
    if type(d.barX)~="number" or type(d.barY)~="number" then d.barX,d.barY=nil,nil end
    d.key=d.key~=false
    d.alpha=limit(d.alpha,0.45,1,0.92)
    d.width=limit(d.width,270,470,REF_CARD)
    d.split=d.split~=false
    d.areas=type(d.areas)=="table" and d.areas or {}
    -- The old layout saved corner coordinates for every zone. Only deliberate
    -- moves in the new layout override its responsive middle row.
    for _,v in ipairs(self.zones) do
        local pos=d.areas[v[1]]
        if type(pos)=="table" and pos.manual==true and type(pos.x)=="number" and type(pos.y)=="number" then
            d.areas[v[1]]={manual=true,x=M.clamp(pos.x,0,1),y=M.clamp(pos.y,0,1)}
        else d.areas[v[1]]={} end
    end
    d.x=limit(d.x,0,1,0.014)
    d.y=limit(d.y,0,1,0.56)
    local saved=type(d.rules)=="table" and d.rules or {}
    d.rules={}
    for _,r in ipairs(self.rules) do
        local n=saved[r[1]]
        -- Preserve existing grouped choices when splitting a rule on upgrade.
        if n==nil and r[5] then n=saved[r[5]] end
        if n~=0 and n~=1 and n~=2 then n=r[3] end
        d.rules[r[1]]=n
    end
    return d
end

function O:mentions(body)
    if not body:find("@",1,true) and not body:find("＠",1,true) then return false end
    local text=body:gsub("＠","@")
    local name=M.key(M.player)
    return M.matches(text,"@"..name) or M.matches(text,"@"..name:gsub("%s+",""))
end

local function category(t,m)
    if t.kind=="GROUP" then return "GUILD" end
    if t.kind=="CHANNEL" then
        if M.worldName(t.name) then return "BIGFOOT" end
        return groups[M.channelCategory(t.name)] or "PUBLIC"
    end
    if m.channel=="RAID_WARNING" or m.channel=="PARTY_LEADER" then return m.channel end
    if t.kind=="RAID" and m.leader then return "RAID_LEADER" end
    return t.kind
end

function O:priority(t,m,active)
    if t.kind=="SYSTEM" then return end
    local d=M.db.overlay
    if not d.enabled or t.muted then return end
    -- A self-tell is also an incoming whisper. Its single inbound event
    -- produces one notification, even during a test in the open thread.
    if not m.selfTell and (active or m.isSelf) then return end
    local key=category(t,m)
    local min=(self.combat or M.read(InCombatLockdown)) and 2 or 1
    local custom=t.notifyRule
    if custom==0 or custom==1 or custom==2 then
        if custom>=min then return m.mention and rank.MENTION or rank[key] end
        return
    end
    if m.mention and d.rules.MENTION>=min then return rank.MENTION end
    if (d.rules[key] or 0)>=min then return rank[key] end
end

local GAP=8
local function cancel(c)
    c.token=nil
    if c.timer then c.timer:Cancel() c.timer=nil end
    if c.fadeIn then c.fadeIn:Stop() c.fadeOut:Stop() end
end
local function fade(c,from,to,duration)
    local group=c:CreateAnimationGroup()
    if group.SetToFinalAlpha then group:SetToFinalAlpha(true) end
    local anim=group:CreateAnimation("Alpha")
    anim:SetFromAlpha(from)
    anim:SetToAlpha(to)
    anim:SetDuration(duration)
    return group
end
local function after(c,delay,fn)
    local token={}
    c.token=token
    local function tick()
        if c.token~=token then return end
        c.timer,c.token=nil,nil
        fn()
    end
    if C_Timer.NewTimer then c.timer=C_Timer.NewTimer(delay,tick) else C_Timer.After(delay,tick) end
end
local function pause(c)
    if not c.entry then return end
    if c.deadline then c.remaining=math.max(0.5,c.deadline-GetTime()) end
    c.deadline=nil
    cancel(c)
    c:SetAlpha(1)
end
local function arm(c)
    if not c.entry or c.hover or c==O.selected or c==O.contextCard or O.moving==c.lane then return end
    c.deadline=GetTime()+c.remaining
    after(c,c.remaining,function()
        if c.hover or c==O.selected then return end
        if c.fadeOut then c.fadeOut:Play() else O:remove(c) end
    end)
end
local function begin(c,animate)
    cancel(c)
    c:SetAlpha(1)
    c:Show()
    if animate and c.fadeIn and not c.hover then c:SetAlpha(0) c.fadeIn:Play() end
    c.remaining=(c.entry.preview=="area" and 45 or c.entry.t.kind=="WHISPER" and 8 or 5)+(animate and 0.17 or 0)
    arm(c)
end

local function position(lane)
    local d=M.db.overlay
    return d.split and d.areas[lane.key] or d
end

function O:layout(only)
    if not self.anchor then return end
    if not only then
        for _,lane in ipairs(self.lanes) do self:layout(lane) end
        return
    end
    local d=M.db.overlay
    local sw,sh=UIParent:GetWidth(),UIParent:GetHeight()
    -- Reserve space for two cards and a full reply below the first card's
    -- anchor. Empty columns never move a live click target.
    local n=d.split and #self.zones or 1
    local size=M.db.fontSize-1
    local textHeight=math.max(32,2*math.ceil(size*1.30))
    local cardHeight=36+textHeight
    local h=(cardHeight+GAP)*2+201
    local space=(n+1)*GAP
    local minHeight=d.split and (2*(h+12)-cardHeight) or h+24
    -- Keep the reference centers at smaller resolutions. Fit the card width
    -- first, then scale the lane once its reply editor reaches 270 units.
    local minWidth=d.split and REF_WIDTH*270/REF_CARD or 270+space
    local scale=math.min(1,sw/minWidth,sh/minHeight)
    sw,sh=sw/scale,sh/scale
    local unit=sw/REF_WIDTH
    local width=d.split and d.width*math.min(1,unit) or d.width
    local w=math.max(270,math.floor(math.min(width,(sw-space)/n)+.0001))
    local a,pos=only.anchor,position(only)
    if self.moving~=only then
        a:SetScale(scale)
        a:SetSize(w,h)
        a:ClearAllPoints()
        local x,y
        if d.split and not pos.manual then
            -- Align the first card, not the entire (usually empty) stack.
            y=math.floor((sh-cardHeight)/2+.5)
            if w<=REF_CARD*unit+.0001 then
                x=math.floor(self.zones[only.column][4]*unit-w/2+.5)
            else
                -- Enlarged cards can use the side margins to avoid overlaps.
                local rowWidth=n*w+(n-1)*GAP
                x=math.floor((sw-rowWidth)/2+.5)+(only.column-1)*(w+GAP)
            end
        else
            x,y=pos.x*(sw-w),pos.y*(sh-h)
        end
        a:SetPoint("TOPLEFT",UIParent,"TOPLEFT",math.floor(x),-math.floor(y))
    end
    local y=0
    for _,c in ipairs(only.cards) do
        if c.entry then
            if c==self.selected then
                self.reply:SetScale(scale)
                self.reply:ClearAllPoints()
                self.reply:SetPoint("TOPLEFT",a,"TOPLEFT",0,-y)
                self.reply:SetWidth(w)
                self:layoutReply(w)
                y=y+self.reply:GetHeight()+GAP
            else
                W.at(c,0,y,w,cardHeight)
                local e=c.entry
                local label=e.tag
                c.tag:SetText(label)
                local room=w-(c.open:IsShown() and 168 or 126)
                local tagW=M.clamp(W.measure(c.tag),24,math.min(63,room-53))
                local nameW=e.m.live and room-tagW or math.min(room-tagW,W.measure(c.name))
                W.at(c.avatar,13,15,38,38)
                W.at(c.name,62,9,nameW,19)
                W.at(c.tag,70+nameW,10,tagW,18)
                W.at(c.open,w-97,7,38,22)
                W.at(c.stamp,w-56,9,43,19)
                W.at(c.replyIcon,w-54,11,15,15)
                W.at(c.replyText,w-38,9,26,19)
                W.font(c.text,size)
                W.at(c.text,62,30,w-74,textHeight)
                W.color(c,c.hover and W.incoming or W.list,d.alpha)
                y=y+cardHeight+GAP
            end
        else
            -- Keep live targets stationary when the card above expires.
            y=y+cardHeight+GAP
        end
    end
end

function O:drag(lane)
    if self.moving then return end
    self.moving=lane
    for _,c in ipairs(lane.cards) do pause(c) end
    lane.anchor:StartMoving()
end
function O:drop()
    local lane=self.moving
    if not lane then return end
    local a=lane.anchor
    a:StopMovingOrSizing()
    self.moving=nil
    local scale=a:GetEffectiveScale()/UIParent:GetEffectiveScale()
    local sw,sh=UIParent:GetWidth()/scale,UIParent:GetHeight()/scale
    local pos=position(lane)
    local left,bottom=a:GetLeft(),a:GetBottom()
    if left and bottom then
        if M.db.overlay.split then pos.manual=true end
        pos.x=M.clamp(left/math.max(1,sw-a:GetWidth()),0,1)
        pos.y=M.clamp((sh-bottom-a:GetHeight())/math.max(1,sh-a:GetHeight()),0,1)
    end
    self:layout(lane)
    for _,c in ipairs(lane.cards) do arm(c) end
end

function O:remove(c,skip)
    if c==self.contextCard then self.menu:Hide() end
    if c==self.selected then self:closeReply(true) end
    cancel(c)
    M.Live.erase(c)
    c.entry,c.hover,c.deadline,c.remaining=nil,nil,nil,nil
    c:Hide()
    if not skip then self:layout(c.lane) end
end
function O:clear(id,erase)
    if self.moving then self:drop() end
    local changed=false
    for _,c in ipairs(self.cards) do
        if c.entry and (not id or c.entry.t.id==id) then self:remove(c,true) changed=true end
    end
    if erase and id then self.drafts[id]=nil end
    if changed then self:layout() end
end
function O:combatChanged(on)
    self.combat=on
    if on then self:refilter() end
    if M.LootFeed then M.LootFeed:refresh() end
end
function O:refilter()
    for _,c in ipairs(self.cards) do
        local e=c.entry
        if e and c~=self.selected and not e.preview and not self:priority(e.t,e.m,false) then self:remove(c,true) end
    end
    self:layout()
end
local function showCount(c)
    local e=c.entry
    W.count(c.count,e.extra>0 and e.extra+1 or 0)
end
local noticeBody={.79,.81,.83}
local function paint(c,e)
    local m=e.m
    M.Live.erase(c)
    c.name:SetShown(not m.live)
    c.text:SetShown(not m.live)
    if c.SetHyperlinksEnabled then c:SetHyperlinksEnabled(not m.live) end
    local yellow=m.channel=="SYSTEM" and W.systemYellow
    c.replyText:SetText(e.preview=="area" and "关闭" or (m.live and e.t.kind~="WHISPER" or m.system or M.attachmentKind(m)) and "查看" or "回复")
    c.open:SetShown(not e.preview and not m.system and not m.live)
    c.open.tip="打开完整会话  ·  "..M.chatTitle(e.t)
    local accent=m.mention and W.gold or e.t.kind=="WHISPER" and W.mint or m.leader and W.gold or {0.54,0.75,0.99}
    W.showAvatar(c.avatar,m.sender,nil,accent,m.senderClass)
    W.tint(c.tag,yellow or accent)
    W.tint(c.text,yellow or noticeBody)
    W.tint(c.stamp,yellow or W.muted)
    c.name:SetText(m.sender)
    local color=W.classColor(m.senderClass)
    W.tint(c.name,yellow or {.54+color[1]*.46,.54+color[2]*.46,.54+color[3]*.46})
    c.stamp:SetShown(not c.hover)
    c.replyIcon:SetShown(c.hover==true)
    c.replyText:SetShown(c.hover==true)
    c.stamp:SetText(date("%H:%M",m.timestamp))
    M.Links:write(c,c.text,M.bubbleText(m))
    showCount(c)
end

function O:restoreWhisper(serial,t,m)
    for _,c in ipairs(self.cards) do
        local e=c.entry
        if e and e.m.liveSerial==serial then
            if m.ad or t.muted then self:remove(c) return end
            e.t,e.m=t,m
            e.tag=(m.mention and "@我 · " or "")..(labels[m.channel] or M.chatTitle(t))
            paint(c,e)
            self:layout(c.lane)
            return
        end
    end
end

function O:push(t,m,priority,preview,area)
    local lane=area or self:zone(t)
    local free,similar,weak
    for _,c in ipairs(lane.cards) do
        local old=c.entry
        if not old then free=free or c
        elseif c~=self.selected and c~=self.contextCard and not c.hover and self.moving~=lane then
            if old.t==t and old.priority<=priority then similar=c end
            if not weak or old.priority<weak.entry.priority or
                (old.priority==weak.entry.priority and old.serial<weak.entry.serial) then weak=c end
        end
    end
    local c=free or similar or weak
    if not c or (not free and c.entry.priority>priority) then
        local keep=weak or lane.cards[self.max]
        if keep==self.selected then keep=lane.cards[1] end
        keep.entry.extra=keep.entry.extra+1
        showCount(keep)
        return
    end
    self.serial=(self.serial or 0)+1
    local e={t=t,m=m,serial=self.serial,priority=priority,preview=preview,
        tag=m.loot and "战利品" or (m.mention and "@我 · " or "")..(labels[m.channel] or M.chatTitle(t)),
        extra=c.entry and c.entry.extra+1 or 0}
    local animate=not c.entry
    c.entry=e
    paint(c,e)
    self:layout(lane)
    begin(c,animate)
    return c
end

-- Open the exact source thread, even for a leader, private group or numbered
-- channel. Never turn the sender into a new whisper or read a different chat.
function O:openConversation(c)
    local e=c and c.entry
    if not e or e.preview or self.moving then return end
    local t=e.t
    if t==M.Live.inbox then
        M.Live.open(t,e.m.liveSerial)
        return
    end
    if M.db.threads[t.id]~=t then self:remove(c) return end
    local reply=self.selected and self.reply
    local dock=M.Dock.live
    local editor=reply and (not reply.usingNative and reply.edit or dock and dock.slot==reply.slot and dock.box)
    local drafting=editor and (M.read(editor.GetText,editor)~="" or M.read(editor.IsInIMECompositionMode,editor))
    if drafting or not M.Dock:canSwitch(t) then
        local hint="请先处理当前草稿，再打开会话"
        if reply then reply.hint:SetText(hint)
        elseif M.db.hidden then M.print(hint) else u.status:SetText(hint) end
        return
    end
    if self.contextCard then self.menu:Hide() end
    if reply and self.selected.entry.t~=t then self:closeReply() end
    if not M.select(t.id) then return end
    u.search:SetText("")
    u.search.hint:SetText("搜索玩家或频道")
    M.listOffset=0
    if M.db.hidden or M.compact then M.expand(true) else M.render() end
    if e.m.live and t.kind=="WHISPER" then M.focusInput() end
    return true
end

-- Pause just this card while the menu is up. A burst in the same lane
-- must never swap the sender underneath a pending invitation.
local function newMenu()
    local p=W.cursorPanel("MUGEChatToastActions",194)
    p.rows={}
    p.hint=W.text(p,11,W.gold,"CENTER")
    p.release=function()
        local c=O.contextCard
        O.contextCard=nil
        for _,b in ipairs(p.rows) do b.action=nil b:Hide() end
        if c and c.entry then
            c.remaining=math.max(1.5,c.remaining or 0)
            arm(c)
        end
    end
    return p
end

local function playerMenu(c)
    local e=c.entry
    if not e or O.moving then return end
    local m,t=e.m,e.t
    if e.preview=="area" or m.live or m.system or t.kind=="SYSTEM" then O:remove(c) return end
    if GameTooltip then GameTooltip:Hide() end
    if M.Copy.offerPanel then M.Copy.offerPanel:Hide() end
    O.menu=O.menu or newMenu()
    local p=O.menu
    p:Hide()
    O.contextCard=c
    pause(c)
    local contact,reason
    if t.bn then contact,reason=M.BN.contact(t)
    elseif not m.isSelf and not m.selfTell and e.preview~="self" then
        contact,reason=M.playerContact({name=m.sender})
    end
    local name=contact and contact.name or m.sender
    local display=name:gsub("@%d+$",""):gsub("#%d+$","")
    p.title:SetText((e.preview and "预览 · " or "")..display)
    local n=0
    local function hint(text)
        W.at(p.hint,5,34+n*26,184,22)
        p.hint:SetText(text or "")
        p.hint:SetShown(text~=nil)
        p:SetHeight(39+n*26+(text and 23 or 0))
    end
    local function add(label,action,localOnly)
        n=n+1
        local b=p.rows[n]
        if not b then
            b=W.at(W.button(p,"",function(btn) if btn.action then btn.action() end end),6,33+(n-1)*26,182,26)
            p.rows[n]=b
        end
        b.text:SetText(label)
        W.tint(b.text,label=="收起通知" and W.muted or W.white)
        b.action=function()
            if O.contextCard~=c or c.entry~=e then p:Hide() return end
            if not localOnly then
                if e.preview then hint("仅预览，不会发出邀请或消息") return end
                if M.db.threads[t.id]~=t then p:Hide() return end
            end
            action()
        end
        b:Show()
    end
    local remote=contact and M.remoteRealm(name)
    if t.bn or contact then
        add((t.bn or remote) and "战网悄悄话" or "悄悄话",function()
            p:Hide()
            if t.bn then M.openCompact(t)
            elseif remote then
                if M.db.hidden or M.compact then M.expand() end
                M.BN.openFriend(contact.friend)
            else M.openCompact(M.private(name)) end
        end)
    end
    if contact then
        local function invite(guild)
            local ok,why=M.invitePlayer(contact,guild)
            if ok then p:Hide() else hint(why) end
        end
        add("邀请入队",function() invite(false) end)
        if not remote then add("邀请加入公会",function() invite(true) end) end
        add("邀请进群",function()
            local target,why=M.playerContact(contact)
            if not target then hint(why) return end
            p:Hide()
            if M.db.hidden or M.compact then M.expand() end
            M.popup("clubTarget",target)
        end)
    end
    if contact or not t.bn and (m.selfTell or e.preview=="self") then
        add("复制角色名",function() p:Hide() M.Copy:offerName(name) end,true)
    end
    add("复制消息",function() p:Hide() M.Copy:offer(M.Copy.plain(M.bubbleText(m))) end,true)
    add("收起通知",function() O:remove(c) end,true)
    hint(reason)
    p:Show()
end

local function card(lane)
    local c=W.button(lane.anchor,nil,function(self,key)
        if self.mugeHover and key=="LeftButton" then return end
        if key=="RightButton" then return playerMenu(self) end
        if O.contextCard then O.menu:Hide() end
        if self.entry and self.entry.preview=="area" then O:remove(self)
        elseif self.entry and self.entry.m.live and not O.moving then O:openConversation(self)
        elseif self.entry and not O.moving and M.attachmentKind(self.entry.m) then
            local t,message=self.entry.t,self.entry.m
            if M.db.threads[t.id]~=t then return end
            if M.select(t.id) then
                if M.db.hidden then M.expand() end
                M.openAttachment(message)
            end
        elseif self.entry and self.entry.m.system and not O.moving then
            local t=self.entry.t
            if M.select(t.id,nil,nil,self.entry.m.loot~=nil) and M.db.hidden then M.expand() end
        elseif self.entry and not O.moving then pause(self) O:openReply(self) end
    end)
    c.lane=lane
    c:RegisterForClicks("LeftButtonUp","RightButtonUp")
    c:RegisterForDrag("LeftButton")
    c:SetScript("OnDragStart",function() O:drag(lane) end)
    c:SetScript("OnDragStop",function() if O.moving==lane then O:drop() end end)
    W.round(c,10,W.list)
    c.hi:SetColorTexture(0,0,0,0)
    local function hover(self,on)
        self.hover=on or nil
        self.stamp:SetShown(not on)
        self.replyText:SetShown(on)
        self.replyIcon:SetShown(on)
        W.color(self,on and W.incoming or W.list,M.db.overlay.alpha)
        if on then pause(self) else arm(self) end
    end
    c:SetScript("OnEnter",function(self) hover(self,true) end)
    c:SetScript("OnLeave",function(self) hover(self,false) end)
    -- Keep a dedicated hit target next to the clock. Hovering it also pauses
    -- expiry so an incoming message can't replace the target under the mouse.
    c.open=W.round(W.button(c,"打开",function(_,key)
        if key=="RightButton" then playerMenu(c) else O:openConversation(c) end
    end),5,W.active)
    W.font(c.open.text,11)
    W.tint(c.open.text,W.mint)
    c.open:RegisterForClicks("LeftButtonUp","RightButtonUp")
    c.open:HookScript("OnEnter",function() hover(c,true) end)
    c.open:HookScript("OnLeave",function() hover(c,false) end)
    c.avatar=W.avatar(c)
    c.count=W.at(W.badge(c),39,7,14,14)
    c.count:SetFrameLevel(c.avatar:GetFrameLevel()+2)
    c.tag=W.text(c,10,W.mint)
    c.name=W.text(c,13)
    c.stamp=W.text(c,10,W.muted,"RIGHT")
    c.replyIcon=W.icon(c,"reply",15)
    W.glyph(c.replyIcon,"reply",W.mint)
    c.replyText=W.text(c,11,W.mint,"RIGHT")
    c.replyText:SetText("回复")
    c.text=W.text(c,12,{.79,.81,.83})
    M.Links:attach(c)
    c.text:SetWordWrap(true)
    c.text:SetJustifyV("TOP")
    if c.text.SetNonSpaceWrap then c.text:SetNonSpaceWrap(true) end
    if c.text.SetMaxLines then c.text:SetMaxLines(2) end
    if c.CreateAnimationGroup then
        c.fadeIn=fade(c,0,1,0.17)
        c.fadeOut=fade(c,1,0,0.32)
        c.fadeIn:SetScript("OnFinished",function() c:SetAlpha(1) end)
        c.fadeOut:SetScript("OnFinished",function()
            if c.entry and not c.hover and c~=O.selected and c~=O.contextCard then O:remove(c) end
        end)
    end
    c:Hide()
    return c
end

function O:build()
    self.anchor=CreateFrame("Frame",nil,UIParent)
    self.anchor:SetFrameStrata("HIGH")
    self.anchor:SetAllPoints(UIParent)
    self.anchor:EnableMouse(false)
    for i,v in ipairs(self.zones) do
        local lane={key=v[1],column=i,anchor=W.frame(self.anchor),cards={}}
        lane.anchor:SetMovable(true)
        lane.anchor:SetClampedToScreen(true)
        lane.anchor:EnableMouse(false)
        self.lanes[#self.lanes+1]=lane
        self.byZone[lane.key]=lane
        for i=1,self.max do
            local c=card(lane)
            lane.cards[i]=c
            self.cards[#self.cards+1]=c
        end
    end
    self:buildReply()
    self:layout()
end

function O:resume(c)
    c.hover=nil
    c.remaining=math.max(c.remaining or 0,1.5)
    c:Show()
    arm(c)
end
