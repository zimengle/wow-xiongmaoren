local _,M=...
local u,W=M.ui,M.W
local T={}
M.Typing=T
T.tip="系统听写与帮助  ·  手动按 Win + H\n微软联网识别，游戏不一定能接收文字"
T.shortcut="Win + H"
T.directHint="Win + H 听写  ·  回车发送"
T.launcherTip="有光标时直接按 Win + H，听写后回车发送\n无需先点话筒。左键可回到输入框。\n微软联网识别，等系统提示聆听后再说话"

-- Windows settings and speech recognition are outside the game's API.
-- An empty editor is a reason to offer help, never evidence of denied access.
local steps={
    "1  点输入框，按 Win + H，等到「正在聆听」。",
    "2  按 Win + I 打开设置，检查网络与麦克风。",
    "    Win11 选「隐私和安全性」，Win10 选「隐私」。",
    "    在「麦克风」允许访问，检查桌面应用权限。",
    "    Win10 还需在「语音」开启联机语音识别。",
    "3  系统 → 声音 → 输入，选择正在用的话筒。",
    "4  回来点输入框重试。也可在记事本测试。",
}
local active
function T.dismiss(owner)
    if active and (not owner or active:GetParent()==owner) then
        local old=active
        active=nil
        old:Hide()
    end
end

-- Report only what the game can verify. The OS may not recognize a game
-- EditBox even when it has keyboard focus. Never refocus on a timer.
local focusTicket
local function inputHint(box,status,t,reply,entry)
    local ticket={}
    focusTicket=ticket
    local hint=status:GetWidth()>=144 and T.directHint or "按 Win + H 听写"
    status:SetText(hint)
    local function current()
        if ticket~=focusTicket or not status:IsVisible() or status:GetText()~=hint
            or u.dialog:IsVisible() or u.voiceShown then return false end
        local c=M.Overlay.selected
        if reply then return c and c.entry==entry and reply==M.Overlay.reply end
        return not c and M.current()==t
    end
    -- ChatFrame can deactivate the native editor after the click callback.
    C_Timer.After(.15,function()
        if not current() then return end
        if not box:IsVisible() or not box:HasFocus() then
            status:SetText("请先点一下输入框")
        end
    end)
    if M.read(box.GetText,box)=="" then
        C_Timer.After(7,function()
            if not current() or not box:IsVisible() or not box:HasFocus()
                or M.read(box.IsInIMECompositionMode,box) or M.read(box.GetText,box)~="" then return end
            status:SetText(reply and "没出字？右键话筒看帮助" or "没出字？右键打开校对框")
        end)
    end
end

-- Selecting a chat can restore highlighted text. Keep the next input from
-- overwriting that draft without moving the cursor during ordinary editing.
function T.appendPoint(box)
    if not box or not box:IsVisible() or not box:HasFocus() then return end
    local text=M.read(box.GetText,box)
    if not text or text:find("^%s*/") or M.read(box.IsInIMECompositionMode,box) then return end
    if box.HighlightText then box:HighlightText(#text,#text) end
    if box.SetCursorPosition then box:SetCursorPosition(#text) end
    return true
end

function T.focusLauncher(reply)
    focusTicket=nil
    local selected=M.Overlay.selected
    if reply then
        if reply~=M.Overlay.reply or not selected or not reply:IsVisible() then return end
    elseif not u.compose:IsVisible() then return end
    local status=reply and reply.hint or u.status
    if not reply and selected then status:SetText("请先处理快速回复") return end
    if u.dialog:IsVisible() then status:SetText("请先关闭弹窗") return end
    local entry=reply and selected.entry
    local t=entry and entry.t or M.current()
    if not t or t.kind=="SYSTEM" or (t.kind=="GROUP" and t.group and t.group.closed)
        or (not reply and t.kind=="WHISPER" and not t.bn and M.remoteRealm(t.name)) then
        status:SetText("请先选择可回复的会话")
        return
    end
    T.dismiss()
    M.dismissSpeech()
    if GameTooltip then GameTooltip:Hide() end
    local box
    if reply and reply.usingNative then
        box=reply.focusSpeechInput()
    elseif not reply and M.useNative(t) and not u.worldDraft:IsVisible() then
        box=M.nativeCompose()
    else
        box=reply and reply.edit or u.worldDraft:IsVisible() and u.worldDraft or u.input
        local text=M.read(box.GetText,box)
        if not box:IsVisible() or not text or text:find("^%s*/") or M.read(box.IsInIMECompositionMode,box) then
            status:SetText("请先完成当前输入")
            return
        end
        box:SetFocus()
    end
    if not box then return end -- keep any native destination error
    if not box:IsVisible() or not box:HasFocus() or selected~=M.Overlay.selected
        or (reply and entry~=selected.entry) or (not reply and M.current()~=t) then
        status:SetText("请核对当前输入框")
        return
    end
    if not T.appendPoint(box) then status:SetText("请先完成当前输入") return end
    inputHint(box,status,t,reply,entry)
    return box
end

local function card(owner)
    local f=W.round(W.frame(owner),9,W.dark,.99)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(owner:GetFrameLevel()+34)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetWidth(302)
    f.title=W.at(W.text(f,13,W.mint),13,7,260,22)
    f.lines={}
    for i=1,7 do f.lines[i]=W.at(W.text(f,11,W.white),13,16+i*20,278,20) end
    f.close=W.at(W.button(f,"关闭",function() T.dismiss(owner) end,"close"),270,5,26,26)
    f.link=W.at(W.button(f,"",function()
        if f.localMode and M.Desktop then T.setup(owner)
        else T.notice(owner,false,true) end
    end),4,3,261,30)
    W.tint(f.link.text,W.mint)
    f.back=W.round(W.button(f,"返回输入框",function()
        T.dismiss(owner)
        if owner==u.dialog then
            if u.dialog:IsVisible() and u.dialog.edit:IsVisible() then u.dialog.edit:SetFocus() end
        elseif owner==M.Overlay.reply and owner:IsVisible() and M.Overlay.selected then
            owner.focusSpeechInput()
        end
    end),5,W.active)
    W.at(f.back,14,186,274,28)
    f.configure=W.at(W.round(W.button(f,M.Desktop and "本次使用系统听写" or "一键配置系统听写",function()
        if active~=f or not f:IsVisible() or not f.configuring then return end
        if owner==M.Overlay.reply then
            local selected=M.Overlay.selected
            if not selected or selected.entry~=f.entry then T.dismiss(owner) return end
            if not owner.focusSpeechInput() then return end
            if M.Overlay.selected~=selected or selected.entry~=f.entry then return end
            T.dismiss(owner)
            T.preferSystem()
            owner.hint:SetText("按 Win + H 开始听写")
            T.notice(owner,false)
        else
            if M.current()~=f.target or M.Overlay.selected then T.dismiss(owner) return end
            T.dismiss(owner)
            T.configure()
        end
    end),6,W.green),14,80,274,34)
    f.more=W.at(W.button(f,"更多  ·  恢复本地听写",function()
        if active~=f or not f.configuring then return end
        if owner==u.compose then M.popup("voiceDetails") else T.notice(owner,true,true) end
    end),14,118,274,26)
    W.tint(f.more.text,W.muted)
    f:SetScript("OnHide",function()
        if active==f then active=nil end
        f.configuring,f.target,f.entry=nil,nil,nil
    end)
    owner.typingHelp=f
    return f
end

function T.notice(owner,localMode,expand)
    if not owner or not owner:IsVisible() then return end
    T.dismiss()
    local f=owner.typingHelp or card(owner)
    active=f
    f.localMode=localMode
    f.configure:Hide()
    f.more:Hide()
    expand=expand==true
    f:ClearAllPoints()
    if expand then
        -- Place steps beside the editor, including replies near the screen top.
        local left=M.read(owner.GetLeft,owner) or 0
        if left>=312 then f:SetPoint("TOPRIGHT",owner,"TOPLEFT",-6,0)
        else f:SetPoint("TOPLEFT",owner,"TOPRIGHT",6,0) end
    else f:SetPoint("BOTTOM",owner,"TOP",0,5) end
    f.link:SetShown(not expand)
    f.title:SetShown(expand)
    f.back.text:SetText(owner==u.dialog and not owner.typingTarget and "知道了" or "返回输入框")
    f.back:SetShown(expand)
    f:SetHeight(expand and 226 or 36)
    f.link.text:SetText(localMode and "没看到录音声纹？点击查看怎么恢复" or "手动按 Win + H  ·  没出字？查看设置")
    f.title:SetText(localMode and "本地听写  ·  录音没反应" or "Windows 听写  ·  没有文字时")
    local lines=localMode and M.Desktop and M.Desktop.steps or steps
    for i,line in ipairs(f.lines) do
        line:SetText(lines[i] or "")
        line:SetShown(expand)
    end
    f:Show()
    local token={}
    f.ticket=token
    if not expand then
        C_Timer.After(9,function() if active==f and token==f.ticket then T.dismiss(owner) end end)
    end
end

-- Configure only the current character's choice of input method. No OS
-- setting, network request, microphone state or desktop process is changed.
function T.preferSystem()
    if M.db.voiceHold=="system" then return end
    M.db.beforeSystem=M.db.voiceHold
    M.db.voiceHold="system"
    M.refreshVoice()
end

function T.restore()
    local old=M.db.beforeSystem
    if old~="game" and old~="review" then old=nil end
    M.db.voiceHold,M.db.beforeSystem=old,nil
    M.refreshVoice()
end

function T.setup(owner)
    if not owner or not owner:IsVisible() then return end
    T.notice(owner,true)
    local f=owner.typingHelp
    f.ticket=nil
    f.configuring=true
    f.target=M.current()
    f.entry=owner==M.Overlay.reply and M.Overlay.selected and M.Overlay.selected.entry
    f.link:Hide()
    f.title:SetText("语音转文字")
    f.title:Show()
    f.lines[1]:SetText(M.Desktop and "重载或重新登录后恢复本地听写。" or "将 Windows 听写设为这个角色的默认方式。")
    f.lines[2]:SetText("按 Win + H 开始，由微软联网识别。")
    f.lines[1]:Show()
    f.lines[2]:Show()
    f:SetHeight(152)
    f.configure:Show()
    f.more:Show()
    if owner==M.Overlay.reply then
        f:ClearAllPoints()
        local left=M.read(owner.GetLeft,owner) or 0
        if left>=312 then f:SetPoint("TOPRIGHT",owner,"TOPLEFT",-6,0)
        else f:SetPoint("TOPLEFT",owner,"TOPRIGHT",6,0) end
    end
end

function T.configure()
    T.preferSystem()
    if M.Overlay.selected then T.reply(M.Overlay.reply) else T.open() end
end

function T.open()
    if M.VoiceSetup and M.VoiceSetup.frame and M.VoiceSetup.frame:IsShown() then M.VoiceSetup:close() end
    if u.dialog:IsVisible() and u.dialog.typingTarget==M.current() then
        u.dialog.edit:SetFocus()
        return
    end
    if M.db.hidden then M.toggle() end
    M.popup("typing")
end

function T.reply(p)
    if not M.Overlay.selected or not p:IsVisible() then return end
    if p.focusSpeechInput() then
        p.hint:SetText("手动按 Win + H · 联网识别")
        T.notice(p,false)
    end
end

-- A user-operated OS input method can type into this plain EditBox.
-- There is no OS call here. Never treat a key press as proof of a recording.
function M.typingPanel(row)
    local p,t=u.dialog,M.current()
    local compact=not M.Desktop or M.db.voiceHold=="system"
    p.typingTarget=t
    local title="系统听写  ·  "..(t and M.chatTitle(t) or "选择会话")
    p.heading:SetText(title)
    local e=p.edit
    e:SetMaxLetters(255)
    e.hint:SetText("按 Win + H 开始听写")
    e:Show()
    e:SetFocus()
    local function help()
        p.typingWait=nil
        T.notice(p,false,true)
    end
    row(2,"Win + H  ·  使用微软联网识别",function() e:SetFocus() end)
    row(3,"听写关了或没出字？查看设置步骤",help,true)
    local function waitForText()
        local pending={}
        p.typingWait=pending
        C_Timer.After(6,function()
            if p.typingWait~=pending or not p:IsVisible() or not e:IsVisible()
                or M.current()~=t or M.read(e.IsInIMECompositionMode,e) then return end
            local value=M.read(e.GetText,e)
            if value and not value:find("%S") then
                if compact then p.heading:SetText("没出字？按 Win + H 或点「帮助」")
                else help() end
            end
        end)
    end
    waitForText()
    local original,corrected
    local function safe()
        if M.read(e.IsInIMECompositionMode,e) then return end
        local text=M.read(e.GetText,e)
        if not text or not text:find("%S") then p.heading:SetText("还没有文字，请查看听写设置") help() return end
        if text:find("^%s*/") or text:find("[|%c]") then p.heading:SetText("请移除命令、链接或换行") return end
        return text
    end
    local function offer()
        row(4,corrected and "还原听写原文" or "魔兽术语纠错  ·  预览",function()
            local text=safe()
            if not text then return end
            if corrected and text==corrected then
                e:SetText(original)
                corrected,original=nil,nil
            else
                local result=M.voiceTerms(text)
                if result==text then
                    p.heading:SetText(M.db.noVoiceTerms and "游戏转写词库已关闭" or "没有匹配的错词")
                    return
                end
                original,corrected=text,result
                e:SetText(result)
            end
            offer()
        end)
        local b=p.rows[4][1]
        if not M.Desktop then
            W.at(b,82,110,92,30)
            b.text:SetText(corrected and "还原原文" or "术语纠错")
            b.tip="只修改校对框中的文字，确认后再填入草稿"
        elseif compact then b:Hide() end
    end
    p.onSearch=function()
        local text=M.read(e.GetText,e)
        if text and text:find("%S") then
            p.typingWait=nil
            p.heading:SetText(title)
            T.dismiss(p)
        end
        if corrected and M.read(e.GetText,e)~=corrected then corrected,original=nil,nil offer() end
    end
    offer()
    local function fill()
        if not p:IsVisible() or p.typingTarget~=t then return end
        local text=safe()
        if not text then return end
        if not t or M.current()~=t or M.db.threads[t.id]~=t or t.kind=="SYSTEM"
            or (t.kind=="GROUP" and not M.Groups.active(t)) or (t.kind=="WHISPER" and not t.bn and M.remoteRealm(t.name))
            or M.Overlay.selected then p.heading:SetText("目标不可用，请重新选择会话") return end
        local box
        if u.worldDraft:IsVisible() then box=u.worldDraft
        elseif not M.useNative() then box=u.input
        else
            box=M.nativeCompose()
            if not box then p.heading:SetText("请先确认原生输入目标") e:SetFocus() return end
        end
        local before=M.read(box.GetText,box)
        if not before or not box:IsVisible() or before:find("^%s*/") or M.read(box.IsInIMECompositionMode,box)
            or #before+#text>255 then p.heading:SetText("检查原草稿及 255 字节上限") e:SetFocus() return end
        if box.HighlightText then box:HighlightText(#before,#before) end
        if box.SetCursorPosition then box:SetCursorPosition(#before) end
        if not pcall(box.Insert,box,text) or M.read(box.GetText,box)~=before..text then
            p.heading:SetText("填入未确认，请检查原草稿") return
        end
        M.closePopup()
        box:SetFocus()
        u.status:SetText("已填入，请核对后发送")
    end
    row(5,"填入当前草稿  ·  不发送",fill,true)
    e:SetScript("OnEnterPressed",fill)
    if not M.Desktop then
        p:SetHeight(153)
        local guide,primary=p.rows[3][1],p.rows[5][1]
        W.at(guide,12,110,64,30)
        guide.text:SetText("帮助")
        guide.tip=nil
        W.at(primary,180,110,110,30)
        primary.text:SetText("填入草稿")
        primary.tip="回车也可填入，不会自动发送"
        W.color(primary,W.green)
        W.tint(primary.text,W.white)
        return
    end
    local function mode()
        local reset=M.db.beforeSystem and "恢复之前的游戏转写" or "切回本地按住说话"
        row(6,M.db.voiceHold=="system" and reset or "本次使用系统听写",function()
            if M.db.voiceHold=="system" then T.restore() else T.preferSystem() end
            mode()
            e:SetFocus()
        end,M.db.voiceHold=="system")
    end
    mode()
    row(7,"返回语音设置",function() M.popup("voice") end)
    if compact then
        if M.Desktop then
            row(2,"切回本地听写  ·  点话筒说话",function()
                if p.typingTarget~=t or M.current()~=t or not p:IsVisible() then return end
                if M.read(e.IsInIMECompositionMode,e) or e:GetText()~="" then
                    p.heading:SetText("请先填入草稿或清空文字")
                    e:SetFocus()
                    return
                end
                M.db.voiceHold,M.db.beforeSystem=nil,nil
                M.closePopup()
                M.refreshVoice()
            end,true)
        end
        p:SetHeight(153)
        local r=p.rows
        r[4][1]:Hide()
        r[6][1]:Hide()
        r[7][1]:Hide()
        local primary=r[5][1]
        W.at(primary,168,110,122,30)
        W.color(primary,W.green)
        W.tint(primary.text,W.white)
        primary.text:SetText("填入草稿")
        local guide=r[3][1]
        W.at(guide,88,110,74,30)
        guide.text:SetText("帮助")
        guide.tip=nil
        if not p.typingMore then
            p.typingMore=W.at(W.round(W.button(p,"更多"),5,W.list),12,110,70,30)
        end
        p.typingMore:SetScript("OnClick",function()
            if p.typingTarget~=t or not p:IsVisible() then return end
            compact=false
            row(2,"Win + H  ·  使用微软联网识别",function() e:SetFocus() end)
            p.typingMore:Hide()
            p:SetHeight(290)
            p.heading:SetText(title)
            row(3,"听写关了或没出字？查看设置步骤",help,true)
            row(5,"填入当前草稿  ·  不发送",fill,true)
            r[4][1]:Show()
            r[6][1]:Show()
            r[7][1]:Show()
            e:SetFocus()
        end)
        p.typingMore:Show()
    end
end

