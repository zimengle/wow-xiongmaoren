-- Rollback release 1.9.4: controller behavior restored from 1.9.1.
local addon = LFGEnhanced
local Gamepad = {}
addon.Gamepad = Gamepad
local LT = addon.Locale.Text

local DEFAULTS = {
    up = "PADDUP", down = "PADDDOWN", left = "PADDLEFT", right = "PADDRIGHT",
    confirm = "PAD1", back = "PAD2", shortcut = "PAD3", actions = "PAD4",
    previous = "PADLSHOULDER", next = "PADRSHOULDER",
    pageUp = "PADLTRIGGER", pageDown = "PADRTRIGGER", settings = "PADFORWARD",
}
local DIRECTIONS = { up = { 0, 1 }, down = { 0, -1 }, left = { -1, 0 }, right = { 1, 0 } }
local ACTIONS = { "up", "down", "left", "right", "confirm", "back", "shortcut", "actions",
    "previous", "next", "pageUp", "pageDown", "settings" }
local ACTION_NAMES = { up = "Move up", down = "Move down", left = "Move left", right = "Move right",
    confirm = "Select / edit", back = "Back", shortcut = "Invite / custom message", actions = "Row actions",
    previous = "Previous panel", next = "Next panel", pageUp = "Scroll up", pageDown = "Scroll down", settings = "Controller settings" }
local LABELS = {
    xbox = { PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB",
        PADLTRIGGER = "LT", PADRTRIGGER = "RT", PADFORWARD = "Menu" },
    playstation = { PAD1 = "Cross", PAD2 = "Circle", PAD3 = "Square", PAD4 = "Triangle",
        PADLSHOULDER = "L1", PADRSHOULDER = "R1", PADLTRIGGER = "L2", PADRTRIGGER = "R2", PADFORWARD = "Options" },
}
local BUTTON_NAMES = { PADDUP = "D-pad Up", PADDDOWN = "D-pad Down", PADDLEFT = "D-pad Left", PADDRIGHT = "D-pad Right",
    PADLSTICK = "Left stick click", PADRSTICK = "Right stick click", PADPADDLE1 = "Paddle 1", PADPADDLE2 = "Paddle 2",
    PADPADDLE3 = "Paddle 3", PADPADDLE4 = "Paddle 4", PAD5 = "Extra button 1", PAD6 = "Extra button 2" }
local bindingConflict
local roots, controls = {}, setmetatable({}, { __mode = "k" })
local rootFrames = setmetatable({}, { __mode = "k" })
local input, ring, hints, hintText, active, focus, focusEntry, menuOwner, keyboard, settingsWindow, actionWindow
local held, holdTime, repeatTime, queued, capture, message
local stickAction
local modalReturnRoot, modalRestoreQueued
local usingPad, controllerWheel = false, false
local connected
local function UpdateDevices()
    if C_GamePad and C_GamePad.GetAllDeviceIDs then
        local devices = C_GamePad.GetAllDeviceIDs()
        connected = type(devices) == "table" and next(devices) ~= nil
    end
end
UpdateDevices()
local refreshed = false

local function Combat() return InCombatLockdown and InCombatLockdown() end
local function ReadNumber(value) return addon.Filters.Readable(value, "number") end
local function ReadText(value)
    value = addon.Filters.Readable(value)
    if type(value) == "string" then return value end
    if type(value) == "number" then return tostring(value) end
end
local function Visible(frame) return frame and frame.IsVisible and frame:IsVisible() end
local function Database(create)
    local db = addon.Filters.Readable(LFGEnhancedCharacterDB, "table")
    if not db and create then db = {}; LFGEnhancedCharacterDB = db end
    if not db then return {} end
    if type(db.options) ~= "table" then if not create then return {} end; db.options = {} end
    if type(db.options.gamepad) ~= "table" then if not create then return {} end; db.options.gamepad = {} end
    return db.options.gamepad
end
local function IsChild(frame, parent)
    while frame do
        if frame == parent then return true end
        frame = frame.GetParent and frame:GetParent()
    end
    return false
end
local function InRoot(frame, root)
    root = root.navigationRoot or root
    if IsChild(frame, root.frame) then return true end
    for _, extra in ipairs(root.extra or {}) do if IsChild(frame, extra) then return true end end
    return false
end
local function Enabled(frame)
    if addon.TutorialInputFilter and not addon.TutorialInputFilter(frame) then return false end
    if not Visible(frame) or (frame.IsForbidden and frame:IsForbidden()) then return false end
    local ancestor = frame
    while ancestor do
        if ancestor.IsEnabled and not ancestor:IsEnabled() then return false end
        ancestor = ancestor.GetParent and ancestor:GetParent()
    end
    return true
end
local function Kind(frame, kind) return frame.IsObjectType and frame:IsObjectType(kind) end
local function Row(frame)
    while frame do
        if frame.gamepadPane then return frame end
        local info = controls[frame]
        if info and info.options.logicalRow then return info.options.logicalRow end
        frame = frame.GetParent and frame:GetParent()
    end
end
local function FocusFrame(frame)
    local info = controls[frame]
    local target = info and info.options.focusFrame
    if type(target) == "function" then target = target(frame) end
    return Visible(target) and target or frame
end
-- Insert after FocusFrame, ReadNumber and IsChild are defined in Gamepad.lua.
-- Call only from the actual gamepad event handlers, not focus/refresh/repeat code.
local controllerDispatchDepth = 0

local function LimitedInputAllowed(kind)
    local types = Enum and Enum.LimitedInputType
    return C_LimitedInput and C_LimitedInput.LimitedInputAllowed and types and types[kind] ~= nil
        and addon.Filters.Readable(C_LimitedInput.LimitedInputAllowed(types[kind]), "boolean") == true
end

local function MouseTargets(frame)
    if not frame or not GetMouseFoci then return false end
    local foci = addon.Filters.Readable(GetMouseFoci(), "table")
    local found = false
    -- Mouse foci may include ancestors as well as the receiving control.
    -- Do not assume the target is the first element or click through a
    -- separate overlapping frame.
    for _, value in ipairs(foci or {}) do
        local region = addon.Filters.Readable(value)
        if not region then return false end
        if IsChild(region, frame) then found = true
        elseif not IsChild(frame, region) then return false end
    end
    return found
end

local function DispatchControllerInput(method, ...)
    controllerDispatchDepth = controllerDispatchDepth + 1
    local ok, failure = pcall(method, ...)
    controllerDispatchDepth = controllerDispatchDepth - 1
    if not ok then error(failure, 0) end
    return true
end

function Gamepad:IsControllerDispatch()
    return controllerDispatchDepth > 0
end

function Gamepad:PositionThroughEngine(frame)
    if not frame or not Visible(frame) or Combat() or not SetCursorPosition then return false end
    if MouseTargets(frame) then return true end
    if not LimitedInputAllowed("MouseMove") then return false end
    local bounds = FocusFrame(frame)
    local x, y = bounds:GetCenter()
    x, y = ReadNumber(x), ReadNumber(y)
    local scale = ReadNumber(bounds:GetEffectiveScale())
    if not x or not y or not scale or scale <= 0 then return false end
    -- Match the global cursor's screen coordinates, not the UIParent ring's
    -- normalized coordinates. GetMouseFoci confirms the actual destination.
    DispatchControllerInput(SetCursorPosition, x * scale, y * scale)
    return MouseTargets(frame)
end

local function Position(frame)
    frame = FocusFrame(frame)
    local x, y = frame:GetCenter()
    x, y = ReadNumber(x), ReadNumber(y)
    local frameScale = ReadNumber(frame:GetEffectiveScale())
    local parentScale = ReadNumber(UIParent:GetEffectiveScale())
    if not x or not y or not frameScale or not parentScale or frameScale <= 0 or parentScale <= 0 then return end
    local scale = frameScale / parentScale
    return x * scale, y * scale, scale
end

local function Focusable(frame)
    if not Enabled(frame) then return false end
    local bounds = FocusFrame(frame)
    return ReadNumber(bounds:GetWidth()) ~= nil and ReadNumber(bounds:GetHeight()) ~= nil and Position(frame) ~= nil
end

local propagatedButtons = {}
local bindingOwner, nativeClick, boundTarget, boundKey
local nativePressAt

local function NativeGamepadUI()
    return InputUtil and InputUtil.IsGamepadUIEnabled
        and addon.Filters.Readable(InputUtil.IsGamepadUIEnabled(), "boolean") == true
end

-- Native hover handlers can open/close menus and transfer Blizzard focus.
-- They must be driven by the native input engine, never by our visual focus.
local function NativeControl(frame)
    if not frame then return false end
    local info = controls[frame]
    return frame.OpenMenu ~= nil or frame.GetElementDescription ~= nil
        or info and (info.options.nativeAction or info.options.sidebar or info.options.nativePanelClose) == true
end

function Gamepad:CanUseNativeNavigation()
    if Combat() or not NativeGamepadUI() then return false end
    local restrictions = Enum and Enum.AddOnRestrictionType
    if restrictions and restrictions.Combat ~= nil and C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive
        and addon.Filters.Readable(C_RestrictedActions.IsAddOnRestrictionActive(restrictions.Combat), "boolean") ~= false then
        return false
    end
    return true
end

local function SetPropagation(value)
    if input and input.SetPropagateKeyboardInput and not Combat() then
        input:SetPropagateKeyboardInput(value == true)
    end
end

local function ForwardNativePress(button)
    nativePressAt = GetTime()
    propagatedButtons[button] = true
    SetPropagation(true)
end

local function NativePressIsDispatching()
    return nativePressAt and GetTime() - nativePressAt < 0.1 and IsUsingGamepad
        and addon.Filters.Readable(IsUsingGamepad(), "boolean") == true
end

local function ForgetClosedMenus()
    while menuOwner do
        local dropdown = menuOwner.gamepadOwner or menuOwner
        if Visible(menuOwner.menu) and (not dropdown.IsMenuOpen or dropdown:IsMenuOpen()) then break end
        local closed = menuOwner
        menuOwner = closed.previous
        local owner = closed.gamepadOwner or closed
        if Focusable(owner) then
            Gamepad:SetFocus(owner)
        end
    end
end

function Gamepad:SyncNativeFocus(frame)
    if not self:CanUseNativeNavigation() or not Enabled(frame) or not SmartNavigation
        or not SmartNavigation.GetActiveFrame or not SmartNavigation.GetCurrentButton
        or not SmartNavigation.SetTargetButtonForFrame then return false end
    if not NativeControl(frame) then return false end
    -- Native menus and invitations can own a different panel from the finder.
    -- Use the exported getter instead of guessing or modifying manager state.
    local host = addon.Filters.Readable(SmartNavigation:GetActiveFrame())
    if not host or not IsChild(frame, host) then return false end
    if addon.Filters.Readable(SmartNavigation:GetCurrentButton()) ~= frame then
        SmartNavigation:SetTargetButtonForFrame(host, frame)
    end
    return addon.Filters.Readable(SmartNavigation:GetCurrentButton()) == frame
end

-- A real controller binding clicks an unmodified native Button through
-- Blizzard's SecureActionButtonTemplate. Never invoke native handlers from Lua.
function Gamepad:UpdateNativeBinding(frame)
    if Combat() or not bindingOwner then return false end
    if addon.TutorialInputFilter and not addon.TutorialInputFilter(frame) then frame = nil end
    local info = frame and controls[frame]
    local native = frame and (frame.OpenMenu or info and (info.options.nativeAction or info.options.sidebar or info.options.nativePanelClose)
        or menuOwner and IsChild(frame, menuOwner.menu))
    local target = native and frame or nil
    if info and info.options.sidebar and LFGParentFrame then
        if frame == LFGParentFrame.ListingTab then target = LFGParentFrame.Tab1
        elseif frame == LFGParentFrame.BrowsingTab then target = LFGParentFrame.Tab2
        elseif frame == LFGParentFrame.WhoListingTab then target = LFGParentFrame.Tab3 end
    end
    -- Menu elements select on mouse-down, not Button:Click. In the beta UI
    -- forward their real controller press to Blizzard's selected-control action.
    if target and (not target.Click or NativeGamepadUI() and frame.GetElementDescription) then target = nil end
    local key = target and self:Binding("confirm") or nil
    if target ~= boundTarget or key ~= boundKey then
        nativeClick:SetAttribute("type", target and "click" or nil)
        nativeClick:SetAttribute("clickbutton", target)
        bindingOwner:SetAttribute("confirmkey", key)
        bindingOwner:Execute([[
            self:ClearBindings()
            local key = self:GetAttribute("confirmkey")
            if key then self:SetBindingClick(true, key, self:GetFrameRef("confirm"):GetName(), "LeftButton") end
        ]])
        boundTarget, boundKey = target, key
    end
    return target ~= nil
end

function Gamepad:ResetRootFocus(frame, target)
    local root = rootFrames[frame]
    if not root then return end
    root.lastFocus = target
    if active == root and usingPad and Enabled(target) then self:SetFocus(target) end
end

function Gamepad:IsUsingController() return usingPad == true end


local function Text(frame, text, size)
    local label = frame:CreateFontString(nil, "OVERLAY", size or "GameFontHighlightSmall")
    label:SetText(text or "")
    label:SetJustifyH("LEFT")
    return label
end
local function Panel(width, height, title, name)
    local frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    frame:Hide(); frame:SetSize(width, height); frame:SetPoint("CENTER")
    frame:SetFrameStrata("FULLSCREEN_DIALOG"); frame:SetClampedToScreen(true); frame:EnableMouse(true)
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
    frame:SetBackdropColor(0.075, 0.059, 0.043, 0.98); frame:SetBackdropBorderColor(0.71, 0.56, 0.33, 1)
    local caption = Text(frame, title, "GameFontNormalLarge"); caption:SetPoint("TOPLEFT", 18, -16)
    frame.caption = caption
    if name and type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = name end
    return frame
end
local function Button(parent, text, width, click)
    local button = addon.CreateDarkPanelButton(parent, Text, text)
    button:SetSize(width, 27); button:SetScript("OnClick", click)
    Gamepad:RegisterControl(button, text)
    return button
end

function Gamepad:RegisterControl(frame, label, options)
    local info = controls[frame] or {}
    info.label, info.options = label, options or info.options or {}
    controls[frame] = info
    if not info.mouseWatched then
        info.mouseWatched = true
        frame:HookScript("OnMouseDown", function() self:UseMouse() end)
    end
    if frame.OpenMenu and frame.RegisterCallback and not info.menuWatched then
        info.menuWatched = true
        frame:RegisterCallback("OnMenuClose", function() self:QueueRefresh() end, self)
    end
end

function Gamepad:SetNavigationRow(frame, key, order)
    if not controls[frame] then self:RegisterControl(frame, nil) end
    controls[frame].navigationRow, controls[frame].navigationOrder = key, order
end

function Gamepad:SetNavigationRoute(frame, direction, route)
    if not controls[frame] then self:RegisterControl(frame, nil) end
    local info = controls[frame]
    info.routes = info.routes or {}
    info.routes[direction] = route
end
function Gamepad:FirstAvailable(route)
    local targets = route
    if type(route) == "function" then targets = route() end
    if targets and targets.IsVisible then return Focusable(targets) and targets or nil end
    for _, target in ipairs(targets or {}) do if Focusable(target) then return target end end
end
function Gamepad:FollowRoute(route)
    local target = self:FirstAvailable(route)
    if target then self:SetFocus(target) end
end

function Gamepad:RegisterNativeForm(frame)
    if Combat() then return end
    if self:CanUseNativeNavigation() and SmartNavigation_MarkFrameIgnoredContainerFrame then
        SmartNavigation_MarkFrameIgnoredContainerFrame(frame)
    end
    local function Walk(widget)
        if widget.IsForbidden and widget:IsForbidden() then return end
        if Kind(widget, "EditBox") then
            if not controls[widget] then self:RegisterControl(widget, nil) end
            controls[widget].options.nativeText = true
        elseif Kind(widget, "Button") or widget.OpenMenu then
            if not controls[widget] then self:RegisterControl(widget, nil) end
            controls[widget].options.nativeAction = true
        end
        if widget.GetChildren then for _, child in ipairs({ widget:GetChildren() }) do Walk(child) end end
    end
    Walk(frame)
end

function Gamepad:UseMouse(force)
    if not force and (controllerWheel or self:IsControllerDispatch() or NativePressIsDispatching()) then return end
    self:UpdateNativeBinding(nil)
    self:ClearSidebarFocus()
    usingPad, focus, focusEntry, held, stickAction = false, nil, nil, nil, nil
    for _, root in ipairs(roots) do root.lastFocus = nil end
    if ring then ring:Hide() end
    if hints then hints:Hide() end
    if input then input:SetScript("OnUpdate", nil) end
end

function Gamepad:Label(frame)
    local info = controls[frame]
    local label = info and info.label
    if type(label) == "function" then label = label(frame) end
    label = ReadText(label)
    if label and label ~= "" then return label end
    if frame.entry then return ReadText(frame.entry.name) or "Listing" end
    if frame.GetText then label = ReadText(frame:GetText()) end
    if not label or label == "" then
        for _, region in ipairs({ frame:GetRegions() }) do
            if region.GetText then label = ReadText(region:GetText()); if label and label ~= "" then break end end
        end
    end
    return label and label ~= "" and label or "Control"
end

function Gamepad:Binding(action)
    local bindings = Database(false).bindings
    local value
    if type(bindings) == "table" then value = bindings[action] end
    if value == false then return nil end
    return type(value) == "string" and value or DEFAULTS[action]
end
function Gamepad:Resolve(button)
    for _, action in ipairs(ACTIONS) do if self:Binding(action) == button then return action end end
end
function Gamepad:Style()
    local style = Database(false).style
    if LABELS[style] then return style end
    if C_GamePad and C_GamePad.GetDeviceMappedState then
        local state = C_GamePad.GetDeviceMappedState()
        local label = state and addon.Filters.Readable(state.labelStyle, "string")
        if label and (label:lower():find("playstation", 1, true) or label:lower():match("^ps")) then return "playstation" end
    end
    return "xbox"
end
function Gamepad:Prompt(action)
    local binding = self:Binding(action)
    if not binding then return LT("Unbound") end
    return LT(LABELS[self:Style()][binding] or binding:gsub("^PADD", "D-pad "):gsub("^PAD", ""))
end
function Gamepad:Available()
    return C_GamePad and C_GamePad.IsEnabled and C_GamePad.IsEnabled()
        and connected ~= false and input and input.EnableGamePadButton and Database(false).enabled ~= false and not Combat()
end

function Gamepad:UpdateHints()
    if not hints or not active then return end
    local label = focus and self:Label(focus) or active.label
    hintText:SetText((message or label) .. "\n" .. addon.Locale.Format("D-pad / stick Move  |  %s Select  |  %s Back  |  %s/%s Panels  |  %s Actions",
        self:Prompt("confirm"), self:Prompt("back"), self:Prompt("previous"), self:Prompt("next"), self:Prompt("actions")))
end
local function PaintFocus()
    if not Visible(focus) then ring:Hide(); return end
    -- The overlay remains independent of native protected controls.
    local highlight = FocusFrame(focus)
    local x, y, scale = Position(focus)
    local width, height = ReadNumber(highlight:GetWidth()), ReadNumber(highlight:GetHeight())
    if not x or not width or not height then ring:Hide(); return end
    local strong = Row(focus) == nil
    local padding = strong and 8 or 4
    ring:ClearAllPoints(); ring:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    ring:SetSize(width * scale + padding, height * scale + padding)
    ring:SetBackdropBorderColor(1, strong and 0.9 or 0.84, strong and 0.35 or 0.3, 1)
    for _, stroke in ipairs(ring.strokes) do stroke:SetShown(strong) end
    ring:SetShown(usingPad)
end

function Gamepad:SetFocus(frame)
    if Combat() then focus, focusEntry = nil, nil; ring:Hide(); return end
    if frame then
        if not Focusable(frame) then
            if frame == focus then ring:Hide() end
            return
        end
    end
    if frame then self:ObserveSidebarFocus(frame) end
    if frame and active and not menuOwner and (active.navigationRoot or active.isNavigationRoot) then
        local shared = active.navigationRoot or active
        active = shared
        for _, root in ipairs(roots) do
            if root.navigationRoot == shared and IsChild(frame, root.frame) then active = root; break end
        end
    end
    if focus and focus ~= frame then
        local info = controls[focus]
        if info and info.options.onLeave then info.options.onLeave(focus) end
        local leave = not NativeControl(focus) and not focus.entry and focus.GetScript and focus:GetScript("OnLeave")
        if leave then leave(focus) end
        local tooltipFrame = info and info.options.tooltipFrame
        local hideTooltip = tooltipFrame and tooltipFrame:GetScript("OnLeave")
        if hideTooltip then hideTooltip(tooltipFrame) end
    end
    focus, focusEntry = frame, frame and Row(frame) and Row(frame).entry
    if not frame then ring:Hide(); return end
    local menuScroll = menuOwner and menuOwner.menu and menuOwner.menu.ScrollBox
    if Visible(menuScroll) and menuScroll.ScrollToElementData then
        menuScroll:ScrollToElementData(frame, ScrollBoxConstants and ScrollBoxConstants.AlignNearest, 0, true)
    end
    local ancestor = frame:GetParent()
    while ancestor and not menuScroll do
        if Kind(ancestor, "ScrollFrame") and frame.GetTop and ancestor.GetTop then
            local top, bottom = ReadNumber(frame:GetTop()), ReadNumber(frame:GetBottom())
            local viewportTop, viewportBottom = ReadNumber(ancestor:GetTop()), ReadNumber(ancestor:GetBottom())
            local offset, maximum = ReadNumber(ancestor:GetVerticalScroll()), ReadNumber(ancestor:GetVerticalScrollRange())
            local frameScale, ancestorScale = ReadNumber(frame:GetEffectiveScale()), ReadNumber(ancestor:GetEffectiveScale())
            if top and bottom and viewportTop and viewportBottom and offset and maximum
                and frameScale and ancestorScale and ancestorScale > 0 then
                local scale = frameScale / ancestorScale
                if top * scale > viewportTop then offset = offset - (top * scale - viewportTop)
                elseif bottom * scale < viewportBottom then offset = offset + viewportBottom - bottom * scale end
                ancestor:SetVerticalScroll(math.max(0, math.min(maximum, offset)))
            end
            break
        end
        ancestor = ancestor:GetParent()
    end
    if active then
        active.lastFocus = frame
        if active.navigationRoot then active.navigationRoot.lastFocus = frame end
    end
    PaintFocus()
    self:UpdateNativeBinding(frame)
    local info = controls[frame]
    local nativeFocused = self:SyncNativeFocus(frame)
    if info and info.options.onEnter and not nativeFocused then info.options.onEnter(frame) end
    local enter = not NativeControl(frame) and not frame.entry and frame.GetScript and frame:GetScript("OnEnter")
    if enter and not nativeFocused then enter(frame) end
    local tooltipFrame = info and info.options.tooltipFrame
    local showTooltip = tooltipFrame and tooltipFrame:GetScript("OnEnter")
    if showTooltip then showTooltip(tooltipFrame) end
    message = nil; self:UpdateHints()
end

local function WithinClip(frame)
    local row = Row(frame)
    if row and row.gamepadPane.GamepadRowVisible then return row.gamepadPane:GamepadRowVisible(row) end
    return true
end
function Gamepad:Targets()
    if active and active.navigationRows and not menuOwner then
        local targets = {}
        for _, row in ipairs(active.navigationRows()) do
            for _, target in ipairs(row.controls) do
                if Focusable(target) then targets[#targets + 1] = target end
            end
        end
        return targets
    end
    local targets, seen, xs, ys = {}, {}, {}, {}
    local scope = active and (active.navigationRoot or active)
    local function Walk(frame)
        if seen[frame] or not Visible(frame) or (frame.IsForbidden and frame:IsForbidden()) then return end
        local root = rootFrames[frame]
        if not menuOwner and root and root ~= scope and (root.navigationRoot or root) ~= scope then return end
        seen[frame] = true
        local info = controls[frame]
        local clickable = frame.GetScript and frame:GetScript("OnClick")
        if Enabled(frame) and WithinClip(frame) and not (info and (info.options.skip or info.options.sidebar))
            and (Kind(frame, "EditBox") or Kind(frame, "Slider") or clickable or frame.OpenMenu or info and info.options.navigationOnly) then
            local bounds = FocusFrame(frame)
            local width, height = ReadNumber(bounds:GetWidth()), ReadNumber(bounds:GetHeight())
            if width and height and width > 2 and height > 2 then
                local x, y = Position(frame)
                if x then
                    targets[#targets + 1] = frame
                    xs[frame], ys[frame] = x, y
                end
            end
            if not info then self:RegisterControl(frame, nil) end
        end
        if frame.GetChildren then for _, child in ipairs({ frame:GetChildren() }) do Walk(child) end end
    end
    if menuOwner and menuOwner.menu and Visible(menuOwner.menu) then
        Walk(menuOwner.menu)
    elseif scope then
        Walk(scope.frame)
        for _, extra in ipairs(scope.extra or {}) do Walk(extra) end
    end
    if menuOwner then
        local elements = {}
        for _, target in ipairs(targets) do
            if target.GetElementDescription and target:GetElementDescription() then elements[#elements + 1] = target end
        end
        if #elements > 0 then targets = elements end
    end
    table.sort(targets, function(a, b)
        local ax, ay, bx, by = xs[a], ys[a], xs[b], ys[b]
        if math.abs(ay - by) > 3 then return ay > by end
        return ax < bx
    end)
    return targets
end

function Gamepad:RegisterRoot(frame, label, priority, back, initial, condition)
    local root = { frame = frame, label = label, priority = priority or 10, back = back, initial = initial, condition = condition }
    roots[#roots + 1] = root
    rootFrames[frame] = root
    frame:HookScript("OnShow", function() self:Refresh() end)
    frame:HookScript("OnHide", function() self:Refresh() end)
    frame:HookScript("OnMouseDown", function() self:UseMouse() end)
    self:QueueRefresh()
    return root
end
function Gamepad:Stop()
    self:UpdateNativeBinding(nil)
    if Combat() then boundTarget, boundKey = nil, nil end
    if capture then message = LT("Rebinding cancelled.") end
    if bindingConflict and bindingConflict:IsShown() then bindingConflict:Hide() end
    active, held, capture, menuOwner = nil, nil, nil, nil
    modalReturnRoot = nil
    stickAction = nil
    if keyboard and keyboard:IsShown() then keyboard:Hide() end
    if input then input:SetScript("OnUpdate", nil); input:Hide() end
    if ring then ring:Hide() end
    if hints then hints:Hide() end
    focus, focusEntry = nil, nil
end
function Gamepad:Refresh(preferred)
    if refreshed then return end
    refreshed = true
    ForgetClosedMenus()
    self:UpdateSidebar()
    if not self:Available() or (GameMenuFrame and Visible(GameMenuFrame)) then
        self:Stop(); refreshed = false; return
    end
    if keyboard and Visible(keyboard) and not Enabled(keyboard.edit) then keyboard:Hide() end
    local candidates = {}
    for _, root in ipairs(roots) do
        if Visible(root.frame) and (not root.condition or root.condition()) then candidates[#candidates + 1] = root end
    end
    table.sort(candidates, function(a, b) return a.priority > b.priority end)
    local root = candidates[1]
    if modalReturnRoot and root and root.priority < 60 then
        preferred = modalReturnRoot
    end
    -- Shoulder navigation is allowed among regular panels, never out of a modal.
    if preferred and Visible(preferred.frame) and (not preferred.condition or preferred.condition())
        and root and root.priority < 60 then root = preferred end
    if not root then
        local returning = modalReturnRoot
        self:Stop()
        if returning then
            -- Native tab transitions can hide one page before showing another.
            modalReturnRoot = returning
            C_Timer.After(0, function()
                if not active and modalReturnRoot == returning then modalReturnRoot = nil end
            end)
        end
        refreshed = false; return
    end
    if root.nativeInput and not root.managedInput then
        -- Native forms and invitations retain their real controller/cursor
        -- input. Our receiver must not synthesize their selection callbacks.
        local returnRoot = modalReturnRoot or active
        if returnRoot and returnRoot.priority >= 60 then returnRoot = nil end
        self:Stop()
        modalReturnRoot = returnRoot
        refreshed = false
        return
    end
    local changed = root ~= active
    if changed and root.priority >= 60 and active and active.priority < 60 then
        modalReturnRoot = active
    elseif root.priority < 60 and modalReturnRoot and not modalRestoreQueued then
        -- Invite dismissal can restore several ordinary panels in one event.
        -- Keep the return target through that burst, then release it next tick.
        modalRestoreQueued = true
        local returning = modalReturnRoot
        C_Timer.After(0, function()
            modalRestoreQueued = false
            if modalReturnRoot == returning and (not active or active.priority < 60) then modalReturnRoot = nil end
        end)
    end
    active = root; input:Show(); hints:Show()
    input:SetFrameLevel(math.max(1, root.frame:GetFrameLevel() + 100))
    if changed then held = nil; menuOwner = nil end
    if not usingPad then ring:Hide(); hints:Hide(); refreshed = false; return end
    local row = Row(focus)
    if not changed and row and focusEntry and row.entry ~= focusEntry then
        local actionKey
        for _, key in ipairs({ "request", "invite", "noteIcon", "deleteWhisper", "newPlayerFriendlyIcon" }) do
            if row[key] == focus then actionKey = key; break end
        end
        local current = row.gamepadPane:GamepadMoveRow(focusEntry, 0)
        if current then
            local action = actionKey and current[actionKey]
            self:SetFocus(Focusable(action) and action or current)
        else
            root.lastFocus = nil
            if root.navigationRoot then root.navigationRoot.lastFocus = nil end
            focus, focusEntry = nil, nil
        end
    end
    local inMenu = menuOwner and Visible(menuOwner.menu) and IsChild(focus, menuOwner.menu)
    if changed or not Focusable(focus) or (not inMenu and not InRoot(focus, root)) then
        local initial = type(root.initial) == "function" and root.initial() or root.initial
        local targets = self:Targets()
        self:SetFocus(Focusable(root.lastFocus) and root.lastFocus or Focusable(initial) and initial or targets[1])
    end
    PaintFocus(); self:UpdateHints(); refreshed = false
end
function Gamepad:QueueRefresh()
    if queued or not self:Available() then return end
    queued = true
    C_Timer.After(0, function() queued = false; self:Refresh(active) end)
end

function Gamepad:NavigationRows(targets)
    if active and active.navigationRows and not menuOwner then return active.navigationRows() end
    local rows, named = {}, {}
    for _, target in ipairs(targets) do
        local info = controls[target]
        local key = not menuOwner and info and info.navigationRow
        local anchor = Row(target) or target
        local x, y = Position(anchor)
        if x then
            local row = key and named[key]
            if not row and not key then
                for _, candidate in ipairs(rows) do
                    if not candidate.key and math.abs(candidate.y - y) <= 9 then row = candidate; break end
                end
            end
            if not row then
                row = { key = key, y = y, totalY = 0, controls = {} }
                rows[#rows + 1] = row
                if key then named[key] = row end
            end
            row.controls[#row.controls + 1] = target
            row.totalY = row.totalY + y
            row.y = row.totalY / #row.controls
        end
    end
    table.sort(rows, function(a, b) return a.y > b.y end)
    for _, row in ipairs(rows) do
        table.sort(row.controls, function(a, b)
            local ai, bi = controls[a], controls[b]
            local ao, bo = ai and ai.navigationOrder, bi and bi.navigationOrder
            if row.key and ao and bo and ao ~= bo then return ao < bo end
            local ar, br = Row(a), Row(b)
            if ar and br then
                if ar ~= br then
                    local ax, bx = Position(ar), Position(br)
                    return ax and (not bx or ax < bx) or false
                end
                if a == ar then return b ~= br end
                if b == br then return false end
            end
            local ax = Position(a); local bx = Position(b)
            return ax and (not bx or ax < bx) or false
        end)
    end
    return rows
end

-- Insert after Gamepad:NavigationRows and before Gamepad:Move.
-- All state belongs to this addon; native tab scripts are never invoked here.
local sidebar

function Gamepad:SidebarNativeTargets(page)
    if page.root.frame == LFGListingFrame and addon.CreateListing and addon.CreateListing.GetNavigationRows then
        local result = {}
        for _, row in ipairs(addon.CreateListing:GetNavigationRows()) do
            for _, control in ipairs(row.controls) do result[#result + 1] = control end
        end
        return result
    end
    local targets, seen = {}, {}
    local function Walk(frame)
        if seen[frame] or not Visible(frame) or frame.IsForbidden and frame:IsForbidden() then return end
        seen[frame] = true
        local info = controls[frame]
        local script = frame.GetScript and (frame:GetScript("OnClick") or frame:GetScript("OnMouseDown"))
        if not (info and info.options.sidebar) and Enabled(frame)
            and (Kind(frame, "Button") or Kind(frame, "EditBox") or Kind(frame, "Slider") or frame.OpenMenu or script) then
            if Position(frame) then targets[#targets + 1] = frame end
        end
        if frame.GetChildren then for _, child in ipairs({ frame:GetChildren() }) do Walk(child) end end
    end
    Walk(page.root.frame)
    table.sort(targets, function(a, b)
        local ax, ay = Position(a); local bx, by = Position(b)
        if math.abs(ay - by) > 3 then return ay > by end
        return ax < bx
    end)
    return targets
end

local function SidebarTargets(page)
    if page.root.nativeInput or page.root.managedInput then return Gamepad:SidebarNativeTargets(page) end
    local previous = active
    active = page.root
    local targets = Gamepad:Targets()
    active = previous
    return targets
end

local function SidebarPage()
    if not sidebar then return end
    for _, page in ipairs(sidebar.pages) do
        if Visible(page.root.frame) and (not page.root.condition or page.root.condition()) then return page end
    end
end

local function SidebarIndex(frame)
    if sidebar then
        for i, tab in ipairs(sidebar.tabs) do if frame == tab then return i end end
    end
end

local function SidebarUsable(frame)
    return frame and Focusable(frame) and not SidebarIndex(frame)
end

function Gamepad:RegisterSidebar(tabs, pages)
    sidebar = { tabs = tabs, pages = pages }
    for i, tab in ipairs(tabs) do
        self:RegisterControl(tab, ({ "Create listing", "Browse groups", "Who" })[i], { sidebar = true })
    end
    for _, page in ipairs(pages) do
        page.root.sidebar = sidebar
        page.root.extra = page.root.extra or {}
        for _, tab in ipairs(tabs) do
            local found
            for _, extra in ipairs(page.root.extra) do if extra == tab then found = true; break end end
            if not found then page.root.extra[#page.root.extra + 1] = tab end
        end
    end
    self:UpdateSidebar()
end

function Gamepad:SidebarDefault(page)
    if page.root.frame == LFGListingFrame and addon.CreateListing and addon.CreateListing.GetInitialFocus then
        local initial = addon.CreateListing:GetInitialFocus()
        if initial then return initial end
    end
    local initial = type(page.root.initial) == "function" and page.root.initial() or page.root.initial
    if SidebarUsable(initial) then return initial end
    local targets = SidebarTargets(page)
    for _, target in ipairs(targets) do
        if SidebarUsable(target) and IsChild(target, page.root.frame) then return target end
    end
    for _, target in ipairs(targets) do if SidebarUsable(target) then return target end end
end

local function SidebarReturn(page)
    local origin = sidebar.origin
    if origin and origin.page == page and SidebarUsable(origin.frame)
        and (not origin.entry or Row(origin.frame) and Row(origin.frame).entry == origin.entry) then return origin.frame end
    return Gamepad:SidebarDefault(page)
end

-- Called on ordinary/native focus changes. Pure reads except the documented
-- static SmartNavigation overrides applied by UpdateSidebar.
function Gamepad:GetSidebarReturnTarget()
    local page = SidebarPage()
    return page and SidebarReturn(page)
end

function Gamepad:ObserveSidebarFocus(target)
    local page = SidebarPage()
    if not page or not target then return end
    if SidebarIndex(target) then
        if not sidebar.origin then
            local last = sidebar.last
            if last and last.page == page then sidebar.origin = last end
        end
        sidebar.open = true
        sidebar.selectedTab = target
        page.root.lastFocus = target
    elseif SidebarUsable(target) and InRoot(target, page.root) then
        sidebar.last = { page = page, frame = target, entry = Row(target) and Row(target).entry }
        sidebar.open, sidebar.origin, sidebar.selectedTab = nil, nil, nil
    end
    self:UpdateSidebar()
end

function Gamepad:SidebarMove(dx, dy, atEdge)
    if menuOwner or not active or active.priority >= 60 then return false end
    local page = SidebarPage()
    if not page or (active.navigationRoot or active).sidebar ~= sidebar then return false end
    local index = SidebarIndex(focus)
    if index then
        if dx < 0 then
            local target = SidebarReturn(page)
            if target then sidebar.open, sidebar.origin = nil, nil; self:SetFocus(target) end
        elseif dy ~= 0 then
            local step = dy < 0 and 1 or -1
            local i = index + step
            while sidebar.tabs[i] do
                if Focusable(sidebar.tabs[i]) then self:SetFocus(sidebar.tabs[i]); break end
                i = i + step
            end
        end
        return true
    end
    if dx > 0 and atEdge and Focusable(page.tab) then
        sidebar.origin = { page = page, frame = focus, entry = Row(focus) and Row(focus).entry }
        sidebar.open = true
        self:SetFocus(page.tab)
        return true
    end
    return false
end

-- This uses only Blizzard's exported static-frame override API. No function
-- overrides, direct metadata assignments, or native selection/action calls.
function Gamepad:UpdateSidebar()
    if not sidebar or Combat() then return end
    local page = SidebarPage()
    if not page then sidebar.open, sidebar.origin, sidebar.last = nil, nil, nil; return end
    if sidebar.open then
        local selected = SidebarIndex(focus) and focus or sidebar.selectedTab
        if selected then page.root.lastFocus = selected end
    end
    if not self:CanUseNativeNavigation()
        or not SMART_NAV_INPUT_DIRECTION or not SmartNavigation_AddJumpNavigationOverride then return end
    if SmartNavigation and type(SmartNavigation.RegisterCallback) == "function" and sidebar.navigation ~= SmartNavigation then
        SmartNavigation:RegisterCallback("SelectedButtonUpdated", function()
            local current = addon.Filters.Readable(SmartNavigation:GetCurrentButton())
            Gamepad:ObserveSidebarFocus(current)
        end, self)
        sidebar.navigation = SmartNavigation
    end
    local directions = SMART_NAV_INPUT_DIRECTION
    local target = SidebarReturn(page)
    for i, tab in ipairs(sidebar.tabs) do
        if target then SmartNavigation_AddJumpNavigationOverride(tab, directions.LEFT, target) end
        local up, down = sidebar.tabs[i - 1], sidebar.tabs[i + 1]
        if up then SmartNavigation_AddJumpNavigationOverride(tab, directions.UP, up) end
        if down then SmartNavigation_AddJumpNavigationOverride(tab, directions.DOWN, down) end
    end
    -- Native pages are handed to Blizzard. Compute their current row ends by
    -- reading controls; the native engine performs the actual directional input.
    local targets = SidebarTargets(page)
    local rows = page.root.frame == LFGListingFrame and addon.CreateListing and addon.CreateListing.GetNavigationRows
        and addon.CreateListing:GetNavigationRows() or self:NavigationRows(targets)
    for _, row in ipairs(rows) do
        local edge = row.controls[#row.controls]
        if edge and edge ~= page.tab then SmartNavigation_AddJumpNavigationOverride(edge, directions.RIGHT, page.tab) end
    end
end

function Gamepad:ClearSidebarFocus()
    if sidebar then sidebar.open, sidebar.origin, sidebar.selectedTab, sidebar.last = nil, nil, nil, nil end
end

function Gamepad:Move(dx, dy)
    if not active then return end
    if self:SidebarMove(dx, dy) then return end
    if menuOwner and not IsChild(focus, menuOwner.menu) then
        self:SetFocus(self:Targets()[1]); return
    end
    if not Focusable(focus) then self:SetFocus(self:Targets()[1]); return end
    local info = controls[focus]
    local direction = dx > 0 and "right" or dx < 0 and "left" or dy > 0 and "up" or "down"
    local route = not menuOwner and info and info.routes and info.routes[direction]
    if route then self:FollowRoute(route); return end
    local row = Row(focus)
    if row and dy ~= 0 and not menuOwner then
        local nextRow = row.gamepadPane:GamepadMoveRow(row.entry, dy < 0 and 1 or -1)
        if nextRow then self:SetFocus(nextRow); return end
        if dy > 0 and row.gamepadPane.gamepadUp then self:FollowRoute(row.gamepadPane.gamepadUp); return end
    end
    local rows = self:NavigationRows(self:Targets())
    for rowIndex, navRow in ipairs(rows) do
        for column, target in ipairs(navRow.controls) do
            if target == focus then
                if dx ~= 0 then
                    local nextControl = navRow.controls[column + (dx > 0 and 1 or -1)]
                    if nextControl then self:SetFocus(nextControl)
                    elseif dx > 0 then self:SidebarMove(dx, dy, true) end
                else
                    local nextRow = rows[rowIndex + (dy < 0 and 1 or -1)]
                    if nextRow then
                        local destination = nextRow.controls[1]
                        if keyboard and active.frame == keyboard then
                            local x = Position(focus)
                            local nearest
                            for _, candidate in ipairs(nextRow.controls) do
                                local cx = Position(candidate)
                                if x and cx and (not nearest or math.abs(cx - x) < nearest) then
                                    destination, nearest = candidate, math.abs(cx - x)
                                end
                            end
                        end
                        self:SetFocus(destination)
                    end
                end
                return
            end
        end
    end
end

function Gamepad:AdoptMenu(owner)
    ForgetClosedMenus()
    if not Menu or not Menu.GetManager then return false end
    local manager = Menu.GetManager()
    local menu = manager:GetOpenMenu()
    if not Visible(menu) or menuOwner and menuOwner.menu == menu then return false end
    local region = menu.GetOwnerRegion and menu:GetOwnerRegion()
    if not region or not active or not (InRoot(region, active) or owner and IsChild(region, owner)
        or menuOwner and IsChild(region, menuOwner.menu)) then return false end
    local previous = menuOwner
    menuOwner = { menu = menu, gamepadOwner = owner or region, previous = previous,
        CloseMenu = function() manager:CloseMenu(menu) end }
    self:SetFocus(self:Targets()[1])
    return true
end

function Gamepad:Activate(frame)
    frame = frame or focus
    if not self:Available() or not Enabled(frame) then return end
    local info = controls[frame]
    if info and (info.options.sidebar or info.options.nativePanelClose) then
        self:SetFocus(frame)
        return
    end
    if info and info.options.navigationOnly then return end
    if Kind(frame, "EditBox") then self:OpenKeyboard(frame); return end
    if Kind(frame, "Slider") then self:Scroll(1); return end
    if frame.OpenMenu then
        if NativeGamepadUI() then return end
        frame:OpenMenu(); menuOwner = frame
        return
    end
    local previousMenu = menuOwner
    if frame.Click then frame:Click("LeftButton") end
    if self:AdoptMenu(frame) then return end
    if previousMenu then
        if not Visible(previousMenu.menu) then menuOwner = previousMenu.previous; self:SetFocus(previousMenu.gamepadOwner or previousMenu)
        else
            menuOwner = previousMenu
            local targets = self:Targets()
            local keep
            for _, target in ipairs(targets) do if target == frame then keep = frame; break end end
            self:SetFocus(keep or targets[1])
        end
    end
    self:QueueRefresh()
end
function Gamepad:Back()
    -- Native listing text uses Blizzard's secured field. Match its Escape
    -- behavior before Back can close the surrounding Group Finder panel.
    if active and not menuOwner and not Combat() then
        for edit, info in pairs(controls) do
            if info.options.nativeText and InRoot(edit, active) and Enabled(edit)
                and edit.HasFocus and edit:HasFocus() then
                edit:ClearFocus()
                message = nil; self:UpdateHints(); return
            end
        end
    end
    if menuOwner then
        local state = menuOwner
        local description = focus and focus.GetElementDescription and focus:GetElementDescription()
        if state.menu and state.menu.SendResponse and description and MenuResponse then
            state.menu:SendResponse(description, MenuResponse.Close)
            menuOwner = state.previous
            self:SetFocus(state.gamepadOwner or state)
        end
        return
    end
    if active then
        for button, info in pairs(controls) do
            if (info.options.closeButton or info.options.backTarget) and Enabled(button) and InRoot(button, active) then
                self:SetFocus(button)
                return
            end
        end
    end
    local root = active and (active.navigationRoot or active)
    if root and root.nativePanel then
        self:SetFocus(LFGParentFrameCloseButton)
        return
    end
    if active and active.back then active.back() end
    self:Refresh()
end
function Gamepad:CyclePanel(delta)
    if not active or active.priority >= 60 then return end
    local panels = {}
    for _, root in ipairs(roots) do
        if root.priority < 60 and Visible(root.frame) and (not root.condition or root.condition()) then panels[#panels + 1] = root end
    end
    table.sort(panels, function(a, b) return a.priority < b.priority end)
    for i, root in ipairs(panels) do
        if root == active then self:Refresh(panels[(i - 1 + delta) % #panels + 1]); return end
    end
end
function Gamepad:Scroll(delta)
    if not active then return end
    if menuOwner and Visible(menuOwner.menu) then
        local scroll = menuOwner.menu.ScrollBox
        if Visible(scroll) and scroll.ScrollInDirection then scroll:ScrollInDirection(0.2, delta); return end
    end
    local row = Row(focus)
    if row then
        local nextRow = row.gamepadPane:GamepadMoveRow(row.entry, delta * 5)
        if nextRow then self:SetFocus(nextRow) end
        return
    end
    local frame = focus
    while frame and InRoot(frame, active) do
        local wheel = frame.GetScript and frame:GetScript("OnMouseWheel")
        if wheel then
            controllerWheel = true; wheel(frame, -delta * 3); controllerWheel = false
            self:QueueRefresh(); return
        end
        if Kind(frame, "Slider") then
            local low, high = frame:GetMinMaxValues()
            low, high = ReadNumber(low), ReadNumber(high)
            local value = ReadNumber(frame:GetValue())
            if low and high and value then frame:SetValue(math.max(low, math.min(high, value + delta * 80))) end
            return
        end
        frame = frame:GetParent()
    end
    if active.scroll then active.scroll(delta) end
end
function Gamepad:Shortcut()
    local row = Row(focus)
    if row then
        if not row.isWhisper and row.ActivateListing then
            if self:Available() and not Combat() then row:ActivateListing(); self:QueueRefresh() end
            return
        end
        local target = row.request and row.request:IsShown() and row.request or row.invite
        if target then self:Activate(target) end
        return
    end
    if active and active.shortcut then active.shortcut(); self:QueueRefresh() end
end
function Gamepad:ShowActions()
    local row = Row(focus)
    if not row then self:Shortcut(); return end
    if not (row.OpenContextMenu or row.request or row.invite or row.deleteWhisper) then return end
    if row.OpenContextMenu and row:OpenContextMenu() then
        self:AdoptMenu(row)
        return
    end
    if not actionWindow then actionWindow = Panel(300, 190, LT("Listing actions"), "LFGHowItShouldBeControllerActions") end
    local frame = actionWindow
    if frame.buttons then for _, button in ipairs(frame.buttons) do button:Hide() end end
    frame.buttons = frame.buttons or {}
    local actions = { { LT("Open conversation"), row }, { LT("Request / invite"), row.request and row.request:IsShown() and row.request or row.invite },
        { LT("Remove whisper"), row.deleteWhisper }, { LT("Back"), false } }
    local index = 0
    for _, action in ipairs(actions) do
        if action[2] == false or Enabled(action[2]) then
            index = index + 1
            local button = frame.buttons[index]
            if not button then button = Button(frame, "", 260, function() end); frame.buttons[index] = button end
            local target, originalEntry = action[2], row.entry
            self:RegisterControl(button, action[1]); button.caption = button.caption or Text(button, "", "GameFontNormal")
            button.caption:SetPoint("CENTER"); button.caption:SetText(action[1])
            button:SetPoint("TOPLEFT", 20, -40 - (index - 1) * 33)
            button:SetScript("OnClick", function()
                frame:Hide()
                if target then
                    local current = Row(target) and Row(target).entry
                    if not current or current.id ~= originalEntry.id or current.name ~= originalEntry.name then
                        message = LT("Listing changed. Select it again."); self:UpdateHints(); return
                    end
                    self:Activate(target)
                end
            end); button:Show()
        end
    end
    if not frame.registered then
        self:RegisterRoot(frame, LT("Listing actions"), 90, function() frame:Hide() end); frame.registered = true
    end
    frame:Show(); self:Refresh()
end

local function Utf8Backspace(text)
    local i = #text
    while i > 0 and text:byte(i) >= 128 and text:byte(i) < 192 do i = i - 1 end
    return text:sub(1, math.max(0, i - 1))
end
function Gamepad:GetFocus() return focus end
function Gamepad:GetTutorialInputPopup()
    if Visible(keyboard) then return keyboard, keyboard.edit end
end
function Gamepad:OpenKeyboard(edit)
    if not Enabled(edit) then return end
    local options = controls[edit] and controls[edit].options
    if options and options.insertText then
        edit:SetFocus()
        message = LT("Blizzard requires direct keyboard input for listing notes.")
        self:UpdateHints(); return
    end
    if not keyboard then
        keyboard = Panel(620, 320, LT("Type a message"), "LFGHowItShouldBeControllerKeyboard")
        keyboard.display = Text(keyboard, "", "GameFontHighlight")
        keyboard.display:SetPoint("TOPLEFT", 20, -47); keyboard.display:SetWidth(580); keyboard.display:SetHeight(48)
        keyboard.keys = {}
        local letters = "qwertyuiopasdfghjkl'zxcvbnm.,?"
        local symbols = "1234567890!@#$%^&*()-_=+/:;\"[]"
        local function PaintKeys()
            local text = keyboard.symbols and symbols or letters
            for i, button in ipairs(keyboard.keys) do
                local value = text:sub(i, i)
                if keyboard.shift then value = value:upper() end
                button.value = value; button.text:SetText(value); self:RegisterControl(button, value)
                button:SetEnabled(not keyboard.numeric or value:match("^%d$") ~= nil)
            end
        end
        for index = 1, #letters do
            local button = Button(keyboard, "", 52, function(selfButton)
                keyboard.value = keyboard.value .. selfButton.value; keyboard.display:SetText(keyboard.value)
            end)
            button.text = Text(button, "", "GameFontNormal"); button.text:SetPoint("CENTER")
            button:SetPoint("TOPLEFT", 20 + ((index - 1) % 10) * 58, -102 - math.floor((index - 1) / 10) * 34)
            keyboard.keys[index] = button
        end
        local commands = {
            { "Shift", function() keyboard.shift = not keyboard.shift; PaintKeys() end },
            { "123 / ABC", function() keyboard.symbols = not keyboard.symbols; PaintKeys() end },
            { "Space", function() if not keyboard.numeric then keyboard.value = keyboard.value .. " "; keyboard.display:SetText(keyboard.value) end end },
            { "Delete", function() keyboard.value = Utf8Backspace(keyboard.value); keyboard.display:SetText(keyboard.value) end },
            { "Clear", function() keyboard.value = ""; keyboard.display:SetText("") end },
        }
        for index, command in ipairs(commands) do
            local button = Button(keyboard, command[1], 108, command[2]); button:SetPoint("TOPLEFT", 20 + (index - 1) * 116, -215)
        end
        keyboard.apply = Button(keyboard, LT("Use text"), 128, function() self:FinishKeyboard(false) end)
        keyboard.apply:SetPoint("BOTTOMRIGHT", -20, 18)
        keyboard.cancel = Button(keyboard, LT("Cancel"), 100, function() keyboard:Hide() end)
        keyboard.cancel:SetPoint("BOTTOMLEFT", 20, 18)
        self:RegisterControl(keyboard.cancel, LT("Cancel"), { closeButton = true })
        keyboard.send = Button(keyboard, LT("Send"), 100, function() self:FinishKeyboard(true) end)
        keyboard.send:SetPoint("RIGHT", keyboard.apply, "LEFT", -10, 0)
        self:RegisterRoot(keyboard, LT("On-screen keyboard"), 100, function() keyboard:Hide() end, keyboard.keys[1])
        keyboard:HookScript("OnHide", function() if keyboard.edit then keyboard.edit:ClearFocus() end end)
        local function UpdateTutorialInput()
            if addon.TutorialPracticeMode and addon.Tutorial then addon.Tutorial:NotifyUIChanged() end
        end
        keyboard:HookScript("OnShow", UpdateTutorialInput)
        keyboard:HookScript("OnHide", UpdateTutorialInput)
        keyboard.paint = PaintKeys
    end
    keyboard.edit, keyboard.value = edit, edit:GetText() or ""
    keyboard.numeric = edit.IsNumeric and edit:IsNumeric() or false
    keyboard.symbols = keyboard.numeric
    keyboard.shift = false; keyboard.paint(); keyboard.display:SetText(keyboard.value)
    local info = controls[edit]
    keyboard.context = info and info.options.context and info.options.context()
    keyboard.send:SetShown(info and info.options.send == true or false)
    keyboard:SetScale(math.min(1, (UIParent:GetWidth() - 40) / 620, (UIParent:GetHeight() - 40) / 320))
    edit:ClearFocus(); keyboard:Show(); self:Refresh()
end
function Gamepad:FinishKeyboard(send)
    local edit = keyboard and keyboard.edit
    if not Enabled(edit) then if keyboard then keyboard:Hide() end; return end
    local info = controls[edit]
    if info and info.options.context and info.options.context() ~= keyboard.context then
        keyboard:Hide(); message = LT("Conversation changed. Open the reply field again."); self:UpdateHints(); return
    end
    if info and info.options.insertText then
        message = LT("Blizzard does not allow the addon to fill this listing note. Your draft is retained.")
        self:UpdateHints(); return
    end
    edit:SetText(keyboard.value)
    local changed = edit:GetScript("OnTextChanged")
    if changed then changed(edit, true) end
    if edit:GetText() ~= keyboard.value then
        message = LT("The game did not accept the text. Your draft is still open.")
        self:UpdateHints(); return
    end
    edit:SetCursorPosition(#edit:GetText()); keyboard:Hide()
    self:Refresh(); self:SetFocus(edit)
    if send then local enter = edit:GetScript("OnEnterPressed"); if enter then enter(edit) end end
end

function Gamepad:ButtonName(key)
    if not key then return LT("Unbound") end
    if key == "PADBACK" then return LT(self:Style() == "playstation" and "Create / Share" or "View / Back") end
    return LT(LABELS[self:Style()][key] or BUTTON_NAMES[key] or key)
end

function Gamepad:BindingConflicts(action, button)
    local conflicts = {}
    for _, other in ipairs(ACTIONS) do
        if other ~= action and self:Binding(other) == button then conflicts[#conflicts + 1] = other end
    end
    return conflicts
end

function Gamepad:AssignBinding(action, button, replaceConflicts)
    if not DEFAULTS[action] or type(button) ~= "string" or not button:match("^PAD[%w_]+$") then
        return false, LT("Choose a controller button.")
    end
    local conflicts = self:BindingConflicts(action, button)
    if #conflicts > 0 and replaceConflicts ~= true then
        return false, LT("That button is already assigned."), conflicts
    end
    local db = Database(true)
    db.bindings = type(db.bindings) == "table" and db.bindings or {}
    -- false is an explicit unbound value. nil would restore the old default.
    for _, other in ipairs(conflicts) do db.bindings[other] = false end
    db.bindings[action] = button
    return true, LT("Control updated.")
end

function Gamepad:ShowBindingConflict(action, button, conflicts)
    if not bindingConflict then
        local shade = CreateFrame("Frame", nil, UIParent)
        shade:Hide()
        shade:SetAllPoints(UIParent)
        shade:SetFrameStrata("FULLSCREEN_DIALOG")
        shade:SetFrameLevel(200)
        shade:EnableMouse(true)
        local dim = shade:CreateTexture(nil, "BACKGROUND")
        dim:SetAllPoints()
        dim:SetColorTexture(0.035, 0.025, 0.015, 0.60)
        local frame = Panel(440, 224, LT("Reassign controller button?"), "LFGHowItShouldBeBindingConflict")
        bindingConflict = frame
        frame:SetParent(shade)
        frame:SetFrameLevel(shade:GetFrameLevel() + 1)
        frame.caption:SetTextColor(0.96, 0.81, 0.51)
        frame.body = Text(frame, "", "GameFontHighlight")
        frame.body:SetPoint("TOPLEFT", 20, -50)
        frame.body:SetWidth(400)
        frame.body:SetWordWrap(true)
        frame.body:SetTextColor(0.94, 0.89, 0.80)
        frame.reassign = Button(frame, LT("Reassign"), 150, function()
            local pending = frame.pending
            if not pending then return end
            local current = self:BindingConflicts(pending.action, pending.button)
            local same = self:Binding(pending.action) == pending.original and #current == #pending.conflicts
            for index, owner in ipairs(current) do same = same and owner == pending.conflicts[index] end
            frame.pending = nil
            if same then
                local _, status = self:AssignBinding(pending.action, pending.button, true)
                message = status
            else
                message = LT("Bindings changed. Select the binding again.")
            end
            frame:Hide()
        end)
        frame.reassign:SetPoint("BOTTOMLEFT", 20, 18)
        frame.cancel = Button(frame, LT("Cancel"), 150, function() frame:Hide() end)
        frame.cancel:SetPoint("BOTTOMRIGHT", -20, 18)
        frame:SetScript("OnHide", function()
            if frame.pending then message = LT("Rebinding cancelled.") end
            frame.pending = nil
            shade:Hide()
            if settingsWindow then settingsWindow.update() end
            self:UpdateHints()
        end)
        self:SetNavigationRow(frame.reassign, "binding-conflict-actions", 1)
        self:SetNavigationRow(frame.cancel, "binding-conflict-actions", 2)
        self:RegisterRoot(frame, LT("Reassign controller button"), 110, function() frame:Hide() end, frame.cancel)
    end
    local frame, names = bindingConflict, {}
    for _, owner in ipairs(conflicts) do names[#names + 1] = LT(ACTION_NAMES[owner]) end
    frame.pending = { action = action, button = button, conflicts = conflicts, original = self:Binding(action) }
    frame.body:SetText(self:ButtonName(button) .. LT(" is currently assigned to: ") .. "\n" .. table.concat(names, ", ")
        .. LT("\n\nUnbind it there and assign it to ") .. LT(ACTION_NAMES[action]) .. "?")
    local height = math.max(224, frame.body:GetStringHeight() + 104)
    frame:SetHeight(height)
    frame:SetScale(math.min(1, (UIParent:GetWidth() - 40) / 440, (UIParent:GetHeight() - 40) / height))
    frame:GetParent():Show()
    frame:Show()
    self:Refresh()
    self:SetFocus(frame.cancel)
end

function Gamepad:BeginBinding(action)
    if not DEFAULTS[action] or not self:Available() then return end
    capture = action
    held = nil
    input:SetScript("OnUpdate", nil)
    message = addon.Locale.Format("Press a controller button for %s. Use Cancel rebind to stop.", LT(ACTION_NAMES[action]))
    settingsWindow.update()
    self:UpdateHints()
end


function Gamepad:ShowSettings()
    if not settingsWindow then
        local frame = Panel(620, 732, LT("Controller settings"), "LFGHowItShouldBeControllerSettings")
        settingsWindow = frame
        frame.caption:SetTextColor(0.96, 0.81, 0.51)
        local description = Text(frame, LT("Customize controller navigation for Group Finder."))
        description:SetPoint("TOPLEFT", 20, -42)
        description:SetWidth(580)
        description:SetTextColor(0.82, 0.76, 0.65)

        local function Card(top, height)
            local card = CreateFrame("Frame", nil, frame, "BackdropTemplate")
            card:SetPoint("TOPLEFT", 20, -top)
            card:SetPoint("TOPRIGHT", -20, -top)
            card:SetHeight(height)
            card:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
            card:SetBackdropColor(0.13, 0.104, 0.077, 1)
            card:SetBackdropBorderColor(0.60, 0.47, 0.29, 0.75)
            return card
        end
        local function Dropdown(parent, label, width)
            local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
            dropdown:SetSize(width, 28)
            dropdown.Text:SetFontObject(GameFontHighlight)
            dropdown.Text:SetJustifyH("LEFT")
            dropdown.Text:SetJustifyV("MIDDLE")
            self:RegisterControl(dropdown, label)
            return dropdown
        end
        local general = Card(64, 110)
        local toggle = CreateFrame("CheckButton", nil, general, "UICheckButtonTemplate")
        frame.toggle = toggle
        toggle:SetSize(28, 28)
        toggle:SetPoint("TOPLEFT", 13, -12)
        toggle:SetHitRectInsets(0, -300, 0, 0)
        local enabledLabel = Text(toggle, LT("Enable controller navigation"), "GameFontHighlight")
        enabledLabel:SetPoint("LEFT", toggle, "RIGHT", 5, 0)
        self:RegisterControl(toggle, LT("Enable controller navigation"))
        self:SetNavigationRow(toggle, "controller-enabled", 1)
        toggle:SetScript("OnClick", function()
            capture, message = nil, nil
            Database(true).enabled = toggle:GetChecked() == true
            frame.update()
            self:Refresh()
        end)
        local promptLabel = Text(general, LT("Button prompts"), "GameFontNormal")
        promptLabel:SetPoint("TOPLEFT", 16, -66)
        promptLabel:SetTextColor(0.96, 0.81, 0.51)
        frame.style = Dropdown(general, LT("Button prompt style"), 260)
        frame.style:SetPoint("TOPRIGHT", -16, -58)
        self:SetNavigationRow(frame.style, "controller-prompts", 1)
        local styles = { { key = "auto", label = LT("Automatic") }, { key = "xbox", label = "Xbox" }, { key = "playstation", label = "PlayStation" } }
        local function SavedStyle()
            local style = Database(false).style
            return LABELS[style] and style or "auto"
        end
        frame.style:SetupMenu(function(_, menu)
            for _, choice in ipairs(styles) do
                local key, label = choice.key, choice.label
                menu:CreateRadio(label, function() return SavedStyle() == key end, function()
                    Database(true).style = key
                    capture, message = nil, nil
                    frame.update()
                    self:UpdateHints()
                end)
            end
        end)

        local bindingsCard = Card(186, 450)
        local bindingTitle = Text(bindingsCard, LT("Button bindings"), "GameFontNormal")
        bindingTitle:SetPoint("TOPLEFT", 16, -14)
        bindingTitle:SetTextColor(0.96, 0.81, 0.51)
        local bindingHelp = Text(bindingsCard, LT("Select a binding, then press the controller button you want to use."))
        bindingHelp:SetPoint("TOPLEFT", 16, -37)
        bindingHelp:SetPoint("TOPRIGHT", -16, -37)
        bindingHelp:SetWordWrap(true)
        bindingHelp:SetTextColor(0.82, 0.76, 0.65)
        frame.bindings, frame.actionLabels = {}, {}
        for index, action in ipairs(ACTIONS) do
            local y = -64 - (index - 1) * 29
            local button = Button(bindingsCard, "", 240, function() self:BeginBinding(action) end)
            button:SetHeight(26)
            button:SetPoint("TOPRIGHT", bindingsCard, "TOPRIGHT", -16, y)
            local label = Text(bindingsCard, LT(ACTION_NAMES[action]), "GameFontNormal")
            label:SetPoint("TOPLEFT", bindingsCard, "TOPLEFT", 16, y)
            label:SetPoint("BOTTOMRIGHT", button, "BOTTOMLEFT", -16, 0)
            label:SetJustifyV("MIDDLE")
            label:SetTextColor(0.90, 0.84, 0.74)
            frame.bindings[action], frame.actionLabels[action] = button, label
            self:RegisterControl(button, function() return LT(ACTION_NAMES[action]) .. ": " .. self:ButtonName(self:Binding(action)) end)
            self:SetNavigationRow(button, "controller-binding-" .. index, 1)
        end
        frame.notice = Text(frame, "")
        frame.notice:SetPoint("TOPLEFT", 22, -648)
        frame.notice:SetPoint("TOPRIGHT", -22, -648)
        frame.notice:SetHeight(32)
        frame.notice:SetWordWrap(true)
        frame.notice:SetMaxLines(2)
        frame.reset = Button(frame, LT("Reset bindings"), 150, function()
            capture = nil
            Database(true).bindings = nil
            message = LT("Default controller bindings restored.")
            frame.update()
            self:UpdateHints()
        end)
        frame.reset:SetPoint("BOTTOMLEFT", 20, 20)
        frame.cancelCapture = Button(frame, LT("Cancel rebind"), 126, function()
            capture = nil
            message = LT("Rebinding cancelled.")
            frame.update()
            self:UpdateHints()
        end)
        frame.cancelCapture:SetPoint("LEFT", frame.reset, "RIGHT", 10, 0)
        frame.close = Button(frame, LT("Close"), 100, function() frame:Hide() end)
        frame.close:SetPoint("BOTTOMRIGHT", -20, 20)
        for index, button in ipairs({ frame.reset, frame.cancelCapture, frame.close }) do
            self:SetNavigationRow(button, "controller-footer", index)
        end
        if addon.CreateClosePanelButton then
            local close = addon.CreateClosePanelButton(frame, Text)
            close:SetSize(30, 30)
            close:SetPoint("TOPRIGHT", -10, -10)
            close:SetScript("OnClick", function() frame:Hide() end)
        end
        function frame.update()
            frame.toggle:SetChecked(Database(false).enabled ~= false)
            local style = SavedStyle()
            for _, choice in ipairs(styles) do if choice.key == style then frame.style:OverrideText(choice.label) end end
            for action, button in pairs(frame.bindings) do
                button.label:SetText(capture == action and LT("Press a button...") or self:ButtonName(self:Binding(action)))
                button:SetEnabled(self:Available() == true)
                button:SetBackdropBorderColor(capture == action and 1 or 0.71, capture == action and 0.84 or 0.56, 0.33, 0.9)
            end
            local notice = message
            if not notice then
                if not (C_GamePad and C_GamePad.IsEnabled and C_GamePad.IsEnabled()) then
                    notice = LT("WoW controller input is off. Enable it with /console GamePadEnable 1.")
                elseif connected == false then
                    notice = LT("No controller detected. You can still choose bindings with your mouse.")
                else
                    notice = LT("Changes are saved automatically and affect only Group Finder.")
                end
            end
            frame.notice:SetText(notice)
            frame.notice:SetTextColor(capture and 1 or 0.82, capture and 0.84 or 0.76, capture and 0.48 or 0.65)
            frame.cancelCapture:SetShown(capture ~= nil)
            frame:SetScale(math.min(1, (UIParent:GetWidth() - 40) / 620, (UIParent:GetHeight() - 40) / 732))
        end
        frame:SetScript("OnHide", function()
            if bindingConflict and bindingConflict:IsShown() then bindingConflict:Hide() end
            capture, message = nil, nil
            self:UpdateHints()
        end)
        self:RegisterRoot(frame, LT("Controller settings"), 80, function() frame:Hide() end, frame.toggle)
    end
    settingsWindow.update(); settingsWindow:Show(); self:Refresh()
end


function Gamepad:Handle(action)
    if addon.TutorialPracticeMode then
        if action == "back" or action == "previous" then addon.Tutorial:Back(); return
        elseif action == "next" then addon.Tutorial:Next(); return
        elseif action == "settings" then return end
    end
    if action == "up" then self:Move(0, 1)
    elseif action == "down" then self:Move(0, -1)
    elseif action == "left" then self:Move(-1, 0)
    elseif action == "right" then self:Move(1, 0)
    elseif action == "confirm" then self:Activate()
    elseif action == "back" then self:Back()
    elseif action == "previous" then self:CyclePanel(-1)
    elseif action == "next" then self:CyclePanel(1)
    elseif action == "pageUp" then self:Scroll(-1)
    elseif action == "pageDown" then self:Scroll(1)
    elseif action == "shortcut" then self:Shortcut()
    elseif action == "actions" then self:ShowActions()
    elseif action == "settings" then self:ShowSettings() end
end
function Gamepad:StartRepeat(key, action)
    local direction = DIRECTIONS[action]
    if not direction then return end
    held, holdTime, repeatTime = key, 0, 0
    input:SetScript("OnUpdate", function(_, elapsed)
        if not held or not self:Available() or not active then input:SetScript("OnUpdate", nil); return end
        holdTime, repeatTime = holdTime + elapsed, repeatTime + elapsed
        if holdTime >= 0.35 and repeatTime >= 0.11 then repeatTime = 0; self:Move(direction[1], direction[2]) end
    end)
end
function Gamepad:Stick(stick, x, y)
    if not self:Available() or not active or capture then return end
    -- Axis input must be consumed too: the last forwarded A release may have
    -- left propagation on, otherwise navigating a keyboard also moves us.
    SetPropagation(false)
    if stick ~= "Left" and stick ~= "LeftStick" and stick ~= "Movement" then return end
    local length = math.sqrt(x * x + y * y)
    if length < 0.3 then
        stickAction = nil
        if held == "stick" then held = nil; input:SetScript("OnUpdate", nil) end
        return
    end
    if length < 0.55 then return end
    if not usingPad then usingPad = true; self:Refresh(active) end
    local action = math.abs(x) > math.abs(y) and (x > 0 and "right" or "left") or (y > 0 and "up" or "down")
    if self:AdoptMenu() then
        stickAction = action
        self:StartRepeat("stick", action)
        return
    end
    if action ~= stickAction then
        stickAction = action; self:Handle(action); self:StartRepeat("stick", action)
    end
end
function Gamepad:ButtonDown(button)
    if type(button) ~= "string" or not self:Available() or not active then return end
    SetPropagation(false)
    propagatedButtons[button] = nil
    if not usingPad then usingPad = true; self:Refresh(active) end
    local enteredMenu = self:AdoptMenu()
    held = nil; input:SetScript("OnUpdate", nil)
    if capture then
        local action = capture; capture = nil
        local _, status, conflicts = self:AssignBinding(action, button)
        message = status
        settingsWindow.update()
        if conflicts then self:ShowBindingConflict(action, button, conflicts) end
        self:UpdateHints(); return
    end
    local action = self:Resolve(button)
    if not action then SetPropagation(true); propagatedButtons[button] = true; return end
    if enteredMenu and (action == "up" or action == "down") then return end
    local info = focus and controls[focus]
    local nativeControl = focus and focus.OpenMenu or info and (info.options.nativeAction or info.options.sidebar or info.options.nativePanelClose)
        or menuOwner and focus and IsChild(focus, menuOwner.menu)
    local nativeConfirm = action == "confirm" and focus and nativeControl
        and not (info and info.options.navigationOnly)
        and not Kind(focus, "EditBox")
        and not Kind(focus, "Slider")
    local nativeMenuBack = action == "back" and menuOwner and Visible(menuOwner.menu)
    if nativeMenuBack then self:Back(); return end
    if nativeConfirm and self:UpdateNativeBinding(focus) then
        ForwardNativePress(button); return
    end
    if nativeConfirm and NativeGamepadUI() and self:SyncNativeFocus(focus) then
        -- Pass the real press through. Blizzard performs the actual click or
        -- menu dismissal; the addon never fabricates mouse input.
        ForwardNativePress(button); return
    end
    if nativeConfirm or nativeMenuBack then
        -- Standard UI uses the game's real gamepad mouse-click mapping.
        if not NativeGamepadUI() and focus and focus.OpenMenu then self:Activate(focus) end
        return
    end
    self:Handle(action)
    local target = focus and controls[focus]
    if not NativeGamepadUI() and target and (target.options.sidebar or target.options.nativePanelClose) then
        self:PositionThroughEngine(focus)
    end
    if action == "up" or action == "down" or action == "left" or action == "right" then
        self:StartRepeat(button, action)
    end
end

input = CreateFrame("Frame", nil, UIParent)
input:Hide(); input:SetFrameStrata("TOOLTIP"); input:EnableMouse(false)
if RegisterStateDriver then
    bindingOwner = CreateFrame("Frame", "LFGHowItShouldBeNativeBindings", UIParent, "SecureHandlerStateTemplate")
    nativeClick = CreateFrame("Button", "LFGHowItShouldBeNativeConfirm", UIParent, "SecureActionButtonTemplate")
    nativeClick:RegisterForClicks("AnyDown", "AnyUp")
    nativeClick:SetAttribute("useOnKeyDown", false)
    bindingOwner:SetFrameRef("confirm", nativeClick)
    bindingOwner:SetAttribute("_onstate-combat", [[if newstate == "1" then self:ClearBindings() end]])
    RegisterStateDriver(bindingOwner, "combat", "[combat]1;0")
end
if input.EnableGamePadButton then
    input:EnableGamePadButton(true)
    input:SetScript("OnGamePadButtonDown", function(_, button) Gamepad:ButtonDown(button) end)
    input:SetScript("OnGamePadButtonUp", function(_, button)
        SetPropagation(propagatedButtons[button] == true)
        propagatedButtons[button] = nil
        if held == button then held = nil; input:SetScript("OnUpdate", nil) end
    end)
end
if input.EnableGamePadStick then
    input:EnableGamePadStick(true)
    input:SetScript("OnGamePadStick", function(_, stick, x, y) Gamepad:Stick(stick, x, y) end)
end
ring = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
ring:Hide(); ring:EnableMouse(false); ring:SetFrameStrata("TOOLTIP"); ring:SetFrameLevel(1000)
ring:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
ring:SetBackdropBorderColor(1, 0.84, 0.3, 1)
ring.strokes = {}
for _, edge in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
    local stroke = ring:CreateTexture(nil, "OVERLAY")
    stroke:SetColorTexture(1, 0.9, 0.27, 1)
    if edge == "TOP" or edge == "BOTTOM" then
        stroke:SetPoint(edge .. "LEFT"); stroke:SetPoint(edge .. "RIGHT"); stroke:SetHeight(2)
    else
        stroke:SetPoint("TOP" .. edge); stroke:SetPoint("BOTTOM" .. edge); stroke:SetWidth(2)
    end
    stroke:Hide(); ring.strokes[#ring.strokes + 1] = stroke
end
hints = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
hints:Hide(); hints:SetFrameStrata("TOOLTIP"); hints:EnableMouse(false); hints:SetClampedToScreen(true)
hints:SetSize(720, 47); hints:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 36)
hints:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
hints:SetBackdropColor(0.075, 0.059, 0.043, 0.96); hints:SetBackdropBorderColor(0.71, 0.56, 0.33, 0.9)
hintText = Text(hints, ""); hintText:SetPoint("TOPLEFT", 12, -8); hintText:SetPoint("BOTTOMRIGHT", -12, 8)
hintText:SetJustifyH("CENTER"); hintText:SetTextColor(0.96, 0.84, 0.61)
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GAME_PAD_ACTIVE_CHANGED", "INPUT_DEVICE_INTERFACE_TRANSITION", "GAME_PAD_CONNECTED", "GAME_PAD_DISCONNECTED", "CVAR_UPDATE", "ADDON_RESTRICTION_STATE_CHANGED" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, value)
    if event == "GAME_PAD_CONNECTED" or event == "GAME_PAD_DISCONNECTED" then UpdateDevices() end
    if event == "PLAYER_REGEN_DISABLED" or event == "GAME_PAD_DISCONNECTED" then Gamepad:Stop()
    elseif event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
        if Enum and Enum.InputDeviceInterfaceType and value == Enum.InputDeviceInterfaceType.Mkb then Gamepad:UseMouse(true) end
    elseif event == "GAME_PAD_ACTIVE_CHANGED" and value == false then Gamepad:UseMouse()
    elseif event == "CVAR_UPDATE" then
        if type(value) == "string" and value:lower() == "gamepadenable" then Gamepad:Refresh() end
    else Gamepad:QueueRefresh() end
    if settingsWindow and settingsWindow:IsShown() then settingsWindow.update() end
end)
if GameMenuFrame then
    GameMenuFrame:HookScript("OnShow", function() Gamepad:Stop() end)
    GameMenuFrame:HookScript("OnHide", function() Gamepad:QueueRefresh() end)
end
