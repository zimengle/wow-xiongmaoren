local _, ns = ...
if not ns.Build.Is("classic-infinite") then return end

-- Forever's left-to-right talent trees. Pure DPS classes use their class preset.
local treePresets = {
    WARRIOR = { "melee", "melee", "tankWarrior" },
    PALADIN = { "healer", "tankPaladin", "hybrid" },
    PRIEST = { "healer", "healer", "caster" },
    SHAMAN = { "caster", "hybrid", "healer" },
    DRUID = { "caster", "feral", "healer" },
}

local function secret(value)
    if not issecretvalue then return false end
    local ok, restricted = pcall(issecretvalue, value)
    return not ok or restricted == true
end

local function Number(value)
    if not secret(value) and type(value) == "number" then return value end
end

local function ActiveGroup(spec)
    local getGroup = spec and spec.GetActiveSpecGroup
    local group = getGroup and Number(getGroup())
    if group == nil and GetActiveTalentGroup then group = Number(GetActiveTalentGroup()) end
    if group == 0 then return 1 end
    if group == 1 or group == 2 then return group end
    return nil, getGroup ~= nil or GetActiveTalentGroup ~= nil
end

local function SpecPoints(getInfo, index, group)
    local first, _, third, _, _, _, spent = getInfo(index, false, false, nil, nil, group)
    if secret(first) then return end
    if type(first) == "table" then return Number(first.pointsSpent) end
    if type(first) == "string" then return Number(third) end
    if type(first) == "number" then return Number(spent) end
end

local groupRoles = {
    caster = "DAMAGER", healer = "HEALER", melee = "DAMAGER", hybrid = "DAMAGER",
    tankWarrior = "TANK", tankPaladin = "TANK", feral = "feral",
}
local roleTrees = {}
for class, presets in pairs(treePresets) do
    roleTrees[class] = { groupRoles[presets[1]], groupRoles[presets[2]], groupRoles[presets[3]] }
end

local function HighestPreset(map, first, second, third)
    if first == nil or second == nil or third == nil then return end
    local highest = math.max(first, second, third)
    if highest <= 0 then return end
    local winner = first == highest and map[1] or second == highest and map[2] or map[3]
    if (second == highest and map[2] ~= winner) or (third == highest and map[3] ~= winner) then
        return false, first, second, third -- Keep the current preset/role on a cross-role tie.
    end
    return winner, first, second, third
end

local function Table(value)
    if not secret(value) and type(value) == "table" then return value end
end

local function CamelotConfig(spec, group)
    local traits = C_Traits
    if not (traits and traits.GetConfigInfo) then return end
    local config
    if group and spec and spec.GetCombatConfigIDForSpecGroup then
        config = Number(spec.GetCombatConfigIDForSpecGroup(group))
    elseif C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        config = Number(C_ClassTalents.GetActiveConfigID())
    end
    if not config or config <= 0 then return end
    if traits.ConfigHasStagedChanges then
        local staged = traits.ConfigHasStagedChanges(config)
        if secret(staged) or staged ~= false then return nil, nil, true end
    end
    local info = Table(traits.GetConfigInfo(config))
    local trees = info and Table(info.treeIDs)
    return config, trees and Number(trees[1])
end

local function OrderLess(a, b) return a.order < b.order end
local function CamelotGroups(tree)
    local getDisplay = C_Traits.GetGroupDisplayInfoByTreeID
    local display = getDisplay and Table(getDisplay(tree))
    if not display or #display ~= 3 then return end
    local ordered = {}
    for index, entry in ipairs(display) do
        if not Table(entry) then return end
        local id, order = Number(entry.groupID), Number(entry.orderIndex)
        if not id or not order then return end
        ordered[index] = { id = id, order = order }
    end
    table.sort(ordered, OrderLess)
    local a, b, c = ordered[1], ordered[2], ordered[3]
    if a.order == b.order or b.order == c.order or a.id == b.id or a.id == c.id or b.id == c.id then return end
    return { a.id, b.id, c.id }
end

local function CurrencyPreset(map, config, groups)
    local getCurrency = C_Traits.GetGroupCurrencyInfo
    if not getCurrency then return end
    -- The client can omit trees with zero spent currency.
    local points = { [groups[1]] = 0, [groups[2]] = 0, [groups[3]] = 0 }
    local currencies = Table(getCurrency(config, groups))
    if not currencies then return end
    for _, entry in ipairs(currencies) do
        if not Table(entry) then return end
        local id = Number(entry.traitNodeGroupID)
        if not id then return end
        if points[id] ~= nil then
            local currenciesForGroup = Table(entry.currencyInfos)
            local primary = currenciesForGroup and Table(currenciesForGroup[1])
            local spent = primary and Number(primary.spent)
            if spent == nil then return end
            points[id] = spent
        end
    end
    return HighestPreset(map, points[groups[1]], points[groups[2]], points[groups[3]])
end

local bearSpells = { [407995] = true, [1238069] = true, [1238070] = true }
local catSpell = 1322605
local illuminationSpell = 20210 -- Forever PALADIN tree 1100, node 105329, definition 134824.
local markerTrees = { PALADIN = 1, DRUID = 2 }

local function ObserveCapstone(state, spell, learned)
    if not spell then return false end
    if bearSpells[spell] then
        state.hasBear = true
        if learned then state.bear = true end
    elseif spell == catSpell then
        state.hasCat = true
        if learned then state.cat = true end
    elseif spell == illuminationSpell and learned then
        state.illumination = true
    end
    return true
end

local function ObserveTraitEntries(state, config, entries, learned)
    for _, entry in ipairs(entries) do
        local id = Number(entry)
        local info = id and Table(C_Traits.GetEntryInfo(config, id))
        local definitionID = info and Number(info.definitionID)
        local definition = definitionID and Table(C_Traits.GetDefinitionInfo(definitionID))
        if not ObserveCapstone(state, definition and Number(definition.spellID), learned) then return false end
    end
    return true
end

local function ObserveTrait(state, config, node, rank, strict)
    local available = Table(node.entryIDs)
    if strict and (not available or #available == 0
        or not ObserveTraitEntries(state, config, available, false)) then return false end
    if rank == 0 then return true end
    local committed = node.entryIDsWithCommittedRanks
    if secret(committed) then return false end
    local entries = Table(committed)
    -- With multiple choices only the committed entry list identifies the learned spell.
    if not entries and available and #available == 1 then entries = available end
    return entries and #entries > 0 and ObserveTraitEntries(state, config, entries, true)
end

local function ScanTraits(map, config, tree, groups, markerTree, strict)
    local traits = C_Traits
    if not (traits.GetTreeNodes and traits.GetNodeInfo) then return end
    local nodes = Table(traits.GetTreeNodes(tree))
    if not nodes or #nodes == 0 then return end
    local points = groups and { [groups[1]] = 0, [groups[2]] = 0, [groups[3]] = 0 }
    local state
    if markerTree and traits.GetEntryInfo and traits.GetDefinitionInfo then state = {} end
    for _, id in ipairs(nodes) do
        id = Number(id)
        local node = id and Table(traits.GetNodeInfo(config, id))
        local rank = node and Number(node.ranksPurchased)
        if rank == nil then return end
        if rank > 0 or (state and strict) then
            local markerNode = not groups
            if points then
                local memberships = node.groupIDs
                local ids = Table(memberships)
                if not ids then
                    if rank > 0 then return end
                    -- Unpurchased placeholders can omit groupIDs entirely.
                    if secret(memberships) or memberships ~= nil then state = nil end
                else
                    for _, group in ipairs(ids) do
                        group = Number(group)
                        if not group then return end
                        if points[group] ~= nil then
                            points[group] = points[group] + rank
                            markerNode = markerTree and group == groups[markerTree]
                            break
                        end
                    end
                end
            end
            if state and markerNode and not ObserveTrait(state, config, node, rank, strict) then state = nil end
        end
    end
    if not (map and points) then return nil, state end
    local preset, left, middle, right = HighestPreset(map, points[groups[1]], points[groups[2]], points[groups[3]])
    return preset, state, left, middle, right
end

local function SpentFromRanks(getTalent, index, group, state, strict)
    local query = { specializationIndex = index, groupIndex = group, isInspect = false, isPet = false }
    local points, found = 0, false
    -- Forever's seven tiers and three columns. Only count committed ranks.
    for tier = 1, 7 do
        query.tier = tier
        for column = 1, 3 do
            query.column = column
            local talent = getTalent(query)
            if secret(talent) then return end
            if talent then
                local rank = Table(talent) and Number(talent.rank)
                if rank == nil then return end
                points, found = points + rank, true
                if state and (rank > 0 or strict) then
                    local spell = talent.spellID
                    if secret(spell) or (strict and not Number(spell)) then
                        state = nil
                    else
                        ObserveCapstone(state, Number(spell), rank > 0)
                    end
                end
            end
        end
    end
    if found then return points, state end
end

local function LegacyPreset(map, spec, group, markerTree, strict)
    if spec and spec.GetSpecializationInfo then
        local getInfo = spec.GetSpecializationInfo
        local preset, left, middle, right = HighestPreset(map,
            SpecPoints(getInfo, 1, group), SpecPoints(getInfo, 2, group), SpecPoints(getInfo, 3, group))
        if preset ~= nil then return preset, nil, left, middle, right end
    end
    if GetTalentTabInfo then
        local function TabPoints(index)
            return Number(select(3, GetTalentTabInfo(index, false, false, group)))
        end
        local preset, left, middle, right = HighestPreset(map, TabPoints(1), TabPoints(2), TabPoints(3))
        if preset ~= nil then return preset, nil, left, middle, right end
    end
    if spec and spec.GetTalentInfo then
        local getTalent = spec.GetTalentInfo
        local left, holy = SpentFromRanks(getTalent, 1, group, markerTree == 1 and {} or nil, strict)
        local middle, feral = SpentFromRanks(getTalent, 2, group, markerTree == 2 and {} or nil, strict)
        local right = SpentFromRanks(getTalent, 3, group)
        local preset = HighestPreset(map, left, middle, right)
        return preset, holy or feral, left, middle, right
    end
end

local function Resolve(class, map, strict)
    local spec = C_SpecializationInfo
    if spec and spec.IsInitialized then
        local ready = spec.IsInitialized()
        if secret(ready) or not ready then return end
    end
    local isPaladin = class == "PALADIN"
    local group, unreadGroup = ActiveGroup(spec)
    if unreadGroup and (strict or isPaladin) then return end
    local config, tree, staged = CamelotConfig(spec, group)
    if staged and (strict or isPaladin) then return end
    local markerTree = markerTrees[class]
    local preset, state, left, middle, right, groups, scanned
    if tree then
        groups = CamelotGroups(tree)
        if groups then
            preset, left, middle, right = CurrencyPreset(map, config, groups)
            if preset == nil then
                preset, state, left, middle, right = ScanTraits(map, config, tree, groups, markerTree, strict)
                scanned = true
            end
        end
    end
    if preset == nil then
        local legacyState
        preset, legacyState, left, middle, right = LegacyPreset(map, spec, group, markerTree, strict)
        state = state or legacyState
    end
    if preset == "feral" or isPaladin then
        local ignored
        if not state and tree and not scanned then
            ignored, state = ScanTraits(nil, config, tree, (isPaladin or strict) and groups or nil, markerTree, strict)
        end
        if not state and spec and spec.GetTalentInfo then
            ignored, state = SpentFromRanks(spec.GetTalentInfo, markerTree, group, {}, strict)
        end
    end
    if isPaladin then
        if state and state.illumination then
            preset = map[1]
        elseif left ~= nil and left > 0 and not state
            and ((tree and C_Traits.GetTreeNodes) or (spec and spec.GetTalentInfo)) then
            return -- A missing marker read is not an unlearned Illumination.
        end
    end
    return preset, state, group, left, middle, right
end

local TalentRole = {
    recheckDelay = 0.35,
    talentEvents = {
        PLAYER_TALENT_UPDATE = true, CHARACTER_POINTS_CHANGED = true, ACTIVE_TALENT_GROUP_CHANGED = true,
        PLAYER_SPECIALIZATION_CHANGED = true, ACTIVE_PLAYER_SPECIALIZATION_CHANGED = true,
        TRAIT_CONFIG_UPDATED = true, ACTIVE_COMBAT_CONFIG_CHANGED = true,
    },
    IsSecret = secret,
}

local cachedSpellNodes = {}

local function EntrySpellID(config, entryID)
    local id = Number(entryID)
    local info = id and Table(C_Traits.GetEntryInfo(config, id))
    local definitionID = info and Number(info.definitionID)
    local definition = definitionID and Table(C_Traits.GetDefinitionInfo(definitionID))
    return definition and Number(definition.spellID)
end

local function NodeSpellRank(config, node, spellID)
    local rank = Number(node.ranksPurchased)
    local available = Table(node.entryIDs)
    if rank == nil or not available or #available == 0 then return nil, false end
    local matchedEntry, unreadable
    for _, entry in ipairs(available) do
        local entrySpell = EntrySpellID(config, entry)
        if entrySpell == spellID then
            matchedEntry = Number(entry)
            break
        elseif entrySpell == nil then
            unreadable = true
        end
    end
    if not matchedEntry then return nil, not unreadable end
    if rank == 0 or #available == 1 then return rank, true end
    local committed = node.entryIDsWithCommittedRanks
    if secret(committed) then return nil, false end
    local entries = Table(committed)
    if not entries then return nil, false end
    for _, entry in ipairs(entries) do
        local id = Number(entry)
        if id == nil then return nil, false end
        if id == matchedEntry then return rank, true end
    end
    return 0, true
end

local function TraitSpellRank(config, tree, spellID, hintNodeID)
    local traits = C_Traits
    if not (traits.GetNodeInfo and traits.GetEntryInfo and traits.GetDefinitionInfo) then return end
    local cached = cachedSpellNodes[spellID]
    local triedNodeID = cached and cached.tree == tree and cached.nodeID or hintNodeID
    if triedNodeID then
        local node = traits.GetNodeInfo(config, triedNodeID)
        if secret(node) then return nil, true end
        if Table(node) then
            local rank, certain = NodeSpellRank(config, node, spellID)
            if rank ~= nil then
                if not cached or cached.tree ~= tree or cached.nodeID ~= triedNodeID then
                    cachedSpellNodes[spellID] = { tree = tree, nodeID = triedNodeID }
                end
                return rank, true
            end
            if not certain then return nil, true end
        end
    end
    if not traits.GetTreeNodes then return nil, true end
    local nodes = Table(traits.GetTreeNodes(tree))
    if not nodes or #nodes == 0 then return nil, true end
    local hadUnreadable
    for _, id in ipairs(nodes) do
        id = Number(id)
        if not id then return nil, true end
        if id ~= triedNodeID then
            local node = traits.GetNodeInfo(config, id)
            if secret(node) then return nil, true end
            if not Table(node) then return nil, true end
            local rank, certain = NodeSpellRank(config, node, spellID)
            if rank ~= nil then
                cachedSpellNodes[spellID] = { tree = tree, nodeID = id }
                return rank, true
            end
            if not certain then hadUnreadable = true end
        end
    end
    return not hadUnreadable and 0 or nil, true
end

local function LegacySpellRank(getTalent, group, spellID, fallbackTree)
    local trees = {}
    if fallbackTree then trees[#trees + 1] = fallbackTree end
    for index = 1, 3 do
        if index ~= fallbackTree then trees[#trees + 1] = index end
    end
    local query = { groupIndex = group, isInspect = false, isPet = false }
    local foundAny, hadUnreadable
    for _, index in ipairs(trees) do
        query.specializationIndex = index
        for tier = 1, 7 do
            query.tier = tier
            for column = 1, 3 do
                query.column = column
                local talent = getTalent(query)
                if secret(talent) then
                    hadUnreadable = true
                elseif Table(talent) then
                    foundAny = true
                    local id = Number(talent.spellID)
                    if id == spellID then return Number(talent.rank) end
                    if id == nil then hadUnreadable = true end
                end
            end
        end
    end
    if foundAny and not hadUnreadable then return 0 end
end

function TalentRole.CommittedSpellRank(spellID, hintNodeID, fallbackTree)
    local spec = C_SpecializationInfo
    if spec and spec.IsInitialized then
        local ready = spec.IsInitialized()
        if secret(ready) or not ready then return nil end
    end
    local group, unreadGroup = ActiveGroup(spec)
    if unreadGroup then return nil end
    local config, tree, staged = CamelotConfig(spec, group)
    if staged then return nil end
    if tree then
        local rank, handled = TraitSpellRank(config, tree, spellID, hintNodeID)
        if handled then return rank end
    end
    if spec and spec.GetTalentInfo then
        return LegacySpellRank(spec.GetTalentInfo, group, spellID, fallbackTree)
    end
end

-- Read the committed point distribution without inferring or writing a role.
function TalentRole.ReadActivePointDistribution()
    local spec = C_SpecializationInfo
    if spec and spec.IsInitialized then
        local ready = spec.IsInitialized()
        if secret(ready) or not ready then return end
    end
    local group, unread = ActiveGroup(spec)
    if not group or unread then return end
    local config, tree, staged = CamelotConfig(spec, group)
    if staged then return end
    local map = {1, 2, 3}
    local preset, left, middle, right
    local groups = tree and CamelotGroups(tree)
    if groups then
        preset, left, middle, right = CurrencyPreset(map, config, groups)
    end
    if preset == nil then
        local _, state
        preset, state, left, middle, right = LegacyPreset(map, spec, group, nil, true)
    end
    if left == nil or middle == nil or right == nil then return end
    local best = math.max(left, middle, right)
    if best <= 0 then return end
    local lead = left == best and 1 or middle == best and 2 or 3
    local tied = (left == best and 1 or 0) + (middle == best and 1 or 0) + (right == best and 1 or 0) > 1
    return { group=group, left=left, middle=middle, right=right, lead=lead, tied=tied }
end

function TalentRole.HasTalentTrees(class) return treePresets[class] ~= nil end

local lastFeralPreset
function TalentRole.PlayerStatsPreset(class)
    local map = treePresets[class]
    if not map then return end
    local preset, feral = Resolve(class, map, false)
    if preset ~= "feral" then return preset or nil end
    local bear, cat = feral and feral.bear == true, feral and feral.cat == true
    if bear ~= cat then
        lastFeralPreset = bear and "tankDruid" or "melee"
    else
        local form = GetShapeshiftFormID and Number(GetShapeshiftFormID())
        if form == 5 or form == 8 then lastFeralPreset = "tankDruid"
        elseif form == 1 then lastFeralPreset = "melee" end
    end
    return lastFeralPreset or "melee"
end

local pureDPS = { MAGE = true, WARLOCK = true, HUNTER = true, ROGUE = true }
local damageTrees = { "DAMAGER", "DAMAGER", "DAMAGER" }

local function Fingerprint(class, group, left, middle, right)
    return table.concat({ class, group or "?", left, middle, right }, ":")
end

function TalentRole.GroupRole(class)
    if pureDPS[class] then
        local _, _, group, left, middle, right = Resolve(class, damageTrees, true)
        if left and middle and right then return "DAMAGER", Fingerprint(class, group, left, middle, right) end
        group = ActiveGroup(C_SpecializationInfo)
        return "DAMAGER", group and Fingerprint(class, group) or nil
    end
    local map = roleTrees[class]
    if not map then return end
    local role, state, group, left, middle, right = Resolve(class, map, true)
    if role == nil or left == nil or middle == nil or right == nil then return nil end
    local fingerprint = Fingerprint(class, group, left, middle, right)
    if class == "PALADIN" then
        fingerprint = fingerprint .. (state and state.illumination and ":I1" or ":I0")
    elseif role == "feral" then
        if not (state and state.hasBear and state.hasCat) then return end
        local bear, cat = state.bear == true, state.cat == true
        fingerprint = fingerprint .. (bear and ":B1" or ":B0") .. (cat and ":C1" or ":C0")
        if bear then
            role = "TANK"
        elseif cat or middle >= 31 then
            role = "DAMAGER"
        else
            return nil, fingerprint
        end
    end
    return role or nil, fingerprint
end

-- Pure DPS can still sync on an active-group change when points are unreadable.
-- A group-only observation must never erase the last known point distribution.
function TalentRole.CompareFingerprints(previous, current)
    if not previous then return false, current end
    if current == previous then return false, current end
    local oldGroup, oldPoints = previous:match("^([^:]+:[^:]+)(.*)$")
    local newGroup, newPoints = current:match("^([^:]+:[^:]+)(.*)$")
    if newGroup ~= oldGroup then return true, current end
    if newPoints == "" then return false, previous end
    return oldPoints ~= "" and oldPoints ~= newPoints, current
end

ns.InfiniteTalentRole = TalentRole
