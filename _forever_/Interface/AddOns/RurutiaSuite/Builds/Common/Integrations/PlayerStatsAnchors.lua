local _, ns = ...
if not ns.PlayerStatsAdapter then return end

ns.PlayerStatsAnchorGlobals = {
    screen = "UIParent",
    blizzard = "PlayerFrame",
    ellesmere = "EllesmereUIUnitFrames_Player",
    elvui = "ElvUF_Player",
    ndui = "oUF_Player",
}

if ns.Build.Is("classic-infinite") then
    function ns.PlayerStatsAdapter:GetDefaultX()
        return ns.Compat.IsAddOnLoaded("EllesmereUI") and -217 or -272
    end
end
