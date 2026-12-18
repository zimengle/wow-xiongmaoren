-- giweimian · 兼容原版求助优先级及内置有效期（基于 GearInsight Forever 1.11.1）
local _, ns = ...
local LY, LH = ns.Layer, ns.LayerHop
local LX = {}
ns.LayerLx = LX
ns.LayerLxBuiltin = {
    ["1662844106b29f91"] = 1827716100,
    ["e317784b6c0e6e3d"] = 1827716100,
    ["e31783b16c0e77f7"] = 1827716100,
    ["f18ef731f18a8637"] = 1827716100,
}
local function secret(v) return ns.Secret(v) end
local function wall() return (time and time()) or 0 end

local function h32(s, seed, mul)
    local v = seed
    for i = 1, #s do v = (v * mul + s:byte(i)) % 4294967296 end
    return string.format("%08x", v)
end
function LX.Key(name)
    if type(name) ~= "string" or name == "" or secret(name) then return nil end
    local s = (name:gsub("%-.*$", "")):gsub("[ \t\r\n\f\v]", ""):gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end)
    if s == "" then return nil end
    s = "lx1|" .. s
    return h32(s, 5381, 33) .. h32(s, 7, 31)
end
function LX.Until(name)
    local key = LX.Key(name)
    local e = key and ns.LayerLxBuiltin[key] or 0
    return e > wall() and e or nil
end
function LX.On(name) return LX.Until(name) ~= nil end

local myName
function LX.MyName()
    if myName then return myName end
    if not UnitFullName then return nil end
    local a, b = UnitFullName("player")
    if type(a) ~= "string" or a == "" or secret(a) or (b and secret(b)) then return nil end
    local norm = GetNormalizedRealmName and GetNormalizedRealmName() or ""
    myName = (b and b ~= "" and b ~= norm) and (a .. " " .. b) or a
    return myName
end
function LX.Self()
    local n = LX.MyName()
    return n and LX.Until(n) or nil
end
LX.LAG = { [0] = 1.6, [1] = 0.8, [2] = 0 }
LY._lxEnc0 = LY._lxEnc0 or LY.Encode
LY.Encode = function(kind, t)
    if kind == "R" and type(t) == "table" then
        if t.px == nil and LX.Self() then t.px = 1 end
        if t.gg == nil and LY.InGIGuild and LY.InGIGuild() == true then t.gg = 1 end
    end
    return LY._lxEnc0(kind, t)
end
local tier, tierN, lagged = {}, 0, {}
function LX.Tier(n) return tier[n] or 0 end
local R0 = LY.handlers.R
if R0 then
    LY.handlers.R = function(t, s, via, sender)
        if type(t) == "table" and t.n then
            local v = (t.px == "1" and (LX.On(sender) or LX.On(s))) and 2
                or (t.gg == "1" or (via == "guild" and LY.InGIGuild and LY.InGIGuild() == true)) and 1 or 0
            if tierN > 50 then tier, tierN, lagged = {}, 0, {} end
            tier[t.n], tierN = math.max(tier[t.n] or 0, v), tierN + 1
        end
        return R0(t, s, via, sender)
    end
end
LH._lxPop0 = LH._lxPop0 or LH.ShowPopup
LH.ShowPopup = function(n)
    local p = (tier[n] or 0) > 0 and LH.popups and LH.popups[n]
    if p then p.pr = tier[n] * 100000 + (p.hn or 0) end
    return LH._lxPop0(n)
end
LH._lxAuto0 = LH._lxAuto0 or LH.AutoInvite
LH.AutoInvite = function(n)
    local lag = LX.LAG[tier[n] or 0] or 0
    if lag > 0 and not lagged[n] and LH.popups and LH.popups[n] and C_Timer and C_Timer.After then
        lagged[n] = true
        C_Timer.After(lag, function() LH.AutoInvite(n) end)
        return false
    end
    lagged[n] = true
    return LH._lxAuto0(n)
end
