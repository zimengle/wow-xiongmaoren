local _, ns = ...

if not (ns.Build and ns.Build.Is and ns.Build.Is("classic-infinite")) then return end

local Adapter = { family = "classic", timerDefaults = { x = -186, y = -104 } }

function Adapter:GetTimerAnchorTarget(profile)
    return self:GetRootFrame()
end

function Adapter:MigrateTimerPosition(profile)
    if profile.positionVersion == 2 then return end
    local x, y = rawget(profile, "x"), rawget(profile, "y")
    if profile.positionVersion == 1 then
        -- v1 used player-frame offsets unless anchorToPlayer was explicitly false.
        if rawget(profile, "anchorToPlayer") ~= false then
            rawset(profile, "x", nil)
            rawset(profile, "y", nil)
        end
    elseif (x == nil or x == -186 or x == -190) and (y == nil or y == -104 or y == -110) then
        rawset(profile, "x", nil)
        rawset(profile, "y", nil)
    elseif x ~= nil or y ~= nil then
        profile.x, profile.y = x or -186, y or -104
    end
    rawset(profile, "anchorToPlayer", nil)
    profile.positionVersion = 2
end

function Adapter:GetRootFrame()
    return _G.UIParent
end

function Adapter:GetTime()
    return type(_G.GetTime) == "function" and _G.GetTime() or 0
end

function Adapter:IsInCombatLockdown()
    return type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() and true or false
end

function Adapter:IsPlayerInCombat()
    return type(_G.UnitAffectingCombat) == "function" and _G.UnitAffectingCombat("player") and true or false
end

function Adapter:GetAlertFontPath()
    if ns.Font and type(ns.Font.GetFontPath) == "function" then return ns.Font:GetFontPath() end
    return "Interface\\AddOns\\RurutiaSuite\\Media\\Fonts\\Rurutia.ttf"
end

function Adapter:GetTimerFontPath()
    if ns.Font and type(ns.Font.GetCombatTimerFontPath) == "function" then
        return ns.Font:GetCombatTimerFontPath()
    end
    return self:GetAlertFontPath()
end

function Adapter:ApplyFont(fontString, path, size, flags)
    if ns.Font and type(ns.Font.ApplyFontString) == "function" then
        return ns.Font:ApplyFontString(fontString, path, size, flags)
    end
    if fontString and type(fontString.SetFont) == "function" then
        return fontString:SetFont(path, size, flags) ~= false
    end
    return false
end

ns.CombatReminderAdapter = Adapter

-- Register with the existing global move controls; the shared view owns overlays.
ns:RegisterMoveProvider({
    name = "CombatReminder",
    reset = "ResetPositions",
    isMovable = function(module)
        if not module or not module:IsEnabled() then return false end
        local profile = module:GetProfile()
        return profile and ((profile.alert and profile.alert.enabled == true)
            or (profile.timer and profile.timer.enabled == true)) or false
    end,
})
