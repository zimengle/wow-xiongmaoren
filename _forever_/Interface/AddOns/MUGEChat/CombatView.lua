-- The short combat view uses the same chat viewport and sources as the
-- searchable history. Only original, readable combat lines carry details
-- such as fall damage, overhealing and critical heals.
local _,M=...
local W=M.W
local V={rows={},offset=0}
M.CombatView=V

-- Match only known zhCN combat phrasing, on a display-only copy. A name
-- somewhere in a third party's line is not sufficient to identify a target.
local function nativeLine(text,player)
    local t=M.Copy.plain(text):gsub("[%s%[%],]","")
    local hit=t:find("伤害",1,true)
    local heal=t:find("生命值",1,true) or t:find("治疗",1,true)
    if not hit and not heal then return end
    local function target(n)
        return t:find(n.."受到",1,true) or t:find(n.."受了",1,true)
            or t:find("为"..n.."恢复",1,true) or t:find(n.."因",1,true)
            or t:find(n.."获得",1,true) or t:find("命中"..n,1,true)
            or t:find("对"..n.."造成",1,true) or t:find("治疗了"..n,1,true)
    end
    local tag=hit and "受击" or "治疗"
    local amount=t:match("受到.-(%d+)点") or t:match("造成.-(%d+)点")
        or t:match("恢复.-(%d+)点") or t:match("获得.-(%d+)点")
    if target(player) or target("你") then return "taken",tag,amount end
    if t:find(player.."的",1,true) or t:find(player.."命中",1,true) or t:find("你的",1,true) then
        return "actions",hit and "输出" or tag
    end
end

-- Pair the newest matching observations one-for-one; two identical ticks
-- in the native log must stay two ticks. Never add a time to a native line.
local function combine(raw,events)
    if #raw==0 then return events end
    if #events==0 then return raw end
    local byAmount={}
    for i,m in ipairs(raw) do
        if m.amount then
            local key=m.tag..m.amount
            local q=byAmount[key] or {}
            q[#q+1]=i
            byAmount[key]=q
        end
    end
    local anchors={}
    local endAt=#raw+1
    for i=#events,1,-1 do
        local m=events[i]
        if m.tag=="治疗" or m.tag=="受击" then
            local amount=m.message:match("(%d+)$")
            local q=amount and byAmount[m.tag..amount]
            if q then
                while #q>0 and q[#q]>=endAt do table.remove(q) end
                if #q>0 then endAt=table.remove(q) anchors[i]=endAt end
            end
        end
    end
    local result,nextRaw={},1
    local function through(n)
        while nextRaw<=n do result[#result+1]=raw[nextRaw] nextRaw=nextRaw+1 end
    end
    if endAt>#raw then through(#raw) end
    for i,m in ipairs(events) do
        if anchors[i] then through(anchors[i]) else result[#result+1]=m end
    end
    through(#raw)
    return result
end

function V:update(opening)
    local player=(M.player or ""):gsub("%s","")
    local actions,taken,raw={},{},{}
    if player~="" then
        for _,m in ipairs(M.Activity.native()) do
            local side,tag,amount=nativeLine(m.message,player)
            if side then
                m.tag,m.amount=tag,amount
                local list=side=="taken" and raw or actions
                list[#list+1]=m
            end
        end
    end
    for _,m in ipairs(M.Activity.lists.combat) do
        if not m.noticeKey or M.Notices.mode(m.noticeKey)~=0 then
            local list=m.tag=="施法" and actions or taken
            list[#list+1]=m
        end
    end
    if #actions==0 or #taken+#raw==0 then
        local stats=M.Combat.meter(false)[1]
        if stats and stats.personal then
            local function total(list,tag)
                if stats.personal[tag] then
                    list[#list+1]={tag=tag,message=stats.summary.."  ·  "..stats.personal[tag]}
                end
            end
            if #actions==0 then total(actions,"输出") total(actions,"治疗") end
            if #taken+#raw==0 then total(taken,"受击") end
        end
    end
    local prev=self[self.tab]
    local anchor=not opening and self.offset>0 and prev and prev[#prev-self.offset]
    self.actions,self.taken=actions,combine(raw,taken)
    if opening then
        self.offset=0
        self.tab=#self.taken>0 and "taken" or "actions"
        self.chosen=false
    elseif not self.chosen and self.offset==0 then
        self.tab=#self.taken>0 and "taken" or "actions"
    end
    if anchor then
        local list=self[self.tab]
        for i=#list,1,-1 do
            if list[i]==anchor or not anchor.timestamp and list[i].seq==anchor.seq and list[i].message==anchor.message then
                self.offset=#list-i
                break
            end
        end
    end
end

local shades={["受击"]={1,.68,.62},["治疗"]={.52,.90,.69},["首领"]=W.gold,["战斗"]=W.muted}
local function scroll(delta) V:scroll(delta) end
function V:scroll(delta)
    if delta>0 and self.first<=1 then return end
    self.offset=M.clamp(self.offset+(delta>0 and math.min(2,self.first-1) or -2),0,math.max(0,#self[self.tab]-1))
    M.NoticeHistory:render()
end
local function selectTab(b)
    V.tab,V.offset,V.chosen=b.key,0,true
    M.NoticeHistory:render()
end
function V:build(parent)
    local p=W.frame(parent,W.base)
    self.frame=p
    p:SetAllPoints(parent)
    p:Hide()
    W.wheel(p,scroll)
    self.line=W.frame(p,W.line)
    self.buttons={}
    for _,v in ipairs({{"actions","我的动作",6,74},{"taken","我发生了什么？",82,112}}) do
        local b=W.at(W.button(p,v[2],selectTab),v[3],0,v[4],29)
        b.key=v[1]
        b.underline=W.at(W.frame(b,W.mint),7,27,v[4]-14,2)
        self.buttons[v[1]]=b
    end
    self.more=W.button(p,"完整记录 · 搜索、筛选、原生、表情与频道",function()
        M.NoticeHistory:open("combat")
    end,"more")
    self.close=W.button(p,"收起战斗记录",function()
        M.NoticeHistory:close()
        M.invalidate(true)
    end,"close")
    self.latest=W.button(p,"回到最新",function()
        self.offset=0
        M.NoticeHistory:render()
    end)
    W.tint(self.latest.text,W.mint)
    self.empty=W.text(p,12,W.muted,"CENTER")
    self.thumb=W.frame(p,W.subtle)
    self.measure=W.text(p,13,W.white)
    self.measure:SetWordWrap(true)
    if self.measure.SetNonSpaceWrap then self.measure:SetNonSpaceWrap(true) end
    self.measure:Hide()
end
local function line(i)
    local r=V.rows[i]
    if not r then
        r=W.button(V.frame)
        r.text=W.text(r,13,W.white)
        r.text:SetWordWrap(true)
        if r.text.SetNonSpaceWrap then r.text:SetNonSpaceWrap(true) end
        M.Links:attach(r)
        W.wheel(r,scroll)
        V.rows[i]=r
    end
    return r
end

function V:render(w,h)
    local list=self[self.tab]
    if list==self.drawn and self.drawnW==w and self.drawnH==h and self.drawnOffset==self.offset
        and self.drawnSize==M.db.fontSize then return end
    self.drawnSize=M.db.fontSize
    self.drawn,self.drawnW,self.drawnH,self.drawnOffset=list,w,h,self.offset
    W.at(self.line,0,28,w,1)
    for key,b in pairs(self.buttons) do
        W.tint(b.text,self.tab==key and W.mint or W.muted)
        b.underline:SetShown(self.tab==key)
    end
    W.at(self.more,w-57,1,26,26)
    W.at(self.close,w-29,1,26,26)
    W.at(self.empty,6,30,w-12,math.max(1,h-31)):SetShown(#list==0)
    self.empty:SetText(self.tab=="actions" and "暂无本人施法或攻击记录" or "暂无受击或治疗记录")
    self.offset=math.min(self.offset,math.max(0,#list-1))
    W.at(self.latest,w-87,h-24,80,22):SetShown(self.offset>0)
    local width=w-24
    local y=h-(self.offset>0 and 25 or 6)
    local last=#list-self.offset
    local count=0
    W.font(self.measure,M.db.fontSize)
    self.measure:SetWidth(width)
    for i=last,1,-1 do
        local m=list[i]
        self.measure:SetText(m.message)
        local height=math.max(18,M.db.fontSize+5,math.ceil(self.measure:GetStringHeight())+3)
        if y-height<33 and count>0 then break end
        height=math.min(height,math.max(1,y-33))
        count=count+1
        local r=line(count)
        y=y-height
        W.at(r,10,y,width,height):Show()
        W.font(r.text,M.db.fontSize)
        W.at(r.text,0,0,width,height)
        W.tint(r.text,shades[m.tag] or W.white)
        M.Links:write(r,r.text,m.message)
        r.tip=(m.timestamp and not M.db.noCombatTime and date("%H:%M:%S",m.timestamp).."  " or "")..m.message
        if count>=48 or y<=33 then break end
    end
    for i=count+1,#self.rows do self.rows[i]:Hide() end
    self.first=last-count+1
    local span=math.max(1,h-39)
    local thumb=math.max(9,span*count/math.max(1,#list))
    W.at(self.thumb,w-5,33+(span-thumb)*(self.first-1)/math.max(1,#list-count),2,thumb):SetShown(#list>count)
end
