local addon = LFGEnhanced
local Readable = addon.Filters.Readable
local Connections = {}
addon.ZoneConnections = Connections

-- Private graph keys use the familiar Classic map numbers. Resolve reported
-- locations by area name; the client's actual UI map IDs may differ.
local AREA_IDS = {
    [1411] = 14,   -- Durotar
    [1412] = 215,  -- Mulgore
    [1413] = 17,   -- The Barrens
    [1416] = 36,   -- Alterac Mountains
    [1417] = 45,   -- Arathi Highlands
    [1418] = 3,    -- Badlands
    [1419] = 4,    -- Blasted Lands
    [1420] = 85,   -- Tirisfal Glades
    [1421] = 130,  -- Silverpine Forest
    [1422] = 28,   -- Western Plaguelands
    [1423] = 139,  -- Eastern Plaguelands
    [1424] = 267,  -- Hillsbrad Foothills
    [1425] = 47,   -- The Hinterlands
    [1426] = 1,    -- Dun Morogh
    [1427] = 51,   -- Searing Gorge
    [1428] = 46,   -- Burning Steppes
    [1429] = 12,   -- Elwynn Forest
    [1430] = 41,   -- Deadwind Pass
    [1431] = 10,   -- Duskwood
    [1432] = 38,   -- Loch Modan
    [1433] = 44,   -- Redridge Mountains
    [1434] = 33,   -- Stranglethorn Vale
    [1435] = 8,    -- Swamp of Sorrows
    [1436] = 40,   -- Westfall
    [1437] = 11,   -- Wetlands
    [1438] = 141,  -- Teldrassil
    [1439] = 148,  -- Darkshore
    [1440] = 331,  -- Ashenvale
    [1441] = 400,  -- Thousand Needles
    [1442] = 406,  -- Stonetalon Mountains
    [1443] = 405,  -- Desolace
    [1444] = 357,  -- Feralas
    [1445] = 15,   -- Dustwallow Marsh
    [1446] = 440,  -- Tanaris
    [1447] = 16,   -- Azshara
    [1448] = 361,  -- Felwood
    [1449] = 490,  -- Un'Goro Crater
    [1450] = 493,  -- Moonglade
    [1451] = 1377, -- Silithus
    [1452] = 618,  -- Winterspring
    [1453] = 1519, -- Stormwind City
    [1454] = 1637, -- Orgrimmar
    [1455] = 1537, -- Ironforge
    [1456] = 1638, -- Thunder Bluff
    [1457] = 1657, -- Darnassus
    [1458] = 1497, -- Undercity
    [2482] = 616,   -- Mount Hyjal
    [2521] = 16593, -- Zephras Isle
    [2548] = 16591, -- Riverglades
    [2652] = 16651, -- Shen'dralas
}

local ZONE_NAMES = {
    [1411] = "Durotar", [1412] = "Mulgore", [1413] = "The Barrens",
    [1416] = "Alterac Mountains", [1417] = "Arathi Highlands", [1418] = "Badlands",
    [1419] = "Blasted Lands", [1420] = "Tirisfal Glades", [1421] = "Silverpine Forest",
    [1422] = "Western Plaguelands", [1423] = "Eastern Plaguelands", [1424] = "Hillsbrad Foothills",
    [1425] = "The Hinterlands", [1426] = "Dun Morogh", [1427] = "Searing Gorge",
    [1428] = "Burning Steppes", [1429] = "Elwynn Forest", [1430] = "Deadwind Pass",
    [1431] = "Duskwood", [1432] = "Loch Modan", [1433] = "Redridge Mountains",
    [1434] = "Stranglethorn Vale", [1435] = "Swamp of Sorrows", [1436] = "Westfall",
    [1437] = "Wetlands", [1438] = "Teldrassil", [1439] = "Darkshore",
    [1440] = "Ashenvale", [1441] = "Thousand Needles", [1442] = "Stonetalon Mountains",
    [1443] = "Desolace", [1444] = "Feralas", [1445] = "Dustwallow Marsh",
    [1446] = "Tanaris", [1447] = "Azshara", [1448] = "Felwood",
    [1449] = "Un'Goro Crater", [1450] = "Moonglade", [1451] = "Silithus",
    [1452] = "Winterspring", [1453] = "Stormwind City", [1454] = "Orgrimmar",
    [1455] = "Ironforge", [1456] = "Thunder Bluff", [1457] = "Darnassus", [1458] = "Undercity",
    [2482] = "Mount Hyjal", [2521] = "Zephras Isle", [2548] = "Riverglades", [2652] = "Shen'dralas",
}

-- Original AreaTable continent IDs, build 1.60.1.70959: 0 is Eastern
-- Kingdoms, 1 is Kalimdor, and Zephras Isle has its own world map (2991).
-- Islands retain their continent even when no land-border route exists.
local CONTINENT_IDS = {
    [1411] = 1, [1412] = 1, [1413] = 1,
    [1416] = 0, [1417] = 0, [1418] = 0, [1419] = 0, [1420] = 0,
    [1421] = 0, [1422] = 0, [1423] = 0, [1424] = 0, [1425] = 0,
    [1426] = 0, [1427] = 0, [1428] = 0, [1429] = 0, [1430] = 0,
    [1431] = 0, [1432] = 0, [1433] = 0, [1434] = 0, [1435] = 0,
    [1436] = 0, [1437] = 0,
    [1438] = 1, [1439] = 1, [1440] = 1, [1441] = 1, [1442] = 1,
    [1443] = 1, [1444] = 1, [1445] = 1, [1446] = 1, [1447] = 1,
    [1448] = 1, [1449] = 1, [1450] = 1, [1451] = 1, [1452] = 1,
    [1453] = 0, [1454] = 1, [1455] = 0, [1456] = 1, [1457] = 1, [1458] = 0,
    [2482] = 1, [2521] = 2991, [2548] = 0, [2652] = 1,
}

-- A link means a direct zone-border passage. Boats, zeppelins, portals,
-- flight paths, and travel times are deliberately outside this graph.
-- Forever additions checked against Blizzard's panel recaps (24303862,
-- 24304071) and the current client map roads for Riverglades/Badlands/Redridge.
local BORDERS = {
    -- Kalimdor.
    { 1413, 1440 }, -- Barrens / Ashenvale
    { 1413, 1442 }, -- Barrens / Stonetalon
    { 1413, 1412 }, -- Barrens / Mulgore
    { 1413, 1411 }, -- Barrens / Durotar
    { 1413, 1454 }, -- Barrens / Orgrimmar (western gate)
    { 1413, 1445 }, -- Barrens / Dustwallow
    { 1413, 1441 }, -- Barrens / Thousand Needles
    { 1440, 1439 }, -- Ashenvale / Darkshore
    { 1440, 1448 }, -- Ashenvale / Felwood
    { 1440, 1447 }, -- Ashenvale / Azshara
    { 1440, 1442 }, -- Ashenvale / Stonetalon
    { 1442, 1443 }, -- Stonetalon / Desolace
    { 1443, 1444 }, -- Desolace / Feralas
    { 1444, 1441 }, -- Feralas / Thousand Needles
    { 1441, 1446 }, -- Thousand Needles / Tanaris
    { 1446, 1449 }, -- Tanaris / Un'Goro
    { 1449, 1451 }, -- Un'Goro / Silithus
    { 1448, 1452 }, -- Felwood / Winterspring (Timbermaw Hold)
    { 1448, 1450 }, -- Felwood / Moonglade (Timbermaw Hold)
    { 1450, 1452 }, -- Moonglade / Winterspring (Timbermaw Hold)
    { 1452, 2482 }, -- Winterspring / Mount Hyjal (Darkwhisper Gorge)
    { 1443, 2652 }, -- Desolace / Shen'dralas (Valley of Bones)

    -- Eastern Kingdoms.
    { 1420, 1421 }, -- Tirisfal / Silverpine
    { 1420, 1422 }, -- Tirisfal / Western Plaguelands
    { 1421, 1424 }, -- Silverpine / Hillsbrad
    { 1424, 1416 }, -- Hillsbrad / Alterac
    { 1424, 1417 }, -- Hillsbrad / Arathi
    { 1424, 1425 }, -- Hillsbrad / Hinterlands
    { 1416, 1422 }, -- Alterac / Western Plaguelands
    { 1422, 1423 }, -- Western / Eastern Plaguelands
    { 1422, 1425 }, -- Western Plaguelands / Hinterlands (Plaguemist)
    { 1417, 1437 }, -- Arathi / Wetlands
    { 1437, 1432 }, -- Wetlands / Loch Modan
    { 1426, 1432 }, -- Dun Morogh / Loch Modan
    { 1432, 1418 }, -- Loch Modan / Badlands
    { 1432, 1427 }, -- Loch Modan / Searing Gorge (gated passage)
    { 1418, 1427 }, -- Badlands / Searing Gorge
    { 1427, 1428 }, -- Searing Gorge / Burning Steppes
    { 1428, 1433 }, -- Burning Steppes / Redridge
    { 1429, 1436 }, -- Elwynn / Westfall
    { 1429, 1431 }, -- Elwynn / Duskwood
    { 1429, 1433 }, -- Elwynn / Redridge
    { 1436, 1431 }, -- Westfall / Duskwood
    { 1431, 1430 }, -- Duskwood / Deadwind
    { 1431, 1433 }, -- Duskwood / Redridge
    { 1431, 1434 }, -- Duskwood / Stranglethorn
    { 1430, 1435 }, -- Deadwind / Swamp of Sorrows
    { 1435, 1419 }, -- Swamp of Sorrows / Blasted Lands
    { 1418, 2548 }, -- Badlands / Riverglades (northern road)
    { 1433, 2548 }, -- Redridge / Riverglades (southern road)

}

-- City/exterior connections used by the distance graph.
local CITY_BORDERS = {
    { 1457, 1438 }, -- Darnassus / Teldrassil
    { 1454, 1411 }, -- Orgrimmar / Durotar
    { 1456, 1412 }, -- Thunder Bluff / Mulgore
    { 1453, 1429 }, -- Stormwind / Elwynn
    { 1455, 1426 }, -- Ironforge / Dun Morogh
    { 1458, 1420 }, -- Undercity / Tirisfal
}

local graph, distances = {}, {}
for mapID in pairs(AREA_IDS) do
    graph[mapID] = {}
end
for _, border in ipairs(BORDERS) do
    local from, to = border[1], border[2]
    graph[from][#graph[from] + 1] = to
    graph[to][#graph[to] + 1] = from
end
for _, border in ipairs(CITY_BORDERS) do
    local from, to = border[1], border[2]
    graph[from][#graph[from] + 1] = to
    graph[to][#graph[to] + 1] = from
end

local function KnownMapID(value)
    value = Readable(value, "number")
    if not value or value <= 0 or value % 1 ~= 0 then return nil end
    return value and AREA_IDS[value] and value or nil
end

function Connections:GetAreaID(uiMapID)
    uiMapID = KnownMapID(uiMapID)
    return uiMapID and AREA_IDS[uiMapID] or nil
end

function Connections:GetZoneName(zoneID)
    zoneID = KnownMapID(zoneID)
    return zoneID and ZONE_NAMES[zoneID] or nil
end

function Connections:GetContinentID(zoneID)
    zoneID = KnownMapID(zoneID)
    return zoneID and CONTINENT_IDS[zoneID] or nil
end

function Connections:GetZoneIDs()
    local ids = {}
    for id in pairs(AREA_IDS) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

function Connections:Distance(fromUIMapID, toUIMapID)
    local from, to = KnownMapID(fromUIMapID), KnownMapID(toUIMapID)
    if not from or not to then
        return nil, "unknown"
    end
    if from == to then
        return 0
    end
    local cached = distances[from]
    cached = cached and cached[to]
    if cached ~= nil then
        if cached == false then return nil, "transport" end
        return cached
    end

    -- Traverse vetted intermediate IDs even when the client has not supplied
    -- their metadata yet. Missing metadata must not lengthen a known route.
    local queue, visited = { from }, { [from] = 0 }
    local index = 1
    while index <= #queue and visited[to] == nil do
        local current = queue[index]
        index = index + 1
        for _, neighbor in ipairs(graph[current]) do
            if visited[neighbor] == nil then
                visited[neighbor] = visited[current] + 1
                queue[#queue + 1] = neighbor
            end
        end
    end
    local distance = visited[to]
    distances[from], distances[to] = distances[from] or {}, distances[to] or {}
    distances[from][to], distances[to][from] = distance or false, distance or false
    if distance == nil then
        return nil, "transport"
    end
    return distance
end

