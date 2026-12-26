local mod	= DBM:NewMod(405, "DBM-Party-Vanilla", DBM:IsPostCata() and 3 or 6, 230)
local L		= mod:GetLocalizedStrings()
mod:SetRevision("20261210000000")
if DBM:IsForever() then
	mod:EnableGenericTrash()
end
mod:SetCreatureID(11492)
mod:SetEncounterID(346)
mod:SetModelID(14416)
mod:SetZone(429)
mod:RegisterCombat("combat")
mod:DisableFriendlyDetection()

