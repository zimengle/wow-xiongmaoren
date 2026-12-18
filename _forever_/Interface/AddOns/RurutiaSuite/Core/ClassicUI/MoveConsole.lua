local _, RS = ...
local G = RS.MoveGeometry
local Console = {}
Console.__index = Console
RS.ClassicUI.MoveConsole = Console

local arrows = {LEFT={-1,0}, RIGHT={1,0}, UP={0,1}, DOWN={0,-1}}
local DEFAULT_Y = -116
local function hide(frame) frame:Hide() end
local onePixel = RS.UI.PixelBorder.OnePixel

function Console:New(manager, owner)
    return setmetatable({manager=manager,owner=owner, controls={}, lines={}},self)
end

function Console:Ensure()
    if self.frame then return end
    local parent = _G.UIParent
    local components = self.manager.system.components
    self.panel = components:Create("popup", parent, {
        width=292, height=78, backgroundToken="color.window.background", borderToken="color.accent",
        frameStrata="FULLSCREEN_DIALOG", frameLevel=100,
    })
    local frame = self.panel.frame
    self.frame = frame
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    self.title = components:Create("button", frame, {
        text="RS工具箱 · 解锁移动", width=272, height=25, point="TOP", relativeTo=frame,
        y=-7, fontKey="heading", textToken="color.accent", noBackdrop=true, noBorder=true, pressOffset=false,
    })
    local title = self.title.frame
    local label = self.title.label
    -- The portrait plus gap add 30 units to the left of the text.
    label:ClearAllPoints()
    label:SetPoint("CENTER", title, "CENTER", 15, 0)
    local icon = title:CreateTexture(nil,"ARTWORK")
    icon:SetTexture("Interface\\AddOns\\RurutiaSuite\\Media\\icon-transparent.png")
    icon:SetSize(24,24)
    icon:SetPoint("RIGHT",label,"LEFT",-6,0)
    title:RegisterForClicks("RightButtonUp")
    local function startDrag()
        if self.moving then return end
        frame:StartMoving()
        self.moving=true
    end
    local function stopDrag()
        if not self:StopMoving() then return end
        local rect = RS.MoveOverlay.Rect(frame)
        local screen = RS.MoveOverlay.Rect(parent)
        if rect and screen then
            self.offsetX=(rect.left+rect.right-screen.left-screen.right)/2
            self.offsetY=rect.top-screen.top
        end
        self:Refresh()
    end
    local function reset(_,button)
        if button~="RightButton" or self.moving then return end
        self.offsetX,self.offsetY=nil,nil
        self:Refresh()
    end
    for _,handle in ipairs({title,frame}) do
        handle:RegisterForDrag("LeftButton")
        handle:SetScript("OnDragStart",startDrag)
        handle:SetScript("OnDragStop",stopDrag)
    end
    title:SetScript("OnClick",reset)
    frame:SetScript("OnMouseUp",reset)
    local function button(text, x, action)
        return components:Create("button", frame, {
            text=text, width=64, height=25, point="TOP", relativeTo=frame, x=x, y=-39,
            onAction=action, selectedBackgroundToken="color.accent.soft",
        })
    end
    self.gridButton = button("网格", -102, function()
        local settings = self.manager:GetMoveSettings(true)
        settings.gridMode = self.gridButton.selected and "off" or "bright"
        self:Refresh()
    end)
    self.borderButton = button("边框", -34, function()
        local settings = self.manager:GetMoveSettings(true)
        settings.showBorders = settings.showBorders == false
        self:Refresh()
        for record in pairs(self.manager.bindings) do RS.MoveOverlay:Paint(record) end
    end)
    self.settingsButton = button("设置", 34, function() self.manager.system:OpenMain() end)
    self.lockButton = button("锁定", 102, function() self.manager:Exit() end)
    self.restoreButton = components:Create("button", frame, {
        width=212, height=24, point="TOP", relativeTo=frame, y=-70, hidden=true,
        onAction=function() self.manager:ShowHidden() end,
    })
    self.restore = self.restoreButton.frame
    self.controls = {title, self.gridButton.frame, self.borderButton.frame, self.settingsButton.frame, self.lockButton.frame, self.restore}
    for _,control in ipairs(self.controls) do control:EnableMouse(true) end
    self.status = components:Create("label", frame, {
        width=226, height=1, point="TOP", relativeTo=frame, justifyH="CENTER",
        textToken="color.text.muted", hidden=true,
    })
    self.canvas = components.createFrame("Frame", nil, parent)
    self.canvas:SetFrameStrata("BACKGROUND")
    self.canvas:SetAllPoints(parent)
    self.canvas:EnableMouse(false)
    self.canvas:Hide()
    if self.owner then
        self.keyboard = self.owner:CreateFrame("Frame",nil,parent,nil,hide,"MoveConsole")
    else
        self.keyboard = components.createFrame("Frame",nil,parent)
    end
    self.keyboard:SetFrameStrata("FULLSCREEN_DIALOG")
    self.keyboard:Hide()
    self.keyHandler=function(_,key) self:Key(key) end
end

function Console:GridStep()
    local screen=_G.UIParent
    local s=1/onePixel(screen)
    return G.ComputeGridStep(screen:GetWidth()*s,screen:GetHeight()*s)/s
end

function Console:Grid(enabled)
    local canvas=self.canvas
    if not enabled then canvas:Hide(); return end
    local used=0
    local pixel=onePixel(canvas)
    local width, height = _G.UIParent:GetWidth(), _G.UIParent:GetHeight()
    canvas:Show()
    if self.gridWidth == width and self.gridHeight == height and self.gridPixel == pixel then return end
    self.gridWidth, self.gridHeight, self.gridPixel = width, height, pixel
    local function line(vertical,offset,alpha)
        used=used+1
        local texture=self.lines[used]
        if not texture then
            texture=canvas:CreateTexture(nil,"ARTWORK")
            self.lines[used]=texture
        end
        texture:ClearAllPoints()
        if vertical then
            texture:SetPoint("TOP",canvas,"TOP",offset,0)
            texture:SetPoint("BOTTOM",canvas,"BOTTOM",offset,0)
            texture:SetWidth(pixel)
        else
            texture:SetPoint("LEFT",canvas,"LEFT",0,offset)
            texture:SetPoint("RIGHT",canvas,"RIGHT",0,offset)
            texture:SetHeight(pixel)
        end
        texture:SetColorTexture(1,1,1,alpha)
        texture:Show()
    end
    line(true,0,.55)
    line(false,0,.55)
    local step=self:GridStep()
    local alpha=.16
    for i=1,math.floor(_G.UIParent:GetWidth()/2/step) do
        line(true,i*step,alpha)
        line(true,-i*step,alpha)
    end
    for i=1,math.floor(_G.UIParent:GetHeight()/2/step) do
        line(false,i*step,alpha)
        line(false,-i*step,alpha)
    end
    for i=used+1,#self.lines do self.lines[i]:Hide() end
end

function Console:Key(key)
    local m=self.manager
    if m.state~="active" or m.inCombat and m.inCombat() then return end
    local focus=_G.GetCurrentKeyBoardFocus and _G.GetCurrentKeyBoardFocus()
    local nudge=m.nudge
    if not focus and nudge:IsShown() then
        focus=nudge.xEdit.frame:HasFocus() or nudge.yEdit.frame:HasFocus()
    end
    local direction=arrows[key]
    local mainOpen = m.system.mainWindow and m.system.mainWindow:IsOpen()
    local handled=not focus and not RS.MoveOverlay:HasOpenSettings() and not m.external:HasOpenSettings()
        and not (key=="ESCAPE" and mainOpen) and (key=="ESCAPE" or direction and m:Valid(m.selected))
    if self.keyboard.SetPropagateKeyboardInput then self.keyboard:SetPropagateKeyboardInput(not handled) end
    if not handled then return end
    if direction then
        -- Use the same coordinate deltas as the popup's arrow buttons.
        RS.MoveOverlay:Nudge(m.selected,direction[1],direction[2])
    elseif m.nudge:IsShown() then m.nudge:Hide()
    elseif m.selected then m:Select(nil)
    else m:Exit() end
end

function Console:Keyboard(active)
    if active and self.manager.inCombat and self.manager.inCombat() then active=false end
    local frame=self.keyboard
    if self.listening==active then return end
    self.listening=active
    frame:SetScript("OnKeyDown",active and self.keyHandler or nil)
    frame:EnableKeyboard(active)
    if active then
        if frame.SetPropagateKeyboardInput then frame:SetPropagateKeyboardInput(true) end
        frame:Show()
    else frame:Hide() end
end

function Console:Position()
    if self.moving then return end
    local screen=RS.MoveOverlay.Rect(_G.UIParent)
    if not screen then return end
    local frame=self.frame
    local w,h=frame:GetWidth(),frame:GetHeight()
    local offsetX,offsetY=self.offsetX or 0,self.offsetY or DEFAULT_Y
    local x=(screen.left+screen.right-w)/2+offsetX
    local y=screen.top-h+offsetY
    local rect=G.ComputeConsoleAvoidance({left=x,right=x+w,bottom=y,top=y+h},screen,self.manager.external:GetObstacles(),12*onePixel(_G.UIParent))
    frame:ClearAllPoints()
    if rect.left == x and rect.bottom == y then
        frame:SetPoint("TOP",_G.UIParent,"TOP",offsetX,offsetY)
    else
        frame:SetPoint("BOTTOMLEFT",_G.UIParent,"BOTTOMLEFT",rect.left-screen.left,rect.bottom-screen.bottom)
    end
end

function Console:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    local m = self.manager
    local settings = m:GetMoveSettings()
    local grid = settings.gridMode == "bright" or settings.gridMode == "faint"
    local borders = settings.showBorders ~= false
    self.gridButton.options.textToken = grid and "color.accent" or nil
    self.borderButton.options.textToken = borders and "color.accent" or nil
    self.gridButton:SetSelected(grid)
    self.borderButton:SetSelected(borders)
    self:RefreshTheme()
    self:Grid(grid)
    local offset = 70
    if m.hiddenCount > 0 then
        self.restoreButton:SetText("已隐藏 "..m.hiddenCount.." 个 · 全部显示")
        self.restore:Show()
        offset = 98
    else
        self.restore:Hide()
    end
    local rows={}
    for key,row in pairs(m.externalRows) do
        rows[#rows+1]=row.entry.name.." · "..m.external:Describe(row.entry,row.lockSent,m.externalState[key])
    end
    table.sort(rows)
    self.status:SetVisible(#rows > 0)
    if #rows > 0 then
        self.status.frame:ClearAllPoints()
        self.status.frame:SetPoint("TOP",self.frame,"TOP",0,-offset)
        self.status:SetText(table.concat(rows,"\n"))
        local height = self.status.label:GetStringHeight()
        self.status.frame:SetHeight(height)
        offset = offset + height
    end
    self.frame:SetHeight(offset+7)
    self:Keyboard(m.state=="active")
    self:Position()
    if m.nudge:IsShown() then m.nudge:Place() end
end

function Console:RefreshTheme()
    self.panel:RefreshTheme()
    self.title:RefreshTheme()
    self.gridButton:RefreshTheme()
    self.borderButton:RefreshTheme()
    self.settingsButton:RefreshTheme()
    self.lockButton:RefreshTheme()
    self.restoreButton:RefreshTheme()
    self.status:RefreshTheme()
end

function Console:Show()
    self:Ensure()
    if self.owner then
        for _,frame in ipairs({self.frame,self.canvas,self.keyboard}) do
            self.owner:OwnFrame(frame,hide,"MoveConsole")
        end
    end
    self.frame:Show()
    self.manager.system.theme:Subscribe(self,function()
        self:Refresh()
        for record in pairs(self.manager.bindings) do RS.MoveOverlay:Paint(record) end
    end)
    self:Refresh()
end

function Console:StopMoving()
    if not self.moving then return false end
    local frame=self.frame
    frame:StopMovingOrSizing()
    if frame.SetUserPlaced then frame:SetUserPlaced(false) end
    self.moving=nil
    return true
end

function Console:Hide()
    if not self.frame then return end
    self:StopMoving()
    self.manager.system.theme:Unsubscribe(self)
    self:Keyboard(false)
    self.canvas:Hide()
    self.frame:Hide()
end
