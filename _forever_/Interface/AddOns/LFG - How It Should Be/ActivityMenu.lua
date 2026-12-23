local addon = LFGEnhanced
local read = addon.Filters.Readable
local metadata, attached = {}, setmetatable({}, { __mode = "k" })
local categoryKeys = { [2] = "Dungeons", [114] = "Raids", [116] = "Quests & Zones",
    [118] = "Battlegrounds", [120] = "Custom" }
local fixedLabels = { Dungeons = true, Raids = true, ["Quests & Zones"] = true,
    Battlegrounds = true, Custom = true, Kalimdor = true, ["Eastern Kingdoms"] = true }

local function InterfaceLabel(description, kind)
    local locale = addon.Locale
    if not locale then return end
    local key = kind == "category" and categoryKeys[read(description:GetData(), "number")]
    if not key then
        local caption = read(MenuUtil.GetElementText(description), "string")
        if caption and fixedLabels[caption] then key = caption end
    end
    return key and locale.Text(key)
end

local function ActivityInfo(id, records)
    if metadata[id] then return metadata[id] end
    if records then
        if records[id] ~= nil then return records[id] or nil end
        records[id] = false
    end
    local info = read(C_LFGList.GetActivityInfoTable(id), "table")
    if not info then return end
    local minimum, maximum = read(info.minLevelSuggestion, "number"), read(info.maxLevelSuggestion, "number")
    local short, full = read(info.shortName, "string"), read(info.fullName, "string")
    if not minimum or not maximum or not (short or full) then return end
    local value = { short = short, full = full, minimum = minimum, maximum = maximum }
    metadata[id] = value
    return value
end

local function Channel(value) return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5) end
local function Color(font, r, g, b)
    if font then
        local red, green, blue = font:GetTextColor()
        red, green, blue = read(red, "number"), read(green, "number"), read(blue, "number")
        if red and green and blue then r, g, b = red, green, blue end
    end
    return ("|cff%02x%02x%02x"):format(Channel(r), Channel(g), Channel(b))
end

local function LevelLabel(description, player, colors, records)
    if description:HasElements() then return end
    local id = read(description:GetData(), "number")
    local caption = read(MenuUtil.GetElementText(description), "string")
    if not id or id <= 0 or id >= math.huge or id % 1 ~= 0 or not caption then return end
    local info = ActivityInfo(id, records)
    if not info or info.minimum <= 0 or info.maximum < info.minimum then return end
    -- Flat group headings also have numeric IDs. Match activity text as well.
    local name = caption:match("^%s*(.-)%s*$")
    if name ~= info.short and name ~= info.full then return end
    local kind = "normal"
    if player and player > 0 then
        if player > info.maximum then kind = "trivial"
        elseif player < info.minimum then kind = "difficult" end
    end
    if not colors[kind] then
        if kind == "trivial" then colors[kind] = Color(LFGActivityEntryTrivial, 0.5, 0.5, 0.5)
        elseif kind == "difficult" then colors[kind] = Color(LFGActivityEntryDifficult, 1, 0.1, 0.1)
        else colors[kind] = Color(LFGActivityEntry, 1, 0.82, 0) end
    end
    local range = info.minimum == info.maximum
        and (LFD_LEVEL_FORMAT_SINGLE or "(%d)"):format(info.minimum)
        or (LFD_LEVEL_FORMAT_RANGE or "(%d - %d)"):format(info.minimum, info.maximum)
    return caption .. "  " .. colors[kind] .. range .. "|r"
end

local function DescriptionRange(description, depth, records)
    if depth > 8 then return end
    if description:HasElements() then
        if not description.EnumerateElementDescriptions then return end
        local minimum, maximum
        for _, child in description:EnumerateElementDescriptions() do
            local low, high = DescriptionRange(child, depth + 1, records)
            if low then
                minimum = math.min(minimum or low, low)
                maximum = math.max(maximum or high, high)
            end
        end
        return minimum, maximum
    end
    local id = read(description:GetData(), "number")
    local caption = read(MenuUtil.GetElementText(description), "string")
    if not id or id <= 0 or id >= math.huge or id % 1 ~= 0 or not caption then return end
    local info = ActivityInfo(id, records)
    local name = caption:match("^%s*(.-)%s*$")
    if not info or name ~= info.short and name ~= info.full then return end
    if info.minimum > 0 and info.minimum < math.huge and info.maximum >= info.minimum and info.maximum < math.huge then
        return info.minimum, info.maximum
    end
    return math.huge, math.huge
end

local function OrderedChoices(slots, records)
    local choices = {}
    for index, slot in ipairs(slots) do
        local description = slot.button.GetElementDescription and slot.button:GetElementDescription()
        local minimum, maximum
        if description then minimum, maximum = DescriptionRange(description, 1, records) end
        if minimum then
            choices[#choices + 1] = { button = slot.button, minimum = minimum, maximum = maximum, order = index }
            slot.choice = true
        end
    end
    if #choices < 2 then return end
    table.sort(choices, function(a, b)
        if a.minimum ~= b.minimum then
            if a.minimum == math.huge then return false end
            if b.minimum == math.huge then return true end
            return a.minimum > b.minimum
        end
        if a.maximum ~= b.maximum then return a.maximum > b.maximum end
        return a.order < b.order
    end)
    local targets, nextChoice, changed = {}, 1, false
    for index, slot in ipairs(slots) do
        local button = slot.button
        if slot.choice then button = choices[nextChoice].button; nextChoice = nextChoice + 1 end
        targets[index] = button
        changed = changed or button ~= slot.button
    end
    if changed then return targets end
end

-- ScrollBox's ordinary data provider contains presentation frames, not native
-- activity/description arrays. Its public Sort event updates the visible view.
local function SortScrollingDungeonRows(menu, records)
    local scroll = menu.ScrollBox
    local provider = scroll.GetDataProvider and scroll:GetDataProvider()
    if not provider or not provider.Enumerate or not provider.Sort
        or provider.HasSortComparator and provider:HasSortComparator() then return end
    local slots = {}
    for _, button in provider:Enumerate() do slots[#slots + 1] = { button = button } end
    local targets = OrderedChoices(slots, records)
    if not targets then return end
    local rank = {}
    for index, button in ipairs(targets) do rank[button] = index end
    -- Supply a temporary comparator; do not change the provider's saved policy.
    provider:Sort(function(a, b) return rank[a] < rank[b] end)
end

-- Reuse native checkbox frames in their existing visual slots. Their secure
-- descriptions, data, callbacks and native selection order remain untouched.
local function SortDungeonRows(menu, rows, records)
    if menu.ScrollBox and menu.ScrollBox:IsShown() then SortScrollingDungeonRows(menu, records); return end
    if #rows < 2 then return end
    local left, top = read(menu:GetLeft(), "number"), read(menu:GetTop(), "number")
    if not left or not top then return end
    local slots = {}
    for _, button in ipairs(rows) do
        local x, y = read(button:GetLeft(), "number"), read(button:GetTop(), "number")
        if not x or not y or button:GetParent() ~= menu then return end
        slots[#slots + 1] = { button = button, x = x - left, y = y - top }
    end
    table.sort(slots, function(a, b)
        if a.x ~= b.x then return a.x < b.x end
        return a.y > b.y
    end)
    local targets = OrderedChoices(slots, records)
    if not targets then return end
    -- Native vertical anchors may refer to a previous row. Pin every slot once
    -- so a moved activity cannot pull a divider, heading or CVar row with it.
    for index, slot in ipairs(slots) do
        local button = targets[index]
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", menu, "TOPLEFT", slot.x, slot.y)
    end
end

-- Work only on controls which native code has already built and shown.
-- Do not modify descriptions, their initializers, scripts or selection state.
local function PaintMenu(menu, player, colors, sortDungeons, kind)
    if not menu:IsShown() then return end
    local width = read(menu:GetWidth(), "number")
    if not width then return end
    local rows, extra, records = {}, 0, {}
    for _, button in ipairs({ menu:GetChildren() }) do
        if button:IsVisible() and button.GetElementDescription then
            rows[#rows + 1] = button
            local font = button.fontString
            local description = button:GetElementDescription()
            local text = font and InterfaceLabel(description, kind)
            if text and font.GetFontObject and addon.Locale then
                local current = font:GetFontObject()
                local localized = addon.Locale.Font(current)
                if localized ~= current then font:SetFontObject(localized) end
            end
            if not text and kind ~= "category" then text = font and LevelLabel(description, player, colors, records) end
            if text and read(font:GetText(), "string") ~= text then
                local previous = read(font:GetWidth(), "number")
                if previous then
                    font:SetTextToFit(text)
                    local current = read(font:GetWidth(), "number")
                    if current then extra = math.max(extra, current - previous) end
                end
            end
        end
    end
    if extra > 0 then
        for _, button in ipairs(rows) do button:SetWidth(button:GetWidth() + extra) end
        -- Native menu clamping handles the added label width at screen edges.
        menu:SetWidth(width + extra)
    end
    if sortDungeons then SortDungeonRows(menu, rows, records) end
end

function addon.AttachActivityLevelLabels(native, enabled, kind)
    if not native then return end
    if attached[native] then return attached[native] end
    local context = {}
    attached[native] = context
    local root, menus = nil, setmetatable({}, { __mode = "k" })
    local function Paint()
        if not root or not enabled() then return end
        local player, colors
        if kind ~= "category" then player, colors = read(UnitLevel("player"), "number"), {} end
        local sortDungeons = kind ~= "category" and addon.BrowseCategory and read(addon.BrowseCategory(), "number") == 2
        for menu in pairs(menus) do PaintMenu(menu, player, colors, sortDungeons, kind) end
    end
    local function SubmenuShown(_, menu)
        if root and Menu.GetManager():GetOpenMenu() == root then
            menus[menu] = true
            Paint()
        end
    end
    native:RegisterCallback("OnMenuOpen", function()
        local menu = Menu.GetManager():GetOpenMenu()
        if not menu or menu:GetOwnerRegion() ~= native or not enabled() then return end
        root = menu
        menus[menu] = true
        EventRegistry:RegisterCallback("MenuProxy.OnShow", SubmenuShown, context)
        Paint()
    end, context)
    native:RegisterCallback("OnUpdate", Paint, context)
    native:RegisterCallback("OnMenuClose", function()
        if not root then return end
        root = nil
        menus = setmetatable({}, { __mode = "k" })
        EventRegistry:UnregisterCallback("MenuProxy.OnShow", context)
    end, context)
    return context
end

-- These native APIs change caption rendering only. Native selected values,
-- descriptions and all action responders remain owned by Blizzard.
local captionOwners = setmetatable({}, { __mode = "k" })
function addon.AttachBrowseDropdownCaptions(browse, enabled)
    local category, activity = browse.CategoryDropdown, browse.ActivityDropdown
    if captionOwners[activity] then return end
    captionOwners[activity] = true
    local locale = addon.Locale
    for _, control in ipairs({ category, activity }) do
        local current = control.Text:GetFontObject()
        local localized = locale.Font(current)
        if localized and localized ~= current then control.Text:SetFontObject(localized) end
    end
    local function CategoryCaption()
        if not enabled() then return end
        local value = read(category:GetValue(), "number")
        local key = value == 0 and "Category" or categoryKeys[value]
        local text = key and locale.Text(key)
        if text and read(category.Text:GetText(), "string") ~= text then category.Text:SetText(text) end
    end
    local function ActivityCaption()
        if not enabled() then return end
        local values = read(activity.selectedValues, "table")
        if not values then return end
        local count = #values
        local text = count == 0 and locale.Text("Filter by activity")
            or count > 1 and locale.Format("%d activities selected", count)
        if text and read(activity.Text:GetText(), "string") ~= text then activity.Text:SetText(text) end
    end
    hooksecurefunc(category, "UpdateText", CategoryCaption)
    hooksecurefunc(activity, "UpdateHeader", ActivityCaption)
    CategoryCaption()
    ActivityCaption()
end

