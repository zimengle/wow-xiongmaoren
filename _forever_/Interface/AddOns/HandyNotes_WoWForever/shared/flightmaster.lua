local myname, ns = ...

local faction = UnitFactionGroup("player")
local FM = ns.nodeMaker{
	label=MINIMAP_TRACKING_FLIGHTMASTER, -- Flight Master
	group=TUTORIAL_TITLE35, -- Travel
	atlas="Taxi_Frame_Gray", scale=1.4,
	minimap=false,
}
local FLIGHTMASTER = FM{}
if faction == "Alliance" then
	ns.RegisterPoints(ns.STORMWINDCITY, {
		[71297222] = {note="{npc:352}"}, -- Dungar Longdrink
	}, FM{translate={[ns.ELWYNNFOREST]=true}})
	ns.RegisterPoints(ns.SEARINGGORGE, {
		[37803040] = {note="{npc:2941}"}, -- Lanie Reed
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.STRANGLETHORNVALE, {
		-- [38200400] = {note="{npc:24366}"}, -- Nizzle
		[27407780] = {note="{npc:2859}"}, -- Gyll
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.SILITHUS, {
		[50603440] = {note="{npc:15177}"}, -- Cloud Skydancer
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.ASHENVALE, {
		[34404800] = {note="{npc:4267}"}, -- Daelyshia
		[85004340] = {note="{npc:22935}"}, -- Suralais Farwind
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.HILLSBRADFOOTHILLS, {
		[49405220] = {note="{npc:2432}"}, -- Darla Harris
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.IRONFORGE, {
		[55404740] = {note="{npc:1573}"}, -- Gryth Thurden
	}, FM{translate={[ns.DUNMOROGH]=true}})
	ns.RegisterPoints(ns.WESTERNPLAGUELANDS, {
		[42808500] = {note="{npc:12596}"}, -- Bibilfaz Featherwhistle
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.WETLANDS, {
		[9405940] = {note="{npc:1571}"}, -- Shellei Brondir
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.WESTFALL, {
		[56405240] = {note="{npc:523}"}, -- Thor
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.TANARIS, {
		[51002920] = {note="{npc:7823}"}, -- Bera Stonehammer
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.DARKSHORE, {
		[36404540] = {note="{npc:3841}"}, -- Caylais Moonfeather
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.ARATHIHIGHLANDS, {
		[45604600] = {note="{npc:2835}"}, -- Cedrik Prose
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.FERALAS, {
		[30204320] = {note="{npc:8019}"}, -- Fyldren Moonfeather
		[89404580] = {note="{npc:4319}"}, -- Thyssiana
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.AZSHARA, {
		[11807740] = {note="{npc:12577}"}, -- Jarrodenus
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.DUSKWOOD, {
		[77404440] = {note="{npc:2409}"}, -- Felicia Maline
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.STONETALONMOUNTAINS, {
		[36400720] = {note="{npc:4407}"}, -- Teloren
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.LOCHMODAN, {
		[33805040] = {note="{npc:1572}"}, -- Thorgrum Borrelson
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.TELDRASSIL, {
		[58409400] = {note="{npc:3838}"}, -- Vesprystus
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.DUSTWALLOWMARSH, {
		[67405120] = {note="{npc:4321}"}, -- Baldruc
		[42807240] = {note="{npc:23612}"}, -- Dyslix Silvergrub
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.DESOLACE, {
		[64601040] = {note="{npc:6706}"}, -- Baritanas Skyriver
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.FELWOOD, {
		[51408220] = {note="{npc:22931}"}, -- Gorrim
		[62402420] = {note="{npc:12578}"}, -- Mishellena
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.BLASTEDLANDS, {
		[65402440] = {note="{npc:8609}"}, -- Alexandra Constantine
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.MOONGLADE, {
		[48006720] = {note="{npc:10897}"}, -- Sindrayl
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.UNGOROCRATER, {
		[45200580] = {note="{npc:10583}"}, -- Gryfe
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.THEHINTERLANDS, {
		[11004600] = {note="{npc:8018}"}, -- Guthrum Thunderfist
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.BURNINGSTEPPES, {
		[84406820] = {note="{npc:2299}"}, -- Borgus Stoutarm
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.THEBARRENS, {
		[63003720] = {note="{npc:16227}"}, -- Bragok
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.EASTERNPLAGUELANDS, {
		[81405920] = {note="{npc:12617}"}, -- Khaelyn Steelwing
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.WINTERSPRING, {
		[62203640] = {note="{npc:11138}"}, -- Maethrya
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.REDRIDGEMOUNTAINS, {
		[25515940] = {note="{npc:931}"}, -- Ariena Stormfeather
	}, FLIGHTMASTER)
elseif faction == "Horde" then
	ns.RegisterPoints(ns.STRANGLETHORNVALE, {
		[32402920] = {note="{npc:1387}"}, -- Thysta
		[26807700] = {note="{npc:2858}"}, -- Gringer
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.THEBARRENS, {
		[51403020] = {note="{npc:3615}"}, -- Devrak
		[44405900] = {note="{npc:10378}"}, -- Omusa Thunderhorn
		[63003720] = {note="{npc:16227}"}, -- Bragok
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.MOONGLADE, {
		[32206640] = {note="{npc:12740}"}, -- Faustron
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.FELWOOD, {
		[34405380] = {note="{npc:11900}"}, -- Brakkar
		[51408220] = {note="{npc:22931}"}, -- Gorrim
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.UNDERCITY, {
		[62804720] = {note="{npc:4551}"}, -- Michael Garrett
	}, FM{translate={[ns.TIRISFALGLADES]=true}})
	ns.RegisterPoints(ns.SILITHUS, {
		[48603640] = {note="{npc:15178}"}, -- Runk Windtamer
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.SILVERPINEFOREST, {
		[45404240] = {note="{npc:2226}"}, -- Karos Razok
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.THOUSANDNEEDLES, {
		[45004920] = {note="{npc:4317}"}, -- Nyse
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.DUSTWALLOWMARSH, {
		[35403180] = {note="{npc:11899}"}, -- Shardi
		[42807240] = {note="{npc:23612}"}, -- Dyslix Silvergrub
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.THUNDERBLUFF, {
		[46804940] = {note="{npc:2995}"}, -- Tal
	}, FM{translate={[ns.MULGORE]=true}})
	ns.RegisterPoints(ns.BURNINGSTEPPES, {
		[65402400] = {note="{npc:13177}"}, -- Vahgruk
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.AZSHARA, {
		[22004960] = {note="{npc:8610}"}, -- Kroum
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.HILLSBRADFOOTHILLS, {
		[60201840] = {note="{npc:2389}"}, -- Zarise
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.SWAMPOFSORROWS, {
		[46005440] = {note="{npc:6026}"}, -- Breyk
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.EASTERNPLAGUELANDS, {
		[80205700] = {note="{npc:12636}"}, -- Georgia
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.UNGOROCRATER, {
		[45200580] = {note="{npc:10583}"}, -- Gryfe
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.ARATHIHIGHLANDS, {
		[73003260] = {note="{npc:2851}"}, -- Urda
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.ASHENVALE, {
		[12203380] = {note="{npc:11901}"}, -- Andruk
		[73206140] = {note="{npc:12616}"}, -- Vhulgra
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.ORGRIMMAR, {
		[45206380] = {note="{npc:3310}"}, -- Doras
	}, FM{translate={[ns.DUROTAR]=true}})
	ns.RegisterPoints(ns.FERALAS, {
		[75404420] = {note="{npc:8020}"}, -- Shyn
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.DESOLACE, {
		[21407400] = {note="{npc:6726}"}, -- Thalon
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.STONETALONMOUNTAINS, {
		[45205980] = {note="{npc:4312}"}, -- Tharm
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.TANARIS, {
		[51602540] = {note="{npc:7824}"}, -- Bulkrek Ragefist
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.THEHINTERLANDS, {
		[81608180] = {note="{npc:4314}"}, -- Gorkas
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.BADLANDS, {
		[4004480] = {note="{npc:2861}"}, -- Gorrik
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.SEARINGGORGE, {
		[34803020] = {note="{npc:3305}"}, -- Grisha
	}, FLIGHTMASTER)
	ns.RegisterPoints(ns.WINTERSPRING, {
		[60403640] = {note="{npc:11139}"}, -- Yugrek
	}, FLIGHTMASTER)
end
