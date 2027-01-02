-- 2027-01-01 BOSS 类型特攻换装高亮提醒（按需加载子插件 GearInsight_Forever_BossGear）
--   选中野兽 / 恶魔 / 亡灵 / 龙类 / 元素 / 人型 / 巨人 / 机械等 BOSS 时：
--   ① 自动扫描背包内所有可穿戴装备（饰品、主副手武器、远程/魔杖、戒指、护甲等），解析绿字「装备：/使用：」中的生物类型加成；
--   ② 匹配当前 BOSS 类型且尚未穿戴时，弹出带呼吸高亮金/翠边框的 2026 暗黑磨砂玻璃提醒卡，按职业职责排序，支持单件换上与「一键全换」；
--   ③ 战斗中自动标记「脱战换」并可一键预约，脱战瞬间自动执行或提示；换装后自动记住原装备，离战/切非匹配目标后提示「一键换回原装」。
--   ⛔ 晚于主插件加载：文件头 ns = _G.GearInsightForever or ns；保密值先过 ns.Secret；不注册战斗记录、无 OnUpdate 轮询；不碰暴雪全局。
local _, ns = ...; ns = _G.GearInsightForever or ns

local BG = {}
ns.BossGear = BG
local L = function(a, b) return ns.L and ns.L(a, b) or a end
local FONT = STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf"

local function sec(v) return v ~= nil and ns.Secret and ns.Secret(v) end
local function clean(v) if v == nil or sec(v) then return nil end return v end
local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b, c = pcall(f, ...)
    if not ok then return nil end
    return clean(a), clean(b), clean(c)
end
local function inCombat() return call(InCombatLockdown) and true or false end

-- ==================== 8 大生物类型映射（简中 / 繁中 / 英文） ====================
local CREATURE_MAP = {
    ["野兽"] = "beast", ["野獸"] = "beast", Beast = "beast", Beasts = "beast",
    ["恶魔"] = "demon", ["惡魔"] = "demon", Demon = "demon", Demons = "demon",
    ["亡灵"] = "undead", ["不死族"] = "undead", Undead = "undead",
    ["龙类"] = "dragonkin", ["龍類"] = "dragonkin", Dragonkin = "dragonkin", Dragon = "dragonkin",
    ["元素生物"] = "elemental", ["元素"] = "elemental", Elemental = "elemental", Elementals = "elemental",
    ["人型生物"] = "humanoid", ["人形生物"] = "humanoid", Humanoid = "humanoid", Humanoids = "humanoid",
    ["巨人"] = "giant", Giant = "giant", Giants = "giant",
    ["机械"] = "mechanical", ["機械"] = "mechanical", Mechanical = "mechanical", Mechanicals = "mechanical",
}
BG.CREATURE_MAP = CREATURE_MAP

-- 类型视觉配置：中文名 / 英文名 / 图标 / RGB 强调色
local TYPE_META = {
    beast      = { zh = "野兽", en = "Beast",      ic = "Interface\\Icons\\Ability_Tracking",              rgb = { 0.96, 0.64, 0.20 } },
    demon      = { zh = "恶魔", en = "Demon",      ic = "Interface\\Icons\\Spell_Shadow_SummonFelHunter",  rgb = { 0.78, 0.42, 0.98 } },
    undead     = { zh = "亡灵", en = "Undead",     ic = "Interface\\Icons\\Spell_Shadow_DarkSummoning",    rgb = { 0.28, 0.88, 0.72 } },
    dragonkin  = { zh = "龙类", en = "Dragonkin",  ic = "Interface\\Icons\\INV_Misc_Head_Dragon_01",       rgb = { 0.98, 0.38, 0.38 } },
    elemental  = { zh = "元素", en = "Elemental",  ic = "Interface\\Icons\\Spell_Frost_SummonWaterElemental", rgb = { 0.24, 0.76, 0.98 } },
    humanoid   = { zh = "人型", en = "Humanoid",   ic = "Interface\\Icons\\Spell_Holy_PrayerOfHealing",    rgb = { 0.96, 0.82, 0.28 } },
    giant      = { zh = "巨人", en = "Giant",      ic = "Interface\\Icons\\Ability_Racial_Avatar",         rgb = { 0.88, 0.62, 0.42 } },
    orc        = { zh = "兽人", en = "Orc",        ic = "Interface\\Icons\\INV_Misc_Head_Orc_01",          rgb = { 0.34, 0.88, 0.44 } },
    mechanical = { zh = "机械", en = "Mechanical", ic = "Interface\\Icons\\Trade_Engineering",             rgb = { 0.64, 0.78, 0.92 } },
}
BG.TYPE_META = TYPE_META

-- 装备位映射：equipLoc → { 主槽位, 副槽位(可选), 中文短名, 英文短名 }
local LOC_SLOT = {
    INVTYPE_HEAD           = { 1,  nil, "头部", "Head" },
    INVTYPE_NECK           = { 2,  nil, "颈部", "Neck" },
    INVTYPE_SHOULDER       = { 3,  nil, "肩部", "Shld" },
    INVTYPE_CHEST          = { 5,  nil, "胸部", "Chest" },
    INVTYPE_ROBE           = { 5,  nil, "胸部", "Chest" },
    INVTYPE_WAIST          = { 6,  nil, "腰部", "Waist" },
    INVTYPE_LEGS           = { 7,  nil, "腿部", "Legs" },
    INVTYPE_FEET           = { 8,  nil, "脚部", "Feet" },
    INVTYPE_WRIST          = { 9,  nil, "手腕", "Wrist" },
    INVTYPE_HAND           = { 10, nil, "手部", "Hands" },
    INVTYPE_FINGER         = { 11, 12,  "戒指", "Ring" },
    INVTYPE_TRINKET        = { 13, 14,  "饰品", "Trinket" },
    INVTYPE_CLOAK          = { 15, nil, "背部", "Back" },
    INVTYPE_WEAPON         = { 16, 17,  "单手", "1H" },
    INVTYPE_2HWEAPON       = { 16, nil, "双手", "2H" },
    INVTYPE_WEAPONMAINHAND = { 16, nil, "主手", "MH" },
    INVTYPE_WEAPONOFFHAND  = { 17, nil, "副手", "OH" },
    INVTYPE_SHIELD         = { 17, nil, "盾牌", "Shield" },
    INVTYPE_HOLDABLE       = { 17, nil, "副手", "Offhand" },
    INVTYPE_RANGED         = { 18, nil, "远程", "Ranged" },
    INVTYPE_RANGEDRIGHT    = { 18, nil, "远程", "Ranged" },
    INVTYPE_THROWN         = { 18, nil, "投掷", "Thrown" },
    INVTYPE_RELIC          = { 18, nil, "圣物", "Relic" },
}
BG.LOC_SLOT = LOC_SLOT

local Q_RGB = {
    [0] = { 0.58, 0.64, 0.72 }, [1] = { 0.89, 0.91, 0.94 }, [2] = { 0.29, 0.87, 0.50 },
    [3] = { 0.22, 0.74, 0.97 }, [4] = { 0.75, 0.52, 0.99 }, [5] = { 0.98, 0.57, 0.24 },
}
local Q_HEX = { [0] = "94a3b8", [1] = "e2e8f0", [2] = "4ade80", [3] = "38bdf8", [4] = "c084fc", [5] = "fb923c" }

-- 已知经典/无限特殊物品补充表（提示词不走通用「对XX」写法时兜底，仅收录无限服当前版本已开放物品）
local KNOWN_ITEMS = {
    [13209]  = { types = { undead = true }, role = "phys",  val = 81, txtZh = "+81 对亡灵攻击强度", txtEn = "+81 AP vs Undead" },
    [19812]  = { types = { undead = true }, role = "spell", val = 48, txtZh = "+48 对亡灵法术伤害", txtEn = "+48 Spell Dmg vs Undead" },
}

-- ==================== 设置与状态 ====================
function BG.DB()
    if type(ns.db) ~= "table" then return {} end
    if type(ns.db.bossGear) ~= "table" then ns.db.bossGear = {} end
    return ns.db.bossGear
end
function BG.On() return not (ns.db and ns.db.bossGearOff == true) end
function BG.SetOn(v)
    ns.db = ns.db or {}
    if v then ns.db.bossGearOff = nil else ns.db.bossGearOff = true end
    if not v then BG.Hide() else BG.OnTarget() end
end
function BG.IncludeElite() return BG.DB().elite == true end
function BG.SetIncludeElite(v) BG.DB().elite = v and true or nil; BG.OnTarget() end
function BG.SoundOn() return BG.DB().sound ~= false end
function BG.SetSoundOn(v) BG.DB().sound = v and true or false end

local function wantRole()
    local cls
    if UnitClass then _, cls = UnitClass("player") end
    cls = clean(cls) or ""
    if cls == "" then return "phys" end
    local p = ("WARRIOR0ROGUE0HUNTER0PALADIN3SHAMAN2DRUID2"):match(cls .. "(%d)")
    if not p then return "spell" end
    if p == "0" then return "phys" end
    local t = ns.MyMainTree and call(ns.MyMainTree)
    return (not t or t == 2 or t == tonumber(p)) and "phys" or "spell"
end

-- ==================== 提示文本解析（全装备通用） ====================
local CN_PAT = {
    { "野兽", "beast" }, { "野獸", "beast" },
    { "恶魔", "demon" }, { "惡魔", "demon" },
    { "亡灵", "undead" }, { "不死族", "undead" },
    { "龙类", "dragonkin" }, { "龍類", "dragonkin" },
    { "元素生物", "elemental" }, { "元素", "elemental" },
    { "人型生物", "humanoid" }, { "人形生物", "humanoid" }, { "人型", "humanoid" }, { "人形", "humanoid" },
    { "巨人", "giant" },
    { "兽人", "orc" }, { "獸人", "orc" },
    { "机械", "mechanical" }, { "機械", "mechanical" },
}
local EN_PAT = {
    { "beast", "beast" }, { "demon", "demon" }, { "undead", "undead" },
    { "dragonkin", "dragonkin" }, { "dragon", "dragonkin" }, { "elemental", "elemental" },
    { "humanoid", "humanoid" }, { "giant", "giant" }, { "orc", "orc" }, { "mechanical", "mechanical" },
}

-- 解析单条装备/使用/附魔说明行 → types(table), role("phys"|"spell"|"any"), val(number), cleanLine
function BG.ParseLine(line)
    if type(line) ~= "string" or line == "" or sec(line) then return nil end
    -- 剔除套装效果、风味引语、需要/限制说明、耐久/价格
    if line:find("套装", 1, true) or line:find("套裝", 1, true) or line:find("^%(") or line:find("^（")
        or line:find("^Set:", 1, false) or line:find('^"') or line:find("^“")
        or line:find("需要", 1, true) or line:find("^Requires") then
        return nil
    end
    local lo = line:gsub("[A-Z]", string.lower)
    local isCn = (line:find("对", 1, true) or line:find("對", 1, true) or line:find("对抗", 1, true) or line:find("屠", 1, true)
        or line:find("附近有", 1, true) or line:find("目标为", 1, true) or line:find("目標為", 1, true)
        or line:find("攻击", 1, true) or line:find("攻擊", 1, true) or line:find("受到", 1, true)
        or line:find("倍", 1, true)) ~= nil
    local isEn = (lo:find("against", 1, true) or lo:find("vs", 1, true) or lo:find("fighting", 1, true)
        or lo:find("damage done to", 1, true) or lo:find("slaying", 1, true) or lo:find("near ", 1, true)
        or lo:find("target is", 1, true) or lo:find("targets are", 1, true) or lo:find("attacking", 1, true)
        or lo:find("take ", 1, true) or lo:find("takes ", 1, true)) ~= nil
    if not isCn and not isEn then return nil end

    -- 必须是增益/伤害/攻强/法伤/暴击/敏捷/力量/智力/触发倍率类描述
    local isStat = line:find("攻击强度", 1, true) or line:find("攻擊強度", 1, true) or line:find("攻强", 1, true)
        or line:find("法术伤害", 1, true) or line:find("法術傷害", 1, true) or line:find("法术强度", 1, true)
        or line:find("伤害", 1, true) or line:find("傷害", 1, true) or line:find("爆击", 1, true) or line:find("暴击", 1, true)
        or line:find("致命一击", 1, true) or line:find("命中", 1, true) or line:find("穿透", 1, true) or line:find("屠", 1, true)
        or line:find("敏捷", 1, true) or line:find("力量", 1, true) or line:find("智力", 1, true)
        or line:find("冷却", 1, true) or line:find("持续", 1, true) or line:find("翻倍", 1, true) or line:find("倍", 1, true)
        or line:find("加成", 1, true) or line:find("触发", 1, true) or line:find("恢復", 1, true)
        or line:find("恢复", 1, true) or line:find("法力", 1, true) or line:find("生命", 1, true)
        or lo:find("attack power", 1, true) or lo:find("spell", 1, true) or lo:find("damage", 1, true)
        or lo:find("critical", 1, true) or lo:find("crit", 1, true) or lo:find("slaying", 1, true)
        or lo:find("agility", 1, true) or lo:find("cooldown", 1, true) or lo:find("double", 1, true)
        or lo:find("triple", 1, true) or lo:find("bonus", 1, true) or lo:find("chance", 1, true) or lo:find("restores", 1, true)
    -- 排除无伤害/无倍率的纯控制行（如「使用：使目标野兽陷入昏迷，持续3秒。」）
    if (line:find("昏迷", 1, true) or lo:find("stun", 1, true)) and not (line:find("倍", 1, true) or line:find("伤害", 1, true) or line:find("傷害", 1, true) or lo:find("double", 1, true) or lo:find("damage", 1, true)) then
        return nil
    end
    if not isStat then return nil end

    local types, any = {}, false
    if isCn then
        for _, p in ipairs(CN_PAT) do
            if line:find(p[1], 1, true) then types[p[2]] = true; any = true end
        end
    end
    if not any and isEn then
        for _, p in ipairs(EN_PAT) do
            if lo:find(p[1], 1, true) then types[p[2]] = true; any = true end
        end
    end
    if not any then return nil end

    local role = "any"
    if line:find("法术", 1, true) or line:find("法術", 1, true) or lo:find("spell", 1, true) then
        role = "spell"
    elseif line:find("攻击强度", 1, true) or line:find("攻擊強度", 1, true) or line:find("攻强", 1, true)
        or line:find("近战", 1, true) or line:find("远程", 1, true) or lo:find("attack power", 1, true) then
        role = "phys"
    end
    local val = tonumber(line:match("([0-9]+)")) or 10
    local cleanTxt = line:gsub("^装备：", ""):gsub("^裝備：", ""):gsub("^Equip:%s*", ""):gsub("。$", "")
    return types, role, val, cleanTxt
end

local function isRedColor(c)
    if type(c) ~= "table" then return false end
    local r, g, b = tonumber(clean(c.r)), tonumber(clean(c.g)), tonumber(clean(c.b))
    return r ~= nil and r > 0.85 and (g or 1) < 0.28 and (b or 1) < 0.28
end
local function isRedRestrict(idx, tx)
    if type(tx) ~= "string" or tx == "" then return false end
    if tx:find("需要", 1, true) or tx:find("职业", 1, true) or tx:find("職業", 1, true)
        or tx:find("种族", 1, true) or tx:find("種族", 1, true)
        or tx:find("Requires", 1, true) or tx:find("Classes:", 1, true) or tx:find("Races:", 1, true) then
        return true
    end
    return idx <= 6
end
local scanTip
local function bagTipLines(bag, slot, link)
    local out = {}
    local TI = rawget(_G, "C_TooltipInfo")
    local d
    if TI and TI.GetBagItem then
        local ok, r = pcall(TI.GetBagItem, bag, slot)
        if ok and type(r) == "table" and type(r.lines) == "table" and #r.lines > 1 then d = r end
    end
    if not d and link and TI and TI.GetHyperlink then
        local ok, r = pcall(TI.GetHyperlink, link)
        if ok and type(r) == "table" and type(r.lines) == "table" and #r.lines > 1 then d = r end
    end
    if d then
        for i, ln in ipairs(d.lines) do
            if i > 1 then
                local tx = clean(ln.leftText)
                local rtx = clean(ln.rightText)
                local badRed = (isRedColor(ln.leftColor) and isRedRestrict(i, tx))
                    or (isRedColor(ln.rightColor) and isRedRestrict(i, rtx))
                out[#out + 1] = { t = tx, red = badRed }
            end
        end
        return out
    end
    if not scanTip then
        local ok, f = pcall(CreateFrame, "GameTooltip", "GIFBossGearScan", nil, "GameTooltipTemplate")
        if ok and f then scanTip = f end
    end
    if not (scanTip and scanTip.SetOwner and scanTip.SetBagItem) then return out end
    scanTip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
    scanTip:ClearLines()
    pcall(scanTip.SetBagItem, scanTip, bag, slot)
    for i = 2, (scanTip:NumLines() or 0) do
        local fs = rawget(_G, "GIFBossGearScanTextLeft" .. i)
        local rfs = rawget(_G, "GIFBossGearScanTextRight" .. i)
        local tx = fs and fs.GetText and clean(fs:GetText())
        local rtx = rfs and rfs.GetText and clean(rfs:GetText())
        local badRed = false
        if fs and fs.GetTextColor then
            local r, g, b = fs:GetTextColor()
            if (r or 0) > 0.85 and (g or 1) < 0.28 and (b or 1) < 0.28 and isRedRestrict(i, tx) then badRed = true end
        end
        if not badRed and rfs and rfs.GetTextColor then
            local r, g, b = rfs:GetTextColor()
            if (r or 0) > 0.85 and (g or 1) < 0.28 and (b or 1) < 0.28 and isRedRestrict(i, rtx) then badRed = true end
        end
        out[#out + 1] = { t = tx, red = badRed }
    end
    scanTip:Hide()
    return out
end

local function itemMeta(linkOrId)
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not fn then return nil end
    local ok, name, link, q, ilvl, reqLv, _, _, _, loc, icon = pcall(fn, linkOrId)
    if not ok then return nil end
    name = clean(name)
    if not name then return nil end
    return {
        name = name, link = clean(link), q = tonumber(clean(q)) or 1,
        ilvl = tonumber(clean(ilvl)) or 0, reqLv = tonumber(clean(reqLv)) or 0,
        loc = clean(loc) or "", icon = clean(icon),
    }
end

local function isUsable(reqLv, hasRedLine)
    -- ⛔ 不调 IsUsableItem：WoW 对无「使用：」的被动饰品/武器/护甲一律返回 false！
    -- 不可穿戴已由 LOC_SLOT + reqLv + 提示红字（职业/护甲/武器熟练度/声望要求）准确过滤。
    if hasRedLine then return false end
    local lv = tonumber(call(UnitLevel, "player")) or 60
    if reqLv and reqLv > lv then return false end
    return true
end

local bagCache = {}
local bagDirty = true

local function scanBagItem(bag, slot, id, link)
    local key = link or tostring(id)
    local cached = bagCache[key]
    if cached ~= nil then return cached ~= false and cached or nil end
    local ii = itemMeta(link or id)
    if not ii or not LOC_SLOT[ii.loc] then
        bagCache[key] = false
        return nil
    end
    local lns = bagTipLines(bag, slot, ii.link or link)
    local hasRed = false
    local mergedTypes, bestRole, bestVal, bestTxt = {}, "any", 0, nil
    local matched = false
    for _, ln in ipairs(lns) do
        if ln.red then
            hasRed = true
        elseif ln.t then
            local ts, rl, vl, tx = BG.ParseLine(ln.t)
            if ts then
                matched = true
                for k in pairs(ts) do mergedTypes[k] = true end
                if (vl or 0) >= bestVal then
                    bestVal, bestRole, bestTxt = vl or 0, rl, tx
                end
            end
        end
    end
    local known = KNOWN_ITEMS[id]
    if known and not matched then
        matched = true
        for k in pairs(known.types) do mergedTypes[k] = true end
        bestRole, bestVal = known.role, known.val
        bestTxt = L(known.txtZh, known.txtEn)
    end
    if not matched and #lns == 0 then
        return nil   -- 提示尚未缓存：不写入负缓存，下次重试
    end
    if not matched or not isUsable(ii.reqLv, hasRed) then
        bagCache[key] = false
        return nil
    end
    local res = {
        id = id, link = ii.link or link, name = ii.name, q = ii.q, ilvl = ii.ilvl,
        loc = ii.loc, slotInfo = LOC_SLOT[ii.loc], icon = ii.icon,
        types = mergedTypes, role = bestRole, val = bestVal, bonusTxt = bestTxt or "",
    }
    bagCache[key] = res
    return res
end

local function wornIds()
    local set = {}
    local getId = GetInventoryItemID
    if not getId then return set end
    for sl = 1, 18 do
        local id = tonumber(call(getId, "player", sl))
        if id then set[id] = sl end
    end
    return set
end

-- 扫描背包内匹配指定生物类型（或 ctype == nil 返回全部特攻装备供测试预览）的未穿戴装备
function BG.ScanBags(ctype)
    if bagDirty then bagDirty = false end
    local C = rawget(_G, "C_Container")
    local nslots = (C and C.GetContainerNumSlots) or GetContainerNumSlots
    local cinfo = (C and C.GetContainerItemInfo) or GetContainerItemInfo
    if not (nslots and cinfo) then return {} end
    local worn = wornIds()
    local role = wantRole()
    local list, seen = {}, {}
    local maxBag = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
    for b = 0, maxBag do
        local n = tonumber(call(nslots, b)) or 0
        for s = 1, n do
            local ok, a, _, _, _, _, _, link, _, _, iid = pcall(cinfo, b, s)
            local id, lk
            if ok and type(a) == "table" then
                id = tonumber(clean(a.itemID))
                lk = clean(a.hyperlink)
            elseif ok then
                lk = clean(link)
                id = tonumber(clean(iid)) or (type(lk) == "string" and tonumber(lk:match("item:(%d+)")))
            end
            if id and not worn[id] and not seen[id] then
                local entry = scanBagItem(b, s, id, lk)
                if entry and (not ctype or entry.types[ctype]) then
                    seen[id] = true
                    local roleMatch = (entry.role == "any" or entry.role == role)
                    list[#list + 1] = {
                        bag = b, slot = s, id = id, link = entry.link, name = entry.name,
                        q = entry.q, ilvl = entry.ilvl, loc = entry.loc, slotInfo = entry.slotInfo,
                        icon = entry.icon, types = entry.types, role = entry.role,
                        roleMatch = roleMatch, val = entry.val, bonusTxt = entry.bonusTxt,
                    }
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.roleMatch ~= b.roleMatch then return a.roleMatch end
        if a.val ~= b.val then return a.val > b.val end
        if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
        return a.id < b.id
    end)
    return list
end

-- ==================== 目标判定 & 槽位选择 & 一键换装 / 战后换回 ====================
function BG.TargetInfo()
    if not (UnitExists and call(UnitExists, "target")) then return nil end
    if UnitIsDeadOrGhost and call(UnitIsDeadOrGhost, "target") then return nil end
    if UnitCanAttack and not call(UnitCanAttack, "player", "target") then return nil end
    if UnitIsPlayer and call(UnitIsPlayer, "target") then return nil end
    local rawType = UnitCreatureType and call(UnitCreatureType, "target")
    local ctype = rawType and CREATURE_MAP[rawType]
    if not ctype then return nil end
    local cls = UnitClassification and call(UnitClassification, "target") or "normal"
    local lv = tonumber(call(UnitLevel, "target")) or 0
    local plv = tonumber(call(UnitLevel, "player")) or 60
    local inInst, instType = false, "none"
    if IsInInstance then
        local ok, i, t = pcall(IsInInstance)
        if ok then inInst, instType = clean(i) and true or false, clean(t) or "none" end
    end
    local isBoss = (cls == "worldboss") or (lv == -1) or (lv >= plv + 3)
        or ((instType == "raid" or instType == "party") and (cls == "elite" or cls == "rareelite") and lv >= plv + 2)
    local isElite = (cls == "elite" or cls == "rareelite")
    if not isBoss and not (BG.IncludeElite() and isElite) then return nil end
    local name = (UnitName and call(UnitName, "target")) or rawType
    local guid = (UnitGUID and call(UnitGUID, "target")) or name
    return { ctype = ctype, rawType = rawType, name = name, guid = guid, isBoss = isBoss, cls = cls, lv = lv }
end

local function pickTargetSlot(entry, alt)
    local si = entry.slotInfo
    if not si then return nil end
    local s1, s2 = si[1], si[2]
    if not s2 then return s1 end
    -- 双槽（饰品 13/14、戒指 11/12、单手武器 16/17）：优先空槽；饰品优先换被动格（或 14）；右键换另一格
    local id1 = GetInventoryItemID and tonumber(call(GetInventoryItemID, "player", s1))
    local id2 = GetInventoryItemID and tonumber(call(GetInventoryItemID, "player", s2))
    local pref = s1
    if not id1 then pref = s1
    elseif not id2 then pref = s2
    elseif s1 == 13 and s2 == 14 then
        local spFn = (C_Item and C_Item.GetItemSpell) or GetItemSpell
        local a1 = spFn and call(spFn, call(GetInventoryItemLink, "player", 13) or id1) ~= nil
        local a2 = spFn and call(spFn, call(GetInventoryItemLink, "player", 14) or id2) ~= nil
        pref = (a2 and not a1) and 13 or 14
    elseif s1 == 11 and s2 == 12 then
        pref = 12
    end
    if alt then return (pref == s1) and s2 or s1 end
    return pref
end
BG.PickSlot = pickTargetSlot

local swapped = {}       -- [slotId] = { origId, origLink, origName, origTex, newId, newName, ctype }
local pendingSwaps = {}  -- [slotId] = entry（战斗中点击预约，脱战自动换）
local dismissedGuid = nil
local lastSoundGuid = nil
BG._swapped = swapped
BG._pending = pendingSwaps

local function findInBags(targetId)
    local C = rawget(_G, "C_Container")
    local nslots = (C and C.GetContainerNumSlots) or GetContainerNumSlots
    local cinfo = (C and C.GetContainerItemInfo) or GetContainerItemInfo
    if not (nslots and cinfo) then return nil end
    local maxBag = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
    for b = 0, maxBag do
        local n = tonumber(call(nslots, b)) or 0
        for s = 1, n do
            local ok, a, _, _, _, _, _, link, _, _, iid = pcall(cinfo, b, s)
            local id = ok and (type(a) == "table" and tonumber(clean(a.itemID))
                or (tonumber(clean(iid)) or (type(clean(link)) == "string" and tonumber(clean(link):match("item:(%d+)")))))
            if id == targetId then return b, s end
        end
    end
    return nil
end

local function doEquipBagSlot(bag, bslot, invSlot)
    local C = rawget(_G, "C_Container")
    local pickup = (C and C.PickupContainerItem) or PickupContainerItem
    if pickup and PickupInventoryItem then
        if ClearCursor then pcall(ClearCursor) end
        pcall(pickup, bag, bslot)
        pcall(PickupInventoryItem, invSlot)
        if ClearCursor then pcall(ClearCursor) end
        return true
    end
    if EquipItemByName then
        local lk = C and C.GetContainerItemLink and call(C.GetContainerItemLink, bag, bslot)
        if lk then pcall(EquipItemByName, lk, invSlot); return true end
    end
    return false
end

function BG.EquipEntry(entry, alt, ctype)
    if not entry then return false end
    local invSlot = pickTargetSlot(entry, alt)
    if not invSlot then return false end
    if inCombat() then
        pendingSwaps[invSlot] = { entry = entry, alt = alt, ctype = ctype }
        if ns.Print then
            ns.Print(string.format(L("战斗中已预约换装：%s（脱战后自动换上）", "Queued swap in combat: %s (auto-equips out of combat)"), entry.link or entry.name))
        end
        BG.RefreshUI()
        return false, "combat"
    end
    local bag, bslot = findInBags(entry.id)
    if not bag then return false, "missing" end
    -- 记录原装备，供战后一键换回
    local origId = GetInventoryItemID and tonumber(call(GetInventoryItemID, "player", invSlot))
    if origId and origId ~= entry.id and not swapped[invSlot] then
        local origLk = GetInventoryItemLink and call(GetInventoryItemLink, "player", invSlot)
        local origTex = GetInventoryItemTexture and call(GetInventoryItemTexture, "player", invSlot)
        local oi = itemMeta(origLk or origId)
        swapped[invSlot] = {
            slot = invSlot, origId = origId, origLink = origLk, origName = (oi and oi.name) or ("#" .. origId),
            origTex = origTex or (oi and oi.icon), newId = entry.id, newName = entry.name, ctype = ctype,
        }
    end
    local ok = doEquipBagSlot(bag, bslot, invSlot)
    pendingSwaps[invSlot] = nil
    if ok then
        if ns.Print then
            ns.Print(string.format(L("已换上特攻装备：%s（%s）", "Equipped boss gear: %s (%s)"), entry.link or entry.name, entry.bonusTxt or ""))
        end
        if C_Timer and C_Timer.After then C_Timer.After(0.15, BG.OnTarget) else BG.OnTarget() end
    end
    return ok
end

function BG.SwapBackSlot(invSlot)
    local rec = swapped[invSlot]
    if not rec then return false end
    if inCombat() then
        if ns.Print then ns.Print(L("战斗中暂无法换装，脱战后再点「换回原装」", "Cannot swap in combat; click Swap Back after combat")) end
        return false, "combat"
    end
    local bag, bslot = findInBags(rec.origId)
    if not bag then
        swapped[invSlot] = nil
        BG.RefreshUI()
        return false, "missing"
    end
    local ok = doEquipBagSlot(bag, bslot, invSlot)
    if ok then
        swapped[invSlot] = nil
        if ns.Print then ns.Print(string.format(L("已换回原装备：%s", "Swapped back: %s"), rec.origLink or rec.origName)) end
        if C_Timer and C_Timer.After then C_Timer.After(0.15, BG.OnTarget) else BG.OnTarget() end
    end
    return ok
end

function BG.SwapBackAll()
    if inCombat() then
        if ns.Print then ns.Print(L("战斗中暂无法换装，脱战后再点「一键换回」", "Cannot swap in combat; click Swap Back after combat")) end
        return 0
    end
    local cnt = 0
    local keys = {}
    for sl in pairs(swapped) do keys[#keys + 1] = sl end
    for _, sl in ipairs(keys) do
        if BG.SwapBackSlot(sl) then cnt = cnt + 1 end
    end
    return cnt
end

function BG.ActiveSwapBacks(curCtype)
    local out = {}
    local worn = wornIds()
    for sl, rec in pairs(swapped) do
        if worn[rec.newId] == sl and (not curCtype or rec.ctype ~= curCtype) then
            if findInBags(rec.origId) then
                out[#out + 1] = rec
            end
        elseif not worn[rec.newId] then
            swapped[sl] = nil
        end
    end
    table.sort(out, function(a, b) return a.slot < b.slot end)
    return out
end

-- ==================== 2026 暗黑磨砂玻璃高亮弹窗 UI ====================
local FW, HEAD_H, CARD_H, CARD_GAP, MAX_CARDS = 332, 30, 42, 4, 4
local uiState = { mode = nil, target = nil, items = {}, backs = {}, preview = false }
BG._state = uiState

local function border1px(f, r, g, b, a)
    local out = {}
    for i = 1, 4 do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetColorTexture(r, g, b, a)
        if i == 1 then t:SetPoint("TOPLEFT"); t:SetPoint("TOPRIGHT"); t:SetHeight(1)
        elseif i == 2 then t:SetPoint("BOTTOMLEFT"); t:SetPoint("BOTTOMRIGHT"); t:SetHeight(1)
        elseif i == 3 then t:SetPoint("TOPLEFT"); t:SetPoint("BOTTOMLEFT"); t:SetWidth(1)
        else t:SetPoint("TOPRIGHT"); t:SetPoint("BOTTOMRIGHT"); t:SetWidth(1) end
        out[i] = t
    end
    return out
end
local function setBorder(bd, r, g, b, a)
    for _, t in ipairs(bd or {}) do t:SetColorTexture(r, g, b, a) end
end
local function gradH(tex, r1, g1, b1, a1, r2, g2, b2, a2)
    tex:SetColorTexture(1, 1, 1, 1)
    if tex.SetGradient and CreateColor then pcall(tex.SetGradient, tex, "HORIZONTAL", CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
    elseif tex.SetGradientAlpha then pcall(tex.SetGradientAlpha, tex, "HORIZONTAL", r1, g1, b1, a1, r2, g2, b2, a2)
    else tex:SetColorTexture(r1, g1, b1, a1) end
end

local function makeChip(parent, txt, w, h, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.08, 0.12, 0.19, 0.94)
    b.bd = border1px(b, 0.52, 0.62, 0.78, 0.45)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 0.88, 0.35, 0.14)
    b.tx = b:CreateFontString(nil, "OVERLAY"); b.tx:SetFont(FONT, 10, "OUTLINE")
    b.tx:SetPoint("CENTER", 0, 0); b.tx:SetText(txt or ""); b.tx:SetTextColor(0.94, 0.96, 1)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    if fn then b:SetScript("OnClick", fn) end
    return b
end

function BG.Build()
    if BG.f then return BG.f end
    local f = CreateFrame("Frame", "GearInsightForeverBossGearFrame", UIParent)
    f:SetSize(FW, HEAD_H + CARD_H + 14)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local l, t = self:GetLeft(), self:GetTop()
        if l and t then BG.DB().pos = { math.floor(l + 0.5), math.floor(t + 0.5) } end
    end)

    -- 暗夜磨砂玻璃底板 + 呼吸高亮外框（原生 AnimationGroup，零 OnUpdate CPU）
    f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints()
    f.bg:SetColorTexture(0.042, 0.056, 0.090, 0.96)
    f.bd = border1px(f, 0.98, 0.80, 0.24, 0.78)

    f.glowFrame = CreateFrame("Frame", nil, f)
    f.glowFrame:SetPoint("TOPLEFT", -2, 2); f.glowFrame:SetPoint("BOTTOMRIGHT", 2, -2)
    f.glowBd = border1px(f.glowFrame, 0.98, 0.82, 0.26, 0.85)
    if f.glowFrame.CreateAnimationGroup then
        local ag = f.glowFrame:CreateAnimationGroup()
        local a1 = ag:CreateAnimation("Alpha"); a1:SetFromAlpha(0.28); a1:SetToAlpha(0.95); a1:SetDuration(0.75); a1:SetOrder(1)
        local a2 = ag:CreateAnimation("Alpha"); a2:SetFromAlpha(0.95); a2:SetToAlpha(0.28); a2:SetDuration(0.75); a2:SetOrder(2)
        ag:SetLooping("REPEAT")
        f.glowAnim = ag
    end

    -- 顶部 2px 强调色辉光线
    f.topBar = f:CreateTexture(nil, "OVERLAY")
    f.topBar:SetPoint("TOPLEFT", 1, -1); f.topBar:SetPoint("TOPRIGHT", -1, -1); f.topBar:SetHeight(2)

    -- 顶栏：类型徽章胶囊 + BOSS 名 + [一键全换] + [×]
    f.pill = CreateFrame("Frame", nil, f)
    f.pill:SetSize(74, 18); f.pill:SetPoint("TOPLEFT", 8, -7)
    f.pillBg = f.pill:CreateTexture(nil, "BACKGROUND"); f.pillBg:SetAllPoints()
    f.pillBd = border1px(f.pill, 0.98, 0.80, 0.24, 0.65)
    f.pillIc = f.pill:CreateTexture(nil, "OVERLAY"); f.pillIc:SetSize(13, 13); f.pillIc:SetPoint("LEFT", 4, 0)
    if f.pillIc.SetTexCoord then f.pillIc:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    f.pillTx = f.pill:CreateFontString(nil, "OVERLAY"); f.pillTx:SetFont(FONT, 10, "OUTLINE")
    f.pillTx:SetPoint("LEFT", f.pillIc, "RIGHT", 3, 0); f.pillTx:SetPoint("RIGHT", -3, 0); f.pillTx:SetJustifyH("LEFT")

    f.closeBtn = makeChip(f, "x", 20, 18, function()
        if uiState.target and uiState.target.guid then dismissedGuid = uiState.target.guid end
        uiState.preview = false
        f:Hide()
    end)
    f.closeBtn:SetPoint("TOPRIGHT", -8, -7)
    f.closeBtn.tx:SetTextColor(0.95, 0.56, 0.60)

    f.allBtn = makeChip(f, L("一键全换", "Swap All"), 62, 18, function()
        if uiState.mode == "back" then
            BG.SwapBackAll()
            return
        end
        local ctype = uiState.target and uiState.target.ctype
        local usedSlots = {}
        for _, e in ipairs(uiState.items or {}) do
            local sl = pickTargetSlot(e, false)
            if sl and usedSlots[sl] and e.slotInfo and e.slotInfo[2] then sl = pickTargetSlot(e, true) end
            if sl and not usedSlots[sl] then
                usedSlots[sl] = true
                BG.EquipEntry(e, sl ~= pickTargetSlot(e, false), ctype)
            end
        end
    end)
    f.allBtn:SetPoint("RIGHT", f.closeBtn, "LEFT", -5, 0)
    f.allBtn.bg:SetColorTexture(0.18, 0.13, 0.04, 0.96)
    setBorder(f.allBtn.bd, 0.98, 0.78, 0.22, 0.85)
    f.allBtn.tx:SetTextColor(1.00, 0.88, 0.36)

    f.title = f:CreateFontString(nil, "OVERLAY"); f.title:SetFont(FONT, 12, "OUTLINE")
    f.title:SetPoint("LEFT", f.pill, "RIGHT", 7, 0); f.title:SetPoint("RIGHT", f.allBtn, "LEFT", -6, 0)
    f.title:SetJustifyH("LEFT")
    if f.title.SetWordWrap then f.title:SetWordWrap(false) end

    -- 卡片池（最多 4 张，按命中数动态显隐与伸缩）
    f.cards = {}
    for i = 1, MAX_CARDS do
        local c = CreateFrame("Button", nil, f)
        c:SetSize(FW - 16, CARD_H)
        c:SetPoint("TOPLEFT", 8, -(HEAD_H + 4 + (i - 1) * (CARD_H + CARD_GAP)))
        if c.RegisterForClicks then c:RegisterForClicks("LeftButtonUp", "RightButtonUp") end

        c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints()
        c.bg:SetColorTexture(0.064, 0.088, 0.138, 0.94)
        c.wash = c:CreateTexture(nil, "BACKGROUND", nil, 1)
        c.wash:SetPoint("TOPLEFT", 3, -1); c.wash:SetPoint("BOTTOMLEFT", 3, 1); c.wash:SetWidth(190)
        c.bd = border1px(c, 0.58, 0.66, 0.78, 0.18)
        c.bar = c:CreateTexture(nil, "OVERLAY"); c.bar:SetWidth(3)
        c.bar:SetPoint("TOPLEFT", 0, -1); c.bar:SetPoint("BOTTOMLEFT", 0, 1)
        c.hl = c:CreateTexture(nil, "HIGHLIGHT"); c.hl:SetAllPoints(); c.hl:SetColorTexture(0.55, 0.72, 0.98, 0.10)

        c.icBg = c:CreateTexture(nil, "ARTWORK"); c.icBg:SetSize(32, 32); c.icBg:SetPoint("LEFT", 7, 0)
        c.ic = c:CreateTexture(nil, "OVERLAY"); c.ic:SetSize(30, 30); c.ic:SetPoint("CENTER", c.icBg)
        if c.ic.SetTexCoord then c.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

        c.actBtn = makeChip(c, L("换上", "Equip"), 52, 22, function(_, mb)
            if c.backRec then
                BG.SwapBackSlot(c.backRec.slot)
            elseif c.entry then
                BG.EquipEntry(c.entry, mb == "RightButton", uiState.target and uiState.target.ctype)
            end
        end)
        c.actBtn:SetPoint("RIGHT", -7, 0)

        c.nameTx = c:CreateFontString(nil, "OVERLAY"); c.nameTx:SetFont(FONT, 12, "OUTLINE")
        c.nameTx:SetPoint("TOPLEFT", 45, -5); c.nameTx:SetPoint("RIGHT", c.actBtn, "LEFT", -6, 0)
        c.nameTx:SetJustifyH("LEFT")
        if c.nameTx.SetWordWrap then c.nameTx:SetWordWrap(false) end

        c.subTx = c:CreateFontString(nil, "OVERLAY"); c.subTx:SetFont(FONT, 10, "")
        c.subTx:SetPoint("BOTTOMLEFT", 45, 5); c.subTx:SetPoint("RIGHT", c.actBtn, "LEFT", -6, 0)
        c.subTx:SetJustifyH("LEFT")
        if c.subTx.SetWordWrap then c.subTx:SetWordWrap(false) end

        c:SetScript("OnClick", function(_, mb)
            if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
                local lk = (c.entry and c.entry.link) or (c.backRec and c.backRec.origLink)
                if lk then ChatEdit_InsertLink(lk); return end
            end
            if c.backRec then
                BG.SwapBackSlot(c.backRec.slot)
            elseif c.entry then
                BG.EquipEntry(c.entry, mb == "RightButton", uiState.target and uiState.target.ctype)
            end
        end)
        c:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            if self.entry then
                local e = self.entry
                local ok = GameTooltip.SetBagItem and pcall(GameTooltip.SetBagItem, GameTooltip, e.bag, e.slot)
                if not ok then GameTooltip:AddLine(e.name or "", 1, 0.82, 0) end
                GameTooltip:AddLine(" ")
                local sl = pickTargetSlot(e, false)
                local curLk = sl and GetInventoryItemLink and call(GetInventoryItemLink, "player", sl)
                if curLk then GameTooltip:AddLine(L("当前部位穿戴：", "Currently equipped: ") .. curLk, 0.72, 0.80, 0.90) end
                if e.slotInfo and e.slotInfo[2] then
                    GameTooltip:AddLine(L("左键：换到首选槽位 · 右键：换到另一槽位 · Shift+点：发聊天", "Left: primary slot · Right: alt slot · Shift-click: link"), 0.30, 0.90, 0.62, true)
                else
                    GameTooltip:AddLine(L("点击一键换上 · 战后自动提醒换回原装 · Shift+点发聊天", "Click to equip · Auto swap-back reminder after fight"), 0.30, 0.90, 0.62, true)
                end
            elseif self.backRec then
                local rec = self.backRec
                GameTooltip:AddLine(L("战后换回原装备", "Swap back original gear"), 0.38, 0.78, 1.00)
                GameTooltip:AddLine(string.format(L("当前特攻装：%s -> 换回：%s", "Current: %s -> Restore: %s"), rec.newName or "", rec.origName or ""), 0.90, 0.94, 0.98, true)
                GameTooltip:AddLine(L("左键点击立即换回", "Click to restore"), 0.45, 0.92, 0.65)
            end
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        c:Hide()
        f.cards[i] = c
    end

    -- 底部微提示（拖动移动 / 右键说明）
    f.foot = f:CreateFontString(nil, "OVERLAY"); f.foot:SetFont(FONT, 9, "")
    f.foot:SetPoint("BOTTOMLEFT", 9, 4); f.foot:SetPoint("BOTTOMRIGHT", -9, 4); f.foot:SetJustifyH("LEFT")
    f.foot:SetTextColor(0.54, 0.62, 0.74)

    BG.Place(f)
    f:Hide()
    BG.f = f
    return f
end

function BG.Place(f)
    f = f or BG.f
    if not f then return end
    f:ClearAllPoints()
    local pos = BG.DB().pos
    if type(pos) == "table" and pos[1] and pos[2] then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -145)
    end
end

function BG.ResetPos()
    BG.DB().pos = nil
    BG.Place()
end

function BG.Hide()
    uiState.mode, uiState.preview = nil, false
    if BG.f then
        if BG.f.glowAnim and BG.f.glowAnim.Stop then BG.f.glowAnim:Stop() end
        BG.f:Hide()
    end
end

function BG.RefreshUI()
    local f = BG.f
    if not uiState.mode then
        if f then BG.Hide() end
        return
    end
    f = f or BG.Build()
    local comb = inCombat()

    if uiState.mode == "equip" then
        local tgt = uiState.target or {}
        local meta = TYPE_META[tgt.ctype or "beast"] or TYPE_META.beast
        local rgb = meta.rgb
        f.topBar:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.96)
        setBorder(f.bd, rgb[1], rgb[2], rgb[3], 0.72)
        setBorder(f.glowBd, rgb[1], rgb[2], rgb[3], 0.88)
        f.pillBg:SetColorTexture(rgb[1] * 0.24, rgb[2] * 0.24, rgb[3] * 0.24, 0.94)
        setBorder(f.pillBd, rgb[1], rgb[2], rgb[3], 0.78)
        f.pillIc:SetTexture(meta.ic)
        f.pillTx:SetText(string.format("%s%s", L(meta.zh, meta.en), uiState.preview and L("预览", " Pre") or " BOSS"))
        f.pillTx:SetTextColor(math.min(1, rgb[1] + 0.15), math.min(1, rgb[2] + 0.15), math.min(1, rgb[3] + 0.15))
        f.title:SetText("|cfff8fafc" .. (tgt.name or L("发现特攻装备", "Boss Gear")) .. "|r")

        local items = uiState.items or {}
        local n = math.min(MAX_CARDS, #items)
        f.allBtn:SetShown(n >= 2)
        f.allBtn.tx:SetText(comb and L("全部预约", "Queue All") or L("一键全换", "Swap All"))
        for i = 1, MAX_CARDS do
            local c, e = f.cards[i], items[i]
            if e then
                c.entry, c.backRec = e, nil
                local qc = Q_RGB[e.q] or Q_RGB[1]
                local hex = Q_HEX[e.q] or "e2e8f0"
                c.bar:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.96)
                gradH(c.wash, rgb[1], rgb[2], rgb[3], 0.16, rgb[1], rgb[2], rgb[3], 0)
                setBorder(c.bd, rgb[1], rgb[2], rgb[3], i == 1 and 0.36 or 0.18)
                c.icBg:SetColorTexture(qc[1], qc[2], qc[3], 0.88)
                c.ic:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                local slLbl = e.slotInfo and L(e.slotInfo[3], e.slotInfo[4]) or ""
                c.nameTx:SetText(string.format("|cff%s%s|r |cff94a3b8[%s]|r", hex, e.name or "", slLbl))
                c.subTx:SetText("|cff4ade80" .. (e.bonusTxt ~= "" and e.bonusTxt or (L("对", "vs ") .. L(meta.zh, meta.en))) .. "|r")
                local sl = pickTargetSlot(e, false)
                local queued = sl and pendingSwaps[sl] and pendingSwaps[sl].entry.id == e.id
                if queued then
                    c.actBtn.bg:SetColorTexture(0.24, 0.16, 0.04, 0.96)
                    setBorder(c.actBtn.bd, 0.98, 0.78, 0.24, 0.90)
                    c.actBtn.tx:SetText(L("已预约", "Queued")); c.actBtn.tx:SetTextColor(1, 0.86, 0.32)
                elseif comb then
                    c.actBtn.bg:SetColorTexture(0.20, 0.13, 0.05, 0.94)
                    setBorder(c.actBtn.bd, 0.96, 0.68, 0.22, 0.78)
                    c.actBtn.tx:SetText(L("脱战换", "Queue")); c.actBtn.tx:SetTextColor(0.99, 0.80, 0.36)
                else
                    c.actBtn.bg:SetColorTexture(0.06, 0.22, 0.15, 0.96)
                    setBorder(c.actBtn.bd, 0.26, 0.90, 0.56, 0.88)
                    c.actBtn.tx:SetText(L("换上", "Equip")); c.actBtn.tx:SetTextColor(0.45, 0.98, 0.70)
                end
                c:Show()
            else
                c.entry, c.backRec = nil, nil
                c:Hide()
            end
        end
        local more = #items > MAX_CARDS and string.format(L(" · 另有 %d 件", " · +%d more"), #items - MAX_CARDS) or ""
        f.foot:SetText(L("按住拖动 · 左键换上 / 双槽右键换另一格", "Drag to move · Left: equip / Right: alt slot") .. more)
        f:SetHeight(HEAD_H + 6 + n * CARD_H + math.max(0, n - 1) * CARD_GAP + 16)
    else
        -- 战后换回原装模式（冰蓝磨砂玻璃）
        f.topBar:SetColorTexture(0.24, 0.76, 0.98, 0.96)
        setBorder(f.bd, 0.24, 0.76, 0.98, 0.70)
        setBorder(f.glowBd, 0.24, 0.76, 0.98, 0.72)
        f.pillBg:SetColorTexture(0.06, 0.16, 0.24, 0.94)
        setBorder(f.pillBd, 0.28, 0.78, 0.98, 0.75)
        f.pillIc:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
        f.pillTx:SetText(L("换回原装", "Restore"))
        f.pillTx:SetTextColor(0.56, 0.88, 1.00)
        f.title:SetText("|cffe2e8f0" .. L("BOSS战结束 · 恢复常规装备", "Fight ended · Restore gear") .. "|r")

        local backs = uiState.backs or {}
        local n = math.min(MAX_CARDS, #backs)
        f.allBtn:SetShown(n >= 2)
        f.allBtn.tx:SetText(L("一键换回", "Restore All"))
        for i = 1, MAX_CARDS do
            local c, rec = f.cards[i], backs[i]
            if rec then
                c.entry, c.backRec = nil, rec
                c.bar:SetColorTexture(0.24, 0.76, 0.98, 0.94)
                gradH(c.wash, 0.24, 0.76, 0.98, 0.14, 0.24, 0.76, 0.98, 0)
                setBorder(c.bd, 0.24, 0.76, 0.98, 0.26)
                c.icBg:SetColorTexture(0.24, 0.76, 0.98, 0.82)
                c.ic:SetTexture(rec.origTex or "Interface\\Icons\\INV_Misc_QuestionMark")
                c.nameTx:SetText("|cff38bdf8" .. (rec.origName or "") .. "|r")
                c.subTx:SetText("|cff94a3b8" .. L("替换当前特攻装：", "Replaces: ") .. (rec.newName or "") .. "|r")
                c.actBtn.bg:SetColorTexture(0.07, 0.17, 0.26, 0.96)
                setBorder(c.actBtn.bd, 0.30, 0.78, 0.98, 0.85)
                c.actBtn.tx:SetText(L("换回", "Back")); c.actBtn.tx:SetTextColor(0.62, 0.90, 1.00)
                c:Show()
            else
                c.entry, c.backRec = nil, nil
                c:Hide()
            end
        end
        f.foot:SetText(L("点击换回常规配装 · 点 x 本次忽略", "Click to restore normal gear · x to dismiss"))
        f:SetHeight(HEAD_H + 6 + n * CARD_H + math.max(0, n - 1) * CARD_GAP + 16)
    end

    f:Show()
    if f.glowAnim and f.glowAnim.IsPlaying and not f.glowAnim:IsPlaying() then
        f.glowAnim:Play()
    end
end

-- ==================== 主响应逻辑 ====================
function BG.OnTarget()
    if not BG.On() then BG.Hide(); return false end
    if uiState.preview then return true end
    local tgt = BG.TargetInfo()
    if tgt then
        if dismissedGuid == tgt.guid then BG.Hide(); return false end
        local items = BG.ScanBags(tgt.ctype)
        if #items > 0 then
            uiState.mode, uiState.target, uiState.items, uiState.backs = "equip", tgt, items, {}
            BG.RefreshUI()
            if BG.SoundOn() and lastSoundGuid ~= tgt.guid and PlaySound then
                lastSoundGuid = tgt.guid
                pcall(PlaySound, (SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_OPEN) or 8959)
            end
            return true
        end
    end
    -- 没有匹配特攻装可换时，检查是否需要提醒换回原装备（脱战时）
    if not inCombat() then
        local backs = BG.ActiveSwapBacks(tgt and tgt.ctype or nil)
        if #backs > 0 then
            uiState.mode, uiState.target, uiState.items, uiState.backs = "back", tgt, {}, backs
            BG.RefreshUI()
            return true
        end
    end
    BG.Hide()
    return false
end

function BG.Preview()
    for k in pairs(bagCache) do bagCache[k] = nil end
    local items = BG.ScanBags(nil)
    if #items == 0 then
        if ns.Print then ns.Print(L("背包里当前没有带生物类型加成的未穿戴装备（野兽 / 恶魔 / 亡灵 / 龙类 / 元素 / 人型等）。", "No unequipped creature-bonus gear found in your bags.")) end
        return false
    end
    local firstType = "beast"
    for k in pairs(items[1].types or {}) do firstType = k; break end
    uiState.preview = true
    uiState.mode = "equip"
    uiState.target = { ctype = firstType, name = L("背包特攻装预览", "Bag Boss Gear"), guid = "preview" }
    uiState.items = items
    uiState.backs = {}
    BG.RefreshUI()
    return true
end

-- ==================== 事件与命令 ====================
local ev = CreateFrame("Frame")
BG.ev = ev
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e)
    if e == "BAG_UPDATE_DELAYED" then
        bagDirty = true
        for k in pairs(bagCache) do bagCache[k] = nil end
        if uiState.mode then BG.OnTarget() end
        if BG.catFrame and BG.catFrame:IsShown() then BG.RefreshCatalog() end
    elseif e == "PLAYER_EQUIPMENT_CHANGED" then
        if uiState.mode or next(swapped) ~= nil then BG.OnTarget() end
        if BG.catFrame and BG.catFrame:IsShown() then BG.RefreshCatalog() end
    elseif e == "PLAYER_REGEN_ENABLED" then
        if next(pendingSwaps) ~= nil then
            local q = {}
            for sl, info in pairs(pendingSwaps) do q[#q + 1] = info; pendingSwaps[sl] = nil end
            for _, info in ipairs(q) do BG.EquipEntry(info.entry, info.alt, info.ctype) end
        end
        BG.OnTarget()
    elseif e == "PLAYER_REGEN_DISABLED" then
        if uiState.mode == "equip" then BG.RefreshUI() end
    else
        uiState.preview = false
        BG.OnTarget()
    end
end)

local function handleSlash(arg)
    arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if arg == "off" or arg == "关" then
        BG.SetOn(false)
        if ns.Print then ns.Print(L("BOSS 类型特攻换装提醒已关闭（/gi 换装 on 重新打开）", "Boss gear swap alert disabled")) end
    elseif arg == "on" or arg == "开" then
        BG.SetOn(true)
        if ns.Print then ns.Print(L("BOSS 类型特攻换装提醒已开启", "Boss gear swap alert enabled")) end
    elseif arg == "elite" or arg == "精英" then
        BG.SetIncludeElite(not BG.IncludeElite())
        if ns.Print then ns.Print(BG.IncludeElite() and L("特攻换装提醒：已包含精英怪", "Boss gear alert: now includes Elites") or L("特攻换装提醒：仅首领(BOSS)触发", "Boss gear alert: Bosses only")) end
    elseif arg == "reset" or arg == "重置" then
        BG.ResetPos()
        if ns.Print then ns.Print(L("特攻换装提醒位置已重置", "Boss gear alert position reset")) end
    elseif arg == "back" or arg == "换回" then
        BG.SwapBackAll()
    elseif arg == "list" or arg == "推荐" or arg == "图鉴" then
        BG.ToggleCatalog(nil, nil)
    else
        if not BG.Preview() then BG.ToggleCatalog(nil, nil) end
    end
end
BG.Slash = handleSlash
-- /gi bossgear 与 /gi 换装 由 Core.lua 按需拉起，不占 ns.ExtraSlash 哈希槽位

-- 设置登记（按需加载后追加到「界面」组）
do
    local g = ns.SettingsGroup and ns.SettingsGroup("ui")
    local have = false
    for _, it in ipairs(g and g.items or {}) do if it.id == "bossgear.on" then have = true end end
    if g and g.items and not have and ns.AddSettingItem then
        local K = "BOSS 首领 换装 特攻 饰品 武器 野兽 恶魔 亡灵 龙类 元素 人型 荒野之神 bossgear swap slayer"
        ns.AddSettingItem("ui", { type = "head", id = "bossgear.head", keys = K, text = L("BOSS 类型特攻换装提醒", "Boss-type gear swap alert") })
        ns.AddSettingItem("ui", { type = "check", id = "bossgear.on", keys = K,
            text = L("选中首领(BOSS)时自动扫描背包特攻饰品/武器/护甲并高亮提醒一键换装（含战后换回）", "Highlight & 1-click swap matching creature-bonus gear (trinkets/weapons/armor) when targeting a Boss"),
            get = BG.On, set = BG.SetOn })
        ns.AddSettingItem("ui", { type = "check", id = "bossgear.elite", indent = 18, keys = K,
            text = L("同时对普通精英怪触发（团本清小怪 / 刷精英时推荐勾选）", "Also trigger on Elite mobs (helpful for raid trash & farming)"),
            get = BG.IncludeElite, set = BG.SetIncludeElite })
        ns.AddSettingItem("ui", { type = "check", id = "bossgear.sound", indent = 18, keys = K,
            text = L("弹出特攻换装提醒时播放提示音", "Play alert sound when boss gear reminder appears"),
            get = BG.SoundOn, set = BG.SetSoundOn })
    end
end
if ns.RegisterWindow then
    ns.RegisterWindow({ key = "bossGear", order = 56.1, title = function() return L("BOSS 类型特攻换装提醒", "Boss-type gear swap alert") end,
        avail = function() return ns.BossGear ~= nil end,
        state = function() return BG.On() and L("开着（选中首领且背包有特攻装时高亮提醒）", "On (alerts on matching boss + bag gear)") or L("已关闭", "Off") end,
        actions = function()
            local on = BG.On()
            return {
                { text = on and L("关闭", "Disable") or L("开启", "Enable"), fn = function() BG.SetOn(not on) end },
                { text = L("预览背包", "Preview"), fn = function() BG.Preview() end },
                { text = L("特攻推荐", "Catalog"), fn = function() BG.ToggleCatalog(nil, nil) end },
                { text = L("重置位置", "Reset Pos"), fn = function() BG.ResetPos() end },
            }
        end })
end

-- ==================== 特定类型 / 场景装备推荐专题抽屉（GearSide 顶栏「特攻」入口） ====================
local CAT_TABS = {
    -- 上排（7）：常规 7 大生物特攻
    { k = "beast",      row = 1, zh = "野兽",   en = "Beast",   ic = "Interface\\Icons\\Ability_Tracking",              rgb = { 0.96, 0.64, 0.20 } },
    { k = "demon",      row = 1, zh = "恶魔",   en = "Demon",   ic = "Interface\\Icons\\Spell_Shadow_SummonFelHunter",  rgb = { 0.78, 0.42, 0.98 } },
    { k = "undead",     row = 1, zh = "亡灵",   en = "Undead",  ic = "Interface\\Icons\\Spell_Shadow_DarkSummoning",    rgb = { 0.28, 0.88, 0.72 } },
    { k = "dragonkin",  row = 1, zh = "龙类",   en = "Dragon",  ic = "Interface\\Icons\\INV_Misc_Head_Dragon_01",       rgb = { 0.98, 0.38, 0.38 } },
    { k = "elemental",  row = 1, zh = "元素",   en = "Elem",    ic = "Interface\\Icons\\Spell_Frost_SummonWaterElemental", rgb = { 0.24, 0.76, 0.98 } },
    { k = "humanoid",   row = 1, zh = "人型",   en = "Human",   ic = "Interface\\Icons\\Spell_Holy_PrayerOfHealing",    rgb = { 0.96, 0.82, 0.28 } },
    { k = "giant",      row = 1, zh = "巨人",   en = "Giant",   ic = "Interface\\Icons\\Ability_Racial_Avatar",         rgb = { 0.88, 0.62, 0.42 } },
    -- 下排（7）：兽人 + 机械 + 森林3倍 + 四系抗性
    { k = "orc",        row = 2, zh = "兽人",   en = "Orc",     ic = "Interface\\Icons\\INV_Misc_Head_Orc_01",          rgb = { 0.34, 0.88, 0.44 } },
    { k = "mechanical", row = 2, zh = "机械",   en = "Mech",    ic = "Interface\\Icons\\Trade_Engineering",             rgb = { 0.64, 0.78, 0.92 } },
    { k = "hyjal",      row = 2, zh = "森林3倍", en = "Forest3x", ic = "Interface\\Icons\\Spell_Nature_Regeneration",   rgb = { 0.26, 0.90, 0.56 } },
    { k = "nr",         row = 2, zh = "自然抗", en = "NatRes",  ic = "Interface\\Icons\\Spell_Nature_ProtectionformNature", rgb = { 0.36, 0.88, 0.42 } },
    { k = "fr",         row = 2, zh = "火抗",   en = "FireRes", ic = "Interface\\Icons\\Spell_Fire_FireArmor",          rgb = { 0.98, 0.44, 0.22 } },
    { k = "frost",      row = 2, zh = "冰抗",   en = "FrstRes", ic = "Interface\\Icons\\Spell_Frost_FrostArmor02",      rgb = { 0.32, 0.80, 1.00 } },
    { k = "sr",         row = 2, zh = "暗抗",   en = "ShadRes", ic = "Interface\\Icons\\Spell_Shadow_AntiShadow",       rgb = { 0.74, 0.46, 0.98 } },
}
BG.CAT_TABS = CAT_TABS
local CAT_BY_KEY = {}
for _, t in ipairs(CAT_TABS) do CAT_BY_KEY[t.k] = t end

-- 职业可穿戴护甲上限：0=布 1=皮 2=锁 3=板；盾牌仅战/骑/萨
local CLS_ARMOR = { MAGE = 0, PRIEST = 0, WARLOCK = 0, ROGUE = 1, DRUID = 1, HUNTER = 2, SHAMAN = 2, WARRIOR = 3, PALADIN = 3 }
local CLS_SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local ARMOR_LV = { cloth = 0, leather = 1, mail = 2, plate = 3 }

-- 无限服 1.60.1 全量实核特攻 / 场景 / 抗性装备推荐库（逐条对拍海加尔峰 / 深穴 / 奥妮克希亚 / 1.60.1 DB2 实机数据，剔除已改版的老 60 装备）
local CATALOG = {
    -- ===== 野兽（海加尔峰 / 深穴 / 无限任务实核） =====
    { id = 278487, zh = "荒野之神的恩宠", en = "Wild God's Favor", loc = "INVTYPE_TRINKET", role = "phys", q = 4, ilvl = 72, val = 90,
      bZh = "+90 对野兽攻强 · +20 自然抗", bEn = "+90 AP vs Beast · +20 NR", sZh = "海加尔峰 · 荒野之王", sEn = "Hyjal · Wild King",
      ic = "Interface\\Icons\\Ability_Tracking", cats = { beast = true, nr = true } },
    { id = 291869, zh = "荒野之神的祝福", en = "Wild God's Blessing", loc = "INVTYPE_TRINKET", role = "spell", q = 4, ilvl = 72, val = 53,
      bZh = "+53 对野兽法伤 · +20 自然抗", bEn = "+53 SP vs Beast · +20 NR", sZh = "海加尔峰 · 荒野之王", sEn = "Hyjal · Wild King",
      ic = "Interface\\Icons\\Spell_Nature_AbolishMagic", cats = { beast = true, nr = true } },
    { id = 278960, zh = "黑喉之冠", en = "Crown of the Blackmaw", loc = "INVTYPE_HEAD", armor = "plate", role = "phys", q = 4, ilvl = 65, val = 60,
      bZh = "+60 对野兽攻强", bEn = "+60 AP vs Beast", sZh = "深穴 · 长者纠爪", sEn = "Barrow Deeps · Elder Tangleclaw",
      ic = "Interface\\Icons\\INV_Helmet_03", cats = { beast = true } },
    { id = 278544, zh = "狂野之牙链甲", en = "Wildfang Chainmail", loc = "INVTYPE_CHEST", armor = "mail", role = "phys", q = 4, ilvl = 68, val = 45,
      bZh = "+45 对野兽攻强", bEn = "+45 AP vs Beast", sZh = "海加尔峰 · 长者敏德雷尔", sEn = "Hyjal · Elder Minderel",
      ic = "Interface\\Icons\\INV_Chest_Chain_07", cats = { beast = true } },
    { id = 279910, zh = "屠兽者三叉戟", en = "Beastslayer's Trident", loc = "INVTYPE_2HWEAPON", role = "phys", q = 3, ilvl = 62, val = 33,
      bZh = "+33 对野兽攻击强度", bEn = "+33 AP vs Beast", sZh = "任务 · 绘制前路", sEn = "Quest · Charting the Path",
      ic = "Interface\\Icons\\INV_Spear_04", cats = { beast = true } },
    { id = 278410, zh = "国王狩猎护肩", en = "Spaulders of the King's Hunt", loc = "INVTYPE_SHOULDER", armor = "mail", role = "phys", q = 4, ilvl = 70, val = 30,
      bZh = "+30 对野兽攻强", bEn = "+30 AP vs Beast", sZh = "海加尔峰 · 追踪者静风", sEn = "Hyjal · Tracker Stillwind",
      ic = "Interface\\Icons\\INV_Shoulder_29", cats = { beast = true } },
    { id = 278659, zh = "蛛织腰带", en = "Webwoven Sash", loc = "INVTYPE_WAIST", armor = "cloth", role = "spell", q = 4, ilvl = 68, val = 28,
      bZh = "+28 对野兽法伤", bEn = "+28 SP vs Beast", sZh = "深穴 · 恐惧织网者卡莉丝", sEn = "Barrow Deeps · Khalith",
      ic = "Interface\\Icons\\INV_Belt_07", cats = { beast = true } },
    { id = 278537, zh = "巨角护手", en = "Great-Horn Gauntlets", loc = "INVTYPE_HAND", armor = "plate", role = "phys", q = 4, ilvl = 70, val = 27,
      bZh = "+27 对野兽攻强", bEn = "+27 AP vs Beast", sZh = "海加尔峰 · 希尔维斯特里斯·暮歌", sEn = "Hyjal · Sylvestris",
      ic = "Interface\\Icons\\INV_Gauntlets_29", cats = { beast = true } },
    { id = 278390, zh = "猎神者之握", en = "Godhunter Grips", loc = "INVTYPE_HAND", armor = "leather", role = "phys", q = 4, ilvl = 70, val = 24,
      bZh = "+24 对野兽攻强", bEn = "+24 AP vs Beast", sZh = "海加尔峰 · 追踪者静风", sEn = "Hyjal · Tracker Stillwind",
      ic = "Interface\\Icons\\INV_Gauntlets_25", cats = { beast = true } },
    { id = 278222, zh = "斩兽者", en = "Beastbreaker", loc = "INVTYPE_WEAPON", role = "phys", q = 4, ilvl = 70, val = 24,
      bZh = "+24 对野兽攻强", bEn = "+24 AP vs Beast", sZh = "海加尔峰 · 长者敏德雷尔", sEn = "Hyjal · Elder Minderel",
      ic = "Interface\\Icons\\INV_Mace_08", cats = { beast = true } },
    { id = 278668, zh = "纠爪", en = "The Tangleclaw", loc = "INVTYPE_WEAPONMAINHAND", role = "spell", q = 4, ilvl = 70, val = 19,
      bZh = "+19 对野兽法伤", bEn = "+19 SP vs Beast", sZh = "深穴 · 长者纠爪", sEn = "Barrow Deeps · Elder Tangleclaw",
      ic = "Interface\\Icons\\INV_Weapon_Hand_01", cats = { beast = true } },
    { id = 278278, zh = "狂野天空圣契", en = "Libram of the Wild Sky", loc = "INVTYPE_RELIC", cls = "PALADIN", role = "phys", q = 4, ilvl = 70, val = 35,
      bZh = "对野兽审判减神圣打击CD 1秒", bEn = "Judgement vs Beast -1s Holy Strike CD", sZh = "海加尔峰 · 希尔维斯特里斯·暮歌", sEn = "Hyjal · Sylvestris",
      ic = "Interface\\Icons\\INV_Relics_LibramofHope", cats = { beast = true } },
    { id = 278460, zh = "狂野庭院神像", en = "Idol of the Wild Court", loc = "INVTYPE_RELIC", cls = "DRUID", role = "spell", q = 4, ilvl = 70, val = 35,
      bZh = "对野兽愤怒爆击额外延长虫群2秒", bEn = "Wrath crit vs Beast +2s Insect Swarm", sZh = "海加尔峰 · 荆棘议会", sEn = "Hyjal · Council of Thorns",
      ic = "Interface\\Icons\\INV_Relics_IdolofHealth", cats = { beast = true } },
    { id = 278963, zh = "长者图腾", en = "Totem of Elders", loc = "INVTYPE_RELIC", cls = "SHAMAN", role = "any", q = 4, ilvl = 65, val = 35,
      bZh = "对野兽火焰新星额外延长烈焰震击2秒", bEn = "Fire Nova vs Beast +2s Flame Shock", sZh = "深穴 · 长者纠爪", sEn = "Barrow Deeps · Elder Tangleclaw",
      ic = "Interface\\Icons\\INV_Relics_TotemofLife", cats = { beast = true } },
    { id = 275008, zh = "莫格的跨越", en = "Morg's Stride", loc = "INVTYPE_WEAPON", role = "phys", q = 3, ilvl = 47, val = 18,
      bZh = "+18 对野兽攻强 · +5 力 +6 耐", bEn = "+18 AP vs Beast", sZh = "克罗多克要塞 · 监工莫格", sEn = "Krodok · Morg",
      ic = "Interface\\Icons\\INV_Gauntlets_04", cats = { beast = true } },

    -- ===== 恶魔（海加尔峰 / 深穴实核） =====
    { id = 280573, zh = "翁布里诺斯的右牙", en = "Right Tusk of Umbrinoth", loc = "INVTYPE_TRINKET", role = "phys", q = 4, ilvl = 72, val = 120,
      bZh = "近战/远程攻击恶魔触发 392 暗焰伤", bEn = "Proc 392 Shadowflame vs Demons", sZh = "深穴 · 乌姆布里诺斯", sEn = "Barrow Deeps · Umbrinoth",
      ic = "Interface\\Icons\\INV_Misc_Horn_03", cats = { demon = true } },
    { id = 278990, zh = "翁布里诺斯的左牙", en = "Left Tusk of Umbrinoth", loc = "INVTYPE_TRINKET", role = "spell", q = 4, ilvl = 72, val = 120,
      bZh = "法术攻击恶魔触发 392 暗焰伤", bEn = "Spell proc 392 Shadowflame vs Demons", sZh = "深穴 · 乌姆布里诺斯", sEn = "Barrow Deeps · Umbrinoth",
      ic = "Interface\\Icons\\INV_Misc_Horn_05", cats = { demon = true } },
    { id = 276786, zh = "奎尔沙拉，至暗无光", en = "Quel'Shalla, the Perfect Darkness", loc = "INVTYPE_WEAPON", role = "phys", q = 4, ilvl = 70, val = 120,
      bZh = "击中+60攻强10秒，对恶魔翻倍(+120)", bEn = "On hit +60 AP (x2 vs Demons)", sZh = "深穴 · 索尼亚·暗幽", sEn = "Barrow Deeps · Sonya",
      ic = "Interface\\Icons\\INV_Sword_39", cats = { demon = true } },
    { id = 280206, zh = "深渊行者巨锤", en = "Abysswalker Greathammer", loc = "INVTYPE_2HWEAPON", role = "phys", q = 4, ilvl = 70, val = 90,
      bZh = "+36 对亡灵攻强 · 168神圣伤对恶魔/亡灵3倍", bEn = "168 Holy proc x3 vs Undead/Demons", sZh = "海加尔峰 · 深渊加拉里斯", sEn = "Hyjal · Gharalis",
      ic = "Interface\\Icons\\INV_Hammer_04", cats = { demon = true, undead = true } },
    { id = 278678, zh = "帝国收割者德拉祖尔", en = "Drazhuul, Harvester of Empires", loc = "INVTYPE_2HWEAPON", role = "phys", q = 4, ilvl = 70, val = 75,
      bZh = "+75 对恶魔攻强", bEn = "+75 AP vs Demons", sZh = "深穴 · 乌姆布里诺斯", sEn = "Barrow Deeps · Umbrinoth",
      ic = "Interface\\Icons\\INV_Spear_08", cats = { demon = true } },
    { id = 278524, zh = "月亮守卫战盔", en = "Moon Guard Warhelm", loc = "INVTYPE_HEAD", armor = "mail", role = "phys", q = 4, ilvl = 65, val = 63,
      bZh = "+63 对恶魔攻强", bEn = "+63 AP vs Demons", sZh = "海加尔峰 · 阿娜拉·寒风", sEn = "Hyjal · Anara Chillwind",
      ic = "Interface\\Icons\\INV_Helmet_25", cats = { demon = true } },
    { id = 278511, zh = "卡多雷抵抗军护腿", en = "Kaldorei Resistance Leggings", loc = "INVTYPE_LEGS", armor = "mail", role = "phys", q = 4, ilvl = 65, val = 45,
      bZh = "+45 对恶魔攻强", bEn = "+45 AP vs Demons", sZh = "海加尔峰 · 腐朽古树", sEn = "Hyjal · Ancient of Decay",
      ic = "Interface\\Icons\\INV_Pants_Mail_15", cats = { demon = true } },
    { id = 278266, zh = "军团行者", en = "Legionstriders", loc = "INVTYPE_FEET", armor = "mail", role = "phys", q = 4, ilvl = 68, val = 36,
      bZh = "+36 对恶魔攻强", bEn = "+36 AP vs Demons", sZh = "海加尔峰 · 时光迷失营", sEn = "Hyjal · Time-Lost Battalion",
      ic = "Interface\\Icons\\INV_Boots_Chain_07", cats = { demon = true } },
    { id = 278964, zh = "达莉莎的拥抱", en = "Darlissa's Embrace", loc = "INVTYPE_CHEST", armor = "cloth", role = "spell", q = 4, ilvl = 70, val = 35,
      bZh = "+35 对恶魔法伤", bEn = "+35 SP vs Demons", sZh = "深穴 · 拉乌斯与达莉莎", sEn = "Barrow Deeps · Ravus & Darlissa",
      ic = "Interface\\Icons\\INV_Chest_Cloth_25", cats = { demon = true } },
    { id = 278973, zh = "战革外衣", en = "Warhide Vest", loc = "INVTYPE_CHEST", armor = "mail", role = "phys", q = 4, ilvl = 72, val = 33,
      bZh = "+33 对恶魔攻强", bEn = "+33 AP vs Demons", sZh = "深穴 · 乌姆布里诺斯", sEn = "Barrow Deeps · Umbrinoth",
      ic = "Interface\\Icons\\INV_Chest_Chain_15", cats = { demon = true } },
    { id = 278925, zh = "颅铸肩甲", en = "Skullforged Pauldrons", loc = "INVTYPE_SHOULDER", armor = "mail", role = "phys", q = 4, ilvl = 72, val = 33,
      bZh = "+33 对恶魔攻强", bEn = "+33 AP vs Demons", sZh = "深穴 · 乌姆布里诺斯", sEn = "Barrow Deeps · Umbrinoth",
      ic = "Interface\\Icons\\INV_Shoulder_23", cats = { demon = true } },
    { id = 278670, zh = "痴迷之刃", en = "Edge of Obsession", loc = "INVTYPE_WEAPON", role = "phys", q = 4, ilvl = 70, val = 33,
      bZh = "+33 对恶魔攻强", bEn = "+33 AP vs Demons", sZh = "深穴 · 拉乌斯与达莉莎", sEn = "Barrow Deeps · Ravus & Darlissa",
      ic = "Interface\\Icons\\INV_Weapon_ShortBlade_15", cats = { demon = true } },
    { id = 278264, zh = "瓦伊罗里安之握", en = "Vaelorian's Clutches", loc = "INVTYPE_HAND", armor = "leather", role = "phys", q = 4, ilvl = 68, val = 33,
      bZh = "+33 对恶魔攻强", bEn = "+33 AP vs Demons", sZh = "海加尔峰 · 时光迷失营", sEn = "Hyjal · Time-Lost Battalion",
      ic = "Interface\\Icons\\INV_Gauntlets_21", cats = { demon = true } },
    { id = 278395, zh = "缚龙者指环", en = "Band of the Bound Wyrm", loc = "INVTYPE_FINGER", role = "spell", q = 4, ilvl = 72, val = 28,
      bZh = "+28 对恶魔法伤", bEn = "+28 SP vs Demons", sZh = "海加尔峰 · 缚梦者尼苏斯", sEn = "Hyjal · Nythus",
      ic = "Interface\\Icons\\INV_Jewelry_Ring_36", cats = { demon = true } },
    { id = 278209, zh = "班达拉尔之握", en = "Bandalar's Grasp", loc = "INVTYPE_WEAPON", role = "spell", q = 4, ilvl = 70, val = 26,
      bZh = "+26 对恶魔法伤", bEn = "+26 SP vs Demons", sZh = "海加尔峰 · 班达拉尔", sEn = "Hyjal · Bandalar",
      ic = "Interface\\Icons\\INV_Weapon_Hand_02", cats = { demon = true } },
    { id = 278969, zh = "原始吸引神像", en = "Idol of Primal Attraction", loc = "INVTYPE_RELIC", cls = "DRUID", role = "phys", q = 4, ilvl = 70, val = 35,
      bZh = "对恶魔撕碎额外延长斜掠2秒", bEn = "Shred vs Demons +2s Rake", sZh = "深穴 · 拉乌斯与达莉莎", sEn = "Barrow Deeps · Ravus & Darlissa",
      ic = "Interface\\Icons\\INV_Relics_IdolofFerocity", cats = { demon = true } },

    -- ===== 亡灵（海加尔峰实核 + 东瘟疫黎明饰品） =====
    { id = 13209, zh = "黎明之印", en = "Seal of the Dawn", loc = "INVTYPE_TRINKET", role = "phys", q = 3, ilvl = 63, val = 81,
      bZh = "+81 对亡灵攻强 · 亡灵区自动换", bEn = "+81 AP vs Undead", sZh = "东瘟疫 · 档案管理员任务", sEn = "EPL · Archivist Quest",
      ic = "Interface\\Icons\\INV_Misc_ArmorKit_18", cats = { undead = true } },
    { id = 19812, zh = "黎明符文", en = "Rune of the Dawn", loc = "INVTYPE_TRINKET", role = "spell", q = 3, ilvl = 63, val = 48,
      bZh = "+48 对亡灵法伤 · 亡灵区自动换", bEn = "+48 SP vs Undead", sZh = "东瘟疫 · 档案管理员任务", sEn = "EPL · Archivist Quest",
      ic = "Interface\\Icons\\INV_Misc_Rune_06", cats = { undead = true } },
    { id = 278504, zh = "加拉里斯的梦魇", en = "Gharalis' Nightmare", loc = "INVTYPE_NECK", role = "any", q = 4, ilvl = 75, val = 51,
      bZh = "+51 对亡灵攻强 · +30 对亡灵法伤", bEn = "+51 AP / +30 SP vs Undead", sZh = "海加尔峰 · 深渊加拉里斯", sEn = "Hyjal · Gharalis",
      ic = "Interface\\Icons\\INV_Jewelry_Necklace_19", cats = { undead = true } },
    { id = 278449, zh = "焦躁者外套", en = "Tunic of the Restless", loc = "INVTYPE_CHEST", armor = "leather", role = "phys", q = 4, ilvl = 70, val = 39,
      bZh = "+39 对亡灵攻强 · +10 暗抗", bEn = "+39 AP vs Undead · +10 SR", sZh = "海加尔峰 · 凯瑟里斯", sEn = "Hyjal · Kathris",
      ic = "Interface\\Icons\\INV_Chest_Leather_08", cats = { undead = true } },
    { id = 278435, zh = "深渊腕带", en = "Abyssal Wristwraps", loc = "INVTYPE_WRIST", armor = "leather", role = "phys", q = 4, ilvl = 68, val = 39,
      bZh = "+39 对亡灵攻强", bEn = "+39 AP vs Undead", sZh = "海加尔峰 · 深渊加拉里斯", sEn = "Hyjal · Gharalis",
      ic = "Interface\\Icons\\INV_Bracer_07", cats = { undead = true } },
    { id = 278229, zh = "裂魂法杖", en = "Soulrip Staff", loc = "INVTYPE_2HWEAPON", role = "spell", q = 4, ilvl = 70, val = 60,
      bZh = "施法触发98暗伤吸蓝，对亡灵3倍", bEn = "98 Shadow + Mana drain x3 vs Undead", sZh = "海加尔峰 · 凯瑟里斯", sEn = "Hyjal · Kathris",
      ic = "Interface\\Icons\\INV_Staff_30", cats = { undead = true } },
    { id = 278217, zh = "维拉恩多，腐烂切割者", en = "Wyr'raendor, the Rotcleaver", loc = "INVTYPE_2HWEAPON", role = "phys", q = 4, ilvl = 70, val = 55,
      bZh = "+30 对元素攻强 · 126自然伤对亡灵/植物3倍", bEn = "+30 AP vs Elem · x3 vs Undead", sZh = "海加尔峰 · 腐朽古树", sEn = "Hyjal · Ancient of Decay",
      ic = "Interface\\Icons\\INV_Axe_17", cats = { undead = true, elemental = true } },
    { id = 278221, zh = "日暮之刃", en = "Eventide Blade", loc = "INVTYPE_WEAPONMAINHAND", role = "spell", q = 4, ilvl = 70, val = 26,
      bZh = "+26 对亡灵法伤", bEn = "+26 SP vs Undead", sZh = "海加尔峰 · 阿娜拉·寒风", sEn = "Hyjal · Anara Chillwind",
      ic = "Interface\\Icons\\INV_Sword_27", cats = { undead = true } },
    { id = 278254, zh = "陨落守卫裹足", en = "Footwraps of the Fallen Watch", loc = "INVTYPE_FEET", armor = "cloth", role = "spell", q = 4, ilvl = 68, val = 19,
      bZh = "+19 对亡灵法伤", bEn = "+19 SP vs Undead", sZh = "海加尔峰 · 时光迷失营", sEn = "Hyjal · Time-Lost Battalion",
      ic = "Interface\\Icons\\INV_Boots_05", cats = { undead = true } },
    { id = 278260, zh = "怨灵之牙飞刀", en = "Wraithfang Knives", loc = "INVTYPE_THROWN", role = "phys", q = 4, ilvl = 70, val = 9,
      bZh = "+9 对亡灵攻强", bEn = "+9 AP vs Undead", sZh = "海加尔峰 · 时光迷失营", sEn = "Hyjal · Time-Lost Battalion",
      ic = "Interface\\Icons\\INV_ThrowingKnife_04", cats = { undead = true } },
    { id = 278440, zh = "林地图腾", en = "Totem of The Undergrove", loc = "INVTYPE_RELIC", cls = "SHAMAN", role = "phys", q = 4, ilvl = 68, val = 35,
      bZh = "对亡灵震击减少风暴打击CD 0.5秒", bEn = "Shock vs Undead -0.5s Stormstrike CD", sZh = "海加尔峰 · 深渊加拉里斯", sEn = "Hyjal · Gharalis",
      ic = "Interface\\Icons\\INV_Relics_TotemofRage", cats = { undead = true } },
    { id = 13382, zh = "便携火炮", en = "Cannonball Runner", loc = "INVTYPE_TRINKET", role = "any", q = 3, ilvl = 61, val = 40,
      bZh = "召唤血色火炮神圣伤害，对亡灵2倍", bEn = "Scarlet Cannon Holy dmg x2 vs Undead", sZh = "斯坦索姆主门 · 炮手威利", sEn = "Strat · Cannon Master Willey",
      ic = "Interface\\Icons\\INV_Misc_Bomb_04", cats = { undead = true } },

    -- ===== 龙类（海加尔峰 / 奥妮克希亚 / 1.60.1 DB2 实核） =====
    { id = 278461, zh = "塞卡瑞亚拉斯，碎天之刃", en = "Secare'alas, Edge of Shattering Skies", loc = "INVTYPE_WEAPON", role = "phys", q = 4, ilvl = 70, val = 80,
      bZh = "击中61自然伤害，对龙类/飞行3倍", bEn = "61 Nature proc x3 vs Dragonkin", sZh = "海加尔峰 · 缚梦者尼苏斯", sEn = "Hyjal · Nythus",
      ic = "Interface\\Icons\\INV_Weapon_ShortBlade_18", cats = { dragonkin = true } },
    { id = 22268, zh = "龙人能量徽章", en = "Draconic Infused Emblem", loc = "INVTYPE_TRINKET", role = "spell", q = 3, ilvl = 63, val = 60,
      bZh = "施法触发法伤加成，目标为龙类时翻倍", bEn = "Spell proc SP bonus (x2 vs Dragonkin)", sZh = "黑石塔上层 · 达基萨斯将军", sEn = "UBRS · Drakkisath",
      ic = "Interface\\Icons\\INV_Jewelry_Talisman_09", cats = { dragonkin = true } },
    { id = 278394, zh = "幼龙之根护肩", en = "Drake Root Pauldrons", loc = "INVTYPE_SHOULDER", armor = "plate", role = "phys", q = 4, ilvl = 72, val = 39,
      bZh = "+39 对龙类攻强", bEn = "+39 AP vs Dragonkin", sZh = "海加尔峰 · 缚梦者尼苏斯", sEn = "Hyjal · Nythus",
      ic = "Interface\\Icons\\INV_Shoulder_23", cats = { dragonkin = true } },
    { id = 278473, zh = "裂空护腕", en = "Sky-Shorn Bracers", loc = "INVTYPE_WRIST", armor = "mail", role = "phys", q = 4, ilvl = 72, val = 39,
      bZh = "+39 对龙类攻强", bEn = "+39 AP vs Dragonkin", sZh = "海加尔峰 · 缚梦者尼苏斯", sEn = "Hyjal · Nythus",
      ic = "Interface\\Icons\\INV_Bracer_17", cats = { dragonkin = true } },
    { id = 278476, zh = "鳞片树皮", en = "Bark of the Scale", loc = "INVTYPE_TRINKET", role = "spell", q = 4, ilvl = 72, val = 33,
      bZh = "+33 对龙类法伤 · +15 自然抗", bEn = "+33 SP vs Dragonkin · +15 NR", sZh = "海加尔峰 · 缚梦者尼苏斯", sEn = "Hyjal · Nythus",
      ic = "Interface\\Icons\\INV_Misc_MonsterScales_15", cats = { dragonkin = true, nr = true } },
    { id = 17064, zh = "龙鳞碎片", en = "Shard of the Scale", loc = "INVTYPE_TRINKET", role = "spell", q = 4, ilvl = 68, val = 33,
      bZh = "+33 对龙类法伤 · 杀龙回蓝", bEn = "+33 SP vs Dragonkin", sZh = "奥妮克希亚的巢穴 · 奥妮克希亚", sEn = "Onyxia's Lair · Onyxia",
      ic = "Interface\\Icons\\INV_Misc_MonsterScales_15", cats = { dragonkin = true } },
    { id = 228165, zh = "屠龙者的标枪", en = "Dragonslayer's Javelin", loc = "INVTYPE_THROWN", role = "phys", q = 4, ilvl = 70, val = 27,
      bZh = "+27 对龙类攻强 · +12 攻强", bEn = "+27 AP vs Dragonkin", sZh = "奥妮克希亚的巢穴 · 奥妮克希亚", sEn = "Onyxia's Lair · Onyxia",
      ic = "Interface\\Icons\\INV_Spear_07", cats = { dragonkin = true } },

    -- ===== 元素（海加尔峰 / 深穴 / 黑喉实核） =====
    { id = 280071, zh = "破焰护符", en = "Flamebreaker Talisman", loc = "INVTYPE_TRINKET", role = "phys", q = 3, ilvl = 61, val = 66,
      bZh = "+17 火抗 · 元素战使用敏捷+66", bEn = "+17 FR · +66 Agi near Elem", sZh = "黑喉要塞 · 不羁之魂", sEn = "Blackmaw · Unbound",
      ic = "Interface\\Icons\\INV_Jewelry_Talisman_05", cats = { elemental = true, fr = true } },
    { id = 278227, zh = "恐泥手斧", en = "Dreadmire Hatchet", loc = "INVTYPE_WEAPON", role = "phys", q = 4, ilvl = 70, val = 42,
      bZh = "+42 对元素攻强", bEn = "+42 AP vs Elementals", sZh = "海加尔峰 · 老暮暗潜伏者", sEn = "Hyjal · Old Gloomlurker",
      ic = "Interface\\Icons\\INV_Axe_12", cats = { elemental = true } },
    { id = 278919, zh = "脉行者长靴", en = "Pulsewalker Boots", loc = "INVTYPE_FEET", armor = "mail", role = "phys", q = 4, ilvl = 65, val = 39,
      bZh = "+39 对元素攻强", bEn = "+39 AP vs Elementals", sZh = "深穴 · 阿梅斯拉克斯", sEn = "Barrow Deeps · Amethrax",
      ic = "Interface\\Icons\\INV_Boots_Chain_07", cats = { elemental = true } },
    { id = 278421, zh = "迷途护肩", en = "Spaulders of Lost Paths", loc = "INVTYPE_SHOULDER", armor = "leather", role = "phys", q = 4, ilvl = 65, val = 36,
      bZh = "+36 对元素攻强", bEn = "+36 AP vs Elementals", sZh = "海加尔峰 · 老暮暗潜伏者", sEn = "Hyjal · Old Gloomlurker",
      ic = "Interface\\Icons\\INV_Shoulder_24", cats = { elemental = true } },
    { id = 278419, zh = "老暮暗潜伏者之眼", en = "Old Gloomlurker Eye", loc = "INVTYPE_TRINKET", role = "spell", q = 4, ilvl = 65, val = 35,
      bZh = "+35 对元素法伤 · +15 自然抗", bEn = "+35 SP vs Elem · +15 NR", sZh = "海加尔峰 · 老暮暗潜伏者", sEn = "Hyjal · Old Gloomlurker",
      ic = "Interface\\Icons\\INV_Misc_Gem_Emerald_02", cats = { elemental = true, nr = true } },
    { id = 278937, zh = "闪步长靴", en = "Flickerstep Treads", loc = "INVTYPE_FEET", armor = "mail", role = "phys", q = 4, ilvl = 70, val = 33,
      bZh = "+33 对元素攻强", bEn = "+33 AP vs Elementals", sZh = "深穴 · 德琳娜·歌木", sEn = "Barrow Deeps · Del'lynar",
      ic = "Interface\\Icons\\INV_Boots_02", cats = { elemental = true } },
    { id = 278918, zh = "宝石匠之握", en = "Gemcutter's Grips", loc = "INVTYPE_HAND", armor = "mail", role = "phys", q = 4, ilvl = 65, val = 33,
      bZh = "+33 对元素攻强", bEn = "+33 AP vs Elementals", sZh = "深穴 · 阿梅斯拉克斯", sEn = "Barrow Deeps · Amethrax",
      ic = "Interface\\Icons\\INV_Gauntlets_25", cats = { elemental = true } },
    { id = 278214, zh = "破根战靴", en = "Rootbreaker Boots", loc = "INVTYPE_FEET", armor = "plate", role = "phys", q = 4, ilvl = 65, val = 30,
      bZh = "+30 对元素攻强", bEn = "+30 AP vs Elementals", sZh = "海加尔峰 · 班达拉尔", sEn = "Hyjal · Bandalar",
      ic = "Interface\\Icons\\INV_Boots_Plate_05", cats = { elemental = true } },
    { id = 278454, zh = "星界之刺匕首", en = "Astralthorn Dagger", loc = "INVTYPE_WEAPONMAINHAND", role = "spell", q = 4, ilvl = 70, val = 28,
      bZh = "+28 对元素法伤", bEn = "+28 SP vs Elementals", sZh = "海加尔峰 · 荆棘议会", sEn = "Hyjal · Council of Thorns",
      ic = "Interface\\Icons\\INV_Weapon_ShortBlade_15", cats = { elemental = true } },
    { id = 278251, zh = "枯皮链甲", en = "Blightbark Hauberk", loc = "INVTYPE_CHEST", armor = "mail", role = "spell", q = 4, ilvl = 65, val = 16,
      bZh = "+16 对元素法伤", bEn = "+16 SP vs Elementals", sZh = "海加尔峰 · 腐朽古树", sEn = "Hyjal · Ancient of Decay",
      ic = "Interface\\Icons\\INV_Chest_Chain_15", cats = { elemental = true } },

    -- ===== 人型（海加尔峰 / 深穴 / 黑龙 / 无限本实核） =====
    { id = 278478, zh = "泰梅拉伯，清算巨剑", en = "Temerabor, Greatsword of Reckoning", loc = "INVTYPE_2HWEAPON", role = "phys", q = 4, ilvl = 70, val = 60,
      bZh = "+60 对人型攻强", bEn = "+60 AP vs Humanoids", sZh = "海加尔峰 · 荒野之王", sEn = "Hyjal · Wild King",
      ic = "Interface\\Icons\\INV_Sword_39", cats = { humanoid = true } },
    { id = 278944, zh = "必然护腰", en = "Waistguard of the Inexorable", loc = "INVTYPE_WAIST", armor = "plate", role = "phys", q = 4, ilvl = 72, val = 51,
      bZh = "+51 对人型攻强", bEn = "+51 AP vs Humanoids", sZh = "深穴 · 索尼亚·暗幽", sEn = "Barrow Deeps · Sonya",
      ic = "Interface\\Icons\\INV_Belt_13", cats = { humanoid = true } },
    { id = 278655, zh = "邪爪护手", en = "Felclaw Gauntlets", loc = "INVTYPE_HAND", armor = "mail", role = "phys", q = 4, ilvl = 72, val = 45,
      bZh = "+45 对人型攻强", bEn = "+45 AP vs Humanoids", sZh = "深穴 · 乌姆布里诺斯", sEn = "Barrow Deeps · Umbrinoth",
      ic = "Interface\\Icons\\INV_Gauntlets_25", cats = { humanoid = true } },
    { id = 278555, zh = "深痕碎指锤", en = "Deepscar Knucklebreaker", loc = "INVTYPE_WEAPON", role = "phys", q = 4, ilvl = 70, val = 42,
      bZh = "+42 对人型攻强", bEn = "+42 AP vs Humanoids", sZh = "深穴 · 寒嚎", sEn = "Barrow Deeps · Chillhowl",
      ic = "Interface\\Icons\\INV_Mace_08", cats = { humanoid = true } },
    { id = 278980, zh = "猎人的战利品", en = "Hunter's Trophy", loc = "INVTYPE_NECK", role = "phys", q = 4, ilvl = 72, val = 33,
      bZh = "+33 对人型攻强", bEn = "+33 AP vs Humanoids", sZh = "深穴 · 索尼亚·暗幽", sEn = "Barrow Deeps · Sonya",
      ic = "Interface\\Icons\\INV_Jewelry_Necklace_06", cats = { humanoid = true } },
    { id = 278976, zh = "最终审判软靴", en = "Footpads of Final Judgment", loc = "INVTYPE_FEET", armor = "cloth", role = "spell", q = 4, ilvl = 72, val = 30,
      bZh = "+30 对人型法伤", bEn = "+30 SP vs Humanoids", sZh = "深穴 · 索尼亚·暗幽", sEn = "Barrow Deeps · Sonya",
      ic = "Interface\\Icons\\INV_Boots_05", cats = { humanoid = true } },
    { id = 278553, zh = "普瑞斯托的步伐", en = "Prestor's Stride", loc = "INVTYPE_LEGS", armor = "mail", role = "phys", q = 4, ilvl = 68, val = 30,
      bZh = "+30 对人型攻强", bEn = "+30 AP vs Humanoids", sZh = "奥妮克希亚的巢穴 · 奥妮克希亚", sEn = "Onyxia's Lair · Onyxia",
      ic = "Interface\\Icons\\INV_Pants_Mail_15", cats = { humanoid = true } },
    { id = 18205, zh = "艾斯卡达尔的项圈", en = "Eskhandar's Collar", loc = "INVTYPE_NECK", role = "phys", q = 4, ilvl = 68, val = 27,
      bZh = "+27 对人型攻强", bEn = "+27 AP vs Humanoids", sZh = "奥妮克希亚的巢穴 · 奥妮克希亚", sEn = "Onyxia's Lair · Onyxia",
      ic = "Interface\\Icons\\INV_Belt_14", cats = { humanoid = true } },
    { id = 278541, zh = "无拘野兽外衣", en = "Vest of Unshackled Beasts", loc = "INVTYPE_CHEST", armor = "cloth", role = "spell", q = 4, ilvl = 68, val = 21,
      bZh = "+21 对人型法伤", bEn = "+21 SP vs Humanoids", sZh = "海加尔峰 · 长者敏德雷尔", sEn = "Hyjal · Elder Minderel",
      ic = "Interface\\Icons\\INV_Chest_Cloth_17", cats = { humanoid = true } },
    { id = 276738, zh = "卡特琳娜的匕首", en = "Katrina's Dagger", loc = "INVTYPE_WEAPON", role = "phys", q = 3, ilvl = 54, val = 21,
      bZh = "+21 对人型攻强 · +7 敏 +6 躲闪", bEn = "+21 AP vs Humanoid", sZh = "奥卡兹监狱 · 卡特琳娜", sEn = "Alcaz · Katrina",
      ic = "Interface\\Icons\\INV_Weapon_ShortBlade_05", cats = { humanoid = true } },
    { id = 275007, zh = "莫格的猛击", en = "Morg's Strike", loc = "INVTYPE_WEAPON", role = "phys", q = 3, ilvl = 47, val = 18,
      bZh = "+18 对人型攻强 · +5 敏 +6 耐", bEn = "+18 AP vs Humanoid", sZh = "克罗多克要塞 · 监工莫格", sEn = "Krodok · Morg",
      ic = "Interface\\Icons\\INV_Gauntlets_05", cats = { humanoid = true } },
    { id = 18204, zh = "艾斯卡达尔的毛皮", en = "Eskhandar's Pelt", loc = "INVTYPE_CLOAK", role = "phys", q = 4, ilvl = 65, val = 15,
      bZh = "+15 对人型攻强", bEn = "+15 AP vs Humanoids", sZh = "深穴 · 寒嚎", sEn = "Barrow Deeps · Chillhowl",
      ic = "Interface\\Icons\\INV_Misc_Cape_07", cats = { humanoid = true } },

    -- ===== 巨人（深穴 / 1.60.1 DB2 实核） =====
    { id = 278614, zh = "层岩尖刺", en = "Strataspike", loc = "INVTYPE_2HWEAPON", role = "phys", q = 4, ilvl = 70, val = 42,
      bZh = "+42 对巨人攻强", bEn = "+42 AP vs Giants", sZh = "深穴 · 阿梅斯拉克斯", sEn = "Barrow Deeps · Amethrax",
      ic = "Interface\\Icons\\INV_Spear_08", cats = { giant = true } },
    { id = 8708, zh = "技艺之锤", en = "Hammer of Expertise", loc = "INVTYPE_WEAPONMAINHAND", role = "phys", q = 3, ilvl = 50, val = 35,
      bZh = "112火伤，对山岭巨人/土火元素3倍", bEn = "112 Fire x3 vs Mountain Giants/Elem", sZh = "锻造 / 经典掉落", sEn = "Classic Drop",
      ic = "Interface\\Icons\\INV_Hammer_09", cats = { giant = true, elemental = true } },

    -- ===== 兽人（1.60.1 DB2 全量实核：黑手饰物 / 维姆萨拉克之心 / 反对者等） =====
    { id = 13965, zh = "黑手饰物", en = "Blackhand's Breadth", loc = "INVTYPE_TRINKET", role = "phys", q = 3, ilvl = 63, val = 90,
      bZh = "标记目标爆击+5%，对兽人/食人魔翻倍(+10%)", bEn = "Mark +5% Crit (x2 vs Orcs/Ogres)", sZh = "黑石塔上层 · 达基萨斯任务", sEn = "UBRS · General Drakkisath Quest",
      ic = "Interface\\Icons\\INV_Misc_ArmorKit_09", cats = { orc = true } },
    { id = 22321, zh = "维姆萨拉克之心", en = "Heart of Wyrmthalak", loc = "INVTYPE_TRINKET", role = "phys", q = 3, ilvl = 61, val = 80,
      bZh = "近战/远程命中140火伤，对兽人提高至3倍", bEn = "Proc 140 Fire (x3 vs Orcs)", sZh = "黑石塔下层 · 维姆萨拉克", sEn = "LBRS · Overlord Wyrmthalak",
      ic = "Interface\\Icons\\INV_Misc_Gem_Bloodstone_01", cats = { orc = true } },
    { id = 11684, zh = "反对者", en = "Ironfoe", loc = "INVTYPE_WEAPONMAINHAND", role = "phys", q = 4, ilvl = 60, val = 75,
      bZh = "命中触发额外攻击，对兽人触发几率2倍", bEn = "Extra attack proc (x2 chance vs Orcs)", sZh = "黑石深渊 · 达格兰·索瑞森大帝", sEn = "BRD · Emperor Thaurissan",
      ic = "Interface\\Icons\\Spell_Frost_FrostBrand", cats = { orc = true } },
    { id = 13198, zh = "巴什古德拳套", en = "Hurd Smasher", loc = "INVTYPE_WEAPON", role = "phys", q = 3, ilvl = 60, val = 45,
      bZh = "命中击晕目标，兽人/食人魔昏迷时间2倍", bEn = "Stun proc (x2 duration vs Orcs/Ogres)", sZh = "黑石塔下层 · 霍克·巴什古德", sEn = "LBRS · Halycon / Bashguud",
      ic = "Interface\\Icons\\INV_Gauntlets_11", cats = { orc = true } },
    { id = 11816, zh = "安格弗的战斧", en = "Angerforge's Battle Axe", loc = "INVTYPE_2HWEAPON", role = "phys", q = 3, ilvl = 56, val = 40,
      bZh = "109物理伤害，对兽人/巨魔2倍并惊恐", bEn = "109 Phys dmg (x2 & fear vs Orcs/Trolls)", sZh = "黑石深渊 · 安格弗将军", sEn = "BRD · General Angerforge",
      ic = "Interface\\Icons\\INV_Weapon_Halberd_06", cats = { orc = true } },

    -- ===== 机械（1.60.1 DB2 实核） =====
    { id = 18537, zh = "反击磁石", en = "Counterattack Lodestone", loc = "INVTYPE_TRINKET", role = "phys", q = 3, ilvl = 63, val = 60,
      bZh = "+30 攻强，目标为机械单位时翻倍(+60)", bEn = "+30 AP (x2 vs Mechanical)", sZh = "厄运之槌北区 · 贡品", sEn = "DM North · Tribute",
      ic = "Interface\\Icons\\INV_Stone_02", cats = { mechanical = true } },
    { id = 9446, zh = "电刑器的腿", en = "Electrocutioner Leg", loc = "INVTYPE_WEAPONMAINHAND", role = "phys", q = 3, ilvl = 34, val = 28,
      bZh = "28自然伤害，对机械目标2倍伤害", bEn = "28 Nature dmg (x2 vs Mechanical)", sZh = "诺莫瑞根 · 电刑器6000型", sEn = "Gnomeregan · Electrocutioner",
      ic = "Interface\\Icons\\INV_Sword_30", cats = { mechanical = true } },

    -- ===== 森林/草地 3 倍（1.60.1 DB2 全量实核） =====
    { id = 270275, zh = "净化过的邪枝徽章", en = "Cleansed Vilebranch Medallion", loc = "INVTYPE_TRINKET", role = "phys", q = 3, ilvl = 51, val = 42,
      bZh = "森林/草地 3倍 (+42 攻强)", bEn = "Forest/Grass 3x (+42 AP)", sZh = "辛特兰 / 海加尔任务", sEn = "Hinterlands / Hyjal Quest",
      ic = "Interface\\Icons\\INV_Misc_Coin_09", cats = { hyjal = true } },
    { id = 19120, zh = "卫兵队长符文", en = "Rune of the Guard Captain", loc = "INVTYPE_TRINKET", role = "phys", q = 3, ilvl = 51, val = 42,
      bZh = "森林/草地 3倍 (+42 攻强 · 部落)", bEn = "Forest/Grass 3x (+42 AP)", sZh = "辛特兰 · 部落任务", sEn = "Hinterlands Quest (H)",
      ic = "Interface\\Icons\\INV_Misc_Rune_07", cats = { hyjal = true } },
    { id = 270276, zh = "净化过的邪枝塑像", en = "Cleansed Vilebranch Icon", loc = "INVTYPE_TRINKET", role = "spell", q = 3, ilvl = 51, val = 24,
      bZh = "森林/草地 3倍 (+24 法伤治疗)", bEn = "Forest/Grass 3x (+24 SP)", sZh = "辛特兰 / 海加尔任务", sEn = "Hinterlands / Hyjal Quest",
      ic = "Interface\\Icons\\INV_Jewelry_Talisman_07", cats = { hyjal = true } },
    { id = 270225, zh = "卫兵队长的项链", en = "Jewel of the Guard Captain", loc = "INVTYPE_TRINKET", role = "spell", q = 3, ilvl = 51, val = 24,
      bZh = "森林/草地 3倍 (+24 法伤治疗 · 部落)", bEn = "Forest/Grass 3x (+24 SP)", sZh = "辛特兰 · 部落任务", sEn = "Hinterlands Quest (H)",
      ic = "Interface\\Icons\\INV_Jewelry_Necklace_09", cats = { hyjal = true } },
    { id = 270226, zh = "黄金香蕉", en = "Golden Banana", loc = "INVTYPE_TRINKET", role = "any", q = 3, ilvl = 50, val = 32,
      bZh = "使用全属性+16，森林/草地效果与时长翻倍", bEn = "Use +16 All Stats (x2 in Forest/Grass)", sZh = "无限服任务 / 掉落", sEn = "Forever Quest / Drop",
      ic = "Interface\\Icons\\INV_Misc_Food_24", cats = { hyjal = true } },
    { id = 272061, zh = "暗矛巫毒护符", en = "Darkspear Voodoo Charm", loc = "INVTYPE_TRINKET", role = "spell", q = 3, ilvl = 53, val = 20,
      bZh = "5回5蓝，森林/草地额外大幅回蓝", bEn = "MP5 + bonus MP5 in Forest/Grass", sZh = "无限服任务（部落）", sEn = "Forever Quest (H)",
      ic = "Interface\\Icons\\INV_Jewelry_Talisman_08", cats = { hyjal = true } },
    { id = 271903, zh = "强化印记", en = "Empowered Seal", loc = "INVTYPE_TRINKET", role = "spell", q = 3, ilvl = 53, val = 20,
      bZh = "5回5蓝，森林/草地额外大幅回蓝", bEn = "MP5 + bonus MP5 in Forest/Grass", sZh = "无限服任务（联盟）", sEn = "Forever Quest (A)",
      ic = "Interface\\Icons\\INV_Jewelry_Talisman_08", cats = { hyjal = true } },
    { id = 272060, zh = "无情袭击者之印", en = "Seal of the Relentless Raider", loc = "INVTYPE_TRINKET", role = "any", q = 3, ilvl = 53, val = 18,
      bZh = "全抗+4，森林/草地额外全抗", bEn = "+4 All Res + bonus in Forest/Grass", sZh = "无限服任务（部落）", sEn = "Forever Quest (H)",
      ic = "Interface\\Icons\\INV_Misc_Rune_06", cats = { hyjal = true } },
    { id = 271906, zh = "志愿者的好运符", en = "Volunteer's Lucky Charm", loc = "INVTYPE_TRINKET", role = "any", q = 3, ilvl = 53, val = 18,
      bZh = "全抗+4，森林/草地额外全抗", bEn = "+4 All Res + bonus in Forest/Grass", sZh = "无限服任务（联盟）", sEn = "Forever Quest (A)",
      ic = "Interface\\Icons\\INV_Misc_Rune_06", cats = { hyjal = true } },

    -- ===== 四系抗性（海加尔/深穴/奥妮克希亚实核 + 经典高抗件均走客户端实时核验） =====
    { id = 278991, zh = "远古裁决", en = "Ancient Verdict", loc = "INVTYPE_2HWEAPON", role = "any", q = 4, ilvl = 65, val = 15,
      bZh = "+15 自然抗性", bEn = "+15 Nature Res", sZh = "深穴 · 小怪", sEn = "Barrow Deeps · Trash",
      ic = "Interface\\Icons\\INV_Hammer_04", cats = { nr = true } },
    { id = 18406, zh = "奥妮克希亚血牙护符", en = "Onyxia Blood Talisman", loc = "INVTYPE_TRINKET", role = "any", q = 4, ilvl = 68, val = 25,
      bZh = "+25 火焰抗性", bEn = "+25 Fire Res", sZh = "奥妮克希亚头颅任务", sEn = "Onyxia Head Quest",
      ic = "Interface\\Icons\\INV_Misc_Gem_Bloodstone_02", cats = { fr = true } },
    { id = 278939, zh = "悬垂之丝", en = "The Hanging Thread", loc = "INVTYPE_TRINKET", role = "any", q = 4, ilvl = 68, val = 15,
      bZh = "+15 暗影抗性", bEn = "+15 Shadow Res", sZh = "深穴 · 恐惧织网者卡莉丝", sEn = "Barrow Deeps · Khalith",
      ic = "Interface\\Icons\\INV_Misc_Web_01", cats = { sr = true } },
    { id = 278294, zh = "暮歌皮裤", en = "Dusksong Dungarees", loc = "INVTYPE_LEGS", armor = "leather", role = "any", q = 4, ilvl = 70, val = 15,
      bZh = "+15 暗影抗性", bEn = "+15 Shadow Res", sZh = "海加尔峰 · 希尔维斯特里斯·暮歌", sEn = "Hyjal · Sylvestris",
      ic = "Interface\\Icons\\INV_Pants_06", cats = { sr = true } },
    { id = 278228, zh = "悔恨长戟", en = "Halberd of Regret", loc = "INVTYPE_2HWEAPON", role = "any", q = 4, ilvl = 70, val = 13,
      bZh = "+13 暗影抗性", bEn = "+13 Shadow Res", sZh = "海加尔峰 · 深渊加拉里斯", sEn = "Hyjal · Gharalis",
      ic = "Interface\\Icons\\INV_Spear_07", cats = { sr = true } },
    { id = 12609, zh = "幻色裹衣", en = "Polychromatic Visionwrap", loc = "INVTYPE_CHEST", armor = "cloth", role = "any", q = 3, ilvl = 61, val = 20,
      bZh = "+20 全抗性（自然/火/冰/暗/奥）", bEn = "+20 All Resistances", sZh = "黑石塔上层 · 索拉卡·火冠", sEn = "UBRS · Solakar",
      ic = "Interface\\Icons\\INV_Chest_Cloth_17", cats = { nr = true, fr = true, frost = true, sr = true } },
    { id = 13533, zh = "酸蚀肩甲", en = "Acid-Etched Pauldrons", loc = "INVTYPE_SHOULDER", armor = "plate", role = "any", q = 2, ilvl = 61, val = 20,
      bZh = "+20 自然抗性", bEn = "+20 Nature Res", sZh = "斯坦索姆侧门 · 奈鲁布恩坎", sEn = "Strat · Nerub'enkan",
      ic = "Interface\\Icons\\INV_Shoulder_23", cats = { nr = true } },
    { id = 13530, zh = "蛛牙长靴", en = "Fangdrip Runners", loc = "INVTYPE_FEET", armor = "cloth", role = "any", q = 2, ilvl = 61, val = 20,
      bZh = "+20 自然抗性", bEn = "+20 Nature Res", sZh = "斯坦索姆侧门 · 奈鲁布恩坎", sEn = "Strat · Nerub'enkan",
      ic = "Interface\\Icons\\INV_Boots_05", cats = { nr = true } },
    { id = 13531, zh = "地穴行者护腿", en = "Crypt Stalker Leggings", loc = "INVTYPE_LEGS", armor = "leather", role = "any", q = 2, ilvl = 61, val = 18,
      bZh = "+18 自然抗性 · +18 暗影抗性", bEn = "+18 NR · +18 SR", sZh = "斯坦索姆侧门 · 奈鲁布恩坎", sEn = "Strat · Nerub'enkan",
      ic = "Interface\\Icons\\INV_Pants_06", cats = { nr = true, sr = true } },
    { id = 18344, zh = "石化树皮护手", en = "Stonebark Gauntlets", loc = "INVTYPE_HAND", armor = "leather", role = "any", q = 3, ilvl = 59, val = 16,
      bZh = "+16 自然抗性 · +10 敏/耐", bEn = "+16 NR · +10 Agi/Sta", sZh = "厄运之槌东 · 小怪", sEn = "DM East · Trash",
      ic = "Interface\\Icons\\INV_Gauntlets_23", cats = { nr = true } },
    { id = 13529, zh = "奈鲁布恩坎的壳", en = "Husk of Nerub'enkan", loc = "INVTYPE_SHIELD", armor = "shield", role = "any", q = 3, ilvl = 61, val = 15,
      bZh = "+15 自然抗性 · +10 耐力", bEn = "+15 NR · +10 Sta", sZh = "斯坦索姆侧门 · 奈鲁布恩坎", sEn = "Strat · Nerub'enkan",
      ic = "Interface\\Icons\\INV_Shield_02", cats = { nr = true } },
    { id = 12905, zh = "野火斗篷", en = "Wildfire Cape", loc = "INVTYPE_CLOAK", role = "any", q = 3, ilvl = 61, val = 20,
      bZh = "+20 火焰抗性", bEn = "+20 Fire Res", sZh = "黑石塔上层 · 烈焰卫士艾博希尔", sEn = "UBRS · Emberseer",
      ic = "Interface\\Icons\\INV_Misc_Cape_18", cats = { fr = true } },
    { id = 13527, zh = "熔岩行者胫甲", en = "Lavawalker Greaves", loc = "INVTYPE_FEET", armor = "plate", role = "any", q = 2, ilvl = 62, val = 20,
      bZh = "+20 火焰抗性", bEn = "+20 Fire Res", sZh = "斯坦索姆侧门 · 苍白的玛勒基", sEn = "Strat · Maleki",
      ic = "Interface\\Icons\\INV_Boots_Plate_05", cats = { fr = true } },
    { id = 13526, zh = "火痕束带", en = "Flamescarred Girdle", loc = "INVTYPE_WAIST", armor = "leather", role = "any", q = 2, ilvl = 62, val = 20,
      bZh = "+20 火焰抗性", bEn = "+20 Fire Res", sZh = "斯坦索姆侧门 · 苍白的玛勒基", sEn = "Strat · Maleki",
      ic = "Interface\\Icons\\INV_Belt_13", cats = { fr = true } },
    { id = 18047, zh = "烈焰行者", en = "Flame Walkers", loc = "INVTYPE_FEET", armor = "mail", role = "any", q = 3, ilvl = 62, val = 18,
      bZh = "+18 火焰抗性 · +1% 躲闪", bEn = "+18 FR · +1% Dodge", sZh = "黑石塔上层 · 古拉鲁克", sEn = "UBRS · Goraluk",
      ic = "Interface\\Icons\\INV_Boots_02", cats = { fr = true } },
    { id = 13369, zh = "火焰远行之靴", en = "Fire Striders", loc = "INVTYPE_FEET", armor = "cloth", role = "spell", q = 3, ilvl = 63, val = 15,
      bZh = "+15 火抗 · +29 火焰法伤", bEn = "+15 FR · +29 Fire SP", sZh = "斯坦索姆主门 · 巴纳扎尔", sEn = "Strat · Balnazzar",
      ic = "Interface\\Icons\\INV_Boots_05", cats = { fr = true } },
    { id = 11808, zh = "烈焰之环", en = "Circle of Flame", loc = "INVTYPE_HEAD", armor = "cloth", role = "spell", q = 4, ilvl = 59, val = 15,
      bZh = "+15 火焰抗性 · +20 耐力", bEn = "+15 FR · +20 Sta", sZh = "黑石深渊 · 弗莱拉斯大使", sEn = "BRD · Flamelash",
      ic = "Interface\\Icons\\Spell_Fire_Fire", cats = { fr = true } },
    { id = 13535, zh = "冰冷幻影长袍", en = "Coldtouch Robe", loc = "INVTYPE_CHEST", armor = "cloth", role = "any", q = 2, ilvl = 60, val = 20,
      bZh = "+20 冰霜抗性 · +13 奥抗", bEn = "+20 FrR · +13 AR", sZh = "斯坦索姆侧门 · 安娜丝塔丽", sEn = "Strat · Anastari",
      ic = "Interface\\Icons\\INV_Chest_Cloth_25", cats = { frost = true } },
    { id = 13537, zh = "冰鳞护腕", en = "Chillhide Bracers", loc = "INVTYPE_WRIST", armor = "leather", role = "any", q = 2, ilvl = 60, val = 15,
      bZh = "+15 冰霜抗性", bEn = "+15 Frost Res", sZh = "斯坦索姆侧门 · 安娜丝塔丽", sEn = "Strat · Anastari",
      ic = "Interface\\Icons\\INV_Bracer_07", cats = { frost = true } },
    { id = 13525, zh = "暗缚之指", en = "Darkbind Grips", loc = "INVTYPE_HAND", armor = "cloth", role = "any", q = 2, ilvl = 62, val = 20,
      bZh = "+20 暗影抗性", bEn = "+20 Shadow Res", sZh = "斯坦索姆侧门 · 苍白的玛勒基", sEn = "Strat · Maleki",
      ic = "Interface\\Icons\\INV_Gauntlets_18", cats = { sr = true } },
    { id = 18718, zh = "大十字军的头盔", en = "Grand Crusader's Helm", loc = "INVTYPE_HEAD", armor = "plate", role = "any", q = 3, ilvl = 63, val = 15,
      bZh = "+15 暗影抗性 · +16 力/耐", bEn = "+15 SR · +16 Str/Sta", sZh = "斯坦索姆主门 · 巴纳扎尔", sEn = "Strat · Balnazzar",
      ic = "Interface\\Icons\\INV_Helmet_10", cats = { sr = true } },
    { id = 18760, zh = "妖术指环", en = "Necromantic Band", loc = "INVTYPE_FINGER", role = "any", q = 3, ilvl = 62, val = 15,
      bZh = "+15 暗影抗性 · 生命回复+17", bEn = "+15 SR · +17 HP5", sZh = "通灵学院 · 死亡骑士达克雷尔", sEn = "Scholo · Darkreaver",
      ic = "Interface\\Icons\\INV_Jewelry_Ring_09", cats = { sr = true } },
    { id = 13528, zh = "暮色虚空护腕", en = "Twilight Void Bracers", loc = "INVTYPE_WRIST", armor = "mail", role = "any", q = 2, ilvl = 62, val = 15,
      bZh = "+15 暗影抗性", bEn = "+15 Shadow Res", sZh = "斯坦索姆侧门 · 苍白的玛勒基", sEn = "Strat · Maleki",
      ic = "Interface\\Icons\\INV_Bracer_07", cats = { sr = true } },
    { id = 18340, zh = "幻像护符", en = "Eidolon Talisman", loc = "INVTYPE_NECK", role = "any", q = 3, ilvl = 59, val = 15,
      bZh = "+15 暗影抗性 · +9 耐力", bEn = "+15 SR · +9 Sta", sZh = "厄运之槌东 · 小怪", sEn = "DM East · Trash",
      ic = "Interface\\Icons\\INV_Jewelry_Talisman_14", cats = { sr = true } },
    { id = 17061, zh = "朱诺之影", en = "Juno's Shadow", loc = "INVTYPE_CLOAK", role = "any", q = 3, ilvl = 58, val = 15,
      bZh = "+15 暗影抗性 · +10 耐力", bEn = "+15 SR · +10 Sta", sZh = "斯坦索姆主门 · 小怪", sEn = "Strat · Trash",
      ic = "Interface\\Icons\\INV_Misc_Cape_20", cats = { sr = true } },
}
BG.CATALOG = CATALOG
local CATALOG_BY_ID = {}
for _, it in ipairs(CATALOG) do CATALOG_BY_ID[it.id] = it end

local RES_PATS = {
    nr    = { "自然抗性", "Nature Resistance" },
    fr    = { "火焰抗性", "Fire Resistance" },
    frost = { "冰霜抗性", "Frost Resistance" },
    sr    = { "暗影抗性", "Shadow Resistance" },
}

local function canWearArmor(armor, cls)
    if not armor then return true end
    if armor == "shield" then return CLS_SHIELD[cls or ""] == true end
    local need = ARMOR_LV[armor]
    local my = CLS_ARMOR[cls or ""]
    if need == nil or my == nil then return true end
    return need <= my
end

local function parseLiveCats(lns)
    local extra, txts = {}, {}
    for _, ln in ipairs(lns or {}) do
        local t = ln.t
        if type(t) == "string" and not ln.red then
            local ts, _, vl, ctx = BG.ParseLine(t)
            if ts then
                for ck in pairs(ts) do
                    if (vl or 0) >= (extra[ck] or 0) then extra[ck], txts[ck] = vl or 10, ctx end
                end
            end
            if t:find("所有抗性", 1, true) or t:find("所有魔法抗性", 1, true) or t:find("All Resistances", 1, true) then
                local rv = tonumber(t:match("([0-9]+)")) or 0
                if rv >= 10 then
                    for rk in pairs(RES_PATS) do
                        if rv >= (extra[rk] or 0) then
                            extra[rk] = rv
                            txts[rk] = string.format("+%d %s", rv, L("全抗性", "All Resistances"))
                        end
                    end
                end
            else
                for rk, kws in pairs(RES_PATS) do
                    if t:find(kws[1], 1, true) or t:find(kws[2], 1, true) then
                        local rv = tonumber(t:match("([0-9]+)")) or 0
                        if rv >= 10 and rv >= (extra[rk] or 0) then
                            extra[rk] = rv
                            txts[rk] = string.format("+%d %s", rv, L(kws[1], kws[2]))
                        end
                    end
                end
            end
            if t:find("森林", 1, true) or t:find("草地", 1, true) or t:lower():find("forest", 1, true) or t:lower():find("grassland", 1, true) then
                if not extra.hyjal then extra.hyjal, txts.hyjal = 40, t end
            end
        end
    end
    return extra, txts
end

local function parseExtraCats(lns, id)
    local extra, txts = parseLiveCats(lns)
    -- 仅当客户端未返回任何提示行（尚未缓存）时，才回退到静态分类表；只要读到了实机提示，严格以无限服实机词条为准！
    if #(lns or {}) == 0 and id then
        local catIt = CATALOG_BY_ID[id]
        if catIt and catIt.cats then
            for ck in pairs(catIt.cats) do
                extra[ck] = catIt.val or 15
                txts[ck] = L(catIt.bZh, catIt.bEn)
            end
        end
    end
    return extra, txts
end

local liveItemCache = {}   -- [id] = { hasTip = bool, extra = {}, txts = {} }
local liveReqQueued = false
local function liveItemCats(id)
    if liveItemCache[id] then return liveItemCache[id] end
    local TI = rawget(_G, "C_TooltipInfo")
    if not (TI and TI.GetItemByID) then return nil end
    local ok, d = pcall(TI.GetItemByID, id)
    if ok and type(d) == "table" and type(d.lines) == "table" and #d.lines > 1 then
        local lns = {}
        for i, ln in ipairs(d.lines) do
            if i > 1 then lns[#lns + 1] = { t = clean(ln.leftText), red = false } end
        end
        local extra, txts = parseLiveCats(lns)
        local res = { hasTip = true, extra = extra, txts = txts }
        liveItemCache[id] = res
        return res
    end
    if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, id)
        if not liveReqQueued and C_Timer and C_Timer.After then
            liveReqQueued = true
            C_Timer.After(0.4, function()
                liveReqQueued = false
                if BG.catFrame and BG.catFrame:IsShown() then BG.RefreshCatalog() end
            end)
        end
    end
    return nil
end

-- 汇总指定分类下的全部推荐项（背包实时扫描 + 身上穿戴 + 精选库），同时统计各分类包内未穿戴件数
function BG.CatalogEntries(catKey, opts)
    opts = opts or {}
    local role = wantRole()
    local cls
    if UnitClass then _, cls = UnitClass("player") end
    cls = clean(cls) or ""
    local worn = wornIds()
    local bagMap, bagCounts = {}, {}

    local C = rawget(_G, "C_Container")
    local nslots = (C and C.GetContainerNumSlots) or GetContainerNumSlots
    local cinfo = (C and C.GetContainerItemInfo) or GetContainerItemInfo
    if nslots and cinfo then
        local maxBag = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
        for b = 0, maxBag do
            local n = tonumber(call(nslots, b)) or 0
            for s = 1, n do
                local ok, a, _, _, _, _, _, link, _, _, iid = pcall(cinfo, b, s)
                local id, lk
                if ok and type(a) == "table" then id, lk = tonumber(clean(a.itemID)), clean(a.hyperlink)
                elseif ok then lk = clean(link); id = tonumber(clean(iid)) or (type(lk) == "string" and tonumber(lk:match("item:(%d+)"))) end
                if id and not bagMap[id] then
                    local ii = itemMeta(lk or id)
                    if ii and LOC_SLOT[ii.loc] then
                        local lns = bagTipLines(b, s, ii.link or lk)
                        local hasRed = false
                        for _, ln in ipairs(lns) do if ln.red then hasRed = true; break end end
                        if isUsable(ii.reqLv, hasRed) then
                            local extra, txts = parseExtraCats(lns, id)
                            if next(extra) ~= nil then
                                bagMap[id] = { bag = b, slot = s, id = id, link = ii.link or lk, ii = ii, extra = extra, txts = txts }
                                if not worn[id] then
                                    for ck in pairs(extra) do bagCounts[ck] = (bagCounts[ck] or 0) + 1 end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local list, seen = {}, {}
    for id, bm in pairs(bagMap) do
        if bm.extra[catKey] then
            seen[id] = true
            local catIt = CATALOG_BY_ID[id]
            local st = worn[id] and "worn" or "bag"
            local rl = (catIt and catIt.role) or "any"
            local slInfo = LOC_SLOT[bm.ii.loc]
            list[#list + 1] = {
                id = id, bag = bm.bag, slot = bm.slot, link = bm.link,
                name = bm.ii.name, q = bm.ii.q, ilvl = bm.ii.ilvl, loc = bm.ii.loc, slotInfo = slInfo,
                icon = bm.ii.icon or (catIt and catIt.ic),
                bonusTxt = (catIt and L(catIt.bZh, catIt.bEn)) or bm.txts[catKey] or "",
                srcTxt = (catIt and L(catIt.sZh, catIt.sEn)) or L("背包实时扫描发现", "Detected in bags"),
                state = st, wornSlot = worn[id], val = bm.extra[catKey] or 10,
                role = rl, roleMatch = (rl == "any" or rl == role),
            }
        end
    end
    for _, it in ipairs(CATALOG) do
        if it.cats and it.cats[catKey] and not seen[it.id] then
            local isWorn = worn[it.id] ~= nil
            local clsOk = (not it.cls) or (it.cls == cls)
            if isWorn or (not opts.onlyOwned and clsOk and canWearArmor(it.armor, cls)) then
                -- 用客户端实时 GetItemByID 核验：无限服已改掉特攻词条的老 60 装备自动剔除，且优先展示实机真实绿字！
                local live = liveItemCats(it.id)
                local keep, liveVal, liveTxt = true, nil, nil
                if live and live.hasTip then
                    if live.extra[catKey] then
                        liveVal, liveTxt = live.extra[catKey], live.txts[catKey]
                    elseif not (catKey == "hyjal" and (it.id == 270275 or it.id == 19120 or it.id == 270276 or it.id == 270225 or it.id == 270226 or it.id == 272061 or it.id == 271903 or it.id == 272060 or it.id == 271906)) then
                        keep = false
                    end
                end
                if keep then
                    seen[it.id] = true
                    local ii = itemMeta(it.id)
                    local slInfo = LOC_SLOT[(ii and ii.loc) or it.loc]
                    list[#list + 1] = {
                        id = it.id, link = ii and ii.link,
                        name = (ii and ii.name) or L(it.zh, it.en),
                        q = (ii and ii.q) or it.q or 3, ilvl = (ii and ii.ilvl) or it.ilvl or 60,
                        loc = (ii and ii.loc) or it.loc, slotInfo = slInfo,
                        icon = (ii and ii.icon) or it.ic,
                        bonusTxt = liveTxt or L(it.bZh, it.bEn), srcTxt = L(it.sZh, it.sEn),
                        state = isWorn and "worn" or "missing", wornSlot = worn[it.id],
                        val = liveVal or it.val or 10, role = it.role or "any",
                        roleMatch = (it.role == "any" or it.role == role),
                    }
                end
            end
        end
    end
    local ORD = { bag = 1, worn = 2, missing = 3 }
    table.sort(list, function(a, b)
        if ORD[a.state] ~= ORD[b.state] then return ORD[a.state] < ORD[b.state] end
        if a.roleMatch ~= b.roleMatch then return a.roleMatch end
        if a.val ~= b.val then return a.val > b.val end
        if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
        return a.id < b.id
    end)
    return list, bagCounts
end

local catState = { cat = "beast", onlyOwned = false, offset = 0, anchor = nil, scan = nil, items = {} }
local CAT_W, CAT_H, CAT_ROWS = 426, 476, 7

local function pickDefaultCat(bagCounts)
    local tgt = BG.TargetInfo()
    if tgt and tgt.ctype and CAT_BY_KEY[tgt.ctype] then return tgt.ctype end
    if ns.TrinketWin and ns.TrinketWin.InHyjal then
        local ok, zk = pcall(ns.TrinketWin.InHyjal)
        if ok and zk then return (bagCounts and (bagCounts.beast or 0) > 0) and "beast" or "hyjal" end
    end
    if bagCounts then
        for _, t in ipairs(CAT_TABS) do
            if (bagCounts[t.k] or 0) > 0 then return t.k end
        end
    end
    return "beast"
end

function BG.BuildCatalog()
    if BG.catFrame then return BG.catFrame end
    local f = CreateFrame("Frame", "GIFBossGearCatalog", UIParent)
    f:SetSize(CAT_W, CAT_H)
    f:SetFrameStrata("DIALOG")
    if f.SetFrameLevel then f:SetFrameLevel(65) end
    f:EnableMouse(true)
    if f.EnableMouseWheel then f:EnableMouseWheel(true) end
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

    f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints(); f.bg:SetColorTexture(0.043, 0.055, 0.088, 0.97)
    f.bd = border1px(f, 0.58, 0.66, 0.80, 0.30)
    f.topBar = f:CreateTexture(nil, "OVERLAY")
    f.topBar:SetPoint("TOPLEFT", 1, -1); f.topBar:SetPoint("TOPRIGHT", -1, -1); f.topBar:SetHeight(2)
    f.topGlow = f:CreateTexture(nil, "ARTWORK")
    f.topGlow:SetPoint("TOPLEFT", 1, -3); f.topGlow:SetPoint("TOPRIGHT", -1, -3); f.topGlow:SetHeight(34)

    f.headIc = f:CreateTexture(nil, "OVERLAY"); f.headIc:SetSize(16, 16); f.headIc:SetPoint("TOPLEFT", 10, -10)
    if f.headIc.SetTexCoord then f.headIc:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    f.title = f:CreateFontString(nil, "OVERLAY"); f.title:SetFont(FONT, 12, "OUTLINE")
    f.title:SetPoint("LEFT", f.headIc, "RIGHT", 6, 0); f.title:SetPoint("RIGHT", -34, 0); f.title:SetJustifyH("LEFT")
    if f.title.SetWordWrap then f.title:SetWordWrap(false) end

    f.closeBtn = CreateFrame("Button", nil, f); f.closeBtn:SetSize(20, 20); f.closeBtn:SetPoint("TOPRIGHT", -8, -8)
    f.closeBtn.bg = f.closeBtn:CreateTexture(nil, "BACKGROUND"); f.closeBtn.bg:SetAllPoints(); f.closeBtn.bg:SetColorTexture(0.10, 0.13, 0.20, 0.90)
    f.closeBtn.bd = border1px(f.closeBtn, 0.58, 0.66, 0.80, 0.26)
    f.closeBtn.tx = f.closeBtn:CreateFontString(nil, "OVERLAY"); f.closeBtn.tx:SetFont(FONT, 11, "OUTLINE"); f.closeBtn.tx:SetPoint("CENTER"); f.closeBtn.tx:SetText("x"); f.closeBtn.tx:SetTextColor(0.70, 0.76, 0.86)
    f.closeBtn:SetScript("OnClick", function() f:Hide() end)

    f.tabs = {}
    local rowCnt = { [1] = 0, [2] = 0 }
    local rowTot = { [1] = 7, [2] = 7 }
    for _, t in ipairs(CAT_TABS) do
        rowCnt[t.row] = rowCnt[t.row] + 1
        local idx, tot = rowCnt[t.row], rowTot[t.row]
        local gap = 3
        local bw = math.floor((CAT_W - 16 - (tot - 1) * gap) / tot)
        local bx = 8 + (idx - 1) * (bw + gap)
        local by = t.row == 1 and -38 or -64
        local b = CreateFrame("Button", nil, f)
        b:SetSize(bw, 22); b:SetPoint("TOPLEFT", bx, by)
        b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints()
        b.bd = border1px(b, 0.58, 0.66, 0.80, 0.20)
        b.ic = b:CreateTexture(nil, "OVERLAY"); b.ic:SetSize(11, 11); b.ic:SetPoint("LEFT", 3, 0); b.ic:SetTexture(t.ic)
        if b.ic.SetTexCoord then b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        b.tx = b:CreateFontString(nil, "OVERLAY"); b.tx:SetFont(FONT, 9.5, "OUTLINE")
        b.tx:SetPoint("LEFT", b.ic, "RIGHT", 2, 0); b.tx:SetPoint("RIGHT", -2, 0); b.tx:SetJustifyH("LEFT")
        if b.tx.SetWordWrap then b.tx:SetWordWrap(false) end
        b.tx:SetText(L(t.zh, t.en))
        b.pip = b:CreateTexture(nil, "OVERLAY"); b.pip:SetSize(4, 4); b.pip:SetPoint("TOPRIGHT", -2, -2)
        b.pip:SetColorTexture(0.28, 0.95, 0.56, 1.0); b.pip:Hide()
        b.catKey = t.k
        b:SetScript("OnClick", function(self)
            catState.cat = self.catKey
            catState.offset = 0
            BG.RefreshCatalog()
        end)
        f.tabs[t.k] = b
    end

    local div = f:CreateTexture(nil, "ARTWORK")
    div:SetPoint("TOPLEFT", 8, -91); div:SetPoint("TOPRIGHT", -8, -91); div:SetHeight(1)
    div:SetColorTexture(0.58, 0.66, 0.78, 0.16)

    f.cards = {}
    for i = 1, CAT_ROWS do
        local c = CreateFrame("Button", nil, f)
        c:SetSize(CAT_W - 16, 44)
        c:SetPoint("TOPLEFT", 8, -97 - (i - 1) * 48)
        c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints(); c.bg:SetColorTexture(0.068, 0.088, 0.138, 0.92)
        c.wash = c:CreateTexture(nil, "BACKGROUND", nil, 1); c.wash:SetPoint("TOPLEFT", 3, -1); c.wash:SetPoint("BOTTOMRIGHT", -1, 1)
        c.bd = border1px(c, 0.58, 0.66, 0.78, 0.15)
        c.hl = c:CreateTexture(nil, "ARTWORK"); c.hl:SetAllPoints(); c.hl:SetColorTexture(0.55, 0.74, 0.98, 0.10); c.hl:Hide()
        c.bar = c:CreateTexture(nil, "OVERLAY"); c.bar:SetWidth(3); c.bar:SetPoint("TOPLEFT", 0, -2); c.bar:SetPoint("BOTTOMLEFT", 0, 2)

        c.icBg = c:CreateTexture(nil, "ARTWORK"); c.icBg:SetSize(30, 30); c.icBg:SetPoint("LEFT", 8, 0)
        c.ic = c:CreateTexture(nil, "OVERLAY"); c.ic:SetSize(28, 28); c.ic:SetPoint("CENTER", c.icBg)
        if c.ic.SetTexCoord then c.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

        c.actBtn = CreateFrame("Button", nil, c)
        c.actBtn:SetSize(56, 22); c.actBtn:SetPoint("RIGHT", -7, 0)
        c.actBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        c.actBtn.bg = c.actBtn:CreateTexture(nil, "BACKGROUND"); c.actBtn.bg:SetAllPoints()
        c.actBtn.bd = border1px(c.actBtn, 0.45, 0.55, 0.70, 0.40)
        c.actBtn.tx = c.actBtn:CreateFontString(nil, "OVERLAY"); c.actBtn.tx:SetFont(FONT, 10, "OUTLINE"); c.actBtn.tx:SetPoint("CENTER")

        c.nameTx = c:CreateFontString(nil, "OVERLAY"); c.nameTx:SetFont(FONT, 11.5, "OUTLINE")
        c.nameTx:SetPoint("TOPLEFT", c.icBg, "TOPRIGHT", 8, -1); c.nameTx:SetPoint("RIGHT", c.actBtn, "LEFT", -6, 0); c.nameTx:SetJustifyH("LEFT")
        if c.nameTx.SetWordWrap then c.nameTx:SetWordWrap(false) end

        c.subTx = c:CreateFontString(nil, "OVERLAY"); c.subTx:SetFont(FONT, 9.5, "")
        c.subTx:SetPoint("BOTTOMLEFT", c.icBg, "BOTTOMRIGHT", 8, 1); c.subTx:SetPoint("RIGHT", c.actBtn, "LEFT", -6, 0); c.subTx:SetJustifyH("LEFT")
        if c.subTx.SetWordWrap then c.subTx:SetWordWrap(false) end

        local function doCardAct(self, mb)
            local e = self.entry
            if not e then return end
            local hex = Q_HEX[e.q] or "38bdf8"
            local lk = e.link or (e.id and string.format("|cff%s|Hitem:%d:0:0:0:0:0:0:0|h[%s]|h|r", hex, e.id, e.name or ""))
            if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink and lk then
                ChatEdit_InsertLink(lk); return
            end
            if IsControlKeyDown and IsControlKeyDown() and DressUpItemLink and lk then
                DressUpItemLink(lk); return
            end
            if e.state == "bag" then
                BG.EquipEntry(e, mb == "RightButton", catState.cat)
                if C_Timer and C_Timer.After then C_Timer.After(0.18, BG.RefreshCatalog) else BG.RefreshCatalog() end
            elseif e.state == "worn" and e.wornSlot and swapped[e.wornSlot] then
                BG.SwapBackSlot(e.wornSlot)
                if C_Timer and C_Timer.After then C_Timer.After(0.18, BG.RefreshCatalog) else BG.RefreshCatalog() end
            elseif ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() and ChatEdit_InsertLink and lk then
                ChatEdit_InsertLink(lk)
            elseif e.srcTxt and ns.Print then
                ns.Print(string.format("%s [%s]：%s（%s）", lk or e.name or "", e.slotInfo and L(e.slotInfo[3], e.slotInfo[4]) or "", e.bonusTxt or "", e.srcTxt))
            end
        end
        c:SetScript("OnClick", doCardAct)
        c.actBtn:SetScript("OnClick", function(_, mb) doCardAct(c, mb) end)
        c:SetScript("OnEnter", function(self)
            self.hl:Show()
            local e = self.entry
            if not (e and GameTooltip) then return end
            local sw = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
            local r = (f.GetRight and tonumber(f:GetRight())) or 0
            GameTooltip:SetOwner(self, (r > 0 and r + 310 > sw) and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
            local shownNative = false
            if e.state == "bag" and e.bag ~= nil and e.slot ~= nil and GameTooltip.SetBagItem then
                shownNative = pcall(GameTooltip.SetBagItem, GameTooltip, e.bag, e.slot)
            elseif e.state == "worn" and e.wornSlot and GameTooltip.SetInventoryItem then
                shownNative = pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", e.wornSlot)
            elseif e.id and GameTooltip.SetItemByID then
                shownNative = pcall(GameTooltip.SetItemByID, GameTooltip, e.id)
                if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, e.id) end
            end
            if not shownNative or (GameTooltip.NumLines and (GameTooltip:NumLines() or 0) == 0) then
                GameTooltip:ClearLines()
                local qc = Q_RGB[e.q] or Q_RGB[3]
                GameTooltip:AddLine(e.name or "", qc[1], qc[2], qc[3])
                if e.ilvl and e.ilvl > 0 then GameTooltip:AddLine(L("物品等级 ", "Item Level ") .. e.ilvl, 1, 0.82, 0) end
                if e.bonusTxt and e.bonusTxt ~= "" then GameTooltip:AddLine(e.bonusTxt, 0.30, 0.96, 0.56, true) end
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L("来源：", "Source: ") .. (e.srcTxt or ""), 0.72, 0.82, 0.94, true)
            if e.state == "bag" then
                GameTooltip:AddLine(L("左键：一键换上（双槽右键换另一格）· Shift+点发聊天", "Left: equip (Right: alt slot) · Shift-click: link"), 0.36, 0.94, 0.64, true)
            elseif e.state == "worn" and e.wornSlot and swapped[e.wornSlot] then
                GameTooltip:AddLine(L("点击换回原常规装备", "Click to restore original gear"), 0.40, 0.82, 1.00, true)
            else
                GameTooltip:AddLine(L("Shift+点发聊天 · Ctrl+点试穿 · 点击输出出处", "Shift-click: link · Ctrl-click: DressUp"), 0.62, 0.70, 0.82, true)
            end
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function(self) self.hl:Hide(); if GameTooltip then GameTooltip:Hide() end end)
        c:Hide()
        f.cards[i] = c
    end

    f.emptyTx = f:CreateFontString(nil, "OVERLAY"); f.emptyTx:SetFont(FONT, 11, "")
    f.emptyTx:SetPoint("TOPLEFT", 14, -120); f.emptyTx:SetWidth(CAT_W - 28); f.emptyTx:SetJustifyH("LEFT")
    f.emptyTx:SetTextColor(0.64, 0.70, 0.80); f.emptyTx:Hide()

    f:SetScript("OnMouseWheel", function(_, delta)
        local maxOff = math.max(0, #(catState.items or {}) - CAT_ROWS)
        if maxOff <= 0 then return end
        catState.offset = math.max(0, math.min(maxOff, catState.offset - (delta > 0 and 1 or -1)))
        BG.RefreshCatalog(true)
    end)

    local fdiv = f:CreateTexture(nil, "ARTWORK")
    fdiv:SetPoint("BOTTOMLEFT", 8, 36); fdiv:SetPoint("BOTTOMRIGHT", -8, 36); fdiv:SetHeight(1)
    fdiv:SetColorTexture(0.58, 0.66, 0.78, 0.16)

    f.alertBtn = CreateFrame("Button", nil, f); f.alertBtn:SetSize(132, 22); f.alertBtn:SetPoint("BOTTOMLEFT", 8, 8)
    f.alertBtn.bg = f.alertBtn:CreateTexture(nil, "BACKGROUND"); f.alertBtn.bg:SetAllPoints()
    f.alertBtn.bd = border1px(f.alertBtn, 0.30, 0.85, 0.56, 0.45)
    f.alertBtn.tx = f.alertBtn:CreateFontString(nil, "OVERLAY"); f.alertBtn.tx:SetFont(FONT, 10, "OUTLINE"); f.alertBtn.tx:SetPoint("CENTER")
    f.alertBtn:SetScript("OnClick", function() BG.SetOn(not BG.On()); BG.RefreshCatalog(true) end)

    f.ownBtn = CreateFrame("Button", nil, f); f.ownBtn:SetSize(74, 22); f.ownBtn:SetPoint("LEFT", f.alertBtn, "RIGHT", 6, 0)
    f.ownBtn.bg = f.ownBtn:CreateTexture(nil, "BACKGROUND"); f.ownBtn.bg:SetAllPoints()
    f.ownBtn.bd = border1px(f.ownBtn, 0.58, 0.66, 0.80, 0.30)
    f.ownBtn.tx = f.ownBtn:CreateFontString(nil, "OVERLAY"); f.ownBtn.tx:SetFont(FONT, 10, "OUTLINE"); f.ownBtn.tx:SetPoint("CENTER")
    f.ownBtn:SetScript("OnClick", function() catState.onlyOwned = not catState.onlyOwned; catState.offset = 0; BG.RefreshCatalog() end)

    f.prevBtn = CreateFrame("Button", nil, f); f.prevBtn:SetSize(64, 22); f.prevBtn:SetPoint("BOTTOMRIGHT", -8, 8)
    f.prevBtn.bg = f.prevBtn:CreateTexture(nil, "BACKGROUND"); f.prevBtn.bg:SetAllPoints(); f.prevBtn.bg:SetColorTexture(0.14, 0.16, 0.24, 0.92)
    f.prevBtn.bd = border1px(f.prevBtn, 0.96, 0.72, 0.24, 0.50)
    f.prevBtn.tx = f.prevBtn:CreateFontString(nil, "OVERLAY"); f.prevBtn.tx:SetFont(FONT, 10, "OUTLINE"); f.prevBtn.tx:SetPoint("CENTER")
    f.prevBtn.tx:SetText(L("预览提醒", "Preview")); f.prevBtn.tx:SetTextColor(1, 0.86, 0.42)
    f.prevBtn:SetScript("OnClick", function() BG.Preview() end)

    f.pageTx = f:CreateFontString(nil, "OVERLAY"); f.pageTx:SetFont(FONT, 9.5, "")
    f.pageTx:SetPoint("RIGHT", f.prevBtn, "LEFT", -6, 0); f.pageTx:SetTextColor(0.56, 0.64, 0.76)

    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "GIFBossGearCatalog") end
    f:Hide()
    BG.catFrame = f
    return f
end

function BG.RefreshCatalog(keepItems)
    local f = BG.catFrame or BG.BuildCatalog()
    local items, bagCounts
    if keepItems and catState.items then
        items, bagCounts = catState.items, catState.bagCounts or {}
    else
        items, bagCounts = BG.CatalogEntries(catState.cat, { onlyOwned = catState.onlyOwned })
        catState.items, catState.bagCounts = items, bagCounts
    end
    local meta = CAT_BY_KEY[catState.cat] or CAT_TABS[1]
    local rgb = meta.rgb
    f.topBar:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.96)
    gradH(f.topGlow, rgb[1], rgb[2], rgb[3], 0.16, rgb[1], rgb[2], rgb[3], 0.02)
    f.headIc:SetTexture(meta.ic)
    local spZh = (catState.scan and catState.scan.spec and catState.scan.spec.zh) or ""
    f.title:SetText(string.format("|cfff8fafc%s|r |cff94a3b8· %s%s|r", L("特攻 / 场景装备推荐", "Special Gear Guide"), L(meta.zh, meta.en), spZh ~= "" and (" · " .. spZh) or ""))

    for _, t in ipairs(CAT_TABS) do
        local b = f.tabs[t.k]
        local act = (t.k == catState.cat)
        local tr = t.rgb
        if act then
            b.bg:SetColorTexture(tr[1] * 0.24, tr[2] * 0.24, tr[3] * 0.24, 0.96)
            setBorder(b.bd, tr[1], tr[2], tr[3], 0.85)
            b.tx:SetTextColor(math.min(1, tr[1] + 0.18), math.min(1, tr[2] + 0.18), math.min(1, tr[3] + 0.18))
        else
            b.bg:SetColorTexture(0.08, 0.10, 0.16, 0.90)
            setBorder(b.bd, 0.58, 0.66, 0.80, 0.18)
            b.tx:SetTextColor(0.72, 0.78, 0.88)
        end
        b.pip:SetShown((bagCounts[t.k] or 0) > 0)
    end

    local maxOff = math.max(0, #items - CAT_ROWS)
    if catState.offset > maxOff then catState.offset = maxOff end
    local comb = inCombat()

    if #items == 0 then
        for i = 1, CAT_ROWS do f.cards[i]:Hide() end
        f.emptyTx:SetText(catState.onlyOwned
            and L("当前分类下背包和身上还没有匹配装备（取消「仅看已有」可查看全部推荐出处）。", "No owned gear in this category yet (uncheck Owned to see drops).")
            or L("该分类暂无内置推荐，背包若有同类特攻装会自动扫描显示。", "No curated items yet; matching bag gear auto-appears here."))
        f.emptyTx:Show()
    else
        f.emptyTx:Hide()
        for i = 1, CAT_ROWS do
            local c = f.cards[i]
            local e = items[catState.offset + i]
            if e then
                c.entry = e
                local qc = Q_RGB[e.q] or Q_RGB[3]
                local hex = Q_HEX[e.q] or "38bdf8"
                local isBag, isWorn = (e.state == "bag"), (e.state == "worn")
                local br = isBag and { 0.98, 0.74, 0.22 } or (isWorn and { 0.26, 0.90, 0.56 } or rgb)
                c.bar:SetColorTexture(br[1], br[2], br[3], isBag and 1.0 or 0.78)
                gradH(c.wash, br[1], br[2], br[3], isBag and 0.18 or 0.08, br[1], br[2], br[3], 0)
                setBorder(c.bd, br[1], br[2], br[3], isBag and 0.42 or 0.16)
                c.icBg:SetColorTexture(qc[1], qc[2], qc[3], 0.88)
                c.ic:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                local slLbl = e.slotInfo and L(e.slotInfo[3], e.slotInfo[4]) or ""
                c.nameTx:SetText(string.format("|cff%s%s|r |cff94a3b8[%s]|r", hex, e.name or "", slLbl))
                c.subTx:SetText(string.format("|cff4ade80%s|r |cff64748b· %s|r", e.bonusTxt or "", e.srcTxt or ""))
                if isBag then
                    c.actBtn.bg:SetColorTexture(0.24, 0.16, 0.04, 0.96)
                    setBorder(c.actBtn.bd, 0.98, 0.76, 0.24, 0.88)
                    c.actBtn.tx:SetText(comb and L("脱战换", "Queue") or L("换上", "Equip"))
                    c.actBtn.tx:SetTextColor(1.00, 0.86, 0.36)
                elseif isWorn and e.wornSlot and swapped[e.wornSlot] then
                    c.actBtn.bg:SetColorTexture(0.07, 0.17, 0.26, 0.96)
                    setBorder(c.actBtn.bd, 0.30, 0.78, 0.98, 0.85)
                    c.actBtn.tx:SetText(L("换回", "Back")); c.actBtn.tx:SetTextColor(0.62, 0.90, 1.00)
                elseif isWorn then
                    c.actBtn.bg:SetColorTexture(0.06, 0.20, 0.14, 0.94)
                    setBorder(c.actBtn.bd, 0.26, 0.88, 0.56, 0.65)
                    c.actBtn.tx:SetText(L("已穿戴", "Worn")); c.actBtn.tx:SetTextColor(0.45, 0.96, 0.68)
                else
                    c.actBtn.bg:SetColorTexture(0.09, 0.11, 0.16, 0.90)
                    setBorder(c.actBtn.bd, 0.45, 0.52, 0.64, 0.30)
                    c.actBtn.tx:SetText(L("未获取", "Drop")); c.actBtn.tx:SetTextColor(0.62, 0.68, 0.78)
                end
                c:Show()
            else
                c.entry = nil
                c:Hide()
            end
        end
    end

    local on = BG.On()
    f.alertBtn.bg:SetColorTexture(on and 0.06 or 0.12, on and 0.20 or 0.12, on and 0.14 or 0.16, 0.94)
    setBorder(f.alertBtn.bd, on and 0.26 or 0.50, on and 0.88 or 0.54, on and 0.56 or 0.62, on and 0.75 or 0.35)
    f.alertBtn.tx:SetText(on and L("BOSS提醒：开", "Boss Alert: On") or L("BOSS提醒：关", "Boss Alert: Off"))
    f.alertBtn.tx:SetTextColor(on and 0.45 or 0.70, on and 0.96 or 0.74, on and 0.68 or 0.82)

    local own = catState.onlyOwned
    f.ownBtn.bg:SetColorTexture(own and 0.10 or 0.09, own and 0.18 or 0.11, own and 0.28 or 0.16, 0.94)
    setBorder(f.ownBtn.bd, own and 0.34 or 0.52, own and 0.74 or 0.60, own and 0.98 or 0.72, own and 0.80 or 0.30)
    f.ownBtn.tx:SetText(own and L("仅看已有", "Owned") or L("全部推荐", "All"))
    f.ownBtn.tx:SetTextColor(own and 0.56 or 0.76, own and 0.88 or 0.82, own and 1.00 or 0.90)

    f.pageTx:SetText(#items > CAT_ROWS and string.format("%d-%d/%d", catState.offset + 1, math.min(#items, catState.offset + CAT_ROWS), #items) or (#items .. L("件", "")))
end

function BG.ToggleCatalog(anchor, scan)
    local f = BG.BuildCatalog()
    if f:IsShown() and (anchor == nil or catState.anchor == anchor) then
        f:Hide()
        return false
    end
    catState.anchor, catState.scan, catState.offset = anchor, scan, 0
    local _, bagCounts = BG.CatalogEntries("beast", { onlyOwned = false })
    catState.cat = pickDefaultCat(bagCounts)
    f:ClearAllPoints()
    if anchor and anchor.GetRight then
        local sw = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
        local r = tonumber(anchor:GetRight()) or 0
        if r > 0 and r + CAT_W + 10 > sw then
            f:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -6, 0)
        else
            f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
        end
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    end
    BG.RefreshCatalog()
    f:Show()
    return true
end

function BG.HideCatalog(owner)
    if BG.catFrame and BG.catFrame:IsShown() and (not owner or catState.anchor == owner) then
        BG.catFrame:Hide()
    end
end
