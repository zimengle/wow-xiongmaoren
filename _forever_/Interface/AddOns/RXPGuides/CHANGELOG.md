# RestedXP Guides

## [v4.11.46](https://github.com/RestedXP/RXPGuides/tree/v4.11.46) (2026-12-21)
[Full Changelog](https://github.com/RestedXP/RXPGuides/compare/v4.11.45...v4.11.46) [Previous Releases](https://github.com/RestedXP/RXPGuides/releases)

- Add additional protections for quest reward highlighting  
    Turn-ins still do not automatically complete for >1 choice, only reward pre-selection/highlighting  
    Manual complete/turnin is required for >1 reward  
- Cooking fire/Tram update  
- Limit MoP guides to MoP clients  
- Fix nil element.reward handling on skipIfMissing  
- Prevent ShareQuest in combat  
- Limit sharing to accepted quest events  
- Protect GetNpcId from secret guid  
- Update frFR Guides starter guides from Pontoon  
- Update frFR Classic starter guides from Pontoon  
- Convert EmergencyActions to v2.events (#471)  
    - Remove now-unsupported Forever emergency data (cannot do math on health percentage, so was broken anyway)  
    - Move CatalogInventory to addon namespace  
    - Update EmergencyActions highlight logic, use themed auto-cast for simplicity  
    - Scan inventory on login/reload  
    - Fix compatibility check, check emergency data directly/only  