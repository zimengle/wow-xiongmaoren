local _, ns = ...
if not ns.Build.Is("classic-infinite") then return end

local cards = ns.PlayerStatsCatalog:New(true, {
    fontSize = 18, valueScale = 100, firstRowBoost = 20, spacing = 3, columnGap = 3, digits = 2,
    outline = "OUTLINE", layoutDirection = "value-left", labelAlign = "LEFT", shortLabels = true,
    labelMode = "white", valueMode = "classic", rowModes = { ilvl = "global" },
    combatAlpha = 100, oocAlpha = 70, point = "BOTTOMRIGHT", relativePoint = "BOTTOM", y = 3,
})
ns.PlayerStatsAdapter = cards
local read, secret = cards.Reader, cards.Secret
local ratingEvents = "COMBAT_RATING_UPDATE UNIT_AURA PLAYER_TALENT_UPDATE PLAYER_EQUIPMENT_CHANGED"
local spellHitEvents = ratingEvents
do
    local seen = {}
    for event in ratingEvents:gmatch("%S+") do seen[event] = true end
    for event in pairs(ns.InfiniteTalentRole.talentEvents) do
        if not seen[event] then spellHitEvents = spellHitEvents .. " " .. event end
    end
end
local spellEvents = "PLAYER_DAMAGE_DONE_MODS SPELL_POWER_CHANGED UNIT_STATS UNIT_AURA PLAYER_EQUIPMENT_CHANGED"
cards:AddBase()
cards:AddStat("spi", "精神", 5)

cards:Add("ap", "攻击强度", "physical", "int", "UNIT_ATTACK_POWER UNIT_STATS UNIT_AURA PLAYER_EQUIPMENT_CHANGED", read("UnitAttackPower", "player"), "sumCached", "攻强")
cards:Add("rap", "远程攻强", "physical", "int", "UNIT_RANGED_ATTACK_POWER UNIT_STATS UNIT_AURA PLAYER_EQUIPMENT_CHANGED", read("UnitRangedAttackPower", "player"), "sumCached", "攻强")

-- One committed rank per active module. Keep the last value while the
-- client exposes a staged selection, but never mark that read as final.
function cards:InvalidateTalentStats(module)
    module.statSources.shadowFocusValid = nil
    return self.Class() == "PRIEST" and module:RowIndex("sHit") ~= nil
end

local function ShadowFocusHitBonus(sources)
    if cards.Class() ~= "PRIEST" then return 0 end
    if sources and sources.shadowFocusValid then return sources.shadowFocusHit end
    -- Forever SpellID 15260 (暗影集中), node 110851, CurveID 109036: 1% shadow hit per rank (max 5%).
    -- Effect aura 107 (misc 16) is excluded from GetSpellHitModifier().
    local rank = ns.InfiniteTalentRole.CommittedSpellRank(15260, 110851, 3)
    if rank == nil then
        return sources and sources.shadowFocusHit or 0
    end
    if rank < 0 then rank = 0 elseif rank > 5 then rank = 5 end
    if sources then sources.shadowFocusHit, sources.shadowFocusValid = rank, true end
    return rank
end

local function AddHit(id, label, short, rating, modifier, events, extraBonus)
    cards:Add(id, label, "accuracy", "pct", events or ratingEvents, function(sources)
        local getModifier = _G[modifier]
        if not getModifier then return nil end
        local bonus
        if GetCombatRatingBonus and _G[rating] then bonus = GetCombatRatingBonus(_G[rating]) end
        local flat = getModifier()
        if not secret(bonus) and type(bonus) ~= "number" then bonus = nil end
        if not secret(flat) and type(flat) ~= "number" then flat = nil end
        if secret(bonus) or secret(flat) then return bonus, flat end
        if bonus == nil and flat == nil then return nil end
        -- A negative component must not cancel a positive gear or flat hit bonus.
        local total = math.max(0, bonus or 0) + math.max(0, flat or 0)
        if extraBonus then total = total + (extraBonus(sources) or 0) end
        return total
    end, "sumCached", short)
end
AddHit("hit", "近战命中", "命中", "CR_HIT_MELEE", "GetHitModifier")
AddHit("offHit", "副手命中", "副命", "CR_HIT_MELEE", "GetOffhandHitModifier")
AddHit("rHit", "远程命中", "命中", "CR_HIT_RANGED", "GetRangedHitModifier")
AddHit("sHit", "法术命中", "命中", "CR_HIT_SPELL", "GetSpellHitModifier", spellHitEvents, ShadowFocusHitBonus)

local expEvents = spellHitEvents .. " UNIT_ATTACK_SPEED UPDATE_SHAPESHIFT_FORM"
local function Expertise(sources)
    if not GetExpertise then return nil end
    local mh, oh = GetExpertise()
    if not secret(mh) and type(mh) ~= "number" then return nil end
    local dualWield = false
    if UnitAttackSpeed then
        local _, offSpeed = UnitAttackSpeed("player")
        if secret(offSpeed) then
            dualWield = sources and sources.dualWield == true or false
        else
            dualWield = type(offSpeed) == "number" and offSpeed > 0
            if sources then sources.dualWield = dualWield end
        end
    end
    if dualWield and (secret(oh) or type(oh) == "number") then
        return mh, oh
    end
    return mh
end
cards:Add("exp", "精准", "accuracy", "pct", expEvents, Expertise, "pctDual", "精准")

cards:Add("crit", "近战暴击", "physical", "pct", ratingEvents .. " UNIT_STATS", read("GetCritChance"), nil, "暴击")
cards:Add("rCrit", "远程暴击", "physical", "pct", ratingEvents .. " UNIT_STATS", read("GetRangedCritChance"), nil, "暴击")
cards:Add("haste", "近战急速", "physical", "pct", ratingEvents .. " UNIT_ATTACK_SPEED", read("GetMeleeHaste"), nil, "急速")
cards:Add("rHaste", "远程急速", "physical", "pct", ratingEvents .. " UNIT_RANGEDDAMAGE", read("GetRangedHaste"), "sumCached", "急速")
cards:Add("speed", "近战攻速", "physical", "speed", "UNIT_ATTACK_SPEED UNIT_AURA PLAYER_EQUIPMENT_CHANGED", read("UnitAttackSpeed", "player"), "speedDual", "攻速")
cards:Add("rSpeed", "远程攻速", "physical", "speed", "UNIT_RANGEDDAMAGE UNIT_AURA PLAYER_EQUIPMENT_CHANGED", function()
    if UnitRangedDamage then return (UnitRangedDamage("player")) end
end, nil, "攻速")

-- Main-hand weapon subclass -> skill line ID on 16001. Empty hands use unarmed.
local weaponSkills = { [0]=44, [1]=172, [2]=45, [3]=46, [4]=54, [5]=160, [6]=229,
    [7]=43, [8]=55, [10]=136, [13]=473, [15]=173, [16]=176, [18]=226, [19]=228 }
local function WeaponSkillLine()
    local form = cards.Class() == "DRUID" and GetShapeshiftForm and GetShapeshiftForm()
    if secret(form) then return nil, true end
    if form and form ~= 0 then return 3014 end
    local item = GetInventoryItemID("player", 16)
    if secret(item) then return nil, true end
    if not item then return 162 end
    if not (C_Item and C_Item.GetItemInfoInstant) then return end
    local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(item)
    if secret(class) or secret(subclass) then return nil, true end
    if class == 2 then return weaponSkills[subclass] end
end

local lastWeaponSkillLine
local function WeaponSkill()
    if not (C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID and GetInventoryItemID) then return end
    local skill, restricted = WeaponSkillLine()
    if restricted then skill = lastWeaponSkillLine else lastWeaponSkillLine = skill end
    local info = skill and C_SkillInfo.GetSkillLineInfoByID(skill)
    if not secret(info) and type(info) == "table" then return info.rank, info.modifier end
end
cards:Add("weapon", "武器技能", "physical", "int", "SKILL_LINES_CHANGED PLAYER_EQUIPMENT_CHANGED UPDATE_SHAPESHIFT_FORM UNIT_AURA", WeaponSkill, "sumCached", "武技")

local mainSchools = { MAGE = 3, WARLOCK = 6, PRIEST = 2, PALADIN = 2, DRUID = 4, SHAMAN = 4 }
local function LockedSpellPower(sources, highest, observedSchool, observedValue)
    local school, label
    if sources then
        if highest then school, label = sources.maxSchool, sources.maxLabel
        else school, label = sources.minSchool, sources.minLabel end
    end
    local locked = school ~= nil
    school = school or mainSchools[cards.Class()] or 3
    if school == observedSchool then return observedValue, label end
    local value = GetSpellBonusDamage(school)
    if secret(value) or type(value) == "number" then return value, label end
    if not locked then return observedValue end
end

local function SpellPower(sources, highest)
    if not GetSpellBonusDamage then return end
    if InCombatLockdown() or (sources and sources.compared) then
        return LockedSpellPower(sources, highest)
    end
    local low, high, minSchool, maxSchool, minLabel, maxLabel, incomplete
    for school = 2, 7 do
        local value = GetSpellBonusDamage(school)
        if secret(value) then return LockedSpellPower(sources, highest, school, value) end
        if type(value) ~= "number" then
            incomplete = true
        else
            if low == nil or value < low then low, minSchool, minLabel = value, school, school
            elseif value == low then minLabel = nil end
            if high == nil or value > high then high, maxSchool, maxLabel = value, school, school
            elseif value == high then maxLabel = nil end
        end
    end
    if incomplete then
        minLabel, maxLabel = nil, nil
    elseif sources then
        -- One comparison per refresh. Only public school IDs survive the read.
        sources.minSchool, sources.maxSchool = minSchool, maxSchool
        sources.minLabel, sources.maxLabel = minLabel, maxLabel
        sources.compared = true
    end
    if highest then return high, maxLabel end
    return low, minLabel
end
local aggregateEvents = spellEvents .. " PLAYER_REGEN_DISABLED UPDATE_SHAPESHIFT_FORM"
for event in pairs(ns.InfiniteTalentRole.talentEvents) do aggregateEvents = aggregateEvents .. " " .. event end
local schoolLabels = {}
cards:Add("spell", "法术强度", "spell", "int", aggregateEvents, SpellPower, nil, "法强", schoolLabels)
cards:Add("maxSpell", "最高法伤", "spell", "int", aggregateEvents, function(sources)
    return SpellPower(sources, true)
end, nil, "法伤", schoolLabels)
local schoolShorts = { "圣伤", "火伤", "自伤", "冰伤", "暗伤", "奥伤" }
for index, name in ipairs({ "神圣", "火焰", "自然", "冰霜", "暗影", "奥术" }) do
    local school = index + 1
    local label, short = name .. "法伤", schoolShorts[index]
    schoolLabels[school] = { label = label, short = short }
    cards:Add("school" .. school, label, "spell", "int", spellEvents, read("GetSpellBonusDamage", school), nil, short)
end
cards:Add("heal", "治疗强度", "heal", "int", spellEvents, read("GetSpellBonusHealing"), nil, "治疗")
cards:Add("sCrit", "法术暴击", "spell", "pct", ratingEvents .. " UNIT_STATS", function()
    if not GetSpellCritChance then return end
    local value = GetSpellCritChance()
    if secret(value) or value ~= nil then return value end
    return GetSpellCritChance(mainSchools[cards.Class()] or 3)
end, nil, "暴击")
cards:Add("sHaste", "法术急速", "spell", "pct", "UNIT_SPELL_HASTE COMBAT_RATING_UPDATE PLAYER_EQUIPMENT_CHANGED", read("UnitSpellHaste", "player"), nil, "急速")
cards:Add("pen", "法术穿透", "spell", "int", ratingEvents, read("GetSpellPenetration"), nil, "法穿")
cards:Add("def", "防御技能", "defense", "int", ratingEvents .. " SKILL_LINES_CHANGED", read("UnitDefenseSkill", "player"), "sumCached", "防御")
cards:Add("blockValue", "格挡值", "defense", "int", "UNIT_STATS UNIT_AURA PLAYER_EQUIPMENT_CHANGED", read("GetShieldBlock"), nil, "格值")
local regenEvents = "UNIT_STATS UNIT_AURA PLAYER_EQUIPMENT_CHANGED"
cards:Add("mp5", "战斗五回", "heal", "int", regenEvents, function()
    if GetManaRegen then return select(2, GetManaRegen()) end
end, "regen", "法回")
cards:Add("mp5Both", "双五回", "heal", "int", regenEvents, read("GetManaRegen"), "regenDual", "法回")
cards:Add("baseMp5", "基础五回", "heal", "int", regenEvents, read("GetManaRegen"), "regen", "回蓝")
cards:Add("hp5", "生命回复", "heal", "int", regenEvents, read("GetHealthRegen"), "regen", "回血")
local resistShorts = { "火抗", "自抗", "冰抗", "暗抗", "奥抗" }
for index, name in ipairs({ "火焰", "自然", "冰霜", "暗影", "奥术" }) do
    local school = index + 1 -- UnitResistance uses zero-based damage classes.
    cards:Add("resist" .. school, name .. "抗性", "defense", "int", "UNIT_RESISTANCES PLAYER_EQUIPMENT_CHANGED", function()
        if UnitResistance then return select(2, UnitResistance("player", school)) end
    end, nil, resistShorts[index])
end

cards.presetOrder = { "caster", "healer", "melee", "ranged", "hybrid", "tankWarrior", "tankPaladin", "tankDruid" }
cards.presetNames = { caster = "法系输出", healer = "治疗", melee = "物理近战", ranged = "物理远程",
    hybrid = "物法混伤", tankWarrior = "防战", tankPaladin = "防骑", tankDruid = "熊坦" }
cards.presets = {
    caster = { "maxSpell", "sHaste", "sCrit", "sHit", "mp5Both", "ilvl" },
    healer = { "heal", "sHaste", "sCrit", "mp5Both", "maxMana", "ilvl" },
    melee = { "ap", "hit", "exp", "crit", "haste", "ilvl" },
    ranged = { "rap", "rHit", "rCrit", "rHaste", "rSpeed", "ilvl" },
    hybrid = { "ap", "maxSpell", "hit", "exp", "crit", "haste", "ilvl" },
    tankWarrior = { "armor", "def", "dodge", "parry", "block", "blockValue", "hit", "exp", "ilvl" },
    tankPaladin = { "armor", "def", "dodge", "parry", "block", "hit", "exp", "maxSpell", "ilvl" },
    tankDruid = { "armor", "def", "ap", "dodge", "hit", "exp", "ilvl" },
}
local roles = { MAGE = "caster", WARLOCK = "caster", PRIEST = "healer", HUNTER = "ranged",
    DRUID = "caster", SHAMAN = "caster", PALADIN = "hybrid" }
function cards:DefaultPreset() return roles[self.Class()] or "melee" end
local legacyTank = { WARRIOR = "tankWarrior", PALADIN = "tankPaladin", DRUID = "tankDruid" }
function cards:ResolveLegacyPreset(key)
    if key == "tank" then return legacyTank[self.Class()] end
end

local talentRole = ns.InfiniteTalentRole
cards.presetEvents = {
    PLAYER_ENTERING_WORLD = true, UPDATE_SHAPESHIFT_FORM = true,
}
cards.presetRecheckEvents = talentRole.talentEvents
cards.presetRecheckDelay = talentRole.recheckDelay
for event in pairs(cards.presetRecheckEvents) do cards.presetEvents[event] = true end

function cards:DetectPreset()
    local class = self.Class()
    if talentRole.HasTalentTrees(class) then return talentRole.PlayerStatsPreset(class) end
    return self:DefaultPreset()
end
