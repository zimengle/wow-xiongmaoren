local addon = LFGEnhanced
local Data = { specs = {}, specList = {}, sections = {}, rows = {} }
addon.RaidCompData = Data

-- Composition capabilities, not an aura monitor or a talent/learned-spell scan.
-- Facts reviewed against https://www.wowraidcomp.com/forever/ (2026-12-11).
-- A chosen spec describes an expected build. Pet-dependent effects and optional
-- talents remain possible; a class with no assigned spec never proves a talent.
Data.classes = {
    DRUID = "Druid", HUNTER = "Hunter", MAGE = "Mage", PALADIN = "Paladin",
    PRIEST = "Priest", ROGUE = "Rogue", SHAMAN = "Shaman", WARLOCK = "Warlock",
    WARRIOR = "Warrior",
}
Data.source = "https://www.wowraidcomp.com/forever/"
Data.limitations = "Capabilities assume an appropriate learned build, not active buffs. Talents, pets, cooldowns, range and mutually exclusive effects are not inspected."

-- Familiar native talent-tree/form artwork; these are visual identifiers only,
-- not an inferred specialization or a dependency on any spell/talent API.
local specIcons = {
    druid_balance = "Spell_Nature_StarFall", druid_feral = "Ability_Druid_CatForm",
    druid_feral_tank = "Ability_Racial_BearForm", druid_restoration = "Spell_Nature_HealingTouch",
    hunter_beast_mastery = "Ability_Hunter_BeastTaming", hunter_marksmanship = "Ability_Marksmanship",
    hunter_survival = "Ability_Hunter_SwiftStrike",
    mage_arcane = "Spell_Holy_MagicalSentry", mage_fire = "Spell_Fire_FireBolt02", mage_frost = "Spell_Frost_FrostBolt02",
    paladin_holy = "Spell_Holy_HolyBolt", paladin_protection = "Spell_Holy_DevotionAura",
    paladin_retribution = "Spell_Holy_AuraOfLight",
    priest_discipline = "Spell_Holy_WordFortitude", priest_holy = "Spell_Holy_GuardianSpirit",
    priest_shadow = "Spell_Shadow_ShadowWordPain",
    rogue_assassination = "Ability_Rogue_Eviscerate", rogue_combat = "Ability_BackStab", rogue_subtlety = "Ability_Stealth",
    shaman_elemental = "Spell_Nature_Lightning", shaman_enhancement = "Spell_Nature_LightningShield",
    shaman_restoration = "Spell_Nature_MagicImmunity",
    warlock_affliction = "Spell_Shadow_DeathCoil", warlock_demonology = "Spell_Shadow_Metamorphosis",
    warlock_destruction = "Spell_Shadow_RainOfFire",
    warrior_arms = "Ability_Warrior_SavageBlow", warrior_fury = "Ability_Warrior_InnerRage",
    warrior_protection = "Ability_Warrior_DefensiveStance",
}

local function Spec(id, class, label, role)
    local spec = { id = id, class = class, label = label, role = role,
        icon = specIcons[id] and ("Interface\\Icons\\" .. specIcons[id]) or nil }
    Data.specs[id] = spec
    Data.specList[#Data.specList + 1] = spec
end

Spec("druid_balance", "DRUID", "Balance", "DAMAGER")
Spec("druid_feral", "DRUID", "Feral", "DAMAGER")
Spec("druid_feral_tank", "DRUID", "Feral Tank", "TANK")
Spec("druid_restoration", "DRUID", "Restoration", "HEALER")
Spec("hunter_beast_mastery", "HUNTER", "Beast Mastery", "DAMAGER")
Spec("hunter_marksmanship", "HUNTER", "Marksmanship", "DAMAGER")
Spec("hunter_survival", "HUNTER", "Survival", "DAMAGER")
Spec("mage_arcane", "MAGE", "Arcane", "DAMAGER")
Spec("mage_fire", "MAGE", "Fire", "DAMAGER")
Spec("mage_frost", "MAGE", "Frost", "DAMAGER")
Spec("paladin_holy", "PALADIN", "Holy", "HEALER")
Spec("paladin_protection", "PALADIN", "Protection", "TANK")
Spec("paladin_retribution", "PALADIN", "Retribution", "DAMAGER")
Spec("priest_discipline", "PRIEST", "Discipline", "HEALER")
Spec("priest_holy", "PRIEST", "Holy", "HEALER")
Spec("priest_shadow", "PRIEST", "Shadow", "DAMAGER")
Spec("rogue_assassination", "ROGUE", "Assassination", "DAMAGER")
Spec("rogue_combat", "ROGUE", "Combat", "DAMAGER")
Spec("rogue_subtlety", "ROGUE", "Subtlety", "DAMAGER")
Spec("shaman_elemental", "SHAMAN", "Elemental", "DAMAGER")
Spec("shaman_enhancement", "SHAMAN", "Enhancement", "DAMAGER")
Spec("shaman_restoration", "SHAMAN", "Restoration", "HEALER")
Spec("warlock_affliction", "WARLOCK", "Affliction", "DAMAGER")
Spec("warlock_demonology", "WARLOCK", "Demonology", "DAMAGER")
Spec("warlock_destruction", "WARLOCK", "Destruction", "DAMAGER")
Spec("warrior_arms", "WARRIOR", "Arms", "DAMAGER")
Spec("warrior_fury", "WARRIOR", "Fury", "DAMAGER")
Spec("warrior_protection", "WARRIOR", "Protection", "TANK")

local classRows = {}
local rowList = {}
local function Section(id, label)
    local section = { id = id, label = label, rows = {} }
    Data.sections[#Data.sections + 1] = section
    return section
end

-- Provider entries are class tokens (class capability), spec IDs (build
-- assumption), or ?CLASS (pet/optional-talent capability, never assumed).
local function Row(section, id, label, scope, providers, note)
    local row = { id = id, label = label, scope = scope, note = note, providers = {}, specClasses = {} }
    local indexed = {}
    for _, provider in ipairs(providers) do
        local optional = provider:sub(1, 1) == "?"
        local key = optional and provider:sub(2) or provider
        local spec = Data.specs[key]
        local class = spec and spec.class or key
        row.providers[key] = optional and "possible" or "known"
        if spec then row.specClasses[class] = true end
        if not classRows[class] then classRows[class] = {} end
        if not indexed[class] then
            classRows[class][#classRows[class] + 1] = row
            indexed[class] = true
        end
    end
    section.rows[#section.rows + 1] = row
    Data.rows[id] = row
    rowList[#rowList + 1] = row
end

local raid = Section("raid_buffs", "Raid Buffs")
Row(raid, "intellect", "Intellect", "RAID", {"MAGE"}, "Arcane Brilliance.")
Row(raid, "stamina", "Stamina", "RAID", {"PRIEST"}, "Prayer of Fortitude.")
Row(raid, "spirit", "Spirit", "RAID", {"PRIEST"}, "Prayer of Spirit.")
Row(raid, "flat_stats", "Stats (Flat)", "RAID", {"DRUID"}, "Gift of the Wild.")
Row(raid, "critical_strike", "3% Critical Strike", "RAID", {"druid_balance", "druid_feral", "druid_feral_tank"}, "Moonkin Aura or Leader of the Pack; requires the appropriate talent and form.")
Row(raid, "ranged_attack_power", "Ranged Attack Power", "RAID", {"hunter_marksmanship"}, "Trueshot Aura; expected Marksmanship talent.")
Row(raid, "melee_attack_power", "Melee Attack Power", "RAID", {"WARRIOR", "?HUNTER"}, "Battle Shout, or a suitable wolf pet's Furious Howl. Pet choice is not inspected.")
Row(raid, "blessing_might", "Greater Blessing of Might", "RAID", {"PALADIN"}, "Greater Blessing of Might. Only one blessing per paladin on each player.")
Row(raid, "percent_stats", "10% Stats", "RAID", {"PALADIN"}, "Greater Blessing of Kings. Only one blessing per paladin on each player.")
Row(raid, "mana_restoration", "Mana Restoration", "RAID", {"PALADIN"}, "Greater Blessing of Wisdom. Only one blessing per paladin on each player.")

local raidTotems = Section("raid_totems", "Raid Totems")
Row(raidTotems, "windfury", "Windfury", "RAID", {"SHAMAN"}, "Windfury Totem; a weapon cannot benefit from both Windfury and Flametongue Totem.")
Row(raidTotems, "flametongue", "Flametongue", "RAID", {"SHAMAN"}, "Flametongue Totem; a weapon cannot benefit from both Flametongue and Windfury Totem.")
Row(raidTotems, "grace_of_air", "Grace of Air", "RAID", {"SHAMAN"}, "Grace of Air Totem. Other air totems may compete for the same totem slot.")
Row(raidTotems, "strength_of_earth", "Strength of Earth", "RAID", {"SHAMAN"}, "Strength of Earth Totem. Other earth totems may compete for the same totem slot.")

local party = Section("party_buffs", "Party Buffs")
Row(party, "party_spirit", "Spirit", "PARTY", {"priest_shadow"}, "Dark Inspiration; expected Shadow talent.")
Row(party, "party_health_return", "Health Return", "PARTY", {"priest_shadow"}, "Vampiric Embrace; expected Shadow talent.")
Row(party, "party_stamina", "Stamina", "PARTY", {"?WARLOCK"}, "Blood Pact requires an imp. An imp and a felhunter cannot be active together.")
Row(party, "party_auras", "Auras", "PARTY", {"PALADIN"}, "Devotion, Concentration or Retribution Aura; only one aura per paladin can be active.")

local partyTotems = Section("party_totems", "Party Totems")
Row(partyTotems, "mana_tide", "Mana Tide", "PARTY", {"shaman_restoration"}, "Mana Tide Totem; expected Restoration talent.")
Row(partyTotems, "mana_spring", "Mana Spring", "PARTY", {"SHAMAN"}, "Mana Spring Totem; water totems compete for the same slot.")
Row(partyTotems, "healing_stream", "Healing Stream", "PARTY", {"SHAMAN"}, "Healing Stream Totem; water totems compete for the same slot.")
Row(partyTotems, "windwall", "Windwall", "PARTY", {"SHAMAN"}, "Windwall Totem; air totems compete for the same slot.")
Row(partyTotems, "stoneskin", "Stoneskin", "PARTY", {"SHAMAN"}, "Stoneskin Totem; earth totems compete for the same slot.")
Row(partyTotems, "grounding", "Grounding", "PARTY", {"SHAMAN"}, "Grounding Totem; air totems compete for the same slot.")
Row(partyTotems, "tremor", "Tremor", "PARTY", {"SHAMAN"}, "Tremor Totem; earth totems compete for the same slot.")

local single = Section("single_player", "Single-Player Buffs")
Row(single, "power_infusion", "Power Infusion", "SINGLE", {"priest_discipline"}, "Expected Discipline talent. Target and cooldown availability are not inspected.")
Row(single, "innervate", "Innervate", "SINGLE", {"DRUID"}, "Target and cooldown availability are not inspected.")

local offensive = Section("offensive_debuffs", "Offensive Debuffs")
Row(offensive, "magic_damage", "10% Magic Damage", "RAID", {"WARLOCK"}, "Curse of the Elements. A target can have only one curse per warlock.")
Row(offensive, "judgement_light", "Judgement of Light", "RAID", {"PALADIN"}, "A target can have only one judgement per paladin.")
Row(offensive, "judgement_wisdom", "Judgement of Wisdom", "RAID", {"PALADIN"}, "A target can have only one judgement per paladin.")
Row(offensive, "judgement_crusader", "Judgement of the Crusader", "RAID", {"PALADIN"}, "A target can have only one judgement per paladin.")

local armor = Section("armor_reduction", "Armor Reduction")
Row(armor, "major_armor", "Major Armor", "RAID", {"WARRIOR", "ROGUE"}, "Sunder Armor or Expose Armor; provider counts are not stacking amounts.")
Row(armor, "minor_armor", "Minor Armor", "RAID", {"DRUID", "WARLOCK", "?HUNTER"}, "Faerie Fire, Curse of Recklessness or a suitable tallstrider pet. Pet choice is not inspected.")

local reductions = Section("reduction_debuffs", "Reduction Debuffs")
Row(reductions, "attack_power_reduction", "Attack Power", "RAID", {"WARRIOR", "druid_feral", "druid_feral_tank", "?PALADIN", "?HUNTER"}, "Demoralizing Shout/Roar, Vindication or a suitable carrion pet. Optional talent and pet choices remain possible.")
Row(reductions, "attack_speed_reduction", "Attack Speed", "RAID", {"WARRIOR"}, "Thunder Clap.")
Row(reductions, "casting_speed_reduction", "Casting Speed", "RAID", {"WARLOCK", "ROGUE", "?HUNTER"}, "Curse of Tongues, Mind-Numbing Poison or a suitable bat pet. Pet choice is not inspected.")
Row(reductions, "healing_reduction", "Healing", "RAID", {"warrior_arms", "ROGUE", "?HUNTER"}, "Mortal Strike, Wound Poison or a suitable crocolisk pet; strengths differ and do not sum.")
Row(reductions, "hit_reduction", "2% Hit", "RAID", {"HUNTER", "druid_balance"}, "Scorpid Sting or Insect Swarm; these effects do not stack.")

local resistance = Section("resistance", "Resistance")
Row(resistance, "shadow_resistance", "Shadow Resistance", "RAID", {"PRIEST"}, "Prayer of Shadow Protection.")
Row(resistance, "nature_resistance", "Nature Resistance", "RAID", {"HUNTER"}, "Aspect of the Wild; range and current aspect are not inspected.")
Row(resistance, "resistance_auras", "Resistance Auras", "PARTY", {"PALADIN"}, "Fire, Frost or Shadow Resistance Aura; only one aura per paladin can be active.")
Row(resistance, "resistance_totems", "Resistance Totems", "PARTY", {"SHAMAN"}, "Fire, Frost or Nature Resistance Totem; selected totem and range are not inspected.")

local utility = Section("raid_utility", "Raid Utility")
Row(utility, "magic_utility", "Magic", "RAID", {"MAGE"}, "Amplify Magic or Dampen Magic; these are alternatives, not simultaneous coverage.")
Row(utility, "combat_resurrection", "Combat Resurrection", "RAID", {"DRUID", "WARLOCK"}, "Rebirth or a prepared Soulstone. Cooldowns, reagents and Soulstone targets are not inspected.")

local offensiveDispel = Section("offensive_dispels", "Offensive Dispels")
Row(offensiveDispel, "offensive_magic", "Magic", "RAID", {"PRIEST", "SHAMAN", "?WARLOCK"}, "Dispel Magic, Purge or a felhunter's Devour Magic. Pet choice is not inspected.")
Row(offensiveDispel, "frenzy", "Frenzy", "RAID", {"HUNTER"}, "Tranquilizing Shot must be learned; the roster does not prove learned spells.")

local defensiveDispel = Section("defensive_dispels", "Defensive Dispels")
Row(defensiveDispel, "defensive_magic", "Magic", "RAID", {"PRIEST", "PALADIN", "?WARLOCK"}, "Dispel Magic, Cleanse or a felhunter's Devour Magic. Pet choice is not inspected.")
Row(defensiveDispel, "curse", "Curse", "RAID", {"MAGE", "DRUID"}, "Remove Lesser Curse or Remove Curse.")
Row(defensiveDispel, "disease", "Disease", "RAID", {"PRIEST", "PALADIN", "SHAMAN"}, "Class disease removal capabilities; learned spells and targets are not inspected.")
Row(defensiveDispel, "poison", "Poison", "RAID", {"DRUID", "PALADIN", "SHAMAN"}, "Class poison removal capabilities; learned spells and targets are not inspected.")

-- Limits belong to the ability choices. They do not change provider counts.
local coverageWarnings = {
    ["Each Paladin can have one aura active at a time, including resistance auras."] = { "party_auras", "resistance_auras" },
    ["Each Paladin can give a player one blessing at a time."] = { "blessing_might", "percent_stats", "mana_restoration" },
    ["Each Shaman can have one totem of each element active at a time."] = {
        "grace_of_air", "strength_of_earth", "mana_tide", "mana_spring", "healing_stream", "windwall",
        "stoneskin", "grounding", "tremor", "resistance_totems",
    },
    ["One totem per element per Shaman. Windfury and Flametongue cannot both affect the same player."] = { "windfury", "flametongue" },
}
for warning, rowIDs in pairs(coverageWarnings) do
    for _, rowID in ipairs(rowIDs) do Data.rows[rowID].coverageWarning = warning end
end

-- Tooltip-only facts. These records are built once and never consulted by the
-- analyzer. Names identify abilities, while descriptions summarize their use;
-- no spell lookups, native tooltip scans or talent inspections are needed.
-- Verified current Forever spell/effect identities at the level-60 rank cap.
-- Descriptions are base level-60 Forever effects, not live player-modified values.
local level60Spells = {
    ["Abolish Disease"] = 552,
    ["Abolish Poison"] = 2893,
    ["Amplify Magic"] = 10170,
    ["Arcane Brilliance"] = 23028,
    ["Aspect of the Wild"] = 20190,
    ["Battle Shout"] = 25289,
    ["Blood Pact"] = 11767,
    ["Cleanse"] = 4987,
    ["Concentration Aura"] = 19746,
    ["Cure Disease"] = 2870,
    ["Cure Poison"] = 526,
    ["Curse of Recklessness"] = 11717,
    ["Curse of Tongues"] = 11719,
    ["Curse of the Elements"] = 1311680,
    ["Dampen Magic"] = 10174,
    ["Dark Inspiration"] = 1326168,
    ["Demoralizing Roar"] = 9898,
    ["Demoralizing Screech"] = 24579,
    ["Demoralizing Shout"] = 11556,
    ["Devotion Aura"] = 10293,
    ["Devour Magic"] = 19736,
    ["Disease Cleansing Totem"] = 8170,
    ["Dismember"] = 1264933,
    ["Dispel Magic"] = 988,
    ["Dust Cloud"] = 1265904,
    ["Expose Armor"] = 11198,
    ["Faerie Fire"] = 9907,
    ["Fire Resistance Aura"] = 19900,
    ["Fire Resistance Totem"] = 10538,
    ["Flametongue Totem"] = 16387,
    ["Frost Resistance Aura"] = 19898,
    ["Frost Resistance Totem"] = 10479,
    ["Furious Howl"] = 24597,
    ["Gift of the Wild"] = 21850,
    ["Grace of Air Totem"] = 25359,
    ["Greater Blessing of Kings"] = 25898,
    ["Greater Blessing of Might"] = 25916,
    ["Greater Blessing of Wisdom"] = 25918,
    ["Grounding Totem"] = 8177,
    ["Healing Stream Totem"] = 10463,
    ["Innervate"] = 29166,
    ["Insect Swarm"] = 24977,
    ["Judgement of Light"] = 20346,
    ["Judgement of Wisdom"] = 20355,
    ["Judgement of the Crusader"] = 20303,
    ["Leader of the Pack"] = 17007,
    ["Mana Spring Totem"] = 10497,
    ["Mana Tide Totem"] = 1325256,
    ["Mind-Numbing Poison"] = 11399,
    ["Moonkin Aura"] = 24907,
    ["Mortal Strike"] = 21553,
    ["Nature Resistance Totem"] = 10601,
    ["Poison Cleansing Totem"] = 8166,
    ["Power Infusion"] = 10060,
    ["Prayer of Fortitude"] = 21564,
    ["Prayer of Shadow Protection"] = 27683,
    ["Prayer of Spirit"] = 27681,
    ["Purge"] = 8012,
    ["Rebirth"] = 20748,
    ["Remove Curse"] = 2782,
    ["Remove Lesser Curse"] = 475,
    ["Retribution Aura"] = 10301,
    ["Scorpid Sting"] = 3043,
    ["Shadow Resistance Aura"] = 19896,
    ["Sonic Blast"] = 1264482,
    ["Soulstone"] = 20765,
    ["Stoneskin Totem"] = 10408,
    ["Strength of Earth Totem"] = 25361,
    ["Sunder Armor"] = 11597,
    ["Thunder Clap"] = 11581,
    ["Tranquilizing Shot"] = 19801,
    ["Tremor Totem"] = 8143,
    ["Trueshot Aura"] = 20906,
    ["Vampiric Embrace"] = 15286,
    ["Vindication"] = 440667,
    ["Windfury Totem"] = 10614,
    ["Windwall Totem"] = 15112,
    ["Wound Poison"] = 13227,
}

local function Ability(name, class, description, icon, build)
    return { name = name, class = class, build = build, description = description, spellID = level60Spells[name],
        icon = icon and ("Interface\\Icons\\" .. icon) or nil }
end
local function Sources(id, abilities)
    Data.rows[id].sources = abilities
end

Sources("intellect", {
    Ability("Arcane Brilliance", "MAGE", "Grants 31 Intellect.", "Spell_Holy_ArcaneIntellect"),
})
Sources("stamina", {
    Ability("Prayer of Fortitude", "PRIEST", "Grants 70 Stamina.", "Spell_Holy_PrayerOfFortitude"),
})
Sources("spirit", {
    Ability("Prayer of Spirit", "PRIEST", "Grants 40 Spirit.", "Spell_Holy_DivineSpirit"),
})
Sources("flat_stats", {
    Ability("Gift of the Wild", "DRUID", "Grants 385 armor, 16 to all attributes and 27 to all resistances.", "Spell_Nature_Regeneration"),
})
Sources("critical_strike", {
    Ability("Leader of the Pack", "DRUID", "Grants 3% critical strike chance within 45 yards.", "Spell_Nature_UnyeildingStamina", "Feral / Feral Tank"),
    Ability("Moonkin Aura", "DRUID", "Grants 3% critical strike chance within 45 yards.", "Spell_Nature_ForceOfNature", "Balance"),
})
Sources("ranged_attack_power", {
    Ability("Trueshot Aura", "HUNTER", "Increases ranged attack power by 90 within 45 yards.", "Ability_TrueShot", "Marksmanship"),
})
Sources("melee_attack_power", {
    Ability("Battle Shout", "WARRIOR", "Increases melee attack power by 140.", "Ability_Warrior_BattleShout"),
    Ability("Furious Howl", "HUNTER", "Increases melee attack power by 84.", "Ability_Hunter_Pet_Wolf", "Wolf pet"),
})
Sources("blessing_might", {
    Ability("Greater Blessing of Might", "PALADIN", "Grants 133 melee attack power.", "Spell_Holy_GreaterBlessingOfKings"),
})
Sources("percent_stats", {
    Ability("Greater Blessing of Kings", "PALADIN", "Grants 10% total stats.", "Spell_Magic_GreaterBlessingOfKings"),
})
Sources("mana_restoration", {
    Ability("Greater Blessing of Wisdom", "PALADIN", "Restores 40 mana every 5 seconds.", "Spell_Holy_GreaterBlessingOfWisdom"),
})
Sources("windfury", {
    Ability("Windfury Totem", "SHAMAN", "Main-hand hits gain a 20% chance of 1 extra attack with 246 bonus melee attack power. Range 30 yards.", "Spell_Nature_Windfury"),
})
Sources("flametongue", {
    Ability("Flametongue Totem", "SHAMAN", "Adds approximately 17-55 Fire damage to main-hand hits, varying with weapon speed. Range 30 yards.", "Spell_Nature_GuardianWard"),
})
Sources("grace_of_air", {
    Ability("Grace of Air Totem", "SHAMAN", "Increases Agility by 89 within 30 yards.", "Spell_Nature_InvisibilityTotem"),
})
Sources("strength_of_earth", {
    Ability("Strength of Earth Totem", "SHAMAN", "Increases Strength by 53 within 30 yards.", "Spell_Nature_EarthBindTotem"),
})
Sources("party_spirit", {
    Ability("Dark Inspiration", "PRIEST", "Grants 15% Spirit.", "Spell_Warlock_DemonSoul", "Shadow"),
})
Sources("party_health_return", {
    Ability("Vampiric Embrace", "PRIEST", "Converts 10% of the priest's Shadow spell damage into party healing (100% more for the priest).", "Spell_Shadow_UnSummonBuilding", "Shadow"),
})
Sources("party_stamina", {
    Ability("Blood Pact", "WARLOCK", "Increases Stamina by 54 within 30 yards.", "Spell_Shadow_BloodBoil", "Imp pet"),
})
Sources("party_auras", {
    Ability("Devotion Aura", "PALADIN", "Grants 735 armor within 30 yards.", "Spell_Holy_DevotionAura"),
    Ability("Concentration Aura", "PALADIN", "Grants a 35% chance to avoid spell pushback within 30 yards.", "Spell_Holy_MindSooth"),
    Ability("Retribution Aura", "PALADIN", "Affected allies return 20 Holy damage to attackers when struck. Range 30 yards.", "Spell_Holy_AuraOfLight"),
})
Sources("mana_tide", {
    Ability("Mana Tide Totem", "SHAMAN", "Restores 290 mana to allies every 3 seconds within 30 yards.", "Spell_Frost_SummonWaterElemental", "Restoration"),
})
Sources("mana_spring", {
    Ability("Mana Spring Totem", "SHAMAN", "Restores 10 mana to allies every 2 seconds within 30 yards.", "Spell_Nature_ManaRegenTotem"),
})
Sources("healing_stream", {
    Ability("Healing Stream Totem", "SHAMAN", "Restores 11 health to allies every 2 seconds within 30 yards.", "INV_Spear_04"),
})
Sources("windwall", {
    Ability("Windwall Totem", "SHAMAN", "Reduces allies' ranged damage taken by 64 within 30 yards.", "Spell_Nature_EarthBind"),
})
Sources("stoneskin", {
    Ability("Stoneskin Totem", "SHAMAN", "Reduces allies' Physical damage taken by 30 within 30 yards.", "Spell_Nature_StoneSkinTotem"),
})
Sources("grounding", {
    Ability("Grounding Totem", "SHAMAN", "Redirects 1 harmful non-area spell from a party member into the totem within 30 yards.", "Spell_Nature_GroundingTotem"),
})
Sources("tremor", {
    Ability("Tremor Totem", "SHAMAN", "Removes Fear, Charm and Sleep effects from allies within 30 yards.", "Spell_Nature_TremorTotem"),
})
Sources("power_infusion", {
    Ability("Power Infusion", "PRIEST", "Increases an ally's spell damage and healing done by 20%.", "Spell_Holy_PowerInfusion", "Discipline"),
})
Sources("innervate", {
    Ability("Innervate", "DRUID", "Increases an ally's mana regeneration by 400% and allows 100% regeneration while casting.", "Spell_Nature_Lightning"),
})
Sources("magic_damage", {
    Ability("Curse of the Elements", "WARLOCK", "Reduces an enemy's Magic resistances by 75 and increases Magic damage they take by 10%.", "Spell_Shadow_ChillTouch"),
})
Sources("judgement_light", {
    Ability("Judgement of Light", "PALADIN", "Melee hits against the judged enemy can restore 61 health to the attacker.", "Spell_Holy_HealingAura"),
})
Sources("judgement_wisdom", {
    Ability("Judgement of Wisdom", "PALADIN", "Attacks and spells against the judged enemy can restore 59 mana to the attacker.", "Spell_Holy_RighteousnessAura"),
})
Sources("judgement_crusader", {
    Ability("Judgement of the Crusader", "PALADIN", "Increases the judged enemy's Holy damage taken by up to 161.", "Spell_Holy_HolySmite"),
})
Sources("major_armor", {
    Ability("Sunder Armor", "WARRIOR", "Reduces an enemy's Armor by 450 per stack, up to 5 stacks (2250 Armor).", "Ability_Warrior_Sunder"),
    Ability("Expose Armor", "ROGUE", "Reduces an enemy's Armor by 450 per combo point, up to 2250 at 5 points.", "Ability_Warrior_Riposte"),
})
Sources("minor_armor", {
    Ability("Faerie Fire", "DRUID", "Reduces an enemy's armor by 505 and prevents stealth or invisibility.", "Spell_Nature_FaerieFire"),
    Ability("Curse of Recklessness", "WARLOCK", "Reduces an enemy's Armor by 505; that enemy ignores Fear/Horror and will not flee.", "Spell_Shadow_UnholyStrength"),
    Ability("Dust Cloud", "HUNTER", "Reduces one enemy's Armor by 505.", "Spell_Nature_Sleep", "Tallstrider pet"),
})
Sources("attack_power_reduction", {
    Ability("Demoralizing Shout", "WARRIOR", "Reduces nearby enemies' melee attack power by 210.", "Ability_Warrior_WarCry"),
    Ability("Demoralizing Roar", "DRUID", "Reduces nearby enemies' melee attack power by 207.", nil, "Feral / Feral Tank"),
    Ability("Vindication", "PALADIN", "Damaging melee attacks can reduce an enemy's melee attack power by 204.", "Spell_Holy_Vindication", "Optional talent"),
    Ability("Demoralizing Screech", "HUNTER", "Reduces the melee attack power of enemies near the pet by 204.", "Ability_Hunter_Pet_Vulture", "Carrion pet"),
})
Sources("attack_speed_reduction", {
    Ability("Thunder Clap", "WARRIOR", "Increases time between attacks by 20% for up to 4 nearby enemies.", "Spell_Nature_ThunderClap"),
})
Sources("casting_speed_reduction", {
    Ability("Curse of Tongues", "WARLOCK", "Increases an enemy's spell casting time by 60%.", "Spell_Shadow_CurseOfTounges"),
    Ability("Mind-Numbing Poison", "ROGUE", "Poisoned weapon strikes can increase an enemy's spell casting time by 60%.", "Spell_Nature_NullifyDisease"),
    Ability("Sonic Blast", "HUNTER", "Increases an enemy's spell casting time by 30%.", "Ability_Vehicle_SonicShockWave", "Bat pet"),
})
Sources("healing_reduction", {
    Ability("Mortal Strike", "WARRIOR", "Reduces an enemy's healing received by 50%.", "Ability_Warrior_SavageBlow", "Arms"),
    Ability("Wound Poison", "ROGUE", "Poisoned weapon strikes can reduce an enemy's healing received by 165 per stack, up to 5 stacks (825 total).", "INV_Misc_Herb_16"),
    Ability("Dismember", "HUNTER", "Reduces an enemy's healing received by 25%.", "Ability_Hunter_Pet_Crocolisk", "Crocolisk pet"),
})
Sources("hit_reduction", {
    Ability("Scorpid Sting", "HUNTER", "Reduces an enemy's chance to hit with attacks by 2%.", "Ability_Hunter_CriticalShot"),
    Ability("Insect Swarm", "DRUID", "Reduces an enemy's hit chance by 2%.", "Spell_Nature_InsectSwarm", "Balance"),
})
Sources("shadow_resistance", {
    Ability("Prayer of Shadow Protection", "PRIEST", "Grants 60 Shadow resistance.", "Spell_Holy_PrayerOfShadowProtection"),
})
Sources("nature_resistance", {
    Ability("Aspect of the Wild", "HUNTER", "Increases Nature resistance by 60 within 30 yards.", "Spell_Nature_ProtectionFormNature"),
})
Sources("resistance_auras", {
    Ability("Fire Resistance Aura", "PALADIN", "Grants 60 Fire resistance within 30 yards.", "Spell_Fire_SealOfFire"),
    Ability("Frost Resistance Aura", "PALADIN", "Grants 60 Frost resistance within 30 yards.", "Spell_Frost_WizardMark"),
    Ability("Shadow Resistance Aura", "PALADIN", "Grants 60 Shadow resistance within 30 yards.", "Spell_Shadow_SealOfKings"),
})
Sources("resistance_totems", {
    Ability("Fire Resistance Totem", "SHAMAN", "Increases Fire resistance by 60 within 30 yards.", "Spell_FireResistanceTotem_01"),
    Ability("Frost Resistance Totem", "SHAMAN", "Increases Frost resistance by 60 within 30 yards.", "Spell_FrostResistanceTotem_01"),
    Ability("Nature Resistance Totem", "SHAMAN", "Increases Nature resistance by 60 within 30 yards.", "Spell_Nature_NatureResistanceTotem"),
})
Sources("magic_utility", {
    Ability("Amplify Magic", "MAGE", "Increases a friendly target's spell damage taken by up to 113 and healing received by up to 225.", "Spell_Holy_FlashHeal"),
    Ability("Dampen Magic", "MAGE", "Reduces a friendly target's spell damage taken by up to 135 and healing received by up to 270.", "Spell_Nature_AbolishMagic"),
})
Sources("combat_resurrection", {
    Ability("Rebirth", "DRUID", "Resurrects an ally in combat with 2200 health and 2800 mana.", "Spell_Nature_Reincarnation"),
    Ability("Soulstone", "WARLOCK", "Allows an ally to self-resurrect with 2200 health and 2800 mana.", "INV_Misc_Orb_04"),
})
Sources("offensive_magic", {
    Ability("Purge", "SHAMAN", "Removes up to 2 beneficial Magic effects from an enemy.", "Spell_Nature_Purge"),
    Ability("Dispel Magic", "PRIEST", "Removes 2 harmful Magic effects from an ally or 2 beneficial Magic effects from an enemy.", "Spell_Holy_DispelMagic"),
    Ability("Devour Magic", "WARLOCK", "Removes 1 harmful Magic effect from an ally or 1 beneficial Magic effect from an enemy.", "Spell_Nature_Purge", "Felhunter pet"),
})
Sources("frenzy", {
    Ability("Tranquilizing Shot", "HUNTER", "Attempts to remove 1 Frenzy effect from an enemy creature.", "Spell_Nature_FaerieFire"),
})
Sources("defensive_magic", {
    Ability("Cleanse", "PALADIN", "Removes 1 poison, 1 disease and 1 harmful Magic effect from an ally.", "Spell_Holy_Renew"),
    Ability("Dispel Magic", "PRIEST", "Removes 2 harmful Magic effects from an ally or 2 beneficial Magic effects from an enemy.", "Spell_Holy_DispelMagic"),
    Ability("Devour Magic", "WARLOCK", "Removes 1 harmful Magic effect from an ally or 1 beneficial Magic effect from an enemy.", "Spell_Nature_Purge", "Felhunter pet"),
})
Sources("curse", {
    Ability("Remove Curse", "DRUID", "Removes 1 curse or bane from an ally.", "Spell_Holy_RemoveCurse"),
    Ability("Remove Lesser Curse", "MAGE", "Removes 1 curse or bane from an ally.", "Spell_Nature_RemoveCurse"),
})
Sources("disease", {
    Ability("Cleanse", "PALADIN", "Removes 1 poison, 1 disease and 1 harmful Magic effect from an ally.", "Spell_Holy_Renew"),
    Ability("Abolish Disease", "PRIEST", "Attempts to remove 1 disease from an ally, then 1 every 5 seconds.", "Spell_Nature_NullifyDisease"),
    Ability("Cure Disease", "SHAMAN", "Removes 1 Disease effect from an ally.", "Spell_Nature_RemoveDisease"),
    Ability("Disease Cleansing Totem", "SHAMAN", "Attempts to remove 1 Disease from each party ally every 5 seconds within 30 yards.", "Spell_Nature_DiseaseCleansingTotem"),
})
Sources("poison", {
    Ability("Cleanse", "PALADIN", "Removes 1 poison, 1 disease and 1 harmful Magic effect from an ally.", "Spell_Holy_Renew"),
    Ability("Abolish Poison", "DRUID", "Attempts to remove 1 poison from an ally, then 1 every 2 seconds.", "Spell_Nature_NullifyPoison_02"),
    Ability("Cure Poison", "SHAMAN", "Removes 1 Poison effect from an ally.", "Spell_Nature_NullifyPoison"),
    Ability("Poison Cleansing Totem", "SHAMAN", "Attempts to remove 1 Poison from each party ally every 5 seconds within 30 yards.", "Spell_Nature_PoisonCleansingTotem"),
})

local function MemberSpec(member)
    local spec = Data.specs[member.spec]
    return spec and spec.class == member.class and spec or nil
end

function Data.ProviderState(rowID, member)
    local row = Data.rows[rowID]
    if not row or type(member) ~= "table" or not Data.classes[member.class] then return nil end
    local class = member.class
    local state = row.providers[class]
    local spec = MemberSpec(member)
    if spec and row.providers[spec.id] then state = row.providers[spec.id] end
    if not state and not spec and row.specClasses[class] then state = "possible" end
    -- Lower-level real members may not yet have the expected class toolkit.
    if state and type(member.level) == "number" and member.level < 60 then return "possible" end
    if state and row.scope == "PARTY" then
        local group = member.group
        if type(group) ~= "number" or group < 1 or group > 8 or group % 1 ~= 0 then return "possible" end
    end
    return state
end

function Data.Analyze(members, selectedGroup)
    local result = { coverage = {}, total = 0, unknownSpecs = 0 }
    for _, row in ipairs(rowList) do result.coverage[row.id] = { known = 0, possible = 0 } end
    if type(members) ~= "table" then return result end
    if type(selectedGroup) ~= "number" or selectedGroup < 1 or selectedGroup > 8 or selectedGroup % 1 ~= 0 then selectedGroup = nil end
    for index = 1, math.min(#members, 40) do
        local member = members[index]
        if type(member) == "table" then
            result.total = result.total + 1
            if not MemberSpec(member) then result.unknownSpecs = result.unknownSpecs + 1 end
            local candidates = classRows[member.class]
            if candidates then
                for _, row in ipairs(candidates) do
                    if row.scope ~= "PARTY" or not selectedGroup or member.group == selectedGroup then
                        local state = Data.ProviderState(row.id, member)
                        if state then
                            local coverage = result.coverage[row.id]
                            coverage[state] = coverage[state] + 1
                        end
                    end
                end
            end
        end
    end
    return result
end
