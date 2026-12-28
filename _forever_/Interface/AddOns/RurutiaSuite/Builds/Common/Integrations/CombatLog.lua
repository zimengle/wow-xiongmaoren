local _, ns = ...
local API = ns.CombatLogAdapter
if not API then return end

-- Probe live controllers only. Stale SavedVariables do not own a recorder.
local function MRT()
    local mrt = _G.GMRT and GMRT.AddonLoaded and GMRT or _G.GExRT
    local module = mrt and mrt.AddonLoaded and mrt.A and mrt.A.AutoLogging
    if type(module) == "table" and type(VMRT) == "table" and type(module.Disable) == "function"
        and (VMRT.Logging == nil or type(VMRT.Logging) == "table") then
        return module, VMRT.Logging
    end
end

local function Elles()
    if not EUI_CLIENT_BLOCKED and type(_EUI_AutoLogging_Check) == "function" and EllesmereUIDB
        and type(EllesmereUIDB.autoLogging) == "table" then
        return EllesmereUIDB.autoLogging
    end
end

function API.ExternalStatus()
    local module, db = MRT()
    local elles = Elles()
    local a, b
    if module then a = not not (db and db.enabled) end
    if elles then b = not not elles.enabled end
    return a, b
end

local function BWSettings()
    if BigWigs and BigWigs.GetPlugin then
        local ok, plugin = pcall(BigWigs.GetPlugin, BigWigs, "Transcriptor", true)
        if ok and plugin and plugin.db then return plugin.db.global, true end
    end
    -- BW_TR is load-on-demand. Ignore leftovers after uninstall or disable.
    local namespaces = BigWigsLoader and BigWigs3DB and BigWigs3DB.namespaces
    local saved = namespaces and namespaces.BigWigs_Plugins_Transcriptor
    if not saved or not C_AddOns or not C_AddOns.GetAddOnEnableState then return end
    local name = "BigWigs_Transcriptor"
    local guid = UnitGUID and UnitGUID("player")
    if C_AddOns.GetAddOnInfo(name) and C_AddOns.GetAddOnEnableState(name, guid) == 2 then
        return saved.global, false
    end
end

function API.Controller(prefix)
    if prefix == "tr" then
        local db = BWSettings()
        if db and db.enable and db.enable ~= "none" then return "BW_TR" end
    else
        local mrt, elles = API.ExternalStatus()
        if mrt then return elles and "MRT 和 Elles" or "MRT" end
        if elles then return "Elles" end
    end
end

-- Use the plugin's own setter once on explicit acceptance. GetPlugin exposes
-- only the DB. Changing it alone leaves BW's ENCOUNTER_END listener running.
local function DisableBW()
    local db, live = BWSettings()
    if not db then return false end
    if live then
        local panel = BigWigs:GetPluginOptions().Transcriptor[2]
        panel.options().args.enable.set({ "enable" }, "none")
    else
        db.enable = "none"
    end
    return db.enable == "none"
end

function API.TakeOver(prefix)
    if prefix == "tr" then
        local ok, disabled = pcall(DisableBW)
        return ok and disabled
    end
    local module, db = MRT()
    local elles = Elles()
    local disableMRT = db and db.enabled
    -- Neither upstream publishes its pending stop handle. MRT schedules
    -- a final zone check on Disable; Elles keeps its private 30s timer
    -- even when logging has already been stopped by hand.
    local delay = disableMRT and 2.1 or 0
    if elles and elles.enabled and elles.delaystop ~= false then delay = 30.1 end
    if disableMRT then
        db.enabled = nil
        if not pcall(module.Disable, module) then
            db.enabled = true
            pcall(module.Enable, module)
            return false
        end
    end
    if elles and elles.enabled then
        elles.enabled = false
        if not pcall(_EUI_AutoLogging_Check) then
            elles.enabled = true
            pcall(_EUI_AutoLogging_Check)
            if disableMRT then
                db.enabled = true
                pcall(module.Enable, module)
            end
            return false
        end
    end
    local check = disableMRT and module.options and module.options.enableChk
    if check and check.SetChecked then pcall(check.SetChecked, check, false) end
    return not API.Controller(prefix), delay
end

-- Same fallback as BW_TR for bosses with no native encounter ID.
local messages = { "BigWigs_OnBossEngage", "BigWigs_OnBossWin", "BigWigs_OnBossWipe" }
function API.BindBossMessages(module, enabled)
    local loader = BigWigsLoader
    if not loader or not loader.RegisterMessage or not loader.UnregisterMessage then return end
    if (module.bwBound == true) == enabled then return end
    for _, event in ipairs(messages) do
        if enabled then
            loader.RegisterMessage(module, event, "OnBossMessage")
        else
            loader.UnregisterMessage(module, event)
        end
    end
    module.bwBound = enabled
end
