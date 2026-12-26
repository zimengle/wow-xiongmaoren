local _, M = ...
local W,u=M.W,M.ui

-- A missing channel number should block dispatch, not typing. This field is
-- strictly scoped to BigFoot. Never turn a draft into a delayed send.
function M.worldInput(t)
    local e=u.worldDraft
    local live=M.Dock.live
    local world=M.db.native and t.kind=="CHANNEL" and t.name==M.ChannelBar.world
    local localOnly=world and (not M.joined[t.id] or e:GetText()~="" or M.read(e.IsInIMECompositionMode,e))
        and not (live and live.slot==u.slot)
    if not localOnly and e:HasFocus() then e:ClearFocus() end
    e:SetShown(localOnly==true)
    if localOnly then
        if M.joined[t.id] then
            u.send.text:SetText("填入原生")
            u.target:SetText("待确认  "..t.name)
        else
            u.target:SetText("本地草稿  ·  大脚世界")
            if M.ChannelBar:canReconnect() then u.send.text:SetText("修复频道") end
            if M.ChannelBar.repair then u.send.text:SetText("重连中…") end
        end
        e.hint:SetText(M.joined[t.id] and "输入消息…  回车填入原生框" or "输入消息…  频道确认前仅保存草稿")
    end
end

local function transferDraft()
    local e,t=u.worldDraft,M.current()
    if not e:IsVisible() or not M.db.native or t.kind~="CHANNEL" or t.name~=M.ChannelBar.world
        or M.read(e.IsInIMECompositionMode,e) then return end
    if M.localCommand(e,u.status) then return end
    M.scanChannels()
    if not M.joined[t.id] then
        u.status:SetText("草稿已保留，等待确认频道")
        if M.ChannelBar:canReconnect() then M.popup("repairWorld")
        else M.ChannelBar:joinIfMissing(t) end
        return
    end
    local text=e:GetText()
    local box=M.nativeCompose(text~="" and text or nil)
    if not box then e:SetFocus() return end
    e:SetText("")
    M.worldInput(t)
    u.status:SetText("核对大脚世界，回车发送")
end

local function updateLabel()
    local many=u.input:GetText():find("\n",1,true)
    u.send.text:SetText(many and "发首行" or "发送")
end

-- Only dispatch our own local commands. Never post a mistyped game command
-- to a whisper, guild or public channel, and never execute arbitrary macros.
function M.localCommand(edit,status)
    local text=edit:GetText()
    if not text:find("^%s*/") then return false end
    local command,args=text:match("^%s*/(%S+)%s*(.-)%s*$")
    command=command and command:lower()
    if (command=="muge" or command=="mugechat") and not text:find("[%c]") then
        edit:SetText("")
        edit:ClearFocus()
        if M.Overlay.selected and edit==M.Overlay.reply.edit then M.Overlay:remove(M.Overlay.selected) end
        SlashCmdList.MUGECHAT(args)
    else
        status:SetText("游戏命令请在原生聊天中输入")
    end
    return true
end

-- The full editor and the toast share exactly one player-initiated send path.
-- A captured whisper always uses its event sender, including realm and spaces.
function M.sendLine(t,text,recipient)
    if text:match("^%s*MG[PV]1:") then return false,M.Desktop and "请在截图预览中粘贴" or "插件版不支持图片数据" end
    if not t or M.db.threads[t.id]~=t then return false,"会话已失效，请重新选择" end
    if not text:find("%S") then return false,"请先输入消息" end
    if #text>255 then return false,"本行超过 255 字节" end
    if text:find("[%c]") then return false,"请移除控制字符" end
    if t.kind=="GROUP" then
        if recipient then return false,"请重新确认群聊目标" end
        return M.Groups.send(t,text)
    end
    local kind,target=M.target(t)
    if not kind then M.invalidate() return false,target end
    if recipient then
        if kind~="WHISPER" or M.key(target)~=M.key(recipient) then return false,"私聊对象已变化" end
        target=recipient
    end
    -- Battle.net has its own permissions and result. A player click with a
    -- freshly verified account ID must not be vetoed by the channel gate.
    if kind=="BN_WHISPER" then return M.BN.send(target,text) end
    if M.read(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown or InChatMessagingLockdown) then
        if kind=="WHISPER" then return false,"请用游戏输入框回复",true,"locked" end
        return false,"聊天受限，草稿已保留",true
    end
    local send=C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if type(send)~="function" then return false,"请使用原生输入",true end
    local ok,result
    if target then ok,result=pcall(send,text,kind,nil,target) else ok,result=pcall(send,text,kind) end
    if not ok then return false,"游戏限制发送，请用原生输入",true end
    result=M.clean(result)
    local codes=Enum and Enum.SendChatMessageResult
    if result==false or (type(result)=="number" and result~=(codes and codes.Success or 0)) then
        return false,"发送被拒绝，请检查频道权限",true
    end
    return true
end

local function submit()
    if u.worldDraft:IsVisible() then transferDraft() return end
    if M.useNative() then
        local t=M.current()
        if t.kind=="CHANNEL" and not M.joined[t.id] and M.ChannelBar:joinIfMissing(t) then return end
        M.Dock:submit(nil,M.nativeCompose)
        return
    end
    local e=u.input
    if M.read(e.IsInIMECompositionMode,e) then return end
    if M.localCommand(e,u.status) then return end
    local source=e:GetText()
    local line,rest=source:match("^([^\n]*)\n(.*)$")
    local t=M.current()
    local ok,err,_,reason=M.sendLine(t,line or source)
    if not ok and reason=="locked" and not rest then
        local box,why=M.nativeDraft(t,nil,source,true)
        if box and M.read(box.GetText,box)==source then
            M.drafts[t.id]=nil
            e:SetText("")
            e:ClearFocus()
            u.status:SetText("请核对原生抬头，按回车发送")
            return
        end
        err=why or "请核对原生草稿"
    end
    if not ok then u.status:SetText(err) return end
    M.drafts[t.id]=nil
    e:SetText(rest or "")
    u.status:SetText(rest and rest~="" and "下一行待确认" or err or "")
    if rest and rest~="" or t.kind=="GROUP" then e:SetFocus() else e:ClearFocus() end
end

function M.insert(text)
    M.closePopup()
    if u.worldDraft:IsVisible() then
        u.worldDraft:SetFocus()
        u.worldDraft:Insert(text)
        return
    end
    if M.useNative() then return M.nativeCompose(text) end
    u.input:SetFocus()
    u.input:Insert(text)
end

local function openInput()
    local t=M.current()
    if u.worldDraft:IsVisible() and M.ChannelBar:canReconnect() then M.popup("repairWorld") return end
    if t.kind=="CHANNEL" and not M.joined[t.id] and M.ChannelBar:joinIfMissing(t) then return end
    M.nativeCompose()
end

function M.buildInput()
    u.compose=W.frame(u.chat)
    local p=u.compose
    u.composeLine=W.frame(p,W.line)
    u.mic=W.button(p,"语音转文字",M.voiceClick,"mic")
    u.micLabel=W.text(p,11,W.mint)
    u.micLabel:SetText("语音转文字")
    u.voiceArea=W.button(p,nil,M.voiceClick)
    if not M.Desktop then
        local b=W.button(p,"系统听写",function(_,key) M.VoiceSetup:entry(nil,key) end,"mic")
        u.systemEntry=b
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        W.at(b.icon,1,4,16,16)
        W.glyph(b.icon,"mic",W.muted)
        b.label=W.at(W.text(b,10,W.muted),18,2,23,21)
        b.label:SetText("听写")
        b.keycap=W.round(W.frame(b),4,W.list)
        b.text=W.text(b.keycap,10,W.white,"CENTER")
        b.text:SetAllPoints()
        b.text:SetText(M.Typing.shortcut)
        b.tip=M.Typing.launcherTip
    end
    u.attach=W.button(p,M.mediaPanel and "图片、视频和群聊" or "群聊与更多功能",function() M.popup("attach") end,"plus")
    u.emoji=W.button(p,"表情  ·  右键打开动作表情",M.Activity.openPalette,"emoji")
    u.emoji:RegisterForClicks("LeftButtonUp","RightButtonUp")
    u.quick=W.button(p,"快捷回复",function() M.popup("quick") end,"quick")
    u.targetBtn=W.button(p,nil,function()
        if M.current().kind=="GROUP" then M.popup("club")
        elseif M.current().bn then M.focusInput()
        elseif M.db.native then openInput() else u.search:SetFocus() end
    end)
    u.target=W.text(u.targetBtn,11,W.gold,"RIGHT")
    u.target:SetAllPoints()
    u.send=W.button(p,"发送",function(...)
        if M.current().kind=="SYSTEM" then
            M.select("SYSTEM",nil,nil,not M.lootOnly)
            return
        end
        return submit(...)
    end)
    -- Submit once before the native editor can deactivate on focus loss.
    u.send:RegisterForClicks("LeftButtonDown")
    W.round(u.send,5,W.green)
    u.status=W.text(p,10,W.subtle,"RIGHT")
    if M.camera then u.camera=M.camera(p,u.status) end
    M.holdVoice(u.mic)
    M.holdVoice(u.voiceArea)
    u.slot=W.button(p,nil,openInput)
    W.round(u.slot,5,W.base)
    u.slot.hi:SetColorTexture(0,0,0,0)
    u.placeholder=W.text(u.slot,13,W.muted)
    u.placeholder:SetPoint("LEFT",11,0)
    u.slot.hint=u.placeholder
    u.worldDraft=W.field(p,"输入消息…  频道确认前仅保存草稿")
    u.worldDraft:SetMaxLetters(255)
    u.worldDraft:SetFrameLevel(u.slot:GetFrameLevel()+1)
    u.worldDraft:SetScript("OnEnterPressed",transferDraft)
    u.worldDraft:Hide()
    M.Dock:listen()
    u.inputScroll=W.frame(p,W.base,"ScrollFrame")
    local e=W.frame(u.inputScroll,nil,"EditBox")
    u.input=e
    e:SetAutoFocus(false)
    e:SetMultiLine(true)
    e:SetFontObject(ChatFontNormal or GameFontNormal)
    e:SetTextInsets(6,6,3,3)
    e:SetSize(230,36)
    e:SetMaxLetters(1024)
    u.inputScroll:SetScrollChild(e)
    e:SetScript("OnCursorChanged",function(_,x,y,w,h)
        local sf=u.inputScroll
        local top=-y
        local bottom=top+h
        local pos=sf:GetVerticalScroll()
        if top<pos then sf:SetVerticalScroll(math.max(0,top))
        elseif bottom>pos+sf:GetHeight() then sf:SetVerticalScroll(bottom-sf:GetHeight()) end
    end)
    u.inputScroll:EnableMouse(true)
    u.inputScroll:SetScript("OnMouseDown",function() e:SetFocus() end)
    W.wheel(u.inputScroll,function(d)
        local sf=u.inputScroll
        sf:SetVerticalScroll(M.clamp(sf:GetVerticalScroll()-d*18,0,sf:GetVerticalScrollRange()))
    end)
    e:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    e:SetScript("OnTextChanged",function() u.status:SetText("") updateLabel() end)
    e:SetScript("OnEnterPressed",function(self)
        if M.read(self.IsInIMECompositionMode,self) then return end
        if IsShiftKeyDown() then self:Insert("\n") else submit() end
    end)
end

function M.layoutComposerTools(w)
    local voice=u.voiceShown==true
    W.at(u.emoji,9,5,25,25)
    W.at(u.quick,39,5,25,25)
    W.at(u.mic,69,5,25,25):SetShown(voice)
    W.at(u.micLabel,94,7,64,21):SetShown(voice and w>=348)
    W.at(u.voiceArea,94,5,64,25):SetShown(voice and w>=348)
    local x=w<348 and 98 or 161
    if u.systemEntry then
        local b=u.systemEntry
        local wide=w>=348
        W.at(b,69,5,wide and 89 or 48,25):SetShown(not voice)
        b.icon:SetShown(wide)
        b.label:SetShown(wide)
        W.at(b.keycap,wide and 41 or 0,3,48,19)
        if not voice then x=wide and 161 or 120 end
    elseif not voice then x=69 end
    if u.camera then
        W.at(u.camera,x,5,25,25)
        x=x+28
    end
    W.at(u.attach,x,5,25,25)
    W.at(u.targetBtn,x+28,6,math.max(36,w-x-39),23)
end

function M.layoutInput(w,h)
    local native=M.db.native
    W.font(u.input,M.db.fontSize)
    W.font(u.worldDraft,M.db.fontSize)
    local height=native and 109 or 101
    W.at(u.compose,0,h-height,w,height)
    W.at(u.composeLine,0,0,w,1)
    M.layoutComposerTools(w)
    W.at(u.slot,8,31,w-24,41):SetShown(native)
    W.at(u.worldDraft,8,31,w-24,41)
    W.at(u.inputScroll,9,30,w-18,37):SetShown(not native)
    u.input:SetWidth(w-18)
    if not native then updateLabel() end
    W.at(M.Copy.paste,10,height-33,46,24)
    W.at(u.status,60,height-34,w-159,26)
    W.at(u.send,w-89,height-34,76,25)
end
