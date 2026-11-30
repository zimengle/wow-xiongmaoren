-- Forever: "Click the alert to target the player" (CurseForge request: click the "Targeting
-- you!" alert to target that player instead of hunting for him). Off by default.
--
-- Targeting needs a secure button, like the rows of the Spy window. A secure button lies over
-- the alert, on its own (not a child of the alert: the alert would then become protected and
-- could no longer be shown or resized in combat), and runs the same macro as the rows. The
-- game forbids changing what a secure button targets during combat, so the button only exists
-- out of combat: it is put away when combat starts, or a click could target an earlier player.
-- Any alert that names a player near you works: Kill on Sight, stealth, watched player or
-- guild, an enemy targeting you, a detection to announce. While the button is up, the alert
-- catches the clicks that would reach the world under it; a click that has an announcement
-- waiting (Announce.lua) also opens the chat line, as a click on the alert did before.

local AceLocale = LibStub("AceLocale-3.0")
local L = AceLocale:GetLocale("Spy")
local Guard = Spy.ForeverGuard

local TICK = 0.1

Spy.AlertTarget = nil   -- Spy's key of the player the alert names, nil when it names none
Spy.AlertTargetStats = { clicks = 0, putAway = 0 }

local function enabled()
	return Spy.db and Spy.db.profile and Spy.db.profile.ClickAlertToTarget == true
end

local function display(name)
	return (name:gsub("%-", " "))
end

local button
local function getButton()
	if button or InCombatLockdown() then
		return button
	end
	button = CreateFrame("Button", "SpyAlertTargetButton", UIParent, "SecureActionButtonTemplate")
	button:RegisterForClicks("AnyDown", "AnyUp")
	button:SetAttribute("type1", "macro")
	button:Hide()
	-- The secure template acts on the press or on the release (ActionButtonUseKeyDown):
	-- this runs once per click, on the edge it acts on.
	button:SetScript("PreClick", Guard("AlertTargetClick", function(self, mouse, down)
		if mouse ~= "LeftButton" then
			return
		end
		local ok, onDown = pcall(C_CVar.GetCVarBool, "ActionButtonUseKeyDown")
		if (down and true or false) ~= (ok and Spy:Readable(onDown) and true or false) then
			return
		end
		Spy.AlertTargetStats.clicks = Spy.AlertTargetStats.clicks + 1
		Spy.LastAlertTargetClick = { name = self.playerName, when = time() }
		if Spy.AnnouncePending then
			Spy:AnnouncePending()
		end
	end))
	button:SetScript("OnEnter", function(self)
		if self.playerName then
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetText(L["AlertClickToTarget"]:format(display(self.playerName)), 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	button:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	return button
end

local hooked
local function hookAlert(alert)
	if hooked or not alert then
		return
	end
	hooked = true
	alert:HookScript("OnHide", function()
		if Spy.RestartingAlert then
			return -- our own flash restarting the same alert
		end
		Spy.AlertTarget = nil
	end)
end

local function putAway(b)
	if b:IsShown() then
		b:Hide()
	end
	b.playerName = nil
end

-- Out of combat only. Places the button over the alert from its screen rectangle (no anchor
-- to the alert, so the alert stays free to move and resize).
function Spy:UpdateAlertTargetButton()
	if InCombatLockdown() then
		return
	end
	local alert = Spy.AlertWindow
	hookAlert(alert)
	local name = Spy.AlertTarget
	local want = enabled() and name and alert and alert:IsShown()
		and Spy.db.profile.DisplayWarnings ~= "Moveable"
	local b = want and getButton() or button
	if not b then
		return
	end
	if not want then
		putAway(b)
		return
	end
	local left, bottom, width, height = alert:GetRect()
	local factor = (alert:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
	if not (Spy:Readable(left) and Spy:Readable(bottom) and Spy:Readable(width) and Spy:Readable(height)) then
		putAway(b)
		return
	end
	local macro = Spy:TargetMacro(name)
	if b:GetAttribute("macrotext") ~= macro then
		b:SetAttribute("macrotext", macro)
	end
	b.playerName = name
	b:ClearAllPoints()
	b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * factor, bottom * factor)
	b:SetSize(width * factor, height * factor)
	b:SetFrameStrata(alert:GetFrameStrata() or "MEDIUM")
	b:SetFrameLevel((alert:GetFrameLevel() or 0) + 10)
	if not b:IsShown() then
		b:Show()
	end
end

-- name: Spy's key of the player the alert now names, or nil.
function Spy:SetAlertTarget(name)
	if type(name) == "string" and name ~= "" and not name:find("^<") then
		Spy.AlertTarget = name
	else
		Spy.AlertTarget = nil
	end
	Spy:UpdateAlertTargetButton()
end

-- Spy's own alerts: a Kill on Sight player or a stealthed one near you names a player; a
-- guild ("<Guild>") or a player seen by someone else far away does not.
local PLAYER_ALERTS = { kos = true, stealth = true, prowl = true }
local baseShowAlert = Spy.ShowAlert
function Spy:ShowAlert(kind, name, ...)
	local result = baseShowAlert(self, kind, name, ...)
	if Spy.AlertType == kind then
		Spy:SetAlertTarget(PLAYER_ALERTS[kind] and name or nil)
	end
	return result
end

-- Combat: PLAYER_REGEN_DISABLED comes just before the lockdown, the last moment the button
-- can still be put away.
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_REGEN_DISABLED")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
watcher:SetScript("OnEvent", Guard("AlertTargetCombat", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then
		if button and button:IsShown() then
			Spy.AlertTargetStats.putAway = Spy.AlertTargetStats.putAway + 1
		end
		if button then
			putAway(button)
		end
	else
		Spy:UpdateAlertTargetButton()
	end
end))
local update = Guard("AlertTargetUpdate", function() Spy:UpdateAlertTargetButton() end)
local elapsedSince = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
	elapsedSince = elapsedSince + (elapsed or 0)
	if elapsedSince < TICK then
		return
	end
	elapsedSince = 0
	if button or enabled() then
		update()
	end
end)

function Spy:AlertTargetReport()
	local s, last = Spy.AlertTargetStats, Spy.LastAlertTargetClick
	return ("Click the alert to target: %s | ready for: %s | clicks: %d | put away at combat start: %d%s"):format(
		enabled() and "on" or "off",
		button and button:IsShown() and button.playerName or "nobody",
		s.clicks, s.putAway,
		last and (" | last: %s, %ss ago"):format(tostring(last.name), time() - last.when) or "")
end

local alerts = Spy.options and Spy.options.args.AlertOptions and Spy.options.args.AlertOptions.args
if alerts then
	alerts.ClickAlertToTarget = {
		name = L["ClickAlertToTarget"],
		desc = L["ClickAlertToTargetDescription"],
		type = "toggle",
		order = 9.7,
		width = "full",
		get = function() return enabled() end,
		set = function(_, value)
			Spy.db.profile.ClickAlertToTarget = value and true or false
			Spy:UpdateAlertTargetButton()
		end,
	}
end
