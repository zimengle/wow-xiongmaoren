local addon = LFGEnhanced
local Readable = addon.Filters.Readable
local Who = {}
addon.WhoList = Who

local function HasIncludedClass(selected)
    for _, choice in pairs(selected) do
        if choice == true then return true end
    end
    return false
end

local function KnownClassIDs()
    local ids = {}
    for _, id in ipairs(C_SpecializationInfo.GetAllClassIDs() or {}) do
        local _, token = GetClassInfo(id)
        if token then ids[id] = token end
    end
    return ids
end

local function SearchFilters(native, selected, classTokens)
    local nativeClasses = native and Readable(native.classIDs, "table")
    if not nativeClasses then return end
    local filters = {}
    for key, value in pairs(native) do filters[key] = value end
    local excluded, classIDs = {}, {}
    for _, id in ipairs(nativeClasses) do
        id = Readable(id, "number")
        if not id then return end
        if not excluded[id] then
            excluded[id] = true
            classIDs[#classIDs + 1] = id
        end
    end
    local include = HasIncludedClass(selected)
    -- The native filter takes class exclusions in addition to the search text.
    for id, token in pairs(classTokens) do
        if not excluded[id] and not addon.Filters.PlayerMatchesClasses(token, selected, include) then
            classIDs[#classIDs + 1] = id
        end
    end
    filters.classIDs = classIDs
    return filters
end

local function AttachResultFilter(view)
    local scrollBox = view.page.ScrollBox
    local fullProvider, filteredProvider, applying

    local function FilterResults()
        local hasFilter = next(view.classes) ~= nil
        if not hasFilter and not filteredProvider then return end
        local current = Readable(scrollBox:GetDataProvider(), "table")
        local source = current == filteredProvider and fullProvider or current
        if not source then return end

        local provider = source
        if hasFilter then
            local rows = Readable(source:GetCollection(), "table")
            if not rows then return end
            local matches = {}
            local include = HasIncludedClass(view.classes)
            for _, row in ipairs(rows) do
                local info = Readable(row, "table") and Readable(row.info, "table")
                local class = info and Readable(info.filename, "string")
                if addon.Filters.PlayerMatchesClasses(class, view.classes, include) then
                    matches[#matches + 1] = row
                end
            end
            -- Keep Blizzard's own provider when every loaded row still matches.
            if #matches ~= #rows then provider = CreateDataProvider(matches) end
        end

        fullProvider, filteredProvider = nil, nil
        if provider ~= source then fullProvider, filteredProvider = source, provider end
        if provider == current then return end
        local selection = view.page.selectionBehavior
        local selected = selection and selection:GetFirstSelectedElementData()
        applying = true
        scrollBox:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
        applying = false
        if selected and provider:FindIndex(selected) then selection:SelectElementData(selected) end
    end

    function view.UpdateResults()
        if not view.frame:IsVisible() then return end
        FilterResults()
        view.UpdatePlayerCount()
    end

    -- Apply after Blizzard finishes assigning and laying out a new result batch.
    hooksecurefunc(scrollBox, "SetDataProvider", function()
        if not applying then view.UpdateResults() end
    end)
end

local function WithLevelRange(query, levels)
    local minLevel, maxLevel = levels.minLevel, levels.maxLevel
    if not (minLevel or maxLevel) then return query end
    -- Preserve an explicitly typed level or range, ignoring numbers in quoted names.
    local unquoted = " " .. query:gsub('"[^"]*"', '""') .. " "
    if unquoted:find("%s%d+%s") or unquoted:find("%s%d+%-%d+%s") then return query end
    minLevel = minLevel or 1
    maxLevel = maxLevel or math.max(minLevel, GetMaxPlayerLevel())
    if minLevel > maxLevel then minLevel, maxLevel = maxLevel, minLevel end
    local range = ("%d-%d"):format(minLevel, maxLevel)
    return query == "" and range or query .. " " .. range
end

local function AttachSearch(view)
    local page = view.page
    local classTokens
    local searchScript, enterScript
    local active = false
    local function Search()
        local query = Readable(page.EditBox:GetText(), "string")
        if not query then return end
        local filters = Readable(LFGWhoListFilterUtil.GetWhoFilters(), "table")
        if next(view.classes) then
            classTokens = classTokens or KnownClassIDs()
            filters = SearchFilters(filters, view.classes, classTokens)
        end
        if filters then
            C_FriendList.SendWho(WithLevelRange(query, view.levels), Enum.SocialWhoOrigin.Social, filters)
            page.EditBox:ClearFocus()
        end
    end
    function view:UpdateSearch()
        local hasFilters = next(self.classes) ~= nil or self.levels.minLevel ~= nil or self.levels.maxLevel ~= nil
        local enabled = hasFilters and self.frame:IsVisible()
        if enabled == active then return end
        active = enabled
        if active then
            searchScript, enterScript = page.WhoSearch:GetScript("OnClick"), page.EditBox:GetScript("OnEnterPressed")
            page.WhoSearch:SetScript("OnClick", Search)
            page.EditBox:SetScript("OnEnterPressed", Search)
        else
            if page.WhoSearch:GetScript("OnClick") == Search then page.WhoSearch:SetScript("OnClick", searchScript) end
            if page.EditBox:GetScript("OnEnterPressed") == Search then page.EditBox:SetScript("OnEnterPressed", enterScript) end
        end
    end
end

local function AddColumns(view, makeColumnHeader)
    local page, tray = view.page, view.frame
    local scrollBox = page.ScrollBox
    local header = CreateFrame("Frame", nil, page)
    header:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", 8, -10)
    header:SetPoint("TOPRIGHT", tray, "BOTTOMRIGHT", -24, -10)
    header:SetHeight(30)
    local fill = header:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    local colors = addon.Theme.colors
    if colors.flat then
        fill:SetColorTexture(unpack(colors.headerTop))
    else
        fill:SetAtlas("common-button-list-collapseExpand", false)
        fill:SetVertexColor(unpack(colors.artTint or { .80, .75, .68 }))
    end
    scrollBox:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    scrollBox:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -32, 16)
    if page.WhoFrameTotals then page.WhoFrameTotals:Hide() end
    if page.BarMiddle then
        page.BarMiddle:SetPoint("LEFT", page, "BOTTOMLEFT", 0, 10)
        page.BarMiddle:SetPoint("RIGHT", page, "BOTTOMRIGHT", 0, 10)
    end

    local width, leftInset = 80, 246
    local textWidth = leftInset - 14
    local playerTitle = addon.Locale.Text("Players")
    local players, playersLabel, playersArrow = makeColumnHeader(header, playerTitle, textWidth - 10, false, true)
    players:SetPoint("LEFT", header, "LEFT", 10, 0)
    view.playersHeader, view.playersLabel = players, playersLabel
    local playerCount
    function view.UpdatePlayerCount()
        local count = Readable(scrollBox:GetDataProviderSize(), "number") or 0
        if count == playerCount then return end
        playerCount = count
        playersLabel:SetFormattedText("%s (%d)", playerTitle, count)
    end

    local button, label, arrow = makeColumnHeader(header, addon.Locale.Text("Level"), width)
    button:SetPoint("LEFT", header, "LEFT", leftInset, 0)
    label:ClearAllPoints()
    label:SetPoint("CENTER", button)
    view.levelHeader = button
    local sort = LFGWhoListFilterUtil
    -- Blizzard's default and explicit A–Z use the same native sort values.
    local explicitNameAscending = false
    function view.UpdateSort()
        if not tray:IsVisible() then return end
        local byLevel = sort.sortMode == "level"
        if sort.sortMode ~= "name" or sort.sortOrder ~= 1 then explicitNameAscending = false end
        local byName = sort.sortMode == "name" and (sort.sortOrder == 2 or explicitNameAscending)
        arrow:SetShown(byLevel)
        playersArrow:SetShown(byName)
        if byLevel then arrow:SetDescending(sort.sortOrder == 2) end
        if byName then playersArrow:SetDescending(sort.sortOrder == 2) end
    end
    local function SortWho(mode, order)
        sort.sortMode, sort.sortOrder = mode, order
        C_FriendList.SortWho(mode, order == 1)
    end
    players:SetScript("OnClick", function()
        local nameDescending = sort.sortMode == "name" and sort.sortOrder == 2
        local order = explicitNameAscending and 2 or 1
        explicitNameAscending = not explicitNameAscending and not nameDescending
        SortWho("name", order)
    end)
    button:SetScript("OnClick", function()
        explicitNameAscending = false
        local mode, order = "level", 1
        if sort.sortMode == "level" then
            if sort.sortOrder == 1 then
                order = 2
            else
                mode = "name"
            end
        end
        SortWho(mode, order)
    end)
    hooksecurefunc(C_FriendList, "SortWho", view.UpdateSort)

    -- Keep the level column directly beside the player details on each pooled row.
    local function LayoutRow(row, data)
        if not row.lfgLevelColumn then
            row.lfgLevelColumn = true
            row.Level:ClearAllPoints()
            row.Level:SetPoint("LEFT", row, "LEFT", leftInset, 0)
            row.Level:SetWidth(width)
            row.Level:SetJustifyH("CENTER")
            row.Race:ClearAllPoints()
            row.Race:SetPoint("TOPLEFT", row.Name, "BOTTOMLEFT", 0, -6)
            row.Variable:ClearAllPoints()
            row.Variable:SetPoint("TOPLEFT", row.Race, "BOTTOMLEFT", 0, -6)
            row.Name:SetPoint("RIGHT", row, "LEFT", textWidth, 0)
            row.Class:SetPoint("RIGHT", row, "LEFT", textWidth, 0)
            row.GuildName:SetPoint("RIGHT", row.InviteButton, "LEFT", -8, 0)
        end
        local areaWidth = Readable(row.Variable:GetUnboundedStringWidth(), "number")
        if areaWidth then
            row.Variable:SetWidth(math.max(1, math.min(math.ceil(areaWidth), textWidth - 20)))
        end
        data = Readable(data, "table")
        local info = data and Readable(data.info, "table")
        local level = info and Readable(info.level, "number")
        if level then row.Level:SetText(level) end
    end
    scrollBox:ForEachFrame(LayoutRow)
    ScrollUtil.AddInitializedFrameCallback(scrollBox, function(_, row, data) LayoutRow(row, data) end, view)
    if addon.Gamepad then
        addon.Gamepad:SetNavigationRow(players, "who-sort", 1)
        addon.Gamepad:SetNavigationRow(button, "who-sort", 2)
    end
end

local function Build(page, getClasses, makeClassBar, makeLevelRange, paintClass, makeColumnHeader)
    local colors = addon.Theme.colors
    local tray = CreateFrame("Frame", nil, page)
    tray:SetPoint("TOPLEFT", page, "TOPLEFT", 8, -87)
    tray:SetPoint("TOPRIGHT", page, "TOPRIGHT", -8, -87)
    tray:SetHeight(50)
    local view = { frame = tray, page = page, classes = {}, levels = {}, paintClass = paintClass }
    Who.view = view
    AttachSearch(view)

    local gradient = page:CreateTexture(nil, "ARTWORK")
    gradient:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -25)
    gradient:SetPoint("BOTTOMRIGHT", tray, "BOTTOMRIGHT", 4, 0)
    gradient:SetColorTexture(1, 1, 1, 1)
    gradient:SetGradient("VERTICAL",
        CreateColor(unpack(colors.headerBottom or { .14, .11, .08, 1 })),
        CreateColor(unpack(colors.headerTop or { .24, .195, .14, 1 })))

    -- Keep native rows and scrollbar beneath the added filters and sortable headings.
    AddColumns(view, makeColumnHeader)
    AttachResultFilter(view)
    if page.BackgroundArt then page.BackgroundArt:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", -4, 16) end
    if page.insideFrame then page.insideFrame:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", -5, 18) end

    function view.LayoutTray()
        if not tray:IsVisible() then return end
        local top, editBottom = page:GetTop(), page.EditBox:GetBottom()
        local searchBottom, filterBottom = page.WhoSearch:GetBottom(), page.FilterDropdown:GetBottom()
        if not (top and editBottom and searchBottom and filterBottom) then return end
        local inset = top - math.min(editBottom, searchBottom, filterBottom) + 9
        tray:SetPoint("TOPLEFT", page, "TOPLEFT", 8, -inset)
        tray:SetPoint("TOPRIGHT", page, "TOPRIGHT", -8, -inset)
    end
    page.EditBox:HookScript("OnSizeChanged", view.LayoutTray)

    local reset = CreateFrame("Button", nil, tray, "UIPanelButtonTemplate")
    reset:SetSize(112, 25)
    reset:SetText(addon.Locale.Text("Clear filters"))
    reset:SetWidth(math.max(112, reset:GetFontString():GetUnboundedStringWidth() + 20))
    reset:SetPoint("LEFT", page.FilterDropdown, "RIGHT", 12, 0)
    view.resetButton = reset
    local function FiltersChanged()
        view:UpdateSearch()
        reset:SetShown(next(view.classes) ~= nil or next(view.levels) ~= nil)
    end
    local classes = getClasses()
    local levelRow = makeLevelRange(tray, view.levels, FiltersChanged)
    view.levelRow = levelRow
    view.classButtons = makeClassBar(tray, classes, function()
        FiltersChanged()
        view.UpdateResults()
    end, nil, levelRow, view.classes)
    Who:UpdateClassButtons()
    reset:SetScript("OnClick", function()
        wipe(view.classes)
        wipe(view.levels)
        levelRow.minLevel:SetText("")
        levelRow.maxLevel:SetText("")
        Who:UpdateClassButtons()
        FiltersChanged()
        view.UpdateResults()
    end)
    if addon.Gamepad then
        addon.Gamepad:SetNavigationRow(reset, "who-search", 4)
        addon.Gamepad:SetNavigationRow(levelRow.minLevel, "who-classes", #classes + 1)
        addon.Gamepad:SetNavigationRow(levelRow.maxLevel, "who-classes", #classes + 2)
        addon.Gamepad:QueueRefresh()
    end
    FiltersChanged()
    return view
end

function Who:UpdateClassButtons()
    local view = self.view
    if not view then return end
    for key, button in pairs(view.classButtons) do view.paintClass(button, view.classes[key]) end
end

function Who:Attach(page, getClasses, makeClassBar, makeLevelRange, paintClass, makeColumnHeader)
    if self.page or not page.ScrollBox or not page.EditBox or not page.WhoSearch or not page.FilterDropdown then return end
    self.page = page
    local function Show()
        local view = self.view or Build(page, getClasses, makeClassBar, makeLevelRange, paintClass, makeColumnHeader)
        view.LayoutTray()
        view.UpdateSort()
        view:UpdateSearch()
        view.UpdateResults()
    end
    page:HookScript("OnShow", Show)
    page:HookScript("OnHide", function() if self.view then self.view:UpdateSearch() end end)
    if page:IsVisible() then Show() end
end
