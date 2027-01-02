-- macOS delivers live IME edits. Windows receives a short commit window from the companion.
local mac = IsMacClient and IsMacClient()
local version = "3.5.3"
local macInput = "还没检测到 Command"
BINDING_HEADER_WETYPECHAT = "微信语音快聊"
BINDING_NAME_WETYPECHAT_HOLD = mac and "微信语音接收框（默认 Command+S）" or "按住说话（默认 Alt+S）"

local driver = CreateFrame("Frame")
local db, current, testNext, lastAlt, pendingBinding
local lastTrigger = "尚未收到按键"
local KEY, ACTION = mac and "META-S" or "ALT-S", "WETYPECHAT_HOLD"
local SETTLE, EMPTY_TIMEOUT, MAX_HOLD = 0.70, 3.5, 65
local labels = {
    PARTY="小队", RAID="团队", GUILD="公会", OFFICER="官员",
    INSTANCE_CHAT="副本", WHISPER="密语", BN_WHISPER="战网密语",
    SAY="说话", YELL="大喊", CHANNEL="公共频道",
}
local function note(s)
    print("|cff75dbc6[语音快聊]|r "..s)
end
local function report(s)
    lastTrigger = s
    note(s)
end

local bar = CreateFrame("Frame", nil, UIParent)
bar:SetFrameStrata("DIALOG")
bar:SetPoint("CENTER", UIParent, "CENTER", 0, 145)
bar:SetHeight(32)
local bg = bar:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0.03, 0.06, 0.10, 0.93)
local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("CENTER")
bar:Hide()

local function hint(s, manual)
    if s == bar.message then return end
    bar.message = s
    title:SetText(s)
    if manual then title:SetTextColor(1, 0.82, 0.42)
    else title:SetTextColor(0.53, 0.95, 0.83) end
    bar:SetWidth(title:GetStringWidth() + 32)
    bar:Show()
end

local function stop()
    current = nil
    driver:SetScript("OnUpdate", nil)
    bar.message = nil
    bar:Hide()
end

local function secret(v)
    return issecretvalue and issecretvalue(v)
end

local function focused(box)
    return not box:IsForbidden() and box:IsVisible() and box:HasFocus()
        and ChatFrameUtil.GetActiveWindow() == box
end

local function locked()
    return C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

local Paste = {}
local ready = CreateFrame("Frame",nil,UIParent)
ready:SetSize(12,12)
ready:SetPoint("CENTER",UIParent,"CENTER",0,0)
ready:SetFrameStrata("TOOLTIP")
local dot = ready:CreateTexture(nil,"OVERLAY")
dot:SetAllPoints()
ready:Hide()
local function indicate(r,g,b)
    dot:SetColorTexture(r/255,g/255,b/255,1)
    ready:Show()
    local untilTime = GetTime()+0.38
    ready:SetScript("OnUpdate", function(self)
        if GetTime() >= untilTime then self:SetScript("OnUpdate",nil) self:Hide() end
    end)
end
do
local pending
local WINDOW = 1.15
local labels = {PARTY="小队", RAID="团队", INSTANCE_CHAT="副本", GUILD="公会",
    OFFICER="官员", WHISPER="密语", SAY="说话", YELL="大喊", CHANNEL="频道"}

-- A deliberate click can confirm restricted public messages. No Enter binding.
local card = CreateFrame("Button", nil, UIParent)
card:SetFrameStrata("DIALOG")
card:SetPoint("CENTER", UIParent, "CENTER", 0, 145)
local bg = card:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0.03, 0.06, 0.10, 0.93)
local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("CENTER")
title:SetWidth(390)
card:Hide()
local function preview(s, click)
    card:EnableMouse(click == true)
    title:SetText(s)
    if click then title:SetTextColor(1, 0.82, 0.42)
    else title:SetTextColor(0.53, 0.95, 0.83) end
    card:SetSize(412, title:GetStringHeight()+16)
    card:Show()
end

-- On Mac the editor must already have focus when WeType starts dictation.
local receiver = CreateFrame("EditBox", nil, UIParent)
receiver:SetAutoFocus(false)
receiver:SetFontObject(ChatFontNormal)
receiver:SetSize(280, 24)
receiver:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 80)
receiver:EnableMouse(false)
receiver:SetAlpha(0)
receiver:SetMaxBytes(512)
receiver:Hide()
local function detach()
    if receiver:HasFocus() then receiver:ClearFocus() end
    receiver:Hide()
    receiver:SetText("")
end
local function dismiss(reason)
    pending = nil
    ready:Hide()
    card:SetScript("OnUpdate", nil)
    card:Hide()
    title:SetText("")
    detach()
    if reason then lastTrigger = reason end
end
local function cancelPaste(reason)
    local report = pending and pending.test
    dismiss(reason)
    if report then note(reason) end
end

local function destination(bridge)
    local box = ChatFrameUtil.ChooseBoxForSend()
    if mac and not box then box = (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox) or ChatFrame1EditBox end
    if not box or box:IsForbidden() or box.isGM or box.disableActivate then
        return nil, "游戏暂未提供可用的聊天频道"
    end
    -- An inactive editor can retain a draft or an unapplied setText flag
    -- until it is shown again. The bridge uses a separate control and never
    -- reads that draft into its message or changes the native editor.
    if not (bridge and box:IsVisible() == false) then
        local draft = box:GetText()
        if secret(draft) then return nil, "聊天框内容受保护" end
        if draft ~= "" or box.setText == 1 then return nil, "聊天框有草稿，未改动原文" end
    end
    local kind = box:GetChatType()
    if secret(kind) or not labels[kind] then return nil, "当前聊天频道不可用" end
    local peer, name
    if kind == "WHISPER" then
        peer = box:GetTellTarget()
        if secret(peer) or type(peer) ~= "string" or peer == "" then return nil, "密语对象不可用" end
    elseif kind == "CHANNEL" then
        peer = box:GetChannelTarget()
        if secret(peer) or not peer or peer == 0 then return end
        local id
        id, name = GetChannelName(peer)
        if secret(name) or id ~= peer or not name or name == "" then return end
    end
    return box, kind, peer, name
end
local function valid(s)
    local box, kind, peer, name = destination(s.bridge or s.mac)
    return box == s.box and kind == s.kind and peer == s.peer and name == s.name
end
local function canPost(kind)
    if kind == "PARTY" then return IsInGroup(LE_PARTY_CATEGORY_HOME) end
    if kind == "RAID" then return IsInRaid(LE_PARTY_CATEGORY_HOME) end
    if kind == "INSTANCE_CHAT" then return IsInGroup(LE_PARTY_CATEGORY_INSTANCE) end
    if kind == "GUILD" or kind == "OFFICER" then return IsInGuild() end
    return true
end

-- Match ASCII controls explicitly. Lua %c can also match bytes in UTF-8 on macOS.
local function safeMessage(text)
    return not (secret(text) or #text >= 255 or not text:find("[\228-\233][\128-\191][\128-\191]")
        or text:find("[|%z\1-\31\127]") or text:match("^%s*/") or text:match("^%s*／"))
end
local function needsConfirmation(kind)
    local inside, where = IsInInstance()
    return kind == "CHANNEL" or ((kind == "SAY" or kind == "YELL")
        and not (inside and (where == "party" or where == "raid")))
end
local function submit(s, text)
    local ok, result = pcall(C_ChatInfo.SendChatMessage, text, s.kind, s.box.languageID, s.peer)
    if not ok or result == false or (type(result) == "number" and result ~= 0) then
        report("游戏未接受本次语音，未重试。")
        return false
    end
    lastTrigger = "已向"..s.label.."提交转写"
    return true
end

-- Keep the native editor visible so the IME can position its candidate window.
-- Never guess the end of Fn from a pause in the transcript. Only an explicit
-- right Option release in the opt-in mode can trigger automatic submission.
local function macHint(s, message)
    preview((s.test and "试说 · " or "")..s.label.."  ·  "..message.."  ·  Esc 取消", false)
end
local function macFinish(s, manual)
    if pending ~= s or GetTime() >= s.expire or not receiver:HasFocus()
        or GetCurrentKeyBoardFocus() ~= receiver or CHAT_FOCUS_OVERRIDE or not UIParent:IsVisible()
        or db.off or not valid(s) then return cancelPaste("频道或焦点已变，已取消") end
    if receiver:IsInIMECompositionMode() then return end
    local text = receiver:GetText()
    if not safeMessage(text) then
        s.auto = false
        return macHint(s, "请检查中文消息，最多 254 字节")
    end
    if s.test then
        testNext = nil
        dismiss("试说完成，未发送")
        return note("试说 · "..s.label.." · "..text.."（未发送）")
    end
    if not manual and needsConfirmation(s.kind) then
        s.auto = false
        return macHint(s, "请核对后回车发送")
    end
    dismiss()
    if GetCurrentKeyBoardFocus() or CHAT_FOCUS_OVERRIDE or not valid(s) or locked() or not canPost(s.kind) then
        return report("频道、焦点或权限已变，未发送。")
    end
    submit(s, text)
end
local function macTick()
    local s, now = pending, GetTime()
    if not s or not s.mac then return end
    -- Escape is handled by OnEscapePressed. No polling of physical key state.
    if now >= s.expire or not receiver:HasFocus() or CHAT_FOCUS_OVERRIDE or not UIParent:IsVisible() then
        return cancelPaste("接收已取消或超时")
    end
    if s.prime and s.up and not s.changed and now-s.up > 1.5
        and not receiver:IsInIMECompositionMode() then
        return dismiss("已开框，未收到转写。用 /wxv test 先开框再按左 Command+S。")
    end
    if not s.auto or not s.up then return end
    if IsAltKeyDown() or IsControlKeyDown() or IsShiftKeyDown() then
        s.auto = false
        return macHint(s, "检测到组合键，请核对后回车发送")
    end
    if receiver:IsInIMECompositionMode() then s.changed = now return end
    if not s.changed then
        if now - s.up > EMPTY_TIMEOUT then
            dismiss()
            report("微信未传入文字，请用 /wxv talk 先打开接收框。")
        end
    elseif now - math.max(s.up, s.changed) >= SETTLE then
        macFinish(s, false)
    end
end
function Paste.macBegin(auto, prime)
    if not db or db.off or pending then return end
    if GetCurrentKeyBoardFocus() or CHAT_FOCUS_OVERRIDE or not UIParent:IsVisible() then
        return report("游戏输入焦点被占用，先关闭其他输入框。")
    end
    local box, kind, peer, name = destination(true)
    if not box then return report(kind or "当前频道不可用。") end
    local label = labels[kind]
    if name or peer then label = label.." "..(name or peer) end
    local now = GetTime()
    pending = {mac=true, auto=auto, prime=prime, test=testNext, box=box, kind=kind, peer=peer, name=name,
        label=label, start=now, expire=now+MAX_HOLD}
    lastTrigger = "已打开微信语音接收框"
    card:SetAlpha(1)
    macHint(pending, auto and "松开右 Option 后结束"
        or prime and "保持左 ⌘，按住 S 说话，回车确认" or "按住左 ⌘S 说话，回车确认")
    card:SetScript("OnUpdate", function()
        if not pcall(macTick) then dismiss() report("语音接收中断，未发送。") end
    end)
    receiver:Show()
    receiver:SetFocus()
    if not receiver:HasFocus() then dismiss() report("游戏未允许语音输入。") end
end
function Paste.commandUp()
    if pending and pending.prime then
        pending.up = GetTime()
        macHint(pending, "核对文字，回车确认")
    end
end
function Paste.cancelPrime()
    if pending and pending.prime and not pending.changed then dismiss("其他组合键，已取消") end
end
function Paste.macUp()
    local s, now = pending, GetTime()
    if not s or not s.mac or not s.auto or s.up then return end
    if now-s.start < 0.32 then return dismiss("按键时间太短") end
    s.up = now
    macHint(s, "等待微信完成转写")
end

local function acceptPaste(self, user)
    local s = pending
    if s and s.mac then
        if user then
            s.changed = GetTime()
            lastTrigger = "接收框已收到文字"
        end
        return
    end
    if not user or not s or s.text then return end
    if s.bridge then
        s.changed = GetTime()
        ready:Hide()
        return
    end
    local text = self:GetText()
    if not safeMessage(text) then
        return cancelPaste("请粘贴一条不超过 254 字节的中文普通消息。")
    end
    s.text, s.expire = text, GetTime()+10
    detach()
    lastTrigger = "已接收文字"
    if s.test then
        testNext = nil
        preview("试说  ·  不会发送  ·  "..s.label.."\n"..text, false)
    else
        preview(s.label.."  ·  点击发送  ·  右键取消\n"..text, true)
    end
end
receiver:SetScript("OnTextChanged", function(self, user)
    if not pcall(acceptPaste, self, user) then dismiss("接收文字失败") end
end)
receiver:SetScript("OnEditFocusLost", function()
    if pending and not pending.text then dismiss("焦点已变化") end
end)
receiver:SetScript("OnEscapePressed", function() dismiss("已取消") end)
receiver:SetScript("OnEnterPressed", function()
    if not pending or not pending.mac then return dismiss("已取消") end
    if pending.auto then return end
    if not pcall(macFinish, pending, true) then dismiss() report("无法确认转写，未发送。") end
end)
if mac then
    receiver:ClearAllPoints()
    receiver:SetPoint("TOP", card, "BOTTOM", 0, -3)
    receiver:SetSize(392, 32)
    receiver:SetAlpha(1)
    receiver:SetFrameStrata("DIALOG")
    local fill = receiver:CreateTexture(nil, "BACKGROUND")
    fill:SetPoint("TOPLEFT", -10, 0)
    fill:SetPoint("BOTTOMRIGHT", 10, 0)
    fill:SetColorTexture(0.03, 0.06, 0.10, 0.93)
end
receiver:SetScript("OnKeyDown", function(_, key)
    if pending and pending.prime and (pending.up or key ~= "S") and key ~= "LMETA"
        and key ~= "META" and key ~= "ENTER" and key ~= "ESCAPE" then
        Paste.cancelPrime()
    end
    if pending and pending.mac and pending.auto and key:match("^[A-Z0-9]$") then
        pending.auto = false
        macHint(pending, "检测到按键，请核对后回车发送")
    end
    if not pending or not pending.bridge then return end
    if key == "W" or key == "A" or key == "S" or key == "D" or key == "SPACE"
        or key:match("^%d$") or key == "TAB" then
        dismiss("操作角色，已停止接字")
    end
end)
local function finish(s)
    local text = receiver:GetText()
    dismiss()
    if not safeMessage(text) then
        return report("未收到完整的中文转写，未发送。")
    end
    if s.test then
        testNext = nil
        return note("试说 · "..s.label.." · "..text)
    end
    if db.off or db.mode ~= "bridge" or not valid(s) or locked() or not canPost(s.kind)
        or GetCurrentKeyBoardFocus() or CHAT_FOCUS_OVERRIDE then
        return report("频道、焦点或权限已变，未发送。")
    end
    if needsConfirmation(s.kind) then
        indicate(250,141,25)
        return report(s.label.."频道限制自动发送，未发出。")
    end
    if submit(s, text) then indicate(68,158,250) end
end
local function expire()
    local s = pending
    if not s then return end
    if GetTime() >= s.expire then
        dismiss("未收到转写")
        if s.bridge then
            indicate(240,51,80)
            report("已接到松键信号，微信未传入文字。")
        end
        return
    end
    if IsKeyDown("ESCAPE") then return dismiss("已取消") end
    if s.bridge then
        if not receiver:HasFocus() or CHAT_FOCUS_OVERRIDE then
            return dismiss("已取消")
        end
        if s.changed and GetTime()-s.changed >= 0.10 and not receiver:IsInIMECompositionMode() then
            return finish(s)
        end
    end
    if s.text and (CHAT_FOCUS_OVERRIDE or GetCurrentKeyBoardFocus()) then dismiss("焦点已变化") end
end
function Paste.bridge()
    if mac or not db or db.off or db.mode ~= "bridge" then return end
    if pending and pending.bridge and (GetTime() >= pending.expire or not receiver:HasFocus()) then
        dismiss("已清理上次未结束的接收")
    end
    if current or pending then return end
    if GetCurrentKeyBoardFocus() then return report("其他输入框正在使用键盘，未接收语音。") end
    if CHAT_FOCUS_OVERRIDE or not UIParent:IsVisible() then return report("游戏暂时接管了输入，未接收语音。") end
    local box,kind,peer,name = destination(true)
    if not box then return report(kind or "当前频道不可用。") end
    lastTrigger = "已收到松键信号，等待微信文字"
    pending = {bridge=true,box=box,kind=kind,peer=peer,name=name,label=labels[kind],
        test=testNext,expire=GetTime()+1.35}
    card:EnableMouse(false)
    card:SetAlpha(0)
    card:SetScript("OnUpdate",function()
        if not pcall(expire) then
            dismiss()
            report("处理微信文字失败，本次已取消。")
        end
    end)
    card:Show()
    receiver:Show()
    receiver:SetFocus()
    if receiver:HasFocus() then
        ready:SetScript("OnUpdate",nil)
        dot:SetColorTexture(25/255,226/255,162/255,1)
        ready:Show()
    else dismiss() report("游戏未允许接收文字。") end
end
function Paste.begin()
    if current or pending or CHAT_FOCUS_OVERRIDE or GetCurrentKeyBoardFocus()
        or IsAltKeyDown() or IsShiftKeyDown() or not UIParent:IsVisible() then return end
    local box, kind, peer, name = destination()
    if not box then
        lastTrigger = "有草稿或频道不受支持"
        return note(lastTrigger)
    end
    local label = labels[kind]
    if name or peer then label = label.." "..(name or peer) end
    pending = {box=box, kind=kind, peer=peer, name=name, label=label, test=testNext, expire=GetTime()+WINDOW}
    card:SetAlpha(1)
    preview("按 V 粘贴并预览  ·  "..label, false)
    card:SetScript("OnUpdate", expire)
    receiver:Show()
    receiver:SetFocus()
    if not receiver:HasFocus() then dismiss("无法接收粘贴") end
end
function Paste.release()
    if pending and not pending.bridge and not pending.text then dismiss("已松开右 Ctrl") end
end
function Paste.clear() if pending then dismiss() end end
card:RegisterForClicks("LeftButtonUp","RightButtonUp")
card:SetScript("OnClick", function(_, button)
    local s = pending
    if not s or not s.text or s.test or button ~= "LeftButton" or GetTime() >= s.expire then
        return dismiss("已取消")
    end
    dismiss()
    if db.off or locked() or CHAT_FOCUS_OVERRIDE or GetCurrentKeyBoardFocus()
        or not valid(s) or not canPost(s.kind) then
        return note("频道、焦点或聊天权限已变，未发送。")
    end
    local ok, result = pcall(C_ChatInfo.SendChatMessage, s.text, s.kind, s.box.languageID, s.peer)
    if not ok or result == false or (type(result) == "number" and result ~= 0) then
        return note("游戏拒绝发送，未重试。")
    end
    lastTrigger = "已提交本次文字"
end)
end

local function usePaste()
    return db.mode == "bridge" or db.mode == "paste" or (db.mode == "combat" and InCombatLockdown())
end

local function allowed(kind, peer)
    if locked() then return false end
    if kind == "PARTY" then return IsInGroup(LE_PARTY_CATEGORY_HOME) end
    if kind == "RAID" then return IsInRaid(LE_PARTY_CATEGORY_HOME) end
    if kind == "INSTANCE_CHAT" then return IsInGroup(LE_PARTY_CATEGORY_INSTANCE) end
    if kind == "GUILD" or kind == "OFFICER" then return IsInGuild() end
    if kind == "WHISPER" then return type(peer) == "string" and peer ~= "" end
    if kind == "SAY" or kind == "YELL" then
        local inside, where = IsInInstance()
        return inside and (where == "party" or where == "raid")
    end
    return false
end

local function review(reason)
    stop()
    note(reason.."，请核对后按回车，Esc 取消。")
end

local function update()
    local s = current
    local box, now = s.box, GetTime()
    if not focused(box) then return stop() end
    local kind = box:GetChatType()
    if secret(kind) or kind ~= s.kind then return review("频道已变化") end
    if kind == "WHISPER" then
        local peer = box:GetTellTarget()
        if secret(peer) or peer ~= s.peer then return review("密语对象已变化") end
    end
    if not s.manual and not allowed(kind, s.peer) then s.manual = true end
    if not s.up and not IsAltKeyDown() then s.up = now end
    if now - s.start > MAX_HOLD then return review("已停止等待语音") end

    local text = box:GetText()
    if secret(text) then return review("当前文字受保护") end
    if box:IsInIMECompositionMode() then
        s.changed = now
        return hint(s.label.."  ·  等待输入法确认", true)
    end
    if text ~= s.text then
        -- A second edit after a separate, settled commit may be a correction.
        if s.up and s.text ~= "" and now - math.max(s.up, s.changed) > 0.25 then
            return review("检测到手动修改或分段输入")
        end
        if text:match("^%s*/") or text:find("[|%c]") then
            stop()
            return note("检测到命令或特殊字符，未发送。请按 Esc 取消。")
        end
        if text == "" or #text >= 255 then
            return review("内容已编辑或过长")
        end
        s.text, s.changed = text, now
    end
    if not s.up then return end
    if s.up - s.start < (s.side and 0.32 or 0.16) then
        stop()
        if text == "" then box:ClearChat() end
        return
    end
    if not text:find("%S") or text:match("^[wasdWASD ]+$") then
        if now - s.up > EMPTY_TIMEOUT then
            stop()
            lastTrigger = "已开框，未收到转写文字"
            if s.test then note("试说未收到文字，请检查微信输入法是否已上屏。") end
            if text == "" then box:ClearChat() else note("没有识别到有效语音，未自动发送。") end
        else
            hint(s.label.."  ·  等待文字  ·  Esc 取消", s.manual)
        end
        return
    end
    if now - math.max(s.up, s.changed) < SETTLE then
        return hint(s.label..(s.manual and "  ·  仅预览" or "  ·  即将发送").."  ·  Esc 取消", s.manual)
    end
    if s.side and not text:find("[\128-\255]") then s.manual = true end
    if s.test then
        stop()
        lastTrigger = "试说完成，已收到文字"
        return note("试说成功，未自动发送。请按 Esc 清空。")
    end
    if s.manual then return review("此频道、内容或场景需要手动发送") end
    -- One submission only. Do not call SendMessage/ParseText on transcribed text.
    stop()
    local ok, result = pcall(C_ChatInfo.SendChatMessage, text, kind, box.languageID, s.peer)
    if not ok or result == false or (type(result) == "number" and result ~= 0) then
        return note("游戏未接受发送，请核对输入框。")
    end
    if focused(box) and box:GetText() == text then box:ClearChat() end
end

local function tick()
    local ok = pcall(update)
    if not ok then
        stop()
        note("当前无法处理语音，已停止。请检查聊天框。")
    end
end

local function start(trigger, side)
    if current or not db or db.off or usePaste() then return end
    lastTrigger = trigger.." 已触发"
    if CHAT_FOCUS_OVERRIDE or GetCurrentKeyBoardFocus() then
        lastTrigger = trigger.." 触发时已有输入框占用焦点"
        return
    end
    local box = ChatFrameUtil.ChooseBoxForSend()
    if mac and not box then box = (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox) or ChatFrame1EditBox end
    if not box or box:IsForbidden() or box.isGM or box.disableActivate then
        lastTrigger = "游戏未提供可用的原生聊天框"
        return
    end
    local old = box:GetText()
    if secret(old) or old ~= "" or box.setText == 1 or box:IsInIMECompositionMode() then
        return note("已有草稿，未启动语音快聊。")
    end
    ChatFrameUtil.OpenChat(nil)
    if not focused(box) or box:GetText() ~= "" then
        lastTrigger = "原生聊天框未获得焦点或有草稿"
        return note(lastTrigger)
    end
    lastTrigger = trigger.." 已打开输入框"
    local kind = box:GetChatType()
    if secret(kind) then return review("当前频道受保护") end
    local peer
    if kind == "WHISPER" then peer = box:GetTellTarget() end
    if secret(peer) then return review("密语对象受保护") end
    local now = GetTime()
    local manual = testNext or not allowed(kind, peer)
    local label = (testNext and "试说 · " or "")..(labels[kind] or "聊天")
    current = {box=box, kind=kind, peer=peer, start=now, changed=now,
        text="", manual=manual, label=label, test=testNext, side=side}
    testNext = nil
    hint(label..(manual and "  ·  回车确认" or "  ·  松开后自动发送").."  ·  Esc 取消", manual)
    driver:SetScript("OnUpdate", tick)
end

function WeTypeChat_Key(state, trigger, side)
    if mac then
        if state == "up" then return end
        macInput = trigger or "已收到游戏快捷键"
        if not pcall(Paste.macBegin, false) then
            Paste.clear()
            report("无法打开微信语音接收框。")
        end
        return
    end
    if state == "up" then
        if current and not current.up then current.up = GetTime() end
    elseif not pcall(start, trigger or "Alt+S", side) then
        stop()
        lastTrigger = "打开原生聊天框失败"
        note("无法打开原生聊天框，请先关闭其他输入窗口。")
    end
end

-- Do not hook Blizzard's chat scripts or change saved keybindings.
local altBegin, altEnd, signalBegin, signalEnd
local function resetSignal()
    altBegin, altEnd, signalBegin, signalEnd = nil, nil, nil, nil
end
local function completeSignal(now)
    if not altEnd or not signalEnd or now-altEnd > 0.42 or now-signalEnd > 0.09 then return end
    if IsAltKeyDown() or IsControlKeyDown() then return end
    resetSignal()
    if not pcall(Paste.bridge) then
        Paste.clear()
        report("接收语音时出错，本次已取消。")
    end
end
local function altState(held, now)
    if held then
        if not altBegin then
            resetSignal()
            altBegin = now
        end
    elseif altBegin then
        local duration = now-altBegin
        altBegin = nil
        if duration >= 0.25 and duration <= 101 then
            altEnd = now
            completeSignal(now)
        else resetSignal() end
    end
end
local function signal(key,down)
    local now = GetTime()
    if key == "LALT" or key == "RALT" then
        altState(down == 1, now)
    elseif key == "RCTRL" then
        if altBegin and not IsAltKeyDown() then altState(false, now) end
        if not altBegin and (not altEnd or now-altEnd > 0.42) then return end
        if down == 1 then
            signalBegin, signalEnd = now, nil
        elseif down == 0 and signalBegin and now-signalBegin < 0.13 then
            signalBegin, signalEnd = nil, now
            completeSignal(now)
        else
            signalBegin, signalEnd = nil, nil
        end
    end
end
-- WeType can consume an Alt edge. Sample only the modifier, never focus
-- an editor on Alt alone. A short right-Ctrl pair is still mandatory.
local sample = CreateFrame("Frame")
local elapsed = 0
sample:SetScript("OnUpdate", function(_, dt)
    if mac or not db or db.off or db.mode ~= "bridge" then return end
    elapsed = elapsed + dt
    if elapsed < 0.04 and not signalEnd then return end
    elapsed = 0
    local now = GetTime()
    if signalEnd and now-signalEnd > 0.09 then signalEnd = nil end
    altState(IsAltKeyDown(), now)
    if signalEnd then completeSignal(now) end
end)
-- Some layouts resolve META-S to the unmodified movement key. Only the
-- combination is overridden, and never a different explicitly bound action.
local function available(action)
    return not action or action == "" or action == ACTION
        or (action == "MOVEBACKWARD" and GetBindingAction("S", true) == action)
end
local function bindingStatus()
    if db.off then return "已停用" end
    if pendingBinding then return "脱战后更新" end
    local action = GetBindingAction(KEY, true)
    if action == ACTION then return "已绑定" end
    if not available(action) then return "按键被占用，使用 /wxv talk" end
    return "使用备用按键检测"
end

-- WeType can take the S globally before WoW sees it. Give the IME a
-- focused target while the player holds left Command. This path NEVER
-- auto-sends. Short taps and other key chords must not open a new editor.
local commandDown, primeAt, rightMeta = false, nil, false
local function commandEdge(down)
    if down == commandDown then return end
    commandDown, primeAt = down, nil
    if not down then return Paste.commandUp() end
    if not db or db.off or db.macRight or db.chordOnly or GetCurrentKeyBoardFocus() then return end
    macInput = "已检测到左 Command"
    if not IsAltKeyDown() and not IsControlKeyDown() and not IsShiftKeyDown()
        and available(GetBindingAction(KEY, true)) then
        primeAt = GetTime() + 0.16
    end
end
if mac then
    driver:EnableKeyboard(true)
    driver:SetPropagateKeyboardInput(true)
    driver:SetScript("OnKeyDown", function(_, key)
        if not db or db.off then return end
        if key == "LMETA" then return commandEdge(true) end
        if key == "META" or key == "RMETA" then return end
        primeAt = nil
        if key ~= "S" then return end
        if not commandDown and not (IsMetaKeyDown and IsMetaKeyDown()) then return end
        if IsAltKeyDown() or IsControlKeyDown() or IsShiftKeyDown()
            or GetCurrentKeyBoardFocus() or not available(GetBindingAction(KEY, true)) then return end
        C_Timer.After(0, function()
            if not GetCurrentKeyBoardFocus() then WeTypeChat_Key("down", "已检测到 Command+S") end
        end)
    end)
    -- Modifier state is also sampled when no LMETA event was dispatched.
    sample:SetScript("OnUpdate", function()
        if not db or db.off then return end
        if IsLeftMetaKeyDown then
            commandEdge(IsLeftMetaKeyDown() == true)
        elseif IsMetaKeyDown then
            commandEdge(not rightMeta and IsMetaKeyDown() == true)
        end
        if not primeAt or GetTime() < primeAt then return end
        primeAt = nil
        if db.chordOnly or db.macRight or GetCurrentKeyBoardFocus() or IsControlKeyDown()
            or IsShiftKeyDown() or IsAltKeyDown() or not available(GetBindingAction(KEY, true)) then return end
        if not pcall(Paste.macBegin, false, true) then
            Paste.clear()
            report("左 Command 已触发，打开接收框失败。")
        end
    end)
end

local function bind()
    if InCombatLockdown() then pendingBinding = true return end
    pendingBinding = nil
    ClearOverrideBindings(driver)
    if db.off or (not mac and (db.mode == "paste" or db.mode == "bridge")) then return end
    local old = GetBindingAction(KEY, true)
    if mac then
        if not available(old) then return note("Command+S 已占用。用 /wxv talk 打开接收框，或在按键设置中另行绑定。") end
        if old ~= ACTION then pcall(SetOverrideBinding, driver, false, KEY, ACTION) end
    elseif old == "" or old == "MOVEBACKWARD" or old == "OPENCHAT" then
        SetOverrideBinding(driver, false, KEY, ACTION)
    elseif old ~= ACTION then
        note("Alt+S 已被占用，未覆盖。可输入 /wxv double 启用备用手势。")
    end
end

local function lost(_, box)
    if current and current.box == box then stop() end
end
driver:RegisterEvent("PLAYER_LOGIN")
if mac then driver:RegisterEvent("PLAYER_ENTERING_WORLD") end
driver:RegisterEvent("PLAYER_REGEN_ENABLED")
driver:RegisterEvent("PLAYER_REGEN_DISABLED")
driver:RegisterEvent("PLAYER_LEAVING_WORLD")
driver:RegisterEvent("MODIFIER_STATE_CHANGED")
driver:SetScript("OnEvent", function(_, event, key, down)
    if event == "PLAYER_LOGIN" then
        WeTypeChatDB = WeTypeChatDB or {}
        db = WeTypeChatDB
        if not mac and not db.companionV3 then db.mode,db.companionV3 = "bridge",true end
        EventRegistry:RegisterCallback("ChatFrame.OnEditBoxFocusLost", lost, driver)
        EventRegistry:RegisterCallback("ChatFrame.OnEditBoxHide", lost, driver)
        EventRegistry:RegisterCallback("ChatFrame.OnEditBoxPreSendText", lost, driver)
        bind()
        if not mac and db.mode == "bridge" and not db.off then note("桌面语音 v3.5 已加载 · 按住 Alt+S 说话") end
    elseif event == "PLAYER_ENTERING_WORLD" and mac and db then
        -- Check again after other layouts have installed their key bindings.
        C_Timer.After(0.5, function()
            if db.off then return end
            if GetBindingAction(KEY, true) ~= ACTION then bind() end
            if not driver.announced then
                driver.announced = true
                note("Mac v"..version.." · Command+S "..bindingStatus().." · /wxv test 试说")
            end
        end)
    elseif event == "PLAYER_REGEN_ENABLED" and pendingBinding then
        bind()
    elseif event == "PLAYER_REGEN_DISABLED" and db and db.mode == "combat" then
        if current then
            local box = current.box
            stop()
            if focused(box) and box:GetText() == "" and not box:IsInIMECompositionMode() then
                box:ClearChat()
            end
        end
    elseif event == "PLAYER_LEAVING_WORLD" then
        commandDown, primeAt, rightMeta = nil, nil, nil
        resetSignal()
        Paste.clear()
        lastAlt = nil
        stop()
    elseif event == "MODIFIER_STATE_CHANGED" and mac then
        if key == "LMETA" then commandEdge(down == 1)
        elseif key == "RMETA" then rightMeta = down == 1
        elseif down == 1 then primeAt = nil end
        if db and not db.off and db.macRight and key == "RALT" then
            if down == 0 then Paste.macUp()
            elseif down == 1 and not IsControlKeyDown() and not IsShiftKeyDown()
                and not pcall(Paste.macBegin, true) then Paste.clear() end
        end
    elseif event == "MODIFIER_STATE_CHANGED" and db and not db.off and db.mode == "bridge" then
        signal(key,down)
    elseif event == "MODIFIER_STATE_CHANGED" and db and not db.off and db.mode ~= "bridge" and key == "RCTRL" then
        if down == 0 then Paste.release()
        elseif usePaste() and not pcall(Paste.begin) then Paste.clear() end
    elseif event == "MODIFIER_STATE_CHANGED" and db and not db.off and not usePaste()
        and (key == "LALT" or key == "RALT") then
        if down == 0 then
            if current and current.side == key and not current.up then current.up = GetTime() end
            return
        end
        if down ~= 1 or current or IsControlKeyDown() or IsShiftKeyDown() then return end
        if db.side == key then
            WeTypeChat_Key("down", key == "RALT" and "右 Alt" or "左 Alt", key)
            return
        end
        if not db.double then return end
        local now = GetTime()
        if lastAlt and now - lastAlt < 0.38 then
            lastAlt = nil
            WeTypeChat_Key("down", "双击 Alt")
        else
            lastAlt = now
        end
    end
end)

SLASH_WETYPECHAT1 = "/wxv"
SlashCmdList.WETYPECHAT = function(arg)
    local cmd = arg:lower():match("^%s*(%S*)")
    if mac then
        if cmd == "on" or cmd == "off" or cmd == "right" or cmd == "mac" or cmd == "chord" then
            Paste.clear()
            primeAt = nil
            db.off = cmd == "off"
            if cmd ~= "on" and cmd ~= "off" then
                db.macRight, db.chordOnly = cmd == "right", cmd == "chord"
            end
            bind()
        elseif (cmd == "talk" or cmd == "test") and not db.off then
            if cmd == "test" then
                testNext = true
                if db.macRight then return note("下次右 Option 只试说，不发送。") end
                note("本次只试说。看到接收框后按住左 Command+S，说完松开，回车查看结果。")
            end
            -- The slash command has to release its editor before WeType starts.
            return C_Timer.After(0, function() WeTypeChat_Key("down", "通过 /wxv "..cmd.." 开框") end)
        end
        note("Mac v"..version.." · Command+S "..bindingStatus().." · "..macInput)
        note("接收状态 · "..lastTrigger)
        if db.macRight then note("右 Option 松键发送 · /wxv mac 恢复左 Command")
        elseif db.chordOnly then note("仅组合键开框 · /wxv mac 恢复左 Command 提前开框")
        else note("先按住左 Command，看到接收框再按住 S 说话。松开后回车确认，Esc 取消。") end
        note("/wxv test 试说 · /wxv talk 开框 · /wxv chord 关闭提前开框 · /wxv off 关闭 · /wxv on 开启")
        return
    end
    if cmd == "bridge" or cmd == "paste" or cmd == "classic" or cmd == "combat" then
        resetSignal()
        Paste.clear()
        stop()
        db.mode, db.off = cmd, false
        lastAlt, testNext = nil, nil
        bind()
        if cmd == "bridge" then note("已连接桌面模式，请按住 Alt+S 说话。")
        elseif cmd == "classic" then note("已恢复开框听写。")
        elseif cmd == "combat" then note("已切换为战斗中粘贴预览，脱战后开框听写。")
        else note("已启用粘贴预览。语音文字复制后按右 Ctrl+V，核对后点击发送。") end
    elseif cmd == "off" or cmd == "on" then
        resetSignal()
        Paste.clear()
        db.off = cmd == "off"
        stop()
        lastAlt, testNext = nil, nil
        bind()
        note((db.off and "已关闭" or "已开启")..(pendingBinding and "，脱战后更新按键。" or "。"))
    elseif cmd == "test" and not db.off then
        testNext = true
        if db.mode == "bridge" then return note("下一条微信语音只预览，不发送。") end
        if usePaste() then return note("下一次仅预览，不发送。复制语音文字后按右 Ctrl+V。") end
        local how = db.side == "RALT" and "先按住右 Alt，看到聊天框再按住 S"
            or db.side == "LALT" and "先按住左 Alt，看到聊天框再按住 S"
            or db.double and "先轻点 Alt，紧接着按住 Alt+S" or "按住 Alt+S"
        note("下一次只预览。"..how.." 说话，松开两键后按 Esc 清空。")
    elseif db.mode == "bridge" then
        note("v3.5 · 桌面语音"..(db.off and "已关闭" or "已启用").." · "..lastTrigger)
        note("/wxv off 关闭  ·  /wxv on 开启  ·  /wxv paste 恢复手动粘贴")
    elseif (cmd == "left" or cmd == "right" or cmd == "normal" or cmd == "double") and db.mode == "paste" then
        note("这些按键仅用于开框听写。如需恢复，先输入 /wxv classic。")
    elseif cmd == "left" or cmd == "right" or cmd == "normal" then
        lastAlt, db.double = nil, false
        db.side = ({left="LALT", right="RALT"})[cmd]
        if db.side then
            note("已将"..(cmd == "left" and "左" or "右").." Alt 专用于开框。按住它看到输入框再按 S，松开两键结束。/wxv normal 恢复。")
        else
            note("已恢复只用 Alt+S 开框。")
        end
    elseif cmd == "double" then
        db.side = nil
        db.double, lastAlt = not db.double, nil
        note(db.double and "备用手势已开启。先轻点 Alt，紧接着按住 Alt+S 说话。" or "备用手势已关闭。")
    else
        note("v3.0  ·  "..(db.off and "已停用" or db.mode == "paste" and "粘贴预览" or db.mode == "combat" and "战斗中粘贴预览" or "开框听写"))
        note("/wxv paste 粘贴预览  ·  /wxv combat 战斗中切换  ·  /wxv classic 恢复开框听写")
        if usePaste() then
            note("复制后按右 Ctrl+V，核对后点击发送。/wxv test 试用一次  ·  /wxv off 关闭  ·  /wxv on 开启")
            return
        end
        note((db.off and "已停用" or "已开启").."  ·  Alt+S "..(GetBindingAction(KEY,true) == ACTION and "已绑定" or "未绑定")
            .."  ·  备用手势"..(db.double and "开" or "关"))
        note("提前开框 "..(db.side == "RALT" and "右 Alt" or db.side == "LALT" and "左 Alt" or "关").."  ·  "..lastTrigger)
        note("/wxv test 试说一次  ·  /wxv right 或 left 提前开框  ·  /wxv normal 恢复")
        note("/wxv double 切换备用手势  ·  /wxv off 关闭  ·  /wxv on 开启")
    end
end


