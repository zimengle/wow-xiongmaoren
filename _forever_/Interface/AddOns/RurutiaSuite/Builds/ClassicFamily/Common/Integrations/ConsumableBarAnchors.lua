local _, ns = ...

local Resolver = {}
local INFINITE_ELLESMERE_OTHER_DEFAULTS = {
    selfPoint = "BOTTOMLEFT", anchorPoint = "BOTTOM", xOffset = 227, yOffset = 72,
    growDirection = "RIGHT", wrapDirection = "UP",
}
local INFINITE_NATIVE_OTHER_DEFAULTS = {
    selfPoint = "BOTTOMLEFT", anchorPoint = "BOTTOM", xOffset = 266.2, yOffset = 94,
    growDirection = "RIGHT", wrapDirection = "UP",
}

function Resolver:GetGroupDefaults(groupKey)
    if groupKey == "other" and ns.Build.GetID() == "classic-infinite" then
        if ns.Compat.IsAddOnLoaded("EllesmereUI") then
            return INFINITE_ELLESMERE_OTHER_DEFAULTS
        end
        return INFINITE_NATIVE_OTHER_DEFAULTS
    end
end

local PLAYER_FRAME_CANDIDATES = {
    "ElvUF_Player",
    "EllesmereUIUnitFrames_Player",
    "SUFUnitplayer",
    "UUF_Player",
    "MSUF_player",
    "EQOLUFPlayerFrame",
    "oUF_Player",
    "PlayerFrame",
}

local function IsVisible(frame)
    if frame and type(frame.IsVisible) == "function" then return frame:IsVisible() end
    return frame and (type(frame.IsShown) ~= "function" or frame:IsShown())
end

function Resolver:VisitVisiblePlayerFrames(visit, context)
    for _, name in ipairs(PLAYER_FRAME_CANDIDATES) do
        local frame = _G[name]
        if IsVisible(frame) then visit(frame, context) end
    end
end

function Resolver:Resolve(preferredName)
    -- A group without an explicit anchorFrame belongs to the screen, not to
    -- whichever player frame happens to be loaded first.
    if not preferredName then return _G.UIParent end
    if IsVisible(_G[preferredName]) then return _G[preferredName] end
    local index
    for index = 1, #PLAYER_FRAME_CANDIDATES do
        local frame = _G[PLAYER_FRAME_CANDIDATES[index]]
        if IsVisible(frame) then
            return frame
        end
    end
    return _G.UIParent
end

function Resolver:GetCandidateCount()
    return #PLAYER_FRAME_CANDIDATES
end

function Resolver:GetPotionAlignment(anchor, bar)
    if not anchor or anchor ~= _G.EllesmereUIUnitFrames_Player then return end
    local health = anchor.Health
    if not health then return end
    local left, width, anchorLeft = health:GetLeft(), health:GetWidth(), anchor:GetLeft()
    if not left or not width or width <= 0 or not anchorLeft then return end
    local barScale = bar:GetEffectiveScale()
    local healthRatio = health:GetEffectiveScale() / barScale
    local anchorRatio = anchor:GetEffectiveScale() / barScale
    return left * healthRatio - anchorLeft * anchorRatio
end

function Resolver:IsOverlayAddon(name)
    return name == "EllesmereUIBags" or name == "EllesmereUIOptions"
end

function Resolver:VisitOverlayWindows(visit, module)
    visit(module, _G.EUI_Bags)
    visit(module, _G.EUI_BankFrame)
    visit(module, _G.EllesmereUIFrame)
end

-- Both client families load this file. Move labels use the same player frames
-- as the Classic consumable bar, independently of that module's availability.
ns.PlayerFrameAnchorResolver = Resolver
if ns.Build and ns.Build.IsFamily and ns.Build.IsFamily("classic") then
    ns.ConsumableBarAnchorResolver = Resolver
end
