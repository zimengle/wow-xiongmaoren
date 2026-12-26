local addon = LFGEnhanced
local Readable = addon.Filters.Readable
local Data = addon.RaidCompData
local Plan = {}
Plan.__index = Plan
addon.RaidCompPlan = Plan

local classes = { DRUID=true, HUNTER=true, MAGE=true, PALADIN=true,
    PRIEST=true, ROGUE=true, SHAMAN=true, WARLOCK=true, WARRIOR=true }
local MAX_NAME_CHARACTERS, MAX_NAME_BYTES, MAX_NAME_INPUT = 40, 120, 512

-- Labels are plain UI text. Bound scanning and storage without cutting a UTF-8
-- character; discard controls and pipes so names cannot embed WoW text escapes.
local function validName(name)
    name = Readable(name, "string")
    if not name then return nil, false end
    local parts, position, characters, bytes = {}, 1, 0, 0
    local length = math.min(#name, MAX_NAME_INPUT)
    while position <= length and characters < MAX_NAME_CHARACTERS do
        local first = name:byte(position)
        if first < 32 or first == 127 or first == 124 or characters == 0 and first == 32 then
            position = position + 1
        else
            local size = first < 128 and 1 or first >= 194 and first <= 223 and 2
                or first >= 224 and first <= 239 and 3 or first >= 240 and first <= 244 and 4
            if not size then return nil, false end
            if position + size - 1 > length then
                if length < #name then break end
                return nil, false
            end
            for offset = 1, size - 1 do
                local continuation = name:byte(position + offset)
                if continuation < 128 or continuation > 191 then return nil, false end
            end
            local second = size > 1 and name:byte(position + 1)
            if first == 224 and second < 160 or first == 237 and second > 159
                or first == 240 and second < 144 or first == 244 and second > 143 then return nil, false end
            if bytes + size > MAX_NAME_BYTES then break end
            parts[#parts + 1] = name:sub(position, position + size - 1)
            characters, bytes, position = characters + 1, bytes + size, position + size
        end
    end
    local label = table.concat(parts):gsub("%s+$", "")
    return label ~= "" and label or nil, true
end

local function validIndex(index)
    index = Readable(index, "number")
    return index and index >= 1 and index <= 40 and index == math.floor(index)
end

local function validClass(class)
    class = Readable(class, "string")
    return class and classes[class] and class or nil
end

local function validSpec(specID, class)
    specID = Readable(specID, "string")
    local spec = specID and Data.specs[specID]
    return spec and spec.class == class and specID or nil
end

local function normalize(value)
    value = Readable(value, "table")
    local class = value and validClass(value.class)
    if not class then return nil end
    local name = validName(value.name)
    return { class=class, spec=validSpec(value.spec, class), name=name }
end

local function equal(first, second)
    return first == second or first and second
        and first.class == second.class and first.spec == second.spec and first.name == second.name
end

local function replace(model, index, value)
    if equal(model.slots[index], value) then return false end
    model.slots[index] = value
    return true
end

function Plan.New(savedSlots)
    local model = setmetatable({ slots={} }, Plan)
    savedSlots = Readable(savedSlots, "table")
    if savedSlots then
        for index = 1, 40 do model.slots[index] = normalize(savedSlots[index]) end
    end
    return model
end

function Plan:Set(index, specID)
    if not validIndex(index) then return false end
    specID = Readable(specID, "string")
    local spec = specID and Data.specs[specID]
    return spec and self:SetClass(index, spec.class, specID) or false
end

function Plan:SetClass(index, class, specID)
    if not validIndex(index) then return false end
    class = validClass(class)
    if not class then return false end
    specID = Readable(specID)
    if specID ~= nil then
        specID = validSpec(specID, class)
        if not specID then return false end
    end
    local current = normalize(self.slots[index])
    local name = current and current.class == class and current.spec == specID and current.name or nil
    return replace(self, index, { class=class, spec=specID, name=name })
end

function Plan:Rename(index, name)
    if not validIndex(index) then return false end
    local value = normalize(self.slots[index])
    if not value then return false end
    local label, valid = validName(name)
    if not valid then return false end
    value.name = label
    return replace(self, index, value)
end

function Plan:Move(fromIndex, toIndex)
    if not validIndex(fromIndex) or not validIndex(toIndex)
        or fromIndex == toIndex or not self.slots[fromIndex]
        or equal(self.slots[fromIndex], self.slots[toIndex]) then return false end
    self.slots[fromIndex], self.slots[toIndex] = self.slots[toIndex], self.slots[fromIndex]
    return true
end

function Plan:Remove(index)
    if not validIndex(index) then return false end
    return replace(self, index, nil)
end

function Plan:Clear()
    local changed = false
    for index = 1, 40 do
        if self.slots[index] then self.slots[index], changed = nil, true end
    end
    return changed
end

function Plan:Members()
    local members = {}
    for index = 1, 40 do
        local value = normalize(self.slots[index])
        if value then
            value.group, value.index = math.floor((index - 1) / 5) + 1, index
            members[#members + 1] = value
        end
    end
    return members
end

function Plan:Serialize()
    local slots = {}
    for index = 1, 40 do slots[index] = normalize(self.slots[index]) end
    return slots
end
