local _,M=...
-- Only Blizzard voice services. Never unmute, join or transmit on opening this panel.
local u=M.ui
local function api() return C_VoiceChat or {} end
local function query(name,...)
    return M.read(api()[name],...)
end
M.voiceQuery=query
function M.voiceAction(name,...)
    local fn=api()[name]
    if type(fn)~="function" or M.read(InCombatLockdown) then return false end
    local ok,r=pcall(fn,...)
    return ok and M.clean(r)~=false
end

local function current()
    local id=query("GetActiveChannelID")
    if id==nil then return end
    local ch=query("GetChannel",id)
    local name=type(ch)=="table" and M.clean(ch.name)
    if type(name)~="string" or name=="" then name="游戏语音频道" end
    return id,name
end
M.activeVoice=current

local function reason()
    if type(api().GetActiveChannelID)~="function" then return "客户端未提供语音频道接口" end
    if query("IsParentalDisabled") then return "游戏语音受家长控制限制" end
    if query("CanPlayerUseVoiceChat")==false then return "游戏当前未允许使用语音" end
    if query("IsEnabled")==false then return "游戏语音未开启" end
    if query("IsLoggedIn")==false or query("IsVoiceChatConnected")==false then return "游戏语音尚未连接" end
    return "尚未加入游戏语音频道"
end

local function openChannels()
    if M.read(InCombatLockdown) then u.dialog.heading:SetText("请在战斗后打开频道") return end
    if type(ToggleChannelFrame)~="function" or not pcall(ToggleChannelFrame) then
        u.dialog.heading:SetText("请用游戏菜单打开聊天频道")
        return
    end
    M.closePopup()
end

local function pressedKey()
    local mode=query("GetCommunicationMode")
    local enum=Enum and Enum.CommunicationMode
    if mode==(enum and enum.PushToTalk or 0) then
        local keys=query("GetPushToTalkBinding")
        if type(keys)=="table" and type(M.clean(keys[1]))=="string" and keys[1]~="" then
            return "按键说话  ·  "..keys[1]
        end
        return "使用游戏设置中的按键说话键"
    end
    if mode==(enum and enum.OpenMic or 1) then return "自由麦  ·  开麦即向频道说话" end
    return "使用游戏内的语音设置"
end

M.voiceModeHint=pressedKey

local function mute(id,was)
    if id~=current() or query("IsMuted")~=was then M.refreshVoice() return end
    local ok
    if api().SetMuted then ok=M.voiceAction("SetMuted",not was)
    else ok=M.voiceAction("ToggleMuted") end
    if not ok then u.dialog.heading:SetText("请使用游戏原生麦克风开关") return end
    M.refreshVoice()
    C_Timer.After(0.35,M.refreshVoice)
end

function M.paintVoicePanel(row)
    local id,name=current()
    local muted=query("IsMuted")
    local v=M.VoiceAdapter
    local allowed,why=v:Available(id)
    local active=v.pending~=nil
    local function transcribe()
        if active then v:Cancel("已取消本次转写")
        elseif allowed then v:Start(id)
        else u.dialog.heading:SetText(why) end
        M.refreshVoice()
    end
    local game=M.db.voiceHold=="game"
    if not M.Desktop then
        local ready=v:Supported()
        u.dialog.heading:SetText("游戏语音与转写")
        row(1,game and "关闭游戏转写自动填入" or not ready and "当前角色暂不可用" or "启用游戏转写自动填入", (ready or game) and function()
            if game then M.db.voiceHold=nil M.refreshVoice()
            elseif allowed then M.popup("confirmVoice",id)
            else u.dialog.heading:SetText(why) end
        end or nil,ready and allowed)
        row(2,allowed and "只填入本人的转写，核对后自行发送" or why)
        row(3,ready and (id and "频道成员可能听见你的语音" or "加入语音频道后再开启自动填入") or reason())
        row(4,"Windows 听写  ·  打开术语校对框",M.Typing.open,true)
        row(5,"魔兽术语纠错  ·  "..(M.db.noVoiceTerms and "关" or "开"),function()
            M.db.noVoiceTerms=not M.db.noVoiceTerms
            M.refreshVoice()
        end,not M.db.noVoiceTerms)
        row(6,"打开游戏频道面板",openChannels)
        row(7,"语音设置向导",function() M.closePopup() M.VoiceSetup:open() end)
        return
    end
    row(1,game and "按住  ·  游戏转写自动填入" or M.db.voiceHold=="system" and (M.db.beforeSystem and "恢复之前的游戏转写" or M.Desktop.localTitle)
        or allowed and "切到游戏转写  ·  频道可听见" or M.Desktop.helpTitle,function()
        if M.db.voiceHold=="system" then M.Typing.restore()
        elseif game then
            M.db.voiceHold=nil
            M.refreshVoice()
        elseif not allowed then M.popup("voiceHelp")
        else M.popup("confirmVoice",id) end
    end,true)
    if game then
        row(2,"游戏转写魔兽词库  ·  "..(M.db.noVoiceTerms and "关" or "开"),function()
            M.db.noVoiceTerms=not M.db.noVoiceTerms
            M.refreshVoice()
        end,not M.db.noVoiceTerms)
    else
        row(2,M.Desktop.systemTitle,function() M.popup("typing") end,true)
    end
    if id and type(muted)=="boolean" and (api().SetMuted or api().ToggleMuted) then
        row(3,muted and "向当前语音频道开麦" or "关闭我的麦克风",function() mute(id,muted) end,true)
        if game then row(4,pressedKey()) end
    else
        row(3,"打开游戏频道  ·  选择语音频道",openChannels,true)
        if game then row(4,id and pressedKey() or "加入后使用游戏的按键说话或自由麦") end
    end
    local keys=u.dialog.rows[4][1]
    keys:SetScript("OnMouseDown",nil)
    if not game then M.Desktop.keyRow(row,keys) end
    row(5,active and "取消等待转写" or allowed and "游戏语音  ·  将下一句填入草稿" or "游戏原生转写暂不可用  ·  查看原因",transcribe,active or allowed)
    row(6,id and ("频道成员可听见  ·  "..name) or reason(),id and openChannels or nil)
    row(7,"查看本机语音支持情况",M.voiceInfo)
end

local function flag(v)
    if v==nil then return "未知" end
    return v and "是" or "否"
end
function M.voiceInfo()
    local id,name=current()
    local v=M.VoiceAdapter
    local cv=M.read(C_CVar and C_CVar.GetCVar or GetCVar,"EnableVoiceChat")
    local setting=cv=="1" and "开" or cv=="0" and "关" or "未知"
    local lines={
        "语音接口 "..flag(type(api().GetActiveChannelID)=="function").."  ·  频道面板 "..flag(type(ToggleChannelFrame)=="function"),
        "已启用 "..flag(query("IsEnabled")).."  ·  允许使用 "..flag(query("CanPlayerUseVoiceChat")),
        "已连接 "..flag(query("IsVoiceChatConnected")).."  ·  已登录 "..flag(query("IsLoggedIn")),
        id and "当前语音  ·  "..name or "当前未加入语音频道",
        "转写许可 "..flag(query("IsTranscriptionAllowed")).."  ·  转写事件 "..flag(v.event),
        "转写接口 "..flag(type(api().ActivateChannelTranscription)=="function").."  ·  身份接口 "..flag(v:CanIdentify()),
        "语音设置 "..setting.."  ·  家长限制 "..flag(query("IsParentalDisabled")),
    }
    M.popup("diag",lines)
    u.dialog.heading:SetText("游戏语音  ·  本机检查")
end

function M.refreshVoice()
    if M.VoiceSetup then M.VoiceSetup:refresh() end
    if not u.micLabel then return end
    local id=current()
    local muted=id and query("IsMuted")
    local ready,why=M.VoiceAdapter:Available(id)
    local game=M.db.voiceHold=="game"
    local review=M.canReviewSpeech()
    if not review then
        M.dismissSpeech()
        local job=M.VoiceAdapter.pending
        if job and job.hold and job.hold.review then
            M.VoiceAdapter:Cancel("语音状态已变，未填入")
            return -- Cancelling a hold refreshes the toolbar.
        end
    end
    local visible=M.Desktop~=nil or M.VoiceSetup:toolbar()
    if not visible and M.VoiceAdapter.pending and M.VoiceAdapter.pending.hold then
        M.VoiceAdapter:Cancel("语音状态已变，未填入")
        return
    end
    u.micLabel:SetText(M.VoiceAdapter.pending and "等待转写" or (game or not M.Desktop) and "游戏转写" or M.db.voiceHold=="system" and "系统听写" or "语音转文字")
    local c=game and (ready and M.W.mint or M.W.muted) or M.W.white
    local tip=M.Desktop and M.Desktop.tip() or "按住接收本人的游戏转写，松开预览。\n语音频道成员可能听见，点「填入草稿」不会发送。"
    if game then tip=ready and "游戏转写  ·  按住收取本人发言\n频道成员可能听见" or why end
    if not M.Desktop and visible then
        tip="点击接收本人一句话，再点取消。也可长按说话。\n频道成员可能听见。"..(game and "自动填入草稿，不发送。" or "核对后点「填入草稿」。")
    end
    if u.voiceShown~=visible then
        u.voiceShown=visible
        M.layoutComposerTools(u.compose:GetWidth())
        if M.Overlay.reply and M.Overlay.reply.mic then M.layoutReplyTools(M.Overlay.reply) end
    end
    if id and type(muted)=="boolean" then
        tip=tip..(muted and "\n游戏语音已静音" or "\n游戏语音已开麦，频道可听见")
    end
    if M.Overlay.reply and M.Overlay.reply.mic then M.Overlay.reply.mic.tip=tip end
    u.mic.tip=tip..(game and M.Desktop and ("\n"..M.Desktop.switchTip) or "  ·  右键设置")
    u.voiceArea.tip=u.mic.tip
    M.W.glyph(u.mic.icon,"mic",c)
    M.W.tint(u.micLabel,c)
    if u.dialog.nativeVoice and u.dialog:IsShown() then M.paintVoicePanel(u.dialog.voiceRow) end
end
function M.voiceClick()
    if M.db.hidden then M.toggle() end
    if u.dialog.nativeVoice and u.dialog:IsShown() then M.closePopup() return end
    M.popup("voice")
end
function M.voiceKey(state)
    if state=="down" then M.voiceClick() end
end

function M.setupVoice()
    local frame=CreateFrame("Frame")
    local function register(event)
        local ok,r=pcall(frame.RegisterEvent,frame,event)
        return ok and r~=false
    end
    local v=M.VoiceAdapter
    v.event=register("VOICE_CHAT_CHANNEL_MEMBER_STT_MESSAGE")
    for _,event in ipairs({"VOICE_CHAT_CHANNEL_ACTIVATED","VOICE_CHAT_CHANNEL_DEACTIVATED",
        "VOICE_CHAT_CHANNEL_MUTE_STATE_CHANGED","VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED",
        "VOICE_CHAT_CONNECTION_SUCCESS","VOICE_CHAT_INPUT_DEVICES_UPDATED","VOICE_CHAT_ACTIVE_INPUT_DEVICE_UPDATED",
        "VOICE_CHAT_MUTED_CHANGED","VOICE_CHAT_LOGIN","VOICE_CHAT_LOGOUT","PLAYER_LOGOUT"}) do
        register(event)
    end
    frame:SetScript("OnEvent",function(_,event,...)
        if event=="VOICE_CHAT_CHANNEL_MEMBER_STT_MESSAGE" then v:Receive(...) return end
        if event=="VOICE_CHAT_CHANNEL_DEACTIVATED" or event=="VOICE_CHAT_LOGOUT" or event=="PLAYER_LOGOUT" then M.dismissSpeech() end
        if v.pending and (event=="PLAYER_LOGOUT" or event=="VOICE_CHAT_CHANNEL_DEACTIVATED"
            or current()~=v.pending.channel) then v:Cancel("频道已变化，停止转写") end
        if event~="PLAYER_LOGOUT" then M.refreshVoice() end
    end)
    M.refreshVoice()
end
