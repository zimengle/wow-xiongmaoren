# Fogger

Clears the fog in **WoW Forever** and strips away the visual clutter: shadows, grass, rain, bloom, sun shafts, smoke, spell explosions. A clean, sharp picture and high FPS, from one small panel.

> **Photosensitivity warning: fog clearing can make the screen flash for a moment, mostly right after a loading screen, and Low and Medium can flicker. If you have photosensitive epilepsy or flashing light bothers you, leave Clear fog off.**

Open it with `/fg`, the minimap button, or the addon menu next to the minimap. Hover over anything in the panel for a short explanation.

## Fog

The game has no switch for the volumetric fog anymore, so Fogger wipes it every few frames before it can build up. That costs some FPS, so you choose how hard it works:

| Clear fog | What it does | Result |
|---|---|---|
| Off | Nothing | the game's own fog |
| Low | Wipes every 4th frame | most FPS |
| Medium | Wipes every 2nd frame | clear, small FPS cost |
| High | Wipes every frame | clear and steady, no flicker |

If the fog flickers on Low or Medium, go one step up.

Fog clearing starts as soon as a loading screen is gone and restarts itself twice in the next 3 seconds, so the world doesn't stay dark while the game finishes setting up its light. The same happens when you change the resolution, window mode or render scale.

When you turn the camera fast, a little fog can show at the edge of the screen for a moment. The game draws fog fresh for the part that just came into view, and Fogger clears it again a frame later.

Right-click the minimap button, type `/fg toggle`, or set a key (Options > Keybindings > AddOns > Fogger) to turn fog clearing on and off.

## Graphics

- **Shadows**: Off, Low, Medium, High. With shadows off, fog that isn't being cleared glows over the screen, so use Low there.
- **View distance**: how far you can see the land and mountains. One of the biggest FPS costs.
- **Object detail**: how many rocks, plants and props are drawn, and how far away.
- **Ground clutter**: grass and small plants.
- **Water**: water detail. The difference is small, but Low is lighter near water.
- **Screen effects**: sun shafts, glow, bloom, blur, heat haze around fire and water, the shine of sunlight on the ground and ambient occlusion (soft shadows in corners). Also smoke and flames, the glow fires and torches throw on walls and the ground, dust and motes floating in the air, footprints, camera shake, cloud detail and the full-screen colour washes (like the grey screen when you're dead). Off gives the cleanest picture and the most FPS.
- **Spell effects**: Low, Medium, High, the same as the game's own Spell Density. How many explosions, glows and particles from spells are drawn. Low clears up crowded fights and gives a lot of FPS in groups, raids and cities.
- **Lighting**: Low, Medium, High, Ultra, the game's lighting quality. High makes the world brighter and more colourful at a small FPS cost.

## Weather

- **Rain and snow**: Off, Low, Medium, High. Off still leaves a faint trace; the game doesn't go lower.
- **Mute weather**: no rain, thunder, snow or sandstorm sounds. Other zone sounds keep playing.

## Night

- **Night mode**: Off, Auto, On. Makes the world brighter at night so dark places stay easy to see, at no FPS cost. Auto turns it on only at night (game time) and gives you back your own brightness and contrast in the daytime.
- **Brightness** and **Contrast**: how night mode looks. Moving them in the daytime shows the night look for a few seconds.
- **Night from** and **Night until** (in the options): the hours Auto counts as night, 20:00 to 06:00 at first.

Your own brightness and contrast always come back when you log out.

## Options

Game Menu > Options > AddOns > Fogger, or the gear button in the panel: panel style (**Dark**, a flat modern panel that takes EllesmereUI's accent colour when it's installed, or **WoW Classic**, the game's own window frame with red buttons and gold text), panel size, opacity, font and text size, lock the panel in place, show or hide the minimap button. **Restore defaults** puts that page back to how it was when Fogger was installed, without touching your fog, graphics or weather settings.

## Game settings

Further down the same options page is every game setting Fogger works with, one by one, under its own name, each with a slider:

- **Screen effects**: bloomEnable, bloomUserMult, ffxGlow, graphicsDepthEffects, sunShafts, refraction, specular, graphicsSSAO, SkyCloudLOD
- **Particles and light**: particleDensity, particleMTDensity, RAIDparticleMTDensity, particulatesEnabled, RAIDParticulatesEnabled, showfootprintparticles, maxLightDist, graphicsLightMode, giQuality
- **Camera and screen**: ShakeStrengthCamera, ShakeStrengthUI, ffxDeath, ffxNether, ffxVenari, ffxLingeringVenari
- **World**: graphicsViewDistance, graphicsEnvironmentDetail, graphicsGroundClutter, graphicsShadowQuality, graphicsLiquidDetail, graphicsPBRLiquidDetail, graphicsSpellDensity, weatherDensity, RAIDweatherDensity

A setting you move there turns gold and stays as you set it, whatever the panel's buttons say. For example, Screen effects Off with sunShafts left on. Right-click it to hand it back to the panel. Undo all gives back your own values, like everything else.

## Commands

- `/fg` open or close the panel
- `/fg toggle` turn fog clearing on or off
- `/fg off`, `/fg low`, `/fg medium`, `/fg high` set fog clearing
- `/fg night off`, `/fg night auto`, `/fg night on` night mode
- `/fg options` open the options
- `/fg status` show the game settings Fogger looks after
- `/fg help` list the commands

## Good to know

- Fogger only changes the settings you pick in its panel. Everything else stays as you set it in the game's own options.
- Mobs and players appear at a distance the server decides. No addon can change that.
- Run only one fog or graphics addon at a time. Two of them fight over the same settings.

## Removing Fogger

Press Undo all in the panel before you disable or delete Fogger: it puts your own game settings back. Fogger keeps its settings in the game when you log out, because a game that starts on heavier settings stays slow until the next loading screen.

If you already deleted it, open the game's graphics options and set Shadow Quality to any other level once; that switches shadows back on. View distance, environment detail, ground clutter, water and ambient occlusion are in the same options; the shine and glow settings Fogger turns off only make the picture a little less shiny.

## Changes in 3.4.1

- Fixed the world staying dark, with low FPS (about a third), right after starting the game. Two causes: the game started on your own heavier settings and kept them in memory until the next loading screen, and fog clearing restarted too early and without a pause. Fogger now leaves its settings in the game when you log out (Undo all gives yours back), and restarts fog clearing with a short pause up to 15 seconds after loading, like 3.3.1 did.

## Changes in 3.4

- New Far horizon switch: shows the distant hills and mountains behind the white haze at the edge of the world, while you keep a low view distance for FPS. Costs only a few FPS. Fogger keeps it in place when the view distance changes.
- New Character detail switch: how far away other players and creatures keep their full models. Low draws them as simple models closer to you, for crowded cities, raids and battlegrounds.

## Changes in 3.3.2

- Better FPS: Fogger no longer does extra work on every frame while clearing fog.
- When the game drops below 10 FPS for a few seconds (heavy zones like The Riverglades), fog clearing rests for 10 seconds to give the frames back.
- The fog tooltip now says plainly that Low and Medium can flicker; use High if they do.
- Dungeons, raids and battlegrounds now use the same Fogger settings as the open world. The game's separate raid and battleground graphics stay off while Fogger is in use, and your own setting comes back when you press Undo all.

## Changes in 3.3

- Fixed the screen staying dark for a few seconds after entering the game or a loading screen. Fog clearing now starts right after loading and restarts itself while the game settles.
- Fixed the world going dark after changing the resolution, window mode or render scale.
- New Night section: night mode (Off / Auto / On) with sliders for brightness, contrast and the night hours. Thanks to the author of NoFog for the idea.

## Changes in 3.2

- New logo.
- New Spell effects setting under Graphics.
- New Lighting setting under Graphics.
- Two panel styles in the options: Dark and WoW Classic.
- Panel opacity, font and text size in the options.
- Game settings in the options: every game setting Fogger works with, under its own name (sunShafts, maxLightDist, particleDensity, giQuality and so on), each with a slider. A setting moved there stays as you set it until you right-click it; Undo all gives back your own values.
- Screen effects Off now also turns off smoke and flames, the glow of fires and torches on walls and the ground, dust in the air, footprints, camera shake, cloud detail and the full-screen colour washes.
- The panel's tooltips list every game setting each switch changes.

## Changes in 3.0

- One set of settings for everywhere. Per-zone settings, the FPS guard, night boost, pop-ups and chat notes are gone.
- Fog clearing waits 2 seconds after a loading screen, which fixes the world turning dark and FPS dropping after loading.

## License

MIT. See the LICENSE file.
