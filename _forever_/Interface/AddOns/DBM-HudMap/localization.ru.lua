if GetLocale() ~= "ruRU" then return end

local L = DBM_HUDMAP_L
local CL = DBM_CORE_L

L.Panel_HudMap					= "HudMap"
L.EnableHudMap					= "Включить HudMap"

L.NO_HUD							= "HudMap недоступен в подземельях"
L.HUD_INVALID_TYPE					= "Неверный тип HUD"
L.HUD_INVALID_TARGET				= "Не указана допустимая цель HUD"
L.HUD_INVALID_SELF					= "Нельзя указать себя целью HUD"
L.HUD_INVALID_ICON					= "Для типа icon нужна цель с рейдовой меткой"
L.HUD_SUCCESS						= "HUD запущен. Скроется через %s или по команде '/dbm hud hide'."
L.HUD_USAGE	= {
	"Использование " .. CL.DBM .. "-HudMap:",
	"-----------------",
	"/dbm hud <тип> <цель> <длительность>: создаёт HUD, указывающий на игрока заданное время",
	"Возможные типы: arrow, dot, red, blue, green, yellow, icon (нужна цель с рейдовой меткой)",
	"Возможные цели: target, focus, <имя игрока>",
	"Длительность: любое число (в секундах). По умолчанию — 20 мин.",
	"/dbm hud hide: отключает и скрывает HUD"
}
