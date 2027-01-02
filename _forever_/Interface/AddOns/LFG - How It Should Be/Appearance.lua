local addonName = ...
local addon = LFGEnhanced
local theme = addon.Theme and addon.Theme.colors
local muteColor = addon.Theme and addon.Theme.MuteColor
local Appearance = {}
addon.Appearance = Appearance

function Appearance:PlayClickSound()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end

function Appearance:CreateMinimapButton(toggleBrowser, toggleSettings)
    if self.minimapButton or not Minimap then return end
    local readable = addon.Filters.Readable
    local db = readable(LFGEnhancedAccountDB, "table")
    local angle = db and readable(db.minimapAngle, "number")
    if not angle or not (angle >= -math.pi and angle <= math.pi) then angle = math.rad(135) end
    local dragStartAngle, dragged
    local button = CreateFrame("Button", "LFGHowItShouldBeMinimapButton", Minimap)
    button:SetSize(24, 24)
    -- Keep the shortcut accessible if the Settings window overlaps the map.
    button:SetFrameStrata("HIGH")
    button:SetFrameLevel(math.max(Minimap:GetFrameLevel() + 5, 60))
    button:SetClampedToScreen(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    local rim = button:CreateTexture(nil, "BACKGROUND")
    rim:SetAllPoints()
    rim:SetAtlas("CircleMask", false)
    rim:SetVertexColor(0.91, 0.70, 0.28)
    button:SetNormalTexture("Interface\\AddOns\\" .. addonName .. "\\Logo.tga")
    local icon = button:GetNormalTexture()
    icon:ClearAllPoints()
    icon:SetPoint("CENTER")
    icon:SetSize(21, 21)
    icon:SetTexCoord(0.09, 0.91, 0.09, 0.91)
    local mask = button:CreateMaskTexture()
    mask:SetAllPoints(icon)
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    icon:AddMaskTexture(mask)

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetAtlas("CircleMask", false)
    highlight:SetVertexColor(1, 0.82, 0.30, 0.14)
    button:SetHighlightTexture(highlight)

    local function Place()
        -- Collectors reparent the button and own its anchors while docked.
        if button:GetParent() ~= Minimap then return end
        local x, y = math.cos(angle), math.sin(angle)
        if GetMinimapShape and GetMinimapShape() == "SQUARE" then
            local edge = math.max(math.abs(x), math.abs(y))
            x, y = x / edge, y / edge
        end
        local width, height = Minimap:GetSize()
        button:SetPoint("CENTER", Minimap, "CENTER", x * (width / 2 + 10), y * (height / 2 + 10))
    end
    local function MoveToCursor()
        local mapX, mapY = Minimap:GetCenter()
        local scale = Minimap:GetEffectiveScale()
        if not mapX or not mapY or scale <= 0 then return end
        local cursorX, cursorY = GetCursorPosition()
        local x, y = cursorX / scale - mapX, cursorY / scale - mapY
        if x == 0 and y == 0 then return end
        local nextAngle = math.atan2(y, x)
        if nextAngle == angle then return end
        angle = nextAngle
        Place()
    end
    local function FinishDrag(owner)
        if not dragStartAngle then return end
        owner:SetScript("OnUpdate", nil)
        owner:UnlockHighlight()
        if angle ~= dragStartAngle then
            local saved = readable(LFGEnhancedAccountDB, "table")
            if not saved then saved = {}; LFGEnhancedAccountDB = saved end
            saved.minimapAngle = angle
        end
        dragStartAngle = nil
    end
    local function HideTooltip(owner)
        if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    end

    button:SetScript("OnMouseDown", function(_, mouseButton)
        if mouseButton == "LeftButton" and not dragStartAngle then dragged = nil end
    end)
    button:SetScript("OnDragStart", function(owner)
        if owner:GetParent() ~= Minimap then return end
        dragStartAngle, dragged = angle, true
        HideTooltip(owner)
        owner:LockHighlight()
        MoveToCursor()
        owner:SetScript("OnUpdate", MoveToCursor)
    end)
    button:SetScript("OnDragStop", function(owner)
        if not dragStartAngle then return end
        MoveToCursor()
        FinishDrag(owner)
    end)
    button:SetScript("OnClick", function(_, mouseButton)
        if dragStartAngle or (dragged and mouseButton == "LeftButton") then return end
        if mouseButton == "RightButton" and IsShiftKeyDown() then
            self:PlayClickSound()
            addon.Options:SetFeatureEnabled("minimapButton", false)
            return
        end
        local action = mouseButton == "LeftButton" and toggleBrowser or mouseButton == "RightButton" and toggleSettings
        if not action then return end
        self:PlayClickSound()
        action()
    end)
    button:SetScript("OnEnter", function(owner)
        if dragStartAngle then return end
        GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
        GameTooltip:SetText("LFG - How It Should Be")
        GameTooltip:AddDoubleLine(addon.Locale.Text("Left click"), addon.Locale.Text("Browse groups"), 1, 1, 1, 1, 0.82, 0)
        GameTooltip:AddDoubleLine(addon.Locale.Text("Right click"), addon.Locale.Text("Settings"), 1, 1, 1, 1, 0.82, 0)
        GameTooltip:AddDoubleLine(addon.Locale.Text("Shift + Right click"), addon.Locale.Text("Hide minimap button"), 1, 1, 1, 1, 0.82, 0)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", HideTooltip)
    button:SetScript("OnShow", Place)
    button:SetScript("OnHide", function(owner)
        FinishDrag(owner)
        HideTooltip(owner)
    end)
    Minimap:HookScript("OnSizeChanged", Place)
    Place()
    self.minimapButton = button
end

function Appearance:StyleIcon(texture)
    if not texture or not theme or not theme.mutedColors then return end
    if type(texture.SetDesaturation) == "function" then texture:SetDesaturation(theme.iconDesaturation) end
    if theme.iconTint and type(texture.SetVertexColor) == "function" then texture:SetVertexColor(unpack(theme.iconTint)) end
end

local CLASS_TEXTURE = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local ROLE_ICONS = { TANK = "tank", HEALER = "heal", DAMAGER = "dps" }
local COLORBLIND_CLASS_SCALE, COLORBLIND_ROLE_SCALE = 1.30, 1.25
local CONTACT_GLOW = "Interface\\AddOns\\" .. (addonName or "LFG - How It Should Be") .. "\\ContactGlow.tga"
local NEW_PLAYER_FRIENDLY_ATLAS = "newplayerchat-chaticon-newcomer"
local NEW_PLAYER_FRIENDLY_LINK = "lfg-how-it-should-be-friendly"
local markupTint
local function IconMarkup(atlas, size)
    if theme and theme.mutedColors then
        if not markupTint then
            local tint = theme.iconTint
            markupTint = { math.floor(tint[1] * 255 + .5), math.floor(tint[2] * 255 + .5), math.floor(tint[3] * 255 + .5) }
        end
        return CreateAtlasMarkup(atlas, size, size, 0, 0, markupTint[1], markupTint[2], markupTint[3])
    end
    return CreateAtlasMarkup(atlas, size, size)
end

local function HideNewPlayerFriendlyTooltip(owner)
    if GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

local function ShowNewPlayerFriendlyTooltip(owner, anchor)
    if not GameTooltip then return end
    local color = GREEN_FONT_COLOR or NORMAL_FONT_COLOR
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:SetText(LFG_LIST_NEW_PLAYER_FRIENDLY_HEADER or "New Player Friendly", color:GetRGB())
    GameTooltip:Show()
end

function Appearance:IsNewPlayerFriendly(entry)
    local readable = addon.Filters.Readable
    entry = readable(entry, "table")
    if not entry then return false end
    local listing = readable(entry.groupListing, "table") or entry
    return readable(listing.newPlayerFriendly, "boolean") == true
end

function Appearance:CreateNewPlayerFriendlyIcon(parent, size, onSelect, onContextMenu, canShowTooltip)
    local icon = CreateFrame("Button", nil, parent)
    icon:SetSize(size or 16, size or 16)
    icon:EnableMouseMotion(true)
    icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    icon:SetScript("OnClick", function(self, button)
        HideNewPlayerFriendlyTooltip(self)
        if button == "LeftButton" then
            if onSelect then onSelect() end
        elseif button == "RightButton" and onContextMenu then
            onContextMenu()
        end
    end)
    local texture = icon:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints()
    texture:SetAtlas(NEW_PLAYER_FRIENDLY_ATLAS, false)
    self:StyleIcon(texture)
    icon:SetScript("OnEnter", function(self)
        if not canShowTooltip or canShowTooltip(self) then ShowNewPlayerFriendlyTooltip(self) end
    end)
    icon:SetScript("OnLeave", HideNewPlayerFriendlyTooltip)
    icon:SetScript("OnHide", HideNewPlayerFriendlyTooltip)
    icon:Hide()
    return icon
end

function Appearance:NewPlayerFriendlyMarkup(entry, size)
    if not self:IsNewPlayerFriendly(entry) then return "" end
    size = size or 14
    if theme and theme.mutedColors and type(CreateAtlasMarkup) == "function" then
        return ("|H%s|h%s|h"):format(NEW_PLAYER_FRIENDLY_LINK, IconMarkup(NEW_PLAYER_FRIENDLY_ATLAS, size))
    end
    return ("|H%s|h|A:%s:%d:%d:0:0|a|h"):format(NEW_PLAYER_FRIENDLY_LINK, NEW_PLAYER_FRIENDLY_ATLAS, size, size)
end

function Appearance:HideNewPlayerFriendlyTooltip(owner)
    HideNewPlayerFriendlyTooltip(owner)
end

function Appearance:EnableNewPlayerFriendlyTooltipLinks(parent)
    parent:SetHyperlinksEnabled(true)
    parent:HookScript("OnHyperlinkEnter", function(self, link)
        if link == NEW_PLAYER_FRIENDLY_LINK then
            ShowNewPlayerFriendlyTooltip(self, "ANCHOR_CURSOR_RIGHT")
        end
    end)
    parent:HookScript("OnHyperlinkLeave", HideNewPlayerFriendlyTooltip)
    parent:HookScript("OnHide", HideNewPlayerFriendlyTooltip)
end

function Appearance:AddContactFeedback(button, icon, scale)
    scale = scale or 1
    local hoverSize = math.floor(37 * scale + 0.5)
    local pressedSize = math.floor(31 * scale + 0.5)
    local releasedSize = math.floor(43 * scale + 0.5)
    local glow = button:CreateTexture(nil, "ARTWORK", nil, -1)
    glow:SetPoint("CENTER")
    glow:SetTexture(CONTACT_GLOW)
    glow:SetBlendMode("ADD")
    if theme and theme.mutedColors then glow:SetVertexColor(unpack(theme.accent))
    else glow:SetVertexColor(1, 0.72, 0.24) end

    local pressed, releaseTimer
    local function RestoreHover()
        if releaseTimer then
            releaseTimer:Cancel()
            releaseTimer = nil
        end
        icon:SetPoint("CENTER", 0, 0)
        glow:SetSize(hoverSize, hoverSize)
        glow:SetAlpha(0.9)
    end

    local function ClearFeedback()
        pressed = false
        RestoreHover()
        glow:Hide()
    end

    ClearFeedback()
    button:HookScript("OnEnter", function(self)
        if self:IsEnabled() then
            glow:Show()
        end
    end)
    button:HookScript("OnLeave", ClearFeedback)
    button:HookScript("OnHide", ClearFeedback)
    button:HookScript("OnDisable", ClearFeedback)
    button:SetScript("OnMouseDown", function(self, mouseButton)
        if mouseButton == "LeftButton" and self:IsEnabled() then
            RestoreHover()
            pressed = true
            icon:SetPoint("CENTER", 1, -1)
            glow:SetSize(pressedSize, pressedSize)
            glow:SetAlpha(1)
        end
    end)
    button:SetScript("OnMouseUp", function(_, mouseButton, upInside)
        if mouseButton ~= "LeftButton" or not pressed then
            return
        end
        pressed = false
        if upInside == false then
            ClearFeedback()
            return
        end
        icon:SetPoint("CENTER", 0, 0)
        glow:SetSize(releasedSize, releasedSize)
        glow:SetAlpha(1)
        releaseTimer = C_Timer.NewTimer(0.18, function()
            releaseTimer = nil
            RestoreHover()
        end)
    end)
end


function Appearance:CreateJoinRequestIcon(button, size)
    size = size or 16
    local icon = CreateFrame("Frame", nil, button)
    icon:SetSize(size, size)
    icon:SetPoint("CENTER")
    local scale = size / 16
    -- The same doorway and inward arrow are used by rows and the reply composer.
    for _, points in ipairs({ { 1, 6, 7, 6 }, { 7, 6, 7, -6 }, { 7, -6, 1, -6 },
        { -7, 0, 3, 0 }, { -1, 4, 3, 0 }, { 3, 0, -1, -4 } }) do
        local line = icon:CreateLine(nil, "ARTWORK")
        line:SetThickness(1.7 * scale)
        if theme and theme.mutedColors then line:SetColorTexture(unpack(theme.accent))
        else line:SetColorTexture(1, 0.84, 0.52, 1) end
        line:SetStartPoint("CENTER", icon, points[1] * scale, points[2] * scale)
        line:SetEndPoint("CENTER", icon, points[3] * scale, points[4] * scale)
    end
    return icon
end


local function ClassKey(class)
    class = addon.Filters.Readable(class, "string")
    if class and class:match("^[A-Z]+$") then return class end
end

local availableAtlases = {}
local function HasAtlas(atlas)
    if availableAtlases[atlas] ~= nil then return availableAtlases[atlas] end
    local available = true
    if C_Texture and type(C_Texture.GetAtlasInfo) == "function" then
        local ok, info = pcall(C_Texture.GetAtlasInfo, atlas)
        available = ok and info ~= nil and info ~= false
    end
    -- Keep a known fallback for this session rather than polling missing art.
    availableAtlases[atlas] = available
    return available
end

local function Smooth(texture)
    texture:SetSnapToPixelGrid(false)
    texture:SetTexelSnappingBias(0)
end

function Appearance:RoleAtlas(icon, isGroup)
    return "groupfinder-icon-role-" .. (isGroup and "large" or "micro") .. "-" .. icon
end

function Appearance:SetRoleGlyph(texture, icon, isGroup, deferStyle)
    texture:SetAtlas(self:RoleAtlas(icon, isGroup), false, "TRILINEAR")
    Smooth(texture)
    if not deferStyle then self:StyleIcon(texture) end
end

function Appearance:RoleMarkup(icon, size, isGroup)
    return IconMarkup(self:RoleAtlas(icon, isGroup), size)
end

function Appearance:IsColorblind()
    return addon.Options and addon.Options:GetColorblindMode() == true or false
end

local listingRevision, listingPalette = 0, {}
local lastPalette, lastColorblind, lastNormalColor, lastNormalR, lastNormalG, lastNormalB
function Appearance:GetListingRevision()
    local palette = RAID_CLASS_COLORS
    local mutedClasses = theme and theme.classColors
    local colorblind = self:IsColorblind()
    local normal = NORMAL_FONT_COLOR
    local normalR, normalG, normalB
    if normal and type(normal.GetRGB) == "function" then
        normalR, normalG, normalB = normal:GetRGB()
    elseif normal then
        normalR, normalG, normalB = normal.r, normal.g, normal.b
    end
    local changed = palette ~= lastPalette or colorblind ~= lastColorblind
        or normal ~= lastNormalColor or normalR ~= lastNormalR or normalG ~= lastNormalG or normalB ~= lastNormalB
    if palette then
        for class, color in pairs(palette) do
            local r, g, b = color and color.r, color and color.g, color and color.b
            local previous = listingPalette[class]
            if not previous then
                previous = {}
                listingPalette[class] = previous
                changed = true
            end
            if previous.color ~= color or previous.r ~= r or previous.g ~= g or previous.b ~= b then
                previous.color, previous.r, previous.g, previous.b = color, r, g, b
                changed = true
                if mutedClasses and muteColor then
                    local mr, mg, mb = muteColor(r, g, b)
                    if mr then
                        local muted = mutedClasses[class] or {}
                        muted.r, muted.g, muted.b = mr, mg, mb
                        mutedClasses[class] = muted
                    else mutedClasses[class] = nil end
                end
            end
        end
    end
    for class in pairs(listingPalette) do
        if not palette or palette[class] == nil then
            listingPalette[class] = nil
            if mutedClasses then mutedClasses[class] = nil end
            changed = true
        end
    end
    lastPalette, lastColorblind = palette, colorblind
    lastNormalColor, lastNormalR, lastNormalG, lastNormalB = normal, normalR, normalG, normalB
    if changed then listingRevision = listingRevision + 1 end
    return listingRevision
end

function Appearance:SetClassIcon(texture, class)
    class = ClassKey(class)
    local atlas = class and "groupfinder-icon-class-" .. class:lower()
    if atlas and HasAtlas(atlas) then
        texture:SetAtlas(atlas, false, "TRILINEAR")
    else
        local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
        if not coords then texture:Hide(); return false end
        texture:SetTexture(CLASS_TEXTURE, "CLAMP", "CLAMP", "TRILINEAR")
        texture:SetTexCoord(unpack(coords))
    end
    Smooth(texture)
    texture:SetDesaturated(false)
    texture:SetVertexColor(1, 1, 1, 1)
    self:StyleIcon(texture)
    texture:Show()
    return true
end

function Appearance:ClassIconMarkup(class, size)
    class = ClassKey(class)
    if not class then return "" end
    size = size or 14
    local atlas = "groupfinder-icon-class-" .. class:lower()
    if HasAtlas(atlas) and type(CreateAtlasMarkup) == "function" then
        return IconMarkup(atlas, size)
    end
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if not coords then return "" end
    return ("|T%s:%d:%d:0:0:256:256:%d:%d:%d:%d|t"):format(CLASS_TEXTURE, size, size,
        coords[1] * 256, coords[2] * 256, coords[3] * 256, coords[4] * 256)
end

function Appearance:CreateRoleBadge(parent, size, listingCorner, classRoleLayout)
    local badge = CreateFrame("Frame", nil, parent)
    badge:SetSize(size, size)
    local circle = badge:CreateTexture(nil, "ARTWORK", nil, 1)
    circle:SetPoint("CENTER")
    Smooth(circle)
    local glyph = badge:CreateTexture(nil, "ARTWORK", nil, 3)
    Smooth(glyph)

    local reusable, lastIcon, lastClass, lastGroup, lastPortrait, lastColorblind
    local lastR, lastG, lastB, wasStacked
    function badge:SetRole(role, class, isGroup, portraitSize, keepRoleColor)
        class = ClassKey(class)
        local key = role and role.key
        local icon = role and role.icon or ROLE_ICONS[key]
        if not icon then
            reusable = false
            circle:Hide(); glyph:Hide()
            return false
        end
        local colorblind = not keepRoleColor and Appearance:IsColorblind()
        local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if color and theme and theme.classColors then color = theme.classColors[class] or color end
        local r, g, b = color and color.r, color and color.g, color and color.b
        local portrait = portraitSize or size
        if reusable and lastIcon == icon and lastClass == class and lastGroup == isGroup
            and lastPortrait == portrait and lastColorblind == colorblind
            and lastR == r and lastG == g and lastB == b then return true end
        reusable = false
        local accessible = colorblind and Appearance:SetClassIcon(circle, class)
        local stacked = accessible and classRoleLayout
        glyph:ClearAllPoints()
        local glyphSize = color and size - 6 or size
        if stacked then
            if not wasStacked then
                circle:ClearAllPoints()
                circle:SetPoint("TOP", badge, "CENTER", 0, stacked.height / 2)
            end
            circle:SetSize(stacked.classSize, stacked.classSize)
            glyph:SetSize(stacked.roleSize, stacked.roleSize)
            glyph:SetPoint("TOP", circle, "BOTTOM", 0, -stacked.gap)
        elseif wasStacked then
            circle:ClearAllPoints()
            circle:SetPoint("CENTER")
        end
        wasStacked = stacked
        if accessible then
            -- Match the normal badge's perceived size rather than equating
            -- texture bounds, and keep the plain role overlay easy to read.
            if not stacked then
                local classSize = math.floor((portrait - 2) * COLORBLIND_CLASS_SCALE + 0.5)
                local roleSize = math.floor(glyphSize * COLORBLIND_ROLE_SCALE + 0.5)
                circle:SetSize(classSize, classSize)
                glyph:SetSize(roleSize, roleSize)
                if listingCorner then
                    glyph:SetPoint("BOTTOMRIGHT", circle, "BOTTOMRIGHT", 0, -1)
                else
                    glyph:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT")
                end
            end
            Appearance:SetRoleGlyph(glyph, icon, false, true)
            if stacked then
                glyph:SetDesaturated(false)
                glyph:SetVertexColor(1, 1, 1, 1)
                Appearance:StyleIcon(glyph)
            else
                glyph:SetDesaturated(true)
                glyph:SetVertexColor(1, 0.96, 0.86, 1)
            end
        else
            if listingCorner and isGroup and color and size == 16 and not colorblind then glyphSize = 12 end
            glyph:SetSize(glyphSize, glyphSize)
            circle:SetShown(color ~= nil)
            if color then
                local classAtlas = "groupfinder-icon-class-color-" .. class:lower()
                if HasAtlas(classAtlas) then
                    circle:SetAtlas(classAtlas, false, "TRILINEAR")
                    circle:SetVertexColor(1, 1, 1, 1)
                    Appearance:StyleIcon(circle)
                else
                    circle:SetAtlas("CircleMask", false, "TRILINEAR")
                    circle:SetVertexColor(color.r, color.g, color.b, 1)
                    if theme and theme.mutedColors and type(circle.SetDesaturation) == "function" then circle:SetDesaturation(0) end
                end
                circle:SetSize(size - 2, size - 2)
            end
            glyph:SetPoint("CENTER")
            Appearance:SetRoleGlyph(glyph, icon, not color and isGroup, true)
            local monochrome = colorblind and not classRoleLayout
            glyph:SetDesaturated(monochrome)
            glyph:SetVertexColor(1, 1, 1, 1)
            if not monochrome then Appearance:StyleIcon(glyph) end
        end
        glyph:Show()
        reusable = true
        lastIcon, lastClass, lastGroup, lastPortrait = icon, class, isGroup, portrait
        lastColorblind, lastR, lastG, lastB = colorblind, r, g, b
        return reusable
    end
    return badge
end

