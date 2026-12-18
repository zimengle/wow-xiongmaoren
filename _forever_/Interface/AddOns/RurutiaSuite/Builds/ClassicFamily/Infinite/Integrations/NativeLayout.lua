local _, ns = ...
if ns.Build.GetID() ~= "classic-infinite" then return end

local isLoaded = ns.Compat.IsAddOnLoaded
ns.InfiniteUsesNativeLayout = not (isLoaded("EllesmereUI") or isLoaded("NDui") or isLoaded("ElvUI"))
