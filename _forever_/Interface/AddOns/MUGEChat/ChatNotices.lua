-- Index the shared SYSTEM history for filters, links and explicit history views.
local _,M=...
local W,u=M.W,M.ui
local N={}
M.Notices=N
local names={system="系统",loot="掉落",roll="ROLL"}
local colors={system=W.systemYellow,loot=W.mint,roll=W.gold}
local kinds=setmetatable({},{__mode="k"})
local function category(m)
    local k=kinds[m]
    if not k then
        k=m.loot and "loot" or M.TeamTools.parseRoll(m.message) and "roll" or "system"
        kinds[m]=k
    end
    return k
end

function N.label(m)
    local k=category(m)
    return m.topic or names[k],colors[k]
end

-- The display policy governs only SYSTEM. Player speech, whispers and
-- custom channels never go through it, even if the text looks like a notice.
local group={["离开"]="状态",["勿扰"]="状态"}
-- Only a complete player-not-found receipt for a faction service address.
-- This includes persisted SYSTEM rows. Never install a global chat filter.
function N.invalidReceipt(body)
    if type(body)~="string" or not body:find("[Ss]%d") then return false end
    local normalized=M.Copy.plain(body):gsub("“",'"'):gsub("”",'"'):gsub("'",'"')
    local name=normalized:match('^未找到名为"([^"]+)"的在线玩家。$')
        or normalized:match('^No player named "([^"]+)" is currently playing%.$')
    if name then return M.invalidRoute(name) end
    local fmt=M.clean(ERR_CHAT_PLAYER_NOT_FOUND_S)
    local address=body:match("([Ss]%d+%a+%-?)")
    return type(fmt)=="string" and M.invalidRoute(address) and M.read(string.format,fmt,address)==body
end
function N.key(m)
    if not m.topic and not m.loot and N.invalidReceipt(m.message) then return "无效目标回执" end
    return m.loot or group[m.topic] or m.topic or (category(m)=="roll" and "ROLL" or "系统")
end

function N.mode(key)
    if key=="无效目标回执" then return 0 end
    local mode=M.db.noticeModes[key]
    if mode==0 or mode==1 or mode==2 then return mode end
    return key=="专业" and 0 or 2
end

local function split()
    return {system={},loot={},roll={},items={}}
end
local function put(lists,m)
    local list=lists[category(m)]
    list[#list+1]=m
    if m.loot=="PREVIEW" or m.loot=="LOOT" then
        local items=lists.items
        items[#items+1]=m
    end
end
local function index(messages)
    if N.first==messages[1] and N.last==messages[#messages] and N.byKind then return end
    N.first,N.last=messages[1],messages[#messages]
    N.byKind,N.live,N.latest=split(),split(),nil
    local visible={}
    N.byKind.visible=visible
    for _,m in ipairs(messages) do
        local mode=N.mode(N.key(m))
        if mode>0 then
            put(N.byKind,m)
            visible[#visible+1]=m
            if mode==2 then
                put(N.live,m)
                N.latest=m
            end
        end
    end
end

-- Both indexes point to the original entries. Quiet history is searchable
-- but never appears in the shared strip, loot feed or conversation preview.
function N.messages(t)
    if t.kind~="SYSTEM" then return t.messages end
    index(t.messages)
    return N.byKind.visible
end

function N:list(kind,live)
    index(M.db.threads.SYSTEM.messages)
    return (live and self.live or self.byKind)[kind]
end

function N.sync(t)
    N.byKind=nil
    if not t then return end
    for _,m in ipairs(t.messages) do
        if m.isUnread and N.mode(N.key(m))~=2 then
            m.isUnread=false
            t.unread=math.max(0,t.unread-1)
            if m.notice then t.notices=math.max(0,t.notices-1) end
        end
    end
    index(t.messages)
    local last=N.latest
    t.recent,t.seq=last and last.timestamp,last and last.seq
end

function N.setMode(key,mode)
    if N.mode(key)==mode then return end
    M.db.noticeModes[key]=mode
    N.sync(M.db.threads.SYSTEM)
    for _,c in ipairs(M.Overlay.cards) do
        local e=c.entry
        if e and e.t.kind=="SYSTEM" and not e.preview and N.mode(N.key(e.m))~=2 then
            M.Overlay:remove(c)
        end
    end
    if M.active=="SYSTEM" then
        M.Copy:close()
        M.offset,M.scrollPixels=0,0
    end
    local h=M.NoticeHistory
    if h.kind then
        h.page,h.cache=1,nil
        if h.kind=="audit" then h.snapshot=M.Activity.audit() end
    end
    M.invalidate(true)
end

function N.toggleCrafts()
    N.setMode("专业",N.mode("专业")==0 and 2 or 0)
end

function N.craftButton(parent)
    local b=W.round(W.button(parent,"",N.toggleCrafts),5,W.list)
    b.tip="开关专业制造播报。技能提升和拾取不受影响。「聊天设置 → 消息显示」可选仅记录。"
    function b:refresh()
        local mode=N.mode("专业")
        self.text:SetText(mode==1 and "制造 · 仅记录" or "专业制造 · "..(mode==2 and "开" or "关"))
        W.tint(self.text,mode~=0 and W.mint or W.muted)
        W.color(self,mode~=0 and W.active or W.line)
    end
    return b
end

function N.acknowledge(t,m)
    if not m.isUnread or M.autoCompact or u.dialog:IsShown() or not u.root:IsVisible() then return end
    m.isUnread=false
    t.unread=math.max(0,t.unread-1)
    if m.notice then t.notices=math.max(0,t.notices-1) end
    M.invalidate()
end
