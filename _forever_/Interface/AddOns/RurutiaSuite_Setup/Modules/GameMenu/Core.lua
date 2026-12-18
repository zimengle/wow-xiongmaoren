local _, ns = ...

-- Retail 12.1 会在每次 GameMenu OnShow 中重建内部按钮池，随后才触发
-- GameMenuFrame.Shown。RSS 只在菜单外侧附着一个普通子按钮：不调用
-- GameMenuFrame:AddButton，不修改菜单高度、内部按钮锚点或安装 Hook。
local GameMenu = {}
ns.GameMenuService = GameMenu

local EVENT = "GameMenuFrame.Shown"
local BUTTON_NAME = "RS_RSS_GameMenuButton"
local BUTTON_FONT_SIZE = 18
local BUTTON_COLORS = {
    normal = { 0.12, 0.12, 0.12, 0.8 },
    hover = { 0.18, 0.18, 0.18, 0.9 },
    pushed = { 0.10, 0.10, 0.10, 0.9 },
    border = { 0, 0, 0, 1 },
}

local standaloneTheme = {
    ResolveFont = function() return _G.STANDARD_TEXT_FONT end,
    Get = function(_, key)
        if key == "color.text.muted" then return { 0.5, 0.5, 0.5, 1 } end
        return { 1, 1, 1, 1 }
    end,
}

local function ApplyColor(region, method, color)
    if region and type(region[method]) == "function" and type(color) == "table" then
        region[method](region, color[1] or 0, color[2] or 0, color[3] or 0, color[4] or 1)
    end
end

local function HideNativeButtonTextures(button)
    if button._rssNativeTexturesHidden then return end
    button._rssNativeTexturesHidden = true
    local _, getter
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        if type(button[getter]) == "function" then
            local texture = button[getter](button)
            if texture and texture.SetTexture then texture:SetTexture(nil) end
            if texture and texture.Hide then texture:Hide() end
        end
    end
    if type(button.GetRegions) == "function" then
        local regions = { button:GetRegions() }
        local _, region
        for _, region in ipairs(regions) do
            if region and type(region.GetObjectType) == "function" and region:GetObjectType() == "Texture" then
                if region.SetTexture then region:SetTexture(nil) end
                if region.Hide then region:Hide() end
            end
        end
    end
end

local function CreateColorTexture(button, layer)
    if type(button.CreateTexture) ~= "function" then return nil end
    local texture = button:CreateTexture(nil, layer)
    if texture and texture.SetColorTexture then texture:SetColorTexture(1, 1, 1, 1) end
    return texture
end

-- RSS may be loaded without the RS UI library.
local function EffectiveScale(frame)
    local scale = frame and frame.GetEffectiveScale and frame:GetEffectiveScale()
    return scale and scale > 0 and scale or 1
end

local function ResizeNativeBorder(target)
    local button = target.frame
    local parent = _G.UIParent
    local unit = 1 / EffectiveScale(button)
    if _G.GetPhysicalScreenSize and parent and parent.GetHeight then
        local _, height = _G.GetPhysicalScreenSize()
        local uiHeight = parent:GetHeight()
        if height and height > 0 and uiHeight and uiHeight > 0 then
            unit = unit * EffectiveScale(parent) * uiHeight / height
        end
    end
    if unit == target.borderUnit then return end
    for index, edge in ipairs(target.borders) do
        if index <= 2 then edge:SetHeight(unit) else edge:SetWidth(unit) end
    end
    target.borderUnit = unit
end

local scaleEvents = { "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }
local function WatchNativeScale(target, visible)
    local button = target.frame
    if visible and target.theme then ResizeNativeBorder(target) end
    for _, event in ipairs(scaleEvents) do
        if visible and target.theme then
            if not target[event] then
                if ns.EventHub and ns.EventHub.enabled then
                    target[event] = ns.EventHub:Subscribe(event, target.resizeBorder)
                elseif not button:IsEventRegistered(event) then
                    button:RegisterEvent(event)
                    target[event] = true
                end
            end
        elseif target[event] then
            if target[event] == true then
                button:UnregisterEvent(event)
            else
                ns.EventHub:Unsubscribe(target[event])
            end
            target[event] = nil
        end
    end
end

local function GetClassBorderColor()
    local class
    if type(_G.UnitClass) == "function" then
        local _
        _, class = _G.UnitClass("player")
    end
    local colors = _G.RAID_CLASS_COLORS
    local color = type(colors) == "table" and class and colors[class] or nil
    if color then return { color.r or 1, color.g or 1, color.b or 1, 1 } end
    return { 1, 1, 1, 1 }
end

local function EnsureNativeAppearance(target)
    local button = target.frame
    if not button then return false end
    HideNativeButtonTextures(button)
    if target.background then return true end

    target.background = CreateColorTexture(button, "BACKGROUND")
    if not target.background then return false end
    if target.background.SetAllPoints then target.background:SetAllPoints(button) end

    target.borders = {}
    local top = CreateColorTexture(button, "BORDER")
    local bottom = CreateColorTexture(button, "BORDER")
    local left = CreateColorTexture(button, "BORDER")
    local right = CreateColorTexture(button, "BORDER")
    target.borders[1], target.borders[2], target.borders[3], target.borders[4] = top, bottom, left, right
    if top and top.SetPoint then
        top:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
        top:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0)
    end
    if bottom and bottom.SetPoint then
        bottom:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
        bottom:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    end
    if left and left.SetPoint then
        left:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
        left:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
    end
    if right and right.SetPoint then
        right:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0)
        right:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    end
    for _, edge in ipairs(target.borders) do
        if edge.SetSnapToPixelGrid then edge:SetSnapToPixelGrid(false) end
        if edge.SetTexelSnappingBias then edge:SetTexelSnappingBias(0) end
    end
    ResizeNativeBorder(target)
    return true
end

local function RefreshNativeAppearance(target)
    local theme, button = target.theme, target.frame
    if not theme or not button or not EnsureNativeAppearance(target) then return false end
    local enabled = type(button.IsEnabled) ~= "function" or button:IsEnabled()
    local backgroundColor = target.pressed and BUTTON_COLORS.pushed
        or (enabled and target.hovered) and BUTTON_COLORS.hover
        or BUTTON_COLORS.normal
    ApplyColor(target.background, "SetVertexColor", backgroundColor)
    local borderColor = enabled and target.hovered and GetClassBorderColor() or BUTTON_COLORS.border
    local _, border
    for _, border in ipairs(target.borders or {}) do
        ApplyColor(border, "SetVertexColor", borderColor)
    end
    local label = type(button.GetFontString) == "function" and button:GetFontString() or button.Text
    if label then
        local path, size, flags = theme:ResolveFont("body")
        if label.SetFont and path then label:SetFont(path, BUTTON_FONT_SIZE, flags) end
        ApplyColor(label, "SetTextColor", theme:Get(enabled and "color.text.normal" or "color.text.muted"))
    end
    return true
end

local function HookNativeAppearance(target)
    local button = target.frame
    if target.hooked or not button or type(button.HookScript) ~= "function" then return end
    target.hooked = true
    target.resizeBorder = function() ResizeNativeBorder(target) end
    button:HookScript("OnShow", function() WatchNativeScale(target, true) end)
    button:HookScript("OnHide", function() WatchNativeScale(target, false) end)
    button:HookScript("OnEvent", function(_, event)
        if target.theme and (event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED") then
            ResizeNativeBorder(target)
        end
    end)
    button:HookScript("OnEnter", function() target.hovered = true RefreshNativeAppearance(target) end)
    button:HookScript("OnLeave", function() target.hovered = nil target.pressed = nil RefreshNativeAppearance(target) end)
    button:HookScript("OnMouseDown", function() target.pressed = true RefreshNativeAppearance(target) end)
    button:HookScript("OnMouseUp", function() target.pressed = nil RefreshNativeAppearance(target) end)
    button:HookScript("OnEnable", function() RefreshNativeAppearance(target) end)
    button:HookScript("OnDisable", function() RefreshNativeAppearance(target) end)
end

local function GetSkinTarget(button)
    local target = button._rssNativeSkinTarget
    if target then return target end
    target = { frame = button }
    function target:ApplyNativeTheme(theme, kind)
        if kind ~= "external-button" or type(theme) ~= "table"
            or type(theme.Get) ~= "function" or type(theme.ResolveFont) ~= "function" then
            return false
        end
        self.theme = theme
        HookNativeAppearance(self)
        local applied = RefreshNativeAppearance(self)
        if applied then
            if self.background.Show then self.background:Show() end
            for _, edge in ipairs(self.borders) do if edge.Show then edge:Show() end end
            WatchNativeScale(self, button:IsVisible())
        end
        return applied
    end
    button._rssNativeSkinTarget = target
    return target
end

local function Enabled()
    local settings = ns.DB and ns.DB.global and ns.DB.global.gameMenu
    return settings and settings.enabled == true
end

local function OpenSetup()
    if type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() then return end
    if _G.HideUIPanel and _G.GameMenuFrame then _G.HideUIPanel(_G.GameMenuFrame) end
    if ns.Host then ns.Host:OpenPage("setup") end
end

function GameMenu:EnsureButton()
    local frame = _G.GameMenuFrame
    if type(frame) ~= "table" or type(_G.CreateFrame) ~= "function" then
        return nil, "game-menu-unavailable"
    end
    local button = self.button or _G[BUTTON_NAME]
    if not button then
        local ok, created = pcall(_G.CreateFrame, "Button", BUTTON_NAME, frame,
            "GameMenuButtonTemplate")
        if not ok or not created then return nil, tostring(created or "button-create-failed") end
        button = created
    end
    self.button = button
    if button.SetParent then button:SetParent(frame) end
    if button.SetText then button:SetText("露露的工具箱") end
    if button.SetScript then button:SetScript("OnClick", OpenSetup) end
    if button.SetSize then button:SetSize(190, 35) end
    if button.ClearAllPoints and button.SetPoint then
        button:ClearAllPoints()
        button:SetPoint("BOTTOM", frame, "TOP", 0, 8)
    end
    if button.SetFrameLevel and frame.GetFrameLevel then
        button:SetFrameLevel(frame:GetFrameLevel() + 2)
    end
    local target = GetSkinTarget(button)
    target.theme = nil
    local applied
    if ns.Host and type(ns.Host.ApplySkin) == "function" then
        applied = ns.Host:ApplySkin("external-button", target, {
            surface = "game-menu",
            providerName = "Native",
        })
    end
    if not applied and not target.theme then
        target:ApplyNativeTheme(standaloneTheme, "external-button")
    elseif not target.theme and target.background then
        WatchNativeScale(target, false)
        target.background:Hide()
        for _, edge in ipairs(target.borders) do edge:Hide() end
    end
    return button
end


function GameMenu:Show()
    if not self.enabled or not Enabled() then return self:Hide() end
    local button, reason = self:EnsureButton()
    if not button then return false, reason end
    if button.Show then button:Show() end
    return true
end

function GameMenu:Hide()
    if self.button and self.button.Hide then self.button:Hide() end
    return true
end

function GameMenu:Refresh()
    if not Enabled() then return self:Hide() end
    local frame = _G.GameMenuFrame
    if frame and frame.IsShown and frame:IsShown() then return self:Show() end
    return true
end

function GameMenu:Enable()
    if self.enabled then return true end
    local registry = _G.EventRegistry
    if type(registry) ~= "table" or type(registry.RegisterCallback) ~= "function"
        or type(registry.UnregisterCallback) ~= "function" then
        return false, "GameMenuFrame event registry is unavailable"
    end
    self.enabled = true
    local ok, reason = pcall(registry.RegisterCallback, registry, EVENT,
        function() self:Show() end, self)
    if not ok then
        self.enabled = false
        return false, tostring(reason)
    end
    self.registered = true
    return true
end

function GameMenu:Disable()
    local registry = _G.EventRegistry
    if self.registered and type(registry) == "table"
        and type(registry.UnregisterCallback) == "function" then
        pcall(registry.UnregisterCallback, registry, EVENT, self)
    end
    self.registered, self.enabled = nil, false
    self:Hide()
    if self.button and self.button.SetScript then self.button:SetScript("OnClick", nil) end
    return true
end

return GameMenu
