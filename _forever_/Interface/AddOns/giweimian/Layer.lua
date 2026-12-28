-- giweimian · 识别、通信和事件（基于 GearInsight Forever 1.11.1）
local _, ns = ...

local LY = {}
ns.Layer = LY
local PREFIX = "GIFLY1"
local PUB = "GIForeverLY"
LY.PREFIX, LY.PUB = PREFIX, PUB
LY.EXPIRE = 150
LY.BEAT = 60
LY.MIN_GAP = 2
LY.SEEN_WINDOW = 180
LY.MAX_PEERS = 300
LY.HOLD = 2
LY.BOUNCE = 10
LY.STALE = 180
LY.ORDER_TTL = 1200
local L = ns.L

local function now() return (GetTime and GetTime()) or 0 end
local function wall() return (time and time()) or 0 end
local function secret(v) return ns.Secret(v) end
local function short(n) return type(n) == "string" and (n:match("^([^%-]+)") or n) or nil end
LY.Short = short

LY.ASK_KEYS = { "autoHelp", "autoAccept", "autoLeave" }
LY.ASK_FRESH = 60
LY.GI_GUILD = "gearinsight"
function LY.InGIGuild()
    if not (IsInGuild and IsInGuild()) then return false end
    if not GetGuildInfo then return nil end
    local ok, name = pcall(GetGuildInfo, "player")
    if not ok or type(name) ~= "string" or name == "" or (ns.Secret and ns.Secret(name)) then return nil end
    return name:lower() == LY.GI_GUILD
end

-- 新存档不继承整合包的设置。自动行为和公共频道尚未选择时保持 nil。
function LY.DB() return ns.db.layer end

function LY.InitDB()
    local d = LY.DB()
    if d.on == nil then d.on = true end
    if d.helper == nil then d.helper = true end
    d.officerMax = tonumber(d.officerMax) or 1
    d.helpCount = tonumber(d.helpCount) or 0
    d.order = type(d.order) == "table" and d.order or {}
    d.orderT = type(d.orderT) == "table" and d.orderT or {}
    d.xmap = type(d.xmap) == "table" and d.xmap or {}

    LY.gather, LY.gatherLead = d.gather, d.gatherLead
end

-- 只识别 Creature / Vehicle。比较完整的地图和 zoneUID，四位尾码仅用于显示。
function LY.ParseGUID(guid)
    if secret(guid) or type(guid) ~= "string" then return nil end
    local kind, _, server, inst, zuid, npc, spawn = guid:match("^(%a+)%-(%d+)%-(%d+)%-(%d+)%-(%d+)%-(%d+)%-(%x+)$")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return { kind = kind, server = tonumber(server), inst = tonumber(inst), zuid = tonumber(zuid), npc = tonumber(npc), spawn = spawn }
end

LY.cur = { map = nil, z = nil, conf = 0, npcs = {} }
LY.pend = nil
LY.changes = {}
LY.listeners = {}
LY.seen = {}
LY.names = {}

function LY.OnChange(fn) LY.listeners[#LY.listeners + 1] = fn end
function LY.Dup(text)
    local t = now()
    if LY._flashText == text and t - (LY._flashAt or -99) < 5 then return true end
    LY._flashText, LY._flashAt = text, t
end
function LY.Flash(text, r, g, b, seen)
    if type(text) ~= "string" or text == "" then return end
    if not seen and LY.Dup(text) then return end
    if ns.db and type(ns.db.layer) == "table" and ns.db.layer.flash == false then return end
    local f = _G.UIErrorsFrame
    if f and f.AddMessage then pcall(f.AddMessage, f, text, r or 0.2, g or 1, b or 0.6) end
end

LY.FLASH_SETTLE = 1
local function flashChange(old, new, map)
    local q = LY._flashQ
    if q and q.map == map then q.to = new else q = { map = map, from = old, to = new }; LY._flashQ = q end
    q.n = (q.n or 0) + 1
    local n = q.n
    local function show()
        if LY._flashQ ~= q or q.n ~= n then return end
        LY._flashQ = nil
        if q.from ~= q.to and LY.LayerName then
            LY.Flash(string.format(ns.L("位面已切换：%s → %s", "Layer changed: %s -> %s"), LY.LayerName(map, q.from), LY.LayerName(map, q.to)))
        end
    end
    if C_Timer and C_Timer.After then C_Timer.After(LY.FLASH_SETTLE, show) else show() end
end

local function fire(old, new, map)
    if old and new and old ~= new then flashChange(old, new, map) end
    local c = LY.changes
    c[#c + 1] = { t = now(), wall = wall(), map = map, from = old, to = new }
    while #c > 50 do table.remove(c, 1) end
    for _, fn in ipairs(LY.listeners) do pcall(fn, old, new, map) end
end

local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end

-- 第一次直接认层。切换时等待两个不同单位一致，已知目标层和刚进退队时可快速确认。
function LY.Feed(guid, map, name)
    local g = LY.ParseGUID(guid)
    if not g or not map then return false end
    local cur = LY.cur
    if cur.map ~= map then
        LY.cur = { map = map, z = nil, conf = 0, npcs = {} }; LY.pend = nil; cur = LY.cur
    end
    local seen = LY.seen[g.npc] or {}
    LY.seen[g.npc] = seen
    seen[g.spawn] = now()
    if type(name) == "string" and not secret(name) and name ~= "" then LY.names[g.npc] = name end
    local key = g.npc .. ":" .. tostring(g.spawn)
    if cur.z == nil then
        cur.z, cur.npcs, cur.conf, cur.seenAt = g.zuid, { [key] = true }, 2, now()
        LY.pend = nil
        pcall(LY.XFromWalk, map, g.zuid)
        LY.lastSeen = { m = map, z = g.zuid, at = now() }
        LY.Remember(map, cur.z); fire(nil, cur.z, map)
        return true
    end
    if g.zuid == cur.z then
        cur.npcs[key] = true
        cur.seenAt = now()
        cur.inferred = nil
        LY.pend = nil
        LY.lastSeen = { m = map, z = cur.z, at = now() }
        return false
    end
    local expect = LY.ExpectZ and LY.ExpectZ(map)
    local p = LY.pend
    if not p or p.z ~= g.zuid then p = { z = g.zuid, npcs = {} }; LY.pend = p end
    p.npcs[key], p.at = true, now()
    local fast = LY.fastUntil and now() < LY.fastUntil
    local left = LY.leftZ
    if fast and left and left.m == map and left.z == g.zuid and now() - left.at < LY.BOUNCE then fast = false end
    if expect == g.zuid or fast or (count(p.npcs) >= 2 and now() - (cur.seenAt or 0) >= LY.HOLD) then
        local old = cur.z
        if fast and expect ~= g.zuid then LY.fastUntil = nil end
        LY.leftZ = { m = map, z = old, at = now() }
        LY.cur = { map = map, z = p.z, conf = 2, npcs = p.npcs, seenAt = now() }
        LY.pend = nil
        LY.lastSeen = { m = map, z = p.z, at = now() }
        LY.Remember(map, p.z)
        fire(old, p.z, map)
        return true
    end
    return false
end

function LY.Reset()
    LY.cur = { map = nil, z = nil, conf = 0, npcs = {} }; LY.pend = nil
end

function LY.Mine()
    local c = LY.cur
    if not c.map or not c.z then return c.map, nil, 0 end
    return c.map, c.z, c.conf
end
function LY.Confirmed() return LY.cur.z ~= nil and LY.cur.conf >= 2 end

function LY.Remember(map, z)
    if not map or not z then return end
    local d = LY.DB()
    local o, ot = d.order, d.orderT
    local k = tostring(map)
    o[k] = o[k] or {}
    ot[k] = ot[k] or {}
    local w = wall()
    for _, v in ipairs(o[k]) do if v == z then ot[k][z] = w; return end end
    if #o[k] >= 24 then
        local wi
        for i, v in ipairs(o[k]) do
            local at = ot[k][v] or 0
            if w - at > LY.ORDER_TTL and (not wi or at < (ot[k][o[k][wi]] or 0)) then wi = i end
        end
        if not wi then return end
        ot[k][table.remove(o[k], wi)] = nil
    end
    o[k][#o[k] + 1] = z
    ot[k][z] = w
end
local function rankOf(map, z)
    local curz = (LY.cur.map == map) and LY.cur.z or nil
    local ot, w, ttl = LY.DB().orderT[tostring(map)], wall(), LY.ORDER_TTL
    local live, n = z == curz, (curz and curz < z) and 2 or 1
    if ot then
        for v, at in pairs(ot) do
            if v ~= curz and w - at <= ttl then
                if v == z then live = true elseif v < z then n = n + 1 end
            end
        end
    end
    return live and n or nil
end
LY.Live = rankOf
function LY.Label(map, z)
    if not z then return "?" end
    if not map then return "L?" end
    local n = rankOf(map, z)
    return n and ("L" .. n) or "L?"
end
function LY.Tail(z) return z and string.format("%04d", z % 10000) or "----" end
function LY.LayerNo(map, z)
    local l = LY.Label(map, z)
    return tonumber(l:match("^L(%d+)$"))
end
function LY.LayerName(map, z)
    if not z then return L("某一层", "a layer") end
    return L("层码 ", "code ") .. LY.Tail(z)
end

-- 沿用小球的取色规则，避免新收到的玩家信息改变面板上的颜色。
local layerColors = {
    { 0.30, 0.95, 0.45 }, { 0.35, 0.65, 1.00 }, { 0.75, 0.50, 1.00 },
    { 1.00, 0.62, 0.22 }, { 1.00, 0.45, 0.72 }, { 0.30, 0.90, 0.90 },
}
local unknownColor = { 0.55, 0.55, 0.58 }
function LY.Color(z)
    return z and layerColors[z % 100 % #layerColors + 1] or unknownColor
end
function LY.MapName(map)
    if not map then return "?" end
    if C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, map)
        local nm = ok and type(info) == "table" and info.name
        if type(nm) == "string" and not secret(nm) and nm ~= "" then return nm end
    end
    return tostring(map)
end

function LY.SeenCount(npc)
    local s = LY.seen[npc]
    if not s then return 0 end
    local n, t = 0, now()
    for k, at in pairs(s) do
        if t - at <= LY.SEEN_WINDOW then n = n + 1 else s[k] = nil end
    end
    return n
end

local function inInstance()
    if not IsInInstance then return false end
    local ok, inside = pcall(IsInInstance)
    return ok and inside and true or false
end
LY.InInstance = inInstance
local function inCombat()
    if InCombatLockdown and InCombatLockdown() then return true end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    return false
end
LY.InCombat = inCombat
local function myMap()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or type(m) ~= "number" or secret(m) then return nil end
    if C_Map.GetMapInfo then
        local ok2, info = pcall(C_Map.GetMapInfo, m)
        local t = ok2 and type(info) == "table" and tonumber(info.mapType)
        local cont = (Enum and Enum.UIMapType and Enum.UIMapType.Continent) or 2
        if t and t <= cont then
            if C_Map.GetPlayerMapPosition and C_Map.GetMapInfoAtPosition then
                local okp, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
                local okx, x, y
                if okp and pos then okx, x, y = pcall(pos.GetXY, pos) end
                if okx and type(x) == "number" and type(y) == "number" and not secret(x) and not secret(y) then
                    local oki, zi = pcall(C_Map.GetMapInfoAtPosition, m, x, y)
                    local zt = oki and type(zi) == "table" and tonumber(zi.mapType)
                    if zt and zt > cont and tonumber(zi.mapID) then return tonumber(zi.mapID) end
                end
            end
            return nil
        end
    end
    return m
end
LY.MyMap = myMap

LY.leftInstanceAt = -1e9
LY.XWIN, LY.XTTL, LY.XMIN, LY.XPARTY = 300, 12 * 3600, 2, 30
LY._cont = {}
function LY.Continent(map)
    if type(map) ~= "number" then return nil end
    local c = LY._cont[map]
    if c ~= nil then return c or nil end
    local res = false
    local CT = Enum and Enum.UIMapType and Enum.UIMapType.Continent
    if C_Map and C_Map.GetMapInfo and CT then
        local id, n = map, 0
        while type(id) == "number" and id > 0 and n < 10 do
            local ok, info = pcall(C_Map.GetMapInfo, id)
            if not ok or type(info) ~= "table" then break end
            if info.mapType == CT then res = id; break end
            id, n = info.parentMapID, n + 1
        end
    end
    LY._cont[map] = res
    return res or nil
end
local function xnode(m, z) return tostring(m) .. ":" .. tostring(z) end
local function xpair(a, b) if a < b then return a .. "_" .. b end return b .. "_" .. a end
local function xcount(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end

function LY.XLearn(m1, z1, m2, z2, src)
    if not (m1 and z1 and m2 and z2 and src) or m1 == m2 then return false end
    local d = LY.DB()
    local k = xpair(xnode(m1, z1), xnode(m2, z2))
    local e = d.xmap[k]
    if not e then e = { s = {} }; d.xmap[k] = e end
    e.s[src] = wall(); e.t = wall()
    if src == "self" then
        LY.xMine = LY.xMine or {}
        for i = #LY.xMine, 1, -1 do if LY.xMine[i] == k then table.remove(LY.xMine, i) end end
        table.insert(LY.xMine, 1, k)
        while #LY.xMine > 6 do table.remove(LY.xMine) end
    end
    LY._xg = nil; LY.dirty = true
    return true
end

function LY.XPrune()
    local d, t = LY.DB(), wall()
    for k, e in pairs(d.xmap) do
        for src, at in pairs(e.s or {}) do if t - (at or 0) > LY.XTTL then e.s[src] = nil end end
        if xcount(e.s) == 0 then d.xmap[k] = nil end
    end
    LY._xg = nil
end

local function xgraph()
    if not LY._xgAt or now() - LY._xgAt > 300 then LY.XPrune(); LY._xgAt = now() end
    if LY._xg then return LY._xg end
    local adj = {}
    for k, e in pairs(LY.DB().xmap) do
        if xcount(e.s) >= LY.XMIN then
            local a, b = k:match("^(%d+:%d+)_(%d+:%d+)$")
            if a then
                adj[a] = adj[a] or {}; adj[b] = adj[b] or {}
                adj[a][b] = true; adj[b][a] = true
            end
        end
    end
    LY._xg = adj
    return adj
end

function LY.XOnMap(m, z, target)
    if not (m and z and target) then return nil end
    if m == target then return z end
    local adj, start = xgraph(), xnode(m, z)
    if not adj[start] then return nil end
    local seen, queue, found = { [start] = true }, { start }, nil
    local i = 1
    while queue[i] do
        local cur = queue[i]; i = i + 1
        local cm, cz = cur:match("^(%d+):(%d+)$")
        if tonumber(cm) == target then
            if found and found ~= tonumber(cz) then return nil end
            found = tonumber(cz)
        end
        for nb in pairs(adj[cur] or {}) do
            if not seen[nb] then seen[nb] = true; queue[#queue + 1] = nb end
        end
    end
    return found
end

function LY.XFromWalk(map, z)
    local pv = LY.lastSeen
    if not (pv and pv.m and pv.z and pv.m ~= map) then return false end
    if now() - (pv.at or -1e9) > LY.XWIN then return false end
    if (LY.pewAt or -1e9) >= pv.at or (LY.rosterAt or -1e9) >= pv.at then return false end
    if inCombat() or inInstance() then return false end
    local c1 = LY.Continent(pv.m)
    if not c1 or c1 ~= LY.Continent(map) then return false end
    return LY.XLearn(pv.m, pv.z, map, z, "self")
end

local function inMyGroup(name)
    if not (IsInGroup and IsInGroup()) or type(name) ~= "string" then return false end
    local s = name:gsub("%-.*$", "")
    local first = s:match("^(%S+)")
    local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    local raid = IsInRaid and IsInRaid()
    for i = 1, math.max(n, 4) do
        local u = raid and ("raid" .. i) or ("party" .. i)
        local ok, un = pcall(UnitName, u)
        if ok and type(un) == "string" and not secret(un) then
            local us = un:gsub("%-.*$", "")
            if us == s or us == first or (us:match("^(%S+)") == first) then return true end
        end
    end
    return false
end
LY.InMyGroup = inMyGroup

function LY.XFromParty(p)
    if not (p and p.m and p.z and (p.c or 0) >= 2) or p.inst then return false end
    local m, z = LY.Mine()
    if not (m and z and LY.Confirmed()) or p.m == m then return false end
    if inCombat() or inInstance() then return false end
    local ra = LY.rosterAt or -1e9
    if now() - ra < LY.XPARTY or (p.seen or 0) < ra + 20 then return false end
    if not inMyGroup(p.full or p.name) then return false end
    local c1 = LY.Continent(m)
    if not c1 or c1 ~= LY.Continent(p.m) then return false end
    return LY.XLearn(m, z, p.m, p.z, "self")
end

-- 除了姓名板，也会在更新目标、鼠标指向和进退队时主动读取。
function LY.ReadUnit(unit)
    if not LY.DB().on or inCombat() or inInstance() then return false end
    if not UnitGUID then return false end
    if UnitIsPlayer then
        local okp, isP = pcall(UnitIsPlayer, unit)
        if okp and not secret(isP) and isP then return false end
    end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok then return false end
    local name
    if UnitName then local ok2, n = pcall(UnitName, unit); if ok2 then name = n end end
    return LY.Feed(guid, myMap(), name)
end

LY.PROBE_UNITS = { "target", "mouseover", "focus", "softenemy", "softfriend", "softinteract", "targettarget",
    "party1target", "party2target", "party3target", "party4target" }
function LY.ReadAll()
    if not LY.DB().on or inCombat() or inInstance() then return false end
    local changed = false
    for _, u in ipairs(LY.PROBE_UNITS) do
        local ok, r = pcall(LY.ReadUnit, u)
        if ok and r then changed = true end
    end
    pcall(LY.ScanPlates)
    return changed
end

function LY.ScanPlates()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return 0 end
    if not LY.DB().on or inCombat() or inInstance() then return 0 end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return 0 end
    local n = 0
    for _, p in ipairs(plates) do
        local u = p and (p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit))
        if u then n = n + 1; LY.ReadUnit(u) end
    end
    return n
end

-- ---------- 网络 ----------

-- GIFLY1 与原插件互通。公会、集合口令和按地图划分的公共频道独立处理。
LY.peers = {}
LY.gather = nil
local queue = {}
local lastBeat, lastSend = -1e9, -1e9

local function chanIndex(name)
    if not GetChannelName or not name then return nil end
    local id = tonumber((GetChannelName(name)))
    return (id and id > 0) and id or nil
end
LY.CHAN_WAIT = 10
function LY.ChanReady()
    if not LY.loginAt then return true end
    return now() - LY.loginAt >= LY.CHAN_WAIT
end
LY.CHAN_LIMIT, LY.CHAN_FULL_CD = 18, 600
local function chanList()
    local out = {}
    if GetChannelList then
        local t = { pcall(GetChannelList) }
        if t[1] then for i = 3, #t, 3 do out[#out + 1] = t[i] end; return out end
    end
    if GetChannelName then
        for i = 1, 20 do
            local ok, id, nm = pcall(GetChannelName, i)
            if ok and tonumber(id) and tonumber(id) > 0 then out[#out + 1] = nm or "" end
        end
    end
    return out
end
function LY.ChanCount() return #chanList() end
function LY.ChanUsed(keep)
    local n = 0
    for _, nm in ipairs(chanList()) do
        if not LY.IsOurChannel(nm) or not chanIndex(nm) or (keep and nm == keep) then n = n + 1 end
    end
    return n
end
function LY.ChanRoom()
    if LY.chanFullAt and now() - LY.chanFullAt < LY.CHAN_FULL_CD then return false, "full" end
    local n = LY.ChanUsed(LY.GatherChannel and LY.GatherChannel())
    if n >= LY.CHAN_LIMIT then return false, n end
    return true
end
local function joinChannel(name)
    if not name then return false end
    if chanIndex(name) then return true end
    if not LY.ChanReady() then return false end
    local room, n = LY.ChanRoom()
    if not room then
        if not LY.chanNoted then
            LY.chanNoted = true
            ns.Print(string.format(L("聊天频道快满了（%s/20）：位面频道这次不加（位面照样走公会）", "Channels full (%s/20)"), tostring(n == "full" and 20 or n)))
        end
        return false
    end
    if JoinTemporaryChannel then pcall(JoinTemporaryChannel, name)
    elseif JoinChannelByName then pcall(JoinChannelByName, name) end
    return chanIndex(name) ~= nil
end
LY.pubJoined = nil
LY.pubAlt = {}
local ALT_BACK = 600
local pubPaused
function LY.PubPaused() return pubPaused end
function LY.PubChannel()
    local m = myMap()
    if type(m) ~= "number" then return nil end
    if LY.pubAlt[m] and now() - (LY.pubAlt[-m] or 0) > ALT_BACK then LY.pubAlt[m] = nil end
    return "GIFM" .. m .. (LY.pubAlt[m] and ("x" .. LY.pubAlt[m]) or "")
end
local leftAt = {}
local deferredLeave
local function leave(name, any)
    if not name or not LeaveChannelByName then return end
    if not chanIndex(name) and not (any and now() - (leftAt[name] or -999) > 600) then return end
    if inCombat() then deferredLeave = true; return end
    leftAt[name] = now()
    return pcall(LeaveChannelByName, name)
end
function LY.SyncPub()
    local d = LY.DB()
    local want = (d.on and d.pub and not pubPaused and not inInstance()) and LY.PubChannel() or nil
    local g, stuck = d.on and LY.GatherChannel() or nil, 0
    for _, nm in ipairs(chanList()) do
        if nm ~= want and nm ~= g and LY.IsOurChannel(nm) then
            if leftAt[nm] and now() - leftAt[nm] > 30 then stuck = stuck + 1 end
            leave(nm, true)
        end
    end
    if stuck >= 2 and want and LY.ChanCount() >= 19 then
        pubPaused, want = true, nil
        ns.Print(string.format(L("位面：%d 个旧位面频道（GIFM）服务器不让退，聊天频道快满了，这次登录不再加新的；位面照样走公会", "Layers: %d stale GIFM channels and channel list nearly full, public channel paused"), stuck))
    end
    leave(PUB)
    if LY.pubJoined and LY.pubJoined ~= want then LY.pubAlt[LY.pubJoined] = nil; leave(LY.pubJoined); LY.pubJoined = nil end
    if not want then return false end
    if joinChannel(want) then
        if LY.pubJoined ~= want then LY.Log("频道 已加入 " .. want) end
        LY.pubJoined = want; return true
    end
    return false
end
function LY.SetPub(v)
    pubPaused = nil
    LY.DB().pub = v and true or false
    LY.SyncPub()
    if v then LY.Beat(true) end
    LY.dirty = true
end
LY.PUB = PUB
function LY.GatherChannel() return LY.gather and ("GIFL" .. LY.gather) or nil end
function LY.OnTooMany(msg)
    local err = _G.ERR_TOO_MANY_CHAT_CHANNELS
    if type(msg) ~= "string" or ns.Secret(msg) or type(err) ~= "string" or msg ~= err then return false end
    LY.chanFullAt = now()
    for _, nm in ipairs(chanList()) do if nm ~= LY.pubJoined and LY.IsOurChannel(nm) and leave(nm, true) then LY.Log("频道太多 退旧频道"); return true end end
    local left = leave(LY.pubJoined)
    left = leave(LY.GatherChannel()) or left
    LY.pubJoined = nil
    if left then
        ns.Print(L("聊天频道满了：已退出 位面频道腾位置，10 分钟内不再自动加", "Channel limit: left layer channel"))
    end
    return left
end
function LY.PubMsg(on)
    return on and L("已打开公共频道（每张图一个）：同图其他公会的插件用户也能互相看到层、互相拉", "Public channel on (one per map)")
        or L("已退出公共频道，输入 /giwm pub on 可重新加入。", "Public channel off. Use /giwm pub on to rejoin.")
end
function LY.OnNotice(kind, chan)
    if (kind == "INVALID" or kind == "NOT_ALLOWED_IN_CHANNEL") and LY.IsOurChannel(chan) then
        local a, base = LY.pubAlt, chan:gsub("^%d+%.%s*", "")
        if base ~= LY.PubChannel() then return true end
        local k = base .. "!"
        if not a[k] or kind == "NOT_ALLOWED_IN_CHANNEL" and now() - a[k] >= 30 then
            a[k] = now(); leave(base); LY.pubJoined = nil
            LY.Log("频道 " .. kind .. " 重进 " .. base)
            if C_Timer and C_Timer.After then C_Timer.After(5, LY.SyncPub) end
            return true
        end
        if now() - a[k] < 30 then return true end
        a[k], kind = nil, "NOECHO"
    end
    if (kind == "WRONG_PASSWORD" or kind == "BANNED" or kind == "NOECHO") and LY.IsOurChannel(chan) then
        local m, a = myMap(), LY.pubAlt
        if m and chan:gsub("^%d+%.%s*", ""):upper() == LY.PubChannel():upper() and (a[m] or 0) < 3 then
            a[m], a[-m] = (a[m] or 0) + 1, now()
            LY.Log("频道 " .. kind .. " " .. chan .. " → " .. LY.PubChannel())
            pcall(LY.SyncPub)
        end
        return true
    end
    if kind ~= "YOU_LEFT" or not LY.IsOurChannel(chan) then return false end
    local base = chan:gsub("^%d+%.%s*", "")
    if now() - (leftAt[base] or -99) < 15 then return false end
    if base == LY.GatherChannel() then LY.SetGather(nil); ns.Print(L("已退出集合频道", "Left gather channel")); return true end
    if base ~= LY.pubJoined and base ~= LY.PubChannel() then return false end
    if LY.pubJoined == base then LY.pubJoined = nil end
    if not LY.DB().pub or pubPaused then return false end
    pubPaused = true; LY.dirty = true
    LY.Log("频道已退出 " .. base .. "，公共求助暂停，/giwm pub on 可恢复")
    ns.Print(L("已退出公共频道，这次登录不再自动加入（一直关：/giwm pub off）", "Left public channel (/giwm pub off)"))
    return true
end

function LY.IsOurChannel(name)
    if type(name) ~= "string" or secret(name) then return false end
    local base = name:gsub("^%d+%.%s*", "")
    return base == PUB or base:sub(1, 4) == "GIFL" or base:sub(1, 4) == "GIFM"
end
local function hideOurChannel(_, _, _, _, _, chanStr, _, _, _, _, chanName)
    if LY.IsOurChannel(chanName) or LY.IsOurChannel(chanStr) then return true end
    return false
end
LY._hideOurChannel = hideOurChannel
LY.ChanIndex, LY.JoinChannel = chanIndex, joinChannel

function LY.Queue(dist, msg, first)
    if #msg > 250 then msg = msg:sub(1, 250) end
    if #queue > 40 then table.remove(queue, 1) end
    table.insert(queue, first and 1 or #queue + 1, { dist, msg })
end
LY._queue = queue

local function rawSend(dist, msg)
    -- 第一个返回值供普通消息队列判断是否出队，第二个值区分丢弃和实际提交。
    if not LY.DB().on then return true, "off" end
    local fn = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not fn then return false, "api" end
    local ok, res
    if dist == "GUILD" then
        if not (IsInGuild and IsInGuild()) then return true, "noguild" end
        ok, res = pcall(fn, PREFIX, msg, "GUILD")
    elseif dist == "GATHER" or dist == "PUB" then
        if dist == "PUB" and not (LY.DB().pub and not pubPaused) then return true, "paused" end
        local name = (dist == "PUB") and LY.PubChannel() or LY.GatherChannel()
        if not name then return true, "nochannel" end
        if dist == "PUB" and inInstance() then return true, "instance" end
        if not chanIndex(name) and not LY.ChanReady() then return true, "login" end
        if dist == "PUB" then
            if not LY.SyncPub() then return false, "joining" end
        elseif not joinChannel(name) then return false end
        ok, res = pcall(fn, PREFIX, msg, "CHANNEL", chanIndex(name))
        local a = LY.pubAlt
        if dist == "PUB" and ok then a.res = res end
        if dist == "PUB" and ok and res == 7 then LY.OnNotice("INVALID", name)
        elseif dist == "PUB" and ok and (res == nil or res == true or res == 0) then
            a[name .. "!"] = nil
            if not a[name] then a[name] = now() elseif now() - a[name] > 150 then a[name] = nil; LY.OnNotice("NOECHO", name) end
        end
    elseif dist:sub(1, 8) == "WHISPER:" then
        ok, res = pcall(fn, PREFIX, msg, "WHISPER", dist:sub(9))
    else
        return true
    end
    local success = Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success or 0
    if ok and (res == nil or res == true or res == success) then return true end
    return false, ok and tostring(res) or "error"
end

LY._rawSend = rawSend

LY.fieldHooks = {}
function LY.AddFields(fn) LY.fieldHooks[#LY.fieldHooks + 1] = fn end
function LY.Encode(kind, t)
    if kind == "R" then
        local d = LY.DB()
        t.hn = math.min(999, d.helpCount)
        t.h7 = ns.LayerHop.HelpWeek()
        -- 与 GI LayerCredit 一致，求助报互助开关；心跳才按排队、弹窗和自动邀请判断当前可用性。
        t.hp = d.on and d.helper and 1 or nil
    end
    local parts = { kind }
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v = t[k]
        if v ~= nil and v ~= "" then parts[#parts + 1] = k .. "=" .. tostring(v) end
    end
    return table.concat(parts, "|")
end
function LY.Decode(msg)
    if type(msg) ~= "string" then return nil end
    local kind = msg:match("^(%a)|") or msg:match("^(%a)$")
    if not kind then return nil end
    local t = { kind = kind }
    for k, v in msg:gmatch("|(%w+)=([^|]*)") do t[k] = v end
    return t
end

function LY.Heartbeat(scope)
    local d = LY.DB()
    if not d.on then return end
    local m, z, c = LY.Mine()
    local base = { m = m, z = z, c = c, lv = UnitLevel and UnitLevel("player") or nil }
    if z then
        local cu, ls = LY.cur, LY.lastSeen
        local at = (ls and ls.m == cu.map and ls.z == cu.z and ls.at) or cu.seenAt
        if at then base.za = math.floor(now() - at) end
        if cu.inferred then base.zi = 1 end
    end
    if UnitClass then
        local ok, _, cf = pcall(UnitClass, "player")
        if ok and type(cf) == "string" and not secret(cf) then base.cl = cf end
    end
    if inInstance() then base.m, base.z, base.c, base.i = nil, nil, 0, 1 end
    if IsInGroup and IsInGroup() then base.g = 1 end
    for _, fn in ipairs(LY.fieldHooks) do pcall(fn, base, scope) end
    local mine = {}
    for _, k in ipairs(LY.xMine or {}) do if #mine < 3 and d.xmap[k] and d.xmap[k].s.self then mine[#mine + 1] = k end end
    while #mine > 0 do
        base.x = table.concat(mine, ",")
        if #LY.Encode("H", base) <= 240 then break end
        table.remove(mine); base.x = nil
    end
    return base
end

function LY.Beat(force)
    local t = now()
    if not force and t - lastBeat < LY.MIN_GAP then return end
    lastBeat = t
    local d = LY.DB()
    if not d.on then return end
    if IsInGuild and IsInGuild() then LY.Queue("GUILD", LY.Encode("H", LY.Heartbeat("guild"))) end
    if LY.gather then LY.Queue("GATHER", LY.Encode("H", LY.Heartbeat("gather"))) end
    if d.pub then LY.Queue("PUB", LY.Encode("H", LY.Heartbeat("pub"))) end
end

LY.handlers = {}
function LY.IsMe(name)
    if type(name) ~= "string" or secret(name) then return false end
    local s = name:gsub("%-.*$", "")
    local me = UnitName and UnitName("player")
    if type(me) ~= "string" or secret(me) or me == "" then return false end
    if s == me then return true end
    local full = GetUnitName and select(2, pcall(GetUnitName, "player", false))
    if type(full) == "string" and not secret(full) and full:find(" ", 1, true) then return full:gsub("%-.*$", "") == s end
    return s:sub(1, #me + 1) == me .. " "
end

function LY.Handle(msg, sender, via)
    if not LY.DB().on or (via == "pub" and not LY.DB().pub) then return end
    if type(sender) ~= "string" or secret(sender) or secret(msg) then return end
    local s = short(sender)
    if not s or secret(s) then return end
    if LY.IsMe(s) then if via == "pub" then LY.pubAlt[LY.pubJoined or 0] = nil end return end
    local t = LY.Decode(msg)
    if not t then return end
    if t.kind == "H" then
        local p = LY.peers[s]
        if not p then
            if count(LY.peers) >= LY.MAX_PEERS then return end
            p = { via = {} }; LY.peers[s] = p
        end
        p.name, p.full = s, sender
        p.m, p.z, p.c = tonumber(t.m), tonumber(t.z), tonumber(t.c) or 0
        local za = tonumber(t.za)
        p.zAt = za and (now() - za) or nil
        p.zi = t.zi == "1" or nil
        p.r, p.ld, p.lv, p.hp, p.inst = tonumber(t.r), t.ld == "1", tonumber(t.lv), t.hp == "1", t.i == "1"
        p.cl = (type(t.cl) == "string" and t.cl:match("^%u+$")) and t.cl or nil
        p.ig = t.g == "1"
        p.hc, p.rb = tonumber(t.hc), t.rb == "1"
        if type(t.x) == "string" then
            for a1, b1, a2, b2 in t.x:gmatch("(%d+):(%d+)_(%d+):(%d+)") do
                pcall(LY.XLearn, tonumber(a1), tonumber(b1), tonumber(a2), tonumber(b2), s)
            end
        end
        local pq, pt = p.q or {}, p.t or {}
        for k in pairs(pq) do pq[k] = nil end
        for k in pairs(pt) do pt[k] = nil end
        p.q, p.t = pq, pt
        for q in (t.q or ""):gmatch("(%d+)") do p.q[tonumber(q)] = true end
        for npc, n in (t.t or ""):gmatch("(%d+):(%d+)") do p.t[tonumber(npc)] = tonumber(n) end
        p.seen = now()
        p.via[via] = now()
        if via == "pub" then LY.pubAlt.rx = (LY.pubAlt.rx or 0) + 1 end
        if p.m and p.z then LY.Remember(p.m, p.z) end
        pcall(LY.XFromParty, p)
        LY.dirty = true
    end
    local h = LY.handlers[t.kind]
    if h then pcall(h, t, s, via, sender) end
    if LY.missInv and LY.Recheck then pcall(LY.Recheck, s) end
end

function LY.Prune()
    local t = now()
    for name, p in pairs(LY.peers) do
        if t - (p.seen or 0) > LY.EXPIRE then LY.peers[name] = nil end
    end
end
function LY.Peers(via)
    local out, t = {}, now()
    for name, p in pairs(LY.peers) do
        if t - (p.seen or 0) > LY.EXPIRE then LY.peers[name] = nil
        elseif not via or (p.via[via] and t - p.via[via] <= LY.EXPIRE) then out[#out + 1] = p end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- ---------- 自动接受 ----------
LY.acceptRules = {}
function LY.AddAcceptRule(fn) LY.acceptRules[#LY.acceptRules + 1] = fn end
function LY.AcceptReason(inviter)
    local s = short(inviter)
    if not s or secret(s) then return nil end
    local ask
    for _, fn in ipairs(LY.acceptRules) do
        local ok, why, kind = pcall(fn, s)
        if ok and why then
            if kind == "no" then return nil
            elseif kind == "officer" and LY.DB().autoAccept == nil then ask = ask or why
            elseif kind then return why, kind
            else return why end
        end
    end
    if ask then return nil, nil, ask end
    return nil
end
function LY.Log(line)
    local d = LY.DB()
    d.log = d.log or {}
    local ts = (date and date("%m-%d %H:%M:%S")) or tostring(now())
    if #d.log >= 40 then table.remove(d.log, 1) end
    d.log[#d.log + 1] = ts .. " " .. tostring(line)
end
LY.askQ = {}
local askFrame
function LY.OffHint() return L("（/giwm 位面面板可关）", " (turn off in the Layers panel)") end
local function askShow(key, opts, later)
    if not askFrame then
        local f = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(460, 100); f:SetPoint("TOP", UIParent, "TOP", 0, -170); f:SetFrameStrata("DIALOG")
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            f:SetBackdropColor(0.04, 0.06, 0.1, 0.95); f:SetBackdropBorderColor(1, 0.82, 0.2, 0.9)
        end
        f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.text:SetPoint("TOPLEFT", 12, -12); f.text:SetWidth(410); f.text:SetJustifyH("LEFT")
        f.yes = ns.Button(f, "", 130, 22, function() LY.AskPick(true) end)
        f.yes:SetPoint("BOTTOMLEFT", 12, 28)
        f.no = ns.Button(f, "", 100, 22, function() LY.AskPick(false) end)
        f.no:SetPoint("LEFT", f.yes, "RIGHT", 8, 0)
        f.close = ns.Button(f, "×", 22, 20, function() LY.AskPick(nil) end)
        f.close:SetPoint("TOPRIGHT", -4, -4)
        f.foot = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        f.foot:SetPoint("BOTTOMLEFT", 12, 9); f.foot:SetJustifyH("LEFT")
        f.foot:SetText(L("输入 /giwm 可随时修改设置", "Use /giwm to change this later."))
        askFrame = f
    end
    local t = opts.text or ""
    if later then t = L("刚才：", "Earlier: ") .. t end
    askFrame.key, askFrame.opts = key, opts
    askFrame.text:SetText(ns.EnSafe and ns.EnSafe(t) or t)
    askFrame.yes:SetText(opts.yes or L("以后都这样", "Always"))
    askFrame.no:SetText(opts.no or L("每次问我", "Ask me each time"))
    askFrame:Show()
    LY.Log("问一次 " .. key .. (later and "（脱战 / 排队后补问）" or ""))
end
local function askBusy() return askFrame ~= nil and askFrame.key ~= nil and askFrame:IsShown() end
local function askPush(key, opts)
    for i = #LY.askQ, 1, -1 do if LY.askQ[i].key == key then table.remove(LY.askQ, i) end end
    LY.askQ[#LY.askQ + 1] = { key = key, opts = opts }
end
function LY.AskNext()
    if askBusy() or inCombat() then return false end
    while #LY.askQ > 0 do
        local it = table.remove(LY.askQ, 1)
        if LY.DB()[it.key] == nil then askShow(it.key, it.opts, true); return true end
    end
    return false
end
function LY.AskOnce(key, opts)
    if LY.DB()[key] ~= nil then return nil end
    if askBusy() then
        if askFrame.key == key then return "busy" end
        askPush(key, opts)
        return "queued"
    end
    if inCombat() then askPush(key, opts); return "later" end
    askShow(key, opts, false)
    return "shown"
end
function LY.AskPick(v)
    local f = askFrame
    if not (f and f.key) then return end
    local key, opts = f.key, f.opts or {}
    f.key, f.opts = nil, nil
    f:Hide()
    local cb = opts.onClose
    if v == true then cb = opts.onYes elseif v == false then cb = opts.onNo end
    if v ~= nil then
        LY.DB()[key] = v
        local label = (v == true) and opts.yes or opts.no
        ns.Print(string.format(L("已记住：%s（输入 /giwm 可修改）", "Saved: %s (change it in /giwm)"), tostring(label or "")))
    end
    LY.Log("问一次 " .. key .. " 选=" .. tostring(v))
    if cb then pcall(cb) end

    LY.dirty = true
    LY.AskNext()
end
LY._ask = function() return askFrame end

LY.lastAccept = nil
function LY.AskAccept(inviter, why)
    local s = short(inviter)
    if not s or secret(s) then return nil end
    local LG = ns.LayerGuild
    local r = LG and LG.ranks and LG.ranks[s]
    local role = why
    if r == 0 then role = L("会长", "Guild leader")
    elseif r ~= nil and LG.IsOfficerRank and LG.IsOfficerRank(r) then role = L("官员", "Officer") end
    local at = now()
    return LY.AskOnce("autoAccept", {
        text = string.format(L("%s %s 邀请你组队（换层）。以后会长 / 官员的邀请要自动接受吗？", "%s %s invited you (layer hop). Auto-accept leader / officer invites from now on?"), tostring(role), s),
        yes = L("以后都自动接受", "Always accept"), no = L("每次问我", "Ask me each time"),
        onYes = function()
            if now() - at > LY.ASK_FRESH then return end
            if IsInGroup and IsInGroup() then return end
            if StaticPopup_Visible and not StaticPopup_Visible("PARTY_INVITE") then return end
            LY.OnInvite(inviter)
        end,
    })
end
LY.TENT_KEEP = 1800
function LY.TentHold(inviter)
    local at = tonumber(LY.DB().tentAt)
    if not at or wall() - at > LY.TENT_KEEP then return false end
    local s = short(inviter) or "?"
    if now() - (LY.tentSaid or -99) > 3 then
        LY.tentSaid = now()
        ns.Print("|cffff8040" .. string.format(L("%s 邀请你组队：没自动接受——你刚放了帐篷，进他的队可能把你拉到别的位面，帐篷会留在原层（你看不到也用不了）。确定要走就点邀请框的「接受」", "%s invited you - not auto-accepted: you just placed a tent; joining may move you to another layer and the tent stays behind. Click Accept yourself if you want to go"), s) .. "|r")
    end
    LY.Log("开着帐篷，不自动接 " .. s)
    return true
end

-- 放下帐篷后暂缓自动接受，避免帐篷留在原位面。
local tentSpells = { [1229432] = true, [1229487] = true, [1255248] = true, [1307230] = true, [1325145] = true, [1325147] = true }
local TENT_NO = { "摧毁", "燃烧", "点燃", "传送", "升级", "Destroy", "Burning", "Ignite", "Teleport", "Upgrade" }
local function isTentSpell(id)
    id = tonumber(id)
    if not id or secret(id) then return false end
    if tentSpells[id] then return true end
    local n = C_Spell and C_Spell.GetSpellName and select(2, pcall(C_Spell.GetSpellName, id))
    if type(n) ~= "string" or secret(n) then return false end
    if not (n:find("帐篷", 1, true) or n:find("帳篷", 1, true) or n:find("Tent", 1, true)) then return false end
    for _, w in ipairs(TENT_NO) do if n:find(w, 1, true) then return false end end
    return true
end
local tentEv = CreateFrame("Frame")
tentEv:SetScript("OnEvent", function(_, _, u, _, sid)
    if u == "player" and isTentSpell(sid) then LY.DB().tentAt = wall() end
end)
LY._tentEv = tentEv
function LY.OnInvite(inviter)
    if not LY.DB().on or secret(inviter) then return false end
    LY.noWhy = nil
    local why, kind, ask = LY.AcceptReason(inviter)
    LY.Log("收到邀请 from=" .. tostring(short(inviter)) .. " 自动接受=" .. tostring(why or (ask and "先问一次") or "否") .. (not why and LY.noWhy and (" " .. LY.noWhy) or ""))
    if not why then
        LY.missInv = { who = inviter, t = now() }
        if LY.onMiss then pcall(LY.onMiss, short(inviter)) end
        if ask then LY.AskAccept(inviter, ask) end
        return false
    end
    LY.missInv = nil
    if LY.TentHold(inviter) then return false end
    if not AcceptGroup then return false end
    local ok = pcall(AcceptGroup)
    if ok and StaticPopup_Hide then pcall(StaticPopup_Hide, "PARTY_INVITE") end
    LY.lastAccept = { who = short(inviter), why = why, ok = ok, t = now() }
    if ok then ns.Print(L("已自动接受 ", "Auto-accepted invite from ") .. tostring(short(inviter)) .. L("（" .. why .. "）", " (" .. why .. ")") .. (kind == "officer" and LY.OffHint() or "")) end
    return ok
end

LY.invited = {}
function LY.Invite(name)
    local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not LY.DB().on or not fn or not name then return false end
    local ok, result = pcall(fn, name)
    ok = ok and result ~= false
    LY.Log("发出邀请 to=" .. tostring(short(name)) .. " ok=" .. tostring(ok))
    return ok
end

LY.OnChange(function() LY.Beat(true) end)

-- 只保留本地近 14 天的换层统计。
function LY.Stat(k, n)
    if not date then return end
    local d, td = LY.DB(), date("%Y-%m-%d")
    local st = d.st or {}
    d.st = st
    if not st[td] then
        local cut = date("%Y-%m-%d", wall() - 1123200)
        for x in pairs(st) do if x < cut then st[x] = nil end end
        st[td] = {}
    end
    local b = st[td]
    b[k] = math.max(0, (b[k] or 0) + (n or 1))
end

local ev = CreateFrame("Frame")
LY._ev = ev
function LY.ViaOf(dist, chanName, chanIdx)
    if dist == "GUILD" then return "guild" end
    if dist == "WHISPER" then return "whisper" end
    if dist == "CHANNEL" then
        local nm = type(chanName) == "string" and chanName:lower() or nil
        local g = LY.GatherChannel()
        if g and ((nm and nm:find(g:lower(), 1, true)) or (chanIdx and chanIdx == chanIndex(g))) then return "gather" end
        if (nm and (nm:find("gifm", 1, true) or nm:find(PUB:lower(), 1, true))) or (chanIdx and LY.pubJoined and chanIdx == chanIndex(LY.pubJoined)) then return "pub" end
    end
    return nil
end

ev:SetScript("OnEvent", function(_, e, a1, a2, a3, a4, a5, a6, a7, a8)
    if e == "PLAYER_REGEN_ENABLED" and deferredLeave then
        -- 脱战时按当前地图和开关重新判断，避免退出已经重新需要的频道。
        deferredLeave = nil
        pcall(LY.SyncPub)
    end
    if not LY.DB().on then return end
    if e == "CHAT_MSG_ADDON" then
        if a1 ~= PREFIX then return end
        local via = LY.ViaOf(a3, a8, tonumber(a7))
        if via then pcall(LY.Handle, a2, a4, via) end
    elseif e == "CHAT_MSG_SYSTEM" then pcall(LY.OnTooMany, a1)
    elseif e == "CHAT_MSG_CHANNEL_NOTICE" then pcall(LY.OnNotice, a1, a4)
    elseif e == "NAME_PLATE_UNIT_ADDED" or e == "UPDATE_MOUSEOVER_UNIT" or e == "PLAYER_TARGET_CHANGED" then
        local u = e == "NAME_PLATE_UNIT_ADDED" and a1 or e == "PLAYER_TARGET_CHANGED" and "target" or "mouseover"
        pcall(LY.ReadUnit, u)
    elseif e == "PARTY_INVITE_REQUEST" then pcall(LY.OnInvite, a1)
    elseif e == "PLAYER_REGEN_ENABLED" then
        LY.scanAt = now() + 1
        if #LY.askQ > 0 then
            if C_Timer and C_Timer.After then C_Timer.After(2, function() pcall(LY.AskNext) end) else pcall(LY.AskNext) end
        end
    elseif e == "GROUP_ROSTER_UPDATE" then
        LY.rosterAt = now()
        local inG = IsInGroup and IsInGroup() and true or false
        if inG ~= LY._wasInGroup then
            LY._wasInGroup = inG
            LY.groupAt = inG and now() or nil
            LY.fastUntil = now() + 90
            if C_Timer and C_Timer.After then
                for _, d in ipairs({ 1, 3, 6, 10 }) do
                    C_Timer.After(d, function()
                        pcall(LY.ReadAll)
                        if d == 6 then pcall(LY.Beat, true) end
                    end)
                end
            end
        end
    elseif e == "PLAYER_ENTERING_WORLD" or e == "ZONE_CHANGED_NEW_AREA" then
        if e == "PLAYER_ENTERING_WORLD" then LY.pewAt = now() end
        local wasInst = LY._inInst
        LY._inInst = inInstance()
        if wasInst and not LY._inInst then LY.leftInstanceAt = now() end
        LY.Reset()
        LY.scanAt = now() + 2
        ns.LayerOrb.Update(true)
        if e == "PLAYER_ENTERING_WORLD" and C_Timer and C_Timer.After then
            if a1 == true then LY.loginAt = now() end
            local wait = LY.ChanReady() and 2 or (LY.CHAN_WAIT - (now() - LY.loginAt) + 1)
            C_Timer.After(wait, function() pcall(LY.SyncPub); LY.Beat(true) end)
        else
            LY._pubTok = (LY._pubTok or 0) + 1
            local tok = LY._pubTok
            if C_Timer and C_Timer.After then C_Timer.After(1, function() if LY._pubTok == tok and LY.ChanReady() then pcall(LY.SyncPub) end end) end
            LY.Beat(true)
        end
    end
    if LY.eventHooks[e] then for _, fn in ipairs(LY.eventHooks[e]) do pcall(fn, a1, a2, a3, a4) end end
    LY.dirty = true
end)
LY.eventHooks = {}
function LY.OnEvent(e, fn)
    LY.eventHooks[e] = LY.eventHooks[e] or {}
    table.insert(LY.eventHooks[e], fn)
end

local pumpAcc, scanAcc, uiAcc = 0, 0, 0
LY.tickHooks = {}
function LY.OnTick(fn) LY.tickHooks[#LY.tickHooks + 1] = fn end
local function onUpdate(_, el)
    if not LY.DB().on then return end
    el = el or 0
    pumpAcc, scanAcc, uiAcc = pumpAcc + el, scanAcc + el, uiAcc + el
    if pumpAcc >= 0.2 and #queue > 0 and now() >= lastSend then
        pumpAcc = 0
        local item = queue[1]
        lastSend = now() + 0.2
        if rawSend(item[1], item[2]) then table.remove(queue, 1); LY.sendError = nil
        else
            item.tries = (item.tries or 0) + 1
            LY.sendError = item[1]
            if item.tries >= 3 then table.remove(queue, 1) end
        end
    end
    if LY.scanAt and now() >= LY.scanAt then
        scanAcc, LY.scanAt = 0, nil
        pcall(LY.ReadAll)
    elseif scanAcc >= 2 then
        scanAcc = 0
        pcall(LY.ScanPlates)
    end
    if now() - lastBeat >= LY.BEAT then LY.Beat(true) end
    if uiAcc >= 1 then
        uiAcc = 0
        for _, fn in ipairs(LY.tickHooks) do pcall(fn) end
    end
end

-- 在 PLAYER_LOGIN 后才启用监听，此时存档和全部位面模块都已就绪。
function LY.Start()
    if tentEv.RegisterUnitEvent then pcall(tentEv.RegisterUnitEvent, tentEv, "UNIT_SPELLCAST_SUCCEEDED", "player") end
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, PREFIX) end
    for _, e in ipairs({ "CHAT_MSG_ADDON", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "NAME_PLATE_UNIT_ADDED", "UPDATE_MOUSEOVER_UNIT",
        "PLAYER_TARGET_CHANGED", "PARTY_INVITE_REQUEST", "PLAYER_REGEN_ENABLED", "GUILD_ROSTER_UPDATE", "GROUP_ROSTER_UPDATE", "CHAT_MSG_SYSTEM", "CHAT_MSG_CHANNEL_NOTICE" }) do
        local valid = not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e)
        if valid then pcall(ev.RegisterEvent, ev, e) end
    end
    if ChatFrame_AddMessageEventFilter then
        for _, e in ipairs({ "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE", "CHAT_MSG_CHANNEL" }) do
            pcall(ChatFrame_AddMessageEventFilter, e, hideOurChannel)
        end
    end
    ev:SetScript("OnUpdate", onUpdate)
end

function LY.SetEnabled(on)
    LY.DB().on = on and true or false
    LY.Reset()
    LY.SyncPub()
    if on then
        LY.scanAt = now()
        ns.LayerGuild.ReadRoster()
        LY.ReadAll()
        LY.Beat(true)
    else
        for i = #queue, 1, -1 do queue[i] = nil end
        LY.askQ, LY.peers, LY.lastSeen, LY.missInv = {}, {}, nil, nil
        if askFrame then askFrame.key, askFrame.opts = nil, nil; askFrame:Hide() end
        local hop = ns.LayerHop
        hop.pending, hop.ctx, hop.leaveQ, hop.autoAll = nil, nil, nil, nil
        hop.popups, hop.myInvites, hop.last, hop.lastHop, hop.round = {}, {}, nil, nil, nil
        LY.invited = {}
        local popup = hop._pop()
        if popup then popup:Hide() end
        ns.LayerGuild.UpdateBar()
    end
    ns.LayerOrb.Update(true)
    LY.dirty = true
end
function LY.SetAuto(key, on)
    if key ~= "autoHelp" and key ~= "autoAccept" and key ~= "autoLeave" then return false end
    LY.DB()[key] = on and true or false
    if key == "autoHelp" then
        if on then LY.DB().helper = true else ns.LayerHop.autoAll = nil end
    end
    if askFrame and askFrame.key == key then askFrame.key, askFrame.opts = nil, nil; askFrame:Hide(); LY.AskNext() end
    for i = #LY.askQ, 1, -1 do if LY.askQ[i].key == key then table.remove(LY.askQ, i) end end

    LY.dirty = true
    ns.Print(ns.LayerStats.AutoText(key, on))
    return true
end

function LY.SetGather(code, lead)
    if code then
        code = tostring(code):gsub("[^%w]", ""):sub(1, 12)
        if code == "" then code = nil end
    end
    local old = LY.GatherChannel()
    leave(old)
    LY.gather = code
    LY.gatherLead = (code and lead) and true or false
    LY.DB().gather, LY.DB().gatherLead = code, LY.gatherLead
    if code and LY.DB().on then joinChannel(LY.GatherChannel()); LY.Beat(true) end
    LY.dirty = true
end
