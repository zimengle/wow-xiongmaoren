local addon = LFGEnhanced
local Readable = addon.Filters.Readable
local Locations = {}
addon.DungeonLocations = Locations

-- The numeric keys identify our records, not the client's current
-- activity IDs. Names can resolve a dungeon even when activity.mapID is absent.
-- Forever entrances: Blizzard's dungeon overview (24301455) and raid overview
-- (24303009), with localized AreaTable names from build 1.60.1.70959.
local definitions = {
    { 33, "Shadowfang Keep", { 209 }, { 1421 }, { "SFK" } },
    { 34, "The Stockade", { 717 }, { 1453 }, { "The Stockades", "Stockade", "Stockades", "Stormwind Stockade", "Stormwind Stockades" } },
    { 36, "The Deadmines", { 1581 }, { 1436 }, { "Deadmines" } },
    { 43, "Wailing Caverns", { 718 }, { 1413 }, { "The Wailing Caverns", "WC" } },
    { 47, "Razorfen Kraul", { 491 }, { 1413 }, { "RFK" } },
    { 48, "Blackfathom Deeps", { 719 }, { 1440 }, { "The Blackfathom Deeps", "BFD" } },
    { 70, "Uldaman", { 1337 }, { 1418 }, {} },
    { 90, "Gnomeregan", { 721 }, { 1426 }, { "Gnomer" } },
    { 109, "Sunken Temple", { 1477, 1417 }, { 1435 }, { "The Sunken Temple", "The Temple of Atal'Hakkar", "Temple of Atal'Hakkar", "ST" } },
    { 129, "Razorfen Downs", { 722 }, { 1413 }, { "RFD" } },
    { 189, "Scarlet Monastery", { 796 }, { 1420 }, { "SM", "Scarlet Graveyard", "Scarlet Library", "Scarlet Armory", "Scarlet Armoury", "Scarlet Cathedral" } },
    { 209, "Zul'Farrak", { 1176 }, { 1446 }, { "Zul Farrak", "ZF" } },
    { 229, "Blackrock Spire", { 1583 }, { 1427, 1428 }, { "Lower Blackrock Spire", "Upper Blackrock Spire", "LBRS", "UBRS", "BRS" } },
    { 230, "Blackrock Depths", { 1584 }, { 1427, 1428 }, { "BRD" } },
    { 249, "Onyxia's Lair", { 2159 }, { 1445 }, { "Onyxia" } },
    { 289, "Scholomance", { 2057 }, { 1422 }, { "Scholo" } },
    { 309, "Zul'Gurub", { 1977 }, { 1434 }, { "Zul Gurub", "ZG" } },
    { 329, "Stratholme", { 2017 }, { 1423 }, { "Stratholme Live", "Stratholme Undead", "Stratholme Main Gate", "Stratholme Service Entrance", "Strat" } },
    { 349, "Maraudon", { 2100 }, { 1443 }, { "Mara" } },
    { 389, "Ragefire Chasm", { 2437 }, { 1454 }, { "RFC" } },
    { 409, "Molten Core", { 2717 }, { 1427, 1428 }, { "MC" } },
    { 429, "Dire Maul", { 2557 }, { 1444 }, { "Dire Maul East", "Dire Maul West", "Dire Maul North" } },
    { 469, "Blackwing Lair", { 2677 }, { 1427, 1428 }, { "BWL" } },
    { 509, "Ruins of Ahn'Qiraj", { 3429 }, { 1451 }, { "The Ruins of Ahn'Qiraj", "Ahn'Qiraj Ruins", "AQ20" } },
    { 531, "Temple of Ahn'Qiraj", { 3428 }, { 1451 }, { "The Temple of Ahn'Qiraj", "Ahn'Qiraj Temple", "Ahn'Qiraj", "AQ40" } },
    { 533, "Naxxramas", { 3456 }, { 1423 }, { "Naxx" } },
    { 3065, "Hall of Thanes", { 16919 }, { 1455 }, { "The Hall of Thanes" } },
    { 2999, "Ruins of Lordaeron", { 16611 }, { 1420 }, { "The Ruins of Lordaeron" } },
    { 2998, "Excavation Site", { 16732 }, { 1437 }, { "Excavation Site: Wetlands", "Excavation Site - Wetlands" } },
    { 2959, "City of Dalaran", { 16544, 16560 }, { 1416 }, { "The City of Dalaran", "Dalaran" } },
    { 2970, "The Drowned City", { 16550 }, { 1434 }, { "Drowned City" } },
    { 3039, "Krol'dok Stronghold", { 16842 }, { 2548 }, {} },
    { 2994, "Alcaz Prison", { 16620 }, { 1445 }, {} },
    { 2974, "Blackmaw Hold", { 16554 }, { 1447 }, {} },
    { 3001, "The Shaper's Terrace", { 16667 }, { 1449 }, { "Shaper's Terrace" } },
    { 100001, "Hyjal Summit", {}, { 2482 }, { "The Hyjal Summit" } },
    { 100002, "The Barrow Deeps", {}, { 2482, 1452, 1447 }, { "Barrow Deeps" } },
}

local wings = {
    [189] = { "Graveyard", "Library", "Armory", "Armoury", "Cathedral" },
    [329] = { "Main Gate", "Service Entrance", "Live", "Undead" },
    [349] = { "Orange", "Purple", "Orange Portal", "Purple Portal", "Pristine Waters", "Earth Song Falls" },
    [429] = { "East", "West", "North" },
}
local records, nameIndex = {}, {}
local indexedAt
local RETRY_INTERVAL = 10

local function Normalize(value)
    value = Readable(value, "string")
    if not value then return nil end
    value = value:gsub("’", "'"):gsub("‘", "'")
        :gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "):lower():gsub("^the%s+", "")
    return value ~= "" and value or nil
end

local function Now()
    if type(GetTime) == "function" then
        local ok, value = pcall(GetTime)
        value = ok and Readable(value, "number")
        if value then return value end
    end
    return 0
end

for _, definition in ipairs(definitions) do
    local record = { mapID = definition[1], name = definition[2], zones = {}, aliases = {} }
    for _, id in ipairs(definition[4]) do record.zones[#record.zones + 1] = id end
    records[record.mapID] = record
end

local function Index(force)
    local now = Now()
    if indexedAt and (not force or now - indexedAt < RETRY_INTERVAL) then return end
    indexedAt, nameIndex = now, {}
    for _, definition in ipairs(definitions) do
        local record = records[definition[1]]
        local seen = {}
        record.aliases = {}
        local function AddAlias(value)
            local key = Normalize(value)
            if not key or seen[key] then return end
            seen[key] = true
            record.aliases[#record.aliases + 1] = value
            local previous = nameIndex[key]
            if previous == nil then
                nameIndex[key] = record
            elseif previous ~= record then
                nameIndex[key] = false
            end
        end
        AddAlias(record.name)
        for _, value in ipairs(definition[5]) do AddAlias(value) end
        for _, wing in ipairs(wings[record.mapID] or {}) do
            AddAlias(record.name .. " - " .. wing)
            AddAlias(record.name .. ": " .. wing)
            AddAlias(record.name .. " (" .. wing .. ")")
            AddAlias(record.name .. " " .. wing)
        end
        if C_Map and type(C_Map.GetAreaInfo) == "function" then
            for _, areaID in ipairs(definition[3]) do
                local ok, value = pcall(C_Map.GetAreaInfo, areaID)
                if ok then AddAlias(Readable(value, "string")) end
            end
        end
    end
end

function Locations:GetByName(name)
    local key = Normalize(name)
    if not key then return nil end
    Index(false)
    if not nameIndex[key] then Index(true) end
    return nameIndex[key] or nil
end

