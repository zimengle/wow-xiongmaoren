local _,M=...
local O=M.Overlay
local action,key="MUGECHAT_TOGGLE","CTRL-SHIFT-M"
local function keyText()
    return M.read(GetBindingKey,action) or (O.bound and key) or "未绑定"
end

-- A temporary, non-priority fallback. Never modify the player's bindings file.
function O:bind()
    if M.read(InCombatLockdown) then self.bindLater=true return end
    self.bindLater=nil
    if self.binding then return end
    self.binding=true
    local d=M.db.overlay
    local manual=M.read(GetBindingKey,action)
    if self.bound and (not d.key or (manual and manual~=key)) then
        ClearOverrideBindings(self.anchor)
        self.bound=nil
    end
    if d.key and not manual and not self.bound and SetOverrideBinding and ClearOverrideBindings then
        local existing=M.read(GetBindingAction,key,true)
        if existing=="" and M.read(GetBindingAction,key)=="" then
            local ok,ret=pcall(SetOverrideBinding,self.anchor,false,key,action)
            if ok and ret~=false then self.bound=true end
        end
    end
    M.ui.chip.tip="打开 MUGEChat  ·  "..keyText().."\n中键开关光柱轮盘\n右键切换原生聊天框显示"
    self.binding=nil
end

local states={[0]="不弹",[1]="非战斗",[2]="始终"}
local tabs={"常用","组队","公共","更多"}
function O:threadLabel(t)
    return states[t.notifyRule] or "跟随分类"
end
local corners={{"左上",0.015,0.08},{"右上",0.985,0.08},{"左侧",0.014,0.56},{"右侧",0.986,0.56},
    {"左下",0.015,0.96},{"右下",0.985,0.96}}
local function flag(b) return b and "开" or "关" end
function O:paint(row,cell,adjust,page)
    local d=M.db.overlay
    local function show(nextPage) M.popup("overlay",nextPage) end
    local function refresh()
        M.place()
        show(page)
    end
    if page=="bar" then
        cell(1,1,12,136,"频道栏  ·  "..flag(d.bar),function() d.bar=not d.bar refresh() end,true)
        local hover=d.chip and d.hoverBar~=false
        cell(1,2,152,138,hover and "悬停展开" or "始终展开",function()
            d.hoverBar=not hover
            if d.hoverBar then d.chip=true end
            d.bar=true
            refresh()
        end,hover)
        row(2,"MUGEChat 入口    ·    "..flag(d.chip),function() d.chip=not d.chip refresh() end)
        row(3,"输入方式    ·    "..(M.db.native and "游戏原生" or "多行草稿"),function()
            M.Dock:release(true)
            M.db.native=not M.db.native
            O:clear()
            M.ui.status:SetText("")
            M.layout()
            refresh()
        end,true)
        row(4,"恢复频道栏位置",function() d.barX,d.barY=nil,nil refresh() end)
        row(5,"原生聊天框    ·    "..flag(not M.db.onlyMuge),function()
            M.Visibility:toggle()
            refresh()
        end,true)
        row(6,"游戏信息在入口上方自动滚动，全程静音")
        cell(7,1,12,136,"返回通知设置",function() show() end)
        cell(7,2,152,138,"预览滚动",function() M.LootFeed:preview(true) end,true)
    elseif page=="position" then
        M.ui.dialog.heading:SetText("通知分区  ·  "..(d.split and "每区 3 条" or "合并 3 条"))
        cell(1,1,12,136,"分区显示 · "..flag(d.split),function()
            if O.selected then M.print("请先收起快速回复") return end
            O:clear()
            d.split=not d.split
            refresh()
        end,d.split)
        cell(1,2,152,138,"预览并拖动",function() O:areaPreview() end,true)
        if d.split then
            for i,v in ipairs(O.zones) do
                local k=i
                row(i+1,v[2].."  ·  "..v[3],function() show("area"..k) end)
            end
        else row(2,"所有频道共用一个位置",function() show("area1") end) end
        cell(7,1,12,136,d.split and "恢复中部横排" or "恢复默认位置",function()
            if d.split then
                for _,v in ipairs(O.zones) do d.areas[v[1]]={} end
                O:layout()
                O:areaPreview()
            else d.x,d.y=.014,.56 refresh() end
        end)
        cell(7,2,152,138,"返回通知设置",function() show() end)
    elseif type(page)=="string" and page:match("^area[1-5]$") then
        local index=tonumber(page:sub(5))
        local def=O.zones[index]
        local pos=d.split and d.areas[def[1]] or d
        M.ui.dialog.heading:SetText((d.split and def[2] or "合并").."  ·  通知位置")
        for i,v in ipairs(corners) do
            local x,y=v[2],v[3]
            cell(math.ceil(i/2),(i-1)%2+1,i%2==1 and 12 or 153,137,v[1],function()
                if d.split then pos.manual=true end
                pos.x,pos.y=x,y O:areaPreview(index)
            end)
        end
        row(4,"按住通知拖动，只移动本区")
        row(5,"预览本区",function() O:areaPreview(index) end,true)
        row(6,"恢复本区默认位置",function()
            if d.split then d.areas[def[1]]={} else d.x,d.y=.014,.56 end
            refresh()
        end)
        row(7,"返回分区设置",function() show("position") end)
    elseif page=="thread" then
        local t=M.current()
        if t.kind=="SYSTEM" then show(4) return end
        M.ui.dialog.heading:SetText("本会话悬浮窗")
        row(1,M.chatTitle(t))
        row(2,t.muted and "已免打扰，取消免打扰后生效" or not d.enabled and "总开关已关，开启后生效" or "单独设置会覆盖分类和 @我 规则")
        local function set(value)
            if t~=M.current() then M.closePopup() return end
            t.notifyRule=value
            O:refilter()
            show("thread")
        end
        row(3,"跟随分类",function() set(nil) end,t.notifyRule==nil)
        for i=0,2 do
            local mode=i
            row(i+4,states[i],function() set(mode) end,t.notifyRule==i)
        end
        cell(7,1,12,136,"全部分类",function() show(1) end)
        cell(7,2,152,138,"完成",M.closePopup,true)
    elseif type(page)=="number" then
        M.ui.dialog.heading:SetText(d.enabled and "悬浮窗提醒" or "悬浮窗提醒  ·  总开关已关")
        for i,label in ipairs(tabs) do
            local tab=i
            cell(1,i,12+(i-1)*70,67,label,function() show(tab) end,page==i)
        end
        for i=1,5 do
            local rule=O.rules[(page-1)*5+i]
            if rule then
                local k,label=rule[1],rule[2]
                local function set(mode)
                    if mode==d.rules[k] then return end
                    d.rules[k]=mode
                    O:refilter()
                    show(page)
                end
                local b=cell(i+1,1,12,96,label,function() set((d.rules[k]+1)%3) end)
                b.tip=k=="MENTION" and "频道设为不弹时，仍可单独提醒 @我。"
                    or label.."  ·  "..states[d.rules[k]].."。不弹窗也保留未读。"
                for j=0,2 do
                    local mode=j
                    local x=j==0 and 112 or j==1 and 171 or 235
                    cell(i+1,j+2,x,j==1 and 60 or 55,states[j],function() set(mode) end,d.rules[k]==j)
                end
            end
        end
        cell(7,1,12,94,"总开关  ·  "..flag(d.enabled),function()
            d.enabled=not d.enabled O:refilter() show(page)
        end,d.enabled)
        if page==4 then
            row(5,"游戏信息自动滚动，不受弹窗开关影响")
            row(6,"预览静音滚动",function() M.LootFeed:preview(true) end,true)
            if M.current().kind~="SYSTEM" then
                local thread=cell(7,4,110,66,"本会话",function() show("thread") end,true)
                thread.tip="单独设置当前会话  ·  "..O:threadLabel(M.current())
            end
            cell(7,2,180,53,"外观",function() show() end)
            cell(7,3,237,53,"设置",function() M.popup("settings") end)
        else
            cell(7,2,110,88,"位置与外观",function() show() end)
            cell(7,3,202,88,"返回设置",function() M.popup("settings") end)
        end
    else
        cell(1,1,12,136,"消息浮层  ·  "..flag(d.enabled),function()
            d.enabled=not d.enabled O:refilter() refresh()
        end,true)
        cell(1,2,152,138,"频道栏与输入",function() show("bar") end,true)
        row(2,"悬浮窗提醒  ·  选择消息和战斗规则",function() show(1) end,true)
        adjust(3,"通知宽度  "..d.width,function(n) d.width=M.clamp(d.width+10*n,270,470) refresh() end)
        adjust(4,"背景不透明度  "..math.floor(d.alpha*100+0.5).."%",function(n)
            d.alpha=M.clamp(d.alpha+0.05*n,0.45,1) refresh()
        end)
        cell(5,1,12,136,"分区与位置",function() show("position") end,true)
        cell(5,2,152,138,"小入口  ·  "..flag(d.chip),function() d.chip=not d.chip refresh() end)
        row(6,"备用键 "..flag(d.key).."   ·   当前 "..keyText(),function() d.key=not d.key O:bind() refresh() end)
        cell(7,1,12,136,"返回设置",function() M.popup("settings") end)
        cell(7,2,152,138,"预览通知",function() O:preview() end,true)
    end
end

-- These cards only position the lanes. Never reuse the reply/send path.
function O:areaPreview(index)
    if self.selected or M.Dock.live and M.read(M.Dock.live.box.GetText,M.Dock.live.box)~="" then
        M.print("请先处理正在编辑的草稿") return
    end
    if not M.db.hidden then M.collapse() end
    self:clear()
    local split=M.db.overlay.split
    for i,v in ipairs(self.zones) do
        if (not index or i==index) and (split or i==1) then
            local label=split and v[2] or "全部"
            local detail=split and v[3] or "所有频道"
            self:push({kind="PREVIEW",name="定位"},{channel="PREVIEW",sender=label.."通知",
                message=detail.."  ·  拖动定位，点击关闭",timestamp=time()},0,"area",self.lanes[i])
        end
    end
end

-- Preview is always local. The separate self-check can only address the player.
function O:preview(selfCheck)
    if not M.db.hidden then M.collapse() end
    self:clear()
    local function sample(t,channel,sender,body,class,priority)
        self:push(t,{channel=channel,sender=sender,message=body,timestamp=time(),senderClass=class,
            leader=channel=="RAID_LEADER",mention=false},priority,selfCheck and "self" or "dry")
    end
    if selfCheck then
        local name=M.unitName("player")
        if not name or name~=M.player or not M.playerGUID then M.print("无法确认本人角色，已停止自测。") return end
        local t=M.private(name)
        if not t or M.key(t.name)~=M.key(name) then M.print("请先确认本人私聊全名。") return end
        sample(t,"WHISPER",name,"自测 · 点击这里快速回复，仅发送给自己。",t.class,5)
    else
        sample({name="预览",kind="WHISPER"},"WHISPER","星落","预览 · 鼠标悬停可暂停，点击试用快速回复。","MAGE",5)
        local gear=M.read(GetInventoryItemLink,"player",5) or M.read(GetInventoryItemLink,"player",1)
        local body=gear and ("预览 · "..gear.."  左键详情，Ctrl+左键试穿") or "预览 · 大家到副本门口集合，准备好了请回复。"
        sample(M.db.threads.RAID,"RAID_LEADER","晚风",body,"PALADIN",4)
        sample(M.db.threads.GUILD,"GUILD","小满","预览 · 拖动调整位置，右键查看玩家菜单。","DRUID",2)
    end
end
