local _,M=...
local W,O=M.W,M.Overlay
local function nativeReply(e,text)
    if e.preview=="dry" or (e.preview=="self" and
        (e.m.sender~=M.player or M.key(e.t.name)~=M.key(M.player))) then return nil,"自测对象不匹配" end
    local who=e.t.kind=="WHISPER" and not e.t.bn and e.m.sender or nil
    return M.nativeDraft(e.t,who,text)
end

local function focusNative(text)
    local e,p=O.selected.entry,O.reply
    local box,err=nativeReply(e,text)
    local attached=box and M.Dock:attach(box,p.slot,e.t)
    local idle=not M.Desktop and not M.ui.voiceShown and box and M.read(box.GetText,box)==""
    p.hint:SetText(err or (attached and (idle and M.Typing.directHint or "回车发送") or "暂用游戏原位置输入"))
    if err then M.print(err) end
    if box then e.native=box end
    return box
end

local function readOne(e)
    local t,m=e.t,e.m
    if e.preview or not m.isUnread then return end
    -- The clicked item may already have aged out of the bounded history.
    for _,item in ipairs(t.messages) do
        if item==m then
            item.isUnread=false
            t.unread=math.max(0,t.unread-1)
            if item.notice then t.notices=math.max(0,t.notices-1) end
            M.invalidate()
            return
        end
    end
end

local function suggestions(p,page)
    local replies=M.db.replies
    p.page=page
    for i=1,3 do
        local b=p.options[i]
        local value=replies[page*3+i]
        b:SetShown(value~=nil)
        b.value=value
        b.tip=value
        b.text:SetText(value or "")
    end
    p.more:SetShown(#replies>3)
end

function O:closeReply(remove)
    local c,p=self.selected,self.reply
    if not c then return end
    M.cancelHold(p.mic)
    M.Dock:release(true,p.slot)
    local text=p.edit:GetText()
    if not c.entry.preview and not p.usingNative then self.drafts[c.entry.t.id]=text~="" and text or nil end
    c.entry.native=nil
    self.selected=nil
    p.edit:ClearFocus()
    p.edit:SetText("")
    M.Links:write(p.sheet,p.original,"")
    p:Hide()
    if not remove then self:resume(c) self:layout() end
end

local function send()
    local c,p=O.selected,O.reply
    if not c or not p:IsVisible() or M.read(p.edit.IsInIMECompositionMode,p.edit) then return end
    if p.usingNative then M.Dock:submit(c.entry,focusNative) return end
    if M.localCommand(p.edit,p.hint) then return end
    local e=c.entry
    local text=p.edit:GetText()
    if not text:find("%S") then p.hint:SetText("请先输入回复") return end
    if e.preview=="dry" then
        O:remove(c)
        M.print("通知预览结束，未发送任何内容。")
        return
    end
    if e.preview=="self" and (e.m.sender~=M.player or M.key(e.t.name)~=M.key(M.player)) then
        p.hint:SetText("自测目标不匹配，已取消") return
    end
    local who=e.t.kind=="WHISPER" and not e.t.bn and e.m.sender or nil
    local ok,msg,useNative=M.sendLine(e.t,text,who)
    if not ok then
        p.hint:SetText(msg)
        p.native:SetShown(useNative and not e.preview or false)
        p.hint:SetShown(not p.native:IsShown())
        return
    end
    p.edit:SetText("")
    O:remove(c)
end

function O:openReply(c)
    local e,p=c.entry,self.reply
    if M.useNative(e.t) and e.preview~="dry" and not M.Dock:canSwitch(e.t) then
        if self.selected then p.hint:SetText("请先处理当前草稿")
        else M.print("请先处理当前草稿，再切换回复对象") end
        self:resume(c)
        return
    end
    if self.selected then self:closeReply() end
    self.selected=c
    c:Hide()
    local t,m=e.t,e.m
    readOne(e)
    p.target:SetText(e.preview=="dry" and "本地预览  ·  不会发送" or
        (e.preview=="self" and "自测  ·  仅发给自己  " or "回复至  ")..(t.kind=="WHISPER" and not t.bn and m.sender or M.chatTitle(t)))
    p.by:SetText(m.sender.."    "..date("%H:%M",m.timestamp))
    W.tint(p.by,W.classColor(m.senderClass))
    W.showAvatar(p.avatar,m.sender,nil,W.mint,m.senderClass)
    M.Links:write(p.sheet,p.original,M.bubbleText(m))
    p.usingNative=M.useNative(e.t) and e.preview~="dry"
    p:SetHeight(201)
    p.slot:SetShown(p.usingNative)
    p.edit:SetShown(not p.usingNative)
    p.edit:SetText(not p.usingNative and not e.preview and self.drafts[t.id] or "")
    p.hint:Show()
    p.native:Hide()
    p.center:SetShown(not e.preview)
    p.send.text:SetText(e.preview=="dry" and "试回复" or e.preview=="self" and "发给自己" or "发送")
    p.hint:SetText(e.preview=="dry" and "本地试填  ·  不会发出" or e.preview=="self" and "仅本人可见" or "回车发送  ·  Esc 收起")
    suggestions(p,0)
    p:Show()
    self:layout()
    p.scroll:SetVerticalScroll(0)
    local box=p.edit
    if p.usingNative then box=focusNative() else box:SetFocus() end
    if not M.Desktop and not M.ui.voiceShown and not e.preview then
        M.Typing.appendPoint(box)
        if not p.usingNative and p.edit:GetText()=="" then p.hint:SetText(M.Typing.directHint) end
    end
end

function M.layoutReplyTools(p,w)
    w=w or p:GetWidth()
    local x=10
    local voice=M.ui.voiceShown==true
    W.at(p.mic,x,166,24,24):SetShown(voice)
    if p.systemEntry then W.at(p.systemEntry,x,166,24,24):SetShown(not voice) end
    if voice or p.systemEntry then x=x+26 end
    if p.camera then
        W.at(p.camera,x,166,24,24)
        x=x+27
    end
    local space=math.max(36,w-x-87)
    W.at(p.hint,x,166,space,24)
    W.at(p.native,x,166,math.min(space,130),24)
end

function O:layoutReply(w)
    local p=self.reply
    W.color(p,W.list,math.max(0.94,M.db.overlay.alpha))
    W.at(p.avatar,13,11,31,31)
    W.at(p.target,54,8,w-122,19)
    W.at(p.center,w-64,10,25,25)
    W.at(p.close,w-36,10,25,25)
    W.at(p.by,54,27,w-71,16)
    W.at(p.scroll,14,51,w-28,39)
    W.font(p.original,M.db.fontSize-1)
    W.font(p.edit,M.db.fontSize)
    p.sheet:SetWidth(w-29)
    p.original:SetWidth(w-31)
    p.sheet:SetHeight(math.max(39,math.ceil(p.original:GetStringHeight())+3))
    W.at(p.edit,11,99,w-22,32)
    W.at(p.slot,11,98,w-22,35)
    local bw=math.floor((w-56)/3)
    for i,b in ipairs(p.options) do W.at(b,11+(bw+4)*(i-1),138,bw,23) end
    W.at(p.more,w-40,138,29,23)
    M.layoutReplyTools(p,w)
    W.at(p.send,w-81,166,70,25)
end

function O:buildReply()
    local p=W.round(W.frame(self.anchor),10,W.list)
    self.reply=p
    p:SetHeight(201)
    p:EnableMouse(true)
    p:SetFrameLevel(self.anchor:GetFrameLevel()+10)
    p.avatar=W.avatar(p)
    p.target=W.text(p,12,W.white)
    p.by=W.text(p,10)
    p.center=W.button(p,"打开此会话",function() O:openConversation(O.selected) end,"chat")
    p.close=W.button(p,"收起回复",function() O:closeReply() end,"close")
    p.scroll=W.frame(p,nil,"ScrollFrame")
    p.sheet=W.frame(p.scroll)
    p.sheet:EnableMouse(true)
    M.Links:attach(p.sheet)
    p.sheet:SetSize(200,43)
    p.original=W.text(p.sheet,12,{.78,.80,.82})
    p.original:SetPoint("TOPLEFT",p.sheet,"TOPLEFT",0,0)
    p.original:SetWordWrap(true)
    if p.original.SetNonSpaceWrap then p.original:SetNonSpaceWrap(true) end
    p.original:SetSpacing(2)
    p.scroll:SetScrollChild(p.sheet)
    W.wheel(p.scroll,function(delta)
        p.scroll:SetVerticalScroll(M.clamp(p.scroll:GetVerticalScroll()-delta*29,0,p.scroll:GetVerticalScrollRange()))
    end)
    p.edit=W.field(p,"输入回复…",function(text)
        p.native:Hide()
        p.hint:Show()
        local dry=O.selected and O.selected.entry.preview=="dry"
        p.hint:SetText(dry and "本地试填  ·  不会发出" or #text>255 and "超过 255 字节" or "回车发送  ·  Esc 收起")
    end)
    p.edit:SetMaxLetters(1024)
    p.edit:SetScript("OnEnterPressed",send)
    p.edit:SetScript("OnEscapePressed",function() O:closeReply() end)
    p.slot=W.button(p,nil,function() focusNative() end)
    W.round(p.slot,6,W.dark)
    p.slot.hint=W.text(p.slot,12,W.muted)
    p.slot.hint:SetPoint("LEFT",8,0)
    p.slot.hint:SetText("点击回复…")
    p.options={}
    for i=1,3 do
        local b=W.button(p,"",function(b)
            if b.value then
                if p.usingNative then focusNative(b.value)
                else p.edit:SetFocus() p.edit:Insert(b.value) end
            end
        end)
        W.round(b,6,W.incoming)
        W.tint(b.text,W.white)
        p.options[i]=b
    end
    p.more=W.button(p,"更多快捷回复",function()
        suggestions(p,(p.page+1)%math.max(1,math.ceil(#M.db.replies/3)))
    end,"more")
    p.hint=W.text(p,10,W.muted)
    if M.camera then p.camera=M.camera(p,p.hint,true) end
    p.mic=W.button(p,"按住说话，松开后转为文字。",nil,"mic")
    p.focusSpeechInput=function()
        if p.usingNative then return focusNative() end
        p.edit:SetFocus()
        return true
    end
    M.holdVoice(p.mic,p.focusSpeechInput)
    if not M.Desktop then
        p.systemEntry=W.button(p,M.Typing.tip,function(_,key) M.VoiceSetup:entry(p,key) end,"mic")
        W.glyph(p.systemEntry.icon,"mic",W.muted)
        p.systemEntry:RegisterForClicks("LeftButtonUp","RightButtonUp")
    end
    p.send=W.button(p,"发送",send)
    p.send:RegisterForClicks("LeftButtonDown")
    W.round(p.send,5,W.green)
    p.native=W.button(p,"改用原生输入",function()
        local e=O.selected.entry
        if nativeReply(e,p.edit:GetText()) then O:remove(O.selected)
        else p.native:Hide() p.hint:Show() p.hint:SetText("请核对原生输入框，草稿已保留") end
    end)
    W.color(p.native,W.list)
    p:Hide()
end
