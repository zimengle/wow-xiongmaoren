-- A silent display for game events next to the independent chat entry.
-- Arrival times, animation and preview state live only for this display.
local _,M=...
local W=M.W
local F={rows={},max=5,lag=0,cycle=0}
M.LootFeed=F
local STAY,FADE,SLIDE=6,.8,.18
local LIFE=STAY+FADE
local MIN_WIDTH,MAX_WIDTH=290,404
local colors={PREVIEW=W.gold,LOOT={.32,1,.42},MONEY=W.systemYellow,["支出"]={1,.54,.35},CURRENCY={.48,.86,1},
    ["表情"]={1,.64,.28},["动作"]={1,.64,.28},["频道"]={.94,.74,.74},
    ["错误"]={1,.38,.35},["已屏蔽"]={1,.48,.43},["战网"]={.41,.82,1},
    ["荣誉"]={1,.86,.26},["信号"]={.72,.75,1},["外观"]={.93,.72,1},
    ["部落"]={1,.34,.3},["联盟"]={.36,.81,1},["中立"]=W.gold,
    ["技能"]={.64,.76,1},["经验"]={.75,.65,1},["声望"]={.7,.77,1},["首领"]={1,.55,.29},ROLL=W.gold}

function F:available()
    local d=M.db.overlay
    return self.frame and (d.chip or d.bar)
end

-- Only the default follows the bar. Store the fixed end of a manually
-- placed feed so changing the number of visible rows never shifts it.
local function minHeight()
    return 24+math.max(20,M.db.fontSize+6)
end
function F:preferredBounds()
    local sw,sh=UIParent:GetWidth(),UIParent:GetHeight()
    local w=math.min(MAX_WIDTH,sw-12)
    local h=24+math.max(104,sh*.21)
    local pos=M.db.feedPosition
    if type(pos)=="table" and type(pos.x)=="number" and type(pos.y)=="number" then
        local x=M.clamp(pos.x,0,sw-MIN_WIDTH)
        local y=M.clamp(pos.y,pos.down and minHeight() or 0,pos.down and sh or sh-minHeight())
        h=math.min(h,pos.down and y or sh-y)
        return x,pos.down and y-h or y,math.min(w,sw-x),h,not pos.down
    end
    local bar=M.ChannelBar.frame
    local up,room,gap=M.ChannelBar:popupSpace(90)
    h=math.max(minHeight(),math.min(room,h))
    local x=M.clamp(bar:GetLeft() or 0,0,sw-w)
    local y=(bar:GetBottom() or 0)+gap+(up and bar:GetHeight() or -h)
    return x,M.clamp(y,0,sh-h),w,h,up
end

function F:bounds()
    local x,y,w,h,up=self:preferredBounds()
    x,y,w,h=M.fitFeed(x,y,w,h,MIN_WIDTH,minHeight(),up)
    return x,y,w,h,up
end

local function anchor(f,x,y,h,up)
    f:ClearAllPoints()
    f:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT",UIParent,"BOTTOMLEFT",x,up and y or y+h)
end

-- Freeze one display clock while the player reads. A new arrival does not
-- extend the life of unrelated lines, and a redraw never resets their age.
local function now()
    return (F.paused or GetTime())-F.lag
end
local function cancel()
    F.token=nil
    if F.timer then F.timer:Cancel() F.timer=nil end
end
local function arm(delay,fn)
    cancel()
    local token={}
    F.token=token
    local function wake()
        if F.token~=token then return end
        F.timer,F.token=nil,nil
        fn()
    end
    if C_Timer.NewTimer then F.timer=C_Timer.NewTimer(delay,wake)
    else C_Timer.After(delay,wake) end
end
local function schedule(at)
    if F.paused then return end
    if not at then cancel() return end
    arm(math.max(.001,at-now()),function() F:refresh(true) end)
end

local function stopFade()
    cancel()
    F.leaving=nil
    F.frame:SetScript("OnUpdate",nil)
    F.frame:SetAlpha(1)
end
local function hide()
    if F.moving then
        F.moving=nil
        F.frame:StopMovingOrSizing()
        if F.frame.SetUserPlaced then F.frame:SetUserPlaced(false) end
    end
    stopFade()
    if F.paused then F.lag=F.lag+GetTime()-F.paused end
    F.paused,F.hovered,F.hold=nil,nil,nil
    F.motion,F.newest,F.source=nil,nil,nil
    F.frame:Hide()
end

-- Once fully faded only the last line's position listens for motion. It
-- never takes clicks or wheel input and follows the visible feed.
local function positionRecall()
    local f=F.recall
    if not f then return end
    if not F.recent or F.demo or not F:available() then f:Hide() return end
    local x,y,w,h,up=F:bounds()
    if not x then f:Hide() return end
    anchor(f,x,y,h,up)
    f:SetSize(math.min(MIN_WIDTH,w),19)
    f:Show()
end
local function dismiss(forget)
    hide()
    if forget then F.recent=nil elseif F.batch then F.recent=F.batch end
    F.batch,F.last,F.log,F.source,F.demo=nil,nil,nil,nil,nil
    F.lag=0
    positionRecall()
end

-- Reuse one bounded queue. Only a deliberate hover includes older cycles.
local function beginBatch()
    if F.batch then return end
    F.cycle=F.cycle+1
    F.batch,F.recent=F.recent or {},nil
    if F.recall then F.recall:Hide() end
end

function F:received(m)
    -- Arrivals in the small gap before the fade starts also get a full stay.
    if self.paused and not self.hovered and not self.moving then dismiss() end
    if self.demo then self.hold=nil end
    -- Keep the item or control under the cursor stable until the player
    -- leaves or chooses the latest line.
    if self.paused and self.log and not self.demo and not self.hold then
        self.hold=self.log[self.bottom]
    end
    beginBatch()
    while #self.batch>=M.db.limit do table.remove(self.batch,1) end
    self.last=now()
    self.batch[#self.batch+1]={source=m,at=self.last,cycle=self.cycle}
    self.source,self.demo=nil,nil
end

-- Emotes and channel activity retain their own session histories. UI
-- feedback has no history. Neither needs a second record or an unread badge.
function F:transient(topic,text)
    if not self:available() or not text or text=="" then return end
    local m={topic=topic,message=text,transient=true}
    self:received(m)
    M.invalidate()
end

local function enter(f)
    F.hovered=f
    stopFade()
    if F.paused then return end
    F.paused=GetTime()
    F.motion,F.source=nil,nil
    F:refresh(true)
end

local function fadePanel(p)
    p:SetAlpha(M.clamp(1-(GetTime()-F.leaving)/FADE,0,1))
end
local function startFade()
    if not F.paused or F.hovered or F.moving then return end
    -- Keep the selected rows frozen, including their links and toolbar.
    F.leaving=GetTime()
    F.frame:SetScript("OnUpdate",fadePanel)
    arm(FADE,function() dismiss() end)
end
local function scroll(delta)
    local log=F.demo or F.log
    if not log or not F.bottom or delta==0 then return end
    if delta>0 and F.first==1 then return end
    local n=#log
    local index=M.clamp(F.bottom-(delta>0 and 1 or -1),1,n)
    F.hold=index<n and log[index] or nil
    F:refresh(true)
end
local function watch(frame)
    frame:HookScript("OnEnter",enter)
    local function leave(f)
        if F.hovered~=f then return end
        F.hovered=nil
        -- Moving from a line to its link or toolbar crosses frame boundaries.
        arm(.1,startFade)
    end
    frame:HookScript("OnLeave",leave)
    frame:HookScript("OnHide",leave)
    W.wheel(frame,function(delta)
        if not F.hovered then enter(frame) end
        scroll(delta)
    end)
end

local function lines(messages)
    local result,visible={},{}
    for _,m in ipairs(messages) do visible[m]=true end
    for _,event in ipairs(F.batch) do
        local m,at=event.source,event.at
        if (F.paused or event.cycle==F.cycle) and
           (m.transient or (visible[m] and M.Notices.mode(M.Notices.key(m))==2)) then
            local part=0
            local body=(m.topic=="首领" or m.topic=="成就" or m.topic=="怪物" or m.topic=="信号")
                and M.Activity.body(m) or m.message
            for line in body:gmatch("[^\r\n]+") do
                part=part+1
                local prev=result[#result]
                -- Only identical, adjacent receipts can be counted. Never
                -- collapse two loot slots, different players or skill gains.
                if prev and prev.cycle==event.cycle and m.loot and m.loot~="PREVIEW" and prev.source.loot==m.loot
                    and m.message==line and prev.source.message==line and at-prev.at<LIFE then
                    prev.count,prev.source,prev.at=(prev.count or 1)+1,m,at
                else
                    result[#result+1]={text=line,source=m,part=part,at=at,cycle=event.cycle}
                end
            end
        end
    end
    return result
end

local function stopDemo()
    F.demo,F.hold=nil,nil
    if F.batch then F:refresh(true) else dismiss() end
end

function F:samples()
    local gear=M.read(GetInventoryItemLink,"player",5) or M.read(GetInventoryItemLink,"player",1)
    if type(gear)~="string" or not gear:find("|Hitem:",1,true) then
        gear="|cffa335ee[示例长袍]|r"
    end
    local stamp=time()
    local function row(kind,text)
        return {source={loot=kind,timestamp=stamp},text=text}
    end
    return {
        seq=M.db.seq,
        row("PREVIEW",gear),
        row("PREVIEW","|cff1eff00[梦叶草]|r ×3"),
        row("LOOT","小满获得了 "..gear),
        row("MONEY","你获得了 12 银币 35 铜币"),
    }
end

function F:preview(mixed)
    local o=M.Overlay
    if o.selected or (M.Dock.live and M.read(M.Dock.live.box.GetText,M.Dock.live.box)~="") then
        M.print("请先处理正在编辑的草稿")
        return
    end
    local demo=self:samples()
    if M.ui.dialog:IsShown() then M.closePopup() end
    if not self:available() then
        M.print("请先在 /muge bar 开启 MUGEChat 入口或频道栏")
        return
    end
    -- The mixed sample replays locally in time order. Real receipts replace
    -- it immediately and none of the sample entries are appended to SYSTEM.
    if mixed then
        table.insert(demo,1,{text="你不再处于离开状态。",source={topic="状态"}})
        table.insert(demo,4,{text="你的采矿技能提高到了 275。",source={topic="技能"}})
        demo[#demo].text=M.Loot.moneyText(11235)
        table.insert(demo,{text=M.Loot.moneyText(-250),source={loot="MONEY",topic="支出"}})
        table.insert(demo,{text="小满向你挥手。",source={topic="动作"}})
        table.insert(demo,{text="你在幽暗城的声望提高了 75 点。",source={topic="声望"}})
        table.insert(demo,{text="你获得了 30 点荣誉。",source={topic="荣誉"}})
    end
    if self.paused and not self.hovered then dismiss() end
    if self.recall then self.recall:Hide() end
    local start=now()
    for i,v in ipairs(demo) do v.at=start+(mixed and (i-1)*.7 or 0) end
    self.demo,self.hold=demo,nil
    self:refresh(true)
end

local function history(items)
    if F.demo then stopDemo() return end
    if not M.db.hidden then
        M.NoticeHistory:open(items and "loot" or "system")
        return
    end
    if M.select("SYSTEM",nil,nil,items) then M.expand() end
end

local function startDrag(tools)
    if F.moving then return end
    if not M.db.hidden then M.rememberChatPosition() end
    enter(tools)
    F.moving=true
    F.frame:StartMoving()
end

local function stopDrag()
    if not F.moving then return end
    F.moving=nil
    local p=F.frame
    p:StopMovingOrSizing()
    local x,y=p:GetLeft(),p:GetBottom()
    if p.SetUserPlaced then p:SetUserPlaced(false) end
    if x and y then
        M.db.feedPosition={x=x,y=F.up and y or y+p:GetHeight(),down=not F.up}
    end
    F:refresh(true)
    if not F.hovered then startFade() end
end

function F:build()
    local p=W.frame(UIParent)
    self.frame=p
    p:Hide()
    p:SetFrameStrata("MEDIUM")
    p:SetMovable(true)
    p:SetClampedToScreen(true)
    p:EnableMouse(false)
    if p.SetMouseMotionEnabled then p:SetMouseMotionEnabled(true) end
    if p.SetClipsChildren then p:SetClipsChildren(true) end
    if p.SetMouseMotionEnabled and p.SetMouseClickEnabled then
        local f=W.frame(UIParent)
        self.recall=f
        f:Hide()
        f:SetFrameStrata("MEDIUM")
        f:SetClampedToScreen(true)
        f:SetMouseClickEnabled(false)
        f:SetMouseMotionEnabled(true)
        f:SetScript("OnEnter",function()
            if not F.recent or F.demo or not F:available() then return end
            beginBatch()
            F.last=now()-LIFE
            enter(p)
        end)
    end
    watch(p)
    -- Only the text is visible at rest. The toolbar is outside the lines
    -- so that moving the pointer onto a hyperlink never shifts its target.
    local tools=W.round(W.frame(p),6,W.dark,.88)
    self.tools=tools
    tools:EnableMouse(true)
    tools:RegisterForDrag("LeftButton")
    tools:SetScript("OnDragStart",startDrag)
    tools:SetScript("OnDragStop",stopDrag)
    watch(tools)
    self.title=W.at(W.text(tools,11,W.muted),9,1,85,21)
    self.dragHint=W.at(W.text(tools,10,W.subtle),63,1,70,21)
    self.dragHint:SetText("拖动定位")
    self.latest=W.button(tools,"回到最新",function()
        F.hold=nil
        F:refresh(true)
    end)
    self.items=W.button(tools,"掉落",function() history(true) end)
    self.history=W.button(tools,"系统记录",function() history() end)
    self.hide=W.button(tools,"收起",function()
        if F.demo then stopDemo() else dismiss(true) end
    end,"close")
    W.tint(self.latest.text,W.mint)
    W.tint(self.items.text,W.gold)
    for _,b in ipairs({self.latest,self.items,self.history,self.hide}) do watch(b) end
    self.shade=W.frame(p)
    W.round(self.shade,5,W.dark,.6)
    for i=1,self.max do
        local r=W.frame(p)
        self.rows[i]=r
        r.tag=W.at(W.text(r,12,W.gold),0,0,30,18)
        r.tag:SetText("掉落")
        r.tag:SetShadowOffset(1,-1)
        r.text=W.text(r,13,W.white)
        W.font(r.text,M.db.fontSize,"OUTLINE")
        r.text:SetWordWrap(true)
        if r.text.SetNonSpaceWrap then r.text:SetNonSpaceWrap(true) end
        r.text:SetJustifyV("TOP")
        r.text:SetShadowOffset(1,-1)
        r.mugePass=true
        r:EnableMouse(true)
        M.Links:attach(r)
        watch(r)
        if r.SetMouseClickEnabled and r.SetMouseMotionEnabled then
            r:SetMouseClickEnabled(false)
            r:SetMouseMotionEnabled(true)
        end
    end
end

-- Run per-frame code only for the short slide or an actual fade. One timer
-- wakes the display at the next fade boundary, not once per incoming item.
local function animate(p)
    local clock=now()
    local shift=F.motion and math.max(0,1-(clock-F.motion)/SLIDE) or 0
    if shift==0 then F.motion=nil end
    local running=shift>0
    for i=1,F.count do
        local r=F.rows[i]
        local alpha=1
        if not F.paused and not F.hold and clock>=r.fadeAt then
            alpha=M.clamp((r.expires-clock)/FADE,0,1)
            running=true
        end
        if i==1 and shift>0 then alpha=alpha*(1-shift) end
        r:SetAlpha(alpha)
        local y=r.y-shift*shift*F.distance
        if r.currentY~=y then
            r.currentY=y
            r:ClearAllPoints()
            r:SetPoint("BOTTOMLEFT",p,"BOTTOMLEFT",6,y)
        end
    end
    if not running then p:SetScript("OnUpdate",nil) end
end

local function controls(w,h,up)
    local show=F.paused or F.demo or F.hold
    F.frame:SetSize(w,h+(show and 24 or 0))
    F.shade:SetShown(F.paused~=nil)
    if F.paused then W.at(F.shade,0,up and 24 or 0,w,h) end
    F.tools:SetShown(not not show)
    if not show then return end
    if not up then
        for i=1,F.count do F.rows[i].y=F.rows[i].y+24 end
    end
    W.at(F.tools,0,up and 0 or h,w,23)
    local title=F.demo and "滚动示例" or "游戏信息"
    if F.hold then title=F.bottom.." / "..#(F.demo or F.log) end
    F.title:SetText(title)
    F.dragHint:SetShown(not F.hold)
    F.history.text:SetText(F.demo and "结束预览" or "系统记录")
    F.hide.caption=F.demo and "结束预览" or "收起本次消息"
    W.at(F.latest,w-203,1,68,21):SetShown(F.hold~=nil)
    W.at(F.items,w-135,1,42,21):SetShown(not F.demo)
    W.at(F.history,w-93,1,67,21)
    W.at(F.hide,w-25,1,21,21)
end

function F:refresh(force)
    local p=self.frame
    if not p or self.moving then return end
    if not (self.batch or self.demo) then
        if self.recall and self.recent and (force or self.recall:IsShown()~=self:available()) then positionRecall() end
        return
    end
    local t=M.db.threads.SYSTEM
    if not t then dismiss(true) return end
    if not self:available() then
        if not self.demo and not p:IsShown() and self.token then return end
        self.demo=nil
        hide()
        if self.last and self.last+LIFE>now() then schedule(self.last+LIFE) else dismiss() end
        return
    end
    local clock=now()
    local log=self.demo
    if not log then
        if not self.paused and clock>=self.last+LIFE then dismiss() return end
        local source=M.Notices.messages(t)
        if self.source~=source then
            self.source=source
            self.log=lines(source)
            force=true
        end
        log=self.log
        if #log==0 then dismiss(true) return end
    end
    if self.leaving or not force then return end
    local bottom=#log
    local wake
    if self.demo and not self.paused then
        while bottom>0 and log[bottom].at>clock do
            wake=log[bottom].at
            bottom=bottom-1
        end
        if not wake and clock>=log[bottom].at+LIFE then stopDemo() return end
    elseif self.hold then
        local anchor=self.hold
        self.hold=nil
        for n,v in ipairs(log) do
            if v.source==anchor.source and v.part==anchor.part then
                bottom,self.hold=n,v
                break
            end
        end
    end
    self.bottom=bottom
    local x,y,maxWidth,maxHeight,up=self:bounds()
    if not x then
        -- No room even for the toolbar and one line. Keep real receipts
        -- available when chat closes, without capturing clicks behind it.
        self.demo=nil
        hide()
        if self.last then schedule(self.last+LIFE) else dismiss() end
        return
    end
    self.up=up
    local limit=maxHeight-24
    anchor(p,x,y,maxHeight,up)
    local w,available=MIN_WIDTH,0
    for i,r in ipairs(self.rows) do
        local entry=log[bottom-i+1]
        if not entry or (not self.paused and not self.hold and entry.at+LIFE<=clock) then break end
        local suffix=entry.count and ("  |cff67e6b2"..entry.count.."次|r") or ""
        W.font(r.text,M.db.fontSize,"OUTLINE")
        M.Links:write(r,r.text,entry.text..suffix)
        r.indent=entry.source.loot=="PREVIEW" and 32 or 0
        w=math.max(w,W.measure(r.text)+r.indent+14)
        available=i
    end
    if available==0 then
        -- No line remains in the current scroll position.
        hide()
        schedule(self.last+LIFE)
        return
    end
    if self.paused and p:IsShown() then w=p:GetWidth() end
    w=math.min(w,maxWidth)
    local h=0
    self.count=0
    for i,r in ipairs(self.rows) do
        if i<=available then
            local entry=log[bottom-i+1]
            local m=entry.source
            r.tag:SetShown(r.indent>0)
            local key=m.topic=="支出" and "支出" or m.faction or m.loot or m.topic or M.Notices.key(m)
            W.tint(r.text,colors[key] or W.systemYellow)
            W.at(r.text,r.indent,2,w-r.indent-12)
            if r.text.SetMaxLines then r.text:SetMaxLines(math.max(1,math.floor((limit-4)/(M.db.fontSize+3)))) end
            local height=math.min(limit,math.max(19,M.db.fontSize+6,math.ceil(r.text:GetStringHeight())+4))
            if i==1 or h+height<=limit then
                r.fadeAt,r.expires=entry.at+STAY,entry.at+LIFE
                local nextAt=clock<r.fadeAt and r.fadeAt or r.expires
                if nextAt>clock then wake=math.min(wake or nextAt,nextAt) end
                r.y=h
                r:SetSize(w-12,height)
                r:Show()
                h=h+height
                self.count=i
            else available=0 end
        end
        if i>self.count then r:Hide() end
    end
    self.first=bottom-self.count+1
    local newest=log[bottom]
    if not self.hold and not self.paused and not newest.count and self.newest~=newest.source and clock-newest.at<SLIDE then
        self.motion=clock
    end
    self.newest=newest.source
    self.distance=math.min(self.rows[1]:GetHeight(),p.SetClipsChildren and 24 or 10)
    controls(w,h,up)
    p:Show()
    p:SetScript("OnUpdate",animate)
    animate(p)
    schedule(wake)
end
