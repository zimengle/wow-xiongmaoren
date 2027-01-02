local _, ns = ...

-- Forever 1.60.x interrupt spell catalog for FastFocus cast sound mute.
-- Verified against Forever DB2 (SpellEffect Effect=68 / EffectAura=27, SkillLineAbility, SpellCategories).
if not (ns.Build and ns.Build.HasModule and ns.Build.HasModule("FastFocus")) then
    return
end
if not (ns.Build.GetCapability and ns.Build.GetCapability("fastFocusInterruptCatalog") == "forever") then
    return
end

local Adapter = ns.FastFocusAdapter
if type(Adapter) ~= "table" or type(Adapter.SetInterruptCatalog) ~= "function" then
    error("FastFocus CastSound adapter must load before Forever FastFocusCastSound.lua", 2)
end

-- SpellCategories verified in Forever DB2:
-- - Warrior Pummel (6554/6552) & Shield Bash (1672/1671/72) share category 88.
-- - Druid Skull Bash (410176) & Feral Charge Bear (16979) share category 2182.
-- - Shaman Earth Shock (10414..8042) ranks share category 19.
-- - Warlock Felhunter Spell Lock (19647/19244) ranks share category 88.
local FOREVER_INTERRUPTS = {
    byClass = {
        WARRIOR = { { 6554, 6552, 1672, 1671, 72 } },
        ROGUE = { { 1769, 1768, 1767, 1766 } },
        MAGE = { { 2139 } },
        SHAMAN = { { 10414, 10413, 10412, 8046, 8045, 8044, 8042 } },
        PRIEST = { { 15487 } },
        WARLOCK = { {
            { id = 19647, bank = "pet" },
            { id = 19244, bank = "pet" },
        } },
        PALADIN = { { 425609 } },
        DRUID = { { 410176, 16979 } },
        HUNTER = {},
    },
}

Adapter:SetInterruptCatalog(FOREVER_INTERRUPTS)
