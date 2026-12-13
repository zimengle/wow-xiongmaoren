local _, ns = ...
if not ns.Build.Is("retail") then return end

local cards = ns.PlayerStatsCatalog:New(false)
ns.PlayerStatsAdapter = cards
local read = cards.Reader
cards:AddBase()

local function PrimaryIndex()
    local api = C_SpecializationInfo
    local getSpec = api and api.GetSpecialization or GetSpecialization
    local getInfo = api and api.GetSpecializationInfo or GetSpecializationInfo
    local spec = getSpec and getSpec()
    if cards.Secret(spec) or type(spec) ~= "number" or spec <= 0 or spec % 1 ~= 0 or not getInfo then return end
    local index = select(6, getInfo(spec))
    if not cards.Secret(index) and type(index) == "number" and (index == 1 or index == 2 or index == 4) then
        return index
    end
end

local specialization = "PLAYER_SPECIALIZATION_CHANGED"
local ratings = "COMBAT_RATING_UPDATE UNIT_AURA"
local primaryNames = { [1] = "力量", [2] = "敏捷", [4] = "智力" }
cards:Add("primary", "主属性", "base", "int", "UNIT_STATS " .. specialization, function()
    local index = PrimaryIndex()
    if index and UnitStat then return select(2, UnitStat("player", index)) end
end, nil, function()
    local index = PrimaryIndex()
    return (index and primaryNames[index]) or "主属"
end)
local function CritChance(source)
    if source == "melee" then
        if GetCritChance then return GetCritChance() end
    elseif source == "ranged" then
        if GetRangedCritChance then return GetRangedCritChance() end
    elseif GetSpellCritChance then
        return GetSpellCritChance(source)
    end
end

-- First take the lowest spell school, then the highest of spell, melee and ranged.
local critSources = { 2, 3, 4, 5, 6, 7, "melee", "ranged" }
cards:Add("crit", "暴击", "physical", "pct", ratings .. " UNIT_STATS PLAYER_EQUIPMENT_CHANGED UPDATE_SHAPESHIFT_FORM "
    .. specialization .. " PLAYER_REGEN_DISABLED", function(sources)
    local locked = sources and sources.crit
    local combat = InCombatLockdown()
    if combat and locked then return CritChance(locked) end
    local best, winner, incomplete
    for i, source in ipairs(critSources) do
        local value = CritChance(source)
        if cards.Secret(value) then
            if locked and locked ~= source then return CritChance(locked) end
            return value
        end
        if type(value) ~= "number" then
            incomplete = true
        elseif best == nil or (i <= 6 and value < best) or (i > 6 and value > best) then
            best, winner = value, source
        end
    end
    if sources and not combat and not incomplete then sources.crit = winner end
    return best
end)
cards:Add("haste", "急速", "physical", "pct", ratings .. " UNIT_SPELL_HASTE", read("GetHaste"))
cards:Add("mastery", "精通", "spell", "pct", ratings .. " MASTERY_UPDATE " .. specialization, read("GetMasteryEffect"))
cards:Add("vers", "全能", "defense", "pct", ratings, function()
    local rating = CR_VERSATILITY_DAMAGE_DONE
    if not rating then return end
    local bonus
    if GetCombatRatingBonus then bonus = GetCombatRatingBonus(rating) end
    if GetVersatilityBonus then return bonus, GetVersatilityBonus(rating) end
    return bonus
end, "sum")
cards:Add("leech", "吸血", "heal", "pct", ratings .. " LIFESTEAL_UPDATE", read("GetLifesteal"))
cards:Add("avoid", "闪避", "defense", "pct", ratings .. " AVOIDANCE_UPDATE", read("GetAvoidance"))
cards.presets.standard = { "ilvl", "primary", "crit", "haste", "mastery", "vers", "leech", "avoid" }
function cards:DefaultPreset() return "standard" end
