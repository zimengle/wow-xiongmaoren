local _, M = ...
local u,W=M.ui,M.W
local captions={renameGroup="修改群名",addGroup="邀请群成员",confirmInvite="确认邀请",joinCard="群聊邀请",confirmVoice="游戏转写自动填入",groups="群聊",attach="更多功能",media="图片与视频",leaveGroup="退出群聊",inviteGroup="分享群聊",settings="设置",sound="提示铃声",overlay="通知与待机",more="会话选项",quick="快捷回复",emoji="表情",voice="语音转文字  ·  选择方式",repairWorld="修复大脚世界频道",
    layerWorld="核对大脚世界来信",edit="编辑快捷回复",clear="清空聊天记录",deleteWhisper="删除私聊会话",volume="游戏主音量",limit="历史上限",diag="MUGE Chat · 运行诊断"}
local emojis={"^_^","( •̀ ω •́ )✧","(╯°□°）╯","T_T","( ´ ▽ ` )ﾉ","(ง •_•)ง","(￣▽￣)","(・ω・)","orz"}

local marks={"星星","圆圈","菱形","三角","月亮","方块","叉号","骷髅"}
local gestures={
    {"挥手","WAVE"},{"鞠躬","BOW"},{"敬礼","SALUTE"},{"感谢","THANK"},
    {"跳舞","DANCE"},{"大笑","LAUGH"},{"欢呼","CHEER"},{"鼓掌","CLAP"},
    {"点头","NOD"},{"摇头","NO"},{"指向","POINT"},{"跟我来","FOLLOWME"},
    {"拥抱","HUG"},{"飞吻","KISS"},{"害羞","SHY"},{"哭泣","CRY"},
    {"道歉","APOLOGIZE"},{"跪下","KNEEL"},{"咆哮","ROAR"},{"睡觉","SLEEP"},
}
captions.actions="动作表情"
captions.combatFile="战斗记录设置"

function M.closePopup()
    local p=u.dialog
    p.cleanup=nil
    M.Live.hideInbox()
    if p.settings then p.settings.child=nil end
    p.typingWait,p.typingTarget=nil,nil
    if p.typingMore then p.typingMore:Hide() p.typingMore:SetScript("OnClick",nil) end
    p:SetHeight(290)
    M.Typing.dismiss(p)
    p.outgoing,p.refreshInbox=nil,nil
    p.refreshContacts,p.onSearch,p.invite=nil,nil,nil
    p.edit:ClearFocus()
    if p.nativeVoice then
        p.nativeVoice=nil
        u.status:SetText("")
        M.VoiceAdapter:Cancel()
        M.refreshVoice()
    end
    p:Hide()
    if M.Live.retryOnClose then
        M.Live.retryOnClose=nil
        M.requestWhispers()
    end
end

function M.buildPopup()
    local p=W.round(W.frame(u.root),10,W.dark)
    u.dialog=p
    p:SetSize(302,290)
    p:SetPoint("CENTER")
    p:EnableMouse(true)
    p:SetFrameLevel(u.root:GetFrameLevel()+28)
    p.heading=W.at(W.text(p,14,W.white),14,8,252,24)
    W.at(W.button(p,"关闭",M.closePopup,"close"),267,6,28,28)
    p.edit=W.at(W.field(p,"输入快捷回复",function() if p.onSearch then p.onSearch() end end),12,47,278,33)
    p.rows={}
    for i=1,7 do
        local row={}
        p.rows[i]=row
        for j=1,4 do
            local b=W.button(p,"",function(self) self.fn() end)
            W.round(b,5,W.list)
            row[j]=b
        end
    end
    p:Hide()
end

local function cell(i,j,x,w,label,fn,highlight)
    local b=u.dialog.rows[i][j]
    W.at(b,x,39+(i-1)*35,w,30)
    b.text:SetText(label)
    b.tip=#label>34 and label or nil
    W.color(b,highlight and W.active or W.list)
    W.tint(b.text,highlight and W.mint or W.white)
    b.fn=fn or function() end
    b:Show()
    return b
end

local function row(i,label,fn,highlight)
    cell(i,1,12,278,label,fn,highlight)
end

local function adjust(i,label,fn)
    cell(i,1,12,40,"-",function() fn(-1) end)
    cell(i,2,56,190,label)
    cell(i,3,250,40,"+",function() fn(1) end)
end

local function percent(n) return math.floor(n*100+0.5).."%" end

-- The settings list shares the popup shell, not the action grid. Reuse six
-- rows, keeping the two steppers separate from the full-row switches.
local titles={home="设置",notify="通知设置",chat="聊天设置",look="窗口外观"}
local function buildSettings(p)
    local s=W.frame(p)
    p.settings=s
    s:SetAllPoints()
    s.back=W.at(W.button(p,nil,function() M.popup("settings",s.returnTo) end,"back"),5,4,32,32)
    s.groups={}
    for i=1,2 do s.groups[i]=W.round(W.frame(s),8,W.list) end
    s.rows={}
    for i=1,6 do
        local b=W.button(s,nil,function(self) if self.fn then self.fn() end end)
        s.rows[i]=b
        b.mark=W.icon(b,"chat",16)
        b.text=W.text(b,13,W.white)
        b.detail=W.text(b,11,W.muted,"RIGHT")
        b.arrow=W.icon(b,"forward",14)
        b.line=b:CreateTexture(nil,"ARTWORK")
        b.line:SetColorTexture(unpack(W.line))
    end
    return s
end

local function paintSwitch(b,on,h)
    if not b.track then
        b.track=W.round(W.frame(b),9,W.green)
        b.thumb=W.round(W.frame(b.track),7,W.white)
    end
    W.at(b.track,228,(h-20)/2,36,20):Show()
    W.color(b.track,on and W.green or W.hover)
    W.at(b.thumb,on and 18 or 2,2,16,16)
    b.checked=on
end

local function paintStepper(b,h,step)
    if not b.less then
        b.less=W.round(W.button(b,"-",function() b.step(-1) end),6,W.line)
        b.more=W.round(W.button(b,"+",function() b.step(1) end),6,W.line)
    end
    b.step=step
    W.at(b.less,146,(h-30)/2,32,30):Show()
    W.at(b.more,234,(h-30)/2,32,30):Show()
    W.at(b.detail,178,0,56,h)
    b.detail:SetJustifyH("CENTER")
    W.tint(b.detail,W.white)
end

local function settings(p,page)
    local s,d=p.settings,M.db
    if not titles[page] then page="home" end
    s.page=page
    p.heading:SetText(titles[page])
    s:Show()
    local function open(key) return function() M.popup("settings",key) end end
    local function detail(kind,arg)
        return function()
            s.child=kind
            if kind=="diag" then M.diag() else M.popup(kind,arg) end
        end
    end
    local function refresh() settings(p,page) end
    local count,split=6,2
    if page=="notify" then count,split=5,1
    elseif page=="chat" then count,split=6,5
    elseif page=="look" then count,split=5,3 end
    local h=math.floor(228/count)
    W.at(s.groups[1],12,40,278,h*split)
    W.at(s.groups[2],12,50+h*split,278,h*(count-split))
    for _,b in ipairs(s.rows) do b:Hide() end
    local index=0
    local function item(label,value,fn,icon,on)
        index=index+1
        local b=s.rows[index]
        local y=40+(index-1)*h+(index>split and 10 or 0)
        W.at(b,12,y,278,h)
        b.fn,b.step,b.checked=fn,nil,nil
        if b.track then b.track:Hide() end
        if b.less then b.less:Hide() b.more:Hide() end
        b.hi:SetShown(fn~=nil)
        b.mark:SetShown(icon~=nil)
        if icon then W.glyph(W.at(b.mark,14,(h-16)/2),icon,W.mint) end
        local x=icon and 40 or 14
        W.font(b.text,page=="look" and index==1 and d.fontSize or 13)
        W.at(b.text,x,0,144-x,h):SetText(label)
        W.at(b.detail,144,0,96,h):SetText(value or "")
        b.detail:SetJustifyH("RIGHT")
        W.tint(b.detail,W.muted)
        W.at(b.line,x,0,264-x,1):SetShown(index~=1 and index~=split+1)
        W.at(b.arrow,252,(h-14)/2):SetShown(fn~=nil and on==nil)
        if on~=nil then paintSwitch(b,on,h) end
        b:Show()
        return b
    end
    local o=d.overlay
    if page=="home" then
        item("原生聊天框",nil,function()
            M.Visibility:toggle()
            refresh()
        end,nil,not d.onlyMuge)
        item("悬浮窗提醒",nil,function()
            o.enabled=not o.enabled
            M.Overlay:refilter()
            refresh()
        end,nil,o.enabled)
        item("通知设置","铃声与位置",open("notify"),"bell")
        item("聊天设置","过滤与记录",open("chat"),"chat")
        item("语音设置",nil,function()
            if M.VoiceSetup then M.closePopup() M.VoiceSetup:open() else M.popup("voice") end
        end,"mic")
        item("窗口外观",percent(d.scale),open("look"),"settings")
    elseif page=="notify" then
        item("未读角标",nil,function() d.alerts=not d.alerts M.place() refresh() end,nil,not not d.alerts)
        item("哪些消息弹窗",not o.enabled and "总开关已关" or nil,detail("overlay",1))
        local scope={off="已关闭",direct="私聊和 @我",all="全部通知"}
        item("提示铃声",o.enabled and scope[o.ringMode] or "已暂停",detail("sound"))
        item("通知位置",o.split and "分区显示" or "合并显示",detail("overlay","position"))
        item("更多通知设置","外观与快捷键",detail("overlay"))
    elseif page=="chat" then
        item("消息显示","系统与掉落",detail("messageRules"))
        item("广告过滤",d.filterAds and "已开启" or "已关闭",detail("adFilter"))
        item("快捷回复",nil,detail("quick"))
        item("聊天记录上限","每会话 "..d.limit.." 条",detail("limit",d.limit))
        item("清空聊天记录","选择范围",detail("clear"))
        item("运行诊断",nil,detail("diag"))
    else
        local function adjustWindow(label,key,low,high,step)
            local b=item(label,key=="fontSize" and d[key].." 号" or percent(d[key]))
            paintStepper(b,h,function(delta)
                d[key]=M.clamp(d[key]+delta*(step or 0.05),low,high)
                M.place()
                refresh()
            end)
        end
        adjustWindow("文字大小","fontSize",M.minFont,M.maxFont,1)
        adjustWindow("窗口缩放","scale",0.7,1.4)
        adjustWindow("不透明度","alpha",0.5,1)
        item("频道栏与输入",nil,detail("overlay","bar"))
        item("恢复窗口","位置与大小",function()
            d.x,d.y,d.chatPosition,d.compactPosition,d.feedPosition=nil,nil,nil,nil,nil
            d.width,d.height,d.scale=M.defaults.width,M.defaults.height,1
            M.closePopup() M.place()
        end)
    end
end

local function replies(page)
    local r=M.db.replies
    local index=page*5
    for i=1,5 do
        local k=i+index
        local text=r[k]
        if text then
            cell(i,1,12,182,text,function() M.insert(text) end)
            cell(i,2,198,44,"改",function() M.popup("edit",k) end)
            cell(i,3,246,44,"删",function()
                M.editReply(k)
                M.popup("quick",math.min(page,math.max(0,math.ceil(#r/5)-1)))
            end)
        end
    end
    if #r<24 then row(6,"+  新增回复",function() M.popup("edit",#r+1) end,true) end
    if page>0 then cell(7,1,12,80,"上一页",function() M.popup("quick",page-1) end) end
    cell(7,2,96,110,(page+1).." / "..math.max(1,math.ceil(#r/5)))
    if #r>index+5 then cell(7,3,210,80,"下一页",function() M.popup("quick",page+1) end) end
end

local function cleanupPanel(p,current)
    local scope,keep="current",true
    local function refresh()
        local function choice(i,key,label)
            local selected=scope==key
            row(i,(selected and "已选  ·  " or "")..label,function() scope=key refresh() end,selected)
        end
        choice(1,"current","当前  ·  "..M.chatTitle(current))
        choice(2,"CHANNEL","全部编号频道（含世界、交易）")
        choice(3,"WHISPER","全部私聊（含战网、只读）")
        choice(4,"all","全部聊天（含群聊、系统）")
        row(5,"保留收藏  ·  "..(keep and "开" or "关"),function() keep=not keep refresh() end,keep)
        p.cleanup=M.planCleanup(scope,keep,current)
        local count=p.cleanup.count
        row(6,count>0 and ("将清理 "..count.." 条，无法撤销") or "此范围暂无可清理的记录")
        cell(7,1,12,136,"取消",M.closePopup)
        local confirm=cell(7,2,152,138,count>0 and "确认清理" or "刷新",function()
            if not p.cleanup then return end
            if count==0 then refresh() return end
            local removed=M.applyCleanup(p.cleanup)
            M.closePopup()
            M.render()
            u.status:SetText("已清理 "..removed.." 条记录")
        end)
        if count>0 then W.tint(confirm.text,W.red) end
    end
    refresh()
end

function M.popup(kind,arg)
    M.Live.hideInbox()
    if not M.Desktop then
        if kind=="voiceHelp" then kind="typing" end
        if kind=="media" then kind="attach" end
    end
    M.Copy:close()
    M.cancelHold()
    local p,d,t=u.dialog,M.db,M.current()
    p.cleanup=nil
    if p.cityMap then p.cityMap:Hide() end
    p.typingWait,p.typingTarget=nil,nil
    if p.typingMore then p.typingMore:Hide() p.typingMore:SetScript("OnClick",nil) end
    p:SetHeight(290)
    M.Typing.dismiss()
    p.outgoing,p.refreshInbox=nil,nil
    p.worldDiag,p.onSearch,p.invite,p.refreshContacts=nil,nil,nil,nil
    p.rows[4][1]:SetScript("OnMouseDown",nil)
    p.rows[5][1]:SetScript("OnMouseDown",nil)
    p.edit:SetScript("OnEnterPressed",nil)
    for _,line in ipairs(p.rows) do for _,b in ipairs(line) do b:Hide() end end
    p.edit:ClearFocus()
    p.edit:Hide()
    if p.nativeVoice then M.VoiceAdapter:Cancel() p.nativeVoice=nil end
    W.at(p.edit,12,kind=="typing" and 39 or 47,278,kind=="typing" and 30 or 33)
    p.edit:SetText("")
    p.edit:SetMaxLetters(100)
    p.edit.hint:SetText("输入快捷回复")
    p.edit:SetScript("OnEscapePressed",M.closePopup)
    u.input:ClearFocus()
    u.worldDraft:ClearFocus()
    if kind=="settings" and not p.settings then buildSettings(p) end
    local s=p.settings
    if s then
        s:Hide()
        if s.child~=kind then s.child=nil end
        s.returnTo=s.child and s.page or nil
        if kind=="settings" and titles[arg] and arg~="home" then s.returnTo="home" end
        s.back:SetShown(s.returnTo~=nil)
        W.at(p.heading,s.returnTo and 39 or 14,8,s.returnTo and 225 or 252,24)
    end
    p.heading:SetText(captions[kind] or "群聊")
    p:Show()
    if kind=="city" then M.City.panel(arg,cell,row)
    elseif kind:sub(1,4)=="club" then M.Groups.panel(kind,arg,cell,row)
    elseif kind=="playerActions" then M.playerActions(arg,row,cell)
    elseif kind=="typing" and M.typingPanel then M.typingPanel(row)
    elseif kind=="voiceHelp" and M.Desktop then M.closePopup() M.Typing.setup(u.compose)
    elseif kind=="voiceDetails" and M.Desktop then M.Desktop.help(row)
    elseif kind=="confirmVoice" then
        row(1,"使用当前游戏语音频道的本人转写")
        row(2,"该频道的成员可能听见你的声音")
        row(3,"按住收本人转写，不会切换开麦状态")
        row(4,"按键说话仍要按游戏的通话键")
        row(5,"收到后填草稿，核对后手动发送")
        row(6,"启用原生自动填入",function()
            if M.activeVoice()~=arg or not M.VoiceAdapter:Available(arg) then p.heading:SetText("语音状态已变化，请重新检查") return end
            M.db.voiceHold="game"
            M.closePopup()
            M.refreshVoice()
        end,true)
        row(7,"取消",M.closePopup)
    elseif kind=="attach" then
        if M.mediaPanel then row(1,M.Desktop.attachmentTitle,function() M.popup("media") end,true)
        elseif M.Pictures.canForward(t) then row(1,"转发已接收的小图",function() M.Pictures.album(t) end,true)
        else row(1,"快捷回复",function() M.popup("quick") end,true) end
        local group=t.kind=="CHANNEL" and M.groupName(t.name)
        if M.Groups.active(t) then
            row(2,"＋  邀请群成员",function() M.popup("addGroup",t) end,true)
            row(5,"群聊管理  ·  "..t.name,function() M.popup("club") end)
            row(6,"发起新群聊",function() M.popup("clubNew") end)
        else
            row(2,"发起邀请制群聊",function()
                M.popup("clubNew",group and (t.groupTitle or group) or "")
            end,true)
            if group then
                row(5,"修改旧频道显示名",function() M.popup("renameGroup",t) end)
                row(6,"管理原公开频道",function() M.popup("groups") end)
                row(7,"旧频道仍公开 · 新群需重新邀请")
            else row(6,"旧版公开频道管理",function() M.popup("groups") end) end
        end
        row(3,M.Desktop and M.Desktop.menuTitle or "游戏语音与转写",M.voiceClick)
        row(4,"打开私聊列表",M.showWhispers)
    elseif kind=="media" and M.mediaPanel then M.mediaPanel(row,arg)
    elseif kind=="groups" or kind=="leaveGroup" or kind=="inviteGroup" or kind=="renameGroup"
        or kind=="addGroup" or kind=="confirmInvite" or kind=="joinCard" then M.groupPanel(kind,cell,row,arg)
    elseif kind=="messageRules" then M.Notices.settings(arg,cell,row)
    elseif kind=="channelRules" then M.Notices.channelSettings(arg,cell,row)
    elseif kind=="settings" then settings(p,arg)
    elseif kind=="adFilter" or kind=="adReview" or kind=="adWords" then
        M.Ads.panel(kind,arg,cell,row)
    elseif kind=="sound" then
        M.Sound:settings(cell,adjust)
    elseif kind=="overlay" then
        M.Overlay:paint(row,cell,adjust,arg)
    elseif kind=="repairWorld" then
        local slot=M.worldInactive
        row(1,"游戏保留了 #"..tostring(slot).."，但未启用发言")
        row(2,"重连会先退出，再加入大脚世界频道")
        row(3,"编号可能改变，若满员可能暂时进不去")
        local layer=M.ChannelBar:layerCandidate()
        if layer then
            row(4,"按来信名临时连接  ·  不退出",function()
                M.popup("layerWorld",{slot=slot,label=layer})
            end,true)
        else
            row(4,"保留当前草稿，不自动发送")
        end
        row(5,"确认重连",function()
            M.closePopup()
            M.ChannelBar:confirmReconnect(slot)
        end,true)
        row(6,"仅填入原生加入命令",function()
            M.closePopup()
            M.nativeJoinWorld(t)
        end)
        row(7,"取消",M.closePopup)
    elseif kind=="layerWorld" then
        row(1,"实际来信名  ·  "..arg.label)
        row(2,"只尝试临时加入一次，保留原频道")
        row(3,"游戏可能分配新编号或创建空频道")
        row(4,"需收到匹配编号的新消息才可用")
        row(5,"保留草稿，不自动发送")
        row(6,"确认临时连接",function()
            M.closePopup()
            M.ChannelBar:connectLayer(arg.slot,arg.label)
        end,true)
        row(7,"取消",M.closePopup)
    elseif kind=="diag" then
        for i,value in ipairs(arg) do
            if i<=7 then row(i,value) end
        end
    elseif kind=="limit" then
        adjust(1,"每会话 "..arg.." 条",function(n) M.popup("limit",M.clamp(arg+10*n,30,500)) end)
        row(3,"缩小上限会删除较早消息和对应收藏")
        row(4,"确认应用",function() d.limit=arg M.trim() M.closePopup() M.invalidate(true) end,true)
        row(5,"取消",M.closePopup)
    elseif kind=="more" then
        row(1,"会话  ·  "..M.chatTitle(t))
        row(2,"打开设置",function() M.popup("settings") end)
        row(3,"快捷回复",function() M.popup("quick") end)
        row(4,"全部标为已读",function()
            for _,v in pairs(d.threads) do M.readThread(v) end
            M.closePopup() M.invalidate()
        end)
        if t.kind=="WHISPER" then
            cell(5,1,12,136,"清空记录",function() M.popup("clear",t.id) end)
            local remove=cell(5,2,152,138,"删除会话",function() M.popup("deleteWhisper",t) end)
            W.tint(remove.text,W.red)
        else row(5,"清空聊天记录",function() M.popup("clear",t.id) end) end
        cell(6,1,12,136,"收起聊天",M.toggle)
        cell(6,2,152,138,"游戏记录",function() M.NoticeHistory:open("system") end,true).tip="查看系统消息、掉落和 ROLL 记录"
        if t.kind=="SYSTEM" then
            row(7,"预览静音滚动",function() M.LootFeed:preview(true) end,true)
        else
            row(7,"本会话悬浮窗  ·  "..M.Overlay:threadLabel(t),function() M.popup("overlay","thread") end,true)
        end
    elseif kind=="deleteWhisper" then
        local temporary=arg==M.Live.inbox
        local last=arg.messages[#arg.messages]
        local live=M.Live.latest(arg)
        local serial=live and live.serial
        row(1,M.chatTitle(arg))
        row(2,temporary and "清空本次登录的未归类私聊？" or "移除会话、记录、收藏和本地草稿")
        row(3,temporary and "不影响已保存的私聊" or "仅本地删除，不会删除好友。无法撤销")
        cell(5,1,12,136,"取消",M.closePopup,true)
        local remove=cell(5,2,152,138,"确认删除",function()
            local current=M.Live.latest(arg)
            if last~=arg.messages[#arg.messages] or serial~=(current and current.serial) then
                M.popup("deleteWhisper",arg)
                p.heading:SetText("消息已变化，请重新确认")
                return
            end
            local ok,reason=M.deleteWhisper(arg)
            if not ok then p.heading:SetText(reason) return end
            M.closePopup()
            M.render()
        end)
        W.tint(remove.text,W.red)
        p:SetHeight(220)
    elseif kind=="clear" then
        cleanupPanel(p,d.threads[arg] or t)
    elseif kind=="volume" then
        local get=C_CVar and C_CVar.GetCVar or GetCVar
        local set=C_CVar and C_CVar.SetCVar or SetCVar
        local volume=tonumber((M.read(get,"Sound_MasterVolume")))
        if volume and set then
            adjust(1,"游戏音量  "..percent(volume),function(n)
                if M.read(InCombatLockdown) then p.heading:SetText("战斗中暂不可调整") return end
                local ok,res=pcall(set,"Sound_MasterVolume",tostring(M.clamp(volume+n*0.05,0,1)))
                if ok and res~=false then M.popup(kind) else p.heading:SetText("游戏拒绝调整音量") end
            end)
            row(2,"调整会影响整个游戏的声音")
        else row(1,"请使用游戏自带的音量选项") end
    elseif kind=="voice" then
        p.nativeVoice,p.voiceRow=true,row
        M.paintVoicePanel(row)
    elseif kind=="quick" then replies(arg or 0)
    elseif kind=="edit" then
        p.edit:Show()
        p.edit:SetText(d.replies[arg] or "")
        p.edit:SetFocus()
        local function save()
            if M.editReply(arg,p.edit:GetText()) then M.popup("quick",math.floor((arg-1)/5))
            else p.heading:SetText("请输入有效内容，最多 255 字节") end
        end
        p.edit:SetScript("OnEnterPressed",save)
        row(3,"保存",save,true)
        row(4,"返回",function() M.popup("quick") end)
    elseif kind=="combatFile" then
        local h=M.NoticeHistory
        local function redraw()
            h.page,h.cache=1,nil
            h:render()
            M.popup("combatFile")
        end
        for i,name in ipairs({"全部","受击","治疗","首领"}) do
            local tag=name
            cell(1,i,12+(i-1)*70,67,tag,function()
                d.combatTag=tag~="全部" and tag or nil
                redraw()
            end,(d.combatTag or "全部")==tag)
        end
        cell(2,2,190,100,"只看施法",function()
            d.combatTag="施法"
            redraw()
        end,d.combatTag=="施法")
        cell(2,1,12,174,"显示战斗时间  ·  "..(d.noCombatTime and "关" or "开"),function()
            d.noCombatTime=not d.noCombatTime
            redraw()
        end,not d.noCombatTime)
        local enabled=M.read(LoggingCombat)
        if type(enabled)=="boolean" then
            row(3,enabled and "游戏正在写入战斗日志" or "游戏未开启日志文件")
            row(4,"全局写入占磁盘，查看记录无需开启")
            row(5,enabled and "确认停止写入" or "确认开启写入",function()
                if M.read(LoggingCombat)==enabled then pcall(LoggingCombat,not enabled) end
                if M.read(LoggingCombat)==(not enabled) then M.popup("combatFile")
                else p.heading:SetText("未更改，请检查游戏权限") end
            end,true)
        else row(3,"游戏未提供战斗日志开关") end
        cell(6,1,12,136,"系统与掉落",function() M.popup("messageRules",4) end)
        cell(6,2,152,138,"战斗诊断",M.Combat.diagnostic)
        cell(7,2,152,138,"清理本人记录",function() M.popup("clearCombat") end)
        cell(7,1,12,136,"返回",M.closePopup)
    elseif kind=="clearCombat" then
        p.heading:SetText("清理本角色战斗事件")
        row(1,"仅清理 MUGEChat 保存的本人事件")
        row(2,"保留游戏的战斗文字、统计与日志")
        row(5,"确认清理",function()
            d.combatHistory=nil
            M.Combat.restore(d)
            M.Combat.snapshot(M.NoticeHistory)
            M.NoticeHistory:render()
            M.closePopup()
        end,true)
        row(6,"取消",function() M.popup("combatFile") end)
    elseif kind=="emoji" or kind=="actions" then
        cell(1,1,12,90,"表情",function() M.popup("emoji") end,kind=="emoji")
        cell(1,2,106,90,"动作表情",function() M.popup("actions") end,kind=="actions")
        cell(1,3,200,90,"表情记录",function() M.NoticeHistory:open("emote") end)
        if kind=="emoji" then
            for i,v in ipairs(emojis) do
                local j=(i-1)%3
                cell(2+math.floor((i-1)/3),j+1,12+94*j,90,v,function() M.insert(v) end)
            end
            for i,name in ipairs(marks) do
                local j=(i-1)%4
                local code="{rt"..i.."}"
                cell(5+math.floor((i-1)/4),j+1,12+70*j,67,M.Activity.icon(i).." "..name,function() M.insert(code) end).tip=code
            end
            row(7,"填入当前草稿  ·  确认后发送")
        else
            row(2,"点击立即执行动作  ·  附近玩家可见")
            for i,v in ipairs(gestures) do
                local j=(i-1)%4
                local label,token=v[1],v[2]
                cell(3+math.floor((i-1)/4),j+1,12+70*j,67,label,function()
                    if type(DoEmote)~="function" then p.heading:SetText("游戏未提供动作接口") return end
                    local ok,result=pcall(DoEmote,token)
                    if ok and M.clean(result)~=false then M.closePopup()
                    else p.heading:SetText("游戏未允许此动作") end
                end)
            end
        end
    end
end
