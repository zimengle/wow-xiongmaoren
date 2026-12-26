local _,M=...
-- One explicit request for a native in-channel transcript, never other speakers.
local V={event=false}
M.VoiceAdapter=V
local u=M.ui
local function call(...) return M.voiceQuery(...) end
local function api() return C_VoiceChat or {} end
function V:GetText() return self.text end
function V:GetError() return self.error end
function V:GetState()
    if self.pending then return "recognizing" end
    if self.error then return "error" end
    return self:Available(M.activeVoice()) and "idle" or "disconnected"
end
function V:OnComplete(fn) self.callback=fn end
function V:CanIdentify()
    return type(api().IsMemberLocalPlayer)=="function" or type(api().GetLocalPlayerMemberID)=="function"
end

function V:Supported()
    if not self.event or not self:CanIdentify() or not api().IsTranscribing then return false,"此客户端未提供可用的转写接口" end
    if call("IsTranscriptionAllowed")~=true or call("CanPlayerUseVoiceChat")==false or call("IsParentalDisabled")==true then return false,"当前游戏服务未开放转写" end
    if call("IsEnabled")==false then return false,"游戏语音未启用" end
    return true
end
function V:CanRequestTranscription()
    return type(api().ActivateChannelTranscription)=="function" and type(api().DeactivateChannelTranscription)=="function"
end
function V:Available(id,t)
    local supported,why=self:Supported()
    if not supported then return false,why end
    if not id then return false,"转文字需要先加入语音频道" end
    if (t or M.current()).kind=="SYSTEM" then return false,"系统会话不能填入草稿" end
    if not call("IsTranscribing") and not self:CanRequestTranscription() then
        return false,"请在游戏中启用语音转写"
    end
    return true
end
local function endSession(self,msg)
    local pending=self.pending
    self.pending=nil
    if pending and pending.hold and pending.hold.done then pending.hold.done() end
    self.error=msg
    if pending and pending.started then
        local ok=M.voiceAction("DeactivateChannelTranscription",pending.channel)
        if not ok then self.error="请在游戏语音频道中手动关闭转写" end
    end
    if self.error then ((pending and pending.status) or u.status):SetText(self.error) end
    if pending and pending.hold then M.refreshVoice() end
end
function V:Cancel(reason)
    if self.pending then endSession(self,reason) end
end
function V:Stop() self:Cancel() M.refreshVoice() end
function V:Start(id,hold)
    if self.pending then return false end
    if not hold and (not u.dialog.nativeVoice or not u.root:IsVisible() or not u.dialog:IsShown()) then return false end
    if id==nil or M.activeVoice()~=id then return false end
    local ready,reason=self:Available(id,hold and hold.thread)
    local status=hold and hold.status or u.status
    if not ready then status:SetText(reason) return false end
    local was=call("IsTranscribing")
    if hold and hold.review and not M.canReviewSpeech() then
        status:SetText("请检查语音设置") return false
    end
    if was==nil then status:SetText("无法读取游戏转写状态") return false end
    local job={channel=id,target=M.active,started=not was,hold=hold,status=status}
    self.pending,self.text,self.error=job,nil,nil
    if job.started and not M.voiceAction("ActivateChannelTranscription",id) then
        self.pending=nil
        self.error="游戏未允许开启转写"
        status:SetText(self.error)
        return false
    end
    status:SetText(hold and "请说话 · 频道可听见" or "等待游戏返回本人的语音转写")
    C_Timer.After(hold and 30 or 20,function()
        if self.pending==job then
            self:Cancel("未收到本人转写，游戏可能仅转写他人")
            M.refreshVoice()
        end
    end)
    return true
end

function V:Receive(member,channel,text)
    local j=self.pending
    if not j then return end
    member,channel,text=M.clean(member),M.clean(channel),M.clean(text)
    if not member or not channel or channel~=j.channel or channel~=M.activeVoice() then return end
    if j.hold then
        if not j.hold.valid() then self:Cancel("输入目标已变化，未填入") return end
    elseif M.active~=j.target or not u.root:IsVisible() or not u.dialog.nativeVoice or not u.dialog:IsShown() then
        self:Cancel("目标已变化，未填入转写") return
    end
    local own=call("IsMemberLocalPlayer",member,channel)
    if own==nil then own=call("GetLocalPlayerMemberID",channel)==member end
    if own~=true or type(text)~="string" or not text:find("%S") or text:find("[%c]") then return end
    if text:find("^%s*/") or text:find("|",1,true) then self:Cancel("转写含命令或链接，未填入") return end
    text=M.voiceTerms(text)
    if text:find("^%s*/") or text:find("[|%c]") or not text:find("%S") then
        self:Cancel("转写包含无效内容，未填入") return
    end
    if j.hold then
        -- Some clients return a sentence while still held. Only commit on release.
        if j.result then return end
        j.result=text
        if j.released then self:FinishHold(j) end
        return
    end
    if #text+(M.useNative() and 0 or #u.input:GetText())>255 then
        self:Cancel("转写与草稿合计超过 255 字节")
        M.refreshVoice()
        return
    end
    endSession(self,nil)
    self.text=text
    if self.callback then self.callback(text,j.target) end
end

function V:FinishHold(j)
    if not j or self.pending~=j or not j.hold or not j.released or not j.result then return end
    local h=j.hold
    if not h.valid() or M.activeVoice()~=j.channel or not self:Available(j.channel,h.thread)
        or (not M.Desktop and not M.VoiceSetup:toolbar()) then
        self:Cancel("输入目标已变化，未填入") return
    end
    if #h.original+#j.result>255 then self:Cancel("转写和草稿超过 255 字节") return end
    endSession(self)
    if h.review then
        if not self.error then M.reviewSpeech(h,j.result,j.channel) end
        return
    end
    if not h.valid() or not h.append(j.result) then h.status:SetText("草稿已变，未填入") return end
    self.text=j.result
    h.status:SetText(self.error or "已填入，请核对后发送")
end

function V:ReleaseHold(h,tap)
    local j=self.pending
    if not j or j.hold~=h then return end
    if not h.valid() then self:Cancel("输入目标已变化，未填入") return end
    j.released=true
    if j.result then self:FinishHold(j) return end
    h.status:SetText(tap and "请说话 · 频道可听见" or "等待本人转写…")
    C_Timer.After(tap and 15 or 5,function()
        if self.pending==j then self:Cancel("未收到本人转写"..(M.Desktop and M.Desktop.retry or "，草稿未改动")) M.refreshVoice() end
    end)
end

V:OnComplete(function(text,id)
    if M.active~=id or not u.root:IsVisible() then return end
    local old=u.input:GetText()
    M.closePopup()
    if M.useNative() then M.nativeCompose(text) return end
    u.input:SetText(old..text)
    u.status:SetText(V.error or "已填入本人转写，请核对后发送")
end)
