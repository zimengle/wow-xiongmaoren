local _, ns = ...
if not ns.Build.HasModule("PlayerStats") then return end

local Catalog = {}
Catalog.__index = Catalog
ns.PlayerStatsCatalog = Catalog

function Catalog:New(defaultEnabled, defaultProfile)
    return setmetatable({ defaultProfile = defaultProfile, defaultEnabled = defaultEnabled, rows = {}, byID = {}, presets = {} }, self)
end

-- Readers are constructed once, but resolve the client API when the row is read.
function Catalog.Reader(name, ...)
    local args = { ... }
    return function()
        local api = _G[name]
        if api then return api(unpack(args)) end
    end
end

-- Dynamic readers return a label key alongside the value. The catalog label stays fixed for settings.
function Catalog:Add(id, label, group, format, events, read, operation, short, dynamicLabels)
    local row = { id = id, label = label, short = short or label, group = group, format = format, events = {},
        read = read, operation = operation, dynamicLabels = dynamicLabels }
    for event in events:gmatch("%S+") do row.events[#row.events + 1] = event end
    self.rows[#self.rows + 1] = row
    self.byID[id] = row
end

function Catalog:AddBase()
    self:Add("ilvl", "装等", "gear", "level", "PLAYER_AVG_ITEM_LEVEL_UPDATE PLAYER_EQUIPMENT_CHANGED", function()
        if GetAverageItemLevel then return select(2, GetAverageItemLevel()) end
    end)
    self:AddStat("str", "力量", 1)
    self:AddStat("agi", "敏捷", 2)
    self:AddStat("sta", "耐力", 3)
    self:AddStat("int", "智力", 4)
    self:Add("armor", "护甲", "defense", "int", "UNIT_STATS UNIT_RESISTANCES UNIT_AURA PLAYER_EQUIPMENT_CHANGED", function()
        if UnitArmor then return select(2, UnitArmor("player")) end
    end)
    self:Add("dodge", "躲闪", "defense", "pct", "COMBAT_RATING_UPDATE UNIT_STATS UNIT_AURA", self.Reader("GetDodgeChance"))
    self:Add("parry", "招架", "defense", "pct", "COMBAT_RATING_UPDATE UNIT_STATS UNIT_AURA", self.Reader("GetParryChance"))
    self:Add("block", "格挡", "defense", "pct", "COMBAT_RATING_UPDATE UNIT_STATS UNIT_AURA PLAYER_EQUIPMENT_CHANGED", self.Reader("GetBlockChance"))
    self:Add("maxHealth", "最大生命", "defense", "int", "UNIT_MAXHEALTH UNIT_STATS UNIT_AURA PLAYER_EQUIPMENT_CHANGED", self.Reader("UnitHealthMax", "player"), nil, "血量")
    self:Add("maxMana", "最大法力", "heal", "int", "UNIT_MAXPOWER UNIT_STATS UNIT_AURA PLAYER_EQUIPMENT_CHANGED", self.Reader("UnitPowerMax", "player", 0), nil, "蓝量")
end

function Catalog:AddStat(id, label, index)
    self:Add(id, label, "base", "int", "UNIT_STATS", function()
        if UnitStat then return select(2, UnitStat("player", index)) end
    end)
end

local cachedClass
function Catalog.Class()
    if UnitClass then
        local _, class = UnitClass("player")
        if not Catalog.Secret(class) and type(class) == "string" and class ~= "" then
            cachedClass = class
        end
    end
    return cachedClass
end

function Catalog.Secret(value)
    if not issecretvalue then return false end
    local ok, restricted = pcall(issecretvalue, value)
    return not ok or restricted == true
end
