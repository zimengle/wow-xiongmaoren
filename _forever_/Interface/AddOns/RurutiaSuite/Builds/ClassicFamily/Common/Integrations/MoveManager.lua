local _, RS = ...

if not RS.Build.IsFamily("classic") then return end

RS.ClassicUI.moveWindowAddon = "EllesmereUI"
function RS.ClassicUI.CollectMoveWindows(adapter, add, listen)
    local eui = adapter.globals.EllesmereUI
    if eui and adapter.isAddonLoaded("EllesmereUI") and type(eui.GetUnlockModeTopBarAnchor) == "function" then
        if listen then listen(eui, eui.RegisterUnlockModeListener, eui.UnregisterUnlockModeListener) end
        local ok,frame = pcall(eui.GetUnlockModeTopBarAnchor,eui)
        if ok then add(frame) end
    end
end

local providers = {
    {
        id = "ndui", addon = "NDui", name = "NDui", buttonLabel = "NDui",
        macro = "/mm", directKey = "NDUI_MOVER", openLabel = "打开NDui",
        canMove = true, settingsKind = "ndui", lockKind = "ndui",
    },
    {
        id = "elvui", addon = "ElvUI", name = "ElvUI", buttonLabel = "ElvUI",
        macro = "/emove", directKey = "ACECONSOLE_EMOVE", openLabel = "打开ElvUI",
        canMove = true, settingsKind = "elvui",
    },
    {
        id = "cell", addon = "Cell", name = "Cell", openLabel = "打开Cell",
        canMove = false, settingsKind = "cell",
    },
}

if RS.Build.Is("classic-infinite") then
    local function inCombat(adapter)
        local check = adapter.globals.InCombatLockdown
        return check and check()
    end

    local function ellesActive(adapter)
        local ui = adapter.globals.EllesmereUI
        return ui and ui.IsUnlockModeActive and ui:IsUnlockModeActive() == true
    end

    local function applyElles(adapter, value)
        if inCombat(adapter) then return false end
        local ui = adapter.globals.EllesmereUI
        if not ui then return false end
        if value and ui.EnsureUnlockCore then ui:EnsureUnlockCore() end
        if not ui.IsUnlockModeActive then return false end
        if ellesActive(adapter) == value then return true end
        if value then
            ui:OpenUnlockMode()
            return ellesActive(adapter)
        end
        -- Elles owns the save/discard prompt for pending edits.
        ui:ToggleUnlockMode()
        return true
    end

    local function setElles(adapter, value)
        local ok, changed = pcall(applyElles, adapter, value)
        return ok and changed
    end

    providers[#providers + 1] = {
        id = "ellesmereui", addon = "EllesmereUI", name = "EllesmereUI", buttonLabel = "EllesUI",
        canMove = true, includeInAll = true, getState = ellesActive,
        checkMove = function(adapter)
            local ui = adapter.globals.EllesmereUI
            return ui and (ui.EnsureUnlockCore or (ui.OpenUnlockMode and ui.ToggleUnlockMode))
        end,
        unlock = function(adapter) return setElles(adapter, true) end,
        lock = function(adapter) return setElles(adapter, false) end,
    }

    local function capProfile(adapter)
        local frame = adapter.globals.CappingFrame
        local profile = frame and frame.db and frame.db.profile
        if profile and frame.mover and type(frame.UpdateProfile) == "function" then
            return profile, frame
        end
    end

    local function setCap(adapter, locked)
        local profile, frame = capProfile(adapter)
        if not profile or inCombat(adapter) then return false end
        local previous = profile.lock
        profile.lock = locked
        if pcall(frame.UpdateProfile, frame) and frame.mover:IsShown() == not locked then return true end
        profile.lock = previous
        pcall(frame.UpdateProfile, frame)
        return false
    end

    providers[#providers + 1] = {
        id = "capping", addon = "Capping", name = "Capping", buttonLabel = "Capping",
        canMove = true, includeInAll = true,
        checkMove = function(adapter)
            local profile, frame = capProfile(adapter)
            return profile and profile.position and frame.defaultProfile
                and profile.position[5] == frame.defaultProfile.position[5]
        end,
        getState = function(adapter)
            local profile, frame = capProfile(adapter)
            return profile and not profile.lock and frame.mover:IsShown()
        end,
        unlock = function(adapter) return setCap(adapter, false) end,
        lock = function(adapter) return setCap(adapter, true) end,
    }

    local function configureBW(adapter, open)
        if inCombat(adapter) then return false end
        local globals = adapter.globals
        if open and not adapter.isAddonLoaded("BigWigs_Plugins") then
            local load = globals.C_AddOns and globals.C_AddOns.LoadAddOn or globals.LoadAddOn
            if not load or not pcall(load, "BigWigs_Plugins") or not adapter.isAddonLoaded("BigWigs_Plugins") then
                return false
            end
        end
        local bw = globals.BigWigs
        if not bw or type(bw.SendMessage) ~= "function" then return false end
        if open and not pcall(bw.Enable, bw) then return false end
        -- Without a mode filter every loaded BW anchor group participates.
        return pcall(bw.SendMessage, bw, open and "BigWigs_StartConfigureMode" or "BigWigs_StopConfigureMode")
    end

    providers[#providers + 1] = {
        id = "bigwigs", addon = "BigWigs", name = "BigWigs", buttonLabel = "BigWigs",
        canMove = true, includeInAll = false,
        unlock = function(adapter) return configureBW(adapter, true) end,
        lock = function(adapter) return configureBW(adapter, false) end,
    }

    local function tracker(adapter)
        local api = adapter.globals.EkklesAuraTracker
        if api and api.ready and api.db and type(api.SetLocked) == "function" then return api end
    end

    local function setLocked(adapter, locked)
        local api = tracker(adapter)
        local inCombat = adapter.globals.InCombatLockdown
        if not api or (inCombat and inCombat()) then return false end
        return pcall(api.SetLocked, api, locked) and api.db.locked == locked and not api.movingGroup
    end

    providers[#providers + 1] = {
        id = "ekkles", addon = "EkklesAuraTracker", name = "Ekkles AuraTracker",
        buttonLabel = "Ekkles", canMove = true,
        checkMove = function(adapter) return tracker(adapter) ~= nil end,
        getState = function(adapter)
            local api = tracker(adapter)
            return api and api.db.locked == false and not api.movingGroup
        end,
        unlock = function(adapter) return setLocked(adapter, false) end,
        lock = function(adapter) return setLocked(adapter, true) end,
    }
end

local index = 1
while index <= #providers do
    RS:RegisterExternalMoveProvider(providers[index])
    index = index + 1
end
