local _,M=...
local u,W=M.ui,M.W

-- The standalone client can consume a personal, game-supplied transcript.
-- Never open a channel, change microphone settings or touch the OS clipboard.
function M.canReviewSpeech()
    if M.Desktop or M.db.voiceHold=="system" or not M.VoiceAdapter:Supported() or not M.activeVoice()
        or M.voiceQuery("IsLoggedIn")==false or M.voiceQuery("IsVoiceChatConnected")==false
        or M.voiceQuery("IsMuted")~=false or M.voiceQuery("IsParentalMuted")==true then return false end
    local running=M.voiceQuery("IsTranscribing")
    -- An explicit press may temporarily request one phrase if the game also
    -- exposes the matching stop function. No wizard or permanent setting.
    return running==true or (running==false and M.VoiceAdapter:CanRequestTranscription())
end

local current
function M.dismissSpeech(button)
    local f=current
    if not f or (button and f.request.button~=button) then return end
    current=nil
    f.request=nil
    f.body:SetText("")
    f:Hide()
end

local function commit(f)
    local h=f.request
    if current~=f or not h then return end
    M.dismissSpeech()
    if not M.canReviewSpeech() or M.activeVoice()~=h.channel or not h.valid()
        or M.db.threads[h.thread.id]~=h.thread or #h.original+#h.text>255 then
        h.status:SetText("草稿、频道或语音状态已变，未填入")
        return
    end
    h.status:SetText(h.append(h.text) and "已填入，核对后发送" or "请核对当前草稿")
end

local function build(owner)
    local f=W.round(W.frame(owner),9,W.list,.99)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(owner:GetFrameLevel()+24)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetSize(286,120)
    f:SetPoint("BOTTOM",owner,"TOP",0,6)
    f.title=W.at(W.text(f,11,W.mint),12,6,236,20)
    W.at(W.button(f,"取消",function() M.dismissSpeech() end,"close"),258,5,22,22)
    f.body=W.at(W.text(f,12,W.white),12,30,262,24)
    f.body:SetWordWrap(true)
    f.info=W.text(f,10,W.muted)
    f.info:SetText("仅填入草稿，不发送")
    f.fill=W.round(W.button(f,"填入草稿",function() commit(f) end),5,W.green)
    f.fill:RegisterForClicks("LeftButtonDown")
    f:SetScript("OnHide",function()
        if current==f then current=nil end
        f.request=nil
        f.body:SetText("")
    end)
    owner.transcript=f
    return f
end

function M.reviewSpeech(h,text,channel)
    M.dismissSpeech()
    if not h.valid() or not M.canReviewSpeech() or M.activeVoice()~=channel then
        h.status:SetText("输入目标或语音状态已变，未填入")
        return
    end
    local owner=h.reply and M.Overlay.reply or u.compose
    local f=owner.transcript or build(owner)
    h.channel,h.text=channel,text
    f.request,current=h,f
    f.title:SetText("本人转写  ·  "..M.chatTitle(h.thread))
    f.body:SetText(text)
    local y=math.max(24,math.ceil(f.body:GetStringHeight()))+38
    f.body:SetHeight(y-38)
    f:SetHeight(y+40)
    W.at(f.info,12,y,166,28)
    W.at(f.fill,186,y,88,28)
    f:Show()
    h.status:SetText("核对后点「填入草稿」")
    C_Timer.After(30,function()
        if current==f and f.request==h then M.dismissSpeech() end
    end)
end
