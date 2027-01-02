local _, ns = ...
if not (ns.Build and ns.Build.GetID and ns.Build.GetID() == "classic-infinite"
    and ns.Build.HasModule("ExtraTools")) then return end

local Compact = { addonName = "ForeverLevelingBiS" }
ns.CompactBisTooltip = Compact

-- v1.22: ns.SpecLabel + PARTS.ClassName. The personal row omits the class.
local ranked, main = {}, {}
local function BuildNames()
    local classes = {
        WARRIOR = { "战士", "武器", "狂怒", "防护" },
        PALADIN = { "圣骑士", "神圣", "防护", "惩戒", "震击骑" },
        HUNTER = { "猎人", "野兽控制", "射击", "生存", "生存（远程）", "生存（近战）", "近战穿插" },
        ROGUE = { "潜行者", "刺杀", "战斗", "敏锐", "战斗毒液", "出血封命" },
        PRIEST = { "牧师", "戒律", "神圣", "暗影" },
        SHAMAN = { "萨满祭司", "元素", "增强", "恢复" },
        MAGE = { "法师", "奥术", "火焰", "冰霜", "奥火", "霜火" },
        WARLOCK = { "术士", "痛苦", "恶魔学识", "毁灭", "火焰烙印" },
        DRUID = { "德鲁伊", "平衡", "恢复", "野性", "野性（猫）", "野性（熊）" },
    }
    local aliases = {
        ["震击骑"]="震击", ["野兽控制"]="兽王", ["战斗毒液"]="毒液", ["出血封命"]="出血",
        ["恶魔学识"]="恶魔", ["火焰烙印"]="烙印", ["野性（猫）"]="猫德", ["野性（熊）"]="熊德",
    }
    local _, player = UnitClass("player")
    for class, names in pairs(classes) do
        for i = 2, #names do
            local label = names[i]
            local short = aliases[label] or label
            ranked[label .. names[1]] = short
            ranked[label .. " PvP" .. names[1]] = short .. " PvP"
            if class == player and short ~= label then
                main[label], main[label .. " PvP"] = short, short .. " PvP"
            end
        end
    end
end

local tips = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
    "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2" }
local title = "|TInterface\\AddOns\\ForeverLevelingBiS\\Media\\Icon:"
local function Readable(text)
    return type(text) == "string" and not (issecretvalue and issecretvalue(text))
end

-- v1.22 joins the rank and share with a fixed-width transparent texture.
-- Match only the complete Chinese best row, keeping both original color runs.
local bestShare = "^(|cff%x%x%x%x%x%x最佳|r)|TInterface\\AddOns\\ForeverLevelingBiS\\Media\\Blank:1:7|t(|cff%x%x%x%x%x%x%d+%%|r)$"

local function Bind(owner, tip, name)
    local prefix, rightPrefix = name .. "TextLeft", name .. "TextRight"
    -- The party/raid and alt sections use identical markup for player names.
    -- Only accept contiguous spec rows under the ranking header or the first
    -- row immediately below the addon's logo and spacer.
    local nextRank
    owner:HookFrameScript(tip, "OnTooltipCleared", function() nextRank = nil end)
    owner:HookSecureFunction(tip, "AddDoubleLine", function(_, frame, left, right)
        local expected = nextRank
        nextRank = nil
        if not Readable(left) then return end
        if left == "|cff888888排名|r" and Readable(right) and right:match("^|cff888888.- · 等级%d+|r$") then
            nextRank = frame:NumLines() + 1
            return
        end
        if not left:find("^|T") or not Readable(right) then return end
        local first, name, last = left:match("^|T[^|]+:0:0:0:0:64:64:5:59:5:59|t |c%x%x%x%x%x%x%x%x()([^|]+)()|r")
        if not name then return end
        local n = frame:NumLines()
        local short
        if expected == n and last + 1 == #left then
            nextRank = n + 1
            short = ranked[name]
            local tag, share = right:match(bestShare)
            if tag then
                local line = _G[rightPrefix .. n]
                local text = line and line:GetText()
                if Readable(text) and text == right then line:SetText(tag .. " " .. share) end
            end
        elseif main[name] and n > 2 then
            local head = _G[prefix .. (n - 2)]
            local text = head and head:GetText()
            if Readable(text) and text:find(title, 1, true) == 1 then short = main[name] end
        end
        if not short then return end
        local line = _G[prefix .. n]
        local text = line and line:GetText()
        if Readable(text) and text == left then
            line:SetText(left:sub(1, first - 1) .. short .. left:sub(last))
        end
    end, "ForeverLevelingBiS:Spec")
end

-- BiS v1.22.1 uses "boxes" for both the warm band and the section frames.
-- Restore each part independently, leaving changes made in the BiS editor intact.
function Compact:Restore()
    local parts, db = self.parts, self.db
    if parts and db.tooltipParts == parts then
        if parts.bars == false then parts.bars = self.previousBars end
        if parts.boxes == false then parts.boxes = self.previousBoxes end
        if self.created and not next(parts) then db.tooltipParts = nil end
    end
    self.db, self.parts, self.created = nil, nil, nil
    self.previousBars, self.previousBoxes = nil, nil
end

function Compact:Sync(owner)
    if self.db or not owner:GetProfile().compactBisTooltip then return end
    local db = _G.ForeverLevelingBiSDB
    if type(_G.ForeverLevelingBiS_API) ~= "table" or type(db) ~= "table" then return end
    local parts = db.tooltipParts
    if parts ~= nil and type(parts) ~= "table" then return end
    self.db = db
    if not parts or parts.bars ~= false or parts.boxes ~= false then
        self.created = not parts
        parts = parts or {}
        self.parts, self.previousBars, self.previousBoxes = parts, parts.bars, parts.boxes
        parts.bars, parts.boxes = false, false
        db.tooltipParts = parts
    end
    if GetLocale() ~= "zhCN" then return end
    if not next(ranked) then BuildNames() end
    for _, name in ipairs(tips) do
        local tip = _G[name]
        if tip and tip.AddDoubleLine and tip.NumLines and tip.HookScript then
            Bind(owner, tip, name)
        end
    end
end
