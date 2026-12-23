local _, ns = ...
if not (ns.Build and ns.Build.GetID and ns.Build.GetID() == "classic-infinite"
    and ns.Build.HasModule("ExtraTools")) then return end

local TypeIcon = {}
ns.EllesmereTargetType = TypeIcon
local atlas = "Interface\\AddOns\\RurutiaSuite\\Media\\Textures\\CreatureTypes.tga"
local step = 64
local box, bar, fill, target, showHook, hideHook
local cells = {}
local corners = { TOPRIGHT = "右上", TOPLEFT = "左上", BOTTOMRIGHT = "右下", BOTTOMLEFT = "左下" }
local function hide()
    if box then box:Hide() end
end

local function readable(value)
    if not issecretvalue or not issecretvalue(value) then return value end
end

local function refresh(owner)
    if not target or not owner.runtimeActive or InCombatLockdown() or UnitAffectingCombat("player")
        or not target:IsVisible() or not UnitExists("target") or readable(UnitIsPlayer("target")) ~= false
        or not readable(UnitCanAttack("player", "target")) or readable(UnitIsDeadOrGhost("target")) ~= false then
        return hide()
    end
    if owner:GetProfile().ellesmereTypeElite then
        local rank = readable(UnitClassification("target"))
        if rank ~= "elite" and rank ~= "rareelite" and rank ~= "worldboss"
            and not (UnitIsBossMob and readable(UnitIsBossMob("target"))) then return hide() end
    end
    -- The native fill selects a cell through clipping. Never compare or index by the secret ID.
    local _, id = UnitCreatureType("target")
    if type(id) ~= "number" or not pcall(bar.SetValue, bar, id) then return hide() end
    box:Show()
end

local function layout(p)
    local size = p.ellesmereTypeSize
    box:ClearAllPoints()
    box:SetPoint("CENTER", target.Health or target, corners[p.ellesmereTypeCorner] and p.ellesmereTypeCorner or "TOPRIGHT",
        p.ellesmereTypeX, p.ellesmereTypeY)
    box:SetSize(size, size)
    bar:SetSize(10 * step, size)
    for id = 1, 9 do
        local art = cells[id]
        if id == 6 or p.ellesmereTypeMode == "all" then
            if not art then
                art = bar:CreateTexture(nil, "OVERLAY")
                local k = id - 1
                local x, y = k % 4 / 4, math.floor(k / 4) / 4
                art:SetTexture(atlas)
                art:SetTexCoord(x, x + .25, y, y + .25)
                cells[id] = art
            end
            art:SetSize(size, size)
            art:ClearAllPoints()
            art:SetPoint("RIGHT", fill, "RIGHT", size - id * step, 0)
            art:Show()
        elseif art then art:Hide() end
    end
end

function TypeIcon:Detach(owner)
    hide()
    if not target then return end
    owner:RemoveHook(showHook)
    owner:RemoveHook(hideHook)
    owner:UnregisterEvent("PLAYER_TARGET_CHANGED")
    owner:UnregisterEvent("PLAYER_REGEN_DISABLED")
    owner:UnregisterEvent("UNIT_FLAGS")
    owner:ReleaseFrame(bar)
    owner:ReleaseFrame(box)
    target, showHook, hideHook = nil, nil, nil
end

function TypeIcon:Sync(owner, changed)
    if not owner.runtimeActive or InCombatLockdown() then return hide() end
    local p = owner:GetProfile()
    local frame = _G.EllesmereUIUnitFrames_Target
    if not frame or p.ellesmereTypeMode == "off" then return self:Detach(owner) end
    if target ~= frame then
        self:Detach(owner)
        if not box then
            box = owner:CreateFrame("Frame", nil, UIParent)
            box:Hide()
            box:EnableMouse(false)
            box:SetClipsChildren(true)
            bar = owner:CreateFrame("StatusBar", nil, box)
            bar:EnableMouse(false)
            bar:SetPoint("LEFT", box, "LEFT")
            bar:SetMinMaxValues(0, 10)
            bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            bar:SetStatusBarColor(0, 0, 0, 0)
            fill = bar:GetStatusBarTexture()
            fill:SetSnapToPixelGrid(false)
            fill:SetTexelSnappingBias(0)
        else
            owner:OwnFrame(box)
            owner:OwnFrame(bar)
            bar:Show()
        end
        target = frame
        showHook = owner:HookFrameScript(frame, "OnShow", refresh, "Elles target type")
        hideHook = owner:HookFrameScript(frame, "OnHide", hide, "Elles target type")
        owner:RegisterEvent("PLAYER_TARGET_CHANGED", refresh)
        owner:RegisterEvent("PLAYER_REGEN_DISABLED", hide)
        owner:RegisterUnitEvent("UNIT_FLAGS", refresh, "target")
        changed = true
    end
    -- EUI draws the border above Health and the elite emblem on its text overlay.
    local overlay = frame._textOverlay or frame
    local level = math.max(frame:GetFrameLevel() + 21, overlay:GetFrameLevel() + 1)
    if box:GetFrameStrata() ~= overlay:GetFrameStrata() then box:SetFrameStrata(overlay:GetFrameStrata()) end
    if box:GetFrameLevel() ~= level then box:SetFrameLevel(level) end
    if changed or self.health ~= frame.Health then
        self.health = frame.Health
        layout(p)
    end
    refresh(owner)
end

function TypeIcon:Settings(page, owner)
    local section = page:Section("EllesmereUI · 目标类型")
    local function bind(key, config)
        config.getValue = function() return owner:GetProfile()[key] end
        config.value = config.getValue()
        config.getEnabled = function() return owner.runtimeActive and not InCombatLockdown() end
        config.onChange = function(_, value)
            if not config.getEnabled() then return end
            owner:GetProfile()[key] = value
            self:Sync(owner, true)
        end
        return key, config
    end
    local row = section:FieldRow()
    row:Dropdown(bind("ellesmereTypeMode", {
        text = "显示范围", options = { undead = "仅亡灵", all = "全部类型", off = "关闭" },
        order = { "undead", "all", "off" }, tooltip = "脱战时在 EllesmereUI 目标头像显示可攻击怪物的类型。",
    }))
    row:Dropdown(bind("ellesmereTypeCorner", {
        text = "头像角落", options = corners, order = { "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT" },
    }))
    local filters = section:Row()
    filters:Checkbox(bind("ellesmereTypeElite", {
        text = "仅显示精英", tooltip = "包括精英、稀有精英和首领，不限等级。",
    }))
    local sliders = section:TripleRow()
    sliders:Slider(bind("ellesmereTypeSize", { text = "图标大小", min = 10, max = 48, step = 1 }))
    sliders:Slider(bind("ellesmereTypeX", { text = "X 偏移", min = -200, max = 200, step = 1 }))
    sliders:Slider(bind("ellesmereTypeY", { text = "Y 偏移", min = -100, max = 100, step = 1 }))
end
