local _,M=...
local u=M.ui

-- Only open a Blizzard editor. Never synthesize Enter, send, or install a chat filter.
local prefix={GUILD="/g ",OFFICER="/o ",PARTY="/p ",RAID="/raid ",SAY="/say ",YELL="/yell ",INSTANCE_CHAT="/i "}
local function activeBox()
    return M.read(ChatEdit_GetActiveWindow or (ChatFrameUtil and ChatFrameUtil.GetActiveWindow))
end
-- Some chat layouts don't expose the editor on the default frame. Ask
-- Blizzard for its send box in that case. Never borrow a forbidden box.
function M.nativeEditor()
    local frame=DEFAULT_CHAT_FRAME or ChatFrame1
    if not frame or M.read(frame.IsForbidden,frame) then return end
    local box=frame.editBox or ChatFrame1EditBox
        or M.read(ChatFrameUtil and ChatFrameUtil.ChooseBoxForSend,frame)
    if box and box.GetText and not M.read(box.IsForbidden,box) then return box,frame end
end
local function matches(box,kind,target)
    if not box or (M.read(box.GetChatType,box) or M.read(box.GetAttribute,box,"chatType"))~=kind then return false end
    if kind=="BN_WHISPER" then
        local token=M.read(box.GetTellTarget,box) or M.read(box.GetAttribute,box,"tellTarget")
        return target and BNet_GetBNetIDAccount and M.BN.fromToken(token)==target
    end
    if kind=="WHISPER" then
        local name=M.read(box.GetTellTarget,box) or M.read(box.GetAttribute,box,"tellTarget")
        return type(name)=="string" and M.key(name)==M.key(target)
    elseif kind=="CHANNEL" then
        local n=M.read(box.GetChannelTarget,box) or M.read(box.GetAttribute,box,"channelTarget")
        return tonumber(n)==target
    end
    return true
end
M.nativeMatches=matches

-- Prepare a command only in an empty editor. The player reviews it and
-- presses Enter in the original Blizzard edit box, or cancels with Esc.
local function prepareCommand(cmd)
    local box,frame=M.nativeEditor()
    local open=ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
    local active=activeBox()
    local activate=ChatFrameUtil and ChatFrameUtil.ActivateChat
    if not box or not (activate or open) then return nil,"请在原生聊天输入 "..cmd end
    local old=M.read(box.GetText,box)
    if (active and active~=box) or (old~="" and old~=cmd) or M.read(box.IsInIMECompositionMode,box) then
        return nil,"请先处理原生输入框中的草稿"
    end
    if old=="" then
        -- Forever schedules even an empty string for its next OnUpdate.
        -- Activate without queuing text that would erase our command.
        local ok
        if activate then ok=pcall(activate,box) else ok=pcall(open,"",frame) end
        if not ok or (activeBox() and activeBox()~=box)
            or not box:IsVisible() or M.read(box.GetText,box)~="" or not pcall(box.SetText,box,cmd) then
            return nil,"请在原生聊天输入 "..cmd
        end
    end
    if not box:IsVisible() or M.read(box.GetText,box)~=cmd then
        return nil,"请核对原生输入框中的命令"
    end
    return box,nil,old==""
end

function M.nativeGuildInvite(name)
    if M.read(InCombatLockdown) then return nil,"请在脱战后邀请加入公会" end
    if not M.Groups.validPlayer(name) or name:find("@",1,true) then return nil,"请核对角色名" end
    local limit=Constants and Constants.ChatFrameConstants and Constants.ChatFrameConstants.MaxCharacterNameBytes
    if type(limit)=="number" and #name>limit then return nil,"角色名超出游戏长度限制" end
    local cmd="/ginvite "..name
    local box,reason,created=prepareCommand(cmd)
    if not box then return nil,reason end
    local function failed(why)
        -- Undo only our own unchanged prefill. Keep pre-existing commands,
        -- input-method composition and anything typed during focus changes.
        if created and M.read(box.GetText,box)==cmd and not M.read(box.IsInIMECompositionMode,box) then
            pcall(box.SetText,box,"")
        end
        local live,strip=M.Dock.live,M.Dock.fallback
        if live and strip and live.box==box and live.slot==strip.slot then
            strip.help:SetText("请核对输入    ·    Esc 取消")
            if M.read(box.GetText,box)=="" and not M.read(box.HasFocus,box) then M.Dock:release() end
        end
        return nil,why
    end
    local s=M.Dock.live
    if not s or s.box~=box or s.slot~=u.slot or not s.slot:IsVisible() then
        if not M.Dock:strip(box,nil,"公会邀请") then return failed("无法显示邀请，请检查原生输入框") end
    end
    if not pcall(box.SetFocus,box) or not box:IsVisible() or M.read(box.HasFocus,box)~=true then
        return failed("邀请未确认，请检查输入焦点")
    end
    local active=activeBox()
    if (active and active~=box) or M.read(box.GetText,box)~=cmd or M.read(box.IsInIMECompositionMode,box) then
        return failed("输入已变化，请重新核对邀请")
    end
    if box.SetCursorPosition then pcall(box.SetCursorPosition,box,#cmd) end
    u.status:SetText("按回车确认公会邀请，Esc 取消")
    return true
end

function M.nativeJoinWorld(t)
    if not t or t~=M.current() or t.kind~="CHANNEL" or t.name~=M.ChannelBar.world
        or M.joined[t.id] or not M.db.native or not u.root:IsVisible() then return end
    local box,reason=prepareCommand("/join "..M.ChannelBar.world)
    if not box then u.status:SetText(reason) return end
    M.Dock:attach(box,u.slot,t)
    M.worldInput(t)
    pcall(box.SetFocus,box)
    u.status:SetText("按回车确认加入，Esc 取消")
end

local function configure(frame,box,kind,target,t)
    local original=box
    local open=ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
    local tell=ChatFrame_SendTell or (ChatFrameUtil and ChatFrameUtil.SendTell)
    local cmd=kind=="CHANNEL" and ("/"..target.." ") or prefix[kind]
    local ok
    -- Use the native setters on Forever to avoid an asynchronous slash prefix
    -- replacing a paste, quick reply or just-transferred draft on the next frame.
    if cmd and ChatFrameUtil and ChatFrameUtil.ActivateChat and box.SetChatType and box.UpdateHeader
        and (kind~="CHANNEL" or box.SetChannelTarget) and not M.read(InCombatLockdown) then
        ok=pcall(function()
            ChatFrameUtil.ActivateChat(box)
            if M.read(box.GetText,box)~="" or (activeBox() and activeBox()~=box) then return end
            if kind=="CHANNEL" then box:SetChannelTarget(target) end
            box:SetChatType(kind)
            box:UpdateHeader()
        end)
    elseif kind=="BN_WHISPER" then ok=M.BN.compose(t,target)
    elseif kind=="WHISPER" then
        if tell then ok=pcall(tell,target,frame)
        elseif open then ok=pcall(open,"",frame) end
    elseif cmd and open then
        ok=pcall(open,cmd,frame)
    end
    if not ok then return end
    box=activeBox() or frame.editBox or box
    if not box then return end
    local value=M.read(box.GetText,box)
    -- Forever can leave SendTell's literal "/cw <name>" in the old channel
    -- instead of parsing it. Only consume the exact command just generated
    -- in our verified empty editor. A partial name or a draft must survive.
    if kind=="WHISPER" and box==original and type(value)=="string" and value~="" then
        local generated=value:match("^/cw%s+(.+)$")
        if generated and generated:gsub("%s+$","")==target and not M.read(box.IsInIMECompositionMode,box)
            and not M.read(InCombatLockdown) and pcall(box.SetText,box,"") then
            value=M.read(box.GetText,box)
        end
    end
    if kind=="WHISPER" and not matches(box,kind,target) and value==""
        and not M.read(InCombatLockdown)
        and not M.read(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown or InChatMessagingLockdown) then
        -- Do not split Forever's two-part names into a slash target and body.
        -- Bind an empty, unaddressed box only. Never replace another recipient.
        local peer=M.read(box.GetTellTarget,box) or M.read(box.GetAttribute,box,"tellTarget")
        local update=ChatEdit_UpdateHeader or box.UpdateHeader
        local activate=ChatEdit_ActivateChat or (ChatFrameUtil and ChatFrameUtil.ActivateChat)
        if (not peer or peer=="") and update and box.SetAttribute then
            local changed=pcall(function()
                if box.SetTellTarget then box:SetTellTarget(target) else box:SetAttribute("tellTarget",target) end
                box:SetAttribute("chatType","WHISPER")
                update(box)
                if activate then activate(box) end
            end)
            if not changed then return end
        end
    end
    -- Some builds leave a channel shortcut unparsed until the next keystroke.
    -- Only convert our own untouched prefix, never parse text supplied by the user.
    if cmd and (value==cmd or value=="") and (value==cmd or not matches(box,kind,target))
        and (ChatEdit_UpdateHeader or box.UpdateHeader) and box.SetAttribute then
        local changed=pcall(function()
            if value==cmd then box:SetText("") end
            if kind=="CHANNEL" then box:SetAttribute("channelTarget",target) end
            box:SetAttribute("chatType",kind)
            local update=ChatEdit_UpdateHeader or box.UpdateHeader
            update(box)
        end)
        if not changed then return end
    end
    if matches(box,kind,target) and M.read(box.GetText,box)=="" then return box end
end

-- Blizzard chooses the most recent *incoming* tell. Never pass a protected
-- name here or copy a draft meant for someone else into this editor.
function M.nativeRecentTell(expected)
    local box,frame=M.nativeEditor()
    local api=ChatFrameUtil
    local reply=api and api.ReplyTell or ChatFrame_ReplyTell
    local key=M.read(GetBindingKey,"REPLY")
    local fallback="请用游戏回复键"..(type(key)=="string" and " "..key or "").."，核对收件人"
    if not box or not reply then return nil,fallback end
    local chosen=box
    if api and api.ChooseBoxForSend then chosen=M.read(api.ChooseBoxForSend,frame) end
    local active=activeBox()
    if chosen~=box or (active and active~=box) or M.read(box.GetText,box)~="" or M.read(box.IsInIMECompositionMode,box) then
        return nil,"请先关闭原生输入或处理草稿"
    end
    local name,kind=M.read(api and api.GetLastTellTarget or ChatEdit_GetLastTellTarget)
    if kind and kind~=expected then return nil,"游戏回复对象已变化" end
    if active and (not name or kind~=expected) then return nil,"请先关闭原生输入" end
    if not pcall(reply,frame) or not box:IsVisible() or activeBox()~=box then return nil,fallback end
    local actual=M.read(box.GetChatType,box) or M.read(box.GetAttribute,box,"chatType")
    local target=M.read(box.GetTellTarget,box) or M.read(box.GetAttribute,box,"tellTarget")
    if actual~=expected or (name and target and name~=target) or target=="" then
        -- Only dismiss the untouched editor we just opened. Never clear text.
        if not active and M.read(box.GetText,box)=="" and not M.read(box.IsInIMECompositionMode,box) then
            local deactivate=api and api.DeactivateChat or ChatEdit_DeactivateChat or box.Deactivate or box.ClearFocus
            if deactivate then pcall(deactivate,box) end
        end
        return nil,"游戏回复对象已变化"
    end
    return box
end

function M.nativeDraft(t,recipient,text,emptyOnly)
    if not t or M.db.threads[t.id]~=t then return nil,"请重新选择会话" end
    local kind,target=M.target(t)
    if not kind then return nil,target end
    if recipient then
        if kind~="WHISPER" or M.key(target)~=M.key(recipient) then return nil,"私聊对象已变化" end
        target=recipient
    end
    if text and (text:find("[%c]") or text:find("^%s*/") or #text>255) then return nil,"请检查快捷回复内容" end
    local preferred,frame=M.nativeEditor()
    local active=activeBox()
    if not preferred or (active and M.read(active.IsForbidden,active)) then return nil,"未找到游戏输入框" end
    local box=active or preferred
    local old=M.read(box.GetText,box)
    if not old or M.read(box.IsInIMECompositionMode,box) then return nil,"请先完成当前输入" end
    if emptyOnly and (old~="" or M.read(preferred.GetText,preferred)~="" or M.read(preferred.IsInIMECompositionMode,preferred)) then
        return nil,"请先处理原生草稿"
    end
    if old~="" then
        if not matches(box,kind,target) or old:find("^%s*/") or not box:IsVisible() then
            return nil,"请先处理原生输入框中的草稿"
        end
    elseif not (active and matches(active,kind,target) and active:IsVisible()) then
        if active and active~=preferred and (M.read(preferred.GetText,preferred)~="" or M.read(preferred.IsInIMECompositionMode,preferred)) then
            return nil,"请先处理原生输入框中的草稿"
        end
        box=configure(frame,box,kind,target,t)
        if not box then return nil,"未确认原生输入目标，请检查频道" end
    end
    if not box:IsVisible() or not matches(box,kind,target) then return nil,"原生输入目标未就绪" end
    if text and #old+#text>255 then return nil,"草稿超过 255 字节" end
    if not pcall(box.SetFocus,box) then return nil,"无法聚焦原生输入框" end
    if text then
        if not matches(box,kind,target) or M.read(box.GetText,box)~=old or not pcall(box.Insert,box,text) then
            return nil,"未填入，请核对原生输入目标"
        end
    end
    M.nativeSession={box=box,t=t,kind=kind,target=target}
    return box
end

function M.nativeCompose(text)
    local t=M.current()
    local box,err=M.nativeDraft(t,nil,text)
    local docked=box and M.Dock:attach(box,u.slot,t)
    u.status:SetText(err or (docked and "回车发送" or "暂用游戏原位置输入"))
    return box
end

function M.focusInput()
    if M.Live.view then M.Live.focusReply() return end
    local box
    if u.worldDraft:IsVisible() then box=u.worldDraft box:SetFocus()
    elseif M.useNative() then box=M.nativeCompose()
    else box=u.input box:SetFocus() end
    if not M.Desktop and not u.voiceShown then M.Typing.appendPoint(box) end
    return box
end

function M.nativeEcho(t)
    local s=M.Dock.live
    if s and s.t==t and s.sent and s.sent.thread==t then
        if s.sent.status:GetText()=="已提交，等待回执" then s.sent.status:SetText("已发送") end
        s.sent=nil
    end
    if s and s.t==t and not s.box:IsVisible() then M.Dock:release() end
    if M.nativeSession and M.nativeSession.t==t then M.nativeSession=nil end
    local c=M.Overlay.selected
    if c and c.entry.t==t and c.entry.native and c.entry.preview~="dry" then M.Overlay:remove(c) end
end

-- A zone change can reassign the number of an open public channel. Clear focus
-- only for a still-matching MUGE session. Do not send or transfer a stale draft.
function M.checkNativeChannel()
    local s=M.nativeSession
    if not s or s.kind~="CHANNEL" or M.joined[s.t.id]==s.target then return end
    M.nativeSession=nil
    if not s.box:IsVisible() or not matches(s.box,s.kind,s.target) then return end
    M.Dock:release()
    if M.read(s.box.GetText,s.box)~="" then
        M.print("频道编号已变。请复制原生草稿，按 Esc 后重新选择频道。")
    else
        M.print("频道编号已变，请重新选择频道。")
    end
    pcall(s.box.ClearFocus,s.box)
end
