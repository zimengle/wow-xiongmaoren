local _,M=...
-- DD: inspect passively. Only an explicit mic press may request transcription.
if M.Desktop then return end
local W,q,V=M.W,M.voiceQuery,M.VoiceAdapter
local S={}
M.VoiceSetup=S

function S:initialize()
    local d=M.db
    -- Older DD builds made Windows the only visible button after trying it.
    -- Start in preview mode once. Respect new explicit choices on later logins.
    if not d.ddVoiceDefaults then
        if d.voiceHold=="system" then d.voiceHold,d.beforeSystem=nil,nil end
        d.ddVoiceDefaults=true
    end
end

local function combat()
    return S.fighting or M.read(InCombatLockdown) or M.read(UnitAffectingCombat,"player")
end

local function inspect()
    local id,name=M.activeVoice()
    local allowed,muted=q("IsTranscriptionAllowed"),q("IsMuted")
    local state={id=id,name=name,allowed=allowed,preference=M.db.voiceHold}
    local api=C_VoiceChat or {}
    if type(api.GetActiveChannelID)~="function" or type(api.IsTranscribing)~="function"
        or not V.event or not V:CanIdentify() then
        state.kind="missing"
    elseif q("IsParentalDisabled")==true or q("IsParentalMuted")==true then
        state.kind="restricted"
    elseif allowed==false or q("CanPlayerUseVoiceChat")==false then
        state.kind="denied"
    elseif allowed~=true then state.kind="unknown"
    elseif q("IsEnabled")==false then state.kind="disabled"
    elseif not id or q("IsLoggedIn")==false or q("IsVoiceChatConnected")==false then
        state.kind="channel"
    elseif muted==true then state.kind="muted"
    elseif muted~=false then state.kind="unknown"
    else
        local running=q("IsTranscribing")
        if type(running)~="boolean" or not V:Supported() then state.kind="unknown"
        elseif not running and not V:CanRequestTranscription() then state.kind="manual"
        elseif M.db.voiceHold=="game" then state.kind="automatic"
        elseif running then state.kind="ready"
        else state.kind="review" end
    end
    return state
end

-- Each explanation describes what the game reported, never a microphone test.
local pages={
    missing={"此客户端缺少本人转写接口","文字聊天可直接使用，无需设置语音。"},
    restricted={"游戏语音受家长控制限制","插件无法更改这项限制，仍可使用文字聊天。"},
    denied={"游戏未授权语音转写","无需配置插件。游戏开放转写后，话筒会自动更新。"},
    unknown={"暂时无法确认语音状态","等游戏语音连接后，再点「重新检测」。"},
    disabled={"游戏语音未开启","请在游戏设置中检查语音选项，然后重新检测。"},
    channel={"请先加入游戏语音频道","选择你愿意加入的频道。频道成员可能听见你说话。","打开频道面板"},
    muted={"游戏麦克风已静音","请在游戏中确认是否要开麦。频道成员可能听见你。","打开频道面板"},
    manual={"请先在游戏中开启转写","开启后点「游戏转写」说一句，核对后点「填入草稿」。","打开频道面板"},
    ready={"游戏已在转写","点「游戏转写」说一句，再点可取消。仍可长按说话。"},
    review={"可直接点击游戏转写","点击话筒时才请求转写。核对本人发言后点「填入草稿」。"},
    automatic={"已选择自动填入草稿","点击说一句或长按说话。改为点击填入可先核对文字。","改为点击填入"},
}

-- Don't present the OS shortcut as an in-game microphone.
function S:toolbar()
    local s=inspect()
    local system=s.preference=="system"
    local ready=not system and (s.kind=="automatic" or s.kind=="ready" or s.kind=="review")
    local tip=M.Typing.launcherTip
    local b=M.ui.systemEntry
    if b then b.tip=tip.."\n右键打开听写校对框" end
    local p=M.Overlay.reply
    if p and p.systemEntry then p.systemEntry.tip=tip.."\n右键查看听写帮助" end
    return ready
end

function S:entry(reply,key)
    if key=="RightButton" then
        if reply then M.Typing.reply(reply) else M.Typing.open() end
        return
    end
    -- Do not start a native transcription if permission changed mid-click.
    M.refreshVoice()
    if M.ui.voiceShown then
        local status=reply and reply.hint or M.ui.status
        status:SetText("游戏转写已就绪，请点话筒")
        return
    end
    return M.Typing.focusLauncher(reply)
end

-- The Windows path needs no in-game setup. Remember only the editor the
-- player was actually looking at, never a hidden previous chat.
local function returnToChat()
    if combat() then return end
    local t,entry=S.thread,S.replyEntry
    S:close()
    local c=M.Overlay.selected
    if c or entry then
        if c and c.entry==entry then M.Typing.focusLauncher(M.Overlay.reply) end
        return
    end
    if not t then
        if M.db.hidden or M.compact then M.expand() end
        return
    end
    if M.current()==t and M.ui.root:IsVisible() and not M.ui.dialog:IsVisible() then
        M.Typing.focusLauncher()
    end
end

local function windowsGuide(f)
    local g=W.at(W.frame(f),16,61,320,159)
    local box=W.at(W.round(W.frame(g),8,W.list),0,0,320,78)
    for i,step in ipairs({{M.Typing.shortcut,"等系统提示聆听，再说话"},{"Enter","核对文字和频道后发送"}}) do
        local y=9+(i-1)*34
        local key=W.at(W.round(W.frame(box),5,W.dark),10,y,78,26)
        W.at(W.text(key,12,W.mint,"CENTER"),0,0,78,26):SetText(step[1])
        W.at(W.text(box,12,W.white),101,y,212,26):SetText(step[2])
    end
    local note=W.at(W.text(g,11,W.muted),2,82,316,35)
    note:SetWordWrap(true)
    note:SetText("微软联网识别。首次使用如有授权提示，请在 Windows 中确认。")
    g.game=W.at(W.button(g,"游戏语音",function() S:open(true) end),0,123,77,30)
    W.tint(g.game.text,W.muted)
    g.help=W.at(W.round(W.button(g,"没出字？",function()
        g.tips:SetShown(not g.tips:IsShown())
        g.help.text:SetText(g.tips:IsShown() and "收起" or "没出字？")
        f:SetHeight(g.tips:IsShown() and 304 or 230)
    end),6,W.list),82,123,88,30)
    g.back=W.at(W.round(W.button(g,"返回输入框",returnToChat),6,W.green),178,123,142,30)
    g.tips=W.at(W.text(g,11,W.muted),2,160,316,70)
    g.tips:SetWordWrap(true)
    g.tips:SetText("先确认输入框有光标，输入语言为中文。\n在记事本试一下同一快捷键。若也无法听写，请检查网络和 Windows 的麦克风权限、默认输入设备。")
    g.tips:Hide()
    return g
end

local function build()
    local f=W.round(W.frame(UIParent),12,W.dark,.99)
    f:Hide()
    W.frontPanel(f)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetSize(352,314)
    f:SetPoint("RIGHT",UIParent,"RIGHT",-26,0)
    local icon=W.at(W.round(W.frame(f),8,W.active),16,15,36,36)
    W.glyph(W.icon(icon,"mic",23),"mic",W.mint)
    f.heading=W.at(W.text(f,15,W.white),63,13,240,21)
    f.subtitle=W.at(W.text(f,11,W.muted),63,33,268,18)
    f.close=W.at(W.button(f,"关闭",function() S:close() end,"close"),312,13,27,27)
    local box=W.at(W.round(W.frame(f),8,W.list),16,64,320,60)
    W.at(W.text(box,12,W.muted),12,5,92,24):SetText("转写许可")
    W.at(W.text(box,12,W.muted),12,31,92,24):SetText("语音频道")
    f.permission=W.at(W.text(box,12,W.white,"RIGHT"),108,5,200,24)
    f.channel=W.at(W.text(box,12,W.white,"RIGHT"),108,31,200,24)
    f.title=W.at(W.text(f,14,W.white),18,134,316,22)
    f.help=W.at(W.text(f,12,W.muted),18,157,316,34)
    f.help:SetWordWrap(true)
    f.note=W.at(W.text(f,11,W.gold),18,193,316,30)
    f.note:SetWordWrap(true)
    local windows=W.at(W.round(W.button(f,"优先使用 Windows 听写",function()
        if combat() or V.pending then return end
        if M.db.voiceHold=="system" then M.Typing.restore()
        else M.Typing.preferSystem() end
        S:open()
    end),6,W.list),16,230,320,30)
    W.tint(windows.text,W.mint)
    windows.tip=M.Typing.tip
    f.windows=windows
    f.detail=W.at(W.button(f,"详细检查",function()
        if combat() then return end
        S:close()
        if M.db.hidden or M.compact then M.expand() end
        M.voiceInfo()
    end),14,268,78,30)
    W.tint(f.detail.text,W.muted)
    f.retry=W.at(W.round(W.button(f,"重新检测",M.refreshVoice),6,W.list),103,268,92,30)
    f.action=W.at(W.round(W.button(f,"",function() S:act() end),6,W.green),204,268,132,30)
    f.action:SetScript("OnMouseDown",function() S.pressed=S.state end)
    f.game={box,f.title,f.help,f.note,f.windows,f.detail,f.retry,f.action}
    f.guide=windowsGuide(f)
    return f
end

function S:refresh()
    local f=self.frame
    if not f or not f:IsShown() then return end
    local s=inspect()
    self.state=s
    local page=pages[s.kind]
    local ready=s.kind=="ready" or s.kind=="review" or s.kind=="automatic"
    f.windows.text:SetText(s.preference=="system" and "恢复自动选择听写方式" or "优先使用 Windows 听写")
    f.permission:SetText(s.allowed==true and "已允许" or s.allowed==false and "未允许" or "未知")
    W.tint(f.permission,s.allowed==true and W.mint or W.gold)
    f.channel:SetText(s.name or "未加入")
    f.title:SetText(page[1])
    f.help:SetText(page[2])
    f.note:SetText(ready and ("频道成员可能听见你说话。"..M.voiceModeHint())
        or "以后可从「设置 → 语音设置」再次打开。")
    s.picker=(s.kind=="channel" or s.kind=="manual" or s.kind=="muted") and type(ToggleChannelFrame)=="function"
    local action=(ready or s.picker) and page[3]
    f.action.text:SetText(action or "知道了")
    W.color(f.action,W.green)
end

function S:act()
    if combat() or not self.frame or not self.frame:IsShown() then return end
    local last=self.pressed or self.state
    self.pressed=nil
    self:refresh()
    local s=self.state
    if not last or last.kind~=s.kind or last.id~=s.id or last.preference~=s.preference or last.picker~=s.picker then
        self.frame.note:SetText("语音状态已变化，请核对后再选择。")
        return
    end
    if s.kind=="automatic" then
        if V.pending then self.frame.note:SetText("请先结束本次转写。") return end
        M.db.voiceHold="review"
        M.refreshVoice()
        self:close()
    elseif s.picker then
        local ok,result=pcall(ToggleChannelFrame)
        if not ok or result==false then self.frame.note:SetText("请从游戏菜单打开频道面板。") end
    else self:close() end
end

function S:close()
    self.resume,self.thread,self.replyEntry=nil,nil,nil
    if self.frame then self.frame:Hide() end
    self.state,self.pressed=nil,nil
end

function S:open(game)
    if combat() then self.resume=game and "game" or "auto" return end
    self.resume,self.pressed=nil,nil
    self.frame=self.frame or build()
    local f=self.frame
    local simple=not game and not self:toolbar()
    for _,item in ipairs(f.game) do item:SetShown(not simple) end
    f.guide:SetShown(simple)
    f.guide.tips:Hide()
    f.guide.help.text:SetText("没出字？")
    f:SetHeight(simple and 230 or 314)
    f.heading:SetText(simple and "Windows 听写" or "游戏语音与转写")
    f.subtitle:SetText(simple and "选中会话后直接按快捷键，无需配置插件" or "仅填入草稿，手动发送")
    local c,t=M.Overlay.selected,M.current()
    self.replyEntry=c and c.entry
    self.thread=not c and M.ui.root:IsVisible() and t and t.kind~="SYSTEM" and M.mode~="stars" and t or nil
    f.guide.back.text:SetText(c and "返回快速回复" or self.thread and "返回输入框" or "选择会话")
    f:Show()
    M.refreshVoice()
    MUGEChatWelcome=true
end

function S:combat(active)
    self.fighting=active
    if active then
        if self.frame and self.frame:IsShown() then
            self.resume=self.frame.guide:IsShown() and "auto" or "game"
            self.frame:Hide()
        end
    elseif self.resume then self:open(self.resume=="game") end
end
