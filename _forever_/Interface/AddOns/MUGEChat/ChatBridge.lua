local _,M=...
local u,W=M.ui,M.W
local pressing
local function endPrompt(job)
    if pressing~=job or not job then return end
    pressing=nil
    job.prompt:Hide()
end

-- A real in-game prompt lives on the active composer. Only the recording
-- worker may display input level or claim the microphone has actually opened.
local function prompt(job,reply)
    endPrompt(pressing)
    local panel=reply and M.Overlay.reply or u.compose
    local f=panel.speechPrompt
    if not f then
        f=W.round(W.frame(panel),12,{.11,.22,.18},.98)
        f:EnableMouse(false)
        f:SetFrameStrata("DIALOG")
        f:SetSize(142,26)
        f:SetFrameLevel(panel:GetFrameLevel()+22)
        f:SetPoint("BOTTOM",reply and panel.slot or panel,"TOP",0,7)
        local icon=W.icon(f,"mic",16)
        W.at(icon,10,5,16,16)
        W.glyph(icon,"mic",W.mint)
        f.text=W.at(W.text(f,11,W.white,"CENTER"),28,0,106,26)
        panel.speechPrompt=f
    end
    f.text:SetText(job.hold and "游戏转写 · 松开结束" or "点击说话 · 长按松开停")
    f:Show()
    job.prompt,pressing=f,job
    C_Timer.After(30,function() endPrompt(job) end)
end

function M.cancelHold(owner)
    M.dismissSpeech(owner)
    M.Typing.dismiss(owner and owner:GetParent() or nil)
    if pressing and (not owner or pressing.button==owner) then
        local job=pressing
        endPrompt(job)
        if M.Desktop then M.hideMark(job) end
        if job.button.press==job then job.button.press=nil end
    end
    if M.Desktop then M.Desktop.cancelMarker(owner) end
    local v=M.VoiceAdapter
    local h=v and v.pending and v.pending.hold
    if h and (not owner or h.button==owner) then v:Cancel() M.refreshVoice() end
end

-- Snapshot the actual edit box and destination. Never refocus an expired
-- reply, or overwrite text typed while waiting for a late server event.
local function startGame(job,button,reply,status)
    local v=M.VoiceAdapter
    if not M.Desktop and not M.VoiceSetup:toolbar() then
        status:SetText("请检查游戏语音状态")
        M.refreshVoice()
        return
    end
    local ch=M.activeVoice()
    local entry=reply and job.target.entry
    local t=entry and entry.t or job.target
    local enabled,reason=v:Available(ch,t)
    if not enabled then status:SetText(reason..(M.Desktop and M.Desktop.switchHint or "")) return end
    if M.voiceQuery("IsMuted")==true then status:SetText("游戏麦克风已静音") return end
    local p=reply and M.Overlay.reply
    local native=(reply and p.usingNative) or (not reply and M.useNative() and not u.worldDraft:IsVisible())
    local session=native and M.nativeSession
    local box=native and session and session.box or not native and (reply and p.edit or u.worldDraft:IsVisible() and u.worldDraft or u.input)
    if not box or not box:IsVisible() or not box:HasFocus() then status:SetText("请先点击输入框") return end
    local before=M.read(box.GetText,box)
    if not before or before:find("^%s*/") or M.read(box.IsInIMECompositionMode,box) then status:SetText("请先完成当前输入") return end
    local function valid()
        if not button:IsVisible() or not box:IsVisible() or not box:HasFocus() or M.read(box.GetText,box)~=before
            or M.read(box.IsInIMECompositionMode,box) or u.dialog:IsVisible() then return false end
        if reply then
            if M.Overlay.selected~=job.target or job.target.entry~=entry then return false end
        elseif M.current()~=t or M.Overlay.selected then return false end
        if native then
            if M.nativeSession~=session or session.t~=t or not M.nativeMatches(box,session.kind,session.target) then return false end
            if session.kind=="CHANNEL" then
                local kind,n=M.target(t)
                if kind~="CHANNEL" or n~=session.target or session~=M.nativeSession then return false end
            end
        end
        return true
    end
    local function append(text)
        if not native then box:SetText(before..text)
        else
            if box.HighlightText then box:HighlightText(#before,#before) end
            if box.SetCursorPosition then box:SetCursorPosition(#before) end
            if not pcall(box.Insert,box,text) then return false end
        end
        return M.read(box.GetText,box)==before..text
    end
    local h={thread=t,button=button,status=status,valid=valid,append=append,original=before,
        reply=reply~=nil,review=not M.Desktop and M.db.voiceHold~="game"}
    if valid() and v:Start(ch,h) then job.hold=h M.refreshVoice() end
end

-- Signal only during the physical press. Only the desktop
-- worker or the native speech service can confirm actual recording.
function M.holdVoice(button,replyFocus)
    local function context()
        return replyFocus and M.Overlay.selected or not replyFocus and M.current()
    end
    local status=replyFocus and M.Overlay.reply.hint or u.status
    local function focus()
        if replyFocus then return replyFocus() end
        if M.current().kind=="SYSTEM" then status:SetText("请先选择可回复的会话") return end
        if u.worldDraft:IsVisible() then u.worldDraft:SetFocus() return true end
        if M.useNative() then return M.nativeCompose() end
        u.input:SetFocus()
        return true
    end
    button:RegisterForClicks("LeftButtonUp","RightButtonUp")
    local function begin(self,keyboard)
        if not self:IsVisible() or self.press then return end
        M.dismissSpeech()
        M.Typing.dismiss()
        local v=M.VoiceAdapter
        if v.pending then
            v:Stop()
            status:SetText("已取消等待")
            return
        end
        local job={target=context(),start=GetTime(),keyboard=keyboard,button=self}
        if not job.target then return end
        if not replyFocus and u.dialog.typingTarget and u.dialog:IsVisible() then
            M.Typing.open()
            return
        end
        if not replyFocus then M.closePopup() end
        if GameTooltip then GameTooltip:Hide() end
        if not M.Desktop and M.db.voiceHold~="game" and not M.canReviewSpeech() then
            M.refreshVoice()
            status:SetText("游戏转写暂不可用")
            return
        end
        if M.Desktop and M.db.voiceHold=="system" then
            if replyFocus then
                M.Typing.reply(M.Overlay.reply)
            else M.popup("typing") end
            return
        end
        if M.db.voiceHold=="game" or M.canReviewSpeech() then
            if not focus() or context()~=job.target then return end
            self.press=job
            startGame(job,self,replyFocus,status)
            if job.hold then
                prompt(job,replyFocus)
                job.hold.done=function() endPrompt(job) end
            end
        elseif not keyboard and M.Desktop then
            M.Desktop.begin(self,job,context,focus,prompt,replyFocus,status)
        end
    end
    local function finish(self,keyboard)
        local job=self.press
        if not job or job.keyboard~=keyboard then return end
        self.press=nil
        if M.Desktop then M.hideMark(job) end
        local tap=job.hold and not keyboard and not M.Desktop and GetTime()-job.start<.35
        if tap and M.VoiceAdapter.pending and M.VoiceAdapter.pending.hold==job.hold then
            job.prompt.text:SetText("说一句 · 再点取消")
        else endPrompt(job) end
        if job.hold then
            M.VoiceAdapter:ReleaseHold(job.hold,tap)
            M.refreshVoice()
        elseif M.Desktop and job.started and context()==job.target and self:IsVisible() then
            M.Desktop.finish(job,status,replyFocus)
        end
    end
    button.startSpeech,button.finishSpeech=begin,finish
    button:SetScript("OnMouseDown",function(self,key)
        if key=="LeftButton" then begin(self,false) end
    end)
    button:SetScript("OnMouseUp",function(self,key)
        if key=="LeftButton" then finish(self,false) end
    end)
    button:SetScript("OnHide",function(self)
        M.cancelHold(self)
        if M.Desktop then M.hideMark(self.press) end
        self.press=nil
    end)
    button:SetScript("OnClick",function(_,key)
        if key~="RightButton" then return end
        if replyFocus then status:SetText("在会话窗右键麦克风设置") else M.voiceClick() end
    end)
end

-- A real user binding for the native service, independent from the desktop
-- push-to-talk chord. Do not open the last conversation on a stray keypress.
local keyOwner
function M.dictateKey(state)
    if state=="up" then
        if keyOwner then keyOwner:finishSpeech(true) keyOwner=nil end
    elseif state=="down" and not keyOwner then
        if not M.Desktop then M.refreshVoice() end
        if not M.Desktop and not u.voiceShown then
            if M.Overlay.selected then M.Typing.focusLauncher(M.Overlay.reply)
            elseif u.root:IsVisible() then M.Typing.focusLauncher()
            else M.print("请先打开要回复的会话") end
            return
        end
        if M.db.voiceHold=="system" then
            if M.Overlay.selected then M.Typing.reply(M.Overlay.reply)
            elseif u.root:IsVisible() and not u.dialog:IsVisible() then M.Typing.open()
            else M.print("请先打开要回复的会话") end
            return
        end
        if M.Desktop and M.db.voiceHold~="game" then
            M.print(M.Desktop.keyHint)
            return
        end
        local b=M.Overlay.selected and M.Overlay.reply.mic or u.mic
        if not b or not b:IsVisible() or u.dialog:IsVisible() then M.print("请先打开要回复的会话") return end
        keyOwner=b
        b:startSpeech(true)
    end
end

-- The only accepted attachment is an opaque fixed-size code. It can never
-- select a server, open a URL, run a command, or trigger a background fetch.
function M.mediaTitle(text)
    if type(text)~="string" or #text>100 then return end
    local label,body=text:match("^%[MUGE([^:]+):([%w_%-]+)%]$")
    if body and #body==64 and (label=="图片" or label=="视频") then return label end
end
function M.mediaPreview(text)
    local label=M.mediaTitle(text)
    return label and ("["..label..(M.mediaPanel and "]  点击查看附件" or "]  当前版本不支持此附件")) or text
end
function M.attachmentKind(m)
    if m.groupOut then return "clubSent" end
    if m.groupInvite then return "clubCard" end
    if m.picture and M.Pictures then return "picture" end
    if (m.channel=="WHISPER" or m.channel=="WHISPER_INFORM") and M.groupInvite(m.message) then return "joinCard" end
    if M.mediaPanel and M.mediaTitle(m.message) then return "media" end
end

function M.bubbleText(m)
    if m.groupOut then
        return "邀请加入  ·  "..m.groupOut.title.."\n"..M.Groups.deliveryLabel(m).."\n查看详情  ›"
    end
    if m.groupInvite then
        local inv=m.groupInvite
        return "群聊邀请  ·  "..inv.title.."\n"..inv.by.." 邀请你入群\n"..(inv.state or (inv.expires<=time() and "已过期" or "点击查看并加入  ›"))
    end
    if M.attachmentKind(m)=="joinCard" then
        local _,title=M.groupInvite(m.message)
        return "[公开频道邀请]  "..title.."  ·  点击查看"
    end
    if m.topic then return M.Activity.body(m) end
    local text=M.mediaPreview(m.message)
    if not m.system and text:find("{",1,true) then
        text=text:gsub("{[Rr][Tt]([1-8])}",function(id) return M.Activity.icon(id) end)
    end
    return text
end

function M.openAttachment(m)
    if m.groupOut then M.popup("clubSent",m) return end
    if m.groupInvite then M.popup("clubCard",m) return end
    if m.picture and M.Pictures then M.Pictures.view(m) return end
    local which=M.attachmentKind(m)
    if which then M.popup(which,which=="joinCard" and m or m.message) end
end
