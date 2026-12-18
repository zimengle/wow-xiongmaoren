# RestedXP Guides

## [v4.11.44](https://github.com/RestedXP/RXPGuides/tree/v4.11.44) (2026-12-17)
[Full Changelog](https://github.com/RestedXP/RXPGuides/compare/v4.11.43...v4.11.44) [Previous Releases](https://github.com/RestedXP/RXPGuides/releases)

- Hide EmergencyActions on unsupported clients (#469)  
    Forever/Retail makes `UnitHealth` and `UnitMaxHealth` secret values and cannot do math to figure out percentage, making the threshold functionality impossible without very expensive `:Alpha` on permanently set borders/highlights on all potential spells and items.  
- Minor typo fix  
- Minor Barrens fixes  
- Update Rexxar patrol note  
- Typo fixes  
- Update frFR Classic starter guides from Pontoon  
- Child of Nature fix  
- Removed Stormwind dock cooking steps  
- Automatically select recommended upgrade  
    Do not turn-in quest, require player to complete when there are options  
- Overhaul Quest log interactions (#467)  
    - Consolidate functionality into QuestLog  
    - Consolidate selection/recommendation settings  
    - Move recommendation settings out of Tips  
    - Add GetMaxQuests shared function  
    - Overhaul QuestLog.lua organization, use namespaces  
    - Fix sellable calculation, now includes unusable items  
- Added Loch section skipping for Nelf based on lvl  
- Fixed potential parsing errors  
- Tirisfal + Barrens update dungeon guide / minor fixes  
- Added a separate attunement guide (forever)  
- Coordinate conversion for forever guides  
- Update zhCN Classic starter guides from Pontoon  
- Update frFR Classic starter guides from Pontoon  
- Update esES Classic starter guides from Pontoon  
- Update ptBR Classic starter guides from Pontoon  
- Update deDE Classic starter guides from Pontoon  
- Update zhCN Classic starter guides from Pontoon  
- Consolidate item functions (#463)  
    * Consolidate all item API calls  
    * Consolidate on consolidated functions  