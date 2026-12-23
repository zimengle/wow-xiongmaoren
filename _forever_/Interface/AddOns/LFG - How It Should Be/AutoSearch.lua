local addonName = ...
local addon = LFGEnhanced
local Readable = addon.Filters.Readable

local selection, displayedSelection, completedSearch, pendingSearch
local selectionChanged, searchFailed = false, false
local nativeBrowse, nativeSearchFinished
local failedRefreshCategory
local retryBrowseSearch
local SEARCH_INTERVAL, SELECTION_SETTLE_TIME = 1, 0.25
local LANGUAGE_KEYS = { "enUS", "koKR", "frFR", "deDE", "zhCN", "zhTW", "esES", "esMX", "ruRU", "ptBR", "itIT" }

local function LanguageSet(values)
    values = Readable(values, "table")
    if not values then return nil end
    local result = {}
    for _, key in ipairs(LANGUAGE_KEYS) do result[key] = Readable(values[key], "boolean") == true end
    return result
end

local function DefaultLanguages()
    return C_LFGList.GetDefaultLanguageSearchFilter and LanguageSet(C_LFGList.GetDefaultLanguageSearchFilter())
end

local function SameLanguages(left, right)
    if not left or not right then return left == right end
    for _, key in ipairs(LANGUAGE_KEYS) do if left[key] ~= right[key] then return false end end
    return true
end

local function ActivitySet(values)
    values = Readable(values, "table")
    if not values then
        return nil
    end
    local activities = {}
    for _, value in ipairs(values) do
        local activityID = Readable(value, "number")
        if not activityID or activityID <= 0 or activityID >= math.huge or activityID % 1 ~= 0 then
            return nil
        end
        activities[activityID] = true
    end
    return activities
end

local function ContainsActivities(activities, selected)
    for id in pairs(selected) do
        if not activities[id] then
            return false
        end
    end
    return true
end

local function SameActivities(left, right)
    return left and right and ContainsActivities(left, right) and ContainsActivities(right, left)
end

local function ChatRestricted()
    return C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

local function CategoryActivities(categoryID)
    if LFGUtil_GetFilteredActivities and not ChatRestricted() then
        return Readable(LFGUtil_GetFilteredActivities(categoryID), "table")
    end
end

local function CoversSelection(search)
    if not selection or not search or search.category ~= selection.category
        or search.explicitLanguages ~= selection.explicitLanguages
        or not SameLanguages(search.languages, selection.languages) then
        return false
    end
    if not next(selection.activities) then
        return search.categoryWide
    end
    return SameActivities(search.activities, selection.activities)
end

function addon.MatchesBrowseActivity(entry)
    local selected = displayedSelection and displayedSelection.activities
    if not selected or not next(selected) then
        return true
    end
    for _, activityID in ipairs(entry.activityIDs or {}) do
        if selected[activityID] then
            return true
        end
    end
    return false
end

function addon.BrowseCategory()
    return selection and selection.category
end

function addon.BrowseResultsCategory()
    return completedSearch and completedSearch.category
end

function addon.HasBrowseSearchFailure()
    return searchFailed or (not nativeSearchFinished and nativeBrowse and nativeBrowse.searchFailed == true) or false
end

function addon.IsBrowseSearching()
    return pendingSearch ~= nil or (not nativeSearchFinished and nativeBrowse and nativeBrowse.searching == true) or false
end

function addon.HasBrowseSearchLanguages()
    if not selection or not selection.languageFilter then return true end
    for _, key in ipairs(LANGUAGE_KEYS) do
        if selection.languageFilter[key] then return true end
    end
    return false
end

function addon.RetryBrowseSearch()
    if retryBrowseSearch then
        retryBrowseSearch()
    end
end

function addon.IsBrowseSearchPending()
    return pendingSearch ~= nil and selection ~= nil and pendingSearch.category == selection.category
end

function addon.NeedsBrowseRefresh()
    return selection and selection.category > 0 and not CoversSelection(pendingSearch)
        and (failedRefreshCategory == selection.category or (selectionChanged and not CoversSelection(completedSearch)))
end

function addon.IsBrowseRefreshQueued()
    return addon.NeedsBrowseRefresh() == true and not addon.IsBrowseSearchPending()
end

local function ResultsIncomplete()
    local readResults = C_LFGList.GetSearchResults or C_LFGList.GetFilteredSearchResults
    local total, results = readResults()
    total = Readable(total, "number")
    results = Readable(results, "table")
    return total == nil or results == nil or total > #results, total, results and #results
end

function addon.AttachAutoSearch(browse, onSelectionChanged, canAutoSearch, getLanguageFilter, activitySource)
    if activitySource == browse.ActivityDropdown then activitySource = nil end
    local activity = activitySource or browse.ActivityDropdown
    local category = browse.CategoryDropdown
    if selection or not activity or not activity.ValueSetSelected or not activity.ValueReset
        or not category or not category.GetValue or not C_LFGList or not C_LFGList.Search then
        return
    end

    -- Blizzard reads these native flags before protected Search calls. Keep
    -- our pending/failure/timeout state private instead of tainting its fields.
    nativeBrowse = browse

    local function SelectedActivities()
        if activitySource and activity.GetSelectedValues then return activity:GetSelectedValues() end
        return activity.selectedValues
    end

    local function ReadSelection()
        local languageFilter = LanguageSet(getLanguageFilter and getLanguageFilter())
        local state = {
            category = Readable(category:GetValue(), "number") or 0,
            activities = ActivitySet(SelectedActivities()) or {},
            languageFilter = languageFilter,
            explicitLanguages = languageFilter ~= nil,
            languages = languageFilter or DefaultLanguages(),
        }
        return state
    end

    local function Notify(kind)
        if addon.SyncBrowseSearchButton then addon.SyncBrowseSearchButton() end
        onSelectionChanged(kind or "results")
    end

    selection = ReadSelection()
    displayedSelection = selection
    local function UpdateSelection()
        local latest = ReadSelection()
        if latest.category ~= selection.category or latest.explicitLanguages ~= selection.explicitLanguages
            or not SameLanguages(latest.languages, selection.languages) then
            selection, displayedSelection = latest, latest
            selectionChanged = true
            Notify("view")
        elseif not SameActivities(latest.activities, selection.activities) then
            selection = latest
            selectionChanged = true
            C_Timer.After(SELECTION_SETTLE_TIME, function()
                if selection == latest then
                    displayedSelection = latest
                    Notify("view")
                end
            end)
        end
    end

    if activitySource then
        hooksecurefunc(activity, "SelectionChanged", UpdateSelection)
    else
        hooksecurefunc(activity, "ValueSetSelected", UpdateSelection)
        hooksecurefunc(activity, "ValueReset", UpdateSelection)
    end
    -- Native category picks reset activities before searching. The existing
    -- activity observer synchronizes that change without hooking SetValue.

    local automaticSearchBlocked, submittingSearch, lastSearchAt, languageEditsPending
    languageEditsPending = selection.languageFilter ~= nil
    selectionChanged = selectionChanged or languageEditsPending
    local earlyBlocked, searchSerial = false, 0
    local function UpdateResultCoverage()
        completedSearch.incomplete, completedSearch.rawTotal, completedSearch.loaded = ResultsIncomplete()
        if failedRefreshCategory == completedSearch.category and CoversSelection(completedSearch) then
            failedRefreshCategory = nil
        end
    end

    hooksecurefunc(C_LFGList, "Search", function(categoryID, filter, preferred, language, crossFaction, advanced, activityIDs)
        if submittingSearch then
            return
        end
        pendingSearch = nil
        nativeSearchFinished = false
        lastSearchAt = GetTime()
        C_Timer.After(SEARCH_INTERVAL, function()
            if addon.SyncBrowseSearchButton then addon.SyncBrowseSearchButton() end
        end)
        if ChatRestricted() or (canaccessvalue and not canaccessvalue(language)) then return end
        local ids = ActivitySet(activityIDs)
        if Readable(categoryID, "number") ~= selection.category or not ids
            or Readable(filter, "number") ~= 0 or Readable(preferred, "number") ~= 0
            or Readable(crossFaction, "boolean") ~= false or Readable(advanced)
            or (language ~= nil and not Readable(language, "table")) then
            return
        end
        pendingSearch = {
            category = categoryID,
            activities = ids,
            languages = LanguageSet(language) or DefaultLanguages(),
            explicitLanguages = language ~= nil,
            categoryWide = SameActivities(ActivitySet(CategoryActivities(categoryID)), ids),
        }
        local attempt = pendingSearch
        if attempt.explicitLanguages ~= selection.explicitLanguages
            or not SameLanguages(attempt.languages, selection.languages) then
            selectionChanged, languageEditsPending = true, true
        else
            languageEditsPending = false
        end
        -- The native handler marks itself busy after Search returns. Settle
        -- our status for a refused/silent request without changing its flags
        -- or sending another protected Search.
        searchSerial = searchSerial + 1
        local serial = searchSerial
        local function FinishNativeFailure()
            if pendingSearch ~= attempt or serial ~= searchSerial then return end
            pendingSearch = nil
            nativeSearchFinished, searchFailed = true, true
            failedRefreshCategory = attempt.category
            Notify("results")
        end
        if earlyBlocked then
            earlyBlocked = false
            C_Timer.After(0, FinishNativeFailure)
        else
            C_Timer.After(5, FinishNativeFailure)
        end
    end)

    local function EndPendingSearch(attempt)
        if pendingSearch == attempt then
            pendingSearch = nil
            nativeSearchFinished, searchFailed = true, true
            failedRefreshCategory = attempt.category
            Notify("results")
        end
    end

    local function TrySearch(force)
        force = force == true
        if (not force and (languageEditsPending or not addon.IsBrowseRefreshQueued() or automaticSearchBlocked))
            or addon.IsBrowseSearching() or selection.category <= 0
            or not addon.HasBrowseSearchLanguages()
            or not canAutoSearch() or InCombatLockdown() or ChatRestricted() then
            return false, addon.Locale.Text("Open live Browse, choose a category and languages, and wait for the current search to finish.")
        end
        local now = GetTime()
        if lastSearchAt and now - lastSearchAt < SEARCH_INTERVAL then
            return false, addon.Locale.Text("Wait a moment between searches.")
        end

        local selected = Readable(SelectedActivities(), "table")
        local selectedSet = ActivitySet(selected)
        if not selectedSet then return false, addon.Locale.Text("No activity information is available for this search.") end
        local categoryWide = not next(selectedSet)
        -- Match the native request: explicit activities stay explicit, and an
        -- empty selection requests the category. Never widen a limited batch.
        local ids = categoryWide and CategoryActivities(selection.category) or selected
        local query = ActivitySet(ids)
        if not query or not next(query) then
            return false, addon.Locale.Text("No activity information is available for this search.")
        end
        local send, argument, effective = C_LFGList.Search, LanguageSet(selection.languageFilter), LanguageSet(selection.languageFilter)
        local attempt = {
            category = selection.category,
            activities = query,
            languages = effective or DefaultLanguages(),
            explicitLanguages = effective ~= nil,
            categoryWide = categoryWide,
            automatic = true,
        }

        -- Protected searches run within a real click. Asynchronous results and
        -- timers only update the display and remember whether a retry is needed.
        pendingSearch = attempt
        searchSerial = searchSerial + 1
        lastSearchAt = now
        nativeSearchFinished, searchFailed = true, false
        if force then automaticSearchBlocked, languageEditsPending = false, false end
        submittingSearch = true
        local ok, result = pcall(send, attempt.category, 0, 0, argument, false, nil, ids)
        submittingSearch = false
        automaticSearchBlocked = automaticSearchBlocked or not ok
        if result == false or automaticSearchBlocked then
            EndPendingSearch(attempt)
        elseif pendingSearch == attempt then
            C_Timer.After(5, function() EndPendingSearch(attempt) end)
            Notify("search")
        end
        C_Timer.After(SEARCH_INTERVAL, function()
            if addon.SyncBrowseSearchButton then addon.SyncBrowseSearchButton() end
        end)
        if result == false or automaticSearchBlocked then return false, addon.Locale.Text("Search failed or was blocked; no background retry was sent.") end
        return true, addon.Locale.Text("Searching: current languages. Wait for the result.")
    end

    function addon.BrowseSearchLanguagesChanged()
        local previous = selection.languages
        local wasExplicit = selection.explicitLanguages
        UpdateSelection()
        if wasExplicit ~= selection.explicitLanguages or not SameLanguages(previous, selection.languages) then
            languageEditsPending = not CoversSelection(pendingSearch) and not CoversSelection(completedSearch)
        end
        Notify("view")
    end
    function addon.HasBrowseLanguageChanges() return languageEditsPending == true end

    retryBrowseSearch = TrySearch
    if activitySource then
        -- Owned picks run inside actual menu input. Native selection mirrors
        -- only notify filters; they never submit an addon search.
        hooksecurefunc(activity, "SelectionPicked", function() UpdateSelection(); TrySearch() end)
    elseif activity.ValueToggleSelected then
        hooksecurefunc(activity, "ValueToggleSelected", function() TrySearch() end)
    end
    if not activitySource and activity.HookScript then
        activity:HookScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then
                addon.RetryBrowseSearch()
            end
        end)
    end

    -- An owned button uses the same native artwork and anchor. Leave Blizzard's
    -- callback and the global Search function intact for standard Browse.
    local stockRefresh = browse.RefreshButton
    if stockRefresh then
        local refresh = CreateFrame("Button", nil, stockRefresh:GetParent())
        refresh:Hide()
        refresh:SetAllPoints(stockRefresh)
        refresh:SetScale(stockRefresh:GetScale())
        refresh:RegisterForClicks("LeftButtonUp")
        refresh:SetMotionScriptsWhileDisabled(true)
        refresh:SetNormalTexture("Interface\\Buttons\\UI-SquareButton-Up")
        refresh:SetPushedTexture("Interface\\Buttons\\UI-SquareButton-Down")
        refresh:SetDisabledTexture("Interface\\Buttons\\UI-SquareButton-Disabled")
        refresh:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        local icon = refresh:CreateTexture(nil, "ARTWORK", nil, 5)
        icon:SetTexture("Interface\\Buttons\\UI-RefreshButton")
        icon:SetSize(16, 16)
        icon:SetPoint("CENTER", refresh, "CENTER", -1, 0)
        refresh:SetScript("OnMouseDown", function() icon:SetPoint("CENTER", refresh, "CENTER", -2, -1) end)
        refresh:SetScript("OnMouseUp", function() icon:SetPoint("CENTER", refresh, "CENTER", -1, 0) end)
        refresh:SetScript("OnEnter", function(self)
            if addon.SyncBrowseSearchButton then addon.SyncBrowseSearchButton() end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(not addon.HasBrowseSearchLanguages() and addon.Locale.Text("Choose at least one search language.")
                or languageEditsPending and addon.Locale.Text("Languages changed. Click Refresh to search with your selection.")
                or LFG_LIST_SEARCH_AGAIN, HIGHLIGHT_FONT_COLOR:GetRGB())
        end)
        local function HideTooltip(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
        refresh:SetScript("OnLeave", HideTooltip)
        refresh:SetScript("OnHide", HideTooltip)
        refresh:SetScript("OnClick", function()
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            UpdateSelection()
            TrySearch(true)
        end)
        addon.BrowseLanguageRefreshButton = refresh
        function addon.SyncBrowseSearchButton()
            local enhanced = canAutoSearch() == true
            if InCombatLockdown() and stockRefresh.IsProtected and stockRefresh:IsProtected() then
                refresh:SetEnabled(false)
                return
            end
            stockRefresh:SetShown(not enhanced)
            refresh:SetShown(enhanced)
            refresh:SetEnabled(enhanced and not addon.IsBrowseSearching()
                and addon.HasBrowseSearchLanguages()
                and (not lastSearchAt or GetTime() - lastSearchAt >= SEARCH_INTERVAL)
                and not InCombatLockdown() and not ChatRestricted())
        end
        stockRefresh:HookScript("OnShow", addon.SyncBrowseSearchButton)
        browse:HookScript("OnShow", addon.SyncBrowseSearchButton)
        browse:HookScript("OnHide", addon.SyncBrowseSearchButton)
        addon.SyncBrowseSearchButton()
    end

    local events = CreateFrame("Frame")
    events:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    events:RegisterEvent("LFG_LIST_SEARCH_FAILED")
    events:RegisterEvent("LFG_LIST_UPDATE_SEARCH_RESULTS")
    events:RegisterEvent("ADDON_ACTION_BLOCKED")
    events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    events:SetScript("OnEvent", function(_, event, owner, action)
        if event == "ADDON_RESTRICTION_STATE_CHANGED" then
            -- Read the settled restriction state after synchronous dispatch.
            C_Timer.After(0, function()
                if addon.SyncBrowseSearchButton then addon.SyncBrowseSearchButton() end
            end)
            return
        end
        if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
            if addon.SyncBrowseSearchButton then addon.SyncBrowseSearchButton() end
            return
        end
        if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
            if submittingSearch then
                automaticSearchBlocked = true
            elseif Readable(owner, "string") == addonName
                and Readable(action, "string") and action:find("Search", 1, true) then
                automaticSearchBlocked = true
                if pendingSearch then
                    EndPendingSearch(pendingSearch)
                else
                    earlyBlocked = true
                    local serial = searchSerial
                    C_Timer.After(0, function()
                        earlyBlocked = false
                        if serial == searchSerial and not pendingSearch and browse.searching then
                            nativeSearchFinished, searchFailed = true, true
                            failedRefreshCategory = selection.category
                            Notify("results")
                        end
                    end)
                end
            end
            return
        end
        if event == "LFG_LIST_UPDATE_SEARCH_RESULTS" then
            if completedSearch and not addon.IsBrowseSearching() and not searchFailed then
                UpdateResultCoverage()
                Notify("results")
            end
            return
        end
        nativeSearchFinished = true
        searchFailed = event == "LFG_LIST_SEARCH_FAILED"
        if searchFailed then
            failedRefreshCategory = pendingSearch and pendingSearch.category or failedRefreshCategory
        else
            completedSearch = pendingSearch
            if completedSearch then
                UpdateResultCoverage()
            end
        end
        pendingSearch = nil
        Notify("results")
    end)
end
