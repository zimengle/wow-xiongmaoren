-- In WoW Forever, Blizzard blocks addons from reading COMBAT_LOG_EVENT_UNFILTERED (CLEU), 
-- so you cannot directly parse combat log killing blow or pet overkill events. Instead, 
-- you must infer the killing blow by matching the victim's death (UNIT_DIED) against recent 
-- hostile targets you or your pet engaged, then verifying that your battleground scoreboard 
-- killing blow count increased.

local frame = CreateFrame("Frame")
local KB_SOUND_ID = 8959 -- 8959 = Raid Warning, 12867 = PvP Flag Taken, 8459 = Level Up

local sessionKills = 0
local bgKillingBlows = 0

local function GetCurrentBGKillingBlows()
    if not C_PvP or not C_PvP.GetScoreInfo then return nil end
    local numScores = GetNumBattlefieldScores()
    for i = 1, numScores do
        local info = C_PvP.GetScoreInfo(i)
        if info and info.name and not (issecretvalue and issecretvalue(info.name)) then
            if Ambiguate(info.name, "short") == UnitName("player") then
                if info.killingBlows and not (issecretvalue and issecretvalue(info.killingBlows)) then
                    return info.killingBlows
                end
            end
        end
    end
    return nil
end

local function AnnounceKill(countLabel)
    PlaySound(KB_SOUND_ID, "Master")
    print("|cff00ff00[KB Alert]|r Killing Blow! (" .. countLabel .. ")")
end

frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("UPDATE_BATTLEFIELD_SCORE")
frame:RegisterEvent("PLAYER_PVP_KILLS_CHANGED")

frame:SetScript("OnEvent", function(_, event)
    local _, instanceType = IsInInstance()
    if instanceType ~= "pvp" then return end

    if event == "PLAYER_ENTERING_WORLD" then
        sessionKills = GetPVPSessionStats() or 0
        bgKillingBlows = 0
        RequestBattlefieldScoreData()

    elseif event == "PLAYER_PVP_KILLS_CHANGED" then
        -- Triggers immediately on PvP kill credit and requests fresh scoreboard data
        RequestBattlefieldScoreData()
        local newSessionKills = GetPVPSessionStats() or 0
        if newSessionKills > sessionKills then
            sessionKills = newSessionKills
            -- Check if scoreboard KB count already updated; otherwise wait for UPDATE_BATTLEFIELD_SCORE
            local currentKBs = GetCurrentBGKillingBlows()
            if currentKBs and currentKBs > bgKillingBlows then
                bgKillingBlows = currentKBs
                AnnounceKill("BG KBs: " .. bgKillingBlows)
            end
        end

    elseif event == "UPDATE_BATTLEFIELD_SCORE" then
        local currentKBs = GetCurrentBGKillingBlows()
        if currentKBs and currentKBs > bgKillingBlows then
            bgKillingBlows = currentKBs
            AnnounceKill("BG KBs: " .. bgKillingBlows)
        end
    end
end)

