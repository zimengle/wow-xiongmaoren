local addon = LFGEnhanced
local Readable = addon.Filters.Readable
local Instances = {}
addon.InstanceLocations = Instances

-- Original AreaTable DB2 facts, build 1.60.1.70959 (90 supported records).
-- Source: https://wago.tools/db2/AreaTable/csv?build=1.60.1.70959
-- Raw CSV transport: ATTWoWAddon/AllTheThings at
-- 2efb3f2ce2d8762b0cc9060c2a97a9685b118100:
-- .contrib/.db/forever/.config/.wago/AreaTable.1.60.1.70959.csv
-- These are game-data names/parent chains, not another addon's implementation.
-- Only verified DungeonLocations roots and their non-unused descendants belong
-- here. Instance maps 229/230 also have current roots 17804/17803.
-- Each record is { AreaTable ID, canonical dungeon name, English area name }.
local locations = {
    { 209, "Shadowfang Keep", "Shadowfang Keep" },
    { 491, "Razorfen Kraul", "Razorfen Kraul" },
    { 717, "The Stockade", "The Stockade" },
    { 718, "Wailing Caverns", "Wailing Caverns" },
    { 719, "Blackfathom Deeps", "Blackfathom Deeps" },
    { 721, "Gnomeregan", "Gnomeregan" },
    { 722, "Razorfen Downs", "Razorfen Downs" },
    { 796, "Scarlet Monastery", "Scarlet Monastery" },
    { 1176, "Zul'Farrak", "Zul'Farrak" },
    { 1337, "Uldaman", "Uldaman" },
    { 1417, "Sunken Temple", "Sunken Temple" },
    { 1477, "Sunken Temple", "The Temple of Atal'Hakkar" },
    { 1581, "The Deadmines", "The Deadmines" },
    { 1582, "The Deadmines", "Ironclad Cove" },
    { 1583, "Blackrock Spire", "Blackrock Spire" },
    { 1584, "Blackrock Depths", "Blackrock Depths" },
    { 1977, "Zul'Gurub", "Zul'Gurub" },
    { 2017, "Stratholme", "Stratholme" },
    { 2057, "Scholomance", "Scholomance" },
    { 2100, "Maraudon", "Maraudon" },
    { 2159, "Onyxia's Lair", "Onyxia's Lair" },
    { 2437, "Ragefire Chasm", "Ragefire Chasm" },
    { 2557, "Dire Maul", "Dire Maul" },
    { 2677, "Blackwing Lair", "Blackwing Lair" },
    { 2717, "Molten Core", "Molten Core" },
    { 3377, "Zul'Gurub", "The Coil" },
    { 3378, "Zul'Gurub", "Altar of Hir'eek" },
    { 3379, "Zul'Gurub", "Shadra'zaar" },
    { 3380, "Zul'Gurub", "Hakkari Grounds" },
    { 3381, "Zul'Gurub", "Naze of Shirvallah" },
    { 3382, "Zul'Gurub", "Temple of Bethekk" },
    { 3383, "Zul'Gurub", "The Bloodfire Pit" },
    { 3384, "Zul'Gurub", "Altar of the Blood God" },
    { 3397, "Zul'Gurub", "Zanza's Rise" },
    { 3398, "Zul'Gurub", "Edge of Madness" },
    { 3419, "Zul'Gurub", "Pagle's Pointe" },
    { 3428, "Temple of Ahn'Qiraj", "Ahn'Qiraj" },
    { 3429, "Ruins of Ahn'Qiraj", "Ruins of Ahn'Qiraj" },
    { 3448, "Ruins of Ahn'Qiraj", "Scarab Terrace" },
    { 3449, "Ruins of Ahn'Qiraj", "General's Terrace" },
    { 3450, "Ruins of Ahn'Qiraj", "The Reservoir" },
    { 3451, "Ruins of Ahn'Qiraj", "The Hatchery" },
    { 3452, "Ruins of Ahn'Qiraj", "The Comb" },
    { 3453, "Ruins of Ahn'Qiraj", "Watchers' Terrace" },
    { 3456, "Naxxramas", "Naxxramas" },
    { 16544, "City of Dalaran", "City of Dalaran" },
    { 16550, "The Drowned City", "The Drowned City" },
    { 16554, "Blackmaw Hold", "Blackmaw Hold" },
    { 16558, "City of Dalaran", "Dalaran" },
    { 16559, "City of Dalaran", "Fel Grove" },
    { 16560, "City of Dalaran", "City of Dalaran" },
    { 16611, "Ruins of Lordaeron", "Ruins of Lordaeron" },
    { 16612, "Ruins of Lordaeron", "King's Alley" },
    { 16614, "Ruins of Lordaeron", "Lordaeron Graveyard" },
    { 16615, "Ruins of Lordaeron", "Lordamere Overlook" },
    { 16617, "Ruins of Lordaeron", "Market Street" },
    { 16620, "Alcaz Prison", "Alcaz Prison" },
    { 16667, "The Shaper's Terrace", "The Shaper's Terrace" },
    { 16732, "Excavation Site", "Excavation Site: Wetlands" },
    { 16842, "Krol'dok Stronghold", "Krol'dok Stronghold" },
    { 16877, "Excavation Site", "Lost Marsh" },
    { 16878, "Excavation Site", "Stalker's Thicket" },
    { 16879, "Excavation Site", "Site of the Guardian" },
    { 16880, "Excavation Site", "Lost Dig Site" },
    { 16919, "Hall of Thanes", "The Hall of Thanes" },
    { 16928, "The Shaper's Terrace", "Shaper's Plateau" },
    { 16929, "The Shaper's Terrace", "Pillar of Assimilation" },
    { 16930, "The Shaper's Terrace", "The Verdant Plains" },
    { 16931, "The Shaper's Terrace", "Lost Tar Pits" },
    { 16932, "The Shaper's Terrace", "Ruby Spring" },
    { 16933, "The Shaper's Terrace", "Walk of Communion" },
    { 16934, "The Shaper's Terrace", "The Highlands Causeway" },
    { 16935, "The Shaper's Terrace", "Watcher's Overlook" },
    { 16937, "The Shaper's Terrace", "Botanical Grounds" },
    { 17036, "The Shaper's Terrace", "Crystalline Highlands" },
    { 17037, "The Drowned City", "Sunken Hollow" },
    { 17038, "The Drowned City", "Flooded Shrine" },
    { 17039, "The Drowned City", "Deep Archives" },
    { 17040, "The Drowned City", "Altar of the Serpent" },
    { 17041, "The Drowned City", "Eternal Amphitheater" },
    { 17042, "The Drowned City", "Abyssal Dais" },
    { 17043, "The Drowned City", "The Unsinkable" },
    { 17046, "The Drowned City", "Ataal'Byzal" },
    { 17309, "Blackmaw Hold", "Defiled Peak" },
    { 17310, "Blackmaw Hold", "Festering Grotto" },
    { 17311, "Blackmaw Hold", "Blackmaw Grove" },
    { 17312, "Blackmaw Hold", "Blackmaw Stillwater" },
    { 17313, "Blackmaw Hold", "Bonesnout's Thicket" },
    { 17803, "Blackrock Depths", "Blackrock Depths" },
    { 17804, "Blackrock Spire", "Blackrock Spire" },
}

local nameIndex = {}
local englishIndexed = false
local localizedAttempted = false
local pendingLocalized = locations
local retryAt = 0
local RETRY_INTERVAL = 10

local function Normalize(value)
    value = Readable(value, "string")
    if not value then return nil end
    value = value:gsub("’", "'"):gsub("‘", "'")
        :gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "):lower():gsub("^the%s+", "")
    return value ~= "" and value or nil
end

local function AddAlias(value, dungeon)
    local key = Normalize(value)
    if not key then return false end
    local previous = nameIndex[key]
    if previous == nil then
        nameIndex[key] = dungeon
    elseif previous ~= dungeon then
        nameIndex[key] = false
    end
    return true
end

local function IndexEnglish()
    if englishIndexed then return end
    englishIndexed = true
    for _, entry in ipairs(locations) do
        AddAlias(entry[2], entry[2])
        AddAlias(entry[3], entry[2])
    end
end

local function Now()
    if type(GetTime) == "function" then
        local ok, value = pcall(GetTime)
        value = ok and Readable(value, "number")
        if value then return value end
    end
    return 0
end

local function IndexLocalized()
    local now = Now()
    if #pendingLocalized == 0 or now < retryAt then return end
    retryAt = now + RETRY_INTERVAL
    local lookup = C_Map and C_Map.GetAreaInfo
    if type(lookup) ~= "function" then lookup = GetAreaInfo end
    if type(lookup) ~= "function" then return end
    localizedAttempted = true

    local missing = {}
    for _, entry in ipairs(pendingLocalized) do
        local ok, value = pcall(lookup, entry[1])
        value = ok and Readable(value, "string")
        if not value or not AddAlias(value, entry[2]) then
            missing[#missing + 1] = entry
        end
    end
    pendingLocalized = missing
end

function Instances:Get(name)
    local key = Normalize(name)
    if not key then return nil end
    IndexEnglish()
    -- Check localized collisions before returning even a known English name.
    -- Unknown names later retry only metadata that was unavailable initially.
    if not localizedAttempted or nameIndex[key] == nil then IndexLocalized() end
    return nameIndex[key]
end

