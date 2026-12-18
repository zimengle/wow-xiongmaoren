-- Owns TopBar drag overlays and nudge coordinates; saved positions stay in TopBar.
local _, ns = ...

if not (ns.Build and ns.Build.HasModule and ns.Build.HasModule("TopBar")) then return end

local Movement = {}
Movement.__index = Movement

local function Call(target, method, ...)
    local callback = target and target[method]
    if type(callback) ~= "function" then return nil end
    local ok, a, b, c, d, e = pcall(callback, target, ...)
    if not ok then return nil end
    return a, b, c, d, e
end

local function Cleanup(frame)
    Call(frame, "Hide")
    Call(frame, "SetScript", "OnClick", nil)
    Call(frame, "SetScript", "OnDragStart", nil)
    Call(frame, "SetScript", "OnDragStop", nil)
end

local LABELS = {
    meetingstone = ns.TopBarAdapter.buildId == "classic-infinite" and "组队" or "集合石",
    handbook = "手册",
    questguide = "北极星",
    hearthstone = "炉石和标记",
    automark = "自动标记",
    addonprofile = "插件管理",
    micromenu = "微型菜单",
}

function Movement:New(module)
    return setmetatable({ module = module, overlays = {}, owned = {}, nudgeConfigs = {}, unlocked = false }, self)
end

function Movement:GetNudgeConfig(key, target)
    local config = self.nudgeConfigs[key]
    if config and config.target == target then return config end
    local owner = self
    config = {
        target = target,
        label = LABELS[key] or "顶部快捷",
        getPosition = function()
            local _, _, _, x, y = Call(target, "GetPoint", 1)
            return tonumber(x) or 0, tonumber(y) or 0
        end,
        setPosition = function(x, y)
            local point, relativeTo, relativePoint = Call(target, "GetPoint", 1)
            Call(target, "ClearAllPoints")
            Call(target, "SetPoint", point or "CENTER", relativeTo or owner.module.adapter:GetRootFrame(),
                relativePoint or point or "CENTER", tonumber(x) or 0, tonumber(y) or 0)
        end,
        resetPosition = function()
            local module = owner.module
            local position = module.db.defaults.profile[key].position
            rawset(module:GetProfile()[key], "position", nil)
            if module.db.defaults.profile[key].fitLabel then
                module.view:LayoutQuickLabels(module:GetProfile(), module.db.defaults.profile)
                return true
            end
            target:ClearAllPoints()
            target:SetPoint(position.point, module.adapter:GetRootFrame(), position.relativePoint, position.x, position.y)
            return true
        end,
        savePosition = function() return owner.module:SaveButtonPosition(key) end,
        onSettings = function() return owner.module:OpenSettings(key) end,
    }
    self.nudgeConfigs[key] = config
    return config
end

function Movement:CreateOverlayConfig(key, target, role)
    return {
        id = "TopBar/" .. key,
        label = LABELS[key] or "顶部快捷",
        relatedFrames = role and { role } or nil,
        parent = self.module.adapter:GetRootFrame(),
        createFrame = function(parent)
            return self.module:CreateFrame("Button", nil, parent, "BackdropTemplate", Cleanup,
                "TopBar move overlay " .. key)
        end,
        layout = key == "hearthstone" and function(owner)
            Call(owner, "ClearAllPoints")
            Call(owner, "SetPoint", "TOPLEFT", target, "TOPLEFT", 0, 0)
            Call(owner, "SetPoint", "BOTTOMRIGHT", role or target, "BOTTOMRIGHT", 0, 0)
        end or nil,
        canInteract = function() return not self.module.adapter:IsInCombat() end,
        onBlocked = function() self.module:WarnCombatLocked() end,
        preserveDragAnchor = true,
        onDragStop = function() return self.module:SaveButtonPosition(key, ns.MoveGeometry.RoundCoordinate) end,
        onSettings = function() return self.module:OpenSettings(key) end,
        nudgeConfig = function() return self:GetNudgeConfig(key, target) end,
    }
end

function Movement:Ensure(key, target, frames)
    local moveOverlay = ns.MoveOverlay
    if type(moveOverlay) ~= "table" then return nil end
    local overlay = self.overlays[key]
    if overlay and not self.owned[overlay] then
        self.module:OwnFrame(overlay, Cleanup, "TopBar retained move overlay")
        self.owned[overlay] = true
    end
    local role = key == "hearthstone" and frames and frames.rolemarker or nil
    local record = overlay and overlay.__rsMoveOverlayRecord
    local config = record and record.target == target and record.config
    local oldRole = config and config.relatedFrames and config.relatedFrames[1] or nil
    if not config or oldRole ~= role then config = self:CreateOverlayConfig(key, target, role) end
    overlay = moveOverlay:Ensure(target, config)
    if overlay then
        self.overlays[key] = overlay
        self.owned[overlay] = true
    end
    return overlay
end

function Movement:SetUnlocked(unlocked)
    unlocked = unlocked and true or false
    if self.module.adapter:IsInCombat() then self.module:WarnCombatLocked() return false end
    self.unlocked = unlocked
    if unlocked then
        local frames = self.module.view:GetMovableFrames()
        for key, frame in pairs(frames) do
            if key ~= "rolemarker" then Call(self:Ensure(key, frame, frames), "Show") end
        end
    else
        for _, overlay in pairs(self.overlays) do Call(overlay, "Hide") end
        self:ReleaseOwnership()
    end
    return true
end

function Movement:ReleaseOwnership()
    local frame
    for frame in pairs(self.owned) do self.module:ReleaseFrame(frame) end
    self.owned = {}
    self.unlocked = false
end

function Movement:GetDiagnostics()
    local count = 0
    for _ in pairs(self.overlays) do count = count + 1 end
    return { unlocked = self.unlocked, retained = count }
end

ns.TopBarMovementClass = Movement
