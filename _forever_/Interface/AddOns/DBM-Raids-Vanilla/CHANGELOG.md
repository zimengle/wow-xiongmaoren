# DBM - Vanilla and Forever

## [r844](https://github.com/DeadlyBossMods/DBM-Vanilla/tree/r844) (2026-12-13)
[Full Changelog](https://github.com/DeadlyBossMods/DBM-Vanilla/compare/r843...r844) [Previous Releases](https://github.com/DeadlyBossMods/DBM-Vanilla/releases)

- Forever: Chillhowl: show the captured Snowlder Toss target again  
    Reverts 63d84bb6 and b9a1cd2d. Snowlder Toss has no target in the combat log and the boss's spell target exists before he turns to the victim, so SecretShowByUnit on the boss isn't shown to name the victim; the target he turns to is.  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
- Forever: Well of Sorrow: find Merciless Flood in the raid's health updates  
    Flood intervals vary (23-31.7 s); it's found afterwards as the frame with the most raid members updating, with frost damage. Power Overwhelming and Summon Tears wait for a Flood cast.  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
- Forever: Khalith the Dreadspinner: Fixate, Coiled Gallows, Dreadful Pierce, Ruinous Blight  
    Tells Khalith and Broodweaver Arrax apart by unit token; Ruinous Blight is timed from Arrax's Pierces.  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
- Forever: Amethrax: casts from the 60.7 s cycle  
    Names each cast by its place in the cycle and checks it by cast length; the yell and a timed fallback keep the cycle going while the boss isn't visible.  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
- Forever: Elder Tangleclaw: totems, Fire/Water Totem, Crushing Waters (#612)  
    Totem summons from their nameplates, Fire Totem from its Flame Nova and Water Totem from Crushing Waters (the raid's only fire and frost damage), Wind Totem from its channel. Separate totem warnings: all totems for non-healers, Fire and Water for healers.  
    Co-authored-by: Claude Opus 5.5 <noreply@anthropic.com>  
- Fix target correctly, problem wasn't object just arg passed to object. I still stand by avoiding needless code duplication when core already has correct handling  
- Revert "Forever: Chillhowl: show the captured Snowlder Toss target again"  
