local _,M=...
local D,u={},M.ui
M.Dock=D

-- Borrow only the placement of the live Blizzard edit box, never its scripts,
-- parent, text history, Enter handler or chat filters.
local function capture(box)
    local n=box:GetNumPoints()
    if n<1 or n>12 then return end
    local s={box=box,points={},level=box:GetFrameLevel(),strata=box:GetFrameStrata()}
    for i=1,n do
        local p,rel,q,x,y=box:GetPoint(i)
        if not p or not q or not x or not y then return end
        s.points[i]={p,rel,q,x,y}
    end
    return s
end

local function protected(box)
    return M.read(InCombatLockdown) and M.read(box.IsProtected,box)
end

local function restore(s)
    local b=s.box
    if protected(b) then return false end
    return pcall(function()
        b:ClearAllPoints()
        for _,p in ipairs(s.points) do b:SetPoint(unpack(p,1,5)) end
        b:SetFrameStrata(s.strata)
        b:SetFrameLevel(s.level)
    end)
end

function D:recover()
    if self.waiting and restore(self.waiting) then self.waiting=nil end
end

function D:release(blur,slot)
    local s=self.live
    if not s or (slot and s.slot~=slot) then return end
    self.live=nil
    if s.slot==u.slot and s.t and s.t.name==M.ChannelBar.world then M.invalidate() end
    if self.fallback and s.slot==self.fallback.slot then self.fallback:Hide() end
    if s.slot.hint then s.slot.hint:Show() end
    if not restore(s) then self.waiting=s end
    if blur and M.read(s.box.GetText,s.box)=="" and not M.read(s.box.IsInIMECompositionMode,s.box) then
        if ChatEdit_DeactivateChat then pcall(ChatEdit_DeactivateChat,s.box)
        elseif ChatFrameUtil and ChatFrameUtil.DeactivateChat then pcall(ChatFrameUtil.DeactivateChat,s.box)
        elseif s.box.Deactivate then pcall(s.box.Deactivate,s.box)
        else pcall(s.box.ClearFocus,s.box) end
    elseif blur and M.db.onlyMuge and (not self.fallback or s.slot~=self.fallback.slot) then
        -- Closing a conversation must not leave a live draft on an invisible
        -- parent or reopen the same conversation automatically.
        C_Timer.After(0,function()
            if not D.live and M.db.onlyMuge and s.box:IsVisible() and M.read(s.box.HasFocus,s.box) then
                D:strip(s.box,s.t)
            end
        end)
    end
    if not s.box:IsVisible() or not M.read(s.box.HasFocus,s.box) then M.Visibility:blur(s.box) end
end

function D:canSwitch(t)
    local s=self.live
    if not s or s.t==t or not s.box:IsVisible() then return true end
    return M.read(s.box.GetText,s.box)=="" and not M.read(s.box.IsInIMECompositionMode,s.box)
end

local function seat(s)
    local b,slot=s.box,s.slot
    b:ClearAllPoints()
    b:SetPoint("LEFT",slot,"LEFT",3,0)
    b:SetPoint("RIGHT",slot,"RIGHT",-3,0)
    b:SetFrameStrata(slot:GetFrameStrata())
    b:SetFrameLevel(slot:GetFrameLevel()+3)
end

function D:attach(box,slot,t)
    M.Visibility:focus(box)
    if not slot or not slot:IsVisible() or not box:IsVisible() or protected(box) then return false end
    self:recover()
    if self.waiting then return false end
    local s=self.live
    if s and s.box~=box then self:release() s=nil end
    if s and s.slot~=slot then
        if s.slot.hint then s.slot.hint:Show() end
        if self.fallback and s.slot==self.fallback.slot then self.fallback:Hide() end
    end
    if not s then
        local ok,data=pcall(capture,box)
        if not ok or not data then return false end
        s=data
    end
    s.slot,s.t,s.external=slot,t,nil
    self.live=s
    if not pcall(seat,s) then self:release() return false end
    if slot.hint then slot.hint:Hide() end
    -- Other chat skins may position the box on the same show event.
    C_Timer.After(0,function()
        if D.live~=s or s.slot~=slot then return end
        if not box:IsVisible() or not slot:IsVisible() then D:release() return end
        local _,relative=M.read(box.GetPoint,box,1)
        if relative~=slot and not protected(box) then
            if not pcall(seat,s) then D:release() end
        end
    end)
    return true
end

-- For a native destination which could not be independently verified,
-- keep the original header, never infer a recipient from the last MUGE tab.
function D:strip(box,t,label)
    if not self.fallback then
        local f=M.W.frame(UIParent,M.W.dark)
        M.W.frontPanel(f)
        f:SetClampedToScreen(true)
        M.W.at(M.W.text(f,11,M.W.mint),10,0,55,21):SetText("MUGE")
        f.help=M.W.at(M.W.text(f,10,M.W.muted,"RIGHT"),75,0,217,21)
        self.fallback=f
    end
    local f,bar=self.fallback,M.ChannelBar.frame
    f.help:SetText((label or "游戏输入").."    ·    回车确认    Esc 取消")
    local up,_,gap=M.ChannelBar:popupSpace()
    local anchor=u.root:IsVisible() and u.root or bar
    f:SetSize(math.min(UIParent:GetWidth()-10,math.max(330,bar:GetWidth())),64)
    f:ClearAllPoints()
    f:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT",anchor,up and "TOPLEFT" or "BOTTOMLEFT",0,gap)
    f:Show()
    if not f.slot then f.slot=M.W.frame(f,M.W.list) end
    M.W.at(f.slot,6,21,f:GetWidth()-12,39)
    if self:attach(box,f.slot,t) then self.live.external=true return true end
    f:Hide()
end

local function destination(box)
    local kind=M.read(box.GetChatType,box) or M.read(box.GetAttribute,box,"chatType")
    local target,t
    if kind=="BN_WHISPER" then
        local token=M.read(box.GetTellTarget,box) or M.read(box.GetAttribute,box,"tellTarget")
        target=M.BN.fromToken(token)
        if target then t=M.BN.thread(target,token) end
    elseif kind=="WHISPER" then
        target=M.read(box.GetTellTarget,box) or M.read(box.GetAttribute,box,"tellTarget")
        if type(target)=="string" then t=M.private(target) end
    elseif kind=="CHANNEL" then
        target=tonumber(M.read(box.GetChannelTarget,box) or M.read(box.GetAttribute,box,"channelTarget"))
        t=M.db.threads[M.byNumber[target]]
        if t then
            local k,n=M.target(t)
            if k~=kind or n~=target then return end
        end
    elseif kind then t=M.db.threads[kind] end
    if t and (t.kind==kind or (t.bn and kind=="BN_WHISPER" and M.BN.canDock(t))) and kind~="SYSTEM" and M.nativeMatches(box,kind,target) then
        return t,kind,target
    end
end

-- Invoked after Blizzard has decided the actual destination. Do not call
-- OpenChat, change sticky targets, consume a prefix, or synthesize a key.
function D:adopt(box)
    if not M.db.onlyMuge or not box:IsVisible() or M.read(box.HasFocus,box)~=true then return end
    M.Visibility:focus(box)
    if self.live and self.live.box==box and self.live.slot:IsVisible() then return end
    if protected(box) then return end
    local t,kind,target=destination(box)
    if not t or not M.db.native or M.Overlay.selected or M.Live.view or (not M.db.hidden and t~=M.current()) then
        self:strip(box,t)
        return
    end
    if M.db.hidden then
        if not M.openCompact(t,true,true) then self:strip(box,t) return end
        M.autoCompact=box
    end
    if self:attach(box,u.slot,t) then
        self.live.external=true
        M.nativeSession={box=box,t=t,kind=kind,target=target}
        u.status:SetText("回车发送  ·  Esc 取消")
    else u.status:SetText("暂用游戏原位置输入") end
end

function D:listen()
    if not EventRegistry or not EventRegistry.RegisterCallback then return end
    local function changed(_,box)
        if not box then return end
        C_Timer.After(0,function()
            if not box:IsVisible() or M.read(box.HasFocus,box)==false then
                M.Visibility:blur(box)
                if D.live and D.live.box==box then D:release() end
                if M.nativeSession and M.nativeSession.box==box then M.nativeSession=nil end
                if M.autoCompact==box and M.compact and not D.live and not u.dialog:IsVisible() then
                    M.collapse()
                end
            end
        end)
    end
    for _,event in ipairs({"ChatFrame.OnEditBoxHide","ChatFrame.OnEditBoxFocusLost"}) do
        pcall(EventRegistry.RegisterCallback,EventRegistry,event,changed,"MUGEChatDock")
    end
    local function opened(_,box)
        if not M.db.onlyMuge or not box or D.scheduled==box then return end
        D.scheduled=box
        C_Timer.After(0,function()
            if D.scheduled~=box then return end
            D.scheduled=nil
            D:adopt(box)
        end)
    end
    for _,event in ipairs({"ChatFrame.OnEditBoxShow","ChatFrame.OnEditBoxFocusGained"}) do
        pcall(EventRegistry.RegisterCallback,EventRegistry,event,opened,"MUGEChatDock")
    end
end

-- Send only inside a real click callback. A quick reply owns its own slot
-- and sender; it never inherits the conversation shown in the main window.
function D:submit(entry,focus)
    local overlay=M.Overlay
    local panel=entry and overlay.reply or u
    local slot=panel.slot
    local status=entry and panel.hint or u.status
    local t=entry and entry.t or M.current()
    local function current()
        if entry then
            return overlay.selected and overlay.selected.entry==entry and panel.usingNative and panel:IsVisible()
        end
        return M.current()==t and u.root:IsVisible()
    end
    if not current() or not t or M.db.threads[t.id]~=t then return end
    if entry and (entry.preview=="dry" or (entry.preview=="self" and
            (entry.m.sender~=M.player or M.key(t.name)~=M.key(M.player)))) then
        status:SetText("预览目标不匹配") return
    end
    local s=self.live
    if not s or s.slot~=slot or not s.box:IsVisible() then
        -- A click on an empty editor can focus it but never borrows text from
        -- a different slot, even when that other slot targets the same player.
        if s and s.slot~=slot and M.read(s.box.GetText,s.box)~="" then
            status:SetText("请先处理另一处草稿") return
        end
        local box=focus()
        if box then status:SetText("请确认输入后发送") end
        return
    end
    local b=s.box
    if M.read(b.IsInIMECompositionMode,b) then status:SetText("请先确认选字") return end
    local text=M.read(b.GetText,b)
    if type(text)~="string" or text:find("^%s*/") then
        status:SetText("游戏命令请直接按回车") return
    end
    if text:match("^%s*MG[PV]1:") then status:SetText(M.Desktop and "请在截图预览中粘贴" or "插件版不支持图片数据") return end
    if not text:find("%S") then
        pcall(b.SetFocus,b)
        status:SetText("请先输入消息") return
    end
    if #text>255 or text:find("[%c]") then status:SetText("请检查长度和换行") return end
    local who=entry and t.kind=="WHISPER" and not t.bn and entry.m.sender or nil
    local kind,target=M.target(t)
    if not kind or self.live~=s or s.t~=t or s.slot~=slot or not current() or not b:IsVisible()
        or (who and M.key(target)~=M.key(who)) or not M.nativeMatches(b,kind,who or target)
        or M.read(b.GetText,b)~=text then
        status:SetText("请重新核对发送目标") return
    end
    if kind~="BN_WHISPER" and M.read(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown or InChatMessagingLockdown) then
        if kind=="WHISPER" then
            pcall(b.SetFocus,b)
            status:SetText("核对角色，按回车发送")
            return
        end
        status:SetText("聊天受限，已保留草稿") return
    end
    if s.submitting then return end
    s.submitting=true
    local ok,result
    -- Forever's edit box handles language, item links and per-channel
    -- history. Never replay a failed attempt via a second send API.
    if kind=="BN_WHISPER" then
        ok,result=M.BN.send(target,text)
    elseif type(b.SendText)=="function" then
        ok,result=pcall(b.SendText,b,1)
        if not ok or M.clean(result)==false then
            ok,result=false,"未提交，请用回车"
        end
    else
        ok,result=M.sendLine(t,text,who)
    end
    s.submitting=nil
    if not ok then
        if kind=="BN_WHISPER" and current() and self.live==s and M.nativeMatches(b,kind,target) then
            pcall(b.SetFocus,b)
            if M.BN.lastSubmit=="游戏拒绝" then result="战网拒绝 · 可用原生回车" end
        end
        status:SetText(result or "请用回车确认")
        return
    end
    if current() and self.live==s and s.slot==slot and M.nativeMatches(b,kind,who or target) then
        if M.read(b.GetText,b)==text then pcall(b.SetText,b,"") end
        status:SetText("已提交，等待回执")
        local request={thread=t,status=status}
        s.sent=request
        C_Timer.After(5,function()
            if s.sent~=request then return end
            s.sent=nil
            if current() and D.live==s and s.slot==slot and status:GetText()=="已提交，等待回执"
                and M.read(b.GetText,b)=="" then status:SetText("未收到回执，请核对") end
        end)
    end
end
