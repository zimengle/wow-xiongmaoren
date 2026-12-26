local addon,M=...
local bus=CreateFrame("Frame")
local unsupported={}
local phase,ready,started="等待登录",false,false
local unavailable={}

local function version()
    local v,build,_,toc=M.read(GetBuildInfo)
    local addonVersion=M.read(C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata,addon,"Version")
    return ("%s  ·  %s.%s  ·  %s"):format(addonVersion or "MUGEChat",v or "?",build or "?",toc or "?")
end

-- A failed optional service must not prevent the chat events from registering.
local function optional(label,fn,...)
    local ok,err=pcall(fn,...)
    if not ok then
        local where=not M.restricted(err) and type(err)=="string" and err:match("([%w_]+%.lua:%d+)")
        unavailable[#unavailable+1]=label..(where and " "..where or "")
    end
end

local function listen(event)
    if M.read(C_EventUtils and C_EventUtils.IsEventValid,event)==false then
        unsupported[#unsupported+1]=event
        return
    end
    local ok,result
    if (event=="UNIT_COMBAT" or event=="UNIT_SPELLCAST_SUCCEEDED" or event=="UNIT_SPELLCAST_START") and bus.RegisterUnitEvent then
        ok,result=pcall(bus.RegisterUnitEvent,bus,event,"player")
        if not ok or result==false or M.read(bus.IsEventRegistered,bus,event)==false then
            ok,result=pcall(bus.RegisterEvent,bus,event)
        end
    else
        ok,result=pcall(bus.RegisterEvent,bus,event)
    end
    if not ok or result==false or M.read(bus.IsEventRegistered,bus,event)==false then
        unsupported[#unsupported+1]=event
    else M.Activity.registered[event]=true end
end

function M.diag()
    local cf=ChatFrame1
    local lines={version(),"原生聊天框位置暂不可用"}
    M.print(lines[1].."  ·  加载 "..M.db.loads.." 次")
    if cf and not M.read(cf.IsForbidden,cf) then
        local ok,point,_,_,x,y=pcall(cf.GetPoint,cf,1)
        point,x,y=M.clean(point),M.clean(x),M.clean(y)
        local w,h,s=M.read(cf.GetWidth,cf),M.read(cf.GetHeight,cf),M.read(cf.GetEffectiveScale,cf)
        if ok and point then
            lines[2]=("%s  %.1f, %.1f  ·  %.0f × %.0f  /  %.3f"):format(point,x or 0,y or 0,w or 0,h or 0,s or 0)
        end
    end
    if #unavailable>0 then
        lines[2]="未启动  ·  "..unavailable[1]
        M.print("未启动  "..table.concat(unavailable,"、"))
    end
    local send=C_ChatInfo and C_ChatInfo.SendChatMessage and "C_ChatInfo.SendChatMessage"
        or SendChatMessage and "SendChatMessage" or "不可用"
    local n=0
    for _ in pairs(M.joined) do n=n+1 end
    lines[3]=send.."  ·  加载 "..M.db.loads.." 次"
    local ignored=M.counters["已过滤服务回执"]
    if ignored then lines[3]="加载 "..M.db.loads.." 次  ·  本次已过滤服务回执 "..ignored.." 条" end
    lines[4]=n.." 个频道   ·   "..M.total.." 条记录   ·   "..#unsupported.." 个事件不可用"
    M.print("发送 "..send.." · 已加入 "..n.." 个频道 · 已保存 "..M.total.." 条")
    if #unsupported>0 then M.print("未能注册 "..table.concat(unsupported,", ")) end
    local stats={}
    for kind,count in pairs(M.counters) do stats[#stats+1]=kind.." "..count end
    M.print("本次接收  "..(#stats==0 and "暂无" or table.concat(stats," · ")))
    local info=M.lastChannel
    if info then
        local id=info.index and M.byNumber[info.index]
        local n,name=M.read(GetChannelName,info.index)
        lines[5]="事件 #"..tostring(info.index).."  "..(info.base or "?")
        lines[6]="列表  "..(id and M.db.threads[id].name or "?").."  ·  查询  "..tostring(n).."  "..(name or "?")
        M.print(("频道 %s · 事件 %s · 列表 %s · 查询 %s %s"):format(
            tostring(info.index),info.base or "?",id and M.db.threads[id].name or "?",tostring(n),name or "?"))
    end
    local t=M.current()
    local kind,target=M.target(t)
    if t.bn and kind=="BN_WHISPER" then target="已核实战网账号" end
    lines[#lines+1]=kind and ("目标检查  "..kind.."  "..tostring(target or "")) or target
    if M.ui.root:IsShown() then M.popup("diag",lines) end
end

local function chatDiag()
    local _,where=M.read(IsInInstance)
    local places={pvp="战场",arena="竞技场",raid="团队副本",party="小队副本",scenario="场景",none="野外"}
    local slot=M.joined["ch:"..M.ChannelBar.world]
    local locked=M.read(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown or InChatMessagingLockdown)
    local function counts(key,label)
        local s=M.Live.stats[key] or {}
        return ("%s   %d  /  %d  /  %d"):format(label,s.regular or 0,s.live or 0,s.popups or 0)
    end
    M.popup("diag",{
        (places[where] or "当前区域").."  ·  聊天限制 "..(locked==true and "开" or locked==false and "关" or "未知"),
        "大脚世界  "..(slot and "#"..slot or M.worldInactive and "未激活" or "未确认编号"),
        "本场  ·  常规 / 临时 / 符合弹窗规则",
        counts("world","大脚世界"),counts("WHISPER","私聊含战网"),counts("GUILD","公会含官员"),
        "私聊已补回 "..(M.Live.restored or 0).."  ·  只读 "..M.Live.whisperCount().."  ·  显示失败 "..(M.Live.failures or 0),
    })
end

local function identity()
    M.realm=(M.read(GetNormalizedRealmName) or M.read(GetRealmName) or M.realm or ""):lower()
    M.player=M.unitName("player") or M.player or "我"
    M.playerGUID=M.read(UnitGUID,"player") or M.playerGUID
end

local function start()
    if started then return end
    started=true
    bus:UnregisterEvent("PLAYER_LOGIN")
    bus:UnregisterEvent("ADDON_LOADED")
    phase="角色信息"
    local _,_,_,interface=M.read(GetBuildInfo)
    M.forever=tonumber(interface)==16001 or (WOW_PROJECT_FOREVER and WOW_PROJECT_ID==WOW_PROJECT_FOREVER) or false
    identity()
    phase="聊天存档"
    MUGEChatDB=M.initHistory(MUGEChatDB)
    if M.VoiceSetup then optional("听写设置",M.VoiceSetup.initialize,M.VoiceSetup) end
    phase="频道列表"
    M.roster()
    M.initChannels()
    if not M.current() then
        M.active="SAY"
        for id in pairs(M.joined) do
            if M.db.threads[id].rank==1 then M.active=id break end
        end
    end
    if not M.db.hidden then M.readThread(M.current()) end
    phase="聊天窗口"
    M.buildUI()
    phase="悬浮提醒"
    M.Overlay:build()
    phase="聊天事件"
    if M.Loot then M.Loot.register(listen) end
    if not M.Loot.events.PLAYER_LEAVING_WORLD then listen("PLAYER_LEAVING_WORLD") end
    M.Activity.register(listen,M.registerAppearanceRoutes())
    if M.TeamTools then M.TeamTools:listen(listen) end
    for suffix in pairs(M.routes) do listen("CHAT_MSG_"..suffix) end
    for _,e in ipairs({"ZONE_CHANGED_NEW_AREA","GROUP_ROSTER_UPDATE","FRIENDLIST_UPDATE","PLAYER_GUILD_UPDATE",
        "BN_FRIEND_LIST_SIZE_CHANGED","BN_FRIEND_INFO_CHANGED","BN_FRIEND_ACCOUNT_ONLINE","BN_FRIEND_ACCOUNT_OFFLINE","BN_CONNECTED","BN_DISCONNECTED",
        "CHANNEL_UI_UPDATE","CHAT_MSG_CHANNEL_NOTICE","CHAT_MSG_CHANNEL_LIST","UPDATE_CHAT_WINDOWS","UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED",
        "PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","ADDON_RESTRICTION_STATE_CHANGED","UPDATE_BINDINGS"}) do listen(e) end
    optional("快捷键",M.Overlay.bind,M.Overlay)
    optional("语音",M.setupVoice)
    if M.Pictures then optional("图片",M.Pictures.init) end
    optional("群聊",M.Groups.init)
    ready=true
    M.Visibility:queue()
end

SLASH_MUGECHAT1="/muge"
SLASH_MUGECHAT2="/mugechat"
SlashCmdList.MUGECHAT=function(cmd)
    if not ready then
        M.print(version().."  ·  启动停在「"..phase.."」")
        return
    end
    local op,arg=cmd:match("^(%S+)%s*(.-)$")
    if M.compact and (op=="diag" or op=="alerts" or op=="notify" or op=="bar" or op=="settings" or op=="sound" or op=="reset") then
        M.expand()
    end
    if op=="setup" then
        if M.VoiceSetup then M.VoiceSetup:open()
        elseif M.db.voiceHold=="system" then M.Typing.open()
        else
            if M.db.hidden then M.toggle() end
            M.popup(M.db.voiceHold=="game" and "voice" or "voiceHelp")
        end
    elseif op=="togglechat" then C_Timer.After(0,function() M.Visibility:toggle() end)
    elseif op=="diag" then
        if M.db.hidden then M.toggle() end
        M.diag()
    elseif op=="markers" or op=="光柱" then
        C_Timer.After(0,function() M.Ground:toggle() end)
    elseif op=="city" or op=="问路" then
        C_Timer.After(0,function() M.City.open(arg) end)
    elseif op=="combatdiag" then
        C_Timer.After(0,M.Combat.diagnostic)
    elseif op=="combat" or op=="audit" or op=="emote" or op=="native" then
        C_Timer.After(0,function() M.NoticeHistory:open(op,nil,op=="combat" and arg~="full") end)
    elseif op=="feed" then
        C_Timer.After(0,function() M.LootFeed:preview(true) end)
    elseif op=="loot" and arg=="preview" then
        C_Timer.After(0,function()
            if not M.db.hidden and not M.ui.dialog:IsShown() then
                M.NoticeHistory:open("loot",true)
            else M.LootFeed:preview() end
        end)
    elseif op=="loot" then
        C_Timer.After(0,function()
            if M.select("SYSTEM",nil,nil,true) and (M.db.hidden or M.compact) then M.expand() end
        end)
    elseif op=="bndiag" then
        if M.db.hidden or M.compact then M.expand() end
        M.BN.diagnostic(bus)
    elseif op=="chatdiag" then
        if M.db.hidden or M.compact then M.expand() end
        chatDiag()
    elseif op=="worlddiag" then
        if M.db.hidden or M.compact then M.expand() end
        M.worldDiag()
    elseif op=="only" or op=="original" then
        C_Timer.After(0,function() M.Visibility:set(op=="only") end)
    elseif op=="quest" then M.QuestUp:queue(arg=="down" and "down" or "up")
    elseif op=="bar" then
        if M.db.hidden then M.toggle() end
        M.popup("overlay","bar")
    elseif op=="world" then
        -- Let the game finish handling the slash line before inspecting its draft.
        C_Timer.After(0,function() M.ChannelBar:activate(M.ChannelBar.world) end)
    elseif op=="filters" then
        if M.db.hidden then M.expand() end
        M.popup("messageRules")
    elseif op=="notify" then
        if M.db.hidden then M.toggle() end
        M.popup("overlay",1)
    elseif op=="alerts" then
        if M.db.hidden then M.toggle() end
        M.popup("overlay")
    elseif op=="zones" then
        if arg=="preview" then C_Timer.After(0,function() M.Overlay:areaPreview() end)
        else
            if M.db.hidden or M.compact then M.expand() end
            M.popup("overlay","position")
        end
    elseif op=="preview" then M.Overlay:preview()
    elseif op=="self" then M.Overlay:preview(true)
    elseif op=="group" or op=="channel" or op=="media" then
        if M.db.hidden then M.expand() end
        if op=="group" then M.popup(arg~="" and "clubNew" or "club",arg)
        elseif op=="channel" then M.popup("groups",arg)
        elseif M.mediaPanel then M.popup("media")
        else M.print("插件版不支持媒体附件") end
    elseif op=="invites" then
        if M.db.hidden or M.compact then M.expand() end
        M.popup("clubInbox")
    elseif op=="dictate" then M.Typing.open()
    elseif op=="voice" then
        if M.db.hidden then M.toggle() end
        M.voiceInfo()
    elseif op=="show" then
        local d=M.db.overlay
        d.chip,d.bar,d.barX,d.barY=true,true,nil,nil
        M.expand(true)
    elseif op=="reset" then
        M.db.x,M.db.y,M.db.chatPosition,M.db.compactPosition,M.db.feedPosition=nil,nil,nil,nil,nil
        M.db.width,M.db.height,M.db.scale=M.defaults.width,M.defaults.height,1
        if M.db.hidden then M.toggle() end
        M.place()
    elseif op=="w" and arg~="" then
        if M.db.hidden then M.toggle() end
        C_Timer.After(0,function() M.whisper(arg) end)
    elseif op=="settings" or op=="sound" then
        if M.db.hidden then M.toggle() end
        M.popup(op)
    else M.toggle() end
end

local channelsPending,unitsPending
local transition,leaving=0,false
local whisperRequest
function M.requestWhispers()
    if leaving or whisperRequest==transition or not M.Live.hasPending() then return end
    local current=transition
    whisperRequest=current
    C_Timer.After(.25,function()
        if current~=transition or leaving then return end
        whisperRequest=nil
        M.Live.restoreWhispers()
    end)
end
local function syncCombat()
    -- Some clients return nil outside combat, others return false.
    if type(InCombatLockdown)~="function" then return end
    local ok,state=pcall(InCombatLockdown)
    if ok and not M.restricted(state) and M.Overlay.combat~=(not not state) then
        M.Overlay:combatChanged(not not state)
    end
end
local function refreshChannels()
    M.scanChannels(true)
    M.invalidate()
end
function M.queueChannelScan()
    if leaving or channelsPending then return end
    local current=transition
    channelsPending=true
    C_Timer.After(0.3,function()
        if current~=transition then return end
        channelsPending=nil
        refreshChannels()
    end)
end
local function resetTransition()
    transition=transition+1
    channelsPending=nil
    M.worldHint,M.worldEvent,M.worldZone,M.worldCheckAt,M.worldLayer=nil,nil,nil,nil,nil
    M.ChannelBar.worldNotice,M.ChannelBar.layerProbe=nil,nil
end
local function settleChannels()
    resetTransition()
    local current=transition
    syncCombat()
    M.requestWhispers()
    -- Lists can initially be empty or retain the previous instance's IDs.
    -- Only recheck the roster. Do not issue a join, leave or test message.
    for _,delay in ipairs({2,7}) do
        C_Timer.After(delay,function()
            if current~=transition or leaving then return end
            syncCombat()
            M.Live.restoreWhispers()
            if not channelsPending then refreshChannels() end
        end)
    end
end
bus:SetScript("OnEvent",function(self,event,...)
    if event=="ADDON_LOADED" then
        -- SavedVariables are available for our own ADDON_LOADED. A loader
        -- can enable us after both login events have already fired.
        local loaded=...
        if loaded==addon and M.read(IsLoggedIn) then
            C_Timer.After(0,function()
                if started then return end
                start()
                settleChannels()
                M.queueChannelScan()
            end)
        end
        return
    end
    if event=="PLAYER_LOGIN" then start() return end
    if event=="PLAYER_ENTERING_WORLD" and not started then start() end
    if not ready then return end
    if event=="PLAYER_LEAVING_WORLD" then
        -- A client can release the restriction just before loading, then
        -- discard the line cache completely when entering the next map.
        M.Live.restoreWhispers(true)
        leaving=true
        resetTransition()
        M.resetChatLines()
        M.Live.zoneChanged()
    end
    if M.Activity.registered[event] and not M.Combat.countOnAccept[event] then M.Activity.track(event) end
    local activity=M.Activity.events[event]
    if activity then
        activity(...)
        if event~="CHAT_MSG_CHANNEL_NOTICE" and not M.Loot.events[event] then return end
    end
    if M.TeamTools and M.TeamTools.events[event] then M.TeamTools.events[event](...)
    elseif M.Loot and M.Loot.events[event] then M.Loot.events[event](...)
    elseif event:sub(1,3)=="BN_" then
        if event=="BN_DISCONNECTED" then M.BN.disconnect() end
        if event=="BN_CONNECTED" or event=="BN_FRIEND_LIST_SIZE_CHANGED" or event=="BN_FRIEND_INFO_CHANGED"
            or event=="BN_FRIEND_ACCOUNT_ONLINE" then M.requestWhispers() end
        M.bnetChanged()
    elseif event=="UPDATE_BINDINGS" then M.Overlay:bind()
    elseif event=="PLAYER_REGEN_DISABLED" then
        M.Activity.combatState(true)
        if M.db.onlyMuge then M.Visibility:queue() end
        if M.VoiceSetup then M.VoiceSetup:combat(true) end
        M.Overlay:combatChanged(true)
    elseif event=="ADDON_RESTRICTION_STATE_CHANGED" then M.requestWhispers()
    elseif event=="PLAYER_REGEN_ENABLED" then
        M.requestWhispers()
        M.Ground:prepare()
        M.Activity.combatState(false)
        M.Dock:recover()
        M.Visibility:queue()
        M.QuestUp:queue()
        M.Overlay:combatChanged(false)
        if M.VoiceSetup then M.VoiceSetup:combat(false) end
        if M.Overlay.bindLater then M.Overlay:bind() end
    elseif event=="CHANNEL_UI_UPDATE" or event=="CHAT_MSG_CHANNEL_NOTICE" or event=="CHAT_MSG_CHANNEL_LIST" or event=="PLAYER_ENTERING_WORLD" or event=="ZONE_CHANGED_NEW_AREA"
        or event=="UPDATE_CHAT_WINDOWS" then
        if event=="CHAT_MSG_CHANNEL_NOTICE" then M.ChannelBar:notice(...) end
        if event=="PLAYER_ENTERING_WORLD" then
            if not leaving then M.resetChatLines() M.Live.zoneChanged() end
            leaving=false
            identity()
            if M.NoticeHistory.kind~="native" then M.Combat.release() end
            if M.Loot then M.Loot.reset() end
        end
        if leaving then return end
        if event=="PLAYER_ENTERING_WORLD" or event=="ZONE_CHANGED_NEW_AREA" then settleChannels() end
        M.queueChannelScan()
        if event=="PLAYER_ENTERING_WORLD" then
            if M.VoiceSetup then M.refreshVoice() end
            M.roster()
            M.place()
            M.Visibility:queue()
            M.QuestUp:queue()
            C_Timer.After(2,function() M.Visibility:queue() end)
        elseif event=="UPDATE_CHAT_WINDOWS" then
            M.Visibility:queue()
        end
    elseif event=="UI_SCALE_CHANGED" or event=="DISPLAY_SIZE_CHANGED" then
        C_Timer.After(0,M.place)
    elseif event=="GROUP_ROSTER_UPDATE" or event=="FRIENDLIST_UPDATE" or event=="PLAYER_GUILD_UPDATE" then
        if not unitsPending then
            unitsPending=true
            C_Timer.After(0.2,function()
                unitsPending=false
                M.roster()
                M.invalidate(false,true)
            end)
        end
    else M.receive(event,...) end
end)
listen("ADDON_LOADED")
listen("PLAYER_LOGIN")
listen("PLAYER_ENTERING_WORLD")
