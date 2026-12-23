local _, M = ...
local W,u=M.W,M.ui

local function bubble()
    local b=W.button(u.canvas,nil,function(self,key)
        local m=self.message
        if key=="RightButton" then
            self.toggleStar()
        elseif not m.system and not m.isSelf then
            local t=M.db.threads[m.conversationId]
            if t and t.bn then M.BN.open(t) else M.whisper(m.sender) end
        end
    end)
    b.toggleStar=function()
        M.Copy:close()
        b.message.favorite=not b.message.favorite
        M.invalidate(true)
    end
    b:RegisterForClicks("LeftButtonUp","RightButtonUp")
    b.hi:SetColorTexture(0,0,0,0)
    b.avatar=W.avatar(b)
    local function playerClick(_,key)
        local m=b.message
        if not m or m.system then return end
        if m.isSelf then
            if key=="RightButton" then M.Copy:offerName(M.player) end
            return
        end
        local t=M.db.threads[m.conversationId]
        if t and t.bn then
            if key=="RightButton" then M.BN.menu(t) else M.BN.open(t) end
            return
        end
        if key=="RightButton" then M.playerMenu({name=m.sender})
        else M.whisper(m.sender) end
    end
    for _,field in ipairs({"avatarClick","nameClick"}) do
        local hit=W.button(b,nil,playerClick)
        hit:RegisterForClicks("LeftButtonUp","RightButtonUp")
        hit.hi:SetColorTexture(0,0,0,0)
        b[field]=hit
    end
    b.avatarClick:SetAllPoints(b.avatar)
    b.by=W.text(b,11,W.muted)
    b.time=W.text(b,10,W.subtle)
    b.body=W.round(W.frame(b),6,W.incoming)
    b.tail=W.icon(b.body,"tailLeft",10)
    b.links=W.frame(b.body)
    b.links:SetAllPoints(b.body)
    b.text=W.text(b.links,13,W.white)
    b.text:SetWordWrap(true)
    if b.text.SetNonSpaceWrap then b.text:SetNonSpaceWrap(true) end
    b.text:SetJustifyV("TOP")
    b.text:SetSpacing(1)
    b.copyBox=M.Copy:surface(b)
    M.Links:attach(b.links,b)
    b.attachment=W.button(b.body,nil,nil)
    b.attachment:SetAllPoints(b.body)
    b.attachment:SetFrameLevel(b.copyBox:GetFrameLevel()+2)
    b.attachment:RegisterForClicks("LeftButtonUp","RightButtonUp")
    b.attachment:SetScript("OnClick",function(_,key)
        if key=="RightButton" then b.toggleStar()
        elseif b.message then M.openAttachment(b.message) end
    end)
    b.accent=W.frame(b.body,W.gold)
    b:SetScript("OnEnter",function(self)
        self.hover=true
        W.color(self.body,self.over)
        self.tail:SetVertexColor(unpack(self.over))
    end)
    b:SetScript("OnLeave",function(self)
        self.hover=nil
        W.color(self.body,self.fill)
        self.tail:SetVertexColor(unpack(self.fill))
    end)
    return b
end

local outHover,sysFill={.47,.84,.54},{.16,.17,.18}
local function bind(b,m,w)
    local own,sys=m.isSelf,m.system
    local global=m.channel=="SYSTEM" and m.conversationId=="SYSTEM"
    local c=own and W.muted or m.senderClass and W.classColor(m.senderClass) or W.muted
    if m.leader or m.mention or sys then c=W.gold end
    local prefix=m.leader and "领袖  " or m.mention and "@我  " or ""
    local label=prefix..m.sender
    if global then label,c=M.Notices.label(m) end
    if m.favorite then label="★  "..label end
    b.by:SetText(label)
    W.tint(b.by,c)
    W.tint(b.time,global and W.systemYellow or W.subtle)
    b.by:SetJustifyH(own and "RIGHT" or "LEFT")
    b.time:SetText(date("%H:%M",m.timestamp))
    b.time:SetJustifyH(own and "RIGHT" or "LEFT")
    b.message=m
    b.tip=nil
    b.avatar:SetShown(not sys)
    b.tail:SetShown(not sys)
    local indent=45
    if not sys then
        W.at(b.avatar,own and w-37 or 10,2,27,27)
        W.showAvatar(b.avatar,m.sender,nil,c,m.senderClass)
    end
    local maxWidth=global and w-112 or math.floor(math.min(w*(sys and .84 or .75),w-90))
    W.font(b.text,M.db.fontSize)
    W.font(b.copyBox,M.db.fontSize)
    b.text:SetWidth(maxWidth)
    b.attachment:SetShown(M.attachmentKind(m)~=nil)
    M.Links:write(b.links,b.text,M.bubbleText(m))
    local width=M.clamp(W.measure(b.text),15,maxWidth)
    local px,py=global and 4 or 8,global and 2 or 4
    W.at(b.text,px,py,width)
    local h=math.max(16,M.db.fontSize+3,math.ceil(b.text:GetStringHeight()))+2*py
    b.avatarClick:SetShown(not sys)
    if global then
        W.at(b.by,9,0,43,20)
        W.at(b.time,w-43,0,36,20)
        W.at(b.body,52,0,width+2*px,h)
        b.nameClick:Hide()
    else
        local x=own and w-indent-width-2*px or sys and (w-width-2*px)/2 or indent
        local nameWidth=math.min(w-indent-63,W.measure(b.by))
        local start=sys and (w-nameWidth-40)/2 or own and w-indent-nameWidth or indent
        W.at(b.by,start,0,nameWidth,14)
        W.at(b.nameClick,start,0,nameWidth,14):SetShown(not sys)
        W.at(b.time,own and start-42 or start+6+nameWidth,0,35,14)
        W.at(b.body,x,15,width+2*px,h)
    end
    b.fill=sys and sysFill or own and W.outgoing or m.groupInvite and W.active or W.incoming
    b.over=sys and sysFill or own and outHover or W.hover
    local fill=b.hover and b.over or b.fill
    W.color(b.body,fill)
    b.tail:ClearAllPoints()
    b.tail:SetSize(5,9)
    b.tail:SetPoint(own and "TOPLEFT" or "TOPRIGHT",b.body,own and "TOPRIGHT" or "TOPLEFT",own and -1 or 1,-7)
    W.glyph(b.tail,own and "tailRight" or "tailLeft",fill)
    local ink=global and (m.loot and W.white or c) or sys and W.muted or own and W.ink or W.white
    W.tint(b.text,ink)
    M.Copy:bind(b,m,width,h-2*py,ink,px,py)
    W.color(b.accent,m.groupInvite and W.mint or W.gold)
    W.at(b.accent,3,6,2,h-12):SetShown(m.mention or m.leader or m.groupInvite~=nil)
    return h+(global and 3 or 21)
end

-- Only the selected conversation contributes bubbles, scroll offsets and
-- search results. Game events scroll outside the conversation.
function M.filtered(t)
    local term=u.find:GetText()
    local stars=M.mode=="stars"
    local lootOnly=M.lootOnly and t.kind=="SYSTEM" and not stars
    local chat=M.Notices.messages(t)
    local live=term=="" and not stars and not lootOnly
    if live and (t.adCount or 0)==0 then return M.Live.merge(t,chat) end
    local result={}
    for _,m in ipairs(chat) do
        if not m.ad and (not lootOnly or m.loot) and (not stars or m.favorite) and
            (term=="" or M.matches(m.message,term) or M.matches(m.sender,term)) then
            result[#result+1]=m
        end
    end
    if live then return M.Live.merge(t,result) end
    return result
end

function M.renderTimeline()
    if M.Copy:holding() then return end
    for _,b in ipairs(u.pool) do
        if b.liveRow then b.liveRow:Hide() b.liveRow=nil end
    end
    if M.NoticeHistory.kind then M.NoticeHistory:render() end
    local msgs=M.filtered(M.current())
    local w,h=u.timeline:GetWidth(),u.timeline:GetHeight()
    M.offset=M.clamp(M.offset,0,math.max(0,#msgs-1))
    local i,n,total=#msgs-M.offset,0,0
    u.canvas:SetWidth(w)
    local pixels=M.scrollPixels or 0
    while i>0 and total<h+pixels+80 do
        n=n+1
        local b=u.pool[n] or bubble()
        u.pool[n]=b
        local m=msgs[i]
        if m.liveRow then
            b:Hide()
            b.liveRow=m
            b.rowHeight=M.Live.size(m,w-20)+5
        else
            b:Show()
            b.rowHeight=bind(b,m,w)
        end
        total=total+b.rowHeight
        i=i-1
    end
    for k=n+1,#u.pool do u.pool[k]:Hide() end
    local y=6
    for k=n,1,-1 do
        local b=u.pool[k]
        if b.liveRow then W.at(b.liveRow,10,y,w-20,b.rowHeight-5):Show()
        else W.at(b,0,y,w,b.rowHeight) end
        y=y+b.rowHeight
    end
    u.canvas:SetHeight(math.max(y,h))
    M.scrollPixels=M.clamp(pixels,0,math.max(0,y-h))
    local top=math.max(0,y-h-M.scrollPixels)
    u.timeline:SetVerticalScroll(top)
    u.empty:SetShown(n==0)
    u.empty:SetText(u.find:GetText()~="" and "没有找到匹配的消息" or
        M.mode=="stars" and "右键消息即可收藏" or M.lootOnly and "暂无掉落，打开拾取窗口后可查看" or "暂无记录，等待新消息")
    u.latest:SetShown(M.offset>0 or M.scrollPixels>0)
    u.canScrollBack=i>0 or y>h
end

function M.buildTimeline()
    M.NoticeHistory:build()
    u.timeline=W.frame(u.chat,nil,"ScrollFrame")
    u.canvas=W.frame(u.timeline)
    u.canvas:SetSize(1,1)
    u.timeline:SetScrollChild(u.canvas)
    u.pool={}
    u.empty=W.text(u.chat,13,W.muted,"CENTER")
    u.latest=W.button(u.chat,"回到最新",function() M.offset,M.scrollPixels=0,0 M.renderTimeline() end)
    W.round(u.latest,6,W.active)
    W.tint(u.latest.text,W.mint)
    u.latest:SetFrameLevel(u.timeline:GetFrameLevel()+8)
    W.wheel(u.timeline,function(delta)
        M.Copy:close()
        -- Pixels within the newest mounted row, then whole skipped rows.
        local y=u.timeline:GetVerticalScroll()
        if delta>0 and (not u.canScrollBack or y<1) then return end
        local pixels=(M.scrollPixels or 0)+(delta>0 and math.min(65,y) or -65)
        local newest=u.pool[1]
        if pixels<0 and M.offset>0 and newest then
            local nextMsg=M.filtered(M.current())
            while pixels<0 and M.offset>0 do
                M.offset=M.offset-1
                local m=nextMsg[#nextMsg-M.offset]
                if not m then break end
                local width=u.timeline:GetWidth()
                pixels=pixels+(m.liveRow and M.Live.size(m,width-20)+5 or bind(newest,m,width))
            end
        elseif delta>0 then
            -- One wheel step may span multiple compact rows.
            for _,row in ipairs(u.pool) do
                if (not row.liveRow and not row:IsShown()) or pixels<row.rowHeight then break end
                M.offset=M.offset+1
                pixels=pixels-row.rowHeight
            end
        end
        M.scrollPixels=math.max(0,pixels)
        M.renderTimeline()
    end)
end
