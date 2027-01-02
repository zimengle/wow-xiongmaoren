local _, ns = ...
if not ns.Build.HasModule("TerrainIndicator") then return end

local Adapter = {}
ns.TerrainIndicatorAdapter = Adapter
local data = ns.TerrainAreas
local parents, children, groups, names
local function public(value, kind)
    if issecretvalue and issecretvalue(value) then return end
    if type(value) == kind then return value end
end
local function read(fn, kind, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok then return public(value, kind) end
end
function Adapter:InCombat()
    -- If either source positively detects combat, do not access zone APIs.
    local lockdown = read(InCombatLockdown, "boolean")
    if lockdown ~= false then return true end
    if type(UnitAffectingCombat) == "function" then
        return read(UnitAffectingCombat, "boolean", "player") ~= false
    end
    return false
end
local function initialize()
    if groups then return end
    parents, children, groups, names = {}, {}, {}, {}
    for _, row in ipairs(data.facts) do
        local p, id = row[1], row[2]
        if p == 0 then parents[#parents + 1] = id
        else
            children[p] = children[p] or {}
            children[p][#children[p] + 1] = id
        end
        local flags = {}
        for i = 3, #row do flags[row[i]] = true end
        groups[id] = flags
    end
end
local function name(id)
    if names[id] then return names[id] end
    local value = read(C_Map and C_Map.GetAreaInfo, "string", id)
    if value and value ~= "" then names[id] = value; return value end
end
function Adapter:AtMaxLevel(newLevel)
    local level = public(newLevel, "number") or read(UnitLevel, "number", "player")
    if not level then return false end
    local cap = read(GameRulesUtil and GameRulesUtil.GetEffectiveMaxLevelForPlayer, "number")
    if not cap or cap <= 0 then cap = read(GetMaxPlayerLevel, "number") end
    if not cap or cap <= 0 then cap = read(GetMaxLevelForPlayerExpansion, "number") end
    if not cap or cap <= 0 then cap = ns.ExperienceBarAdapter:GetMaxLevel() end
    return cap and level >= cap or false
end
function Adapter:ReadInstance()
    if self:InCombat() or type(GetInstanceInfo) ~= "function" then return end
    local ok, _, kind, _, _, _, _, _, id = pcall(GetInstanceInfo)
    if not ok then return end
    kind = public(kind, "string")
    -- Same instance keys as FastFocus. The single PvP filter also covers arenas.
    return kind == "arena" and "pvp" or kind, public(id, "number")
end
function Adapter:ReadTerrain(map)
    if self:InCombat() or not (C_Map and C_Map.GetAreaInfo) then return end
    if not map then return end
    initialize()
    local real, zone = read(GetRealZoneText, "string"), read(GetZoneText, "string")
    local base = real and real ~= "" and real or zone
    local parent = data.raid[map]
    if not parent then
        if not base or base == "" then return end
        local hits, unknown = {}, false
        for _, id in ipairs(parents) do
            local variant = data.variants[id]
            if not variant or variant == map then
                local n = name(id)
                if not n then unknown = true
                elseif n == base then
                    if variant then hits = { id }; break end
                    hits[#hits + 1] = id
                end
            end
        end
        if #hits > 1 then return end
        if #hits == 0 then
            -- A valid but unclassified zone has no indicator. If names were
            -- unavailable, keep the prior reference rather than inventing data.
            if unknown then return end
            return {}
        end
        parent = hits[1]
    end
    local child
    if children[parent] then
        local sub, mini = read(GetSubZoneText, "string"), read(GetMinimapZoneText, "string")
        if sub == nil and mini == nil then return end
        local rootName = name(parent)
        if not rootName then return end
        local hits = {}
        for _, id in ipairs(children[parent]) do
            local n = name(id)
            if n and (n == sub or (n == mini and (mini ~= rootName or mini == sub))
                or (n == zone and zone ~= rootName) or (n == real and real ~= rootName)) then
                hits[#hits + 1] = id
                if n == rootName then hits[#hits + 1] = parent end
            end
        end
        -- As in Probe, an ambiguous child cannot establish additional groups.
        if #hits == 1 then child = groups[hits[1]] end
    end
    local result = {}
    for id = 10, 21 do
        if data.labels[id] and (groups[parent][id] or (child and child[id])) then
            result[#result + 1] = id
        end
    end
    return result
end
function Adapter:DefaultAnchor()
    return _G.Minimap or _G.MinimapCluster
end
