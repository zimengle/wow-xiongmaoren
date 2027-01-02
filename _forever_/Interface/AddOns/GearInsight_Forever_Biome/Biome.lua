-- 2027-01-02 无限服区域类型（10 大地形 Biome）实时显示 + 装备提示生效标注 + 背包地形装提醒
-- 数据源：1.60.1.71542 客户端 DB2 AreaGroupMember / AreaTable / UiMapAssignment / SpellCastingRequirements（BiomeData.lua）
-- ⛔ 零战斗污染：不往 GameTooltip 写字段（弱表去重）、无 OnUpdate 轮询、所有暴雪 API pcall + Secret 防护、不发聊天
local _, ns = ...; ns = _G.GearInsightForever or ns
if not ns or ns.Biome then return end

local BM = {}
ns.Biome = BM

local D = ns.BiomeData or { LIST = {} }
local LIST = D.LIST or {}
local FONT = STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf"
local FLAT = "Interface\\Buttons\\WHITE8x8"

local function L(cn, en) return ns.L and ns.L(cn, en) or cn end
local function isSecret(v) return v ~= nil and ns.Secret and ns.Secret(v) or false end
local function cleanStr(v)
    if v == nil or isSecret(v) or type(v) ~= "string" then return nil end
    return v
end
local function cleanNum(v)
    if v == nil or isSecret(v) or type(v) ~= "number" then return nil end
    return v
end

-- Lua 5.1 安全位运算（兼容游戏内 bit 库与离线无 bit 库环境）
local function hasBit(mask, b)
    mask = tonumber(mask) or 0
    if mask <= 0 or b <= 0 then return false end
    if bit and bit.band then return bit.band(mask, b) ~= 0 end
    return math.floor(mask / b) % 2 == 1
end
local function bor(a, b)
    a, b = tonumber(a) or 0, tonumber(b) or 0
    if a == 0 then return b elseif b == 0 then return a end
    if bit and bit.bor then return bit.bor(a, b) end
    local res, p = 0, 1
    while a > 0 or b > 0 do
        if (a % 2 == 1) or (b % 2 == 1) then res = res + p end
        a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
    end
    return res
end
local function band(a, b)
    a, b = tonumber(a) or 0, tonumber(b) or 0
    if a == 0 or b == 0 then return 0 end
    if bit and bit.band then return bit.band(a, b) end
    local res, p = 0, 1
    while a > 0 and b > 0 do
        if (a % 2 == 1) and (b % 2 == 1) then res = res + p end
        a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
    end
    return res
end

-- ---------- 存档与开关 ----------
function BM.DB()
    if type(ns.db) ~= "table" then return {} end
    if type(ns.db.biome) ~= "table" then ns.db.biome = {} end
    return ns.db.biome
end
function BM.On() return not (ns.db and type(ns.db.biome) == "table" and ns.db.biome.off == true) end
function BM.TipOn() return not (ns.db and type(ns.db.biome) == "table" and ns.db.biome.tip == false) end
function BM.Locked() return ns.db and type(ns.db.biome) == "table" and ns.db.biome.lock == true or false end

-- ---------- 惰性解包 DB2 映射表（只在首次查询时解析，0 启动抖动）----------
local parsed, rootNameM, subNameM, uimapM, instM, itemM = false, {}, {}, {}, {}, {}

local function parseNumMap(str, dst)
    if type(str) ~= "string" then return end
    for k, v in string.gmatch(str, "(%d+)=(%d+)") do
        local kn, vn = tonumber(k), tonumber(v)
        if kn and vn then dst[kn] = vn end
    end
end

local function parseStrMap(str, dst)
    if type(str) ~= "string" then return end
    for k, v in string.gmatch(str, "(%d+)=([^;]+)") do
        local kn = tonumber(k)
        if kn and v ~= "" then dst[kn] = v end
    end
end

local function ensureParsed()
    if parsed then return end
    parsed = true
    local rootIdM, subIdM, zhM, enM = {}, {}, {}, {}
    parseNumMap(D.ROOT, rootIdM)
    parseNumMap(D.SUB, subIdM)
    parseNumMap(D.UIMAP, uimapM)
    parseNumMap(D.INST, instM)
    parseNumMap(D.ITEM, itemM)
    parseStrMap(D.ZH, zhM)
    parseStrMap(D.EN, enM)

    local getArea = C_Map and C_Map.GetAreaInfo
    local function addName(tbl, nm, mask)
        if type(nm) == "string" and nm ~= "" then
            tbl[nm] = bor(tbl[nm] or 0, mask)
        end
    end
    for aid, mask in pairs(rootIdM) do
        if getArea then
            local ok, loc = pcall(getArea, aid)
            if ok then addName(rootNameM, cleanStr(loc), mask) end
        end
        addName(rootNameM, zhM[aid], mask)
        addName(rootNameM, enM[aid], mask)
    end
    for aid, mask in pairs(subIdM) do
        if getArea then
            local ok, loc = pcall(getArea, aid)
            if ok then addName(subNameM, cleanStr(loc), mask) end
        end
        addName(subNameM, zhM[aid], mask)
        addName(subNameM, enM[aid], mask)
    end
end

-- 短名（超过 2 个地形时自动收紧胶囊宽度）
local SHORT_ZH = {
    forest = "森林", city = "城市", haunted = "魂萦", mountain = "山地", wasteland = "废土",
    cavern = "洞穴", swamp = "沼泽", desert = "沙漠", snow = "雪地", volcanic = "火山",
}
local SHORT_EN = {
    forest = "Forest", city = "City", haunted = "Haunted", mountain = "Mtn", wasteland = "Waste",
    cavern = "Cavern", swamp = "Swamp", desert = "Desert", snow = "Snow", volcanic = "Volc",
}

function BM.List(mask)
    local out = {}
    mask = tonumber(mask) or 0
    if mask <= 0 then return out end
    for _, b in ipairs(LIST) do
        if hasBit(mask, b.b) then out[#out + 1] = b end
    end
    return out
end

function BM.FormatNames(mask, compact, colored)
    local lst = BM.List(mask)
    if #lst == 0 then return L("普通区域", "Standard Zone") end
    local useShort = compact and #lst >= 3
    local parts = {}
    for _, b in ipairs(lst) do
        local nm = useShort and L(SHORT_ZH[b.k] or b.zh, SHORT_EN[b.k] or b.en) or L(b.zh, b.en)
        parts[#parts + 1] = colored and ("|cff" .. b.hx .. nm .. "|r") or nm
    end
    return table.concat(parts, " · ")
end

-- ---------- 当前区域识别（严格对齐暴雪 AreaTable 父子继承规则）----------
function BM.Current()
    ensureParsed()
    local sub = cleanStr(GetSubZoneText and GetSubZoneText())
    local rzone = cleanStr(GetRealZoneText and GetRealZoneText())
    local zone = rzone or cleanStr(GetZoneText and GetZoneText()) or ""
    if sub == "" then sub = nil end

    local subMask = 0
    if sub then
        subMask = subNameM[sub] or 0
        if subMask == 0 and sub ~= zone then
            subMask = rootNameM[sub] or 0
        end
    end

    local zoneMask = (zone ~= "" and rootNameM[zone]) or 0
    if zoneMask == 0 and C_Map and C_Map.GetBestMapForUnit then
        local ok, mid = pcall(C_Map.GetBestMapForUnit, "player")
        mid = ok and cleanNum(mid) or nil
        if mid and uimapM[mid] then zoneMask = uimapM[mid] end
    end
    if zoneMask == 0 and GetInstanceInfo then
        local ok, _, _, _, _, _, _, _, instId = pcall(GetInstanceInfo)
        instId = ok and cleanNum(instId) or nil
        if instId and instM[instId] then zoneMask = instM[instId] end
    end

    local mask = bor(subMask, zoneMask)
    local label = zone
    if sub and sub ~= "" and sub ~= zone then
        label = (zone ~= "" and (zone .. " · " .. sub)) or sub
    end
    return mask, BM.List(mask), label, zone, sub
end

-- ---------- 物品地形识别（DB2 60 件精确表 + 鼠标提示绿字兜底）----------
local TIP_RULES = {
    { "森林或草地", 1 }, { "Forest and Grassland", 1 }, { "Forest or Grassland", 1 },
    { "据点或城市", 2 }, { "Stronghold or Cit", 2 }, { "Strongholds and Cit", 2 },
    { "魂萦", 4 }, { "闹鬼", 4 }, { "Haunted area", 4 },
    { "山地区域", 8 }, { "在山区", 8 }, { "Mountainous area", 8 },
    { "废土", 16 }, { "Wasteland", 16 },
    { "洞穴或地下", 32 }, { "Cavernous or Underground", 32 }, { "Caverns and Underground", 32 },
    { "泥沼或沼泽", 64 }, { "沼泽区域", 64 }, { "Swamp area", 64 }, { "Marsh or Swamp", 64 },
    { "沙漠区域", 128 }, { "沙漠地区", 128 }, { "Desert area", 128 },
    { "雪地区域", 256 }, { "Snowy area", 256 },
    { "火山区域", 512 }, { "Volcanic area", 512 },
}

function BM.ParseTextMask(txt)
    if type(txt) ~= "string" or txt == "" then return 0 end
    local m = 0
    for _, r in ipairs(TIP_RULES) do
        if txt:find(r[1], 1, true) then m = bor(m, r[2]) end
    end
    return m
end

function BM.ItemMask(id, tt)
    ensureParsed()
    local m = id and itemM[tonumber(id) or 0] or 0
    if m > 0 then return m end
    if tt and tt.GetName and tt.NumLines then
        local nm = tt:GetName()
        if nm then
            local n = math.min(tonumber(tt:NumLines()) or 0, 20)
            for i = 2, n do
                local fs = _G[nm .. "TextLeft" .. i]
                local t = fs and cleanStr(fs:GetText())
                if t then m = bor(m, BM.ParseTextMask(t)) end
            end
        end
    end
    return m
end

-- ---------- 扫描身上与背包里「当前区域生效」的地形装 ----------
local function itemNameOf(id, link)
    if link then
        local nm = link:match("%[(.-)%]")
        if nm and nm ~= "" then return nm end
    end
    if C_Item and C_Item.GetItemNameByID then
        local ok, nm = pcall(C_Item.GetItemNameByID, id)
        if ok and cleanStr(nm) then return nm end
    end
    if GetItemInfo then
        local ok, nm = pcall(GetItemInfo, id)
        if ok and cleanStr(nm) then return nm end
    end
    return "#" .. tostring(id)
end

function BM.ScanOwned(curMask)
    ensureParsed()
    curMask = tonumber(curMask) or 0
    local worn, bag = {}, {}
    if curMask <= 0 then return worn, bag end
    local seenWorn, seenBag = {}, {}
    for slot = 1, 19 do
        local link = GetInventoryItemLink and cleanStr(GetInventoryItemLink("player", slot))
        local id = link and tonumber(link:match("item:(%d+)"))
        local m = id and itemM[id] or 0
        if m > 0 and band(curMask, m) ~= 0 and not seenWorn[id] then
            seenWorn[id] = true
            worn[#worn + 1] = { id = id, name = itemNameOf(id, link), link = link, mask = m }
        end
    end
    local getNumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local getLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
    if getNumSlots and getLink then
        for b = 0, 4 do
            local okN, n = pcall(getNumSlots, b)
            n = okN and tonumber(n) or 0
            for s = 1, n do
                local okL, link = pcall(getLink, b, s)
                link = okL and cleanStr(link) or nil
                local id = link and tonumber(link:match("item:(%d+)"))
                local m = id and itemM[id] or 0
                if m > 0 and band(curMask, m) ~= 0 and not seenWorn[id] and not seenBag[id] then
                    seenBag[id] = true
                    bag[#bag + 1] = { id = id, name = itemNameOf(id, link), link = link, mask = m }
                end
            end
        end
    end
    return worn, bag
end

-- ---------- 装备鼠标提示：标注当前区域是否生效（弱表去重，零污染）----------
local seenTip = setmetatable({}, { __mode = "k" })
BM._seenTip = seenTip

function BM.AddTooltip(tt, id)
    if not BM.TipOn() or not tt or not id or seenTip[tt] == id or not tt.AddLine then return false end
    local im = BM.ItemMask(id, tt)
    if im <= 0 then return false end
    seenTip[tt] = id
    local curMask = BM.Current()
    local hit = band(curMask, im)
    if hit ~= 0 then
        tt:AddLine("|cff33ff99GI|r |cff4ade80" .. L("区域生效：", "Biome Active: ") .. "|r" .. BM.FormatNames(hit, false, true), 0.85, 0.96, 0.88, true)
    elseif curMask > 0 then
        tt:AddLine("|cff33ff99GI|r |cfffbbf24" .. L("区域未生效：", "Inactive here: ") .. "|r" .. L("需 ", "Needs ") .. BM.FormatNames(im, false, true)
            .. " |cff94a3b8(" .. L("当前：", "Here: ") .. BM.FormatNames(curMask, true, false) .. ")|r", 0.85, 0.85, 0.88, true)
    else
        tt:AddLine("|cff33ff99GI|r |cff94a3b8" .. L("区域特效：", "Biome Effect: ") .. L("需 ", "Needs ") .. BM.FormatNames(im, false, true)
            .. L("（当前无对应地形）", " (none here)") .. "|r", 0.78, 0.82, 0.88, true)
    end
    tt:Show()
    return true
end

local tipHooked
local function hookTooltips()
    if tipHooked then return end
    tipHooked = true
    local TDP, T = TooltipDataProcessor, Enum and Enum.TooltipDataType
    if TDP and TDP.AddTooltipPostCall and T and T.Item then
        TDP.AddTooltipPostCall(T.Item, function(tt, data)
            local id = data and cleanNum(data.id)
            if id then pcall(BM.AddTooltip, tt, id) end
        end)
    end
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt and tt.HookScript then
            tt:HookScript("OnTooltipCleared", function(self) seenTip[self] = nil end)
            if not (TDP and TDP.AddTooltipPostCall) and tt:HasScript("OnTooltipSetItem") then
                tt:HookScript("OnTooltipSetItem", function(self)
                    local _, link = self:GetItem()
                    link = cleanStr(link)
                    local id = link and tonumber(link:match("item:(%d+)"))
                    if id then pcall(BM.AddTooltip, self, id) end
                end)
            end
        end
    end
end

-- ---------- 小地图旁暗黑磨砂「区域类型」浮标 ----------
local badge

local function savePos(f)
    local p1, _, p2, x, y = f:GetPoint()
    BM.DB().pos = { p1 or "CENTER", p2 or "CENTER", math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }
end

local function placeBadge(f)
    f:ClearAllPoints()
    local pos = BM.DB().pos
    if type(pos) == "table" and pos[1] then
        f:SetPoint(pos[1], UIParent, pos[2] or pos[1], tonumber(pos[3]) or 0, tonumber(pos[4]) or 0)
    elseif Minimap and Minimap.GetPoint then
        f:SetPoint("TOP", Minimap, "BOTTOM", 0, -6)
    else
        f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -196)
    end
end

local function openSpecialGear()
    local loadAddOn = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if loadAddOn then pcall(loadAddOn, "GearInsight_Forever_BossGear") end
    if ns.BossGear and ns.BossGear.ToggleCatalog then
        pcall(ns.BossGear.ToggleCatalog)
    else
        BM.PrintStatus()
    end
end

local function buildBadge()
    if badge then return badge end
    local f = CreateFrame("Button", "GearInsightForeverBiomeBadge", UIParent)
    f:SetSize(132, 22)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    if f.RegisterForClicks then f:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    if f.RegisterForDrag then f:RegisterForDrag("LeftButton") end

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); bg:SetTexture(FLAT); bg:SetColorTexture(0.045, 0.062, 0.105, 0.90)
    local bTop = f:CreateTexture(nil, "BORDER"); bTop:SetPoint("TOPLEFT"); bTop:SetPoint("TOPRIGHT"); bTop:SetHeight(1); bTop:SetTexture(FLAT); bTop:SetColorTexture(0.30, 0.72, 0.56, 0.55)
    local bBot = f:CreateTexture(nil, "BORDER"); bBot:SetPoint("BOTTOMLEFT"); bBot:SetPoint("BOTTOMRIGHT"); bBot:SetHeight(1); bBot:SetTexture(FLAT); bBot:SetColorTexture(0.24, 0.34, 0.48, 0.55)
    local bL = f:CreateTexture(nil, "BORDER"); bL:SetPoint("TOPLEFT"); bL:SetPoint("BOTTOMLEFT"); bL:SetWidth(1); bL:SetTexture(FLAT); bL:SetColorTexture(0.24, 0.34, 0.48, 0.55)
    local bR = f:CreateTexture(nil, "BORDER"); bR:SetPoint("TOPRIGHT"); bR:SetPoint("BOTTOMRIGHT"); bR:SetWidth(1); bR:SetTexture(FLAT); bR:SetColorTexture(0.24, 0.34, 0.48, 0.55)
    local hl = f:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetTexture(FLAT); hl:SetColorTexture(0.35, 0.85, 0.65, 0.14)
    f.bTop = bTop

    local ico = f:CreateTexture(nil, "ARTWORK")
    ico:SetSize(14, 14); ico:SetPoint("LEFT", 6, 0)
    if ico.SetTexCoord then ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    ico:SetTexture("Interface\\Icons\\Spell_Nature_Regeneration")
    f.ico = ico

    local txt = f:CreateFontString(nil, "OVERLAY")
    pcall(txt.SetFont, txt, FONT, 11, "OUTLINE")
    txt:SetPoint("LEFT", 24, 0)
    txt:SetJustifyH("LEFT")
    if txt.SetWordWrap then txt:SetWordWrap(false) end
    f.txt = txt

    local bagTag = f:CreateFontString(nil, "OVERLAY")
    pcall(bagTag.SetFont, bagTag, FONT, 10, "OUTLINE")
    bagTag:SetPoint("RIGHT", -6, 0)
    bagTag:SetText("")
    f.bagTag = bagTag

    f:SetScript("OnDragStart", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        if BM.Locked() and not (IsShiftKeyDown and IsShiftKeyDown()) then return end
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        pcall(self.StopMovingOrSizing, self)
        savePos(self)
    end)
    f:SetScript("OnClick", function(_, mb)
        if mb == "RightButton" then
            if IsShiftKeyDown and IsShiftKeyDown() then
                BM.DB().pos = nil; placeBadge(f)
                if ns.Print then ns.Print(L("区域类型浮标已重置回小地图下方", "Biome badge reset below minimap")) end
            elseif IsAltKeyDown and IsAltKeyDown() then
                BM.SetOn(false)
                if ns.Print then ns.Print(L("区域类型浮标已隐藏。找回：/gi 区域 on 或 设置 -> 界面", "Biome badge hidden. Restore: /gi biome on")) end
            else
                BM.DB().lock = not BM.Locked()
                if ns.Print then ns.Print(BM.Locked() and L("区域类型浮标已锁定（按住 Shift 仍可拖动）", "Biome badge locked (Shift+drag to move)") or L("区域类型浮标已解锁（可直接拖动）", "Biome badge unlocked")) end
            end
        else
            openSpecialGear()
        end
    end)
    f:SetScript("OnEnter", function(self)
        if not (GameTooltip and GameTooltip.SetOwner) then return end
        local mask, lst, label = BM.Current()
        local worn, bag = BM.ScanOwned(mask)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff33ff99GI|r " .. L("当前区域类型", "Current Zone Biomes") .. (label ~= "" and ("  |cff94a3b8" .. label .. "|r") or ""), 1, 1, 1)
        if #lst > 0 then
            GameTooltip:AddLine(BM.FormatNames(mask, false, true), 0.9, 0.96, 1, true)
        else
            GameTooltip:AddLine(L("当前地区没有特殊的无限服地形标签", "No special Forever biome tags in this area"), 0.72, 0.76, 0.84, true)
        end
        if #worn > 0 then
            local names = {}
            for _, x in ipairs(worn) do names[#names + 1] = x.name end
            GameTooltip:AddLine("|cff4ade80" .. L("已穿戴生效：", "Equipped & Active: ") .. "|r" .. table.concat(names, "、"), 0.9, 0.98, 0.92, true)
        end
        if #bag > 0 then
            local names = {}
            for _, x in ipairs(bag) do names[#names + 1] = x.name end
            GameTooltip:AddLine("|cfffbbf24" .. L("背包可换上：", "In Bags (Active Here): ") .. "|r" .. table.concat(names, "、"), 1, 0.94, 0.72, true)
        end
        GameTooltip:AddLine(L("左键：特攻/地形装抽屉 · 拖动：挪位置 · 右键：锁定 · Alt+右键：隐藏", "Left: Special Gear · Drag: Move · Right: Lock · Alt+Right: Hide"), 0.60, 0.68, 0.78, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    placeBadge(f)
    badge = f
    BM.badge = f
    return f
end

function BM.Refresh()
    local mask, lst = BM.Current()
    BM.lastMask = mask
    if not BM.On() then
        if badge then badge:Hide() end
        return mask
    end
    local f = buildBadge()
    local _, bag = BM.ScanOwned(mask)
    local primary = lst[1]
    f.ico:SetTexture(primary and primary.ic or "Interface\\Icons\\INV_Misc_Map_01")
    local text = BM.FormatNames(mask, true, true)
    f.txt:SetText(text)
    local hasBag = #bag > 0
    f.bagTag:SetText(hasBag and ("|cff4ade80+" .. #bag .. "|r") or "")
    if f.bTop then
        if hasBag then f.bTop:SetColorTexture(0.28, 0.90, 0.56, 0.95)
        elseif primary then f.bTop:SetColorTexture(0.30, 0.68, 0.92, 0.65)
        else f.bTop:SetColorTexture(0.36, 0.44, 0.58, 0.45) end
    end
    local tw = (f.txt.GetStringWidth and tonumber(f.txt:GetStringWidth())) or (#lst > 0 and (#lst * 52) or 64)
    local w = math.max(88, math.min(236, math.floor(tw + 32 + (hasBag and 22 or 0) + 0.5)))
    f:SetWidth(w)
    f:Show()
    return mask
end

function BM.SetOn(v)
    BM.DB().off = (not v) or nil
    BM.Refresh()
end

function BM.PrintStatus()
    local mask, _, label = BM.Current()
    local worn, bag = BM.ScanOwned(mask)
    if ns.Print then
        ns.Print(L("当前区域：", "Current zone: ") .. (label ~= "" and label or "?") .. "  ->  " .. BM.FormatNames(mask, false, true))
        if #worn > 0 then
            local t = {}; for _, x in ipairs(worn) do t[#t + 1] = x.link or x.name end
            ns.Print(L("已穿戴生效地形装：", "Active equipped biome gear: ") .. table.concat(t, " "))
        end
        if #bag > 0 then
            local t = {}; for _, x in ipairs(bag) do t[#t + 1] = x.link or x.name end
            ns.Print(L("背包可换上地形装：", "Active biome gear in bags: ") .. table.concat(t, " "))
        end
    end
end

function BM.Slash(rest)
    local s = tostring(rest or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
    if s == "off" or s == "关" or s == "隐藏" then
        BM.SetOn(false)
        if ns.Print then ns.Print(L("区域类型浮标已关闭（/gi 区域 on 重新打开）", "Biome badge hidden (/gi biome on)")) end
    elseif s == "on" or s == "开" or s == "显示" then
        BM.SetOn(true)
        if ns.Print then ns.Print(L("区域类型浮标已开启", "Biome badge enabled")) end
    elseif s == "lock" or s == "锁" then
        BM.DB().lock = not BM.Locked()
        if ns.Print then ns.Print(BM.Locked() and L("区域类型浮标已锁定", "Biome badge locked") or L("区域类型浮标已解锁", "Biome badge unlocked")) end
    elseif s == "reset" or s == "重置" then
        BM.DB().pos = nil
        if badge then placeBadge(badge) end
        BM.Refresh()
        if ns.Print then ns.Print(L("区域类型浮标位置已重置", "Biome badge position reset")) end
    else
        BM.PrintStatus()
    end
end

-- ---------- 设置与窗口注册 ----------
if ns.AddSettingItem then
    local K = "区域 地形 生态 森林 草地 魂萦 闹鬼 沼泽 雪地 沙漠 山地 废土 洞穴 城市 火山 biome zone"
    ns.AddSettingItem("ui", { type = "head", id = "biome.head", keys = K, text = function() return L("区域类型与地形装提示", "Zone biomes & biome gear") end })
    ns.AddSettingItem("ui", { type = "check", id = "biome.on", keys = K,
        text = function() return L("小地图旁显示当前区域类型浮标（10 大无限服地形，提醒背包可用地形装）", "Show current Forever zone biome badge below minimap") end,
        get = BM.On, set = function(v) BM.SetOn(v) end })
    ns.AddSettingItem("ui", { type = "check", id = "biome.tip", indent = 18, keys = K,
        text = function() return L("装备鼠标提示标注当前区域是否生效（森林3倍 / 魂萦 / 沼泽 / 火山等）", "Show whether biome gear is active here in item tooltips") end,
        get = BM.TipOn, set = function(v) BM.DB().tip = (v and true or false) end })
end
if ns.RegisterWindow then
    ns.RegisterWindow({ key = "biome", order = 56.2,
        title = function() return L("区域类型浮标（10 大地形）", "Zone biome badge") end,
        avail = function() return ns.Biome ~= nil end,
        shown = BM.On,
        toggle = function(v) BM.SetOn(v) end,
        reset = function() BM.DB().pos = nil; if badge then placeBadge(badge) end; BM.Refresh() end })
end

-- ---------- 事件驱动（零 OnUpdate）----------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("ZONE_CHANGED")
ev:RegisterEvent("ZONE_CHANGED_INDOORS")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:SetScript("OnEvent", function() pcall(BM.Refresh) end)

pcall(hookTooltips)
pcall(BM.Refresh)
