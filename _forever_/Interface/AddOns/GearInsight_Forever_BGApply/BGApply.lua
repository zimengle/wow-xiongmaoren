-- 2027-01-02 战场快速求职（按需加载子插件 GearInsight_Forever_BGApply，登录 0 内存）
--   ① 3 套可持久保存的求职模板（按角色保存）+ 实时 255 字节监测 + 一键插入职业专精 / 军衔 / 无BUFF血量 / 平均装等；
--   ② 实时同步暴雪「寻求组队（集合石）」战场队伍列表，并支持手动一键扫描集合石（C_LFGList.Search），自动识别暗矛群岛 / 战歌 / 阿拉希 / 奥山等活动与人数/玩法标签；
--   ③ 硬件点击合规「一键发送下一队」主按钮：连点原地逐队密语，自动标绿「已发」并 15 分钟防重发，支持单行直发、跳过拉黑、收邀高亮提醒。
--   ⛔ 晚于主插件加载：文件头 ns = _G.GearInsightForever or ns；所有 C_LFGList 字段过 ns.Secret；不注册 ADDON_ACTION_* / CLEU；无 OnUpdate 轮询；绝不改写暴雪框体字段。
local _, ns = ...; ns = _G.GearInsightForever or ns
if ns.BGApply then return end

local L = function(a, b) return ns.L and ns.L(a, b) or a end
local FONT = STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf"

local BGA = {
    CD = 900,          -- 同队长 15 分钟防重发
    SCAN_GAP = 3,      -- 两次主动搜索最短间隔（秒）
    MAX_BYTES = 255,   -- 暴雪密语单条 UTF-8 字节上限
    TPL_COUNT = 3,
    list = {},         -- 解析后的集合石战场队伍（已合并去重）
    pool = {},         -- [key] = { entry, seenAt } 增量合并池（5 分钟有效，下架自动剔除，防暴雪单页截断漏队）
    POOL_TTL = 300,
    stats = { total = 0, bg = 0, kept = 0, delisted = 0, nonBG = 0, noName = 0, secretAct = 0, solo = 0, full = 0 },
    sent = {},         -- [shortKey] = { at = time, leader = fullName }
    skipped = {},      -- [shortKey] = true（本次登录跳过）
    actList = {},      -- 当前扫描到的战场活动名列表
    actFilter = "ALL", -- 活动筛选
    bgCat = nil,       -- 自动识别的集合石「战场」分类 ID
    bgActs = {},       -- [actID] = { name = str, max = num }
    lastScan = nil,
    lastSearch = nil,
    searching = false,
    offset = 0,
    ROWS = 7,
}
ns.BGApply = BGA

local function sec(v) return v ~= nil and ns.Secret and ns.Secret(v) end
local function clean(v) if v == nil or sec(v) then return nil end return v end
local function str(v) v = clean(v); return (type(v) == "string" and v ~= "") and v or nil end
local function num(v) return tonumber(clean(v)) end
local function now() return (GetTime and GetTime()) or 0 end
local function shortName(n)
    if type(n) ~= "string" then return "?" end
    return (n:match("^[^-]+") or n):gsub("^%s+", ""):gsub("%s+$", "")
end
local function normKey(n) return shortName(n):gsub("[A-Z]", string.lower) end
local function say(msg) if msg and ns.Print then ns.Print(msg) end end

local function lfgApi() return type(C_LFGList) == "table" and C_LFGList or nil end
local function lfgFn(name)
    local a = lfgApi()
    local f = a and a[name]
    return type(f) == "function" and f or nil
end
local function tcall(name, ...)
    local f = lfgFn(name)
    if not f then return nil end
    local ok, r = pcall(f, ...)
    r = ok and clean(r) or nil
    return type(r) == "table" and r or nil
end

local CLS_HEX = {
    WARRIOR = "c79c6e", PALADIN = "f58cba", HUNTER = "abd473", ROGUE = "fff569",
    PRIEST  = "ffffff", SHAMAN  = "0070de", MAGE   = "3fc7eb", WARLOCK = "8788ee", DRUID = "ff7d0a",
}
local CLS_ZH = {
    WARRIOR = "战士", PALADIN = "圣骑士", HUNTER = "猎人", ROGUE = "盗贼",
    PRIEST  = "牧师", SHAMAN  = "萨满",   MAGE   = "法师", WARLOCK = "术士", DRUID = "德鲁伊",
}

-- ==================== 存档（按角色保存 3 套模板 + 过滤偏好） ====================
function BGA.DB()
    if type(ns.db) ~= "table" then return { slot = 1, tpls = { "", "", "" }, multiOnly = true, hideFull = true, hideSent = false } end
    if type(ns.db.bgApply) ~= "table" then ns.db.bgApply = {} end
    local d = ns.db.bgApply
    if type(d.tpls) ~= "table" then d.tpls = { "", "", "" } end
    for i = 1, BGA.TPL_COUNT do
        if type(d.tpls[i]) ~= "string" then d.tpls[i] = "" end
    end
    if not d.slot or d.slot < 1 or d.slot > BGA.TPL_COUNT then d.slot = 1 end
    if d.multiOnly == nil then d.multiOnly = true end
    if d.hideFull == nil then d.hideFull = true end
    if d.hideSent == nil then d.hideSent = false end
    return d
end

function BGA.GetText(slot)
    local d = BGA.DB()
    return d.tpls[slot or d.slot] or ""
end

function BGA.SetText(txt, slot)
    local d = BGA.DB()
    d.tpls[slot or d.slot] = tostring(txt or "")
end

-- ==================== 角色原生信息读取（100% 游戏原生数据） ====================
function BGA.PlayerInfo()
    local cls, clsLoc
    if UnitClass then
        local a, b = UnitClass("player")
        clsLoc, cls = str(a), str(b)
    end
    local spec
    if ns.MyMainTree and ns.TalentTrees and ns._ClassKey then
        local ok1, ti = pcall(ns.MyMainTree)
        if ok1 and ti then
            local ok2, trees = pcall(ns.TalentTrees, ns._ClassKey())
            if ok2 and type(trees) == "table" and trees[ti] then
                spec = str(trees[ti].c) or str(trees[ti].n)
            end
        end
    end
    local hp = UnitHealthMax and num(UnitHealthMax("player")) or nil
    local ilvl = ns.ItemLevel and ns.ItemLevel.Average and num(ns.ItemLevel.Average()) or nil
    local rankNum, rankName
    if UnitPVPRank then
        local ok, r = pcall(UnitPVPRank, "player")
        r = ok and num(r) or nil
        if r and r >= 5 then
            rankNum = r - 4 -- 经典/无限：UnitPVPRank 5 = R1，14 = R10，18 = R14
            if GetPVPRankInfo then
                local ok2, rn = pcall(GetPVPRankInfo, r, "player")
                if ok2 then rankName = str(rn) end
            end
        end
    end
    return {
        cls = cls, clsZh = (cls and CLS_ZH[cls]) or clsLoc or "",
        spec = spec, hp = hp, ilvl = ilvl, rankNum = rankNum, rankName = rankName,
    }
end

function BGA.BuildDefaultPitch()
    local p = BGA.PlayerInfo()
    local parts = {}
    if p.spec and p.clsZh ~= "" then
        parts[#parts + 1] = p.spec .. p.clsZh
    elseif p.clsZh ~= "" then
        parts[#parts + 1] = p.clsZh
    end
    if p.rankNum then parts[#parts + 1] = "R" .. p.rankNum end
    if p.ilvl then parts[#parts + 1] = string.format("装等%.1f", p.ilvl) end
    if p.hp and p.hp > 0 then parts[#parts + 1] = string.format("%d血", p.hp) end
    parts[#parts + 1] = "有麦听指挥，有章有大马，全程药水，会集火守点，时间稳定求组"
    return table.concat(parts, "，")
end

-- 清理换行 / 首尾空白，并检查 UTF-8 字节上限
function BGA.SanitizeMsg(raw)
    local s = tostring(raw or ""):gsub("[\r\n]+", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return s, #s
end

-- 安全按 UTF-8 边界截断到 limit 字节内（绝不劈开中文字符）
function BGA.TrimUTF8(s, limit)
    limit = limit or BGA.MAX_BYTES
    if #s <= limit then return s end
    local i = limit
    while i > 0 do
        local b = s:byte(i)
        if b < 128 or b >= 192 then
            if b >= 192 then i = i - 1 end
            break
        end
        i = i - 1
    end
    return s:sub(1, math.max(0, i))
end

-- ==================== 集合石战场分类 & 活动自动识别 ====================
-- ⛔ 必须用完整战场名，绝不用裸「阿拉希 / 奥特兰克」（否则会被 116「任务和地图」里的阿拉希高地 / 奥特兰克山脉误命中！）
local BG_CAT_KWS = { "战场", "戰場", "battleground" }
local BG_ACT_KWS = { "暗矛群岛", "暗矛群島", "战歌峡谷", "戰歌峽谷", "阿拉希盆地", "奥特兰克山谷", "奧特蘭克山谷", "风暴之眼", "風暴之眼",
    "darkspear", "warsong gulch", "arathi basin", "alterac valley", "eye of the storm", "battleground" }
local function hasAnyKw(txt, kws)
    if not txt then return false end
    local lo = txt:gsub("[A-Z]", string.lower)
    for _, kw in ipairs(kws) do
        if txt:find(kw, 1, true) or lo:find(kw, 1, true) then return true end
    end
    return false
end
local function looksLikeBGCat(txt) return hasAnyKw(txt, BG_CAT_KWS) end
local function looksLikeBG(txt) return hasAnyKw(txt, BG_ACT_KWS) end

local function actInfo(actID)
    if not actID then return nil end
    if BGA.bgActs[actID] ~= nil then return BGA.bgActs[actID] or nil end
    local a = tcall("GetActivityInfoTable", actID)
    local nm = a and (str(a.fullName) or str(a.shortName))
    local mx = a and num(a.maxNumPlayers)
    local catId = a and num(a.categoryID)
    if not nm then
        local f = lfgFn("GetActivityFullName")
        if f then local ok, v = pcall(f, actID); if ok then nm = str(v) end end
    end
    if not nm then return nil end
    local explicitMax = (mx and mx > 0) and true or false
    if not explicitMax then
        if nm:find("战歌", 1, true) or nm:find("Warsong", 1, true) then mx = 10
        elseif nm:find("奥特兰克", 1, true) or nm:find("Alterac", 1, true) then mx = 40
        elseif nm:find("暗矛", 1, true) or nm:find("阿拉希", 1, true) or nm:find("Arathi", 1, true) or nm:find("Darkspear", 1, true) then mx = 15
        else mx = 15 end
    end
    local isBG = (BGA.bgCat and catId and catId == BGA.bgCat) or looksLikeBG(nm)
    local rec = { name = nm, max = mx, explicitMax = explicitMax, catId = catId, isBG = isBG }
    BGA.bgActs[actID] = rec
    return rec
end

function BGA.DiscoverBGCategory()
    if BGA.bgCat then return BGA.bgCat end
    local cats = tcall("GetAvailableCategories")
    if not cats then return nil end
    local foundCat
    -- 第 1 轮：优先按分类名精准命中「战场 / Battleground」（绝不被前面「任务和地图」里的地图名抢走）
    for _, cid in ipairs(cats) do
        cid = num(cid)
        if cid then
            local ci = tcall("GetLfgCategoryInfo", cid)
            local cname = ci and str(ci.name)
            if looksLikeBGCat(cname) then foundCat = cid; break end
        end
    end
    -- 第 2 轮兜底：分类名读不到时，按严格战场全名（暗矛群岛/战歌峡谷/阿拉希盆地/奥特兰克山谷）反查
    if not foundCat then
        for _, cid in ipairs(cats) do
            cid = num(cid)
            if cid then
                local acts = tcall("GetAvailableActivities", cid)
                if acts then
                    for _, aid in ipairs(acts) do
                        aid = num(aid)
                        local ai = aid and actInfo(aid)
                        if ai and ai.isBG then foundCat = cid; break end
                    end
                end
                if foundCat then break end
            end
        end
    end
    if foundCat then
        BGA.bgCat = foundCat
        local acts = tcall("GetAvailableActivities", foundCat)
        if acts then
            for _, aid in ipairs(acts) do
                aid = num(aid)
                if aid then
                    local ai = actInfo(aid)
                    if ai then ai.isBG = true end
                end
            end
        end
    end
    return BGA.bgCat
end

local function isSelfName(name)
    if not name then return false end
    local me
    if GetUnitName then local ok, v = pcall(GetUnitName, "player", true); if ok then me = str(v) end end
    if not me and UnitName then local ok, v = pcall(UnitName, "player"); if ok then me = str(v) end end
    return me and normKey(name) == normKey(me) or false
end

local PLAYSTYLE_FALLBACK = {
    [1] = L("标准", "Standard"),
    [2] = L("休闲娱乐", "Casual"),
    [3] = L("认真娱乐", "Serious"),
    [4] = L("仅限专家", "Expert Only"),
}
local function playstyleText(ps, actID)
    ps = num(ps)
    if not ps or ps <= 0 then return nil end
    local f = lfgFn("GetPlaystyleString")
    if f then
        local a = actID and tcall("GetActivityInfoTable", actID)
        local ok, s = pcall(f, ps, a)
        s = ok and str(s) or nil
        if s then return s end
    end
    return PLAYSTYLE_FALLBACK[ps]
end

local function leaderMeta(rid)
    local out = {}
    local t = tcall("GetSearchResultPlayerInfo", rid, 1) or tcall("GetSearchResultLeaderInfo", rid)
    if t then
        out.name = str(t.name) or str(t.leaderName)
        out.cls = str(t.classFilename) or str(t.classFileName)
        out.lv = num(t.level)
    else
        local f = lfgFn("GetSearchResultMemberInfo")
        if f then
            local ok, a, _, c, _, e5 = pcall(f, rid, 1)
            if ok then
                a = clean(a)
                if a == "TANK" or a == "HEALER" or a == "DAMAGER" or a == "NONE" then
                    out.cls = str(c)
                else
                    out.name, out.cls, out.lv = str(a), str(c), num(e5)
                end
            end
        end
    end
    if out.cls and not CLS_HEX[out.cls] then out.cls = nil end
    return out
end

-- 解析单条集合石结果 -> entry, isBG, why（why 用于统计与排障：delisted / self / nonBG / secretAct / noName）
function BGA.ParseResult(id, tNow, forceBG)
    local r = tcall("GetSearchResultInfo", id)
    if not r then return nil, false, "noinfo" end
    local rid = num(r.searchResultID) or id
    if clean(r.isDelisted) then
        local dl = str(r.leaderName)
        return nil, false, "delisted", dl and normKey(dl) or nil
    end
    if clean(r.hasSelf) then return nil, false, "self" end

    local isSecretAct = (r.activityIDs ~= nil and sec(r.activityIDs)) and true or false
    local rawIds, rawOne = clean(r.activityIDs), clean(r.activityID)
    local acts = (type(rawIds) == "table" and rawIds) or (rawOne and { rawOne }) or {}
    local bgNames, bgSet, maxP, firstAct, anyExplicitAct = {}, {}, 0, nil, false
    for _, x in ipairs(acts) do
        local aid = num(x)
        if aid then
            anyExplicitAct = true
            local ai = actInfo(aid)
            if ai and ai.isBG then
                if not firstAct then firstAct = aid end
                if not bgSet[ai.name] then
                    bgSet[ai.name] = true
                    bgNames[#bgNames + 1] = ai.name
                end
                if ai.max > maxP then maxP = ai.max end
            end
        end
    end
    if #bgNames == 0 then
        -- 如果是我们主动搜的战场分类，且该条 activityIDs 是保密表/缺失（并非明确的其他副本活动），不要误丢！
        if forceBG and not anyExplicitAct then
            local fb = L("战场", "Battleground")
            bgNames[1] = fb; bgSet[fb] = true; maxP = 40
        else
            return nil, false, isSecretAct and "secretAct" or "nonBG"
        end
    end

    local m = leaderMeta(rid)
    local leader = str(r.leaderName) or m.name
    if not leader then return nil, true, "noName" end
    if isSelfName(leader) then return nil, true, "self" end

    local cnt = num(r.numMembers)
    if cnt == nil then
        local mc = tcall("GetSearchResultMemberCounts", rid)
        if mc then
            local s, got = 0, false
            for _, k in ipairs({ "TANK", "HEALER", "DAMAGER", "NOROLE" }) do
                local v = num(mc[k])
                if v then s, got = s + v, true end
            end
            if got then cnt = s end
        end
    end
    cnt = cnt or 1
    if maxP <= 0 then maxP = 15 end
    if cnt > maxP then maxP = (cnt > 15) and 40 or cnt end -- 防奥山/大团因默认15上限被误判满员

    local cm, cmSec = nil, nil
    if r.comment ~= nil and sec(r.comment) then cmSec = r.comment else cm = str(r.comment) end
    local title = str(r.name)
    if not cm and title then cm = title end

    return {
        id = rid,
        leader = leader,
        short = shortName(leader),
        key = normKey(leader),
        cls = m.cls,
        lv = m.lv,
        num = cnt,
        max = maxP,
        acts = bgNames,
        actSet = bgSet,
        actTxt = (#bgNames <= 2) and table.concat(bgNames, " / ") or (bgNames[1] .. string.format(" +%d项", #bgNames - 1)),
        playstyle = playstyleText(r.playstyle, firstAct),
        playstyleId = num(r.playstyle),
        age = num(r.age) or 0,
        t = (tNow or now()) - (num(r.age) or 0),
        comment = cm,
        commentSecret = cmSec,
    }, true, nil
end

local retryQueued = false
-- 读取当前集合石搜索结果并增量合并到 BGA.pool（避免暴雪单页截断丢队，下架队伍即时剔除）
function BGA.ReadResults(force)
    BGA.DiscoverBGCategory()
    local g = lfgFn("GetSearchResults")
    if not g then return false, 0 end
    local ok, a, b = pcall(g)
    a, b = ok and clean(a) or nil, ok and clean(b) or nil
    local ids = (type(a) == "table" and a) or (type(b) == "table" and b) or nil
    if not ids then return false, 0 end

    local tNow = now()
    local st = { total = #ids, bg = 0, kept = 0, delisted = 0, nonBG = 0, noName = 0, secretAct = 0, solo = 0, full = 0 }
    local batch = {}
    pcall(function()
        for _, id in ipairs(ids) do
            local okP, e, isBG, why, dlKey = pcall(BGA.ParseResult, id, tNow, force)
            if okP then
                if isBG then st.bg = st.bg + 1 end
                if e then
                    batch[e.key] = e
                elseif why then
                    if why == "delisted" then
                        st.delisted = st.delisted + 1
                        if dlKey and BGA.pool[dlKey] then BGA.pool[dlKey] = nil end
                    elseif st[why] ~= nil then
                        st[why] = st[why] + 1
                    end
                end
            end
        end
    end)
    -- 玩家在暴雪窗口里正在看地下城/团本，没有一条战场时保留上次战场列表不被冲掉
    if not force and st.bg == 0 and #ids > 0 then return false, #BGA.list end

    -- 增量合并进 BGA.pool，并清理超时旧条目（> POOL_TTL）
    for k, e in pairs(batch) do
        BGA.pool[k] = { e = e, seenAt = tNow }
    end
    local out, actSet = {}, {}
    for k, rec in pairs(BGA.pool) do
        if (tNow - (rec.seenAt or 0)) > BGA.POOL_TTL then
            BGA.pool[k] = nil
        else
            local e = rec.e
            out[#out + 1] = e
            for _, an in ipairs(e.acts or {}) do actSet[an] = true end
        end
    end
    st.kept = #out
    BGA.stats = st

    local al = {}
    for an in pairs(actSet) do al[#al + 1] = an end
    table.sort(al)
    BGA.list = out
    BGA.actList = al
    if BGA.actFilter ~= "ALL" and not actSet[BGA.actFilter] then BGA.actFilter = "ALL" end
    BGA.lastScan = tNow
    BGA.searching = false
    BGA.RefreshUI()

    -- 若服务器尚有队长名未加载完（noName > 0），0.6 秒后再轻扫一次把迟到队长补齐
    if st.noName > 0 and not retryQueued and C_Timer and C_Timer.After then
        retryQueued = true
        C_Timer.After(0.6, function()
            retryQueued = false
            if BGA.f and BGA.f:IsShown() then BGA.ReadResults(force) end
        end)
    end
    return true, #out
end

-- 玩家点击「扫描集合石」：先立刻读当前已有结果，再清空残留搜索词并主动发起战场分类搜索
function BGA.Scan(click, clearPool)
    if clearPool then BGA.pool = {}; BGA.list = {} end
    BGA.ReadResults(false)
    if click ~= true then return false, "noclick" end
    local cat = BGA.DiscoverBGCategory()
    local sf = lfgFn("Search")
    if not (sf and cat) then
        BGA.statusHint = L("已同步当前寻求组队列表（可在原生窗口切「战场」点刷新）", "Synced current LFG list")
        BGA.RefreshUI()
        return false, "noapi"
    end
    local t = now()
    if BGA.lastSearch and (t - BGA.lastSearch) < BGA.SCAN_GAP then
        BGA.statusHint = string.format(L("刚扫描过，%d 秒后可再刷新", "Scanned recently (%ds cooldown)"), math.ceil(BGA.SCAN_GAP - (t - BGA.lastSearch)))
        BGA.RefreshUI()
        return false, "gap"
    end
    BGA.lastSearch = t
    BGA.searching = true
    local clr = lfgFn("ClearSearchTextFields")
    if clr then pcall(clr) end
    local ok = pcall(sf, cat) -- ⛔ 1.60.1 实测 Search(cat) 仅传 1 个分类参数
    if not ok then
        BGA.searching = false
        BGA.statusHint = L("主动搜索未就绪，请点原生「寻求组队」右上刷新图标自动同步", "Click Refresh in Group Finder to sync")
        BGA.RefreshUI()
        return false, "err"
    end
    BGA.statusHint = L("正在扫描集合石战场队伍...", "Scanning Group Finder battlegrounds...")
    BGA.RefreshUI()
    return true
end

function BGA.Diag()
    local st = BGA.stats or {}
    local _, _, cut = BGA.FilteredList()
    local acts = {}
    for aid, ai in pairs(BGA.bgActs) do
        if type(ai) == "table" and ai.isBG then acts[#acts + 1] = string.format("%d:%s(%d)", aid, ai.name, ai.max) end
    end
    table.sort(acts)
    say(string.format(L("战场求职诊断：分类=%s · 原始=%d · 战场=%d · 池内=%d · 隐藏(单人=%d/满员=%d/已发=%d) · 异常(缺名=%d/非战场=%d/保密活动=%d/下架=%d)",
        "BGApply diag: cat=%s raw=%d bg=%d pool=%d hidden(solo=%d/full=%d/sent=%d) drop(noName=%d/nonBG=%d/secretAct=%d/delisted=%d)"),
        tostring(BGA.bgCat), st.total or 0, st.bg or 0, #BGA.list, cut.solo or 0, cut.full or 0, cut.sent or 0,
        st.noName or 0, st.nonBG or 0, st.secretAct or 0, st.delisted or 0))
    if #acts > 0 then say(L("已识别战场活动：", "BG activities: ") .. table.concat(acts, ", ")) end
end

-- ==================== 过滤 / 排序 / 防重发判断 ====================
function BGA.IsSent(key)
    local rec = key and BGA.sent[key]
    if not rec then return false, 0 end
    local ago = now() - rec.at
    if ago >= BGA.CD then BGA.sent[key] = nil; return false, 0 end
    return true, ago
end

function BGA.FilteredList()
    local d = BGA.DB()
    local out, unsent = {}, {}
    local cut = { solo = 0, full = 0, sent = 0, skip = 0, act = 0 }
    for _, e in ipairs(BGA.list) do
        local isSent = BGA.IsSent(e.key)
        if BGA.skipped[e.key] then
            cut.skip = cut.skip + 1
        elseif BGA.actFilter ~= "ALL" and not e.actSet[BGA.actFilter] then
            cut.act = cut.act + 1
        elseif d.multiOnly and (e.num or 1) < 2 then
            cut.solo = cut.solo + 1
        elseif d.hideFull and (e.num or 0) >= (e.max or 15) then
            cut.full = cut.full + 1
        elseif d.hideSent and isSent then
            cut.sent = cut.sent + 1
        else
            out[#out + 1] = e
            if not isSent then unsent[#unsent + 1] = e end
        end
    end
    local function cmp(a, b)
        local sa, sb = BGA.IsSent(a.key), BGA.IsSent(b.key)
        if sa ~= sb then return not sa end         -- 未发过的在前
        if (a.num or 0) ~= (b.num or 0) then return (a.num or 0) > (b.num or 0) end -- 人越多越靠前（快满人优先抢坑）
        return (a.t or 0) > (b.t or 0)
    end
    table.sort(out, cmp)
    table.sort(unsent, cmp)
    return out, unsent, cut
end

function BGA.NextTarget()
    local _, unsent = BGA.FilteredList()
    return unsent[1], #unsent
end

-- ==================== 硬件点击合规发送（1 次点击 = 1 条密语） ====================
function BGA.SendTo(e, force)
    if not (e and e.leader) then return false, "notarget" end
    local msg, bytes = BGA.SanitizeMsg(BGA.GetText())
    if msg == "" then
        say(L("请先在上方输入框编辑求职话术（或点「一键生成」）", "Edit your BG pitch first (or click Auto-fill)"))
        return false, "empty"
    end
    if bytes > BGA.MAX_BYTES then
        msg = BGA.TrimUTF8(msg, BGA.MAX_BYTES)
        say(string.format(L("提示：原话术 %d 字节超过上限，已安全截断到 %d 字节发送", "Trimmed pitch to %d bytes"), bytes, #msg))
    end
    if not force then
        local already, ago = BGA.IsSent(e.key)
        if already then
            say(string.format(L("刚在 %d 秒前发给 %s 了（右键该行可强制重发或打开私聊）", "Already whispered %s %ds ago"), math.floor(ago), e.short))
            return false, "cd"
        end
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false, "nosend" end
    local ok, err = pcall(send, msg, "WHISPER", nil, e.leader)
    if not ok then
        say(L("密语发送失败：", "Whisper failed: ") .. tostring(err))
        return false, "err"
    end
    BGA.sent[e.key] = { at = now(), leader = e.leader, short = e.short }
    BGA.statusHint = string.format(L("已发求职给 %s（%d/%d人）", "Sent pitch to %s (%d/%d)"), e.short, e.num or 1, e.max or 15)
    BGA.RefreshUI()
    return true
end

function BGA.SendNext()
    local nxt = BGA.NextTarget()
    if not nxt then
        say(L("当前筛选列表里的战场队长都已发过啦！点「扫描集合石」刷新或「清已发」开始新一轮", "All filtered leaders already whispered!"))
        return false, "done"
    end
    return BGA.SendTo(nxt, false)
end

function BGA.Skip(key)
    if key then BGA.skipped[normKey(key)] = true; BGA.RefreshUI() end
end

function BGA.ClearSent()
    BGA.sent = {}
    BGA.skipped = {}
    BGA.statusHint = L("已清空本轮已发/跳过记录", "Cleared sent/skipped history")
    BGA.RefreshUI()
end

-- ==================== 2026 暗黑磨砂玻璃 Bento 界面 ====================
local function border1px(p, r, g, b, a)
    local t = {}
    local function mk() local x = p:CreateTexture(nil, "OVERLAY"); x:SetColorTexture(r, g, b, a); return x end
    t[1] = mk(); t[1]:SetPoint("TOPLEFT");    t[1]:SetPoint("TOPRIGHT");    t[1]:SetHeight(1)
    t[2] = mk(); t[2]:SetPoint("BOTTOMLEFT"); t[2]:SetPoint("BOTTOMRIGHT"); t[2]:SetHeight(1)
    t[3] = mk(); t[3]:SetPoint("TOPLEFT");    t[3]:SetPoint("BOTTOMLEFT");  t[3]:SetWidth(1)
    t[4] = mk(); t[4]:SetPoint("TOPRIGHT");   t[4]:SetPoint("BOTTOMRIGHT"); t[4]:SetWidth(1)
    return t
end
local function setBorder(t, r, g, b, a)
    if not t then return end
    for i = 1, 4 do t[i]:SetColorTexture(r, g, b, a) end
end
local function makeBtn(parent, txt, w, h, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.095, 0.130, 0.205, 0.94)
    b.bd = border1px(b, 0.52, 0.64, 0.82, 0.34)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(0.55, 0.78, 1.0, 0.12)
    b.tx = b:CreateFontString(nil, "OVERLAY"); b.tx:SetFont(FONT, 10.5, "OUTLINE")
    b.tx:SetPoint("LEFT", 4, 0); b.tx:SetPoint("RIGHT", -4, 0); b.tx:SetJustifyH("CENTER")
    if b.tx.SetWordWrap then b.tx:SetWordWrap(false) end
    b.tx:SetText(txt); b.tx:SetTextColor(0.92, 0.96, 1.00)
    if fn then b:SetScript("OnClick", fn) end
    return b
end

local FW, FH = 446, 566
local function fmtAge(secAgo)
    secAgo = math.max(0, math.floor(secAgo or 0))
    if secAgo < 60 then return secAgo .. "秒前" end
    return math.floor(secAgo / 60) .. "分前"
end

function BGA.BuildUI()
    if BGA.f then return BGA.f end
    local f = CreateFrame("Frame", "GIFBGApplyFrame", UIParent)
    f:SetSize(FW, FH)
    f:SetFrameStrata("DIALOG")
    if f.SetFrameLevel then f:SetFrameLevel(70) end
    f:EnableMouse(true)
    if f.EnableMouseWheel then f:EnableMouseWheel(true) end
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local l, t = self:GetLeft(), self:GetTop()
        if l and t then BGA.DB().pos = { math.floor(l + 0.5), math.floor(t + 0.5) } end
    end)

    -- 暗夜磨砂底板 + 顶部琥珀金辉光
    f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints(); f.bg:SetColorTexture(0.042, 0.056, 0.092, 0.97)
    f.bd = border1px(f, 0.96, 0.72, 0.22, 0.52)
    f.topBar = f:CreateTexture(nil, "OVERLAY"); f.topBar:SetPoint("TOPLEFT", 1, -1); f.topBar:SetPoint("TOPRIGHT", -1, -1); f.topBar:SetHeight(2)
    f.topBar:SetColorTexture(0.98, 0.76, 0.24, 0.96)
    f.topGlow = f:CreateTexture(nil, "ARTWORK"); f.topGlow:SetPoint("TOPLEFT", 1, -3); f.topGlow:SetPoint("TOPRIGHT", -1, -3); f.topGlow:SetHeight(34)
    f.topGlow:SetColorTexture(0.98, 0.72, 0.20, 0.08)

    -- 顶栏：图标 + 标题 + 数量徽章 + 关闭
    f.ic = f:CreateTexture(nil, "OVERLAY"); f.ic:SetSize(18, 18); f.ic:SetPoint("TOPLEFT", 10, -10)
    f.ic:SetTexture("Interface\\Icons\\INV_BannerPVP_02")
    if f.ic.SetTexCoord then f.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

    f.title = f:CreateFontString(nil, "OVERLAY"); f.title:SetFont(FONT, 13, "OUTLINE")
    f.title:SetPoint("LEFT", f.ic, "RIGHT", 6, 0); f.title:SetText(L("战场快速求职", "BG Quick Apply"))
    f.title:SetTextColor(1.00, 0.90, 0.52)

    f.badge = f:CreateFontString(nil, "OVERLAY"); f.badge:SetFont(FONT, 10, "OUTLINE")
    f.badge:SetPoint("LEFT", f.title, "RIGHT", 8, 0); f.badge:SetTextColor(0.56, 0.86, 1.00)

    f.closeBtn = makeBtn(f, "x", 22, 20, function() f:Hide() end)
    f.closeBtn:SetPoint("TOPRIGHT", -8, -8); f.closeBtn.tx:SetTextColor(0.95, 0.56, 0.60)

    -- ========== 模块 1：求职简历编辑器 ==========
    local edCard = CreateFrame("Frame", nil, f)
    edCard:SetSize(FW - 16, 138); edCard:SetPoint("TOPLEFT", 8, -36)
    edCard.bg = edCard:CreateTexture(nil, "BACKGROUND"); edCard.bg:SetAllPoints(); edCard.bg:SetColorTexture(0.066, 0.088, 0.142, 0.94)
    edCard.bd = border1px(edCard, 0.54, 0.66, 0.82, 0.24)
    f.edCard = edCard

    -- 模板切换（3 套）+ 一键生成 + 字节计数器
    f.tplBtns = {}
    for i = 1, BGA.TPL_COUNT do
        local tb = makeBtn(edCard, L("模板", "T") .. i, 48, 20, function()
            if f.edit and f.edit.ClearFocus then f.edit:ClearFocus() end
            BGA.DB().slot = i
            BGA.SyncEditBox()
            BGA.RefreshUI()
        end)
        tb:SetPoint("TOPLEFT", 6 + (i - 1) * 52, -6)
        f.tplBtns[i] = tb
    end

    f.autoBtn = makeBtn(edCard, L("一键生成", "Auto-fill"), 66, 20, function()
        local pitch = BGA.BuildDefaultPitch()
        BGA.SetText(pitch)
        BGA.SyncEditBox()
        BGA.RefreshUI()
    end)
    f.autoBtn:SetPoint("LEFT", f.tplBtns[BGA.TPL_COUNT], "RIGHT", 6, 0)
    f.autoBtn.bg:SetColorTexture(0.09, 0.20, 0.28, 0.96); setBorder(f.autoBtn.bd, 0.26, 0.78, 0.98, 0.65); f.autoBtn.tx:SetTextColor(0.68, 0.94, 1.00)

    f.byteTx = edCard:CreateFontString(nil, "OVERLAY"); f.byteTx:SetFont(FONT, 10, "OUTLINE")
    f.byteTx:SetPoint("TOPRIGHT", -8, -10); f.byteTx:SetJustifyH("RIGHT")

    -- 多行输入框容器
    local ebWrap = CreateFrame("Frame", nil, edCard)
    ebWrap:SetPoint("TOPLEFT", 6, -30); ebWrap:SetPoint("TOPRIGHT", -6, -30); ebWrap:SetHeight(76)
    ebWrap.bg = ebWrap:CreateTexture(nil, "BACKGROUND"); ebWrap.bg:SetAllPoints(); ebWrap.bg:SetColorTexture(0.032, 0.044, 0.072, 0.98)
    ebWrap.bd = border1px(ebWrap, 0.44, 0.56, 0.74, 0.34)

    local sf = CreateFrame("ScrollFrame", nil, ebWrap, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 5, -4); sf:SetPoint("BOTTOMRIGHT", -24, 4)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetMaxLetters(0); eb:SetWidth(FW - 64)
    eb:SetFont(FONT, 11, ""); eb:SetTextColor(0.95, 0.97, 1.00)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnTextChanged", function(self, userInput)
        if userInput then BGA.SetText(self:GetText() or "") end
        BGA.UpdateByteCount()
    end)
    eb:SetScript("OnEditFocusLost", function(self) BGA.SetText(self:GetText() or ""); BGA.UpdateByteCount() end)
    sf:SetScrollChild(eb)
    ebWrap:EnableMouse(true)
    ebWrap:SetScript("OnMouseDown", function() if eb.SetFocus then eb:SetFocus() end end)
    f.edit = eb

    -- 快捷插入芯片条
    local function appendTag(piece)
        if not piece or piece == "" then return end
        local cur = BGA.GetText():gsub("%s+$", "")
        local nxt = (cur == "") and piece or (cur .. "，" .. piece)
        BGA.SetText(nxt)
        BGA.SyncEditBox()
        BGA.UpdateByteCount()
    end
    local tags = {
        { L("+专精", "+Spec"), 50, function() local p = BGA.PlayerInfo(); appendTag((p.spec or "") .. p.clsZh) end },
        { L("+军衔", "+Rank"), 50, function() local p = BGA.PlayerInfo(); appendTag(p.rankNum and ("R" .. p.rankNum) or "R10") end },
        { L("+血量", "+HP"),   50, function() local p = BGA.PlayerInfo(); appendTag(p.hp and (p.hp .. "血") or "7000血") end },
        { L("+装等", "+iLvl"), 50, function() local p = BGA.PlayerInfo(); appendTag(p.ilvl and string.format("装等%.1f", p.ilvl) or "高装等") end },
        { L("+有麦/章/药/大马", "+Mic/Trinket/Pot"), 118, function() appendTag("有麦，有章，全程泰坦药水，大马，会集火稳定") end },
        { L("清空", "Clr"), 42, function() BGA.SetText(""); BGA.SyncEditBox(); BGA.UpdateByteCount() end },
    }
    local txX = 6
    for _, tg in ipairs(tags) do
        local tb = makeBtn(edCard, tg[1], tg[2], 20, tg[3])
        tb:SetPoint("BOTTOMLEFT", txX, 6)
        tb.tx:SetFont(FONT, 9.5, "OUTLINE")
        tb.bg:SetColorTexture(0.08, 0.11, 0.18, 0.92); tb.tx:SetTextColor(0.80, 0.88, 0.98)
        txX = txX + tg[2] + 4
    end

    -- ========== 模块 2：集合石扫描 + 超大「一键发送下一队」主控条 ==========
    f.scanBtn = makeBtn(f, L("扫描集合石", "Scan LFG"), 88, 28, function(_, mb) BGA.Scan(true, mb == "RightButton") end)
    f.scanBtn:SetPoint("TOPLEFT", 8, -180)
    f.scanBtn.bg:SetColorTexture(0.07, 0.19, 0.28, 0.96); setBorder(f.scanBtn.bd, 0.24, 0.76, 0.98, 0.82); f.scanBtn.tx:SetTextColor(0.74, 0.96, 1.00)
    f.scanBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local st = BGA.stats or {}
        local _, _, cut = BGA.FilteredList()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine(L("扫描集合石战场队伍", "Scan Group Finder Battlegrounds"), 0.45, 0.90, 1.00)
        GameTooltip:AddLine(string.format(L("本次读到 %d 条 · 战场池 %d 队（隐藏：单人 %d / 满员 %d）", "Raw %d · BG pool %d (hidden: solo %d / full %d)"),
            st.total or 0, #BGA.list, cut.solo or 0, cut.full or 0), 0.86, 0.92, 0.98)
        GameTooltip:AddLine(L("左键：增量扫描并合并最新队伍 · 右键：清空缓存重新扫", "Left: scan & merge · Right: clear cache & rescan"), 0.36, 0.92, 0.64, true)
        GameTooltip:Show()
    end)
    f.scanBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    f.nextBtn = makeBtn(f, L("一键发送下一队", "Send Next"), FW - 16 - 88 - 54 - 10, 28, function() BGA.SendNext() end)
    f.nextBtn:SetPoint("LEFT", f.scanBtn, "RIGHT", 5, 0)
    f.nextBtn.bg:SetColorTexture(0.24, 0.16, 0.04, 0.98); setBorder(f.nextBtn.bd, 0.98, 0.78, 0.22, 0.92)
    f.nextBtn.tx:SetFont(FONT, 11.5, "OUTLINE"); f.nextBtn.tx:SetTextColor(1.00, 0.90, 0.42)

    f.clrBtn = makeBtn(f, L("清已发", "Reset"), 54, 28, function() BGA.ClearSent() end)
    f.clrBtn:SetPoint("LEFT", f.nextBtn, "RIGHT", 5, 0)
    f.clrBtn.tx:SetTextColor(0.78, 0.84, 0.94)

    -- 筛选开关行（仅多人 / 跳过满员 / 藏已发 / 活动切换）
    local function mkToggle(label, w, getFn, setFn)
        local b = makeBtn(f, label, w, 20, function() setFn(not getFn()); BGA.offset = 0; BGA.RefreshUI() end)
        b.tx:SetFont(FONT, 9.5, "OUTLINE")
        b._get, b._lbl = getFn, label
        return b
    end
    f.fltMulti = mkToggle(L("仅多人队", "2+ Only"), 74, function() return BGA.DB().multiOnly end, function(v) BGA.DB().multiOnly = v end)
    f.fltMulti:SetPoint("TOPLEFT", 8, -214)
    f.fltFull  = mkToggle(L("跳过满员", "Skip Full"), 74, function() return BGA.DB().hideFull end, function(v) BGA.DB().hideFull = v end)
    f.fltFull:SetPoint("LEFT", f.fltMulti, "RIGHT", 4, 0)
    f.fltSent  = mkToggle(L("隐藏已发", "Hide Sent"), 74, function() return BGA.DB().hideSent end, function(v) BGA.DB().hideSent = v end)
    f.fltSent:SetPoint("LEFT", f.fltFull, "RIGHT", 4, 0)

    -- 活动循环筛选按钮（全部战场 -> 暗矛群岛 -> 战歌...）
    f.actBtn = makeBtn(f, L("活动：全部战场", "BG: All"), FW - 16 - 234, 20, function()
        local opts = { "ALL" }
        for _, an in ipairs(BGA.actList) do opts[#opts + 1] = an end
        local idx = 1
        for i, v in ipairs(opts) do if v == BGA.actFilter then idx = i; break end end
        BGA.actFilter = opts[(idx % #opts) + 1]
        BGA.offset = 0
        BGA.RefreshUI()
    end)
    f.actBtn:SetPoint("LEFT", f.fltSent, "RIGHT", 4, 0)
    f.actBtn.tx:SetFont(FONT, 9.5, "OUTLINE")

    -- ========== 模块 3：集合石战场队伍列表（7 行 Bento 卡） ==========
    f.rows = {}
    for i = 1, BGA.ROWS do
        local c = CreateFrame("Button", nil, f)
        c:SetSize(FW - 16, 42)
        c:SetPoint("TOPLEFT", 8, -240 - (i - 1) * 44)
        if c.RegisterForClicks then c:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints(); c.bg:SetColorTexture(0.068, 0.088, 0.140, 0.94)
        c.bd = border1px(c, 0.56, 0.66, 0.80, 0.18)
        c.bar = c:CreateTexture(nil, "OVERLAY"); c.bar:SetWidth(3); c.bar:SetPoint("TOPLEFT", 0, -2); c.bar:SetPoint("BOTTOMLEFT", 0, 2)
        c.hl = c:CreateTexture(nil, "HIGHLIGHT"); c.hl:SetAllPoints(); c.hl:SetColorTexture(0.55, 0.76, 1.00, 0.09)

        c.skipBtn = makeBtn(c, "x", 20, 22, function() if c.entry then BGA.Skip(c.entry.key) end end)
        c.skipBtn:SetPoint("RIGHT", -6, 0); c.skipBtn.tx:SetTextColor(0.70, 0.76, 0.86)

        c.sendBtn = makeBtn(c, L("发送", "Send"), 54, 22, function(_, mb)
            if not c.entry then return end
            if mb == "RightButton" and ChatFrame_SendTell then
                pcall(ChatFrame_SendTell, c.entry.leader)
            else
                BGA.SendTo(c.entry, mb == "RightButton")
            end
        end)
        c.sendBtn:SetPoint("RIGHT", c.skipBtn, "LEFT", -4, 0)

        c.cntTx = c:CreateFontString(nil, "OVERLAY"); c.cntTx:SetFont(FONT, 11, "OUTLINE")
        c.cntTx:SetPoint("RIGHT", c.sendBtn, "LEFT", -8, 0); c.cntTx:SetWidth(46); c.cntTx:SetJustifyH("RIGHT")

        c.nameTx = c:CreateFontString(nil, "OVERLAY"); c.nameTx:SetFont(FONT, 11.5, "OUTLINE")
        c.nameTx:SetPoint("TOPLEFT", 10, -5); c.nameTx:SetPoint("RIGHT", c.cntTx, "LEFT", -6, 0); c.nameTx:SetJustifyH("LEFT")
        if c.nameTx.SetWordWrap then c.nameTx:SetWordWrap(false) end

        c.subTx = c:CreateFontString(nil, "OVERLAY"); c.subTx:SetFont(FONT, 9.5, "")
        c.subTx:SetPoint("BOTTOMLEFT", 10, 5); c.subTx:SetPoint("RIGHT", c.cntTx, "LEFT", -6, 0); c.subTx:SetJustifyH("LEFT")
        if c.subTx.SetWordWrap then c.subTx:SetWordWrap(false) end

        c:SetScript("OnClick", function(_, mb)
            if not c.entry then return end
            if mb == "RightButton" and ChatFrame_SendTell then
                pcall(ChatFrame_SendTell, c.entry.leader)
            else
                BGA.SendTo(c.entry, false)
            end
        end)
        c:SetScript("OnEnter", function(self)
            local e = self.entry
            if not (e and GameTooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(e.short, 1.00, 0.84, 0.25)
            GameTooltip:AddLine(L("活动：", "Activity: ") .. table.concat(e.acts, " / "), 0.72, 0.88, 1.00, true)
            GameTooltip:AddLine(string.format(L("人数：%d / %d%s", "Members: %d / %d%s"), e.num or 1, e.max or 15, e.playstyle and ("  ·  " .. e.playstyle) or ""), 0.86, 0.92, 0.98)
            if e.comment then GameTooltip:AddLine(L("备注：", "Note: ") .. e.comment, 0.78, 0.84, 0.92, true) end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L("左键：一键密语求职 · 右键：打开私聊输入框 · 点 x 跳过", "Left: whisper pitch · Right: open chat · x: skip"), 0.36, 0.92, 0.64, true)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        c:Hide()
        f.rows[i] = c
    end

    f.emptyTx = f:CreateFontString(nil, "OVERLAY"); f.emptyTx:SetFont(FONT, 11, "")
    f.emptyTx:SetPoint("CENTER", 0, -108); f.emptyTx:SetWidth(FW - 48); f.emptyTx:SetJustifyH("CENTER")
    f.emptyTx:SetTextColor(0.62, 0.70, 0.82); f.emptyTx:Hide()

    -- 滚轮翻页
    f:SetScript("OnMouseWheel", function(_, delta)
        local list = BGA.FilteredList()
        local maxOff = math.max(0, #list - BGA.ROWS)
        BGA.offset = math.max(0, math.min(maxOff, BGA.offset - (delta > 0 and 1 or -1)))
        BGA.RefreshUI()
    end)

    -- 底栏状态提示
    f.foot = f:CreateFontString(nil, "OVERLAY"); f.foot:SetFont(FONT, 9.5, "")
    f.foot:SetPoint("BOTTOMLEFT", 10, 7); f.foot:SetPoint("BOTTOMRIGHT", -10, 7); f.foot:SetJustifyH("LEFT")
    f.foot:SetTextColor(0.58, 0.68, 0.80)

    BGA.f = f
    if BGA.GetText() == "" then BGA.SetText(BGA.BuildDefaultPitch()) end
    BGA.SyncEditBox()
    BGA.Place(f)
    f:Hide()
    return f
end

function BGA.SyncEditBox()
    if not (BGA.f and BGA.f.edit) then return end
    BGA.f.edit:SetText(BGA.GetText())
    BGA.UpdateByteCount()
end

function BGA.UpdateByteCount()
    if not (BGA.f and BGA.f.byteTx) then return end
    local _, bytes = BGA.SanitizeMsg(BGA.GetText())
    BGA.f.byteTx:SetText(string.format("%d / %dB", bytes, BGA.MAX_BYTES))
    if bytes > BGA.MAX_BYTES then
        BGA.f.byteTx:SetTextColor(0.98, 0.36, 0.38)
    elseif bytes >= 230 then
        BGA.f.byteTx:SetTextColor(0.98, 0.78, 0.24)
    else
        BGA.f.byteTx:SetTextColor(0.36, 0.90, 0.62)
    end
end

function BGA.Place(f, anchor)
    f:ClearAllPoints()
    local lfg = anchor or (_G.LFGParentFrame and _G.LFGParentFrame:IsShown() and _G.LFGParentFrame)
        or (_G.LFGBrowseFrame and _G.LFGBrowseFrame:IsShown() and _G.LFGBrowseFrame)
    if lfg and lfg.GetRight and UIParent and UIParent.GetWidth then
        local r = lfg:GetRight() or 0
        if r + FW + 16 <= (UIParent:GetWidth() or 1920) then
            f:SetPoint("TOPLEFT", lfg, "TOPRIGHT", 6, 0); return
        else
            f:SetPoint("TOPRIGHT", lfg, "TOPLEFT", -6, 0); return
        end
    end
    local pos = BGA.DB().pos
    if type(pos) == "table" and pos[1] and pos[2] then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 140, 20)
    end
end

function BGA.RefreshUI()
    local f = BGA.f
    if not f then return end
    local d = BGA.DB()
    -- 模板高亮
    for i, tb in ipairs(f.tplBtns) do
        local on = (d.slot == i)
        if on then
            tb.bg:SetColorTexture(0.24, 0.16, 0.04, 0.98); setBorder(tb.bd, 0.98, 0.78, 0.22, 0.90); tb.tx:SetTextColor(1.00, 0.90, 0.44)
        else
            tb.bg:SetColorTexture(0.08, 0.11, 0.18, 0.92); setBorder(tb.bd, 0.50, 0.60, 0.76, 0.26); tb.tx:SetTextColor(0.74, 0.80, 0.90)
        end
    end
    local list, unsent, cut = BGA.FilteredList()
    local maxOff = math.max(0, #list - BGA.ROWS)
    if BGA.offset > maxOff then BGA.offset = maxOff end

    -- 筛选开关样式（直接显示每个筛选项隐藏了多少条，避免以为漏扫）
    local cutMap = { [f.fltMulti] = cut.solo, [f.fltFull] = cut.full, [f.fltSent] = cut.sent }
    for _, b in ipairs({ f.fltMulti, f.fltFull, f.fltSent }) do
        local on = b._get()
        local cn = cutMap[b] or 0
        b.tx:SetText((on and "[v]" or "[ ]") .. b._lbl .. (cn > 0 and ("(" .. cn .. ")") or ""))
        if on then
            b.bg:SetColorTexture(0.08, 0.20, 0.16, 0.94); setBorder(b.bd, 0.26, 0.86, 0.56, 0.75); b.tx:SetTextColor(0.56, 0.96, 0.74)
        else
            b.bg:SetColorTexture(0.07, 0.09, 0.15, 0.92); setBorder(b.bd, 0.48, 0.58, 0.72, 0.26); b.tx:SetTextColor(0.68, 0.74, 0.84)
        end
    end
    f.actBtn.tx:SetText(BGA.actFilter == "ALL" and L("活动：全部战场", "BG: All") or (L("活动：", "BG: ") .. BGA.actFilter))

    local rawN = (BGA.stats and BGA.stats.total) or 0
    f.badge:SetText(rawN > 0 and string.format(L("显示 %d 队 · 待发 %d（源 %d）", "%d teams · %d unsent (raw %d)"), #list, #unsent, rawN)
        or string.format(L("共 %d 队 · 待发 %d 队", "%d teams · %d unsent"), #list, #unsent))
    local nxt = unsent[1]
    if nxt then
        f.nextBtn.tx:SetText(string.format(L("一键发送 -> %s (%d/%d)", "Send -> %s (%d/%d)"), nxt.short, nxt.num or 1, nxt.max or 15))
        f.nextBtn.bg:SetColorTexture(0.26, 0.17, 0.04, 0.98); setBorder(f.nextBtn.bd, 0.98, 0.78, 0.22, 0.95); f.nextBtn.tx:SetTextColor(1.00, 0.90, 0.42)
    else
        f.nextBtn.tx:SetText(#list == 0 and L("先点左侧「扫描集合石」", "Click Scan LFG first") or L("当前队伍已全部发完", "All teams whispered"))
        f.nextBtn.bg:SetColorTexture(0.08, 0.11, 0.18, 0.90); setBorder(f.nextBtn.bd, 0.48, 0.58, 0.72, 0.30); f.nextBtn.tx:SetTextColor(0.66, 0.74, 0.86)
    end

    if #list == 0 then
        for i = 1, BGA.ROWS do f.rows[i]:Hide() end
        f.emptyTx:SetText(L("暂未读到战场队伍\n点左上「扫描集合石」，或在原生「寻求组队」选战场点刷新即可自动同步",
            "No battleground teams yet.\nClick Scan LFG or refresh Battlegrounds in Group Finder."))
        f.emptyTx:Show()
    else
        f.emptyTx:Hide()
        for i = 1, BGA.ROWS do
            local c = f.rows[i]
            local e = list[BGA.offset + i]
            if not e then
                c:Hide()
            else
                c.entry = e
                local isSent, ago = BGA.IsSent(e.key)
                local hex = (e.cls and CLS_HEX[e.cls]) or "f8fafc"
                local psTag = ""
                if e.playstyle then
                    local pHex = (e.playstyle:find("专家", 1, true) or e.playstyle:find("Expert", 1, true)) and "fbbf24"
                        or ((e.playstyle:find("认真", 1, true) or e.playstyle:find("Serious", 1, true)) and "4ade80" or "38bdf8")
                    psTag = string.format("  |cff%s[%s]|r", pHex, e.playstyle)
                end
                c.nameTx:SetText(string.format("|cff%s%s|r%s", hex, e.short, psTag))
                local sub = e.actTxt .. "  ·  " .. fmtAge(now() - (e.t or now()))
                if isSent then
                    sub = "|cff4ade80" .. L("已发", "Sent") .. " " .. fmtAge(ago) .. "|r  ·  " .. sub
                elseif e.comment then
                    sub = sub .. "  ·  " .. e.comment
                end
                c.subTx:SetText(sub)
                c.subTx:SetTextColor(0.66, 0.74, 0.86)

                local ratio = (e.max and e.max > 0) and ((e.num or 1) / e.max) or 0
                c.cntTx:SetText(string.format("%d/%d", e.num or 1, e.max or 15))
                if ratio >= 0.75 then c.cntTx:SetTextColor(1.00, 0.82, 0.28) else c.cntTx:SetTextColor(0.56, 0.86, 1.00) end

                if isSent then
                    c.bar:SetColorTexture(0.24, 0.86, 0.54, 0.90)
                    c.sendBtn.tx:SetText(L("已发", "Sent"))
                    c.sendBtn.bg:SetColorTexture(0.08, 0.22, 0.14, 0.95); setBorder(c.sendBtn.bd, 0.26, 0.84, 0.52, 0.80); c.sendBtn.tx:SetTextColor(0.45, 0.96, 0.66)
                else
                    c.bar:SetColorTexture(0.98, 0.76, 0.24, 0.92)
                    c.sendBtn.tx:SetText(L("发送", "Send"))
                    c.sendBtn.bg:SetColorTexture(0.22, 0.15, 0.04, 0.96); setBorder(c.sendBtn.bd, 0.98, 0.76, 0.22, 0.86); c.sendBtn.tx:SetTextColor(1.00, 0.88, 0.40)
                end
                c:Show()
            end
        end
    end

    local sentCnt = 0
    for k in pairs(BGA.sent) do if BGA.IsSent(k) then sentCnt = sentCnt + 1 end end
    local tail = BGA.statusHint or L("连点顶部金色按钮逐队秒发 · 同队长15分钟防重发", "Click gold button repeatedly to whisper teams one by one")
    if #list > BGA.ROWS then tail = string.format("[%d-%d/%d] ", BGA.offset + 1, math.min(#list, BGA.offset + BGA.ROWS), #list) .. tail end
    if sentCnt > 0 then tail = tail .. string.format(L(" · 本轮已投 %d 队", " · Sent %d"), sentCnt) end
    f.foot:SetText(tail)
    BGA.UpdateByteCount()
end

function BGA.Toggle(anchor)
    local f = BGA.BuildUI()
    if f:IsShown() then f:Hide(); return end
    BGA.Place(f, anchor)
    BGA.ReadResults(false)
    BGA.RefreshUI()
    f:Show()
end

function BGA.Slash(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "scan" or msg == "扫" then
        local f = BGA.BuildUI(); if not f:IsShown() then f:Show() end
        BGA.Scan(true)
    elseif msg == "diag" or msg == "诊断" then
        BGA.Diag()
    elseif msg == "reset" or msg == "清" then
        BGA.ClearSent()
    else
        BGA.Toggle()
    end
end

-- ==================== 事件监听（同步暴雪集合石结果 + 防抖刷新 + 命中入队提醒） ====================
local ev, updQueued = CreateFrame("Frame"), false
for _, e in ipairs({ "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_RESULT_UPDATED", "PARTY_INVITE_REQUEST" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a1)
    if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
        BGA.ReadResults(BGA.searching)
    elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
        if BGA.f and BGA.f:IsShown() and not updQueued then
            if C_Timer and C_Timer.After then
                updQueued = true
                C_Timer.After(0.22, function()
                    updQueued = false
                    if BGA.f and BGA.f:IsShown() then BGA.ReadResults(false) end
                end)
            else
                BGA.ReadResults(false)
            end
        end
    elseif event == "PARTY_INVITE_REQUEST" then
        local inv = str(a1)
        if inv and BGA.IsSent(normKey(inv)) then
            say("|cff4ade80" .. string.format(L("战场求职命中！[%s] 邀请你入队！", "BG Apply Hit! [%s] invited you!"), shortName(inv)) .. "|r")
            if PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK then pcall(PlaySound, SOUNDKIT.READY_CHECK) end
        end
    end
end)
