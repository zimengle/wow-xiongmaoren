-- giweimian · 公会名单与集合（基于 GearInsight Forever 1.11.1）
local _, ns = ...
local LY = ns.Layer
if not LY then return end
local L = ns.L

local LG = {}
ns.LayerGuild = LG
LG.REQ_GAP = 60
LG.requests = {}
LG.lastReq = -1e9

local function now() return (GetTime and GetTime()) or 0 end
local function me() return UnitName and UnitName("player") or "?" end

-- ---------- 会阶 ----------
LG.ranks = {}
function LG.ReadRoster()
    LG.ranks = {}
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return end
    local n = GetNumGuildMembers() or 0
    for i = 1, math.min(n, 1000) do
        local ok, name, _, rankIndex = pcall(GetGuildRosterInfo, i)
        if ok and type(name) == "string" and not ns.Secret(name) then LG.ranks[LY.Short(name)] = tonumber(rankIndex) end
    end
end
function LG.MyRank()
    if not (IsInGuild and IsInGuild() and GetGuildInfo) then return nil end
    local ok, _, _, idx = pcall(GetGuildInfo, "player")
    return ok and tonumber(idx) or nil
end
function LG.IsOfficerRank(r) return r ~= nil and r <= (LY.DB().officerMax or 1) end
function LG.AmLeader()
    if LY.gather and LY.gatherLead then return true end
    return LG.IsOfficerRank(LG.MyRank())
end

function LG.Leader()
    if LY.gather then
        if LY.gatherLead then return { name = me(), self = true } end
        for _, p in ipairs(LY.Peers("gather")) do if p.ld then return p end end
    end
    local my = LG.MyRank()
    if my == 0 then return { name = me(), self = true } end
    local best
    for _, p in ipairs(LY.Peers("guild")) do
        local r = LG.ranks[p.name] or p.r
        if LG.IsOfficerRank(r) and (not best or r < (LG.ranks[best.name] or best.r or 9)) then best = p end
    end
    if not best and LG.IsOfficerRank(my) then return { name = me(), self = true } end
    return best
end

LY.AddFields(function(t, scope)
    if scope == "guild" then t.r = LG.MyRank() end
    if scope == "gather" and LY.gatherLead then t.ld = 1 end
end)

LY.AddAcceptRule(function(s)
    if LY.DB().autoAccept == false then return nil end
    if LG.IsOfficerRank(LG.ranks[s]) then return L("会长 / 官员", "guild officer"), "officer" end
    local ld = LY.gather and not LY.gatherLead and LG.Leader()
    if ld and ld.name == s then return L("集合发起人", "gather leader"), "officer" end
    return nil
end)

-- ---------- 分组 ----------
function LG.Classify(p, ref)
    if not ref or not ref.m then return "unknown" end
    if p.inst then return "away" end
    if not p.m then return "unknown" end
    if p.m ~= ref.m then return "away" end
    if not p.z or (p.c or 0) < 2 or not ref.z then return "unknown" end
    return (p.z == ref.z) and "same" or "other"
end

function LG.RefLayer()
    local ld = LG.Leader()
    if not ld then return nil, nil end
    if ld.self then
        local m, z, c = LY.Mine()
        return { name = ld.name, m = m, z = (c or 0) >= 2 and z or nil, c = c, self = true }, ld
    end
    return ld, ld
end

function LG.MyStatus()
    local ref = LG.RefLayer()
    if not ref then return "nolead" end
    if ref.self then return "lead" end
    local m, z, c = LY.Mine()
    local k = LG.Classify({ m = m, z = (c or 0) >= 2 and z or nil, c = c, inst = LY.InInstance() }, ref)
    return k, ref
end
function LG.RequestPull()
    local ref = LG.RefLayer()
    if not ref or ref.self then return "nolead" end
    if now() - LG.lastReq < LG.REQ_GAP then return "wait" end
    LG.lastReq = now()
    local m, z = LY.Mine()
    local msg = LY.Encode("Q", { to = ref.name, m = m, z = z })
    if LY.gather then LY.Queue("GATHER", msg) else LY.Queue("GUILD", msg) end
    return "sent"
end
LY.handlers.Q = function(t, s, via, sender)
    if via ~= "guild" and via ~= "gather" then return end
    if t.to and not LY.IsMe(t.to) then return end
    if not LG.AmLeader() then return end
    if now() - (LG.requests[s] or -1e9) < LG.REQ_GAP then return end
    LG.requests[s] = now()
    LY.dirty = true

    local hop = ns.LayerHop
    local id = "gather:" .. s
    hop.popups[id] = { from = s, full = sender, t = now(), any = true }
    hop.ShowPopup(id)
end

LY.OnEvent("GUILD_ROSTER_UPDATE", function() LG.ReadRoster() end)
LY.OnEvent("PLAYER_ENTERING_WORLD", function()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) elseif GuildRoster then pcall(GuildRoster) end
    LG.ReadRoster()
end)

-- ---------- 会员提示条：你和会长不在同一层 ----------
local bar
function LG.Bar()
    if bar then return bar end
    bar = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    bar:SetSize(420, 30)
    bar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 30, 260)
    bar:SetFrameStrata("MEDIUM")
    bar:SetMovable(true); bar:EnableMouse(true); bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", bar.StartMoving); bar:SetScript("OnDragStop", bar.StopMovingOrSizing)
    if bar.SetBackdrop then
        bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        bar:SetBackdropColor(0.1, 0.05, 0.02, 0.9); bar:SetBackdropBorderColor(1, 0.6, 0.1, 0.9)
    end
    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.text:SetPoint("LEFT", 8, 0); bar.text:SetJustifyH("LEFT")
    bar.close = ns.Button(bar, "×", 24, 20, function() LG.barHideUntil = now() + 600; bar:Hide() end)
    bar.close:SetPoint("RIGHT", -4, 0)
    bar:SetScript("OnMouseUp", function(_, mb) if mb == "RightButton" then LG.CloseBarForGood() end end)
    bar:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("× 收起 10 分钟  ·  右键永久关闭  ·  拖拽移动", "×: hide 10 min  ·  Right-click: close for good  ·  Drag: move"), 0.25, 0.9, 0.35, true)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    bar.btn = ns.Button(bar, L("请会长拉我", "Ask to be pulled"), 100, 20, function()
        local r = LG.RequestPull()
        ns.Print(r == "sent" and L("已向会长发送请求，等待邀请。", "Sent - wait for the invite")
            or r == "wait" and L("刚请求过，等一下", "Just asked - please wait") or L("会长不在线", "Leader not online"))
    end)
    bar.btn:SetPoint("RIGHT", bar.close, "LEFT", -4, 0)
    bar:Hide()
    return bar
end
LG.barHideUntil = -1e9
function LG.BarOn() return not (ns.db and type(ns.db.layer) == "table" and ns.db.layer.leadBar == false) end
function LG.SetBarOn(v)
    if v then LY.DB().leadBar = nil else LY.DB().leadBar = false end
    if not v and bar then bar:Hide() end
end
function LG.CloseBarForGood()
    if GameTooltip then GameTooltip:Hide() end
    LG.SetBarOn(false)
    ns.Print(L("集合提示已隐藏，可在 /giwm 设置中恢复。", "Leader bar hidden. Restore it in /giwm."))
end
function LG.UpdateBar()
    if not LY.DB().on then if bar then bar:Hide() end; return end
    if not LY.gather then
        if LG.MyRank() ~= 0 then LY.Prune() end
        if not LG.BarOn() then if bar then bar:Hide() end; return end
        if bar then bar:Hide() end
        return
    end
    local k, ref = LG.MyStatus()
    if not LG.BarOn() then if bar then bar:Hide() end; return end
    local b = LG.Bar()
    if LY.gather and k == "other" and ref and now() >= LG.barHideUntil then
        local m, z = LY.Mine()
        b.text:SetText(ns.EnSafe(string.format(L("|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:14|t 你和会长不在同一层（%s 在 %s · 你在 %s）", "You're on a different layer from %s (%s vs you %s)"),
            ref.name, LY.LayerName(ref.m, ref.z), LY.LayerName(m, z))))
        b:Show()
    else
        b:Hide()
    end
end
LY.OnTick(function() if LY.DB().on then LG.UpdateBar() end end)
