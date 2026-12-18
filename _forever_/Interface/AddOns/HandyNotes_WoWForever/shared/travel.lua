local myname, ns = ...

local HandyNotes = LibStub("AceAddon-3.0"):GetAddon("HandyNotes")
local HBD = LibStub("HereBeDragons-2.0")

local ALLIANCE = ns.conditions.PlayerFaction("Alliance")
local HORDE = ns.conditions.PlayerFaction("Horde")

local BOAT = {label="Boat to %s", atlas="FlightMasterFerry"}
local ZEPPELIN = {label="Zeppelin to %s", atlas="FlightMasterArgus"}
local SKYSHIP = {label="Skyship to %s", atlas="Vehicle-GrummleConvoy", scale=1.7}
local TRAM = {label="Deeprun Tram to %s", atlas="CaveUnderground-Down", scale=2}

-- Where each transport stops, from its TaxiPathNode path in the client data.
-- A dock with ships to several places has a separate stop for each ship.
local STOPS = {
	stormwindharbor = {ns.STORMWINDCITY, 21795686, "Stormwind Harbor", translate=ns.ELWYNNFOREST},
	stormwind_tram = {ns.STORMWINDCITY, 71862825, "Stormwind", translate=ns.ELWYNNFOREST},
	ironforge_tram = {ns.IRONFORGE, 83745910, "Ironforge", translate=ns.DUNMOROGH},
	auberdine_stormwind = {ns.DARKSHORE, 30534088, "Auberdine"},
	menethil_loop = {ns.WETLANDS, 4495666, "Menethil Harbor"},
	southshore = {ns.HILLSBRADFOOTHILLS, 50677043, "Southshore"},
	auberdine_loop = {ns.DARKSHORE, 32344413, "Auberdine"},
	menethil_theramore = {ns.WETLANDS, 4746376, "Menethil Harbor"},
	theramore = {ns.DUSTWALLOWMARSH, 71735666, "Theramore Isle"},
	auberdine_rutheran = {ns.DARKSHORE, 33313982, "Auberdine"},
	rutheran = {ns.TELDRASSIL, 54819722, "Rut'theran Village"},
	feathermoon = {ns.FERALAS, 31013951, "Feathermoon Stronghold"},
	forgottencoast = {ns.FERALAS, 43134276, "the Forgotten Coast"},
	orgrimmar_undercity = {ns.DUROTAR, 50981391, "Orgrimmar"},
	undercity_orgrimmar = {ns.TIRISFALGLADES, 60645892, "Undercity"},
	orgrimmar_gromgol = {ns.DUROTAR, 50471269, "Orgrimmar"},
	gromgol_orgrimmar = {ns.STRANGLETHORNVALE, 31173045, "Grom'gol Base Camp"},
	undercity_gromgol = {ns.TIRISFALGLADES, 61925892, "Undercity"},
	gromgol_undercity = {ns.STRANGLETHORNVALE, 31482910, "Grom'gol Base Camp"},
	ratchet = {ns.THEBARRENS, 63793875, "Ratchet"},
	bootybay = {ns.STRANGLETHORNVALE, 25677308, "Booty Bay"},
	steamwheedle = {ns.TANARIS, 68582299, "Steamwheedle Port"},
	powderfuse = {ns.RIVERGLADES, 80605461, "Powderfuse Port"},
	valanaar_dalaran = {ns.ZEPHRASISLE, 65848381, "Valanaar"},
	dalaran = {ns.ALTERACMOUNTAINS, 12835117, "Dalaran"},
	valanaar_mulgore = {ns.ZEPHRASISLE, 57788101, "Valanaar"},
	skywatcher = {ns.MULGORE, 34332605, "Skywatcher Plateau"},
}

local LOOP = "This ship sails one way: Menethil Harbor, then Southshore, then Auberdine, then back to Menethil Harbor."

-- {from, to, transport, requires}; a route goes both ways unless oneway is set
local ROUTES = {
	{"stormwindharbor", "auberdine_stormwind", BOAT, ALLIANCE},
	{"menethil_loop", "southshore", BOAT, ALLIANCE, oneway=true, note=LOOP},
	{"southshore", "auberdine_loop", BOAT, ALLIANCE, oneway=true, note=LOOP},
	{"auberdine_loop", "menethil_loop", BOAT, ALLIANCE, oneway=true, note=LOOP},
	{"menethil_theramore", "theramore", BOAT, ALLIANCE},
	{"auberdine_rutheran", "rutheran", BOAT, ALLIANCE},
	{"feathermoon", "forgottencoast", BOAT, ALLIANCE},
	{"orgrimmar_undercity", "undercity_orgrimmar", ZEPPELIN, HORDE},
	{"orgrimmar_gromgol", "gromgol_orgrimmar", ZEPPELIN, HORDE},
	{"undercity_gromgol", "gromgol_undercity", ZEPPELIN, HORDE},
	{"ratchet", "bootybay", BOAT},
	{"steamwheedle", "powderfuse", BOAT},
	{"valanaar_dalaran", "dalaran", SKYSHIP},
	{"valanaar_mulgore", "skywatcher", SKYSHIP},
	{"ironforge_tram", "stormwind_tram", TRAM, ALLIANCE},
}

local function translate(x, y, zone, tzone)
	local tx, ty = HBD:TranslateZoneCoordinates(x, y, zone, tzone)
	if tx then return tx, ty end
	-- Zephras Isle is not on a continent, so HBD cannot place it on Azeroth
	local minX, maxX, minY, maxY = C_Map.GetMapRectOnMap(zone, tzone)
	if minX and minX ~= 0 then
		return Lerp(minX, maxX, x), Lerp(minY, maxY, y)
	end
end

-- The coord of a stop on each map that shows it: its own zone, then every map above it
local function placements(stop)
	local zone, coord = stop[1], stop[2]
	local maps = {[zone] = coord}
	local x, y = HandyNotes:getXY(coord)
	local function place(tzone)
		local tx, ty = translate(x, y, zone, tzone)
		if tx then
			maps[tzone] = HandyNotes:getCoord(tx, ty)
		end
	end
	if stop.translate then place(stop.translate) end
	local info = C_Map.GetMapInfo(zone)
	while info and info.parentMapID and info.parentMapID ~= 0 do
		place(info.parentMapID)
		info = C_Map.GetMapInfo(info.parentMapID)
	end
	return maps
end

-- One point per map, because a route has to be in the coords of the map it is drawn on
local function registerLeg(from, to, transport, requires, note)
	local destinations = placements(to)
	for zone, coord in pairs(placements(from)) do
		local point = ns.mapLink{
			label=transport.label:format(to[3]),
			atlas=transport.atlas,
			scale=transport.scale or 1.4,
			link=to[1],
			requires=requires,
			note=note,
		}
		if destinations[zone] then
			point.routes = {{coord, destinations[zone], highlightOnly=true}}
		end
		ns.RegisterPoints(zone, {[coord] = point})
	end
end

for _, route in ipairs(ROUTES) do
	local a, b = STOPS[route[1]], STOPS[route[2]]
	registerLeg(a, b, route[3], route[4], route.note)
	if not route.oneway then
		registerLeg(b, a, route[3], route[4], route.note)
	end
end
