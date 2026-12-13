local myname, ns = ...

ns.groups["spirithealers"] = "Spirit Healers"

local SH = ns.nodeMaker{
	label="{npc:6491:Spirit Healer}",
	group="spirithealers",
	atlas="poi-graveyard-neutral",
	minimap=false,
}
local SPIRITHEALER = SH{}

-- Cities
ns.RegisterPoints(ns.UNDERCITY, {
	[67601390] = {},
}, SH{translate={[ns.TIRISFALGLADES]=true}})
ns.RegisterPoints(ns.THUNDERBLUFF, {
	[56501790] = {},
}, SH{translate={[ns.MULGORE]=true}})
ns.RegisterPoints(ns.DARNASSUS, {
	[77202670] = {},
}, SH{translate={[ns.TELDRASSIL]=true}})

-- Eastern Kingdoms
ns.RegisterPoints(ns.ARATHIHIGHLANDS, {
	[48605550] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.BADLANDS, {
	[8205550] = {},
	[56902450] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.BLASTEDLANDS, {
	[51001220] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.BURNINGSTEPPES, {
	[63202350] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.DEADWINDPASS, {
	[40007530] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.DUNMOROGH, {
	[29506980] = {},
	[47005500] = {},
	[54203900] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.DUSKWOOD, {
	[20004890] = {},
	[44806720] = {},
	[47804560] = {},
	[75005900] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.EASTERNPLAGUELANDS, {
	[33507960] = {},
	[38207050] = {},
	[39009250] = {},
	[40803600] = {},
	[47204440] = {},
	[70405450] = {},
	[80006450] = {},
	-- [96509150] = {}, -- wowhead says this exists, but it looks implausible...
}, SPIRITHEALER)
ns.RegisterPoints(ns.ELWYNNFOREST, {
	[39506050] = {},
	[49504330] = {},
	[83506950] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.HILLSBRADFOOTHILLS, {
	[51605250] = {},
	[63601950] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.LOCHMODAN, {
	[32504670] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.REDRIDGEMOUNTAINS, {
	[15805650] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.SEARINGGORGE, {
	[35502260] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.SILVERPINEFOREST, {
	[44304150] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.STRANGLETHORNVALE, {
	[30007300] = {},
	[38400880] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.SWAMPOFSORROWS, {
	[27505960] = {},
	[50206220] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.THEHINTERLANDS, {
	[16804460] = {},
	[60503860] = {},
	[62002680] = {},
	[72606820] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.TIRISFALGLADES, {
	[17506750] = {},
	[31206480] = {},
	[56404940] = {},
	[79004060] = {},
	[82006950] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.WESTERNPLAGUELANDS, {
	[45508550] = {},
	[65507460] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.WESTFALL, {
	[51604960] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.WETLANDS, {
	[11504350] = {},
	[49504150] = {},
}, SPIRITHEALER)

-- Kalimdor
ns.RegisterPoints(ns.ASHENVALE, {
	[17801100] = {},
	[22202820] = {},
	[40205300] = {},
	[51506320] = {},
	[80605800] = {},
	[84205680] = {},
	[93204220] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.AZSHARA, {
	[14507850] = {},
	[54207140] = {},
	[70401560] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.DARKSHORE, {
	[41803650] = {},
	[43509230] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.DESOLACE, {
	[50206280] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.DUROTAR, {
	[44206940] = {},
	[47001750] = {},
	[53504450] = {},
	[57507320] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.DUSTWALLOWMARSH, {
	[39603080] = {},
	[63504300] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.FELWOOD, {
	[49503060] = {},
	[56208660] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.FERALAS, {
	[31504800] = {},
	[44000740] = {},
	[50401340] = {},
	[54804760] = {},
	[73004480] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.MOONGLADE, {
	[62006950] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.MOUNTHYJAL, {
	[9504700] = {},
	[81204050] = {},
	[85606880] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.MULGORE, {
	[42607820] = {},
	[45805950] = {},
	[46505550] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.SILITHUS, {
	[28008750] = {},
	[47003850] = {},
	[80601980] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.STONETALONMOUNTAINS, {
	[57506200] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.TANARIS, {
	[54002860] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.TELDRASSIL, {
	[56206320] = {},
	[58704250] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.THEBARRENS, {
	[45206100] = {},
	[50703250] = {},
	[60203980] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.THOUSANDNEEDLES, {
	[30502350] = {},
	[69105350] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.UNGOROCRATER, {
	[80004980] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.WINTERSPRING, {
	[61203480] = {},
}, SPIRITHEALER)

-- WoW Forever zones
ns.RegisterPoints(ns.RIVERGLADES, {
	[60804560] = {},
	[62008350] = {},
	[75905450] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.SHENDRALAS, {
	[34504750] = {},
}, SPIRITHEALER)
ns.RegisterPoints(ns.ZEPHRASISLE, {
	[35004760] = {},
	[40206380] = {},
	[41002240] = {},
	[46604140] = {},
	[55006820] = {},
	[55404500] = {},
	[68605020] = {},
}, SPIRITHEALER)
