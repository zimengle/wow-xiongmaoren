local myname, ns = ...

ns.groups["dungeons"] = "Dungeon entrances"

local ENTRANCE = ns.nodeMaker{
	group="dungeons",
	minimap=false,
	scale=1.4,
}
local DUNGEON = ENTRANCE{atlas="questlog-questtypeicon-dungeon"}
local RAID = ENTRANCE{atlas="questlog-questtypeicon-raid"}

-- Cities
ns.RegisterPoints(ns.STORMWINDCITY, {
	[52417001] = {label="{area:717:The Stockade}", note="Levels 24-32", translate={[ns.ELWYNNFOREST]=true}},
}, DUNGEON)
ns.RegisterPoints(1455, { -- Ironforge
	[27704790] = {label="{area:16919:The Hall of Thanes}", note="Levels 13-20", translate={[ns.DUNMOROGH]=true}},
}, DUNGEON)
ns.RegisterPoints(1454, { -- Orgrimmar
	[52604900] = {label="{area:2437:Ragefire Chasm}", note="Levels 13-18", translate={[ns.DUROTAR]=true}},
}, DUNGEON)
ns.RegisterPoints(1458, { -- Undercity
	[72411137] = {label="{area:16611:Ruins of Lordaeron}", note="Levels 15-22", translate={[ns.TIRISFALGLADES]=true}},
}, DUNGEON)

-- Eastern Kingdoms
ns.RegisterPoints(ns.WESTFALL, {
	[42507170] = {label="{area:1581:The Deadmines}", note="Levels 17-26"},
}, DUNGEON)
ns.RegisterPoints(ns.SILVERPINEFOREST, {
	[44806780] = {label="{area:209:Shadowfang Keep}", note="Levels 20-30"},
}, DUNGEON)
ns.RegisterPoints(ns.WETLANDS, {
	[47795616] = {label="{area:16732:Excavation Site: Wetlands}", note="Levels 26-33"},
}, DUNGEON)
ns.RegisterPoints(ns.ALTERACMOUNTAINS, {
	[8465921] = {label="{area:16544:City of Dalaran}", note="Levels 28-35"},
}, DUNGEON)
ns.RegisterPoints(ns.DUNMOROGH, {
	[24303980] = {label="{area:721:Gnomeregan}", note="Levels 29-38"},
}, DUNGEON)
ns.RegisterPoints(ns.TIRISFALGLADES, {
	[82603380] = {label="{area:796:Scarlet Monastery}", note="Graveyard: levels 30-38\nLibrary: levels 33-41\nArmory: levels 36-44\nCathedral: levels 38-46"},
}, DUNGEON)
ns.RegisterPoints(ns.STRANGLETHORNVALE, {
	[21242781] = {label="{area:16550:The Drowned City}", note="Levels 35-42"},
}, DUNGEON)
ns.RegisterPoints(ns.BADLANDS, {
	[44601210] = {label="{area:1337:Uldaman}", note="Levels 41-51"},
	[65204350] = {label="{area:1337:Uldaman}", note="Levels 41-51. Back entrance"},
}, DUNGEON)
ns.RegisterPoints(ns.SWAMPOFSORROWS, {
	[69905350] = {label="{area:1417:Sunken Temple}", note="Levels 50-60"},
}, DUNGEON)
ns.RegisterPoints(ns.WESTERNPLAGUELANDS, {
	[69707320] = {label="{area:2057:Scholomance}", note="Levels 58-60"},
}, DUNGEON)
ns.RegisterPoints(ns.EASTERNPLAGUELANDS, {
	[26521036] = {label="{area:2017:Stratholme}", note="Levels 58-60. Main gate"},
	[41451774] = {label="{area:2017:Stratholme}", note="Levels 58-60. Service entrance"},
}, DUNGEON)

-- Blackrock Mountain has entrances from two zones
local BLACKROCK = ENTRANCE{
	atlas="questlog-questtypeicon-dungeon",
	label="{area:25:Blackrock Mountain}",
	note="{area:1584:Blackrock Depths}: levels 52-60\nLower {area:1583:Blackrock Spire}: levels 55-60\nUpper {area:1583:Blackrock Spire}: levels 59-60\n{area:2717:Molten Core}: raid\n{area:2677:Blackwing Lair}: raid",
}
ns.RegisterPoints(ns.SEARINGGORGE, {
	[34808530] = {},
}, BLACKROCK)
ns.RegisterPoints(ns.BURNINGSTEPPES, {
	[29403830] = {},
}, BLACKROCK)

ns.RegisterPoints(ns.STRANGLETHORNVALE, {
	[53891760] = {label="{area:1977:Zul'Gurub}"},
}, RAID)

-- Kalimdor
ns.RegisterPoints(ns.THEBARRENS, {
	[46003650] = {label="{area:718:Wailing Caverns}", note="Levels 15-24"},
	[42909020] = {label="{area:491:Razorfen Kraul}", note="Levels 29-38"},
	[49009390] = {label="{area:722:Razorfen Downs}", note="Levels 37-46"},
}, DUNGEON)
ns.RegisterPoints(ns.ASHENVALE, {
	[14501420] = {label="{area:719:Blackfathom Deeps}", note="Levels 24-32"},
}, DUNGEON)
ns.RegisterPoints(ns.RIVERGLADES, {
	[37453730] = {label="{area:16842:Krol'dok Stronghold}", note="Levels 40-47"},
}, DUNGEON)
ns.RegisterPoints(ns.TANARIS, {
	[38702010] = {label="{area:1176:Zul'Farrak}", note="Levels 44-54"},
}, DUNGEON)
ns.RegisterPoints(ns.DESOLACE, {
	[29106250] = {label="{area:2100:Maraudon}", note="Levels 46-55"},
}, DUNGEON)
ns.RegisterPoints(ns.DUSTWALLOWMARSH, {
	[75271409] = {label="{area:16620:Alcaz Prison}", note="Levels 48-55"},
}, DUNGEON)
ns.RegisterPoints(ns.FERALAS, {
	[59204510] = {label="{area:2557:Dire Maul}", note="East: levels 54-60\nWest: levels 56-60\nNorth: levels 56-60"},
}, DUNGEON)
ns.RegisterPoints(ns.AZSHARA, {
	[38583322] = {label="{area:16554:Blackmaw Hold}", note="Levels 55-60"},
}, DUNGEON)
ns.RegisterPoints(ns.UNGOROCRATER, {
	[48000603] = {label="{area:16667:The Shaper's Terrace}", note="Levels 58-60"},
}, DUNGEON)

ns.RegisterPoints(ns.DUSTWALLOWMARSH, {
	[52607680] = {label="{area:2159:Onyxia's Lair}"},
}, RAID)
ns.RegisterPoints(ns.SILITHUS, {
	[28609230] = {label="{area:3478:Gates of Ahn'Qiraj}", note="{area:3429:Ruins of Ahn'Qiraj}\n{area:16076:Temple of Ahn'Qiraj}"},
}, RAID)
