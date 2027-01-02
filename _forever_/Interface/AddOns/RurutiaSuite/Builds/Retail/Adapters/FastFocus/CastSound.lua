local _, ns = ...

-- Shared modern focus cast-sound & interrupt-cooldown adapter for Retail and Forever.
if not (ns.Build and ns.Build.HasModule and ns.Build.HasModule("FastFocus")) then
    return
end

local Adapter = ns.FastFocusAdapter
if type(Adapter) ~= "table" then
    error("FastFocus Core adapter must load before CastSound.lua", 2)
end

local GCD_SPELL_ID = 61304
local GCD_DURATION_CEILING = 1.51
local GCD_MATCH_EPSILON = 0.05

local function SafeCall(callback, ...)
    if type(callback) ~= "function" then
        return false, nil
    end
    return pcall(callback, ...)
end

local function IsSecret(value)
    local check = _G.issecretvalue
    if type(check) ~= "function" then
        return false
    end
    local ok, restricted = pcall(check, value)
    return not ok or restricted == true
end

local function PlainBoolean(value)
    if IsSecret(value) or type(value) ~= "boolean" then
        return nil
    end
    return value
end

local function PlainNumber(value)
    if IsSecret(value) or type(value) ~= "number" or value ~= value then
        return nil
    end
    return value
end

local function PlainString(value)
    if IsSecret(value) or type(value) ~= "string" then
        return nil
    end
    return value
end

local function ClearArray(values)
    for index = #values, 1, -1 do
        values[index] = nil
    end
end

-- Retail 12.x interrupt catalog verified against Blizzard_CooldownBroadcaster/TrackedCooldowns.lua
-- and Retail DB2 SpellName/SpellCooldowns.
local RETAIL_INTERRUPTS = {
    bySpec = {
        -- Death Knight
        [250] = { { 47528 } },
        [251] = { { 47528 } },
        [252] = { { 47528 } },
        -- Demon Hunter
        [577] = { { 183752 } },
        [581] = { { 183752 } },
        [1480] = { { 183752 } },
        -- Druid
        [102] = { { 78675 } },
        [103] = { { 106839 } },
        [104] = { { 106839 } },
        [105] = {},
        -- Evoker
        [1467] = { { 351338 } },
        [1468] = { { 351338 } },
        [1473] = { { 351338 } },
        -- Hunter
        [253] = { { 147362 } },
        [254] = { { 147362 } },
        [255] = { { 187707 } },
        -- Mage
        [62] = { { 2139 } },
        [63] = { { 2139 } },
        [64] = { { 2139 } },
        -- Monk
        [268] = { { 116705 } },
        [269] = { { 116705 } },
        [270] = {},
        -- Paladin
        [65] = {},
        [66] = { { 96231 } },
        [70] = { { 96231 } },
        -- Priest
        [256] = {},
        [257] = {},
        [258] = { { 15487 } },
        -- Rogue
        [259] = { { 1766 } },
        [260] = { { 1766 } },
        [261] = { { 1766 } },
        -- Shaman
        [262] = { { 57994 } },
        [263] = { { 57994 } },
        [264] = { { 57994 } },
        -- Warlock (Command Demon override, Grimoire of Sacrifice, or Pet spellbook)
        [265] = { {
            { id = 119910, bank = "player" },
            { id = 132409, bank = "player" },
            { id = 19647, bank = "pet" },
        } },
        [266] = { {
            { id = 119914, bank = "player" },
            { id = 89766, bank = "pet" },
            { id = 119910, bank = "player" },
            { id = 19647, bank = "pet" },
        } },
        [267] = { {
            { id = 119910, bank = "player" },
            { id = 132409, bank = "player" },
            { id = 19647, bank = "pet" },
        } },
        -- Warrior
        [71] = { { 6552 } },
        [72] = { { 6552 } },
        [73] = { { 6552 } },
    },
    byClass = {
        DEATHKNIGHT = { { 47528 } },
        DEMONHUNTER = { { 183752 } },
        DRUID = { { 106839, 78675 } },
        EVOKER = { { 351338 } },
        HUNTER = { { 147362, 187707 } },
        MAGE = { { 2139 } },
        MONK = { { 116705 } },
        PALADIN = { { 96231 } },
        PRIEST = { { 15487 } },
        ROGUE = { { 1766 } },
        SHAMAN = { { 57994 } },
        WARLOCK = { {
            { id = 119910, bank = "player" },
            { id = 132409, bank = "player" },
            { id = 119914, bank = "player" },
            { id = 19647, bank = "pet" },
            { id = 89766, bank = "pet" },
        } },
        WARRIOR = { { 6552 } },
    },
}

function Adapter:SetInterruptCatalog(catalog)
    self.interruptCatalog = type(catalog) == "table" and catalog or nil
    return self.interruptCatalog ~= nil
end

if ns.Build.GetCapability and ns.Build.GetCapability("fastFocusInterruptCatalog") == "retail" then
    Adapter:SetInterruptCatalog(RETAIL_INTERRUPTS)
end

function Adapter:IsSecret(value)
    return IsSecret(value)
end

function Adapter:SupportsCastSound()
    if not (ns.Build and type(ns.Build.GetCapability) == "function"
        and ns.Build.GetCapability("fastFocusCastSound", false) == true) then
        return false
    end
    return type(_G.PlaySoundFile) == "function" and type(_G.UnitExists) == "function"
end

function Adapter:SupportsInterruptCooldownCheck()
    if not self:SupportsCastSound() then
        return false
    end
    local spellAPI = _G.C_Spell
    return (type(spellAPI) == "table" and type(spellAPI.GetSpellCooldown) == "function")
        or type(_G.GetSpellCooldown) == "function"
end

function Adapter:HasFocus()
    if type(_G.UnitExists) ~= "function" then
        return false
    end
    local ok, exists = SafeCall(_G.UnitExists, "focus")
    if not ok then
        return false
    end
    return PlainBoolean(exists) == true
end

function Adapter:IsFocusHostile()
    if type(_G.UnitCanAttack) ~= "function" then
        return false
    end
    local ok, canAttack = SafeCall(_G.UnitCanAttack, "player", "focus")
    if not ok then
        return false
    end
    return PlainBoolean(canAttack) == true
end

function Adapter:PlayCastSoundFile(path)
    if type(path) ~= "string" or path == "" or type(_G.PlaySoundFile) ~= "function" then
        return false, nil
    end
    local ok, played, handle = SafeCall(_G.PlaySoundFile, path, "Master")
    if ok and played then
        return true, handle
    end
    return false, nil
end

function Adapter:StopCastSoundFile(handle)
    if handle ~= nil and type(_G.StopSound) == "function" then
        SafeCall(_G.StopSound, handle)
    end
end

function Adapter:FetchSharedMediaSound(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    local media = ns.Media
    if type(media) == "table" and type(media.FetchSound) == "function" then
        local ok, path = SafeCall(media.FetchSound, media, name)
        if ok and type(path) == "string" and path ~= "" then
            return path
        end
    end
    return nil
end

function Adapter:GetSharedMediaSoundNames(reusableResult)
    local result = reusableResult or {}
    ClearArray(result)
    local media = ns.Media
    if type(media) == "table" and type(media.GetSoundNames) == "function" then
        SafeCall(media.GetSoundNames, media, result)
    end
    return result
end

local function GetSpellBankEnum(bank)
    local enumBank = _G.Enum and _G.Enum.SpellBookSpellBank
    if bank == "pet" then
        return (enumBank and enumBank.Pet) or 1
    end
    return (enumBank and enumBank.Player) or 0
end

local function IsSpellKnownInBank(spellID, bank)
    local spellBook = _G.C_SpellBook
    local spellBank = GetSpellBankEnum(bank)
    if type(spellBook) == "table" then
        if type(spellBook.IsSpellKnownOrInSpellBook) == "function" then
            local ok, known = SafeCall(spellBook.IsSpellKnownOrInSpellBook, spellID, spellBank, true)
            if ok and PlainBoolean(known) ~= nil then
                return known == true
            end
        end
        if type(spellBook.IsSpellKnown) == "function" then
            local ok, known = SafeCall(spellBook.IsSpellKnown, spellID, spellBank)
            if ok and PlainBoolean(known) ~= nil then
                return known == true
            end
        end
    end
    if type(_G.IsSpellKnown) == "function" then
        local ok, known = SafeCall(_G.IsSpellKnown, spellID, bank == "pet")
        if ok and PlainBoolean(known) == true then
            return true
        end
    end
    if bank ~= "pet" and type(_G.IsPlayerSpell) == "function" then
        local ok, known = SafeCall(_G.IsPlayerSpell, spellID)
        if ok and PlainBoolean(known) == true then
            return true
        end
    end
    return false
end

local function ResolveOverrideSpellID(spellID, bank)
    if bank == "pet" then
        return spellID
    end
    local spellAPI = _G.C_Spell
    if type(spellAPI) == "table" and type(spellAPI.GetOverrideSpell) == "function" then
        local ok, overrideID = SafeCall(spellAPI.GetOverrideSpell, spellID)
        local plainID = ok and PlainNumber(overrideID) or nil
        if plainID and plainID > 0 then
            return plainID
        end
    end
    return spellID
end

local function GetPlayerSpecID()
    local specAPI = _G.C_SpecializationInfo
    if type(specAPI) == "table" and type(specAPI.GetSpecialization) == "function" then
        local okIndex, specIndex = SafeCall(specAPI.GetSpecialization)
        specIndex = okIndex and PlainNumber(specIndex) or nil
        if specIndex and specIndex > 0 then
            local getter = specAPI.GetSpecializationInfo or _G.GetSpecializationInfo
            if type(getter) == "function" then
                local okInfo, specID = SafeCall(getter, specIndex)
                specID = okInfo and PlainNumber(specID) or nil
                if specID and specID > 0 then
                    return specID
                end
            end
        end
    end
    if type(_G.GetSpecialization) == "function" and type(_G.GetSpecializationInfo) == "function" then
        local okIndex, specIndex = SafeCall(_G.GetSpecialization)
        specIndex = okIndex and PlainNumber(specIndex) or nil
        if specIndex and specIndex > 0 then
            local okInfo, specID = SafeCall(_G.GetSpecializationInfo, specIndex)
            specID = okInfo and PlainNumber(specID) or nil
            if specID and specID > 0 then
                return specID
            end
        end
    end
    return nil
end

local function GetPlayerClassFile()
    if type(_G.UnitClass) ~= "function" then
        return nil
    end
    local ok, _, classFile = SafeCall(_G.UnitClass, "player")
    if not ok then
        return nil
    end
    return PlainString(classFile)
end

function Adapter:GetCastSoundPlayerClass()
    return GetPlayerClassFile()
end

function Adapter:GetCastSoundPlayerRole()
    local ok, role = SafeCall(_G.UnitGroupRolesAssigned, "player")
    return ok and PlainString(role) or nil
end

function Adapter:GetCastSoundInstanceType()
    local ok, _, instanceType = SafeCall(_G.GetInstanceInfo)
    return ok and PlainString(instanceType) or nil
end

-- Every supported client supplies its own full class catalog, including classes with no kick.
function Adapter:SupportsCastSoundClass(class)
    local catalog = self.interruptCatalog
    return type(catalog) == "table" and type(catalog.byClass) == "table"
        and catalog.byClass[class] ~= nil
end

function Adapter:ResolveKnownInterruptSpells(out)
    out = out or {}
    ClearArray(out)
    local catalog = self.interruptCatalog
    if type(catalog) ~= "table" then
        return out
    end

    local groups
    local specID = GetPlayerSpecID()
    if specID and type(catalog.bySpec) == "table" then
        groups = catalog.bySpec[specID]
    end
    if groups == nil and type(catalog.byClass) == "table" then
        local classFile = GetPlayerClassFile()
        if classFile then
            groups = catalog.byClass[classFile]
        end
    end
    if type(groups) ~= "table" then
        return out
    end

    for groupIndex = 1, #groups do
        local group = groups[groupIndex]
        if type(group) == "table" then
            for candidateIndex = 1, #group do
                local entry = group[candidateIndex]
                local spellID, bank
                if type(entry) == "table" then
                    spellID, bank = entry.id, entry.bank or "player"
                else
                    spellID, bank = entry, "player"
                end
                if type(spellID) == "number" and spellID > 0 and IsSpellKnownInBank(spellID, bank) then
                    local resolvedID = ResolveOverrideSpellID(spellID, bank)
                    out[#out + 1] = resolvedID
                    break
                end
            end
        end
    end
    return out
end

local function ReadRawCooldown(spellID)
    local spellAPI = _G.C_Spell
    if type(spellAPI) == "table" and type(spellAPI.GetSpellCooldown) == "function" then
        local ok, info = SafeCall(spellAPI.GetSpellCooldown, spellID)
        if not ok or IsSecret(info) or type(info) ~= "table" then
            return false
        end
        return true, info.startTime, info.duration, info.isEnabled, info.isActive, info.isOnGCD
    end
    if type(_G.GetSpellCooldown) == "function" then
        local ok, startTime, duration, enabled = SafeCall(_G.GetSpellCooldown, spellID)
        if not ok then
            return false
        end
        local isEnabled = PlainNumber(enabled)
        if isEnabled ~= nil then
            isEnabled = isEnabled ~= 0
        else
            isEnabled = PlainBoolean(enabled)
        end
        return true, startTime, duration, isEnabled, nil, nil
    end
    return false
end

local function IsMatchingPlainGCD(startTime, duration)
    local ok, gcdStart, gcdDuration = ReadRawCooldown(GCD_SPELL_ID)
    if not ok then
        return false
    end
    gcdStart = PlainNumber(gcdStart)
    gcdDuration = PlainNumber(gcdDuration)
    if not (gcdStart and gcdDuration and gcdStart > 0 and gcdDuration > 0) then
        return false
    end
    return math.abs(startTime - gcdStart) <= GCD_MATCH_EPSILON
        and math.abs(duration - gcdDuration) <= GCD_MATCH_EPSILON
end

local function ReadDurationObjectIgnoreGCD(spellID)
    local spellAPI = _G.C_Spell
    if not (type(spellAPI) == "table" and type(spellAPI.GetSpellCooldownDuration) == "function") then
        return nil
    end
    local ok, durationObject = SafeCall(spellAPI.GetSpellCooldownDuration, spellID, true)
    if not ok or IsSecret(durationObject)
        or (type(durationObject) ~= "table" and type(durationObject) ~= "userdata")
        or type(durationObject.IsZero) ~= "function" then
        return nil
    end
    local okZero, isZero = SafeCall(durationObject.IsZero, durationObject)
    if not okZero then
        return nil
    end
    return PlainBoolean(isZero)
end

local function HasAvailableCharge(spellID)
    local spellAPI = _G.C_Spell
    if not (type(spellAPI) == "table" and type(spellAPI.GetSpellCharges) == "function") then
        return nil
    end
    local ok, chargeInfo = SafeCall(spellAPI.GetSpellCharges, spellID)
    if not ok or IsSecret(chargeInfo) or type(chargeInfo) ~= "table" then
        return nil
    end
    local current = PlainNumber(chargeInfo.currentCharges)
    if current ~= nil then
        return current > 0
    end
    return nil
end

function Adapter:ReadCooldownSignal(spellID)
    local ok, _, _, isEnabled, isActive, isOnGCD = ReadRawCooldown(spellID)
    if not ok then
        return nil, nil, nil
    end
    return PlainBoolean(isActive), PlainBoolean(isOnGCD), PlainBoolean(isEnabled)
end

-- Returns "cooldown", "ready", or "unknown".
-- Never compares or truth-tests secret values.
function Adapter:GetSpellCooldownState(spellID, observed)
    if type(spellID) ~= "number" or spellID <= 0 then
        return "unknown"
    end

    if HasAvailableCharge(spellID) == true then
        return "ready"
    end

    local ok, rawStart, rawDuration, rawEnabled, rawActive, rawOnGCD = ReadRawCooldown(spellID)
    if not ok then
        return "unknown"
    end

    local isEnabled = PlainBoolean(rawEnabled)
    local isActive = PlainBoolean(rawActive)
    local isOnGCD = PlainBoolean(rawOnGCD)

    if isEnabled == false then
        return "ready"
    end
    if isActive == false then
        return "ready"
    end
    if isOnGCD == true then
        return "ready"
    end

    local startTime = PlainNumber(rawStart)
    local duration = PlainNumber(rawDuration)
    if startTime ~= nil and duration ~= nil then
        if startTime <= 0 or duration <= 0 then
            return "ready"
        end
        if type(_G.GetTime) == "function" then
            local okNow, now = SafeCall(_G.GetTime)
            now = okNow and PlainNumber(now) or nil
            if now ~= nil and (startTime + duration) <= now then
                return "ready"
            end
        end
        if IsMatchingPlainGCD(startTime, duration) then
            return "ready"
        end
        if isOnGCD == nil and duration <= GCD_DURATION_CEILING then
            return "ready"
        end
        return "cooldown"
    end

    -- Cooldown startTime/duration are secret under combat restriction.
    -- Use only non-secret signals; fail safely as "unknown" if indistinguishable.
    local isZeroIgnoreGCD = ReadDurationObjectIgnoreGCD(spellID)
    if isZeroIgnoreGCD ~= nil then
        return isZeroIgnoreGCD and "ready" or "cooldown"
    end

    if isActive == true then
        if type(observed) == "table" and observed.isActive == true and observed.isOnGCD == true then
            return "ready"
        end
        -- isOnGCD is only reliable inside SPELL_UPDATE_COOLDOWN.
        -- A false value read outside that event alone cannot prove a real cooldown.
        if isOnGCD == false and type(observed) == "table"
            and observed.isActive == true and observed.isOnGCD == false then
            return "cooldown"
        end
    end

    return "unknown"
end
