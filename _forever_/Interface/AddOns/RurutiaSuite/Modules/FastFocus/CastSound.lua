local _, ns = ...

-- Focus cast-start sound alert: product-common event handling, sound resolution
-- and interrupt-cooldown mute policy. All WoW API and client differences stay in Adapter.
if not (ns.Build and ns.Build.HasModule and ns.Build.HasModule("FastFocus")) then
    return
end

local Data = ns.FastFocusData
if type(Data) ~= "table" then
    error("FastFocus Data.lua must load before CastSound.lua", 2)
end

local CastSound = {}

local INTERRUPT_CACHE_EVENTS = {
    "SPELLS_CHANGED",
    "PLAYER_SPECIALIZATION_CHANGED",
    "PLAYER_TALENT_UPDATE",
    "TRAIT_CONFIG_UPDATED",
}

local function ClearTable(target)
    if type(target) ~= "table" then return end
    for key in pairs(target) do
        target[key] = nil
    end
end

local function ClearArray(target)
    if type(target) ~= "table" then return end
    for index = #target, 1, -1 do
        target[index] = nil
    end
end

function CastSound:Initialize(module)
    module.knownInterruptSpells = module.knownInterruptSpells or {}
    module.interruptCooldownObserved = module.interruptCooldownObserved or {}
    module.interruptSpellsDirty = true
    module.castSoundEventsActive = false
    module.interruptEventsActive = false
    module.lastCastSoundEvent = nil
    module.lastCastSoundBarID = nil
    module.castSoundPreviewHandle = nil
end

function CastSound:ResetDedup(module)
    module.lastCastSoundEvent = nil
    module.lastCastSoundBarID = nil
end

function CastSound:InvalidateInterruptCache(module)
    module.interruptSpellsDirty = true
    ClearTable(module.interruptCooldownObserved)
end

function CastSound:RefreshInterruptSpells(module)
    local adapter = module.adapter
    local spells = module.knownInterruptSpells
    if not spells then
        spells = {}
        module.knownInterruptSpells = spells
    end
    if adapter and type(adapter.ResolveKnownInterruptSpells) == "function" then
        adapter:ResolveKnownInterruptSpells(spells)
    else
        ClearArray(spells)
    end
    module.interruptSpellsDirty = false
    return spells
end

function CastSound:SyncEvents(module)
    local profile = module:GetProfile()
    local adapter = module.adapter
    local castActive = module.runtimeActive == true
        and profile ~= nil
        and profile.enabled == true
        and profile.castSoundEnabled == true
        and adapter ~= nil
        and type(adapter.SupportsCastSound) == "function"
        and adapter:SupportsCastSound() == true

    if castActive then
        if not module.castSoundEventsActive then
            module:RegisterUnitEvent("UNIT_SPELLCAST_START", module.OnFocusCastStart, "focus")
            module:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", module.OnFocusCastStart, "focus")
            module.castSoundEventsActive = true
        end
    elseif module.castSoundEventsActive then
        module:UnregisterEvent("UNIT_SPELLCAST_START")
        module:UnregisterEvent("UNIT_SPELLCAST_CHANNEL_START")
        module.castSoundEventsActive = false
        self:ResetDedup(module)
    end

    local muteActive = castActive
        and profile.castSoundMuteOnInterruptCD == true
        and type(adapter.SupportsInterruptCooldownCheck) == "function"
        and adapter:SupportsInterruptCooldownCheck() == true

    if muteActive then
        if not module.interruptEventsActive then
            module:RegisterEvent("SPELL_UPDATE_COOLDOWN", module.OnInterruptCooldownEvent)
            for index = 1, #INTERRUPT_CACHE_EVENTS do
                module:RegisterEvent(INTERRUPT_CACHE_EVENTS[index], module.OnInterruptSpellCacheEvent)
            end
            module:RegisterUnitEvent("UNIT_PET", module.OnInterruptSpellCacheEvent, "player")
            module.interruptEventsActive = true
            self:InvalidateInterruptCache(module)
        end
    elseif module.interruptEventsActive then
        module:UnregisterEvent("SPELL_UPDATE_COOLDOWN")
        for index = 1, #INTERRUPT_CACHE_EVENTS do
            module:UnregisterEvent(INTERRUPT_CACHE_EVENTS[index])
        end
        module:UnregisterEvent("UNIT_PET")
        module.interruptEventsActive = false
        ClearArray(module.knownInterruptSpells)
        self:InvalidateInterruptCache(module)
    end
    return castActive, muteActive
end

function CastSound:Release(module)
    self:StopPreview(module)
    module.castSoundEventsActive = false
    module.interruptEventsActive = false
    self:ResetDedup(module)
    ClearArray(module.knownInterruptSpells)
    self:InvalidateInterruptCache(module)
end

function CastSound:ResolveSoundPath(module, soundKey)
    local key = type(soundKey) == "string" and soundKey ~= "" and soundKey or Data.DEFAULT_CAST_SOUND
    local builtinPath = Data.GetBuiltinSoundPath(key)
    if builtinPath then
        return builtinPath, false
    end
    local adapter = module.adapter
    if adapter and type(adapter.FetchSharedMediaSound) == "function" then
        local sharedPath = adapter:FetchSharedMediaSound(key)
        if type(sharedPath) == "string" and sharedPath ~= "" then
            return sharedPath, false
        end
    end
    return Data.GetFallbackSoundPath(), true
end

function CastSound:BuildSoundCatalog(module)
    local options = {}
    local order = {}
    local seen = {}

    local function Add(key, label)
        if seen[key] then return end
        seen[key] = true
        options[key] = label
        order[#order + 1] = key
    end

    local adapter = module.adapter
    local defaultAvailable = adapter and type(adapter.FetchSharedMediaSound) == "function"
        and adapter:FetchSharedMediaSound(Data.DEFAULT_CAST_SOUND) ~= nil
    if defaultAvailable then
        Add(Data.DEFAULT_CAST_SOUND, Data.DEFAULT_CAST_SOUND)
    else
        Add(Data.DEFAULT_CAST_SOUND, Data.DEFAULT_CAST_SOUND .. "（回退 Bingo）")
    end

    for index = 1, #Data.builtinSoundOrder do
        local key = Data.builtinSoundOrder[index]
        local info = Data.builtinSounds[key]
        if info then
            Add(key, info.label)
        end
    end

    local sharedNames = {}
    if adapter and type(adapter.GetSharedMediaSoundNames) == "function" then
        adapter:GetSharedMediaSoundNames(sharedNames)
    end
    for index = 1, #sharedNames do
        local name = sharedNames[index]
        Add(name, name)
    end

    local profile = module:GetProfile()
    local selected = profile and profile.castSound
    if type(selected) == "string" and selected ~= "" and not seen[selected] then
        Add(selected, selected .. "（回退 Bingo）")
    end

    return options, order
end

function CastSound:StopPreview(module)
    local handle = module.castSoundPreviewHandle
    module.castSoundPreviewHandle = nil
    if handle ~= nil and module.adapter and type(module.adapter.StopCastSoundFile) == "function" then
        module.adapter:StopCastSoundFile(handle)
    end
end

function CastSound:PlayPreview(module, selection)
    local adapter = module.adapter
    if not (adapter and type(adapter.PlayCastSoundFile) == "function") then
        return false
    end
    local profile = module:GetProfile()
    local key = (type(selection) == "string" and selection ~= "") and selection
        or (profile and profile.castSound)
        or Data.DEFAULT_CAST_SOUND
    local path = self:ResolveSoundPath(module, key)
    if not path then
        return false
    end
    self:StopPreview(module)
    local played, handle = adapter:PlayCastSoundFile(path)
    if played then
        module.castSoundPreviewHandle = handle
        return true
    end
    return false
end

function CastSound:OnInterruptSpellCacheEvent(module, event, unit)
    if (event == "PLAYER_SPECIALIZATION_CHANGED" or event == "UNIT_PET") and unit ~= nil then
        local adapter = module.adapter
        if not adapter or adapter:IsSecret(unit) or unit ~= "player" then
            return false
        end
    end
    self:InvalidateInterruptCache(module)
    return true
end

function CastSound:OnInterruptCooldownEvent(module)
    if not module.runtimeActive or not module.interruptEventsActive then
        return false
    end
    local adapter = module.adapter
    if not (adapter and type(adapter.ReadCooldownSignal) == "function") then
        return false
    end
    if module.interruptSpellsDirty then
        self:RefreshInterruptSpells(module)
    end
    local spells = module.knownInterruptSpells
    if not spells or #spells == 0 then
        return false
    end
    local observed = module.interruptCooldownObserved
    for index = 1, #spells do
        local spellID = spells[index]
        local isActive, isOnGCD, isEnabled = adapter:ReadCooldownSignal(spellID)
        local slot = observed[spellID]
        if not slot then
            slot = {}
            observed[spellID] = slot
        end
        slot.isActive = isActive
        slot.isOnGCD = isOnGCD
        slot.isEnabled = isEnabled
    end
    return true
end

function CastSound:IsMutedByInterruptCooldown(module)
    local adapter = module.adapter
    if not (adapter and type(adapter.GetSpellCooldownState) == "function"
        and adapter:SupportsInterruptCooldownCheck()) then
        return false
    end
    if module.interruptSpellsDirty then
        self:RefreshInterruptSpells(module)
    end
    local spells = module.knownInterruptSpells
    if not spells or #spells == 0 then
        return false
    end
    local observed = module.interruptCooldownObserved
    for index = 1, #spells do
        local spellID = spells[index]
        local state = adapter:GetSpellCooldownState(spellID, observed and observed[spellID])
        if state ~= "cooldown" then
            -- Ready or safely-unknown interrupt keeps sound enabled.
            return false
        end
    end
    return true
end

local castTypes = { UNIT_SPELLCAST_START = "cast", UNIT_SPELLCAST_CHANNEL_START = "channel" }

function CastSound:MatchesFilters(profile, adapter, event)
    local kind = castTypes[event]
    if not kind or profile.castSoundTypes[kind] ~= true then return false end

    local instanceType = adapter:GetCastSoundInstanceType()
    if not instanceType or profile.castSoundScope[instanceType] ~= true then return false end

    local class = adapter:GetCastSoundPlayerClass()
    if class and profile.castSoundClasses[class] == false then return false end
    local role = adapter:GetCastSoundPlayerRole()
    if role and profile.castSoundRoles[role] == false then return false end
    return true
end

function CastSound:OnFocusCastStart(module, event, unit, _, _, castBarID)
    if not module.runtimeActive then
        return false
    end
    local profile = module:GetProfile()
    if not (profile and profile.enabled and profile.castSoundEnabled) then
        return false
    end
    local adapter = module.adapter
    if not (adapter and type(adapter.SupportsCastSound) == "function" and adapter:SupportsCastSound()) then
        return false
    end
    if adapter:IsSecret(unit) or unit ~= "focus" then
        return false
    end
    if not adapter:HasFocus() then
        return false
    end

    -- Never read spell name, spellID, castGUID, notInterruptible, or unit GUID.
    local plainBarID
    if castBarID ~= nil and not adapter:IsSecret(castBarID) then
        plainBarID = castBarID
    end
    if plainBarID ~= nil then
        if module.lastCastSoundEvent == event and module.lastCastSoundBarID == plainBarID then
            return false
        end
        module.lastCastSoundEvent = event
        module.lastCastSoundBarID = plainBarID
    else
        self:ResetDedup(module)
    end

    if not self:MatchesFilters(profile, adapter, event) then
        return false
    end
    if profile.castSoundHostileOnly == true and not adapter:IsFocusHostile() then
        return false
    end
    if profile.castSoundMuteOnInterruptCD == true and self:IsMutedByInterruptCooldown(module) then
        return false
    end

    local path = self:ResolveSoundPath(module, profile.castSound)
    if not path then
        return false
    end
    local played = adapter:PlayCastSoundFile(path)
    return played == true
end

ns.FastFocusCastSound = CastSound
