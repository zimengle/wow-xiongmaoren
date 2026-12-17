-- Fogger: fog clearing plus a few graphics switches for WoW Forever, in one small panel.
-- Fog clearing: every change of volumeFogLevel throws away the fog the game has built up, so changing
-- it every few frames keeps fog from forming.
local ADDON = ...
local FOG_LEVEL, SHADOW, SHADOW_MODE = "volumeFogLevel", "graphicsShadowQuality", "shadowMode"
local DETAIL, CLUTTER, DEPTH, GLOW = "graphicsEnvironmentDetail", "graphicsGroundClutter", "graphicsDepthEffects", "ffxGlow"
local LIQUID, PBR_LIQUID, SPECULAR = "graphicsLiquidDetail", "graphicsPBRLiquidDetail", "specular"
local BLOOM, REFRACTION, SSAO = "bloomUserMult", "refraction", "graphicsSSAO"
local VIEW = "graphicsViewDistance"
local CROWD = "entityLodDist" -- from how far players and creatures are drawn as simple models
local HORIZON = "horizonStart" -- where the far, low-detail land starts; a low view distance pulls it in and leaves a white haze
local WEATHER = { "weatherDensity", "RAIDweatherDensity" }
local ICON = "Interface\\AddOns\\Fogger\\icon.tga"
local CROP = { 0.07, 0.93, 0.07, 0.93 } -- just the round picture, without the dark square around it, for the round minimap button
-- Fog clearing steps: 0 off, 1 High, 2 Medium, 4 Low. The pulse wipes the fog every 1, 2 or 4 frames.
-- Wider gaps cost less FPS but let the fog build up between wipes, which shows as flicker.
local MODE_NAME = { [0] = "关", [4] = "低", [2] = "中", [1] = "高" }
-- horizon comes right after view: changing the view distance resets the horizon, so it has to be written later
local KEYS = { "fog", "shadow", "view", "horizon", "crowd", "detail", "clutter", "water", "fx", "spell", "light", "weather" }
-- Visual clarity: effects that fill the screen without helping you see
local SPELL, SPELL_CLUTTER, SPELL_FILTER = "graphicsSpellDensity", "spellClutter", "spellVisualDensityFilterSetting"
local PARTICLES = { "particulatesEnabled", "RAIDParticulatesEnabled" } -- dust, sparks and motes floating in the air
local FOOTPRINTS = "showfootprintparticles"
local SHAKE = { "ShakeStrengthCamera", "ShakeStrengthUI" }
local CLOUDS = "SkyCloudLOD"
local SUNSHAFTS, BLOOM_ON = "sunShafts", "bloomEnable"
-- smoke from fires and chimneys, sparks and other world particles
local PDENS = { "particleDensity", "particleMTDensity", "RAIDparticleMTDensity" }
local PDENS_FOR = { [0] = 0, 10, 50, 100 }
-- how far the light from fires, torches and lanterns reaches onto walls and the ground
local LIGHT_DIST = "maxLightDist"
local LIGHT_FOR = { [0] = 0, 500, 1000, 2048 }
local LIGHT_MODE = "graphicsLightMode" -- quality of the world lighting; higher is brighter and more colourful
local TINTS = { "ffxDeath", "ffxNether", "ffxVenari", "ffxLingeringVenari" } -- full-screen colour washes (grey when dead and so on)

BINDING_HEADER_FOGGER = "Fogger"
BINDING_NAME_FOGGER_TOGGLE_FOG = "清除雾效 开/关"
BINDING_NAME_FOGGER_PANEL = "打开 Fogger"

local db
local function Has(c) return C_CVar.GetCVar(c) ~= nil end
local function Num(c) return tonumber(C_CVar.GetCVar(c)) end
local function Set(c, v) if Has(c) and Num(c) ~= v then C_CVar.SetCVar(c, v) end end

-- Reading and writing the game's own settings ---------------------------------------------------------
-- Each READ takes a getter: Num reads the game as it is now, BaseNum the player's own values.
local READ = {
	shadow = function(g) if g(SHADOW_MODE) == 0 then return "off" end return g(SHADOW) end,
	view = function(g) return g(VIEW) end,
	horizon = function(g) return g(HORIZON) end,
	crowd = function(g) return g(CROWD) end,
	detail = function(g) return g(DETAIL) end,
	clutter = function(g) return g(CLUTTER) end,
	fx = function(g)
		local d, gl = g(DEPTH) or 0, g(GLOW) or 0
		if d == 0 and gl == 0 and (g(SPECULAR) or 0) == 0 then return 0 end
		return math.max(1, math.min(3, d))
	end,
	water = function(g) return g(LIQUID) end,
	weather = function(g) return g(WEATHER[1]) end,
	spell = function(g) return g(SPELL) end,
	light = function(g) return g(LIGHT_MODE) end,
}
-- The game settings behind each switch. The player's own values are kept as they are (not as
-- Low/Medium/High), so putting them back is exact.
local CVARS_OF = {
	shadow = { SHADOW, SHADOW_MODE }, view = { VIEW }, horizon = { HORIZON }, crowd = { CROWD }, detail = { DETAIL }, clutter = { CLUTTER },
	fx = { DEPTH, GLOW, SPECULAR, BLOOM, REFRACTION, SSAO, PARTICLES[1], PARTICLES[2], FOOTPRINTS, SHAKE[1], SHAKE[2],
		CLOUDS, TINTS[1], TINTS[2], TINTS[3], TINTS[4], SUNSHAFTS, BLOOM_ON, PDENS[1], PDENS[2], PDENS[3], LIGHT_DIST },
	water = { LIQUID, PBR_LIQUID }, weather = WEATHER,
	-- the game's spell density setting comes first: changing it resets the two finer ones after it
	spell = { SPELL, SPELL_CLUTTER, SPELL_FILTER },
	light = { LIGHT_MODE },
}
local PBR_FOR = { [0] = 0, [2] = 1, [3] = 2 } -- wave/reflection detail that goes with each water level
local WRITE = {
	-- "off" switches shadow rendering off and leaves the quality level alone, so the game has no reason
	-- to switch it back on. Where fog is not being cleared this makes the fog glow across the screen,
	-- which the tooltip warns about.
	-- A quality level, when shadows were off, goes through another level first so the game picks the
	-- shadow mode that belongs to it. If the game still leaves shadows off, the mode they had before
	-- is put back by hand.
	shadow = function(v)
		if v == "off" then
			if not Has(SHADOW_MODE) then return Set(SHADOW, 0) end
			local m = Num(SHADOW_MODE)
			if m and m > 0 then db.shadowOn = m end
			Set(SHADOW_MODE, 0)
			return
		end
		local wasOff = Num(SHADOW_MODE) == 0
		if wasOff then C_CVar.SetCVar(SHADOW, v == 5 and 4 or 5) end
		Set(SHADOW, v)
		if wasOff and Num(SHADOW_MODE) == 0 then
			C_CVar.SetCVar(SHADOW_MODE, db.shadowOn or tonumber(C_CVar.GetCVarDefault(SHADOW_MODE)) or 1)
		end
	end,
	view = function(v) Set(VIEW, v) end, -- 1 to 9
	horizon = function(v) Set(HORIZON, v) end, -- in yards
	crowd = function(v) Set(CROWD, v) end,
	detail = function(v) Set(DETAIL, v) end,
	clutter = function(v) Set(CLUTTER, v) end,
	-- Screen effects, 0 to 3: sun shafts and depth effects, glow, sun glare on the ground, bloom,
	-- heat haze (refraction) and ambient occlusion (the soft shadows in corners).
	fx = function(v)
		Set(DEPTH, v); Set(GLOW, v == 0 and 0 or 1); Set(SPECULAR, v == 0 and 0 or 1)
		Set(BLOOM, v == 0 and 0 or 1)
		Set(REFRACTION, ({ [0] = 0, 0, 1, 2 })[v] or 0)
		Set(SSAO, v)
		-- and the things that fill the screen without helping you see: dust and motes in the air,
		-- footprints, camera shake, cloud detail and the full-screen colour washes
		local on = v == 0 and 0 or 1
		for _, c in ipairs(PARTICLES) do Set(c, on) end
		Set(FOOTPRINTS, on)
		for _, c in ipairs(SHAKE) do Set(c, on) end
		Set(CLOUDS, v)
		for _, c in ipairs(TINTS) do Set(c, on) end
		Set(SUNSHAFTS, v); Set(BLOOM_ON, on)
		for _, c in ipairs(PDENS) do Set(c, PDENS_FOR[v] or 100) end
		Set(LIGHT_DIST, LIGHT_FOR[v] or 2048)
	end,
	water = function(v) Set(LIQUID, v); if PBR_FOR[v] then Set(PBR_LIQUID, PBR_FOR[v]) end end,
	weather = function(v) for _, c in ipairs(WEATHER) do Set(c, v) end end,
	-- 0 to 2; the game sets the spell clutter and visual filter that belong to each level itself
	spell = function(v) Set(SPELL, v) end,
	light = function(v) Set(LIGHT_MODE, v) end, -- 0 to 3
}
-- Settings --------------------------------------------------------------------------------------------
-- One set of settings for everywhere. Where Fogger picks nothing, the player's own game setting stays,
-- and that is what the panel shows.
-- db.base holds the player's own values; db.applied the switches Fogger is overriding right now.
local function Chosen(key) return db.default[key] end
local function BaseNum(c) return tonumber(db.base[c]) end
local function Value(key)
	local v = Chosen(key)
	if v == nil then v = key == "fog" and 0 or READ[key](BaseNum) end
	return v
end
-- Read the player's own values from the game, for every switch Fogger is not overriding. They may
-- have been changed in the game's options since the last look.
local function RememberOwn()
	for key, cvars in pairs(CVARS_OF) do
		for _, c in ipairs(cvars) do
			-- a setting Fogger has never written (new in this version) still holds the player's own value
			-- a setting picked by hand on the options page already has the player's own value kept
			if (not db.applied[key] or db.base[c] == nil) and not (db.custom and db.custom[c] ~= nil) then db.base[c] = C_CVar.GetCVar(c) end
		end
	end
end
-- Put the player's own values back for one switch.
local function RestoreOwn(key)
	for _, c in ipairs(CVARS_OF[key]) do
		local v = db.base[c]
		if v ~= nil and C_CVar.GetCVar(c) ~= nil and C_CVar.GetCVar(c) ~= v then C_CVar.SetCVar(c, v) end
	end
end

-- Fog -------------------------------------------------------------------------------------------------
local function Frames() return math.max(0, Value("fog") or 0) end
local pulse, high, savedLevel = CreateFrame("Frame"), false, nil
local loading, loadToken = true, 0
-- seconds after the loading screen is gone: start, then restart four times. The game keeps loading the
-- world for a while after the screen is gone, and a wipe started too early leaves the world dark and slow.
local KICKS = { 0.2, 1.2, 3, 8, 15 }
-- A restart leaves the wipe off this long, like switching Fog off and on by hand. Without this gap the
-- restart does not fix a dark world (3.3.2 dropped it and the dark start came back).
local KICK_GAP = 0.5
-- Too slow for this long and the wipe rests, so a heavy zone gets its frames back (and less strain on the game).
-- shortcut: fixed 10 FPS / 3 s / 10 s numbers, make them settings if players ask
local SLOW_DT, SLOW_FOR, REST_FOR = 1 / 10, 3, 10
local LOAD_FALLBACK = 3 -- if the game never says the loading screen is gone
local function StopPulse()
	pulse:SetScript("OnUpdate", nil)
	if savedLevel then C_CVar.SetCVar(FOG_LEVEL, savedLevel); savedLevel = nil end
end
local function StartPulse()
	StopPulse()
	local frames = Frames() -- wipe every 1, 2 or 4 frames
	if frames <= 0 or not Has(FOG_LEVEL) or loading then return end
	savedLevel = C_CVar.GetCVar(FOG_LEVEL)
	local n, slow, rest = 0, 0, 0
	pulse:SetScript("OnUpdate", function(_, dt)
		if rest > 0 then rest = rest - dt; return end
		if dt > SLOW_DT then
			slow = slow + math.min(dt, 0.25) -- one long hitch (a texture loading) is not a slow zone
			if slow >= SLOW_FOR then slow, rest = 0, REST_FOR; C_CVar.SetCVar(FOG_LEVEL, savedLevel); return end
		else
			slow = 0
		end
		n = n + 1
		if n >= frames then
			n = 0; high = not high
			C_CVar.SetCVar(FOG_LEVEL, high and 1 or 0)
		end
	end)
end

local applying = false
-- The game can finish a shadow quality change a moment later and switch shadow rendering on or off
-- against the chosen setting. Checked shortly after every change and every 2 seconds.
local function CheckShadow()
	if not Has(SHADOW_MODE) then return end
	local v = Chosen("shadow")
	if v == nil then return end
	if (v == "off") ~= (Num(SHADOW_MODE) == 0) then applying = true; WRITE.shadow(v); applying = false end
end
-- One set of settings everywhere: the game's separate raid and battleground graphics stay off while
-- Fogger is changing anything, so dungeons, raids and battlegrounds look like the open world.
-- The player's own value comes back with Undo all.
local RAID_SETTINGS = "RAIDsettingsEnabled"
local function RaidSettings(keepOff)
	if not Has(RAID_SETTINGS) then return end
	if keepOff then
		if db.base[RAID_SETTINGS] == nil then db.base[RAID_SETTINGS] = C_CVar.GetCVar(RAID_SETTINGS) end
		Set(RAID_SETTINGS, 0)
	elseif db.base[RAID_SETTINGS] ~= nil then
		C_CVar.SetCVar(RAID_SETTINGS, db.base[RAID_SETTINGS]); db.base[RAID_SETTINGS] = nil
	end
end
local function AnyChoice()
	for k, v in pairs(db.default) do if not (k == "fog" and v == 0) then return true end end
	return false
end
local function ApplyAll()
	applying = true
	RememberOwn()
	RaidSettings(AnyChoice())
	for _, key in ipairs(KEYS) do
		if key ~= "fog" then
			local v = Chosen(key)
			if v ~= nil then
				WRITE[key](v) -- WRITE only touches settings that differ
				db.applied[key] = true
			elseif db.applied[key] then
				RestoreOwn(key) -- Fogger stops overriding this one: the player's own value comes back
				db.applied[key] = nil
			end
		end
	end
	-- single game settings picked by hand on the options page go on top of the panel's choices
	for c, v in pairs(db.custom or {}) do
		if Has(c) then
			if db.base[c] == nil then db.base[c] = C_CVar.GetCVar(c) end
			if Num(c) ~= v then C_CVar.SetCVar(c, v) end
		end
	end
	applying = false
	StartPulse()
	C_Timer.After(0.3, CheckShadow)
end

local listeners = {}
local function Refresh() for _, f in ipairs(listeners) do f() end end

-- Weather sounds --------------------------------------------------------------------------------------
-- File IDs of the rain, snow, sandstorm and thunder sounds.
local SOUNDS = {
	538981, 538982, 538983,                            -- rain loops (medium, heavy, light)
	538984, 538985, 538989,                            -- snow (heavy, light, medium)
	538986, 538987, 538988,                            -- sandstorm (heavy, medium, light)
	2057626, 2057628, 2057629, 2057630, 2057631, 2057632, -- newer rain loops
	2067984,                                           -- rain ambience
	2182419, 2182420, 2182422, 2182423, 2182424, 2182425, -- lightning storm loop and thunder claps
	565712, 565974, 566202, 566471, 566511,            -- thunder cracks
	656081, 656083, 656085, 656087, 656089,            -- distant thunder
	539026, 539064, 539075, 539116, 539068, 539107,    -- rainy plains, coast and forest ambience
	596024, 1402221,                                   -- rain drips
}
local muted = false
local function ApplySounds()
	if db.mute == muted then return end
	for _, id in ipairs(SOUNDS) do (db.mute and MuteSoundFile or UnmuteSoundFile)(id) end
	muted = db.mute
	-- A mute only applies to sounds that start later, so restart the ambience loops.
	if C_CVar.GetCVar("Sound_EnableAmbience") == "1" then
		C_CVar.SetCVar("Sound_EnableAmbience", 0)
		C_Timer.After(0.1, function() C_CVar.SetCVar("Sound_EnableAmbience", 1) end)
	end
end

-- Night mode ------------------------------------------------------------------------------------------
-- Raises the game's brightness and contrast at night so dark places stay readable. Costs no FPS: these
-- are the same two settings as in the game's own options. The player's own values are kept and come
-- back in the daytime, when it is turned off and on logout (so Config.wtf always holds their own).
-- Off / Auto (only between the chosen hours of game time) / On (always).
local BRIGHT, CONTRAST = "Brightness", "Contrast"
local NIGHT_DEFAULTS = { mode = "off", bright = 78, contrast = 88, from = 20, to = 6 }
local function NM() return db.nightMode end
local function IsNightTime()
	local h = GetGameTime and GetGameTime()
	if not h then return false end
	local from, to = NM().from, NM().to
	if from == to then return true end
	if from < to then return h >= from and h < to end
	return h >= from or h < to -- wraps past midnight
end
local function NightWanted()
	local m = NM().mode
	return m == "on" or (m == "auto" and IsNightTime())
end
local nightApplying, previewToken = false, 0
local function SetLook(b, c)
	nightApplying = true; Set(BRIGHT, b); Set(CONTRAST, c); nightApplying = false
end
local function ApplyNight()
	if not db or not Has(BRIGHT) then return end
	local nm = NM()
	if NightWanted() then
		if not nm.own then nm.own = { Num(BRIGHT) or 50, Num(CONTRAST) or 50 } end
		SetLook(nm.bright, nm.contrast)
	elseif nm.own then
		previewToken = previewToken + 1
		SetLook(nm.own[1], nm.own[2]); nm.own = nil
	end
end
local function NightActive() return db and NM().own ~= nil end
-- A night slider moved while it's daytime: show the night look for a few seconds so the change can be seen.
local function PreviewNight()
	if NightWanted() then return ApplyNight() end
	local nm = NM()
	if not nm.preview then nm.preview = { Num(BRIGHT) or 50, Num(CONTRAST) or 50 } end
	SetLook(nm.bright, nm.contrast)
	previewToken = previewToken + 1
	local mine = previewToken
	C_Timer.After(3, function()
		if mine ~= previewToken or not nm.preview then return end
		if not NightWanted() then SetLook(nm.preview[1], nm.preview[2]) end
		nm.preview = nil
	end)
end
local function EndPreview() -- a preview that is still showing goes back before anything else is decided
	local nm = NM()
	if nm.preview then previewToken = previewToken + 1; SetLook(nm.preview[1], nm.preview[2]); nm.preview = nil end
end

-- Changing things -------------------------------------------------------------------------------------
local function Put(key, v)
	db.default[key] = v
	ApplyAll(); Refresh()
end
local function Setter(key) return function(v) Put(key, v) end end
local function Shown(key) return function() return Value(key) end end
local function ToggleFog()
	local now = Value("fog") or 0
	if now > 0 then db.lastFrames = now; Put("fog", 0) else Put("fog", db.lastFrames or 1) end
end
local function SetSounds(on) db.mute = on; ApplySounds(); Refresh() end
local function RestoreCustom()
	for c in pairs(db.custom or {}) do
		local v = db.base[c]
		if v ~= nil and Has(c) and C_CVar.GetCVar(c) ~= v then C_CVar.SetCVar(c, v) end
	end
end
local function SetCustom(c, v)
	db.custom = db.custom or {}
	if db.base[c] == nil then db.base[c] = C_CVar.GetCVar(c) end
	db.custom[c] = tonumber(("%.2f"):format(v))
	ApplyAll(); Refresh()
end
-- Hands one setting back: to the panel's choice when its switch is set, otherwise to the player's own value.
local function ClearCustom(c)
	if not (db.custom and db.custom[c] ~= nil) then return end
	db.custom[c] = nil
	local v = db.base[c]
	if v ~= nil and Has(c) then C_CVar.SetCVar(c, v) end
	ApplyAll(); Refresh()
end
local function SetNight(key, v)
	EndPreview()
	NM()[key] = v
	if key == "mode" then ApplyNight() elseif key == "from" or key == "to" then ApplyNight() end
	Refresh()
end
local function SetNightLook(key, v)
	NM()[key] = v
	if NightActive() then ApplyNight() else PreviewNight() end
end
local function ResetAll()
	EndPreview(); NM().mode = "off"; ApplyNight()
	RestoreCustom(); db.custom = {}
	db.default = { fog = 0 }
	db.mute = false
	ApplySounds(); ApplyAll(); Refresh()
end

-- Building blocks for the panel and the options page --------------------------------------------------
local WHITE = "Interface\\Buttons\\WHITE8x8"

-- Panel styles ----------------------------------------------------------------------------------------
-- "dark": a flat, modern dark panel in the spirit of today's UI suites: warm near-black, hairline
--         borders, quiet white text and one accent colour. When EllesmereUI is loaded, its accent
--         colour is used so Fogger matches the rest of the UI.
-- "wow":  the classic game look: the dialog frame, red buttons and gold text.
local ACCENT = { 12 / 255, 210 / 255, 157 / 255 }
local THEMES = {
	dark = {
		bg = { 0.069, 0.058, 0.047, 0.97 }, edge = { 1, 1, 1, 0.07 }, bar = { 0.089, 0.080, 0.072, 1 },
		btn = { 0.089, 0.080, 0.072, 1 }, btnEdge = { 1, 1, 1, 0.06 },
		onText = { 1, 1, 1 }, offText = { 1, 1, 1, 0.53 }, section = { 1, 1, 1, 0.45 }, line = { 1, 1, 1, 0.06 },
		hover = { 1, 1, 1, 0.05 },
	},
	wow = {
		wow = true, onText = { 1, 0.82, 0 }, offText = { 0.62, 0.62, 0.62 }, altText = { 0.4, 1, 0.5 },
		section = { 1, 0.82, 0 }, line = { 1, 0.82, 0, 0.25 }, hover = { 1, 0.82, 0, 0.12 },
	},
}
local THEME_NAMES = { { value = "dark", label = "暗色" }, { value = "wow", label = "魔兽经典" } }
local function T() return THEMES[db and db.theme] or THEMES.dark end
local function Accent()
	local e = rawget(_G, "EllesmereUI")
	local c = type(e) == "table" and type(e.ELLESMERE_GREEN) == "table" and e.ELLESMERE_GREEN
	if c and tonumber(c.r) then return c.r, c.g, c.b end
	return unpack(ACCENT)
end
local skins = {} -- functions that restyle one part of the panel; run again when the style changes
local function Skin(f) skins[#skins + 1] = f; f(T()) end
-- Text of the panel: every text is kept with its own font and size, so the chosen font and text size
-- can be put on top and taken off again.
local FONTS = {
	{ value = "game", label = "游戏默认" },
	{ value = "Fonts\\FRIZQT__.TTF", label = "Friz" },
	{ value = "Fonts\\ARIALN.TTF", label = "Arial" },
	{ value = "Fonts\\MORPHEUS.TTF", label = "Morpheus" },
	{ value = "Fonts\\SKURRI.TTF", label = "Skurri" },
}
local EXPRESSWAY = "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.ttf"
local texts = {}
local function Text(fs, grow) -- grow(): extra size for the current style
	local path, size, flags = fs:GetFont()
	texts[#texts + 1] = { fs = fs, path = path, size = size or 12, flags = flags, grow = grow }
end
local function ApplyText()
	local font = db and db.font
	if font == "game" or (font == EXPRESSWAY and not (C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EllesmereUI"))) then font = nil end
	local k = db and db.textScale or 1
	for _, e in ipairs(texts) do
		if e.path then e.fs:SetFont(font or e.path, (e.size + (e.grow and e.grow() or 0)) * k, e.flags) end
	end
end
local function Restyle() local t = T(); for _, f in ipairs(skins) do f(t) end; ApplyText(); Refresh() end
local BTN = "Interface\\Buttons\\UI-Panel-Button-"
-- Paints one of the panel's buttons: "on" (chosen), "alt" (second mark) or "off".
local function Paint(b, state)
	local t = T()
	if t.wow then
		b:SetBackdropColor(0, 0, 0, 0); b:SetBackdropBorderColor(0, 0, 0, 0)
		local tex = BTN .. (state == "off" and "Disabled" or "Up")
		for _, s in ipairs(b.slices) do s:SetTexture(tex); s:Show() end
		b.t:SetTextColor(unpack(state == "on" and t.onText or state == "alt" and t.altText or t.offText))
	else
		for _, s in ipairs(b.slices) do s:Hide() end
		if state == "off" then
			b:SetBackdropColor(unpack(t.btn)); b:SetBackdropBorderColor(unpack(t.btnEdge))
			b.t:SetTextColor(unpack(t.offText))
		else
			local r, g, bl = Accent()
			if state == "alt" then r, g, bl = 0.3, 0.9, 0.5 end
			b:SetBackdropColor(r, g, bl, 0.22); b:SetBackdropBorderColor(r, g, bl, 0.9)
			b.t:SetTextColor(unpack(t.onText))
		end
	end
	b.h:SetColorTexture(unpack(t.hover))
end

-- A tooltip: a title and a plain explanation. Shown beside the frame `owner` says, so it never
-- covers the buttons.
local function ShowTip(anchor, side, head, tip)
	GameTooltip:SetOwner(anchor, "ANCHOR_NONE")
	if side == "right" then GameTooltip:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
	else GameTooltip:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 6) end
	GameTooltip:SetText(head, 1, 0.82, 0)
	if tip then GameTooltip:AddLine(tip, 1, 1, 1, true) end
	GameTooltip:Show()
end

-- Layout helper. Lays out sections and rows of buttons top to bottom inside `parent`.
-- tipAnchor/tipSide: where tooltips appear (beside the panel, or above the hovered line).
local function Layout(parent, width, top, tipAnchor, tipSide, pad, labelW)
	local L = { y = top }
	local PAD, LABEL_W, ROW_H = pad or 14, labelW or 124, 30

	function L.Tip(frame, head, tip)
		frame:HookScript("OnEnter", function(self) ShowTip(tipAnchor or self, tipSide, head, tip) end)
		frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
	end
	function L.Section(text)
		local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		fs:SetPoint("TOPLEFT", PAD, L.y)
		local line = parent:CreateTexture(nil, "ARTWORK"); line:SetHeight(1)
		line:SetPoint("LEFT", fs, "RIGHT", 8, 0); line:SetPoint("RIGHT", parent, "LEFT", width - PAD, 0)
		if L.texts then Text(fs, function() return T().wow and 2 or 0 end) end
		Skin(function(t)
			fs:SetText(t.wow and text or text:upper()); fs:SetTextColor(unpack(t.section))
			line:SetColorTexture(unpack(t.line))
		end)
		L.y = L.y - 20
	end
	function L.Gap(h) L.y = L.y - (h or 6) end
	function L.Flat(w, text)
		local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
		b:SetSize(w, ROW_H - 6)
		b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		-- the game's button art in three slices, so the ends keep their shape at any width
		local l, m, rt = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND")
		l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMLEFT"); l:SetWidth(12); l:SetTexCoord(0, 0.09375, 0, 0.6875)
		rt:SetPoint("TOPRIGHT"); rt:SetPoint("BOTTOMRIGHT"); rt:SetWidth(12); rt:SetTexCoord(0.53125, 0.625, 0, 0.6875)
		m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", rt, "BOTTOMLEFT"); m:SetTexCoord(0.09375, 0.53125, 0, 0.6875)
		b.slices = { l, m, rt }
		b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.t:SetPoint("CENTER"); b.t:SetText(text)
		if L.texts then Text(b.t) end
		b.h = b:CreateTexture(nil, "HIGHLIGHT"); b.h:SetAllPoints()
		Paint(b, "off")
		return b
	end
	function L.Label(text, tip)
		local hit = CreateFrame("Frame", nil, parent)
		hit:SetPoint("TOPLEFT", PAD, L.y); hit:SetSize(LABEL_W, ROW_H - 6); hit:EnableMouse(true)
		L.Tip(hit, text, tip)
		local fs = hit:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		fs:SetPoint("LEFT"); fs:SetText(text)
		if L.texts then Text(fs) end
		return fs, hit
	end
	-- One line: label on the left, a row of buttons on the right; the current value is filled gold.
	-- `extra`, when given, returns a second value to mark green.
	function L.Row(label, tip, values, onClick, current, extra)
		L.Label(label, tip)
		local gap, n = 3, #values
		local x0 = PAD + LABEL_W
		local w = (width - PAD - x0 - gap * (n - 1)) / n
		local btns = {}
		for i, v in ipairs(values) do
			local b = L.Flat(w, v.label)
			b:SetPoint("TOPLEFT", x0 + (i - 1) * (w + gap), L.y)
			b:SetScript("OnClick", function() onClick(v.value) end)
			L.Tip(b, label, tip)
			btns[i] = b
		end
		L.y = L.y - ROW_H
		tinsert(listeners, function()
			local cur, alt = current(), extra and extra()
			for i, b in ipairs(btns) do
				Paint(b, values[i].value == cur and "on" or (alt ~= nil and values[i].value == alt) and "alt" or "off")
			end
		end)
	end
	-- A tick box with its label.
	function L.Check(label, tip, get, set, column)
		local cb = CreateFrame("CheckButton", nil, parent)
		cb:SetSize(24, 24); cb:SetPoint("TOPLEFT", column == 2 and (width / 2 + 4) or (PAD - 4), L.y)
		cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
		cb:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
		cb:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
		cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
		local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); fs:SetPoint("LEFT", cb, "RIGHT", 4, 0); fs:SetText(label)
		cb:SetHitRectInsets(0, -(fs:GetStringWidth() + 8), 0, 0)
		cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); Refresh() end)
		L.Tip(cb, label, tip)
		if column ~= 1 then L.y = L.y - 28 end -- column 1 leaves room for a second box on the same line
		tinsert(listeners, function() cb:SetChecked(get() and true or false) end)
	end
	-- A slider with its value shown on the right. The mouse wheel moves it one step.
	function L.Slider(label, tip, minV, maxV, step, get, set, fmt)
		local labelFs, hit = L.Label(label, tip)
		local x0, valW = PAD + LABEL_W, 64
		local w = width - PAD - x0 - valW - 6
		local sl = CreateFrame("Slider", nil, parent, "BackdropTemplate")
		sl:SetOrientation("HORIZONTAL"); sl:SetSize(w, 12); sl:SetPoint("TOPLEFT", x0, L.y - 6)
		sl:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		sl:SetBackdropColor(0.12, 0.13, 0.17, 1); sl:SetBackdropBorderColor(0.22, 0.23, 0.28, 1)
		sl:SetThumbTexture(WHITE)
		local thumb = sl:GetThumbTexture(); thumb:SetSize(10, 18); thumb:SetVertexColor(1, 0.78, 0.25)
		local fill = sl:CreateTexture(nil, "ARTWORK"); fill:SetColorTexture(0.80, 0.55, 0.10, 0.55)
		fill:SetPoint("TOPLEFT", 1, -1); fill:SetPoint("BOTTOMLEFT", 1, 1)
		sl:SetMinMaxValues(minV, maxV); sl:SetValueStep(step)
		if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
		local val = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		val:SetPoint("LEFT", sl, "RIGHT", 10, 0); val:SetWidth(valW); val:SetJustifyH("LEFT")
		local lo = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); lo:SetPoint("TOPLEFT", sl, "BOTTOMLEFT", 0, -3); lo:SetText(fmt(minV))
		local hi = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); hi:SetPoint("TOPRIGHT", sl, "BOTTOMRIGHT", 0, -3); hi:SetText(fmt(maxV))
		local quiet
		local function Show(v)
			val:SetText(fmt(v))
			fill:SetWidth(math.max(1, (w - 2) * (v - minV) / (maxV - minV)))
		end
		sl:SetScript("OnValueChanged", function(_, v)
			v = math.floor(v / step + 0.5) * step
			Show(v)
			if not quiet then set(v) end
		end)
		-- (setting a wheel script turns the wheel on, so a page that scrolls gets none)
		if not L.noWheel then
			sl:EnableMouseWheel(true)
			sl:SetScript("OnMouseWheel", function(self, d) self:SetValue(math.max(minV, math.min(maxV, self:GetValue() + d * step))) end)
		end
		L.Tip(sl, label, tip)
		L.y = L.y - L.ROW_H - 12
		tinsert(listeners, function() quiet = true; local v = get(); sl:SetValue(v); Show(v); quiet = false end)
		return labelFs, hit, sl
	end
	-- A framed group with a title. Everything added until BoxEnd sits inside it.
	function L.BoxStart(title)
		local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
		box:SetFrameLevel(parent:GetFrameLevel())
		box:SetPoint("TOPLEFT", PAD - 12, L.y); box:SetPoint("TOPRIGHT", parent, "TOPLEFT", width - PAD + 12, L.y)
		box:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		box:SetBackdropColor(1, 1, 1, 0.03); box:SetBackdropBorderColor(1, 1, 1, 0.14)
		local fs = box:CreateFontString(nil, "OVERLAY", "GameFontNormal"); fs:SetPoint("TOPLEFT", 10, -8); fs:SetText(title)
		L.box, L.boxTop = box, L.y
		L.y = L.y - 32
	end
	function L.BoxEnd()
		L.box:SetHeight(L.boxTop - L.y + 4)
		L.y = L.y - 16
	end
	L.PAD, L.LABEL_W, L.ROW_H = PAD, LABEL_W, ROW_H
	return L
end

local OFF_ON = { { value = false, label = "关" }, { value = true, label = "开" } }
local function Levels(...) -- Levels(off, low, medium, high); nil leaves a step out
	local names, out, args = { "关", "低", "中", "高" }, {}, { ... }
	for i = 1, 4 do if args[i] ~= nil then out[#out + 1] = { value = args[i], label = names[i] } end end
	return out
end

-- Look-and-feel defaults (the options page and "Restore defaults" use these)
local DEFAULTS = { scale = 1, lockPanel = false, showMinimap = true, theme = "dark", opacity = 1, textScale = 1, font = "game" }

-- Tooltips -------------------------------------------------------------------------------------------
local TIP = {
	fog = "清除雾效。\n\n|cffff6060光敏性警告：清除雾效可能让屏幕短暂闪烁，多发生在读条结束刚进游戏时；「低」与「中」档也可能闪烁。若你有光敏性癫痫或觉得闪光令你不适，请保持「清除雾效」关闭。|r\n\n「高」最稳定、不会闪烁；「中」与「低」占用帧数较少，但在部分电脑与明亮场景下可能闪烁明显。\n\n画面闪烁请改用「高」。\n\n帧数低于 10 FPS 时，清除会暂停 10 秒，把帧数让回来。\n\n快速转动镜头时，屏幕边缘可能短暂出现一点雾：游戏会对刚进入画面的部分重新绘制雾效，Fogger 随后在下一帧再次清除。",
	shadow = "「关」会完全关闭阴影。\n\n在没有清除雾效的情况下，雾会泛光铺满整个屏幕。此时请用「低」，或开启清除雾效。",
	view = "视野距离：能看到的远处地形、丘陵与山脉。占用帧数最多的设置之一。\n\n玩家与怪物在多远出现由服务器决定，此项不影响。",
	crowd = "其他玩家与生物保持完整模型的距离，超出后会被绘制为简化模型。\n\n「低」会在更近的距离就简化它们，在人多的主城、团队副本与战场里能帮上忙；「高」会在更远处仍保留细节。",
	horizon = "远处的山丘与山脉从多远开始显示。视距调低时，游戏几乎不绘制远处地形，会在世界边缘留下一片白雾。\n\n「高」可以在保持低视距省帧数的同时显示白雾后方的群山，只多消耗少量帧数。",
	detail = "绘制多少岩石、植物、树木与小物件，以及多远之外仍会显示。",
	clutter = "地面上的草与小植物。在森林与田野里，「低」是轻松的帧数提升。",
	water = "水面与倒影的细节。差别不大，但在海边与湖边「低」更省资源。",
	fx = "阳光光束、辉光、泛光、模糊、火焰与水面周围的热浪、阳光照在地面的反光、角落里的柔和阴影（环境光遮蔽）。还包括烟雾与火焰、火把灯光投在墙壁与地面上的光晕、空气中漂浮的尘埃微粒、脚印、镜头晃动、云朵细节，以及全屏色调渲染（比如死亡时的灰屏）。\n\n「关」画面最干净锐利、帧数最高。其中环境光遮蔽占用最多。",
	weather = "能看到多少雨、雪与沙尘暴。\n\n「关」仍会留下淡淡的痕迹，游戏没有更低的档位。",
	mute = "静音雨、雷、雪与沙尘暴的音效。地图的其它环境音不受影响。",
	spell = "渲染多少法术特效：自己与他人法术的爆炸、辉光与粒子。与游戏自带的「法术特效密度」相同。\n\n「低」只保留必要的效果。混战、小队、团队与主城里差别明显：画面清爽，帧数大幅提升。",
	light = "世界看起来的明亮与色彩程度。即游戏的光照品质：「高」色彩更鲜亮，「低」更平淡偏暗。\n\n「极致」是游戏的最高档，白天与「高」看起来相同，可能只在火光与灯光下才有区别。各档之间帧数差异很小。",
	night = "夜间提高画面亮度，让黑暗的地方依然看得清。不占用帧数。\n\n自动：仅在夜间生效，时间范围在 Fogger 的选项里设定（游戏时间；默认 20:00 至 06:00）。白天恢复你自己的亮度与对比度。\n开：一直生效。\n关：使用你自己的设置。\n\n退出登录时也会恢复你自己的值，因此关闭 Fogger 绝不会让游戏一直过亮。",
	nightBright = "夜间模式下世界的亮度。即游戏自带的「亮度」设置；你的通常为 50。\n\n白天拖动它会短暂显示夜间效果几秒。",
	nightContrast = "夜间模式下的对比度。调高能让暗部与亮部分明，画面变亮时不至于发灰。即游戏自带的「对比度」设置；你的通常为 50。",
	nightFrom = "夜间模式为「自动」时，从这个游戏时间（小地图上的时钟）开始生效。",
	nightTo = "夜间模式为「自动」时，到这个游戏时间结束。",
	undo = "撤销 Fogger 的全部修改，恢复你自己的游戏设置。停用或删除 Fogger 前请先使用。",
	options = "面板风格、大小与小地图按钮。",
	minimap = "显示或隐藏小地图上的 Fogger 按钮。随时可以用 /fg 打开 Fogger。",
	scale = "Fogger 面板的大小。",
	theme = "Fogger 面板的外观。\n\n暗色：扁平、现代的深色面板；装了 EllesmereUI 时会采用它的主题色。\n魔兽经典：游戏自带窗框，红色按钮、金色文字。",
	opacity = "面板背景的透明程度。调低能看到更多游戏画面。",
	font = "Fogger 面板的字体。「游戏默认」使用游戏自带字体。装了 EllesmereUI 时会出现 Expressway。",
	textScale = "Fogger 面板文字的大小。",
	lock = "防止拖动面板时误移位置。",
}

-- What each switch changes in the game's own settings, shown under its tooltip
local DETAILS = {
	fog = "volumeFogLevel 在 0 与 1 之间翻转：\n低 每 4 帧一次，中 每 2 帧，高 每帧",
	shadow = "关：shadowMode 0\n低 / 中 / 高：graphicsShadowQuality 0 / 3 / 5",
	view = "graphicsViewDistance：低 1，中 5，高 9",
	horizon = "horizonStart：低 800，中 2000，高 4000",
	crowd = "entityLodDist：低 0，中 5，高 30",
	detail = "graphicsEnvironmentDetail：低 0，中 5，高 9",
	clutter = "graphicsGroundClutter：低 0，中 5，高 9",
	water = "graphicsLiquidDetail：低 0，中 2，高 3\ngraphicsPBRLiquidDetail：低 0，中 1，高 2",
	fx = "「关」把以下全部设为 0：\nbloomUserMult、bloomEnable（泛光）\nffxGlow（辉光）\ngraphicsDepthEffects（模糊、景深）\nsunShafts（阳光光束）\nrefraction（热浪）\nspecular（地面反光）\ngraphicsSSAO（环境光遮蔽）\nparticleDensity、particleMTDensity（烟雾、火花、火焰）\nmaxLightDist（火光照到墙壁与地面的距离）\nparticulatesEnabled（空气尘埃）\nshowfootprintparticles（脚印）\nShakeStrengthCamera、ShakeStrengthUI（镜头晃动）\nSkyCloudLOD（云朵细节）\nffxDeath、ffxNether、ffxVenari（全屏色调）\n\n低、中、高会逐步重新开启它们。",
	spell = "graphicsSpellDensity：低 0，中 1，高 2\n（游戏会随之把 spellClutter 设为 1 / 2 / 4）",
	light = "graphicsLightMode：低 0，中 1，高 2，极致 3",
	weather = "weatherDensity：关 0，低 1，中 2，高 3",
	night = "亮度与对比度（0 到 100）",
	mute = "静音 40 个雨、雪、沙尘暴与雷声音效文件",
}
for k, d in pairs(DETAILS) do if TIP[k] then TIP[k] = TIP[k] .. "\n\n|cff9aa0a8" .. d .. "|r" end end

-- Panel -----------------------------------------------------------------------------------------------
local win
local OpenOptions -- set further down
local function ApplyPanelLook()
	if not win then return end
	win:SetScale(db.scale or 1)
end
local function Build()
	local W = 470
	win = CreateFrame("Frame", "FoggerWindow", UIParent, "BackdropTemplate")
	win:SetWidth(W); win:SetPoint("CENTER"); win:SetFrameStrata("DIALOG"); win:SetClampedToScreen(true)
	win:EnableMouse(true); win:SetMovable(true); win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", function(self) if not db.lockPanel then self:StartMoving() end end)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	win:Hide(); tinsert(UISpecialFrames, "FoggerWindow")

	local bar = win:CreateTexture(nil, "ARTWORK")
	bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("TOPRIGHT", -1, -1); bar:SetHeight(36)
	win.bar = bar
	local underline = win:CreateTexture(nil, "ARTWORK") -- a line under the title bar
	underline:SetHeight(1)
	local logo = win:CreateTexture(nil, "OVERLAY")
	logo:SetSize(24, 24)
	-- the dialog background is see-through; a dark layer under it keeps the text easy to read
	local shade = win:CreateTexture(nil, "BACKGROUND", nil, -8)
	shade:SetPoint("TOPLEFT", 11, -12); shade:SetPoint("BOTTOMRIGHT", -12, 11)
	Skin(function(t)
		local op = db.opacity or 1
		shade:SetColorTexture(0, 0, 0, 0.7 * op)
		shade:SetShown(t.wow)
		logo:ClearAllPoints(); underline:ClearAllPoints()
		if t.wow then
			win:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
				tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
			win:SetBackdropColor(1, 1, 1, op); win:SetBackdropBorderColor(1, 1, 1, 1)
			bar:Hide()
			underline:SetPoint("TOPLEFT", 16, -40); underline:SetPoint("TOPRIGHT", -16, -40); underline:SetColorTexture(1, 0.82, 0, 0.35)
			logo:SetPoint("TOPLEFT", 16, -12)
		else
			win:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
			win:SetBackdropColor(t.bg[1], t.bg[2], t.bg[3], t.bg[4] * op); win:SetBackdropBorderColor(unpack(t.edge))
			bar:SetColorTexture(t.bar[1], t.bar[2], t.bar[3], t.bar[4] * op); bar:Show()
			underline:SetPoint("TOPLEFT", 1, -37); underline:SetPoint("TOPRIGHT", -1, -37); underline:SetColorTexture(unpack(t.line))
			logo:SetPoint("TOPLEFT", 12, -7)
		end
	end)
	logo:SetTexture(ICON)
	local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("LEFT", logo, "RIGHT", 8, 0); title:SetText("Fogger")
	local ok, ver = pcall(C_AddOns.GetAddOnMetadata, ADDON, "Version")
	local vtext = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	vtext:SetPoint("LEFT", title, "RIGHT", 6, -1); vtext:SetText(ok and ver or "")
	Text(title); Text(vtext)
	-- close: the game's red X in the WoW style, a quiet flat X in the dark one
	local close = CreateFrame("Button", nil, win, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", -6, -6)
	local flatClose = CreateFrame("Button", nil, win)
	flatClose:SetSize(28, 28); flatClose:SetPoint("TOPRIGHT", -5, -4)
	flatClose.t = flatClose:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge"); flatClose.t:SetPoint("CENTER"); flatClose.t:SetText("x")
	flatClose:SetScript("OnClick", function() win:Hide() end)
	flatClose:SetScript("OnEnter", function(self) self.t:SetTextColor(Accent()) end)
	flatClose:SetScript("OnLeave", function(self) self.t:SetTextColor(1, 1, 1, 0.53) end)
	Skin(function(t)
		close:SetShown(t.wow); flatClose:SetShown(not t.wow); flatClose.t:SetTextColor(1, 1, 1, 0.53)
	end)

	local L = Layout(win, W, -50, win, "right", 18)
	L.texts = true
	local gear = CreateFrame("Button", nil, win)
	gear:SetSize(20, 20)
	Skin(function(t) gear:ClearAllPoints(); gear:SetPoint("RIGHT", t.wow and close or flatClose, "LEFT", t.wow and -2 or 0, 0) end)
	gear:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
	gear:SetHighlightTexture("Interface\\Buttons\\UI-OptionsButton", "ADD")
	gear:SetScript("OnClick", function() OpenOptions() end)
	L.Tip(gear, "选项", TIP.options)

	if Has(FOG_LEVEL) then
		L.Section("雾效")
		L.Row("清除雾效", TIP.fog, Levels(0, 4, 2, 1), Setter("fog"), Shown("fog"))
		L.Gap()
	end

	L.Section("画面")
	if Has(SHADOW) then L.Row("阴影", TIP.shadow, Levels("off", 0, 3, 5), Setter("shadow"), Shown("shadow")) end
	if Has(VIEW) then L.Row("视距", TIP.view, Levels(nil, 1, 5, 9), Setter("view"), Shown("view")) end
	if Has(HORIZON) then L.Row("远景地平线", TIP.horizon, Levels(nil, 800, 2000, 4000), Setter("horizon"), Shown("horizon")) end
	if Has(CROWD) then L.Row("角色细节", TIP.crowd, Levels(nil, 0, 5, 30), Setter("crowd"), Shown("crowd")) end
	if Has(DETAIL) then L.Row("物体细节", TIP.detail, Levels(nil, 0, 5, 9), Setter("detail"), Shown("detail")) end
	if Has(CLUTTER) then L.Row("地面细节", TIP.clutter, Levels(nil, 0, 5, 9), Setter("clutter"), Shown("clutter")) end
	if Has(LIQUID) then L.Row("水面", TIP.water, Levels(nil, 0, 2, 3), Setter("water"), Shown("water")) end
	if Has(DEPTH) then L.Row("屏幕特效", TIP.fx, Levels(0, 1, 2, 3), Setter("fx"), Shown("fx")) end
	if Has(SPELL) then L.Row("法术特效", TIP.spell, Levels(nil, 0, 1, 2), Setter("spell"), Shown("spell")) end
	if Has(LIGHT_MODE) then L.Row("光照", TIP.light, { { value = 0, label = "低" }, { value = 1, label = "中" }, { value = 2, label = "高" }, { value = 3, label = "极致" } }, Setter("light"), Shown("light")) end
	L.Gap()

	if Has(WEATHER[1]) then
		L.Section("天气")
		L.Row("雨雪", TIP.weather, Levels(0, 1, 2, 3), Setter("weather"), Shown("weather"))
		L.Row("静音天气", TIP.mute, OFF_ON, SetSounds, function() return db.mute end)
		L.Gap()
	end

	if Has(BRIGHT) then
		L.Section("夜晚")
		L.Row("夜间模式", TIP.night, { { value = "off", label = "关" }, { value = "auto", label = "自动" }, { value = "on", label = "开" } },
			function(v) SetNight("mode", v) end, function() return NM().mode end)
		local function P(v) return ("%d"):format(v) end
		L.Slider("亮度", TIP.nightBright, 0, 100, 1, function() return NM().bright end, function(v) SetNightLook("bright", v) end, P)
		L.Slider("对比度", TIP.nightContrast, 0, 100, 1, function() return NM().contrast end, function(v) SetNightLook("contrast", v) end, P)
		L.Gap()
	end


	local status = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	status:SetPoint("TOPLEFT", L.PAD, L.y - 4); status:SetJustifyH("LEFT"); Text(status)
	local reset = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
	reset:SetSize(96, 22); reset:SetPoint("TOPRIGHT", -L.PAD, L.y); reset:SetText("全部还原")
	reset:SetScript("OnClick", function() StaticPopup_Show("FOGGER_UNDO_ALL") end)
	L.Tip(reset, "全部还原", TIP.undo)
	local flatReset = L.Flat(96, "全部还原"); flatReset:SetPoint("TOPRIGHT", -L.PAD, L.y)
	flatReset:SetScript("OnClick", function() StaticPopup_Show("FOGGER_UNDO_ALL") end)
	L.Tip(flatReset, "全部还原", TIP.undo)
	Skin(function(t)
		reset:SetShown(t.wow); flatReset:SetShown(not t.wow)
		Paint(flatReset, "off"); if not t.wow then flatReset.t:SetTextColor(1, 0.45, 0.4) end
	end)
	L.Gap(36)
	win:SetHeight(-L.y)

	local function Status()
		local fps = GetFramerate()
		local col = fps >= 60 and "60e080" or fps >= 30 and "ffd24a" or "ff6060"
		local night = NightActive() and "   |cff8fb8ff夜间模式开启|r" or ""
		status:SetText(("雾效 %s%s   |cff%s%d FPS|r"):format(MODE_NAME[Frames()] or "?", night, col, fps))
	end
	local t = 0
	win:SetScript("OnUpdate", function(_, dt) t = t + dt; if t > 0.5 then t = 0; Status() end end)
	tinsert(listeners, Status)
	win:SetScript("OnShow", function() RememberOwn(); Refresh() end)
	ApplyText()
	ApplyPanelLook()
end

StaticPopupDialogs["FOGGER_UNDO_ALL"] = {
	text = "要撤销 Fogger 做过的全部修改吗？\n\n你自己的游戏设置将会恢复。",
	button1 = YES or "Yes", button2 = NO or "No",
	OnAccept = function() ResetAll() end,
	timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function Toggle() if not win then Build() end; win:SetShown(not win:IsShown()) end
Fogger_ToggleFog, Fogger_TogglePanel = ToggleFog, Toggle

-- Minimap button --------------------------------------------------------------------------------------
-- Through LibDataBroker/LibDBIcon when another addon ships them, otherwise a plain draggable button.
local function TooltipLines(tt)
	tt:AddLine("Fogger")
	tt:AddLine(("清除雾效：%s"):format(MODE_NAME[Frames()] or "?"), 1, 1, 1)
	if db and NM().mode ~= "off" then tt:AddLine(("夜间模式：%s%s"):format(NM().mode == "auto" and "自动" or "开", NightActive() and "（当前生效）" or ""), 1, 1, 1) end
	tt:AddLine("左键：打开 Fogger", 0.7, 0.7, 0.7)
	tt:AddLine("右键：开/关 雾效清除", 0.7, 0.7, 0.7)
	tt:AddLine("拖动：移动此按钮", 0.7, 0.7, 0.7)
end

local function OnButtonClick(_, mouse) if mouse == "RightButton" then ToggleFog() else Toggle() end end
-- Addon compartment (the addon menu next to the minimap), where the game has one.
function Fogger_OnCompartmentClick(_, mouse) OnButtonClick(nil, mouse) end

local minimapBtn, usesLibIcon
local function ApplyMinimap()
	local show = db.showMinimap ~= false
	if usesLibIcon then
		local DBIcon = LibStub("LibDBIcon-1.0", true)
		db.minimap.hide = not show
		if DBIcon then if show then DBIcon:Show("Fogger") else DBIcon:Hide("Fogger") end end
	elseif minimapBtn then
		minimapBtn:SetShown(show)
	end
end

local function BuildMinimapButton()
	local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
	local DBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
	if LDB and DBIcon then
		local obj = LDB:NewDataObject("Fogger", { type = "launcher", text = "Fogger", icon = ICON, iconCoords = CROP,
			OnClick = OnButtonClick, OnTooltipShow = TooltipLines })
		if obj then
			db.minimap = db.minimap or {}
			DBIcon:Register("Fogger", obj, db.minimap)
			usesLibIcon = true
			return ApplyMinimap()
		end
	end
	-- Plain round button on the minimap's edge. db.minimapAngle is its place in degrees around the edge.
	local btn = CreateFrame("Button", "FoggerMinimapButton", Minimap)
	btn:SetSize(32, 32); btn:SetFrameStrata("MEDIUM"); btn:SetFrameLevel(Minimap:GetFrameLevel() + 8)
	btn:RegisterForClicks("AnyUp"); btn:RegisterForDrag("LeftButton")
	local back = btn:CreateTexture(nil, "BACKGROUND")
	back:SetTexture("Interface\\Minimap\\UI-Minimap-Background"); back:SetSize(24, 24); back:SetPoint("CENTER")
	local art = btn:CreateTexture(nil, "ARTWORK")
	art:SetTexture(ICON); art:SetTexCoord(unpack(CROP)); art:SetSize(20, 20); art:SetPoint("CENTER")
	local border = btn:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder"); border:SetSize(54, 54); border:SetPoint("TOPLEFT")
	btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local function MoveTo(deg)
		local edge = Minimap:GetWidth() * 0.5 + 6
		local a = math.rad(deg)
		btn:ClearAllPoints()
		btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * edge, math.sin(a) * edge)
	end
	local function AngleToCursor()
		local cx, cy = GetCursorPosition()
		local s = Minimap:GetEffectiveScale()
		local mx, my = Minimap:GetCenter()
		return math.deg(math.atan2(cy / s - my, cx / s - mx))
	end
	btn:SetScript("OnDragStart", function(self)
		self:LockHighlight()
		self:SetScript("OnUpdate", function() db.minimapAngle = AngleToCursor(); MoveTo(db.minimapAngle) end)
	end)
	btn:SetScript("OnDragStop", function(self) self:UnlockHighlight(); self:SetScript("OnUpdate", nil) end)
	btn:SetScript("OnClick", OnButtonClick)
	btn:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_LEFT"); TooltipLines(GameTooltip); GameTooltip:Show() end)
	btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	MoveTo(db.minimapAngle or 200)
	minimapBtn = btn
	ApplyMinimap()
end

StaticPopupDialogs["FOGGER_RESTORE_OPTIONS"] = {
	text = "要把 Fogger 的外观选项恢复为默认值吗？\n\n你的雾效、画面与天气设置不受影响。",
	button1 = YES or "Yes", button2 = NO or "No",
	OnAccept = function()
		for k, v in pairs(DEFAULTS) do db[k] = v end
		ApplyPanelLook(); ApplyMinimap(); Restyle()
	end,
	timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- The game settings on the options page: name, lowest, highest, step, what it does.
local GAME_SETTINGS = {
	{ title = "屏幕特效",
		{ "bloomEnable", 0, 1, 1, "泛光（Bloom）：明亮物体周围的光晕。" },
		{ "bloomUserMult", 0, 1, 0.1, "泛光的强度。" },
		{ "ffxGlow", 0, 1, 1, "全屏辉光。" },
		{ "graphicsDepthEffects", 0, 3, 1, "模糊与景深。" },
		{ "sunShafts", 0, 2, 1, "穿过树木与建筑的阳光光束。" },
		{ "refraction", 0, 2, 1, "火焰周围的热浪扭曲，以及透过水面观看的波纹效果。" },
		{ "specular", 0, 1, 1, "阳光照在地面与物体上的反光。" },
		{ "graphicsSSAO", 0, 4, 1, "环境光遮蔽：角落与物体下方的柔和阴影。占用大量帧数。" },
		{ "SkyCloudLOD", 0, 3, 1, "云朵的细节。" },
	},
	{ title = "粒子与光照",
		{ "particleDensity", 0, 100, 10, "渲染多少粒子：烟雾、火花、火焰。" },
		{ "particleMTDensity", 0, 100, 10, "多线程粒子系统的粒子密度。" },
		{ "RAIDparticleMTDensity", 0, 100, 10, "同上，团队副本中生效。" },
		{ "particulatesEnabled", 0, 1, 1, "空气中漂浮的尘埃、火花与微粒。" },
		{ "RAIDParticulatesEnabled", 0, 1, 1, "同上，团队副本中生效。" },
		{ "showfootprintparticles", 0, 1, 1, "脚步扬起的脚印与尘土。" },
		{ "maxLightDist", 0, 2048, 64, "火焰、火把与灯光照到墙壁和地面上的距离。" },
		{ "graphicsLightMode", 0, 3, 1, "光照品质：越高越明亮、色彩越丰富。" },
		{ "giQuality", 0, 3, 1, "全局光照（GI）：表面之间反射的光线。调低会让世界变暗。" },
	},
	{ title = "镜头与屏幕",
		{ "ShakeStrengthCamera", 0, 1, 0.1, "法术与爆炸引起的镜头晃动。" },
		{ "ShakeStrengthUI", 0, 1, 0.1, "界面的晃动。" },
		{ "ffxDeath", 0, 1, 1, "死亡时的灰色屏幕。" },
		{ "ffxNether", 0, 1, 1, "某些法术与地点的全屏色调渲染。" },
		{ "ffxVenari", 0, 1, 1, "全屏色调渲染。" },
		{ "ffxLingeringVenari", 0, 1, 1, "全屏色调渲染。" },
	},
	{ title = "世界",
		{ "graphicsViewDistance", 1, 10, 1, "视野能看多远。" },
		{ "graphicsEnvironmentDetail", 0, 10, 1, "岩石、植物、树木与物件，以及它们能显示到多远。" },
		{ "graphicsGroundClutter", 0, 10, 1, "地面上的草与小植物。" },
		{ "graphicsShadowQuality", 0, 5, 1, "阴影品质。（面板中的「关」会关闭 shadowMode。）" },
		{ "graphicsLiquidDetail", 0, 3, 1, "水面细节。" },
		{ "graphicsPBRLiquidDetail", 0, 2, 1, "水面波浪与倒影。" },
		{ "graphicsSpellDensity", 0, 2, 1, "渲染多少法术特效。" },
		{ "weatherDensity", 0, 3, 1, "雨、雪与沙尘暴。" },
		{ "RAIDweatherDensity", 0, 3, 1, "同上，团队副本中生效。" },
	},
}

-- Options page (Game Menu > Options > AddOns > Fogger) ------------------------------------------------
local optionsPage, optionsCategory
local function Pct(v) return ("%d%%"):format(v) end
local function BuildOptions()
	local page = CreateFrame("Frame")
	page.name = "Fogger"
	local W = 600
	local logo = page:CreateTexture(nil, "ARTWORK")
	logo:SetTexture(ICON); logo:SetSize(36, 36); logo:SetPoint("TOPLEFT", 14, -12)
	local title = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -2); title:SetText("Fogger")
	local ok, ver = pcall(C_AddOns.GetAddOnMetadata, ADDON, "Version")
	local vtext = page:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	vtext:SetPoint("LEFT", title, "RIGHT", 6, -1); vtext:SetText(ok and ver and ("v" .. ver) or "")
	local sub = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
	sub:SetText("Fogger 面板的外观，以及它所涉及的每一项游戏设置。快捷调节请用面板（/fg）。")

	-- everything below the title scrolls, so the page fits any screen
	local ok2, scroll = pcall(CreateFrame, "ScrollFrame", nil, page, "ScrollFrameTemplate")
	if not ok2 then scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate") end
	scroll:SetPoint("TOPLEFT", 0, -60); scroll:SetPoint("BOTTOMRIGHT", -26, 4)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(W, 10); scroll:SetScrollChild(content)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, d)
		local max = self:GetVerticalScrollRange() or 0
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - d * 60)))
	end)

	local L = Layout(content, W, -8, nil, "above", 26)
	L.noWheel = true -- the mouse wheel scrolls the page instead of moving a slider by accident
	local function Def(tip, text) return tip .. "\n\n|cff9aa0a8默认值：" .. text .. "|r" end

	L.BoxStart("面板")
	L.Row("面板风格", Def(TIP.theme, "暗色"), THEME_NAMES, function(v) db.theme = v; Restyle() end, function() return db.theme or "dark" end)
	L.Gap(4)
	L.Slider("面板大小", Def(TIP.scale, "100%"), 60, 150, 5, function() return math.floor((db.scale or 1) * 100 + 0.5) end,
		function(v) db.scale = v / 100; ApplyPanelLook() end, Pct)
	L.Slider("不透明度", Def(TIP.opacity, "100%"), 20, 100, 5, function() return math.floor((db.opacity or 1) * 100 + 0.5) end,
		function(v) db.opacity = v / 100; Restyle() end, Pct)
	L.Check("锁定面板位置", Def(TIP.lock, "关"), function() return db.lockPanel end, function(v) db.lockPanel = v end, 1)
	L.Check("显示小地图按钮", Def(TIP.minimap, "开"), function() return db.showMinimap ~= false end,
		function(v) db.showMinimap = v; ApplyMinimap() end, 2)
	L.BoxEnd()

	L.BoxStart("文字")
	local fonts = {}
	for _, f in ipairs(FONTS) do fonts[#fonts + 1] = f end
	if C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EllesmereUI") then fonts[#fonts + 1] = { value = EXPRESSWAY, label = "Expressway" } end
	L.Row("字体", Def(TIP.font, "游戏默认"), fonts, function(v) db.font = v; ApplyText(); Refresh() end, function() return db.font or "game" end)
	L.Gap(4)
	L.Slider("文字大小", Def(TIP.textScale, "100%"), 80, 130, 5, function() return math.floor((db.textScale or 1) * 100 + 0.5) end,
		function(v) db.textScale = v / 100; ApplyText() end, Pct)
	L.BoxEnd()

	if Has(BRIGHT) then
		L.BoxStart("夜间模式")
		local function H(v) return ("%02d:00"):format(v) end
		L.Slider("夜间开始于", Def(TIP.nightFrom, "20:00"), 0, 23, 1, function() return NM().from end, function(v) SetNight("from", v) end, H)
		L.Slider("夜间结束于", Def(TIP.nightTo, "06:00"), 0, 23, 1, function() return NM().to end, function(v) SetNight("to", v) end, H)
		L.BoxEnd()
	end

	local open = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
	open:SetSize(150, 24); open:SetPoint("TOPLEFT", L.PAD, L.y); open:SetText("打开 Fogger")
	open:SetScript("OnClick", function() if not win then Build() end; win:Show() end)
	L.Tip(open, "打开 Fogger", "打开包含雾效、画面与天气设置的面板。也可以输入 /fg。")
	local center = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
	center:SetSize(150, 24); center:SetPoint("LEFT", open, "RIGHT", 8, 0); center:SetText("面板居中")
	center:SetScript("OnClick", function() if not win then Build() end; win:ClearAllPoints(); win:SetPoint("CENTER"); win:Show() end)
	L.Tip(center, "面板居中", "把 Fogger 面板放回屏幕中央，以防它被拖到了难以点到的地方。")
	local restore = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
	restore:SetSize(150, 24); restore:SetPoint("LEFT", center, "RIGHT", 8, 0); restore:SetText("恢复默认")
	restore:SetScript("OnClick", function() StaticPopup_Show("FOGGER_RESTORE_OPTIONS") end)
	L.Tip(restore, "恢复默认", "把面板的外观（风格、大小、不透明度、锁定、小地图按钮、字体与文字大小）恢复为安装时的样子。雾效、画面与天气设置不受影响。")
	L.Gap(40)

	-- The game's own settings, one by one, under their own names. A value picked here stays on top of
	-- the panel's buttons until it is handed back with a right-click.
	local G = Layout(content, W, L.y, nil, "above", 26, 196)
	G.noWheel = true
	G.BoxStart("游戏设置")
	local note = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	note:SetPoint("TOPLEFT", G.PAD, G.y + 6); note:SetWidth(W - 2 * G.PAD); note:SetJustifyH("LEFT")
	note:SetText("Fogger 涉及的每一项游戏设置，逐项列出（悬停提示里有对应的英文设置名）。在这里手动调整的设置会变成金色，并保持你所设的值，不受面板按钮影响。右键点击滑条可交还给面板管理。「全部还原」会恢复你自己的值。")
	G.Gap(30)
	local ONOFF = function(v) return v >= 1 and "开" or "关" end
	local function Head(text)
		local fs = content:CreateFontString(nil, "ARTWORK", "GameFontNormal"); fs:SetPoint("TOPLEFT", G.PAD, G.y); fs:SetText(text)
		G.Gap(20)
	end
	-- 游戏设置的中文显示名；没列到的继续显示原始设置名
	local CVAR_ZH = {
		bloomEnable = "泛光", bloomUserMult = "泛光强度", ffxGlow = "全屏辉光",
		graphicsDepthEffects = "模糊与景深", sunShafts = "阳光光束", refraction = "热浪扭曲",
		specular = "地面反光", graphicsSSAO = "环境光遮蔽", SkyCloudLOD = "云朵细节",
		particleDensity = "粒子密度", particleMTDensity = "多线程粒子密度",
		RAIDparticleMTDensity = "多线程粒子密度（团队）", particulatesEnabled = "空气尘埃",
		RAIDParticulatesEnabled = "空气尘埃（团队）", showfootprintparticles = "脚印与尘土",
		maxLightDist = "火光照射距离", graphicsLightMode = "光照品质", giQuality = "全局光照",
		ShakeStrengthCamera = "镜头晃动", ShakeStrengthUI = "界面晃动",
		ffxDeath = "死亡灰屏", ffxNether = "虚空色调", ffxVenari = "全屏色调（维纳里）",
		ffxLingeringVenari = "全屏色调（维纳里残留）",
		graphicsViewDistance = "视距", graphicsEnvironmentDetail = "物体细节",
		graphicsGroundClutter = "地面细节", graphicsShadowQuality = "阴影品质",
		graphicsLiquidDetail = "水面细节", graphicsPBRLiquidDetail = "水面波浪与倒影",
		graphicsSpellDensity = "法术特效密度", weatherDensity = "天气密度",
		RAIDweatherDensity = "天气密度（团队）",
	}
	for _, group in ipairs(GAME_SETTINGS) do
		local any = false
		for _, e in ipairs(group) do if Has(e[1]) then any = true end end
		if any then
			Head(group.title)
			for _, e in ipairs(group) do
				local c, minV, maxV, step, what = e[1], e[2], e[3], e[4], e[5]
				if Has(c) then
					local fmt = (minV == 0 and maxV == 1 and step == 1) and ONOFF
						or step < 1 and function(v) return ("%.1f"):format(v) end or function(v) return tostring(math.floor(v + 0.5)) end
					local tip = what .. "\n\n|cff9aa0a8设置名：" .. c .. "（右键：交还给面板管理）|r"
					local fs, hit, sl = G.Slider(CVAR_ZH[c] or c, tip, minV, maxV, step,
						function() return math.max(minV, math.min(maxV, Num(c) or minV)) end,
						function(v) SetCustom(c, v) end, fmt)
					local function Back(_, button) if button == "RightButton" then ClearCustom(c) end end
					hit:SetScript("OnMouseUp", Back); sl:HookScript("OnMouseUp", Back)
					tinsert(listeners, function()
						if db.custom and db.custom[c] ~= nil then fs:SetTextColor(1, 0.82, 0) else fs:SetTextColor(1, 1, 1) end
					end)
				end
			end
			G.Gap(4)
		end
	end
	G.BoxEnd()
	L.y = G.y

	local help = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	help:SetPoint("TOPLEFT", L.PAD, L.y); help:SetJustifyH("LEFT")
	help:SetText("聊天命令：/fg 打开面板，/fg toggle 开启或关闭雾效清除，\n/fg off、/fg low、/fg medium、/fg high 设定雾效清除强度，/fg help 列出全部命令。\n快捷键：游戏菜单 > 选项 > 按键设置 > 插件 > Fogger。")
	L.Gap(50)
	content:SetHeight(-L.y)

	page:SetScript("OnShow", Refresh)
	optionsPage = page
	if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
		optionsCategory = Settings.RegisterCanvasLayoutCategory(page, "Fogger")
		Settings.RegisterAddOnCategory(optionsCategory)
	elseif InterfaceOptions_AddCategory then
		InterfaceOptions_AddCategory(page)
	end
end
OpenOptions = function()
	if InCombatLockdown() then return print("|cffffc040Fogger|r：战斗中无法打开选项。") end
	if optionsCategory and Settings and Settings.OpenToCategory then
		Settings.OpenToCategory(optionsCategory.GetID and optionsCategory:GetID() or optionsCategory.ID)
	elseif InterfaceOptionsFrame_OpenToCategory then
		InterfaceOptionsFrame_OpenToCategory(optionsPage)
	end
end

-- Events ----------------------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT",
	"CVAR_UPDATE", "LOADING_SCREEN_DISABLED", "DISPLAY_SIZE_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
local function Kick(mine, apply)
	if mine ~= loadToken then return end -- another loading screen or display change came in between
	loading = false
	if apply then ApplyAll() end
	StopPulse()
	C_Timer.After(KICK_GAP, function() if mine == loadToken and not loading then StartPulse() end end)
	Refresh()
end
local function KickSoon(apply)
	local mine = loadToken
	for i, t in ipairs(KICKS) do C_Timer.After(t, function() Kick(mine, apply and i == 1) end) end
end
local function AfterLoading()
	loading = true; StopPulse()
	loadToken = loadToken + 1
	local mine = loadToken
	-- normally LOADING_SCREEN_DISABLED starts the wipe; this is only a safety net
	C_Timer.After(LOAD_FALLBACK, function() if loading then Kick(mine) end end)
end
-- The resolution, window mode or render scale changed: the game rebuilds its picture, which can leave
-- the world dark the same way a loading screen does. The chosen settings go back on and the wipe restarts.
local DISPLAY_CVARS = { gxwindowedresolution = true, gxfullscreenresolution = true, gxresolution = true,
	gxwindow = true, gxmaximize = true, renderscale = true, graphicsquality = true, gxapi = true }
local function AfterDisplayChange()
	if not db or not db.applied then return end
	loading = true; StopPulse()
	loadToken = loadToken + 1
	KickSoon(true)
end
ev:SetScript("OnEvent", function(_, e, a)
	if e == "ADDON_LOADED" then
		if a ~= ADDON then return end
		FoggerDB = FoggerDB or {}
		db = FoggerDB
		-- settings from versions before 1.6
		if not db.default then
			local fog = db.fogFrames
			if fog == nil and (db.fog or (db.interval or 0) > 0) then fog = 1 end
			db.default = { fog = fog or 0, weather = db.weather }
		end
		for _, k in ipairs({ "fogFrames", "fog", "interval", "pauseInCombat", "lastInterval", "lastFogFrames", "weather", "zones" }) do db[k] = nil end
		-- 3.0 has one set of settings for everywhere: per-zone settings, the FPS guard, night boost,
		-- pop-ups and chat notes are gone
		for _, k in ipairs({ "profiles", "perZone", "guard", "night", "notices", "chat", "toastTime", "toastScale",
			"toastPoint", "toastPos", "flipPair", "flipCvar", "everyN", "dayGamma" }) do db[k] = nil end
		if db.mute == nil then db.mute = false end
		db.nightMode = db.nightMode or {}
		for k, v in pairs(NIGHT_DEFAULTS) do if db.nightMode[k] == nil then db.nightMode[k] = v end end
		for _, k in ipairs({ "particles", "footprints", "shake", "clouds" }) do -- 3.1 test builds
			db.default[k] = nil; if db.applied then db.applied[k] = nil end
		end
		db.schema = 3
	elseif not db then return
	elseif e == "PLAYER_LOGIN" then
		if not db.applied then
			-- Up to 1.8 the player's values were kept as Low/Medium/High per switch, from the first login.
			-- The game may still hold those values from then, so the old values stay the player's own
			-- until Fogger has put them back once.
			local old = db.base
			db.base, db.applied = {}, {}
			RememberOwn()
			if old then
				local function raw(c, v) if v ~= nil and C_CVar.GetCVar(c) ~= nil then db.base[c] = tostring(v) end end
				if old.shadow == "off" then raw(SHADOW_MODE, 0)
				elseif old.shadow ~= nil then
					raw(SHADOW, old.shadow)
					-- a quality level means shadows were on; never keep "off" as the mode that goes with it
					if (tonumber(db.base[SHADOW_MODE]) or 1) == 0 then
						raw(SHADOW_MODE, db.shadowOn or tonumber(C_CVar.GetCVarDefault(SHADOW_MODE)) or 1)
					end
				end
				raw(DETAIL, old.detail); raw(CLUTTER, old.clutter)
				if old.fx ~= nil then raw(DEPTH, old.fx); raw(GLOW, old.fx == 0 and 0 or 1); raw(SPECULAR, old.fx == 0 and 0 or 1) end
				if old.water ~= nil then raw(LIQUID, old.water); if PBR_FOR[old.water] then raw(PBR_LIQUID, PBR_FOR[old.water]) end end
				if old.weather ~= nil then for _, c in ipairs(WEATHER) do raw(c, old.weather) end end
				for key in pairs(CVARS_OF) do db.applied[key] = true end
			end
		end
		-- Night boost (up to 2.7) raised brightness and contrast at night. If the game closed while it was
		-- on, put the player's own daytime values back once.
		if db.day then
			if Has("Brightness") then C_CVar.SetCVar("Brightness", db.day[1]); Set("Contrast", db.day[2]) end
			db.day = nil
		end
		-- One line in chat, only on the first login with Fogger and after an update. Never otherwise.
		do
			local ok, ver = pcall(C_AddOns.GetAddOnMetadata, ADDON, "Version")
			ver = ok and ver or nil
			if ver and db.seenVersion ~= ver then
				if db.seenVersion then
					print(("|cffffc040Fogger|r 已更新到 %s。输入 /fg 打开。"):format(ver))
				else
					print(("|cffffc040Fogger|r %s 已就绪。输入 /fg 打开，或输入 /fg help 查看全部命令。"):format(ver))
				end
				db.seenVersion = ver
			end
		end
		BuildMinimapButton()
		BuildOptions()
		ApplySounds()
		C_Timer.NewTicker(2, CheckShadow)
		-- a look left over from a preview when the game closed goes back first
		if NM().preview then SetLook(NM().preview[1], NM().preview[2]); NM().preview = nil end
		ApplyNight()
		C_Timer.NewTicker(30, ApplyNight)
		ApplyAll(); Refresh()
	elseif e == "PLAYER_ENTERING_WORLD" then
		AfterLoading()
		-- the game can reset graphics on a loading screen; put the chosen settings back
		if db.applied then ApplyAll(); Refresh() end
		ApplyNight()
	elseif e == "LOADING_SCREEN_DISABLED" then
		if loading then KickSoon() end
	elseif e == "DISPLAY_SIZE_CHANGED" then
		AfterDisplayChange()
	elseif e == "PLAYER_LEAVING_WORLD" then
		loading = true; loadToken = loadToken + 1; StopPulse()
	elseif e == "CVAR_UPDATE" then
		if a == FOG_LEVEL or a == "volumefoglevel" then return end -- the wipe fires this every frame: skip it before any work
		if not applying and type(a) == "string" and DISPLAY_CVARS[a:lower()] then return AfterDisplayChange() end
		-- brightness or contrast changed in the game's options while night mode is on: keep it as the night value
		if not nightApplying and (a == BRIGHT or a == CONTRAST) and NightActive() and not NM().preview then
			NM()[a == BRIGHT and "bright" or "contrast"] = Num(a); Refresh(); return
		end
		-- a view distance change (ours or the game's options) can reset these: put the chosen one back
		local held = (a == HORIZON or a == "horizonstart") and "horizon" or (a == CROWD or a == "entityloddist") and "crowd"
		if not applying and held then
			local v = Chosen(held)
			if v ~= nil and Num(CVARS_OF[held][1]) ~= v then applying = true; WRITE[held](v); applying = false end
			return
		end
		-- a graphics preset or another addon changed the weather: put the chosen level back
		if not applying and (a == WEATHER[1] or a == WEATHER[2]) then
			local v = Chosen("weather")
			if v ~= nil and READ.weather(Num) ~= v then applying = true; WRITE.weather(v); applying = false end
			-- a value picked by hand on the options page wins over the panel's choice
			local own = db.custom and db.custom[a]
			if own ~= nil and Num(a) ~= own then applying = true; C_CVar.SetCVar(a, own); applying = false end
		end
	elseif e == "PLAYER_LOGOUT" then
		StopPulse() -- never leave a half-changed fog level in Config.wtf
		-- the player's own brightness and contrast go back; night mode comes back on the next login
		do
			local nm = NM()
			local own = nm.preview or nm.own
			if own then nightApplying = true; C_CVar.SetCVar(BRIGHT, own[1]); C_CVar.SetCVar(CONTRAST, own[2]); nightApplying = false end
			nm.preview, nm.own = nil, nil
		end
		-- The graphics settings stay as Fogger set them. The game starts with what Config.wtf holds, and a game
		-- that starts on the player's heavier settings stays slow (and dark with fog clearing) until the next
		-- loading screen, even after Fogger lowers them. Undo all gives the player's own values back.
	end
end)

SLASH_FOGGER1 = "/fogger"
SLASH_FOGGER2 = "/fg"
local WORDS = { off = 0, low = 4, medium = 2, high = 1, eco = 4, fast = 2, full = 1 }
local function Say(text) print("|cffffc040Fogger|r：" .. text) end
local HELP = {
	"/fg - 打开或关闭 Fogger 面板",
	"/fg toggle - 开启或关闭雾效清除",
	"/fg off | low | medium | high - 设定雾效清除强度",
	"/fg night off | auto | on - 夜间模式",
	"/fg options - 打开 Fogger 的选项",
	"/fg status - 显示 Fogger 管理的游戏设置",
}
SlashCmdList.FOGGER = function(msg)
	msg = strtrim(msg or ""):lower()
	local pat = msg:match("^cvars%s+(.+)$")
	if pat then -- list game settings whose name contains the text, with their current values
		local line, n = "", 0
		for _, c in ipairs((C_Console and C_Console.GetAllCommands or ConsoleGetAllCommands)()) do
			local name = c.command
			if name and name:lower():find(pat, 1, true) and not name:lower():find("^raid") then
				n = n + 1
				line = line .. name .. "=" .. tostring(C_CVar.GetCVar(name)) .. "  "
				if #line > 170 then print(line); line = "" end
			end
		end
		if line ~= "" then print(line) end
		return print("Fogger：共 " .. n .. " 条设置")
	end
	local setName, setValue = msg:match("^set%s+(%S+)%s+(%S+)$")
	if setName then -- change one game setting by hand, for testing; /fg cvars shows the exact names
		local real
		for _, c in ipairs((C_Console and C_Console.GetAllCommands or ConsoleGetAllCommands)()) do
			if c.command and c.command:lower() == setName then real = c.command; break end
		end
		if not real or C_CVar.GetCVar(real) == nil then return print("Fogger：没有名为 " .. setName .. " 的设置") end
		C_CVar.SetCVar(real, setValue)
		return print("Fogger：" .. real .. "=" .. tostring(C_CVar.GetCVar(real)))
	end
	if msg == "status" then -- the game settings Fogger manages, as they are right now
		local names = { FOG_LEVEL, SHADOW, SHADOW_MODE, VIEW, HORIZON, CROWD, DETAIL, CLUTTER, LIQUID, PBR_LIQUID, DEPTH, GLOW, SPECULAR, BLOOM, REFRACTION, SSAO, WEATHER[1], SPELL, SPELL_CLUTTER, PARTICLES[1], FOOTPRINTS, SHAKE[1], CLOUDS, TINTS[1], SUNSHAFTS, BLOOM_ON, PDENS[1], LIGHT_DIST }
		local out = {}
		for _, c in ipairs(names) do out[#out + 1] = c .. "=" .. tostring(C_CVar.GetCVar(c)) end
		print("Fogger：雾效 " .. (MODE_NAME[Frames()] or "?") .. "，" .. table.concat(out, ", "))
		return
	end
	local nightArg = msg:match("^night%s*(%a*)$")
	if nightArg then
		if nightArg == "off" or nightArg == "auto" or nightArg == "on" then SetNight("mode", nightArg)
		elseif nightArg == "" then SetNight("mode", NM().mode == "off" and "on" or "off") end
		local h, m = GetGameTime()
		return Say(("夜间模式 %s%s，游戏时间 %02d:%02d"):format(({ off = "关", auto = "自动", on = "开" })[NM().mode] or NM().mode, NightActive() and "（当前生效）" or "", h or 0, m or 0))
	end
	if msg == "" then Toggle()
	elseif msg == "toggle" then ToggleFog(); Say("雾效清除 " .. (MODE_NAME[Frames()] or "?"))
	elseif WORDS[msg] then Put("fog", WORDS[msg]); Say("雾效清除 " .. MODE_NAME[WORDS[msg]])
	elseif msg == "options" or msg == "config" then OpenOptions()
	else for _, line in ipairs(HELP) do Say(line) end end
end


