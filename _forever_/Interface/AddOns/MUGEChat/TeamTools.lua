-- Local bar controls. Only a direct button click can request a game action.
local _,M=...
local W=M.W
local T={events={}}
M.TeamTools=T
local choices={3,5,10,15,20,30}

local function permitted(pull)
    if M.read(IsInGroup)==false and not M.read(IsInRaid) then
        return "请先加入小队或团队"
    end
    if pull and M.read(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown) then
        return "游戏当前限制倒计时，请稍后再试"
    end
    local leader=M.read(UnitIsGroupLeader,"player")
    local assist=M.read(UnitIsGroupAssistant,"player")
    local tank=pull and M.read(IsPartyLFG) and M.read(UnitGroupRolesAssigned,"player")=="TANK"
    if leader==false and not assist and not tank then
        return "需要队长、团长或团队助理权限"
    end
end

local function invoke(fn,...)
    if type(fn)~="function" then return "当前客户端没有此接口" end
    local ok,value=pcall(fn,...)
    if not ok or M.clean(value)==false then return "游戏未接受操作，请检查权限或战斗状态" end
    return nil,M.clean(value)
end

local function once(b)
    local now=GetTime()
    if b.lastClick and now-b.lastClick<.45 then return false end
    b.lastClick=now
    return true
end

local function roll(b)
    if not once(b) then return end
    T.rollUntil=GetTime()+8
    b.text:SetText("ROLL")
    local why=invoke(RandomRoll,1,100)
    if why then T.rollUntil=nil M.print(why) end
end

-- Parse the actual system result for everyone, including old history.
-- A player's free-form SAY or whisper never enters this parser.
function T.parseRoll(body)
    if not (body:find("掷出",1,true) or body:find("擲出",1,true) or body:find("[Rr]olls")) then return end
    local text=body:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
    local who=text:match("|Hplayer:([^:|]+)")
    text=text:gsub("|H.-|h(.-)|h","%1")
    local prefix,score,low,high
    for _,verb in ipairs({"掷出","擲出","[Rr]olls"}) do
        prefix,score,low,high=text:match("^(.-)"..verb.."%D*(%d+)%D+(%d+)%D+(%d+)%D*$")
        if score then break end
    end
    if not score or tonumber(score)<tonumber(low) or tonumber(score)>tonumber(high) then return end
    local name=(who or prefix):gsub("^%s*%[?",""):gsub("%]?%s*$","")
    if name~="" then return name,score,low,high end
end

function T:rollResult(body)
    if not self.rollUntil or GetTime()>self.rollUntil then return end
    local name,score,low,high=T.parseRoll(body)
    if not name or low~="1" or high~="100" then return end
    if M.key(name)~=M.key(M.player) and name~="你" and name~="You" then return end
    self.rollUntil=nil
    self.roll.text:SetText(score.."点")
    local token={}
    self.resultToken=token
    C_Timer.After(8,function() if T.resultToken==token then T.roll.text:SetText("ROLL") end end)
end

local function ready(b)
    if not once(b) then return end
    local why=permitted(false) or invoke(DoReadyCheck)
    if why then M.print(why) end
end

local function seconds(value)
    if type(value)~="string" or not value:match("^%d+$") then return end
    local n=tonumber(value)
    if n and n>=1 and n<=3600 then return n end
end

local function update()
    local n=seconds(T.edit:GetText())
    for i,v in ipairs(choices) do
        local b=T.presets[i]
        W.color(b,n==v and W.active or W.list)
        W.tint(b.text,n==v and W.mint or W.white)
    end
    T.start.text:SetText(n and ("开始  "..n.." 秒") or "开始倒计时")
    T.tip:SetText(n and "全队可见  ·  点击开始后生效" or "请输入 1 至 3600 的整数")
    W.tint(T.tip,n and W.muted or W.gold)
end

local function mark(secondsLeft)
    local token={}
    T.tick=token
    local started=GetTime()
    local function paint()
        if T.tick~=token then return end
        -- Ignore clock rounding at exact second boundaries.
        local n=math.ceil(secondsLeft-(GetTime()-started)-.000001)
        if n<=0 then
            T.pull.text:SetText("开怪")
            T.tick=nil
        else
            T.pull.text:SetText(n>99 and math.ceil(n/60).."分" or n.."秒")
            C_Timer.After(1,paint)
        end
    end
    paint()
end

function T:listen(listen)
    self.events.START_PLAYER_COUNTDOWN=function(_,duration)
        duration=M.clean(duration)
        if type(duration)=="number" and duration>0 and duration<=3600 then mark(duration) end
    end
    self.events.CANCEL_PLAYER_COUNTDOWN=function() mark(0) end
    for name in pairs(self.events) do listen(name) end
end

local function request(stop)
    local n=stop and 0 or seconds(T.edit:GetText())
    if not n then update() T.edit:SetFocus() return end
    local why=permitted(true)
    local success
    if not why then
        if not once(stop and T.stop or T.start) then return end
        why,success=invoke(C_PartyInfo and C_PartyInfo.DoCountdown,n)
    end
    if why then
        T.tip:SetText(why)
        W.tint(T.tip,W.gold)
        return
    end
    if not stop then M.db.pullSeconds=n end
    if success==true then mark(n) end
    T.panel:Hide()
end

local function move()
    local up,_,gap=M.ChannelBar:popupSpace()
    local p=T.panel
    p:ClearAllPoints()
    p:SetPoint(up and "BOTTOMRIGHT" or "TOPRIGHT",M.ChannelBar.frame,up and "TOPRIGHT" or "BOTTOMRIGHT",0,gap)
end

local function toggle()
    if T.panel:IsShown() then T.panel:Hide() return end
    M.ChannelBar.menu:Hide()
    local n=seconds(tostring(M.db.pullSeconds)) or 10
    T.edit:SetText(tostring(n))
    update()
    move()
    T.panel:Show()
end

function T:build(bar)
    self.line=W.frame(bar,W.line)
    self.roll=W.button(bar,"ROLL",roll)
    self.roll.tip="ROLL 点  ·  1–100"
    self.ready=W.button(bar,"就位",ready)
    self.ready.tip="发起就位确认"
    self.pull=W.button(bar,"开怪",toggle)
    self.pull.tip="开怪倒计时  ·  选择秒数或取消"
    W.tint(self.roll.text,W.gold)
    W.tint(self.ready.text,W.mint)
    W.tint(self.pull.text,{.60,.81,1})
    self.arrow=W.icon(self.pull,"down",11)
    W.glyph(self.arrow,"down",W.muted)

    local p=W.round(W.frame(bar),9,W.dark,.98)
    self.panel=p
    p:SetSize(246,213)
    W.frontPanel(p)
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    p:Hide()
    W.at(W.text(p,14,W.white),13,7,195,24):SetText("开怪倒计时")
    W.at(W.button(p,"关闭",function() p:Hide() end,"close"),211,6,26,25)
    self.presets={}
    for i,value in ipairs(choices) do
        local n=value
        local b=W.round(W.button(p,n.." 秒",function()
            T.edit:SetText(tostring(n))
            T.edit:ClearFocus()
            update()
        end),5,W.list)
        self.presets[i]=W.at(b,12+((i-1)%3)*76,37+math.floor((i-1)/3)*34,70,29)
    end
    W.at(W.text(p,12,W.muted),13,107,72,27):SetText("自定义")
    self.edit=W.at(W.field(p,"输入秒数",function() if T.start then update() end end),79,107,119,27)
    W.at(W.text(p,12,W.white),208,107,26,27):SetText("秒")
    self.edit:SetScript("OnEscapePressed",function() p:Hide() end)
    self.edit:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
    p:SetScript("OnHide",function() T.edit:ClearFocus() end)
    self.tip=W.at(W.text(p,11,W.muted,"CENTER"),5,138,236,21)
    self.stop=W.at(W.round(W.button(p,"取消倒计时",function() request(true) end),5,W.list),12,165,98,34)
    self.start=W.at(W.round(W.button(p,"开始",function() request(false) end),5,W.green),117,165,117,34)
end

function T:width()
    return UIParent:GetWidth()<575 and 113 or 141
end

function T:place(x,shown)
    local compact=self:width()==113
    local w1,w2=compact and 37 or 46,compact and 32 or 39
    local w3=self:width()-w1-w2-6
    W.at(self.line,x+2,7,1,16):SetShown(shown)
    W.at(self.roll,x+6,3,w1,24):SetShown(shown)
    W.at(self.ready,x+6+w1,3,w2,24):SetShown(shown)
    W.at(self.pull,x+6+w1+w2,3,w3,24):SetShown(shown)
    W.at(self.pull.text,0,0,w3-(compact and 0 or 10),24)
    W.at(self.arrow,w3-13,6,11,11):SetShown(not compact)
    if not shown then self.panel:Hide() elseif self.panel:IsShown() then move() end
end
