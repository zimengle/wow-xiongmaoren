local _, RS = ...

local ClassicUI = RS.ClassicUI
if type(ClassicUI) ~= "table" then
    error("MoveNudge requires ClassicUI before it", 2)
end

local G = RS.MoveGeometry
local MoveOverlay = {created=0, shown={}}
local MoveNudge = {}
MoveNudge.__index = MoveNudge

local nudgeLayout = {
    width = 224, padding = 12, sectionGap = 10,
    titleHeight = 20, anchorHeight = 12, anchorFontSize = 12,
    inputWidth = 64, inputHeight = 22, inputGap = 7,
    arrowSize = 21, arrowColumnStep = 23, arrowRowStep = 20,
    footerHeight = 25, footerGap = 4,
}
nudgeLayout.height = 2 * nudgeLayout.padding + 3 * nudgeLayout.sectionGap
    + nudgeLayout.titleHeight + nudgeLayout.anchorHeight + nudgeLayout.arrowSize
    + 2 * nudgeLayout.arrowRowStep + nudgeLayout.footerHeight
ClassicUI.MoveNudgeLayout = nudgeLayout

local function scale(frame)
    return frame and frame.GetEffectiveScale and frame:GetEffectiveScale() or 1
end

function MoveOverlay.OnePixel(frame)
    return RS.UI.PixelBorder.OnePixel(frame)
end

function MoveOverlay.PixelsPerUnit(frame)
    return 1 / MoveOverlay.OnePixel(frame)
end

function MoveOverlay.Rect(frame)
    if not frame or not frame.GetLeft or not frame.GetBottom then return end
    local x,y=frame:GetLeft(),frame:GetBottom()
    if not x or not y then return end
    local factor=scale(frame)/scale(_G.UIParent)
    return {left=x*factor, bottom=y*factor, right=(x+frame:GetWidth())*factor, top=(y+frame:GetHeight())*factor}
end

local function Config(record)
    local cfg=record.config.nudgeConfig
    if type(cfg)=="function" then cfg=cfg(record.target) end
    return cfg or record.config
end

local function Identity(record)
    local owner=record and (record.config.owner or record.owner) or ""
    if type(owner)~="string" then owner="" end
    if owner=="RTL" or owner=="Rurutia_Timeline" then return "轻量时间轴" end
    if owner=="RSA" or owner:match("^RurutiaSA") then return "RSA" end
    if owner=="RPB" or owner=="Rurutia_PowerBar" then return "RPB" end
    return "RS工具箱"
end

-- Standalone callers can open the popup or drag without a global edit session.
-- Their observer lives only for the duration of that interaction.
local standaloneDrag, standaloneOwner
local function StopStandaloneWatch()
    if standaloneOwner and standaloneOwner:IsEnabled() and not standaloneDrag
        and not (RS.MoveNudge and RS.MoveNudge:IsShown()) then
        RS.Runtime:DisableModule(standaloneOwner)
    end
end

function MoveOverlay:EndStandalone()
    if standaloneDrag then
        local record=standaloneDrag
        self:CancelDrag(record)
        local overlay=record.overlay
        if _G.InCombatLockdown and _G.InCombatLockdown()
            and overlay.IsProtected and overlay:IsProtected()==false then overlay:Hide() end
    end
    if RS.MoveNudge then RS.MoveNudge:Hide() end
    StopStandaloneWatch()
end

local function WatchStandalone()
    if not RS.Runtime or (RS.MoveManager and RS.MoveManager.isMoveMode) then return end
    if not standaloneOwner then
        standaloneOwner=RS.Runtime:RegisterModule("MoveStandaloneInput",{
            Enable=function(owner)
                owner:RegisterEvent("PLAYER_REGEN_DISABLED",function()
                    MoveOverlay:EndStandalone()
                end)
            end,
        })
    end
    if not standaloneOwner:IsEnabled() then RS.Runtime:EnableModule(standaloneOwner) end
end

local function Position(target,cfg)
    if cfg.getPosition then
        local x,y=cfg.getPosition(target)
        if tonumber(x) and tonumber(y) then return tonumber(x),tonumber(y) end
    end
    if target.GetPoint then
        local _,_,_,x,y=target:GetPoint()
        return x or 0,y or 0
    end
    return 0,0
end

local function NumberText(n)
    return (("%.1f"):format(G.RoundCoordinate(n)):gsub("%.0$",""))
end

local function Commit(target,cfg,x,y)
    if (_G.InCombatLockdown and _G.InCombatLockdown()) or (cfg.canApply and not cfg.canApply(target)) then return false end
    if cfg.setPosition then
        if cfg.setPosition(x,y,target)==false then return false end
    else
        local p,rel,rp=target:GetPoint()
        target:ClearAllPoints()
        target:SetPoint(p or "CENTER",rel or _G.UIParent,rp or p or "CENTER",x,y)
    end
    if cfg.savePosition then cfg.savePosition(target) end
    if cfg.applyPosition then cfg.applyPosition(target) end
    return true
end

local ANCHOR_POINT_LABELS = {
    CENTER = "中心",
    TOP = "上",
    BOTTOM = "下",
    LEFT = "左",
    RIGHT = "右",
    TOPLEFT = "左上",
    TOPRIGHT = "右上",
    BOTTOMLEFT = "左下",
    BOTTOMRIGHT = "右下",
}


local function GetFramePoint(self, target)
    if not target or type(target.GetPoint) ~= "function" then
        return "CENTER", self.parent, "CENTER", 0, 0
    end
    local point, relativeTo, relativePoint, x, y = target:GetPoint(1)
    return point or "CENTER", relativeTo or self.parent,
        relativePoint or point or "CENTER", tonumber(x) or 0, tonumber(y) or 0
end

local function OnControlAction(component)
    local owner=component.moveNudgeOwner
    if not owner.target or owner:IsInCombat() then return end
    local pressed=component.pressedSerial
    component.pressedSerial=nil
    if pressed and pressed~=owner.showCount then return end
    local action=component.moveNudgeAction
    if action=="apply" then owner:ApplyPosition()
    elseif action=="settings" then owner:OpenSettings()
    elseif action=="close" then owner:Hide()
    elseif action=="reset" then
        if owner.config.resetPosition and owner:CanApplyPosition() then
            owner.config.resetPosition(owner.target)
            owner:Refresh(owner.target)
        end
    elseif action=="nudge" then owner:Nudge(component.moveNudgeDX,component.moveNudgeDY) end
end

local function OnThemeChanged(owner)
    if owner:IsShown() then
        owner:RefreshTheme()
    else
        owner.themeDirty = true
    end
end

function MoveNudge:New(system, options)
    if type(system) ~= "table" or type(system.components) ~= "table" then
        error("MoveNudge requires an initialized RS.UI system", 2)
    end
    options = options or {}
    local instance = setmetatable({}, self)
    instance.system = system
    instance.components = system.components
    instance.theme = system.theme
    instance.parent = options.parent or _G.UIParent
    instance.layout = options.layout or ClassicUI.MoveNudgeLayout
    instance.inCombat = options.inCombat or _G.InCombatLockdown
    instance.print = options.print or RS.Print
    instance.onDefaultSettings = options.onDefaultSettings
    instance.onDefaultLock = options.onDefaultLock
    instance.target = nil
    instance.config = nil
    instance.root = nil
    instance.themeDirty = false
    instance.showCount = 0
    instance.applyCount = 0
    return instance
end

function MoveNudge:Print(message)
    if type(self.print) == "function" then self.print(message) end
end

function MoveNudge:IsInCombat()
    return type(self.inCombat) == "function" and self.inCombat() == true
end

function MoveNudge:CanApplyPosition()
    if self:IsInCombat() then
        self:Print("战斗中不能调整位置。")
        return false
    end
    local config = self.config
    if config and type(config.canApply) == "function" then
        local allowed, reason = config.canApply(self.target)
        if not allowed then
            if reason then self:Print(reason) end
            return false
        end
    end
    return true
end

function MoveNudge:GetPosition()
    if self.target then return Position(self.target,self.config) end
    return 0,0
end

function MoveNudge:GetAnchorDescription()
    local config = self.config
    if config and type(config.getAnchorLabel) == "function" then
        local label = config.getAnchorLabel(self.target)
        if label and label ~= "" then return "锚点自：" .. label end
    end

    local _, relativeTo, relativePoint = GetFramePoint(self, self.target)
    local source
    if relativeTo == self.parent then
        source = "屏幕"
    else
        local name = relativeTo and relativeTo.GetName and relativeTo:GetName()
        local lowerName = name and string.lower(name) or ""
        if relativeTo == _G.PlayerFrame or string.find(lowerName, "player", 1, true) then
            source = "玩家头像"
        else
            source = name or "其他框体"
        end
    end
    return "锚点自：" .. source .. (ANCHOR_POINT_LABELS[relativePoint] or relativePoint or "中心")
end

function MoveNudge:CreateControl(kind, parent, options, action)
    local control = self.components:Create(kind, parent, options)
    control.moveNudgeOwner = self
    control.moveNudgeAction = action
    if action then control:SetOnAction(OnControlAction) end
    if kind=="button" and control.frame.HookScript then
        control.frame:HookScript("OnMouseDown",function()
            control.pressedSerial=self.showCount
        end)
    end
    return control
end

-- WoW texture coordinates are ordered upper-left, lower-left, upper-right, lower-right.
-- Rotate the packaged up-chevron in quarter turns without sampling outside its bounds.
local arrowCoords = {
    up    = {0,0, 0,1, 1,0, 1,1},
    down  = {1,1, 1,0, 0,1, 0,0},
    left  = {1,0, 0,0, 1,1, 0,1},
    right = {0,1, 1,1, 0,0, 1,0},
}

function MoveNudge:CreateArrow(x, y, dx, dy, direction)
    local size = self.layout.arrowSize
    local button = self:CreateControl("button", self.root, {
        width = size,
        height = size,
        point = "TOPRIGHT",
        relativeTo = self.root,
        relativePoint = "TOPRIGHT",
        x = x,
        y = y,
        fontKey = "body",
    }, "nudge")
    local arrow = button.frame:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture(RS.UI.MenuArrowTexture)
    arrow:SetSize(15, 15)
    arrow:SetPoint("CENTER")
    arrow:SetTexCoord(unpack(arrowCoords[direction]))
    button.arrowTexture = arrow
    button.moveNudgeDX = dx
    button.moveNudgeDY = dy
    self.arrows[#self.arrows + 1] = button
    return button
end

function MoveNudge:EnsureCreated()
    if self.root then return self.root end
    local layout = self.layout
    local padding, gap = layout.padding, layout.sectionGap
    local anchorY = -padding - layout.titleHeight - gap
    local controlsY = anchorY - layout.anchorHeight - gap
    local controlsHeight = layout.arrowSize + 2 * layout.arrowRowStep
    local inputsHeight = 2 * layout.inputHeight + layout.inputGap
    local xRowY = controlsY - (controlsHeight - inputsHeight) / 2
    self.root = self:CreateControl("popup", self.parent, {
        width = layout.width,
        height = layout.height,
        hidden = true,
        backgroundToken = "color.window.background",
        borderToken = "color.accent",
    })
    local frame = self.root.frame
    if frame.SetFrameStrata then frame:SetFrameStrata("FULLSCREEN_DIALOG") end
    if frame.SetFrameLevel then frame:SetFrameLevel(300) end
    if frame.EnableMouse then frame:EnableMouse(true) end

    self.title = self:CreateControl("label", self.root, {
        text = "坐标调整",
        wordWrap = false,
        width = layout.width - 2 * (padding + 20 + gap),
        height = layout.titleHeight,
        point = "TOP",
        relativeTo = self.root,
        relativePoint = "TOP",
        y = -padding,
        fontKey = "heading",
        textToken = "color.accent",
    })
    self.anchor = self:CreateControl("label", self.root, {
        text = "",
        width = layout.width - 2 * padding,
        height = layout.anchorHeight,
        wordWrap = false,
        point = "TOP",
        relativeTo = self.root,
        relativePoint = "TOP",
        y = anchorY,
        fontKey = "body",
        textToken = "color.text.muted",
    })
    self.xLabel = self:CreateControl("label", self.root, {
        text = "X:", width = 28, height = layout.inputHeight,
        point = "TOPLEFT", relativeTo = self.root, relativePoint = "TOPLEFT",
        x = padding, y = xRowY, fontKey = "heading", textToken = "color.accent",
    })
    self.yLabel = self:CreateControl("label", self.root, {
        text = "Y:", width = 28, height = layout.inputHeight,
        point = "TOPLEFT", relativeTo = self.root, relativePoint = "TOPLEFT",
        x = padding, y = xRowY - layout.inputHeight - layout.inputGap,
        fontKey = "heading", textToken = "color.accent",
    })
    self.xEdit = self:CreateControl("editbox", self.root, {
        width = layout.inputWidth, height = layout.inputHeight,
        point = "LEFT", relativeTo = self.xLabel, relativePoint = "RIGHT", x = 10,
    }, "apply")
    self.yEdit = self:CreateControl("editbox", self.root, {
        width = layout.inputWidth, height = layout.inputHeight,
        point = "LEFT", relativeTo = self.yLabel, relativePoint = "RIGHT", x = 10,
    }, "apply")
    if self.xEdit.frame.SetAutoFocus then self.xEdit.frame:SetAutoFocus(false) end
    if self.yEdit.frame.SetAutoFocus then self.yEdit.frame:SetAutoFocus(false) end
    if self.xEdit.frame.SetJustifyH then self.xEdit.frame:SetJustifyH("CENTER") end
    if self.yEdit.frame.SetJustifyH then self.yEdit.frame:SetJustifyH("CENTER") end

    self.arrows = {}
    local arrowX = -padding - layout.arrowColumnStep
    local arrowY = controlsY - layout.arrowRowStep
    self:CreateArrow(arrowX, controlsY, 0, 1, "up")
    self:CreateArrow(arrowX, arrowY - layout.arrowRowStep, 0, -1, "down")
    self:CreateArrow(arrowX - layout.arrowColumnStep, arrowY, -1, 0, "left")
    self:CreateArrow(-padding, arrowY, 1, 0, "right")
    self.footer={}
    local buttonWidth = (layout.width - 2 * padding - layout.footerGap) / 2
    local function button(text, action, x)
        local ctrl=self:CreateControl("button",self.root,{
            text=text, width=buttonWidth, height=layout.footerHeight, point="BOTTOMLEFT", relativeTo=self.root,
            relativePoint="BOTTOMLEFT", x=x, y=padding,
        },action)
        self.footer[#self.footer+1]=ctrl
        return ctrl
    end
    self.resetButton = button("默认", "reset", padding)
    self.settingsButton = button("设置", "settings", padding + buttonWidth + layout.footerGap)
    self.closeButton=self:CreateControl("button",self.root,{text="×",width=20,height=20,
        point="TOPRIGHT",relativeTo=self.root,relativePoint="TOPRIGHT",x=-padding,y=-padding},"close")
    return self.root
end

function MoveNudge:RefreshTheme()
    self.root:RefreshTheme()
    for _,control in ipairs({self.title,self.anchor,self.xLabel,self.yLabel,self.xEdit,self.yEdit,self.closeButton}) do
        control:RefreshTheme()
    end
    local font, _, flags = self.theme:ResolveFont("body")
    self.anchor.label:SetFont(font, self.layout.anchorFontSize, flags)
    self.anchor.label:SetWordWrap(false)
    for _,control in ipairs(self.footer) do control:RefreshTheme() end
    for _,control in ipairs(self.arrows) do control:RefreshTheme() end
    self.themeDirty=false
end

function MoveNudge:Place()
    if not self.target then return end
    local record=self.target.__rsMoveOverlayRecord
    local anchor=record and record.overlay or self.target
    local frame=self.root.frame
    local rect,screen=MoveOverlay.Rect(anchor),MoveOverlay.Rect(self.parent)
    frame:ClearAllPoints()
    if not rect or not screen then frame:SetPoint("LEFT",anchor,"RIGHT",4,0); return end
    local console=RS.MoveManager and RS.MoveManager.console.frame
    local avoid=console and console:IsShown() and MoveOverlay.Rect(console)
    local pixel=MoveOverlay.OnePixel(self.parent)
    local p,rp,x,y=G.ComputePopoverPlacement(rect,frame:GetWidth(),frame:GetHeight(),screen,avoid,4*pixel,8*pixel)
    frame:SetPoint(p,anchor,rp,x,y)
end

function MoveNudge:Refresh(target)
    if not self.target or (target and self.target~=target) then return false end
    self:RefreshTheme()
    local x,y=Position(self.target,self.config)
    self.xEdit:SetValue(NumberText(x),true)
    if self.xEdit.frame.SetCursorPosition then self.xEdit.frame:SetCursorPosition(0) end
    self.yEdit:SetValue(NumberText(y),true)
    if self.yEdit.frame.SetCursorPosition then self.yEdit.frame:SetCursorPosition(0) end
    self.anchor:SetText(self:GetAnchorDescription())
    local record=self.target.__rsMoveOverlayRecord
    if record and record.overlay:IsShown() then MoveOverlay:Refresh(record) end
    self:Place()
    return true
end

function MoveNudge:ApplyPosition()
    if not self.target then return false end
    local x,y=tonumber(self.xEdit:GetValue()),tonumber(self.yEdit:GetValue())
    local ok=x and y and math.abs(x)<math.huge and math.abs(y)<math.huge and self:CanApplyPosition()
        and Commit(self.target,self.config,G.RoundCoordinate(x),G.RoundCoordinate(y))
    if ok then self.applyCount=self.applyCount+1 end
    self:Refresh()
    return ok==true
end

function MoveNudge:Adjust(dx,dy)
    if not self.target or not self:CanApplyPosition() then return false end
    local x,y=Position(self.target,self.config)
    local ok=Commit(self.target,self.config,x+dx,y+dy)
    self:Refresh()
    return ok
end

function MoveNudge:Nudge(dx,dy)
    return self:Adjust(dx,dy)
end

function MoveNudge:OpenSettings()
    local target=self.target
    local callback=self.config and self.config.onSettings
    local record=target and target.__rsMoveOverlayRecord
    callback=callback or (record and record.config.onSettings) or self.onDefaultSettings
    if not callback then return false end
    self:Hide()
    return callback(target)
end

function MoveNudge:Lock()
    local target=self.target
    local callback=self.onDefaultLock or (self.config and self.config.onLock)
    self:Hide()
    if callback then return callback(target) end
end

function MoveNudge:Show(target,config)
    if not target then return nil end
    local binding=target.__rsMoveOverlayRecord
    if binding and (binding.retired or binding.hidden or not binding.overlay:IsShown()) then return nil end
    if self:IsInCombat() then self:Print("战斗中不能调整位置。"); return nil end
    self:EnsureCreated()
    self.target,self.config=target,config or {}
    local record=target.__rsMoveOverlayRecord
    if RS.MoveManager and RS.MoveManager:Valid(record) then RS.MoveManager:Select(record) end
    local product=Identity(record or {config=self.config})
    local suffix = (product=="轻量时间轴" or product=="RPB") and " · "..product or ""
    self.title:SetText((self.config.label or (record and record.config.label) or "坐标调整") .. suffix)
    self.resetButton:SetEnabled(type(self.config.resetPosition)=="function")
    self.settingsButton:SetEnabled(type(self.config.onSettings or (record and record.config.onSettings) or self.onDefaultSettings)=="function")
    self.theme:Subscribe(self,OnThemeChanged)
    self.root:SetVisible(true)
    WatchStandalone()
    self:Refresh()
    self.showCount=self.showCount+1
    return self.root.frame
end

function MoveNudge:Hide()
    if not self.root then return false end
    self.theme:Unsubscribe(self)
    self.root:StopTemporaryWork()
    self.root:SetVisible(false)
    self.target,self.config=nil,nil
    StopStandaloneWatch()
    return true
end

function MoveNudge:IsShown()
    return self.root and self.root:IsVisible() or false
end

function MoveNudge:GetDiagnostics()
    return {
        built = self.root ~= nil,
        visible = self:IsShown(),
        shows = self.showCount,
        applies = self.applyCount,
    }
end

ClassicUI.MoveNudge = MoveNudge

local FONT = "Interface\\AddOns\\RurutiaSuite\\Media\\Fonts\\Rurutia.ttf"
local function Combat()
    return _G.InCombatLockdown and _G.InCombatLockdown()
end
local function Allowed(r)
    if Combat() then
        if r.config.onBlocked then r.config.onBlocked(r.target) end
        return false
    end
    local m=RS.MoveManager
    if r.retired or r.hidden or not r.overlay:IsShown() or (r.binding and (not m or not m:Valid(r))) then return false end
    return not r.config.canInteract or r.config.canInteract(r.target)~=false
end
local function SetFont(label,path,size)
    local ok,success=pcall(label.SetFont,label,path,size,"OUTLINE")
    if not ok or success==false then
        ok,success=pcall(label.SetFont,label,_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",size,"OUTLINE")
    end
    if not ok or success==false then return false end
    local theme = RS.UISystem and RS.UISystem.theme
    if theme then label:SetTextColor(unpack(theme:Get("color.accent"))) end
    return true
end
local function NewLabel(r,size)
    local label=r.overlay:CreateFontString(nil,"OVERLAY")
    if not SetFont(label,r.config.fontPath or FONT,size) then return end
    if label.SetWordWrap then label:SetWordWrap(false) end
    return label
end

local LABEL_ANCHORS = {
    {"BOTTOM", "TOP", 0, 1},
    {"TOP", "BOTTOM", 0, -1},
    {"RIGHT", "LEFT", -1, 0},
    {"LEFT", "RIGHT", 1, 0},
}

local function PlaceDetails(r)
    if r.detailOutside == nil then return end
    local frame = r.overlay
    local below = r.labelSide == 2
    local placement = r.detailOutside and (below and "below" or "above") or "inside"
    if placement == r.detailPlacement then return end
    r.coords:ClearAllPoints()
    r.gear:ClearAllPoints()
    if r.detailOutside then
        local edge = below and "BOTTOM" or "TOP"
        r.coords:SetPoint(edge.."RIGHT",frame,edge.."LEFT",-3,0)
        r.gear:SetPoint(edge.."LEFT",frame,edge.."RIGHT",3,0)
    else
        r.coords:SetPoint("TOPLEFT",frame,"TOPLEFT",3,-2)
        r.gear:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-1,-1)
    end
    r.detailPlacement = placement
end

local function AnchorLabel(r, side, gap)
    local frame = r.overlay
    if frame == r.labelAnchor and side == r.labelSide and gap == r.labelGap then return end
    local anchor = LABEL_ANCHORS[side]
    r.label:ClearAllPoints()
    r.label:SetPoint(anchor[1], frame, anchor[2], gap * anchor[3], gap * anchor[4])
    r.labelAnchor, r.labelSide, r.labelGap = frame, side, gap
    PlaceDetails(r)
end

local function LabelOrder(a, b)
    if a.stableId == b.stableId then return a.createdIndex < b.createdIndex end
    return a.stableId < b.stableId
end

local function AddPlayerFrameObstacle(frame, obstacles)
    local getAlpha = frame.GetEffectiveAlpha or frame.GetAlpha
    local alpha = getAlpha and getAlpha(frame)
    if (issecretvalue and issecretvalue(alpha)) or (alpha and alpha <= 0) then return end
    local rect = MoveOverlay.Rect(frame)
    if rect and rect.right > rect.left and rect.top > rect.bottom then
        obstacles[#obstacles+1] = rect
    end
end

function MoveOverlay:RefreshLabels()
    local manager = RS.MoveManager
    if Combat() or (manager and manager.state == "entering") or not next(self.shown) then return end
    local screen = self.Rect(_G.UIParent)
    if not screen then return end
    local visible, rects, frames, labels = {}, {}, {}, {}
    local playerFrames = RS.PlayerFrameAnchorResolver
    if playerFrames then playerFrames:VisitVisiblePlayerFrames(AddPlayerFrameObstacle, frames) end
    for record in pairs(self.shown) do
        local rect = self.Rect(record.overlay)
        if rect and not record.retired then
            frames[#frames+1] = rect
            rects[record] = rect
            if record.labelHeight then visible[#visible+1] = record end
        end
    end
    table.sort(visible, LabelOrder)
    local screenScale = scale(_G.UIParent)
    for _, record in ipairs(visible) do
        if not record.dragActive then
            local label = record.label
            local measure = label.GetUnboundedStringWidth or label.GetStringWidth
            local width = measure and measure(label)
            if not width or width <= 0 then
                local _, characters = (label:GetText() or ""):gsub("[^\128-\191]", "")
                width = math.max(1, characters) * record.labelHeight
            end
            local factor = scale(record.overlay) / screenScale
            local gap = 4 * self.OnePixel(record.overlay)
            local side, rect = G.ComputeLabelPlacement(rects[record], screen,
                width * factor, record.labelHeight * factor, gap * factor, frames, labels)
            labels[#labels+1] = rect
            AnchorLabel(record, side, gap)
        end
    end
end

local function OpenSettings(r)
    if not Allowed(r) then return end
    local target=r.target
    local callback=r.config.onSettings or Config(r).onSettings
    if not callback then return end
    if RS.MoveNudge and RS.MoveNudge:IsShown() then RS.MoveNudge:Hide() end
    return callback(target)
end

local function Details(r)
    if r.coords then return end
    local overlay=r.overlay
    r.coords=NewLabel(r,9)
    local gear=RS.UISystem.components.createFrame("Button",nil,overlay)
    r.gear=gear
    gear:SetSize(16,16)
    gear:SetNormalTexture("Interface\\AddOns\\RurutiaSuite\\Media\\Textures\\settings-gear-white.png")
    gear:SetScript("OnMouseDown",function() gear.pressedBinding,gear.pressedRevision=r.binding,r.revision end)
    gear:SetScript("OnClick",function()
        if r.selected and gear.pressedBinding==r.binding and gear.pressedRevision==r.revision then OpenSettings(r) end
    end)
end

local function BordersShown(record)
    local manager = RS.MoveManager
    return not (manager and manager:Valid(record) and manager:GetMoveSettings().showBorders == false)
end

function MoveOverlay:Paint(r)
    local frame=r.overlay
    local product = Identity(r)
    local theme = RS.UISystem and RS.UISystem.theme
    local accent = theme and theme:Get("color.accent")
    local selected,hover=r.selected,r.hovered
    local borders = BordersShown(r)
    if frame.SetBackdropColor then
        local fill = theme and theme:Get("color.move.background")
        local alpha = selected and .82 or hover and .72 or .55
        if fill then frame:SetBackdropColor(fill[1],fill[2],fill[3],borders and alpha or 0) end
    end
    local border=RS.UI and RS.UI.PixelBorder
    if border then
        r.pixelBorder=r.pixelBorder or border:Ensure(frame)
        border:Update(r.pixelBorder,accent and {accent[1],accent[2],accent[3],selected and 1 or hover and .9 or .65},borders)
    end
    local w,h=frame:GetWidth(),frame:GetHeight()
    local label = r.label
    if not SetFont(label,r.config.fontPath or FONT,15) then return false end
    label:SetText(r.config.label or "移动模块")
    local labelHeight = label.GetStringHeight and label:GetStringHeight()
    r.labelHeight = labelHeight and labelHeight > 0 and labelHeight or 15
    if borders and product=="轻量时间轴" then
        if not r.badge then
            r.badge=NewLabel(r,9)
            r.badge:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-2,2)
        end
        r.badge:SetText("RTL")
        if accent then r.badge:SetTextColor(unpack(accent)) end
        r.badge:Show()
    elseif r.badge then r.badge:Hide() end
    if selected and borders then
        Details(r)
        local x,y=Position(r.target,Config(r))
        r.coords:SetText(NumberText(x)..", "..NumberText(y))
        local measure = r.coords.GetUnboundedStringWidth or r.coords.GetStringWidth
        r.detailOutside = h < 17 or w < (measure and measure(r.coords) or 48) + 22
        PlaceDetails(r)
        r.coords:Show()
        r.gear:Show()
    elseif r.coords then
        r.detailOutside = nil
        r.coords:Hide()
        r.gear:Hide()
    end
    if frame.SetHitRectInsets then frame:SetHitRectInsets(G.ComputeMinHitInsets(w,h)) end
    return true
end

function MoveOverlay:ClearInteraction(r)
    r.hovered,r.dragged,r.pressedBinding=nil,nil,nil
    local tip=_G.GameTooltip
    if tip and tip.GetOwner and tip:GetOwner()==r.overlay then tip:Hide() end
end

function MoveOverlay:HideTemporarily(r)
    local owner = RS.MoveManagerModule
    if not r.hideHook and owner and owner:IsEnabled() and RS.Runtime:CanHookSecureFunction() then
        -- OnHide does not run when the module locks an already hidden overlay.
        r.hideHook = owner:HookSecureFunction(r.overlay, "Hide", function()
            local manager = RS.MoveManager
            if r.hidden and manager then manager:OnOverlayHidden(r) end
        end, "Temporary overlay hide")
    end
    r.hidingTemporarily=true
    r.overlay:Hide()
    r.hidingTemporarily=nil
end

function MoveOverlay:Nudge(r,dx,dy)
    if not Allowed(r) then return false end
    local cfg=Config(r)
    local x,y=Position(r.target,cfg)
    local ok=Commit(r.target,cfg,x+dx,y+dy)
    if not (RS.MoveNudge and RS.MoveNudge:Refresh(r.target)) then self:Refresh(r) end
    return ok
end

local function CanStopInCombat(r)
    if r.config.deferCombatDragStop then return false end
    local target=r.target
    if not target.IsProtected or target:IsProtected() ~= false then return false end
    if target.CanChangeProtectedState and not target:CanChangeProtectedState() then return false end
    -- A protected sibling anchored to the mover can also restrict its geometry.
    for _, frame in pairs(r.config.relatedFrames or {}) do
        if not frame.IsProtected or frame:IsProtected() ~= false then return false end
    end
    return true
end

local function SetDragAnchors(target, anchors, dx, dy)
    target:ClearAllPoints()
    for _, anchor in ipairs(anchors) do
        target:SetPoint(anchor[1],anchor[2],anchor[3],(anchor[4] or 0)+dx,(anchor[5] or 0)+dy)
    end
end

local function CancelTargetDrag(target, drag)
    target:StopMovingOrSizing()
    if #drag.anchors>0 then SetDragAnchors(target,drag.anchors,0,0) end
    if drag.cfg.onDragCancel then drag.cfg.onDragCancel(target) end
end

local function FinishDrag(r)
    r.drag,r.dragActive=nil,false
    if standaloneDrag == r then standaloneDrag=nil; StopStandaloneWatch() end
end

function MoveOverlay:CancelDrag(r)
    local drag=r and r.drag
    if not drag then return end
    local manager=RS.MoveManager
    FinishDrag(r)
    r.dragged=false
    if Combat() and not CanStopInCombat(r) then
        RS.MoveManagerModule:DeferDragStop(r.target,function(target) CancelTargetDrag(target,drag) end)
    else
        CancelTargetDrag(r.target,drag)
    end
    if manager and manager.dragRecord == r then manager:EndDrag() end
end

local function StartDrag(r)
    if r.drag or not Allowed(r) then return end
    local target,m=r.target,RS.MoveManager
    if not (target.SetMovable and target.StartMoving and target.StopMovingOrSizing) then return end
    local bound=m and m:Valid(r)
    if m and m.dragRecord then return end
    if standaloneDrag then MoveOverlay:CancelDrag(standaloneDrag) end
    local rect=MoveOverlay.Rect(target)
    if not rect then return end
    local cfg=Config(r)
    local x,y=Position(target,cfg)
    local anchors={}
    local points=target.GetPoint and (target.GetNumPoints and target:GetNumPoints() or 1) or 0
    for i=1,points do
        local point,relative,relativePoint,ax,ay=target:GetPoint(i)
        if point then anchors[#anchors+1]={point,relative,relativePoint,ax,ay} end
    end
    local nudge=RS.MoveNudge
    local restoreNudge=nudge and nudge:IsShown() and nudge.target==target
    local tip=_G.GameTooltip
    if tip then tip:Hide() end
    if nudge then nudge:Hide() end
    if r.config.onDragStart and r.config.onDragStart(target)==false then
        if restoreNudge then nudge:Show(target,cfg) end
        return
    end
    if bound and not m:BeginDrag(r) then return end
    r.drag={
        rect=rect, cfg=cfg, x=x, y=y, anchors=anchors, restoreNudge=restoreNudge,
        binding=r.binding, revision=r.revision,
    }
    r.dragActive,r.dragged=true,true
    target:SetMovable(true)
    if target.SetClampedToScreen and m then target:SetClampedToScreen(not m:IsOffscreenDragEnabled()) end
    local userPlaced=target.IsUserPlaced and target:IsUserPlaced() or false
    target:StartMoving()
    if target.SetUserPlaced then target:SetUserPlaced(userPlaced) end
    if not bound then standaloneDrag=r; WatchStandalone() end
end

local function DragIsCurrent(r,drag)
    return r.binding==drag.binding and r.revision==drag.revision and r.target.__rsMoveOverlayRecord==r and Allowed(r)
end

local function StopDrag(r)
    local drag=r.drag
    if not drag then return end
    local m,target=RS.MoveManager,r.target
    if Combat() then
        if standaloneDrag == r then
            MoveOverlay:EndStandalone()
        else
            MoveOverlay:CancelDrag(r)
        end
        return
    end
    if not DragIsCurrent(r,drag) then MoveOverlay:CancelDrag(r); return end
    FinishDrag(r)
    target:StopMovingOrSizing()
    local drop=MoveOverlay.Rect(target)
    local committed=false
    if drop then
        local factor=scale(_G.UIParent)/scale(target)
        local dx,dy=(drop.left-drag.rect.left)*factor,(drop.bottom-drag.rect.bottom)*factor
        local x,y=G.RoundCoordinate(drag.x+dx),G.RoundCoordinate(drag.y+dy)
        local cfg=drag.cfg
        if r.config.onDragStop then
            if r.config.preserveDragAnchor and #drag.anchors>0 then
                SetDragAnchors(target,drag.anchors,x-drag.x,y-drag.y)
            end
            committed=r.config.onDragStop(target,x,y)~=false
        elseif cfg.setPosition or #drag.anchors==0 then
            committed=Commit(target,cfg,x,y)
        elseif not cfg.canApply or cfg.canApply(target) then
            -- StartMoving detaches from the original relative frame.
            SetDragAnchors(target,drag.anchors,x-drag.x,y-drag.y)
            if cfg.savePosition then cfg.savePosition(target) end
            if cfg.applyPosition then cfg.applyPosition(target) end
            committed=true
        end
    end
    if not committed then
        if #drag.anchors>0 then SetDragAnchors(target,drag.anchors,0,0) end
        if drag.cfg.onDragCancel then drag.cfg.onDragCancel(target) end
    end
    if m and m.dragRecord==r then m:EndDrag() end
    if r.overlay:IsShown() then MoveOverlay:Refresh(r) end
    if drag.restoreNudge and DragIsCurrent(r,drag) then RS.MoveNudge:Show(target,Config(r)) end
end

local STRATA_ORDER = {
    WORLD = 0, BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4,
    DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8,
}

local function RestoreTargetLayers(r)
    if not r.targetLayers then return end
    for _, entry in ipairs(r.targetLayers) do
        entry.restore = entry.frame:GetFrameStrata() == r.layerCap
    end
    for _, entry in ipairs(r.targetLayers) do
        if entry.restore then entry.frame:SetFrameStrata(entry.strata) end
    end
    r.targetLayers = nil
end

function MoveOverlay:RestoreDeferredLayers()
    for r in pairs(self.deferredLayers or {}) do RestoreTargetLayers(r) end
    self.deferredLayers = nil
end

local function BindScripts(r)
    local frame=r.overlay
    frame:SetScript("OnHide",function()
        if MoveOverlay.shown[r] then r.pressRevision=-1 end
        MoveOverlay.shown[r]=nil
        if r.targetLayers and Combat() then
            MoveOverlay.deferredLayers = MoveOverlay.deferredLayers or {}
            MoveOverlay.deferredLayers[r] = true
            if RS.MoveManagerModule then RS.MoveManagerModule:DeferCleanup() end
        else
            RestoreTargetLayers(r)
        end
        MoveOverlay:CancelDrag(r)
        local manager=RS.MoveManager
        if manager and manager.selected==r then manager:Select(nil)
        elseif RS.MoveNudge and RS.MoveNudge.target==r.target then RS.MoveNudge:Hide() end
        MoveOverlay:ClearInteraction(r)
        if manager then manager:OnOverlayHidden(r) end
        MoveOverlay:RefreshLabels()
    end)
    frame:SetScript("OnShow",function()
        MoveOverlay.shown[r]=true
        local m=RS.MoveManager
        if (r.retired=="session" or r.retired=="hidden") and (not m or m.state=="idle") then
            r.retired,r.module,r.generation=nil,nil,nil
        end
        if m then m:Bind(r) end
        if r.hidden then MoveOverlay:HideTemporarily(r)
        elseif not Combat() then
            if r.retired then frame:Hide(); return end
            if r.mouseReleased then frame:EnableMouse(true); r.mouseReleased=nil end
            if r.config.getBounds then MoveOverlay:Refresh(r); return end
            local window = RS.UISystem and RS.UISystem.mainWindow
            MoveOverlay:UpdateLayer(r, window and window:IsOpen())
            if MoveOverlay:Paint(r) then MoveOverlay:RefreshLabels() end
        end
    end)
    frame:SetScript("OnEnter",function()
        local m=RS.MoveManager
        if not Allowed(r) or standaloneDrag or (m and m.dragRecord) then return end
        r.hovered=true
        MoveOverlay:Paint(r)
        local tip=_G.GameTooltip
        if tip then
            tip:SetOwner(frame,"ANCHOR_RIGHT")
            local theme = RS.UISystem.theme
            local text = theme:Get("color.text.normal")
            tip:SetText(r.config.label or "移动模块",unpack(theme:Get("color.accent"),1,3))
            tip:AddLine("左键拖动，右键设置",text[1],text[2],text[3],false)
            tip:AddLine("方向键微调",text[1],text[2],text[3],false)
            tip:Show()
        end
    end)
    frame:SetScript("OnLeave",function()
        r.hovered=nil
        local tip=_G.GameTooltip
        if tip and tip:GetOwner()==frame then tip:Hide() end
        if not Combat() then MoveOverlay:Paint(r) end
    end)
    frame:SetScript("OnMouseDown",function()
        r.dragged=false
        r.pressedBinding=r.binding
        r.pressRevision=r.revision
    end)
    frame:SetScript("OnDragStart",function() StartDrag(r) end)
    frame:SetScript("OnDragStop",function() StopDrag(r) end)
    frame:SetScript("OnClick",function(_,button)
        if r.dragged then r.dragged=false; return end
        if not frame:IsShown() or r.pressRevision~=r.revision or r.pressedBinding~=r.binding or not Allowed(r) then return end
        local m=RS.MoveManager
        if button=="RightButton" then
            if _G.IsShiftKeyDown and _G.IsShiftKeyDown() then
                if m then m:HideTarget(r) end
            else OpenSettings(r) end
        elseif button=="LeftButton" then
            if m and m:Valid(r) then m:Select(r) end
            RS:ShowMoveNudgeFrame(r.target,Config(r))
        end
    end)
end

local function TargetFrameLevel(r, frame, cap)
    local record = frame.__rsMoveOverlayRecord
    if record and record.overlay == frame then return 0 end
    local frameStrata = frame.GetFrameStrata and frame:GetFrameStrata()
    local level = frame.GetFrameLevel and frame:GetFrameLevel() or 0
    if cap and (STRATA_ORDER[frameStrata] or 0) > STRATA_ORDER[cap] then
        r.targetLayers = r.targetLayers or {}
        local entry = r.targetLayers[frame]
        if not entry then
            entry = { frame = frame }
            r.targetLayers[frame] = entry
            r.targetLayers[#r.targetLayers+1] = entry
        end
        entry.strata = frameStrata
        frame:SetFrameStrata(cap)
    end
    if frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do
            level = math.max(level, TargetFrameLevel(r, child, cap))
        end
    end
    return level
end

function MoveOverlay:UpdateLayer(r, mainOpen)
    if Combat() then return end
    local settingsOpen = mainOpen or self:HasOpenSettings()
    local strata = settingsOpen and "MEDIUM" or "DIALOG"
    local cap = self.shown[r] and strata or nil
    if r.layerCap ~= cap then RestoreTargetLayers(r) end
    r.layerCap = cap
    -- Frame levels only order frames within the same strata. Cap the active
    -- target tree so it also stays below the settings shell or move console.
    local level = TargetFrameLevel(r, r.target, cap)
    if r.config.relatedFrames then
        for _, related in pairs(r.config.relatedFrames) do
            level = math.max(level, TargetFrameLevel(r, related, cap))
        end
    end
    local targetLevel = r.target.GetFrameLevel and r.target:GetFrameLevel() or 0
    level = math.max(level + 1, r.sessionLevel or targetLevel + (r.config.frameLevelOffset or 10))
    r.overlay:SetFrameStrata(strata)
    r.overlay:SetFrameLevel(level)
end

function MoveOverlay:MainVisibilityChanged(open)
    if Combat() then return end
    for record in pairs(self.shown) do self:UpdateLayer(record, open) end
end

function MoveOverlay:HasOpenSettings()
    return self.settingsSessions ~= nil and next(self.settingsSessions) ~= nil
end

function MoveOverlay:SettingsVisibilityChanged(session, open)
    if open then
        self.settingsSessions = self.settingsSessions or {}
        self.settingsSessions[session] = true
    elseif self.settingsSessions then
        self.settingsSessions[session] = nil
    end
    local window = RS.UISystem and RS.UISystem.mainWindow
    self:MainVisibilityChanged(window and window:IsOpen())
end

function MoveOverlay:SetTargetStrata(frame, strata)
    local r = frame.__rsMoveOverlayRecord
    local entry = r and r.targetLayers and r.targetLayers[frame]
    if entry then entry.strata = strata end
    if not frame.GetFrameStrata or frame:GetFrameStrata() ~= strata then frame:SetFrameStrata(strata) end
    if r and self.shown[r] then
        local window = RS.UISystem and RS.UISystem.mainWindow
        self:UpdateLayer(r, window and window:IsOpen())
    end
end

function MoveOverlay:GetTargetStrata(frame)
    local r = frame.__rsMoveOverlayRecord
    local entry = r and r.targetLayers and r.targetLayers[frame]
    return entry and entry.strata or frame:GetFrameStrata()
end

local function LayoutOverlay(r)
    local cfg, frame, target = r.config, r.overlay, r.target
    if cfg.getBounds then
        -- Bounds are relative to the mover's bottom-left in target units.
        local left, bottom, right, top = cfg.getBounds(target)
        local factor = scale(target) / scale(frame)
        if left == r.boundsLeft and bottom == r.boundsBottom and right == r.boundsRight
            and top == r.boundsTop and factor == r.boundsScale then return false end
        r.boundsLeft, r.boundsBottom, r.boundsRight, r.boundsTop = left, bottom, right, top
        r.boundsScale = factor
        frame:ClearAllPoints()
        if left then
            frame:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", left * factor, bottom * factor)
            frame:SetPoint("TOPRIGHT", target, "BOTTOMLEFT", right * factor, top * factor)
        else
            frame:SetAllPoints(target)
        end
    elseif cfg.layout then
        cfg.layout(frame,target)
    else
        frame:ClearAllPoints()
        frame:SetAllPoints(target)
    end
    return true
end

function MoveOverlay:RefreshBounds(r)
    if Combat() or not self.shown[r] or not r.config.getBounds or not LayoutOverlay(r) then return end
    if self:Paint(r) then self:RefreshLabels() end
    if RS.MoveNudge and RS.MoveNudge.target == r.target then RS.MoveNudge:Place() end
end

function MoveOverlay:Refresh(r, deferLabels)
    if not r or not r.overlay then return false end
    LayoutOverlay(r)
    local window = RS.UISystem and RS.UISystem.mainWindow
    self:UpdateLayer(r, window and window:IsOpen())
    local painted = self:Paint(r)
    if painted and self.shown[r] and not deferLabels then self:RefreshLabels() end
    return painted
end

function MoveOverlay:Ensure(target,config)
    if not target then return end
    config=config or {}
    local r=target.__rsMoveOverlayRecord
    if not r then
        if not config.createFrame then return end
        local frame=config.createFrame(config.parent or target)
        if not frame then return end
        self.created=self.created+1
        r={target=target,overlay=frame,config=config,dragActive=false,dragged=false,createdIndex=self.created,
            stableId=tostring(config.id or string.format("%s/%06d",config.label or "",self.created))}
        frame.__rsMoveOverlayRecord,target.__rsMoveOverlayRecord=r,r
        frame:EnableMouse(true)
        frame:RegisterForClicks("LeftButtonUp","RightButtonUp")
        frame:RegisterForDrag("LeftButton")
        if frame.SetBackdrop then frame:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8"}) end
        r.label=frame:CreateFontString(nil,"OVERLAY")
        if r.label.SetWordWrap then r.label:SetWordWrap(false) end
        if r.label.SetMaxLines then r.label:SetMaxLines(1) end
        BindScripts(r)
        frame:Hide()
    end
    local manager=RS.MoveManager
    if r.config~=config then
        r.revision=(r.revision or 0)+1
        r.boundsScale=nil
    end
    if r.config~=config then self:CancelDrag(r) end
    if r.config~=config and manager and manager:Valid(r) then
        if manager.selected==r then manager:Select(nil) end
        manager.bindingSerial=manager.bindingSerial+1
        r.binding=manager.bindingSerial
    end
    -- Runtime cleanup may have removed input handlers from a retained button.
    if not r.overlay:GetScript("OnDragStart") then BindScripts(r) end
    r.config=config
    r.Refresh = r.Refresh or function() return MoveOverlay:Refresh(r) end
    r.createFrame,r.parent,r.layout=config.createFrame,config.parent or target,config.layout
    if RS.MoveManager then RS.MoveManager:Bind(r, true) end
    if not self:Refresh(r) then return end
    return r.overlay,r
end

function RS:ShowMoveNudgeFrame(target, config)
    if self.MoveNudge then return self.MoveNudge:Show(target,config) end
end

function MoveOverlay:GetDiagnostics()
    return { created = self.created }
end

ClassicUI.MoveOverlay = MoveOverlay
RS.MoveOverlay = MoveOverlay
