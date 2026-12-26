-- Read-only history in the message viewport. The real conversation, draft,
-- native chat target and chat scroll position stay in place underneath.
local _,M=...
local W,u,N=M.W,M.ui,M.Notices
local H={tabs={},rows={}}
M.NoticeHistory=H
local titles={system="系统",loot="掉落",roll="ROLL",combat="战斗",native="原生",emote="表情",channel="频道",audit="检查"}
local categories={"system","loot","roll"}
local activities={"combat","native","emote","channel","audit"}
local tags={PREVIEW="掉落",LOOT="拾取",MONEY="金钱",CURRENCY="货币"}
local colors={system=W.systemYellow,loot=W.mint,roll=W.gold}
local combatColors={["受击"]={1,.48,.46},["治疗"]=W.mint,["首领"]=W.gold,["战斗"]={.52,.80,1}}
combatColors["施法"],combatColors["统计"]={.64,.78,1},W.gold
local function jump(delta)
    H.page=M.clamp(H.page+delta,1,H.pages)
    H:render()
end
local function wheel(delta) jump(delta>0 and -1 or 1) end

function H:close()
    if self.kind=="native" or self.simple then M.Combat.release() end
    self.simple=nil
    self.source=nil
    self.kind,self.thread,self.demo,self.cache=nil,nil,nil,nil
    self.activity,self.snapshot,self.reason=nil,nil,nil
    self.search:ClearFocus()
    self.search:SetText("")
    self.frame:Hide()
end

function H:open(kind,sample,simple)
    if not titles[kind] then return end
    local activity=not colors[kind]
    if u.dialog:IsShown() then M.closePopup() end
    if M.db.hidden then M.expand() end
    M.Copy:close()
    self:close()
    self.activity=activity
    self.simple=kind=="combat" and simple or false
    self.details:SetShown(not self.simple)
    M.CombatView.frame:SetShown(self.simple)
    self.kind,self.thread,self.page=kind,M.current(),1
    self.items,self.ranked=false,false
    if kind=="native" or kind=="combat" then M.Combat.snapshot(self,true)
    elseif kind=="audit" then self.snapshot=M.Activity.audit()
    elseif sample and kind=="loot" then
        local demo=M.LootFeed:samples()
        self.demo=demo
        C_Timer.After(30,function()
            if H.demo==demo then H:close() M.invalidate(true) end
        end)
    end
    self.frame:Show()
    self:render()
    if kind=="native" or self.simple then M.Combat.changed() end
end

local function entries(self,source)
    local term=self.search:GetText()
    local cache=self.cache
    if cache and cache.source==source and cache.last==source[#source] and cache.term==term and cache.ranked==self.ranked then
        return cache.rows
    end
    local rows={}
    for i=#source,1,-1 do
        local m=source[i]
        local show=(self.kind~="combat" or not M.db.combatTag or M.db.combatTag==m.tag)
            and (self.kind~="combat" and self.kind~="native" or not m.noticeKey or N.mode(m.noticeKey)~=0)
        if show and (M.matches(m.message,term) or M.matches(m.sender,term) or M.matches(m.actor,term) or M.matches(m.tag,term)) then
            local _,score
            if self.kind=="roll" then _,score=M.TeamTools.parseRoll(m.message) end
            -- A multi-slot preview deserves a separate clickable line per item.
            for text in M.Activity.body(m):gmatch("[^\r\n]+") do
                if m.loot~="PREVIEW" or M.matches(text,term) or M.matches(m.sender,term) then
                    rows[#rows+1]={source=m,text=text,score=tonumber(score)}
                end
            end
        end
    end
    if self.ranked then
        table.sort(rows,function(a,b)
            if a.score==b.score then return a.source.seq>b.source.seq end
            return (a.score or 0)>(b.score or 0)
        end)
    end
    self.cache={source=source,last=source[#source],term=term,ranked=self.ranked,rows=rows}
    return rows
end

function H:render()
    if not self.kind then return end
    if self.simple then
        W.at(self.frame,0,u.timelineTop,u.chat:GetWidth(),u.timelineRoom)
        M.CombatView:render(u.chat:GetWidth(),u.timelineRoom)
        return
    end
    local k=self.kind
    local all=self.snapshot or M.Activity.lists[k] or N:list(k)
    if self.demo and all[#all] and all[#all].seq>self.demo.seq then
        self.demo,self.page=nil,1
    end
    local rows=self.demo or entries(self,self.items and N:list("items") or all)
    local w,h=u.chat:GetWidth(),u.timelineRoom
    local rowHeight=math.max(21,M.db.fontSize+6)
    local size=M.clamp(math.floor((h-60)/rowHeight),1,12)
    self.pages=math.max(1,math.ceil(#rows/size))
    self.page=math.min(self.page,self.pages)
    W.at(self.frame,0,u.timelineTop,w,h)
    for kind,b in pairs(self.tabs) do
        W.color(b,kind==k and W.active or W.list)
        W.tint(b.text,kind==k and (colors[kind] or W.mint) or W.muted)
        b:SetShown((not colors[kind])==self.activity)
    end
    self.tabs.loot.text:SetText(self.demo and "掉落示例" or "掉落")
    W.at(self.exit,w-29,2,26,26)
    W.at(self.back,207,3,39,24):SetShown(self.activity and w>=348)
    self.tabs.combat.text:SetText(k=="combat" and w<348 and "精简" or "战斗")
    W.at(self.craftSwitch,w-126,3,92,24):SetShown(k=="system")
    if k=="system" then self.craftSwitch:refresh() end
    W.at(self.preview,w-84,3,53,24):SetShown(k=="loot")
    self.preview.text:SetText(self.demo and "结束" or "预览")
    W.at(self.filter,w-(k=="loot" and 143 or 89),3,57,24):SetShown((k=="roll" or k=="loot") and not self.demo)
    W.at(self.option,w-98,3,66,24):SetShown(k=="combat" or k=="native" or k=="emote" or k=="audit")
    self.option.text:SetText(k=="combat" and (M.db.combatTag and "只看"..M.db.combatTag or "筛选设置") or k=="emote" and "发表情" or "刷新")
    self.option.tip=k=="combat" and "筛选施法、受击、治疗和首领，调整时间与日志" or nil
    self.filter.text:SetText(k=="loot" and (self.items and "看全部" or "仅物品") or (self.ranked and "按时间" or "按点数"))
    self.search.hint:SetText(self.source or (k=="loot" and "搜物品或玩家" or k=="roll" and "搜玩家或点数" or "搜"..titles[k].."记录"))
    W.at(self.search,7,31,w-162,24):SetShown(not self.demo)
    W.at(self.example,9,31,w-162,24):SetShown(self.demo~=nil)
    W.at(self.prev,w-152,31,40,24)
    W.at(self.count,w-111,31,63,24)
    W.at(self.next,w-47,31,40,24)
    self.count:SetText(self.page.." / "..self.pages)
    W.tint(self.prev.text,self.page>1 and W.mint or W.subtle)
    W.tint(self.next.text,self.page<self.pages and W.mint or W.subtle)
    W.at(self.empty,5,57,w-10,h-57):SetShown(#rows==0)
    self.empty:SetText(self.search:GetText()~="" and "没有匹配的记录" or self.reason or k=="combat" and M.db.combatTag and
        ("暂无"..M.db.combatTag.."记录，点右上角切换筛选") or k=="combat" and "还没有记录，试试给自己放一个技能" or k=="loot" and
        (self.items and "暂无物品记录" or "暂无掉落，点「预览」查看示例") or "暂无"..titles[k].."记录")
    for i,r in ipairs(self.rows) do
        local entry=i<=size and rows[(self.page-1)*size+i]
        if entry then
            local m=entry.source
            W.at(r,0,58+(i-1)*rowHeight,w,rowHeight):Show()
            W.font(r.text,M.db.fontSize-1)
            r.tag:SetHeight(rowHeight)
            local timestamp=m.timestamp and not ((k=="combat" or k=="native") and M.db.noCombatTime) and m.timestamp
            W.at(r.text,50,0,w-(timestamp and 101 or 57),rowHeight)
            W.at(r.time,w-47,0,39,rowHeight)
            W.tint(r.tag,colors[k] or (k=="combat" or k=="native") and combatColors[m.tag] or (m.tag=="不可用" and W.gold or W.mint))
            r.tag:SetText(entry.score and (entry.score.."点") or m.topic or m.tag or tags[m.loot] or titles[k])
            r.time:SetText(timestamp and date(k=="combat" and "%H:%M:%S" or "%H:%M",timestamp) or "")
            if k=="combat" and timestamp then
                W.at(r.time,w-61,0,54,rowHeight)
                W.at(r.text,50,0,w-115,rowHeight)
            end
            W.tint(r.text,k=="system" and W.systemYellow or W.white)
            r.tip=entry.text
            M.Links:write(r,r.text,entry.text)
            if not self.demo and not self.activity then N.acknowledge(M.db.threads.SYSTEM,m) end
        else r:Hide() end
    end
end

function H:build()
    local p=W.frame(u.chat,W.list)
    self.frame=p
    p:SetFrameLevel(u.chat:GetFrameLevel()+13)
    p:EnableMouse(true)
    W.wheel(p,function(delta)
        if self.simple then M.CombatView:scroll(delta) else wheel(delta) end
    end)
    p:Hide()
    M.CombatView:build(p)
    p=W.frame(self.frame)
    p:SetAllPoints(self.frame)
    self.details=p
    self.back=W.button(p,"精简",function() H:open("combat",nil,true) end)
    W.tint(self.back.text,W.mint)
    self.back.tip="返回精简战斗记录"
    for _,family in ipairs({categories,activities}) do
        local x=6
        for _,kind in ipairs(family) do
            local key=kind
            local w=family==activities and 38 or key=="loot" and 57 or 43
            local b=W.button(p,titles[key],function()
                H:open(key,nil,key=="combat" and H.kind=="combat" and not H.back:IsShown())
            end)
            self.tabs[key]=W.at(W.round(b,5,W.list),x,3,w,24)
            x=x+w+2
        end
    end
    self.tabs.native.tip="优先显示原生文字，其次显示本人统计或事件。来源见搜索栏。"
    self.tabs.audit.tip="查看滚动提醒、仅记录和关闭的类别。部分表示只有部分事件可用，次数按本次登录统计。"
    self.tabs.channel.tip="频道加入与退出"
    self.option=W.button(p,"",function()
        if H.kind=="combat" then M.popup("combatFile")
        elseif H.kind=="emote" then M.popup("emoji")
        else
            if H.kind=="native" then H.cache=nil M.Combat.snapshot(H,true) M.Combat.changed()
            elseif H.kind=="audit" then H.snapshot=M.Activity.audit() end
            H:render()
        end
    end)
    W.tint(self.option.text,W.mint)
    local function close() H:close() M.invalidate(true) end
    self.exit=W.button(p,"收起记录",close,"close")
    self.craftSwitch=N.craftButton(p)
    self.preview=W.button(p,"预览",function() H:open("loot",not H.demo) end)
    W.tint(self.preview.text,W.gold)
    self.filter=W.button(p,"",function()
        if H.kind=="loot" then H.items=not H.items else H.ranked=not H.ranked end
        H.page=1
        H:render()
    end)
    W.tint(self.filter.text,W.mint)
    self.search=W.field(p,"",function() H.page=1 H:render() end)
    self.search:SetScript("OnEscapePressed",close)
    self.search:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
    self.example=W.text(p,11,W.gold)
    self.example:SetText("仅示例 · 不计入记录")
    self.prev=W.button(p,"上页",function() jump(-1) end)
    self.next=W.button(p,"下页",function() jump(1) end)
    self.count=W.text(p,10,W.muted,"CENTER")
    self.empty=W.text(p,12,W.muted,"CENTER")
    for i=1,12 do
        local r=W.button(p)
        self.rows[i]=r
        r.tag=W.at(W.text(r,11,W.mint),8,0,41,21)
        r.text=W.text(r,12,W.white)
        r.time=W.text(r,10,W.muted,"RIGHT")
        M.Links:attach(r)
        W.wheel(r,wheel)
        r:Hide()
    end
end
