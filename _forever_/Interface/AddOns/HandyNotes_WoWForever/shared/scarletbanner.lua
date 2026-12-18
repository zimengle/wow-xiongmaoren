local myname, ns = ...

ns.groups["scarletbanner"] = "{item:278030:Scarlet Banner}"

-- Get the four echoes, then use them at the statues in the Scarlet Monastery Library
local ECHO = {
	label="Grave",
	group="scarletbanner",
	minimap=true,
}

ns.RegisterPoints(ns.SWAMPOFSORROWS, {
	[16805380] = {loot={215425}, inbag=215425, note="By a tree at Splinterspear Junction, near the road to Deadwind Pass"}, -- Swamp Echo
}, ECHO)
ns.RegisterPoints(ns.ARATHIHIGHLANDS, {
	[62205440] = {loot={215427}, inbag=215427, note="Behind the barn at Go'shek Farm"}, -- Arathi Echo
}, ECHO)
ns.RegisterPoints(ns.DUSTWALLOWMARSH, {
	[63704240] = {loot={215428}, inbag=215428, note="In the Theramore graveyard, across the bridge from Theramore Isle"}, -- Theramore Echo
}, ECHO)

ns.RegisterPoints(ns.TIRISFALGLADES, {
	[83803080] = {
		label="{item:278030:Scarlet Banner}",
		loot={215426, 278030}, -- Graveyard Echo, Scarlet Banner
		note="Inside {area:796:Scarlet Monastery}. Gather four Echos from {map:1435:Swamp of Sorrows}, {map:1417:Arathi Highlands}, {map:1445:Dustwallow Marsh}, and the Graveyard wing about halfway down the graveyard, inside a fenced area on the left.\n\n"..
			"With all four echoes, go to the Library wing and use each echo at its statue, in this order:\n"..
			"1. Warrior Statue: {item:215425:Swamp Echo}\n"..
			"2. Mage Statue: {item:215427:Arathi Echo}\n"..
			"3. Paladin Statue: {item:215428:Theramore Echo}\n"..
			"4. Priest Statue: {item:215426:Graveyard Echo}\n\n"..
			"Loot the glowing object that then appears in the middle of the room. If you get the order wrong, reset the dungeon and try again.",
		atlas="VignetteLootElite", scale=1.3,
	},
}, {group="scarletbanner", minimap=true})
