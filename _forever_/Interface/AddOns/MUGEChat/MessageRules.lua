-- Settings share the existing dialog and button pool. A channel rule is
-- attached to the real thread, never to its temporary number on screen.
local _,M=...
local W,N=M.W,M.Notices
local pages={
    {"系统",{"系统","系统公告"},{"状态","玩家状态"},{"成就","成就通告"},{"专业","专业制造"}},
    {"成长",{"经验","经验获得"},{"等级","等级提升"},{"技能","技能提升"},{"声望","声望变化"},{"荣誉","荣誉获得"}},
    {"掉落",{"PREVIEW","掉落清单"},{"LOOT","物品拾取"},{"MONEY","金钱收支"},{"CURRENCY","货币"},{"ROLL","ROLL 结果"}},
    {"战斗",{"首领","首领通告"},{"战斗","战斗通知"},{"战场","战场消息"}},
}
local choices={
    {2,"显示","在 MUGEChat 入口上方静音滚动，同时保存记录。"},
    {1,"仅记录","只在系统记录和展开列表中查看，不弹窗、不响铃、不加未读。"},
    {0,"关闭","不再记录新消息。历史记录暂时隐藏，重新开启可查看尚在保留期的记录。"},
}
local function open(page)
    M.popup("messageRules",page)
end

function N.settings(page,cell,row)
    local p=M.ui.dialog
    page=pages[page] and page or 1
    p.heading:SetText("消息显示  ·  选中即保存")
    for i,tab in ipairs(pages) do
        local n=i
        cell(1,i,12+(i-1)*70,67,tab[1],function() open(n) end,i==page)
    end
    local tab=pages[page]
    for i=2,#tab do
        local key,name=unpack(tab[i])
        local mode=N.mode(key)
        local label=cell(i,1,12,86,name)
        W.tint(label.text,W.muted)
        for j,option in ipairs(choices) do
            local value,caption,tip=unpack(option)
            local x=j==1 and 102 or j==2 and 162 or 234
            local b=cell(i,j+1,x,j==2 and 68 or 56,caption,function()
                N.setMode(key,value)
                open(page)
            end,mode==value)
            b.tip=tip
            if mode~=value then W.tint(b.text,W.muted) end
        end
    end
    if page==1 then
        row(6,"仅记录  ·  可回看，不提醒")
    elseif page==4 then
        row(5,"战斗记录  ·  查看与筛选",function() M.NoticeHistory:open("combat") end,true)
        row(6,"以上仅控制系统栏中的战斗通告")
    end
    cell(7,1,12,93,"聊天提醒",function() M.popup("overlay",1) end)
    cell(7,2,109,94,"已加频道",function() M.popup("channelRules",1) end)
    cell(7,3,207,83,"返回设置",function() M.popup("settings") end)
end

function N.channelSettings(page,cell,row)
    local channels={}
    for id,n in pairs(M.joined) do
        local t=M.db.threads[id]
        if t and type(n)=="number" then channels[#channels+1]={t,n} end
    end
    table.sort(channels,function(a,b) return a[2]<b[2] end)
    local last=math.max(1,math.ceil(#channels/5))
    page=M.clamp(page or 1,1,last)
    M.ui.dialog.heading:SetText("频道浮窗  ·  "..page.." / "..last)
    row(1,"点状态切换提醒，保留频道和聊天")
    if #channels==0 then row(3,"暂无可用频道") end
    for i=1,5 do
        local entry=channels[(page-1)*5+i]
        if entry then
            local t,n=unpack(entry)
            local function change(value)
                if M.db.threads[t.id]==t and M.joined[t.id] then
                    t.notifyRule=value
                    M.Overlay:refilter()
                end
                M.popup("channelRules",page)
            end
            local title="#"..n.."  "..t.name
            cell(i+1,1,12,141,title).tip=title
            local label=t.muted and "免打扰" or M.Overlay:threadLabel(t)
            local state=cell(i+1,2,157,77,label,function()
                if t.muted then M.ui.dialog.heading:SetText("请先在会话中取消免打扰") return end
                change(t.notifyRule==nil and 0 or t.notifyRule<2 and (t.notifyRule+1) or nil)
            end,t.notifyRule~=nil and not t.muted)
            state.tip="跟随分类 → 不弹 → 非战斗 → 始终。仍受悬浮窗总开关和免打扰限制。"
            cell(i+1,3,238,52,"重置",function() change(nil) end).tip="恢复跟随分类"
        end
    end
    if page>1 then cell(7,1,12,76,"上页",function() M.popup("channelRules",page-1) end) end
    cell(7,2,92,118,"返回消息显示",function() open(1) end,true)
    if page<last then cell(7,3,214,76,"下页",function() M.popup("channelRules",page+1) end) end
end
