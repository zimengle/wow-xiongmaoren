local _, ns = ...

-- Known city UiMapIDs for clients without C_Map.IsCityMap and for Forever/Classic
-- maps where the API exists but returns false because UiMap.Flags is zero.
local CITY_MAPS = {
    [84] = true,  [1453] = true, -- Stormwind
    [85] = true,  [1454] = true, -- Orgrimmar
    [87] = true,  [1455] = true, -- Ironforge
    [88] = true,  [1456] = true, -- Thunder Bluff
    [89] = true,  [1457] = true, -- Darnassus
    [90] = true,  [1458] = true, -- Undercity
    [110] = true, [1954] = true, -- Silvermoon
    [103] = true, [1947] = true, -- Exodar
    [111] = true, [1955] = true, -- Shattrath
    [125] = true, [126] = true,  -- Northrend Dalaran and its sewers
    [391] = true, [392] = true,  -- Shrine of Two Moons
    [393] = true, [394] = true,  -- Shrine of Seven Stars
}

local CONTINENT_MAP_TYPE = 2 -- Enum.UIMapType: Cosmic 0, World 1, Continent 2

function ns.IsPlayerInCity()
    if type(_G.IsInInstance) == "function" then
        local inInstance, instanceType = _G.IsInInstance()
        if inInstance and instanceType ~= "none" then return false end
    end

    local maps = _G.C_Map
    local mapID = maps and type(maps.GetBestMapForUnit) == "function" and maps.GetBestMapForUnit("player")
    if not mapID then return nil end -- Map is unavailable during a loading transition.

    local isCityMap = type(maps.IsCityMap) == "function" and maps.IsCityMap
    local getMapInfo = type(maps.GetMapInfo) == "function" and maps.GetMapInfo
    local visited = {}
    for _ = 1, 5 do
        if not mapID or mapID == 0 or visited[mapID] then break end
        visited[mapID] = true
        local info = getMapInfo and getMapInfo(mapID)
        if info and info.mapType and info.mapType <= CONTINENT_MAP_TYPE then break end
        -- An outdoor city floor can have Dungeon map type. IsInInstance is the instance check.
        if CITY_MAPS[mapID] or (isCityMap and isCityMap(mapID)) then
            return true
        end
        mapID = info and info.parentMapID
    end
    return false
end
