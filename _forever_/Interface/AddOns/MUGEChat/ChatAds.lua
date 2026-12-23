local _,M=...
local A={}
M.Ads=A

-- Only compare a normalized copy. Keep the original text, indices and links.
local function compact(s)
    s=s:lower():gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("|h.-|h",""):gsub("|t.-|t","")
    s=s:gsub("[%s%p]","")
    for _,ch in ipairs({"，","。","：","、","！","【","】","·","★","◆","丨","～","＋","　"}) do
        s=s:gsub(ch,"")
    end
    return s
end
local strong={"工作室代","代练接单","代练服务","代练价格","代练平台","代肝接单","专业代练","代刷接单","接代练","接代肝",
    "金币寄售","金币交易平台","出售金币","大量出金","出售游戏币","高价收金","长期收金","低价出金","低价售金","金币秒到",
    "金币秒发","低价卖金","金币回收","24小时出金","24小时收金","代充点卡","代充月卡","脚本出售","外挂出售","出售外挂",
    "出售脚本","低价代充","代开发票","扫码领金","加群领金","出售账号","账号出售","账号交易平台","低价卖号","担保交易平台"}
local sell={"代刷","代练","代打","代肝","代充","出金","收金","卖金","金币","包团","陪玩","代跑","带刷","脚本","工作室","卖号"}
local call={"接单","下单","报价","价目","客服","包赔","秒发","秒到","优惠","包过","24小时","价格表","安全交易","全网最低","网址"}
local function any(s,values)
    for _,v in ipairs(values) do if s:find(v,1,true) then return true end end
end
local function matches(s)
    if any(s,strong) then return true end
    local link=s:find("加微信",1,true) or s:find("加微%w%w%w%w") or s:find("加微号",1,true)
        or s:find("加v[%w][%w][%w][%w]") or s:find("微信号%w%w%w%w")
        or s:find("vx%w%w%w%w") or s:find("qq%d%d%d%d%d")
    return any(s,sell) and (link or any(s,call)) or link and any(s,call)
end
function A.test(t,m)
    local d=M.db
    if not d.filterAds or m.isSelf or m.system or m.favorite or m.groupInvite or m.picture or m.leader
        or t.kind=="SYSTEM" or t.kind=="GROUP" or t.kind=="PARTY" or t.kind=="RAID" or t.kind=="INSTANCE_CHAT"
        or t.kind=="GUILD" or t.kind=="OFFICER" or m.adKeep then return end
    if t.kind=="WHISPER" and (not d.adWhispers or M.groupInvite(m.message) or m.message:sub(1,5)=="[MUGE") then return end
    if (t.kind=="SAY" or t.kind=="YELL") and d.adSkipNear then return end
    if t.kind=="CHANNEL" and M.groupName(t.name) then return end
    local text=compact(m.message)
    for _,v in ipairs(d.adWords) do if text:find(v,1,true) then return true end end
    if not d.adManual and matches(text) then return true end
end
function A.latest(t)
    if t.kind=="SYSTEM" then M.Notices.messages(t) return M.Notices.latest end
    local messages=t.messages
    for i=#messages,1,-1 do if not messages[i].ad then return messages[i] end end
end
function A.rescan(t)
    local changed=false
    t.adCount=0
    for _,m in ipairs(t.messages) do
        local hide=A.test(t,m)
        if m.ad~=hide then changed=true end
        m.ad=hide
        if hide then
            t.adCount=t.adCount+1
            if m.isUnread then
                t.unread=math.max(0,t.unread-1)
                if m.notice then t.notices=math.max(0,t.notices-1) end
                m.isUnread=false
            end
        end
    end
    if changed then
        local last=A.latest(t)
        t.recent,t.seq=last and last.timestamp,last and last.seq
    end
end
local function apply()
    for _,t in pairs(M.db.threads) do A.rescan(t) end
    for _,c in ipairs(M.Overlay.cards) do
        if c.entry and c.entry.m.ad then M.Overlay:remove(c) end
    end
    M.offset,M.scrollPixels=0,0
    M.invalidate(true,true)
    M.popup("adFilter")
end

function A.panel(kind,page,cell,row)
    local d,p=M.db,M.ui.dialog
    local words=d.adWords
    if kind=="adFilter" then
        local count=0
        for _,t in pairs(d.threads) do count=count+(t.adCount or 0) end
        p.heading:SetText("广告过滤  ·  已隐藏 "..count.." 条")
        row(1,"过滤广告  ·  "..(d.filterAds and "开" or "关"),function() d.filterAds=not d.filterAds apply() end,d.filterAds)
        row(2,"内置规则  ·  "..(d.adManual and "关" or "开"),function() d.adManual=not d.adManual apply() end,not d.adManual)
        row(3,"默认过滤公共频道，保留组队和公会")
        cell(4,1,12,136,"说与喊  ·  "..(d.adSkipNear and "关" or "开"),function() d.adSkipNear=not d.adSkipNear apply() end,not d.adSkipNear)
        cell(4,2,152,138,"私聊  ·  "..(d.adWhispers and "开" or "关"),function() d.adWhispers=not d.adWhispers apply() end,d.adWhispers)
        row(5,"自定义关键词  ·  "..#words.." / 30",function() M.popup("adWords") end,true)
        row(6,"查看已隐藏消息  ·  可逐条恢复",function() M.popup("adReview") end)
        row(7,"返回设置",function() M.popup("settings") end)
        return
    end
    local review=kind=="adReview"
    local items={}
    if review then
        p.heading:SetText("已隐藏消息 · 点击单条恢复")
        for _,t in pairs(d.threads) do
            for _,m in ipairs(t.messages) do if m.ad then items[#items+1]=m end end
        end
        table.sort(items,function(a,b) return a.seq>b.seq end)
    else
        items=words
        p.heading:SetText("过滤关键词 · 点击已有词删除")
        p.edit:Show()
        p.edit.hint:SetText("输入关键词后回车添加")
        p.edit:SetFocus()
        local function submit()
            if M.read(p.edit.IsInIMECompositionMode,p.edit) then return end
            local s=compact(p.edit:GetText())
            if #s<2 or #s>60 or #words>=30 or s:find("[%c]") then p.heading:SetText("限 2–60 字节，最多 30 条") return end
            for _,v in ipairs(words) do if v==s then p.heading:SetText("该关键词已存在") return end end
            words[#words+1]=s
            apply()
            M.popup("adWords",math.ceil(#words/3))
        end
        p.edit:SetScript("OnEnterPressed",submit)
        M.W.at(cell(2,1,12,278,"添加关键词",submit,true),12,82,278,24)
    end
    local size=review and 5 or 3
    local pages=math.max(1,math.ceil(#items/size))
    page=M.clamp(page or 1,1,pages)
    if #items==0 then row(3,review and "没有已隐藏消息" or "暂无自定义关键词") end
    for j=1,size do
        local idx=(page-1)*size+j
        local item=items[idx]
        if item then
            local label=review and (item.sender.."  ·  "..item.message):gsub("|","｜") or item
            row(5-size+j,label,function()
                if review then item.adKeep=true else table.remove(words,idx) end
                apply()
                M.popup(kind,page)
            end)
        end
    end
    if page>1 then cell(6,1,12,80,"上一页",function() M.popup(kind,page-1) end) end
    cell(6,2,96,110,page.." / "..pages)
    if page<pages then cell(6,3,210,80,"下一页",function() M.popup(kind,page+1) end) end
    row(7,"返回广告过滤",function() M.popup("adFilter") end)
end
