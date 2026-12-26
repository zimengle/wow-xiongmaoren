local addon = LFGEnhanced
local Listing = {}
addon.CreateListing = Listing

local GOLD, INK = { 0.95, 0.81, 0.51 }, { 0.94, 0.89, 0.80 }
local FONT = "LFGHowItShouldBeListingFieldFont"
local CONTROL_FONT = "LFGHowItShouldBeListingControlFont"
local SMALL_FONT = "LFGHowItShouldBeListingSmallFont"
local CATEGORY_FONT = "LFGHowItShouldBeListingCategoryFont"
local RANGE_WIDTH, RANGE_RIGHT_INSET = 74, 12
local CATEGORY_HEIGHT, CATEGORY_GAP, CATEGORY_INSET = 64, 10, 12
local FOOTER_BUTTON_WIDTH, FOOTER_BUTTON_HEIGHT, FOOTER_BOTTOM = 128, 34, 12
local CONTENT_BOTTOM = FOOTER_BUTTON_HEIGHT + FOOTER_BOTTOM + 10
local attached, pending
local styledButtons = setmetatable({}, { __mode = "k" })
local styledPanels = setmetatable({}, { __mode = "k" })
local rowFonts, originalFonts = {}, {}

local mastercraftBanner, mastercraftActive, mastercraftLast, mastercraftGap
local mastercraftArt, mastercraftWidth, mastercraftHeight
local AttachMastercraft

local function AttachPostButtonValidation(frame)
    local validate = frame.UpdatePostButtonEnableState
    if type(validate) ~= "function" then return end
    local button, result, correcting = frame.PostButton, {}, false
    function result:SetEnabled(enabled) self.enabled = enabled end
    -- Reuse native validation with an owned count/result. Never write the
    -- native selection, counter, dirty flag or button errorText.
    local context = setmetatable({ PostButton = result }, { __index = frame })
    hooksecurefunc(frame, "UpdatePostButtonEnableState", function()
        correcting = false
        if not frame:IsVisible() or button.errorText ~= LFG_LIST_TOO_MANY_ACTIVITIES_SELECTED then return end
        if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
        local activities = addon.Filters.Readable(frame.activities, "table")
        if not activities then return end
        local count = 0
        for _, selected in pairs(activities) do
            selected = addon.Filters.Readable(selected, "boolean")
            if selected == nil then return end
            if selected then count = count + 1 end
        end
        if count == addon.Filters.Readable(frame.selectedActivities, "number") then return end
        context.selectedActivities = count
        result.errorText, result.enabled = nil, false
        validate(context)
        correcting = true
        button:SetEnabled(result.enabled)
    end)
    button:HookScript("OnEnter", function()
        if not correcting then return end
        if result.errorText then
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            GameTooltip:SetText(result.errorText, nil, nil, nil, nil, true)
            GameTooltip:Show()
        else
            GameTooltip:Hide()
        end
    end)
end

local function Font(name, source, height)
    if not _G[name] then
        local font = CreateFont(name)
        font:CopyFontObject(source)
        font:SetFontHeight(height)
    end
    return _G[name]
end

local function CanStyle(frame)
    return frame and not (frame.IsForbidden and frame:IsForbidden())
end

local function AttachNoteRefreshFocus(frame)
    local activity = frame.ActivityView
    local edit = activity.Comment and activity.Comment.EditBox
    if not (CanStyle(frame) and CanStyle(activity) and CanStyle(edit))
        or type(GetCurrentKeyBoardFocus) ~= "function"
        or type(frame.UpdateFrameView) ~= "function"
        or type(frame.GetCategorySelection) ~= "function"
        or type(activity.Hide) ~= "function" then return end
    local focusedCategory, justLostCategory, pendingCategory
    local function Usable()
        return CanStyle(frame) and CanStyle(activity) and CanStyle(edit)
    end
    local function Category()
        return addon.Filters.Readable(frame:GetCategorySelection(), "number")
    end
    local function Clear()
        focusedCategory, justLostCategory, pendingCategory = nil, nil, nil
    end
    edit:HookScript("OnEditFocusGained", function()
        if not Usable() then Clear(); return end
        focusedCategory = Category()
        justLostCategory, pendingCategory = nil, nil
    end)
    edit:HookScript("OnEditFocusLost", function()
        if not Usable() then Clear(); return end
        justLostCategory = focusedCategory and not activity:IsShown() and frame:IsVisible()
            and focusedCategory == Category() and focusedCategory or nil
        focusedCategory = nil
    end)
    -- Native UpdateFrameView always calls Hide, even if already hidden.
    -- Replace the handoff on EVERY call so an earlier hide cannot refocus
    -- the note after intervening typing, navigation or another editor.
    hooksecurefunc(activity, "Hide", function()
        if not Usable() then Clear(); return end
        local category = Category()
        pendingCategory = frame:IsVisible() and category
            and (justLostCategory == category
                or focusedCategory == category and edit:HasFocus()) and category or nil
        focusedCategory, justLostCategory = nil, nil
    end)
    hooksecurefunc(frame, "UpdateFrameView", function()
        local category = pendingCategory
        pendingCategory, justLostCategory = nil, nil
        if not category or not Usable() or category ~= Category() or InCombatLockdown()
            or not frame:IsVisible() or not activity:IsVisible()
            or not edit:IsVisible() or not edit:IsEnabled() then return end
        -- This runs synchronously after native hide/show, never on a later
        -- OnShow or timer. Keep another currently focused editor untouched.
        if not GetCurrentKeyBoardFocus() then edit:SetFocus() end
    end)
    frame:HookScript("OnHide", Clear)
    frame.CategoryView:HookScript("OnShow", Clear)
    frame.LockedView:HookScript("OnShow", Clear)
    if edit:HasFocus() then focusedCategory = Category() end
end

local function Label(parent, text)
    local label = parent:CreateFontString(nil, "ARTWORK", FONT)
    label:SetText(text or "")
    label:SetTextColor(unpack(GOLD))
    return label
end

local function StyleText(text, color, font)
    if not text then return end
    text:SetFontObject(font or FONT)
    if color then text:SetTextColor(unpack(color)) end
end

local function StyleButton(button, destructive, category)
    if not CanStyle(button) or styledButtons[button] then return end
    -- Keep native text storage, scripts and categoryID intact. Only the four
    -- category controls receive presentation geometry below.
    styledButtons[button] = addon.StyleNativePanelButton(button, Label, destructive)
    StyleText(button.label, GOLD)
    if category then
        -- The old card artwork would keep ResizeLayoutFrame at its large atlas
        -- height. The new border supplies its compact presentation bounds.
        for _, key in ipairs({ "Icon", "Cover", "HighlightTexture" }) do
            if button[key] then button[key]:SetAlpha(0); button[key]:Hide() end
        end
    end
end

local function StyleCategoryCard(button, skin, width, height)
    if not skin then return end
    if not skin.categoryIcon then
        skin.paper:SetGradient("HORIZONTAL", CreateColor(0.20, 0.155, 0.095, 1), CreateColor(0.11, 0.085, 0.06, 1))
        skin.highlight:SetColorTexture(1, 0.82, 0.42, 0.18)
        skin.label:ClearAllPoints()
        skin.label:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -42, 0)
        skin.label:SetJustifyH("LEFT")

        local icon = button:CreateTexture(nil, "BACKGROUND", nil, 1)
        icon:SetPoint("LEFT", button, "LEFT", 6, 0)
        icon:SetSnapToPixelGrid(false)
        icon:SetTexelSnappingBias(0)
        icon:SetVertexColor(1, 1, 1)
        icon:Hide()
        skin.categoryIcon = icon
        local shade = button:CreateTexture(nil, "BACKGROUND", nil, 2)
        shade:SetColorTexture(1, 1, 1, 1)
        shade:SetGradient("HORIZONTAL", CreateColor(0.10, 0.075, 0.05, 0), CreateColor(0.10, 0.075, 0.05, 0.90))
        skin.categoryShade = shade
        local textShade = button:CreateTexture(nil, "BACKGROUND", nil, 2)
        textShade:SetColorTexture(0.10, 0.075, 0.05, 0.90)
        skin.categoryTextShade = textShade

        local arrow = button:CreateTexture(nil, "ARTWORK")
        local arrowInfo = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("common-dropdown-icon-next")
        if arrowInfo then
            arrow:SetAtlas("common-dropdown-icon-next", true, "TRILINEAR")
            local arrowWidth, arrowHeight = arrow:GetSize()
            local scale = 18 / math.max(1, arrowWidth, arrowHeight)
            arrow:SetSize(arrowWidth * scale, arrowHeight * scale)
        else
            arrow:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up", "CLAMP", "CLAMP", "TRILINEAR")
            arrow:SetSize(22, 22)
        end
        arrow:SetPoint("RIGHT", button, "RIGHT", -18, 0)
        arrow:SetVertexColor(unpack(GOLD))
        arrow:SetSnapToPixelGrid(false)
        arrow:SetTexelSnappingBias(0)
        skin.categoryArrow = arrow
        local function UpdateDecorationState()
            local enabled = button:IsEnabled()
            icon:SetAlpha(enabled and 1 or 0.35)
            arrow:SetAlpha(enabled and 0.90 or 0.25)
        end
        button:HookScript("OnEnable", UpdateDecorationState)
        button:HookScript("OnDisable", UpdateDecorationState)
        UpdateDecorationState()
    end

    local atlas = button.Icon and button.Icon.GetAtlas and addon.Filters.Readable(button.Icon:GetAtlas(), "string")
    local info
    if atlas and C_Texture and C_Texture.GetAtlasInfo then
        local ok, value = pcall(C_Texture.GetAtlasInfo, atlas)
        if ok then info = addon.Filters.Readable(value, "table") end
    end
    local artWidth = info and addon.Filters.Readable(info.width, "number")
    local artHeight = info and addon.Filters.Readable(info.height, "number")
    local available = artWidth and artHeight and artWidth > 0 and artHeight > 0
        and artWidth < math.huge and artHeight < math.huge
    skin.categoryIcon:SetShown(available == true)
    local labelInset = available and math.min(100, math.max(54, width * 0.28)) or 20
    skin.label:SetFontObject(height >= 38 and CATEGORY_FONT or FONT)
    skin.label:SetPoint("TOPLEFT", button, "TOPLEFT", labelInset, 0)
    local shadeInset = math.min(4, height / 4)
    skin.categoryShade:SetPoint("TOPLEFT", button, "TOPLEFT", math.max(4, labelInset - 28), -shadeInset)
    skin.categoryShade:SetPoint("BOTTOMRIGHT", button, "BOTTOMLEFT", labelInset, shadeInset)
    skin.categoryTextShade:SetPoint("TOPLEFT", button, "TOPLEFT", labelInset, -shadeInset)
    skin.categoryTextShade:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -4, shadeInset)
    if not available then return end
    -- These are full-width native button illustrations, not square icons.
    -- Preserve all atlas art and its aspect ratio inside the finished row.
    if skin.categoryAtlas ~= atlas then
        skin.categoryAtlas = atlas
        skin.categoryIcon:SetAtlas(atlas, false, "TRILINEAR")
    end
    local scale = math.min(math.max(1, height - 8) / artHeight, math.max(1, width - 12) / artWidth)
    skin.categoryIcon:SetSize(artWidth * scale, artHeight * scale)
end

local function StylePanel(panel)
    if not CanStyle(panel) or styledPanels[panel] then return end
    styledPanels[panel] = true
    local paper = panel:CreateTexture(nil, "BACKGROUND", nil, -7)
    paper:SetAllPoints()
    paper:SetColorTexture(0.075, 0.059, 0.043, 0.96)
    local border = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    border:SetAllPoints()
    border:EnableMouse(false)
    border:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8 })
    border:SetBackdropBorderColor(0.71, 0.56, 0.33, 0.65)
end

local function FitMastercraftBanner()
    if not mastercraftActive or not mastercraftLast or not mastercraftBanner:IsVisible() then return end
    if InCombatLockdown() then pending = true; return end
    local width, height = mastercraftLast:GetSize()
    if mastercraftWidth ~= width or mastercraftHeight ~= height then
        mastercraftWidth, mastercraftHeight = width, height
        -- The template's full-size atlas art also drives ResizeLayoutFrame.
        -- Give those existing textures explicit bounds inside this one card.
        for _, texture in pairs(mastercraftArt) do texture:SetSize(width, height) end
    end
    if mastercraftBanner:GetWidth() ~= width or mastercraftBanner:GetHeight() ~= height then
        mastercraftBanner:SetSize(width, height)
    end
    local point, relative, relativePoint, x, y = mastercraftBanner:GetPoint(1)
    if mastercraftBanner:GetNumPoints() ~= 1 or point ~= "TOP" or relative ~= mastercraftLast
        or relativePoint ~= "BOTTOM" or x ~= 0 or y ~= -mastercraftGap then
        mastercraftBanner:ClearAllPoints()
        mastercraftBanner:SetPoint("TOP", mastercraftLast, "BOTTOM", 0, -mastercraftGap)
    end
end

local function StyleCategories(categoryView)
    if not attached or not CanStyle(categoryView) then return end
    if InCombatLockdown() then pending = true; return end
    if not categoryView:IsVisible() then return end
    if not mastercraftBanner and AttachMastercraft(categoryView) then return end
    local buttons = {}
    for _, button in ipairs(categoryView.CategoryButtons or {}) do
        StyleButton(button, false, true)
        if button:IsShown() then buttons[#buttons + 1] = button end
    end
    local width = addon.Filters.Readable(categoryView:GetWidth(), "number")
    local height = addon.Filters.Readable(categoryView:GetHeight(), "number")
    if not width or width <= CATEGORY_INSET * 2 then return end
    local scale = addon.Filters.Readable(categoryView:GetEffectiveScale(), "number")
    if not scale or scale <= 0 or scale ~= scale or scale == math.huge then scale = 1 end
    local pixel = PixelUtil.GetNearestPixelSize(0, scale, 1)
    local function Snap(value) return math.floor(value / pixel + 0.5) * pixel end
    local inset = Snap(CATEGORY_INSET)
    local padding = height and math.min(16, math.max(0, height * 0.05)) or 16
    local gap = height and math.min(CATEGORY_GAP, math.max(0, (height - padding * 2) * 0.035)) or CATEGORY_GAP
    gap = Snap(gap)
    local count = #buttons + (mastercraftActive and 1 or 0)
    local rowHeight = height and count > 0
        and math.min(CATEGORY_HEIGHT, math.max(1, (height - padding * 2 - math.max(0, count - 1) * gap) / count))
        or CATEGORY_HEIGHT
    rowHeight = math.max(1, math.floor(rowHeight / pixel)) * pixel
    local stackHeight = count * rowHeight + math.max(0, count - 1) * gap
    local top = Snap(height and math.max(0, (height - stackHeight) / 2) or padding)
    local cardWidth = Snap(width - inset * 2)
    for index, button in ipairs(buttons) do
        local y = -top - (index - 1) * (rowHeight + gap)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", categoryView, "TOPLEFT", inset, y)
        button:SetPoint("TOPRIGHT", categoryView, "TOPRIGHT", -inset, y)
        button:SetHeight(rowHeight)
        local skin = styledButtons[button]
        if skin and skin.border then
            if skin.categoryBorderPixel ~= pixel then
                skin.border:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    edgeSize = 8 })
                skin.border:SetBackdropBorderColor(0.71, 0.56, 0.33, 0.9)
                skin.categoryBorderPixel = pixel
            end
            -- An explicit size on our own border lets native ResizeLayoutFrame
            -- preserve the row's bounds without writing private layout fields.
            skin.border:ClearAllPoints()
            skin.border:SetPoint("CENTER", button, "CENTER")
            skin.border:SetSize(cardWidth, rowHeight)
        end
        StyleCategoryCard(button, skin, cardWidth, rowHeight)
    end
    if mastercraftBanner then
        mastercraftLast, mastercraftGap = buttons[#buttons], gap
        FitMastercraftBanner()
    end
end

AttachMastercraft = function(categoryView)
    local banner, panel = _G.MastercraftLFGBanner, _G.MastercraftLFGPanel
    if not CanStyle(banner) or type(banner.IsObjectType) ~= "function" or not banner:IsObjectType("Button")
        or type(banner.GetPushedTexture) ~= "function" or banner:GetParent() ~= categoryView
        or not CanStyle(panel) or type(panel.IsObjectType) ~= "function" or not panel:IsObjectType("Frame") then return false end
    local art = { banner.Cover, banner:GetPushedTexture(), banner.HighlightTexture }
    -- Validate the complete attachment before changing artwork or adding hooks.
    for index = 1, 3 do
        local texture = art[index]
        if not texture or type(texture.IsObjectType) ~= "function" or not texture:IsObjectType("Texture") then return false end
    end
    mastercraftBanner = banner
    mastercraftArt = art
    for _, texture in pairs(mastercraftArt) do
        texture:ClearAllPoints()
        texture:SetPoint("CENTER", banner, "CENTER")
    end
    local function RefreshLayout()
        if not LFGListingFrame:IsVisible() then return end
        local height = categoryView:GetHeight()
        if addon.UpdateCreateListingSize then addon.UpdateCreateListingSize() end
        -- A changed page size already runs its existing OnSizeChanged layout.
        if categoryView:GetHeight() == height then StyleCategories(categoryView) end
    end
    local function UpdateVisibility()
        local active = banner:IsShown() or panel:IsShown()
        if mastercraftActive == active then return end
        mastercraftActive = active
        RefreshLayout()
    end
    banner:HookScript("OnShow", UpdateVisibility)
    banner:HookScript("OnHide", UpdateVisibility)
    panel:HookScript("OnShow", UpdateVisibility)
    panel:HookScript("OnHide", UpdateVisibility)
    -- Installed only after Mastercraft creates its banner and placement hook.
    -- Fit its geometry after that hook, leaving its handler and artwork intact.
    hooksecurefunc("LFGListingCategorySelection_UpdateCategoryButtons", FitMastercraftBanner)
    UpdateVisibility()
    return true
end

local function StyleRowText(text, range)
    if not text then return end
    local source = addon.Filters.Readable(text:GetFontObject())
    source = originalFonts[source] or source
    local fonts = rowFonts[source]
    text:SetFontObject(fonts and fonts[range and 2 or 1] or (range and SMALL_FONT or CONTROL_FONT))
    text:SetWordWrap(false)
    text:SetMaxLines(1)
    text:SetJustifyV("MIDDLE")
end

local navigationRows, navigationIndex = {}, setmetatable({}, { __mode = "k" })
local navigationLinks = setmetatable({}, { __mode = "k" })
local ignoredContainers = setmetatable({}, { __mode = "k" })
local initialRole, resetNavigation
local roleTooltips = setmetatable({}, { __mode = "k" })

local function NativeNavigationReady()
    return addon.Gamepad and addon.Gamepad:CanUseNativeNavigation()
        and SMART_NAV_INPUT_DIRECTION and SmartNavigation_AddJumpNavigationOverride
end

local function NavigationEnabled(frame)
    return frame and frame:IsVisible() and not (frame.IsForbidden and frame:IsForbidden())
        and (not frame.IsEnabled or frame:IsEnabled())
end

local function IgnoreContainer(frame)
    if NativeNavigationReady() and frame and not ignoredContainers[frame] and SmartNavigation_MarkFrameIgnoredContainerFrame then
        SmartNavigation_MarkFrameIgnoredContainerFrame(frame)
        ignoredContainers[frame] = true
    end
end

local function UpdateDungeonNavigation(activity)
    local frame = LFGListingFrame
    if not attached or not frame or not frame:IsVisible() then return end
    if InCombatLockdown() then pending = true; return end
    if addon.Gamepad then addon.Gamepad:RegisterNativeForm(frame) end
    local rows, index = {}, setmetatable({}, { __mode = "k" })
    local function Row(...)
        local controls = {}
        for i = 1, select("#", ...) do
            local control = select(i, ...)
            if control and control:IsVisible() then controls[#controls + 1] = control end
        end
        if #controls > 0 then
            rows[#rows + 1] = { controls = controls }
            for column, control in ipairs(controls) do index[control] = { row = #rows, column = column } end
        end
        return controls[1]
    end
    if NativeNavigationReady() then IgnoreContainer(frame) end
    Row(LFGParentFramePortrait, LFGParentFrameCloseButton)
    local roles = {}
    local solo = frame.SoloRoleButtons
    for _, key in ipairs({ "Tank", "Healer", "DPS" }) do
        local role = solo and solo[key]
        if role then
            if NativeNavigationReady() then IgnoreContainer(role) end
            if addon.Gamepad then
                addon.Gamepad:RegisterControl(role.CheckButton, key, { nativeAction = true, tooltipFrame = role })
            end
            if role.CheckButton and not roleTooltips[role.CheckButton] then
                roleTooltips[role.CheckButton] = true
                role.CheckButton:HookScript("OnEnter", function()
                    if NativeNavigationReady() then
                        local enter = role:GetScript("OnEnter")
                        if enter then enter(role) end
                    end
                end)
            end
            if NavigationEnabled(role.CheckButton) then roles[#roles + 1] = role.CheckButton end
        end
    end
    local grouped = frame.GroupRoleButtons
    if grouped and grouped:IsVisible() then
        IgnoreContainer(grouped.RoleIcon)
        if NavigationEnabled(grouped.RoleDropdown) then roles[#roles + 1] = grouped.RoleDropdown end
        for _, child in ipairs({ grouped:GetChildren() }) do
            if child ~= grouped.RoleIcon and child ~= grouped.RoleDropdown
                and child.GetScript and child:GetScript("OnClick") and NavigationEnabled(child) then
                roles[#roles + 1] = child
            end
        end
    end
    initialRole = roles[1]
    local friendly = frame.NewPlayerFriendlyButton
    if friendly then
        if NativeNavigationReady() then IgnoreContainer(friendly) end
        if NavigationEnabled(friendly.CheckButton) then roles[#roles + 1] = friendly.CheckButton end
    end
    Row(unpack(roles))
    if frame.CategoryView and frame.CategoryView:IsVisible() then
        for _, category in ipairs(frame.CategoryView.CategoryButtons or {}) do Row(category) end
    elseif activity and activity:IsVisible() then
        local ranges = activity.LevelRangesCheckbox
        if ranges then IgnoreContainer(ranges) end
        Row(activity.PlayStyleDropdown, ranges and ranges.Checkbox)
        local visibleRows = {}
        local scroll = activity.ScrollBox
        if scroll and scroll.EnumerateFrames then
            for _, entry in scroll:EnumerateFrames() do
                local y = addon.Filters.Readable(entry:GetTop(), "number")
                if y and NavigationEnabled(entry.CheckButton) then
                    visibleRows[#visibleRows + 1] = { frame = entry, y = y }
                end
            end
        end
        table.sort(visibleRows, function(a, b) return a.y > b.y end)
        for _, item in ipairs(visibleRows) do
            IgnoreContainer(item.frame.NameButton)
            Row(item.frame.ExpandOrCollapseButton, item.frame.CheckButton)
        end
        Row(activity.Comment and activity.Comment.EditBox)
        Row(activity.VoiceChatDropdown)
    end
    Row(frame.BackButton, frame.PostButton)
    navigationRows, navigationIndex = rows, index
    if resetNavigation and initialRole and addon.Gamepad then
        addon.Gamepad:ResetRootFocus(frame, initialRole)
    end
    if not NativeNavigationReady() then resetNavigation = false; return end
    local directions = SMART_NAV_INPUT_DIRECTION
    local function Link(control, direction, destination)
        destination = destination or true -- Stay in the caption/row at its edge.
        local links = navigationLinks[control]
        if not links then links = {}; navigationLinks[control] = links end
        if links[direction.dirKey] ~= destination then
            SmartNavigation_AddJumpNavigationOverride(control, direction, destination)
            links[direction.dirKey] = destination
        end
    end
    for rowNumber, row in ipairs(rows) do
        for column, control in ipairs(row.controls) do
            local above, below = rows[rowNumber - 1], rows[rowNumber + 1]
            Link(control, directions.LEFT, row.controls[column - 1])
            Link(control, directions.RIGHT, row.controls[column + 1] or (LFGParentFrame and LFGParentFrame.ListingTab))
            Link(control, directions.UP, above and above.controls[1])
            Link(control, directions.DOWN, below and below.controls[1])
        end
    end
    resetNavigation = false
end

function Listing:GetNavigationRows()
    local rows = {}
    for _, row in ipairs(navigationRows) do
        local controls = {}
        for _, control in ipairs(row.controls) do
            if NavigationEnabled(control) then controls[#controls + 1] = control end
        end
        if #controls > 0 then rows[#rows + 1] = { controls = controls } end
    end
    return rows
end
function Listing:GetInitialFocus() return initialRole end

function Listing:GetTutorialBackButton()
    local frame = LFGListingFrame
    if not frame or not frame:IsVisible() or not frame.BackButton or not frame.BackButton:IsVisible()
        or not frame.BackButton:IsEnabled() then return nil end
    local hasActive = C_LFGList and C_LFGList.HasActiveEntryInfo
    if type(hasActive) == "function" and addon.Filters.Readable(hasActive(), "boolean") == false then
        return frame.BackButton
    end
end
function Listing:ResetTutorialCategory()
    if InCombatLockdown() or not self:GetTutorialBackButton() then return false end
    local frame = LFGListingFrame
    if frame.CategoryView and frame.CategoryView:IsVisible() then return true end
    if type(frame.ClearCategorySelection) ~= "function" then return false end
    -- Reset only native category/activity UI, preserving roles and draft text.
    -- This never calls Back's handler, ClearUI, RemoveListing or a post action.
    frame:ClearCategorySelection()
    return frame.CategoryView and frame.CategoryView:IsVisible() == true
end
function Listing:SelectTutorialDefaultCategory()
    local frame = LFGListingFrame
    if InCombatLockdown() or not frame or not frame:IsVisible() then return false end
    if frame.ActivityView and frame.ActivityView:IsVisible() then return true end
    local hasActive = C_LFGList and C_LFGList.HasActiveEntryInfo
    if type(hasActive) ~= "function" or addon.Filters.Readable(hasActive(), "boolean") ~= false
        or not frame.CategoryView or not frame.CategoryView:IsVisible()
        or type(frame.SetCategorySelection) ~= "function" then return false end
    for _, button in ipairs(frame.CategoryView.CategoryButtons or {}) do
        -- Native Dungeons category. Use the existing form setter, never a
        -- simulated button click or a Search/Post/Update action.
        if button.categoryID == 2 and button:IsVisible() and button:IsEnabled() then
            frame:SetCategorySelection(button.categoryID)
            return frame.ActivityView and frame.ActivityView:IsVisible() == true
        end
    end
    return false
end

function Listing:GetTutorialTargets()
    local frame = LFGListingFrame
    if not frame then return {} end
    local function Visible(control) return control and control.IsVisible and control:IsVisible() end
    local activity = frame.ActivityView
    local categories = frame.CategoryView
    local categoryClicks = {}
    for _, button in ipairs(categories and categories.CategoryButtons or {}) do
        if Visible(button) then categoryClicks[#categoryClicks + 1] = button end
    end
    local category = { frame = categoryClicks[1], bounds = categoryClicks, clicks = categoryClicks }
    if #categoryClicks == 0 and Visible(activity) then
        -- The native Back button becomes Delist for an active listing.
        local hasActive = C_LFGList and C_LFGList.HasActiveEntryInfo
        local active = type(hasActive) == "function" and addon.Filters.Readable(hasActive(), "boolean")
        if type(hasActive) == "function" and active == false and Visible(frame.BackButton) and frame.BackButton:IsEnabled() then
            category = { frame = frame.BackButton, bounds = { frame.BackButton }, clicks = { frame.BackButton },
                text = "Back: category choices." }
        else category.reason = "Listing already open." end
    end
    local roleClicks, roleBounds = {}, {}
    local solo, grouped = frame.SoloRoleButtons, frame.GroupRoleButtons
    if Visible(solo) then
        for _, name in ipairs({ "Tank", "Healer", "DPS" }) do
            local role = solo[name]
            if Visible(role) then roleBounds[#roleBounds + 1] = role end
            if role and Visible(role.CheckButton) then
                roleClicks[#roleClicks + 1] = role.CheckButton
                roleBounds[#roleBounds + 1] = role.CheckButton
            end
        end
    elseif Visible(grouped) and Visible(grouped.RoleDropdown) then
        roleClicks[1] = grouped.RoleDropdown
        roleBounds[1] = grouped.RoleDropdown
    end
    local activityClicks = {}
    if activity and activity.ScrollBox and activity.ScrollBox.EnumerateFrames then
        for _, row in activity.ScrollBox:EnumerateFrames() do
            if Visible(row) and Visible(row.CheckButton) then activityClicks[#activityClicks + 1] = row.CheckButton end
        end
    end
    local setupClicks = {}
    if activity then
        for _, name in ipairs({ "PlayStyleDropdown", "ScrollBox" }) do
            if Visible(activity[name]) then setupClicks[#setupClicks + 1] = activity[name] end
        end
        local edit = activity.Comment and activity.Comment.EditBox
        if Visible(edit) then setupClicks[#setupClicks + 1] = edit end
    end
    for _, control in ipairs(activityClicks) do setupClicks[#setupClicks + 1] = control end
    return { category = category,
        roles = { frame = roleBounds[1], bounds = roleBounds, clicks = roleClicks },
        -- Native categories hide/reposition their controls, but share this form.
        -- Measure its fixed bounds so Custom/Quests keep the Dungeons outline.
        setup = { frame = activity, bounds = { activity, frame.PostButton }, clicks = setupClicks },
        playstyle = activity and activity.PlayStyleDropdown,
        activities = { frame = activity and activity.ScrollBox, clicks = activityClicks },
        note = { frame = activity and activity.Comment,
            clicks = { activity and activity.Comment and activity.Comment.EditBox } }, post = frame.PostButton }
end

local function ResetListingNavigation()
    resetNavigation = addon.Gamepad and addon.Gamepad:IsUsingController() == true
    UpdateDungeonNavigation(LFGListingFrame and LFGListingFrame.ActivityView)
end

local function StyleActivityRow(row)
    if InCombatLockdown() then pending = true; return end
    if not CanStyle(row) then return end
    local name, level = row.NameButton and row.NameButton.Name, row.Level
    StyleRowText(name)
    StyleRowText(level, true)
    if level then
        level:SetWidth(RANGE_WIDTH)
        level:SetJustifyH("RIGHT")
        level:SetPoint("RIGHT", row, "RIGHT", -RANGE_RIGHT_INSET, 0)
    end
    local width = addon.Filters.Readable(row:GetWidth(), "number")
    if width and width >= 0 and width < math.huge and name then
        local available = math.max(1, width - RANGE_WIDTH - RANGE_RIGHT_INSET - 58)
        name:SetWidth(available)
        -- Native warning placement follows NameButton, whose width was measured
        -- before our font change. Keep that anchor after the styled visible name.
        local textWidth = addon.Filters.Readable(name:GetUnboundedStringWidth(), "number")
        local buttonWidth = available
        if textWidth and textWidth >= 0 and textWidth < math.huge then
            buttonWidth = math.min(available, textWidth)
        end
        if row.NameButton:GetWidth() ~= buttonWidth then row.NameButton:SetWidth(buttonWidth) end
    end
end

local function StyleFields(activity)
    if InCombatLockdown() then pending = true; return end
    if not CanStyle(activity) or not activity:IsVisible() then return end
    for _, dropdown in ipairs({ activity.PlayStyleDropdown, activity.VoiceChatDropdown }) do
        if dropdown and dropdown.Text then
            StyleText(dropdown.Text, INK, dropdown == activity.PlayStyleDropdown and SMALL_FONT or CONTROL_FONT)
            dropdown.Text:SetWordWrap(false); dropdown.Text:SetMaxLines(1)
        end
    end
    local ranges = activity.LevelRangesCheckbox and activity.LevelRangesCheckbox.Text
    StyleText(ranges, INK, CONTROL_FONT)
    if ranges then
        local textWidth = addon.Filters.Readable(ranges:GetUnboundedStringWidth(), "number")
        ranges:SetWidth(math.ceil(textWidth or 180) + 4)
        ranges:SetWordWrap(false); ranges:SetMaxLines(1); ranges:SetJustifyV("MIDDLE")
    end
    local voice = activity.VoiceChatLabel
    StyleText(voice, GOLD, CONTROL_FONT)
    if voice then
        voice:SetWordWrap(false); voice:SetMaxLines(1); voice:SetJustifyH("LEFT"); voice:SetJustifyV("MIDDLE")
        local width = addon.Filters.Readable(activity:GetWidth(), "number")
        local dropdown = activity.VoiceChatDropdown
        local controlWidth = dropdown and addon.Filters.Readable(dropdown:GetWidth(), "number")
        if width and controlWidth then voice:SetWidth(math.max(1, width - controlWidth - 48)) end
    end
    local comment = activity.Comment
    if comment and comment.EditBox then
        StyleText(comment.EditBox, INK, CONTROL_FONT)
        StyleText(comment.EditBox.Instructions, { 0.55, 0.52, 0.46 }, SMALL_FONT)
    end
end

local function StyleFooter(frame)
    if InCombatLockdown() then pending = true; return end
    -- Inset the two native pages to reserve a taller footer. Their existing
    -- top anchors and native child/scroll layouts remain in charge.
    for _, item in ipairs({ { frame.CategoryView, 8 }, { frame.ActivityView, 7 } }) do
        if CanStyle(item[1]) then
            item[1]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -item[2], CONTENT_BOTTOM)
        end
    end
    for _, item in ipairs({ { frame.BackButton, "BOTTOMLEFT", 21 }, { frame.PostButton, "BOTTOMRIGHT", -21 } }) do
        local button, point, x = unpack(item)
        if CanStyle(button) then
            button:ClearAllPoints()
            button:SetPoint(point, frame, point, x, FOOTER_BOTTOM)
            button:SetSize(FOOTER_BUTTON_WIDTH, FOOTER_BUTTON_HEIGHT)
        end
    end
end

function Listing:GetPreferredHeight(stockHeight, maximum)
    if mastercraftActive then
        return math.max(stockHeight, math.min(stockHeight + CATEGORY_HEIGHT + CATEGORY_GAP, maximum or math.huge))
    end
    return stockHeight
end

function Listing:Refresh()
    if not attached then return end
    StyleFooter(LFGListingFrame)
    StyleCategories(LFGListingFrame.CategoryView)
    StyleFields(LFGListingFrame.ActivityView)
    UpdateDungeonNavigation(LFGListingFrame.ActivityView)
end


function Listing:Attach()
    if attached then return end
    local frame = LFGListingFrame
    local activity = frame and frame.ActivityView
    if not (CanStyle(frame) and activity and frame.CategoryView
        and addon.StyleNativePanelButton) then return end
    if InCombatLockdown() then pending = true; return end

    Font(FONT, GameFontNormal, 14)
    Font(CONTROL_FONT, GameFontNormal, 13)
    Font(SMALL_FONT, GameFontNormal, 12)
    Font(CATEGORY_FONT, GameFontNormal, 16)
    for index, name in ipairs({ "LFGActivityHeader", "LFGActivityEntry", "LFGActivityEntryTrivial", "LFGActivityEntryDifficult" }) do
        local source = _G[name]
        if source then
            local text = Font("LFGHowItShouldBeListingRowFont" .. index, source, 13)
            local range = Font("LFGHowItShouldBeListingRangeFont" .. index, source, 12)
            rowFonts[source] = { text, range }
            originalFonts[text], originalFonts[range] = source, source
        end
    end

    -- Blizzard owns both pages, all control parents, the activity viewport,
    -- initialization, validation, and listing actions.
    local background = frame:CreateTexture(nil, "BACKGROUND", nil, 7)
    background:SetPoint("TOPLEFT", 8, -25)
    background:SetPoint("BOTTOMRIGHT", -8, 8)
    background:SetColorTexture(1, 1, 1, 1)
    background:SetGradient("VERTICAL", CreateColor(0.095, 0.075, 0.058, 1), CreateColor(0.24, 0.195, 0.14, 1))
    if frame.RolesSection then frame.RolesSection:DisableDrawLayer("BACKGROUND") end
    if frame.Inset then
        for _, key in ipairs({ "CustomBG", "Bg", "Border" }) do
            if frame.Inset[key] then frame.Inset[key]:SetAlpha(0) end
        end
    end

    StylePanel(frame.CategoryView)
    StylePanel(activity)
    StylePanel(frame.LockedView)
    StyleButton(frame.PostButton, false)
    StyleButton(frame.BackButton, true)
    StyleFooter(frame)

    StyleFields(activity)

    attached, pending = true, false
    AttachPostButtonValidation(frame)
    AttachNoteRefreshFocus(frame)
    -- Observe native-created category controls after the native function has
    -- assigned their IDs and handlers. Never invoke that initializer ourselves.
    if type(LFGListingCategorySelection_UpdateCategoryButtons) == "function" then
        hooksecurefunc("LFGListingCategorySelection_UpdateCategoryButtons",
            StyleCategories)
    end
    frame.CategoryView:HookScript("OnShow",
        StyleCategories)
    frame.CategoryView:HookScript("OnSizeChanged",
        StyleCategories)
    activity:HookScript("OnShow",
        StyleFields)
    activity:HookScript("OnSizeChanged",
        StyleFields)
    if activity.ScrollBox and activity.ScrollBox.RegisterCallback and BaseScrollBoxEvents then
        activity.ScrollBox:RegisterCallback(BaseScrollBoxEvents.OnLayout, function()
            UpdateDungeonNavigation(activity)
        end, Listing)
    end
    activity:HookScript("OnShow", ResetListingNavigation)
    frame.CategoryView:HookScript("OnShow", ResetListingNavigation)
    ResetListingNavigation()
    -- Native selection refreshes can reuse a row without firing ScrollBox's
    -- initialization event. Apply presentation after either native initializer.
    for _, name in ipairs({ "LFGListingActivityView_InitActivityButton", "LFGListingActivityView_InitActivityGroupButton" }) do
        if type(_G[name]) == "function" then
            hooksecurefunc(name,
                StyleActivityRow)
        end
    end
    StyleCategories(frame.CategoryView)
end


local events = CreateFrame("Frame")
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event)
    if not attached then Listing:Attach()
    elseif event == "PLAYER_REGEN_ENABLED" and pending then
        pending = false
        Listing:Refresh()
    elseif event == "ADDON_LOADED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
        UpdateDungeonNavigation(LFGListingFrame.ActivityView)
    end
end)
Listing:Attach()

