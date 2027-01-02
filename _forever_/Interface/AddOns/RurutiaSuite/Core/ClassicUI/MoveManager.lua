local _, RS = ...

local ClassicUI = RS.ClassicUI
if type(ClassicUI) ~= "table" then
    error("MoveManager requires ClassicUI before it", 2)
end

local MoveManager = {}
MoveManager.__index = MoveManager

local function TrimLower(value)
    value = type(value) == "string" and value or ""
    value = string.gsub(value, "^%s+", "")
    value = string.gsub(value, "%s+$", "")
    return string.lower(value)
end

function MoveManager:New(options)
    options = options or {}
    local instance = setmetatable({}, self)
    instance.providers = options.providers
    instance.external = options.external
    instance.nudge = options.nudge
    instance.system = options.system
    instance.getProfile = options.getProfile
    instance.print = options.print or RS.Print
    instance.onStateChanged = options.onStateChanged
    instance.inCombat = options.inCombat or _G.InCombatLockdown
    instance.onCombatDeferred = options.onCombatDeferred
    instance.allCommandMode = options.allCommandMode or "toggle"
    instance.isMoveMode = false
    instance.state = "idle"
    instance.generation = 0
    instance.bindingSerial = 0
    instance.bindings = {}
    instance.opened = {}
    instance.externalOpened = {}
    instance.externalRows = {}
    instance.subscriptions = {}
    instance.hiddenCount = 0
    instance.sessionEvents = options.sessionEvents
    instance.console = RS.ClassicUI.MoveConsole:New(instance, options.owner)
    instance.externalState = {}
    instance.moveModules = {}
    instance.commandCount = 0
    instance.stateChanges = 0
    instance.pendingRsMoveMode = nil
    instance.pendingAllMove = nil
    return instance
end

function MoveManager:Print(message)
    if type(self.print) == "function" then self.print(message) end
end

function MoveManager:GetProfile()
    return type(self.getProfile) == "function" and self.getProfile() or nil
end

function MoveManager:IsOffscreenDragEnabled()
    local profile = self:GetProfile()
    return profile and profile.moveSettings
        and profile.moveSettings.allowOffscreenDrag == true or false
end

function MoveManager:SetAllowOffscreenDrag(enabled)
    local profile = self:GetProfile()
    if not profile then return false end
    profile.moveSettings = profile.moveSettings or {}
    profile.moveSettings.allowOffscreenDrag = enabled and true or false
    self.providers:RefreshClamp()
    self:RefreshPage("offscreen")
end

function MoveManager:ResetAllRsPositions()
    self.providers:ResetAll()
    self:RefreshPage("reset")
end

function MoveManager:GetRsMoveModules(reusableResult)
    return self.providers:GetMovableModules(reusableResult or self.moveModules)
end

function MoveManager:NotifyStateChanged()
    self.stateChanges = self.stateChanges + 1
    if type(self.onStateChanged) == "function" then
        self.onStateChanged(self.isMoveMode, self.externalState)
    end
    self:RefreshPage("move-state")
end

function MoveManager:GetMoveSettings(write)
    local profile = self:GetProfile()
    if not profile then return {} end
    if type(profile.moveSettings) ~= "table" then
        if not write then return {} end
        profile.moveSettings = {}
    end
    return profile.moveSettings
end

function MoveManager:IsTargetAvailable(record)
    local module = record.module
    if not module or record.target.__rsMoveOverlayRecord ~= record then return false end
    if module.isUnlocked == false or module.unlocked == false or module.IsUnlocked == false then return false end
    if type(module.IsUnlocked) == "function" and module:IsUnlocked() == false then return false end
    if module.IsEnabled and not module:IsEnabled() then return false end
    return not record.config.canInteract or record.config.canInteract(record.target) ~= false
end

function MoveManager:Bind(record, explicit)
    local module = self.enteringModule
    if not module and record.retired == "hidden" and record.generation == self.generation
        and self:IsTargetAvailable(record) then
        for _, opened in ipairs(self.opened) do
            if opened == record.module then module = opened; break end
        end
    end
    if self.bindings[record] or (record.retired and not module and not explicit) then return end
    -- Preview and live frames share a logical id. Retire the old gesture
    -- before the replacement receives input, including during a drag.
    if module or self.state == "active" or self.state == "dragging" then
        for old in pairs(self.bindings) do
            if old.stableId == record.stableId then
                module = module or old.module
                local hidden = old.hidden
                local sessionLevel = old.sessionLevel
                self:ReleaseRecord(old, "replaced")
                if self.state == "dragging" then record.sessionLevel = sessionLevel end
                if hidden then
                    record.hidden = true
                    self.hiddenCount = self.hiddenCount + 1
                end
                break
            end
        end
    end
    if not module or (self.state ~= "entering" and self.state ~= "active" and self.state ~= "dragging") then return end
    self.bindingSerial = self.bindingSerial + 1
    record.retired = nil
    record.binding = self.bindingSerial
    record.pressRevision = -1
    record.generation = self.generation
    record.module = module
    record.owner = module.__rsMoveOwner or module.addon
    self.bindings[record] = true
    if self.state == "active" then self:SortBindings() end
end

function MoveManager:Valid(record)
    return record and not record.retired and self.bindings[record] and record.generation == self.generation
        and (self.state == "active" or self.state == "dragging")
end

function MoveManager:SortBindings()
    local entries, screen = {}, RS.MoveOverlay.Rect(_G.UIParent)
    for r in pairs(self.bindings) do
        entries[#entries+1] = {record=r, id=r.stableId, visibleArea=RS.MoveGeometry.VisibleArea(RS.MoveOverlay.Rect(r.overlay), screen)}
    end
    RS.MoveGeometry.SortByVisibleAreaDesc(entries)
    local level = 30
    for _, entry in ipairs(entries) do
        entry.record.sessionLevel = level + 3
        RS.MoveOverlay:Refresh(entry.record, true)
        level = entry.record.overlay:GetFrameLevel()
    end
    RS.MoveOverlay:RefreshLabels()
end

function MoveManager:Select(record)
    if record and not self:Valid(record) then return end
    local old = self.selected
    self.selected = record
    if old and old ~= record then
        old.selected = nil
        if not (self.inCombat and self.inCombat()) then RS.MoveOverlay:Paint(old) end
    end
    if record then record.selected = true; RS.MoveOverlay:Paint(record) end
    if not record then self.nudge:Hide() end
end

function MoveManager:HideTarget(r)
    if not self:Valid(r) or r.hidden then return end
    if self.dragRecord == r then RS.MoveOverlay:CancelDrag(r) end
    if self.selected == r then self:Select(nil) end
    r.hidden = true
    RS.MoveOverlay:HideTemporarily(r)
    self.hiddenCount = self.hiddenCount+1
    self.console:Refresh()
end

local function ClearTemporaryHide(r)
    if r.hideHook then
        RS.MoveManagerModule:RemoveHook(r.hideHook)
        r.hideHook = nil
    end
    r.hidden = nil
end

function MoveManager:ShowHidden()
    for r in pairs(self.bindings) do
        if r.hidden then
            if self:Valid(r) and self:IsTargetAvailable(r) then
                ClearTemporaryHide(r)
                self.hiddenCount = self.hiddenCount-1
                r.overlay:Show()
            else
                self:ReleaseRecord(r, "hidden")
            end
        end
    end
    self.console:Refresh()
end

function MoveManager:OnOverlayHidden(r)
    if not self:Valid(r) or r.hidingTemporarily then return end
    if r.hidden or not self:IsTargetAvailable(r) then
        self:ReleaseRecord(r, "hidden")
        self.console:Refresh()
    end
end

function MoveManager:BeginDrag(r)
    if not self:Valid(r) or self.state ~= "active" then return false end
    self:Select(r)
    self.nudge:Hide()
    self.dragRecord, self.state = r, "dragging"
    self.console:Keyboard(false)
    return true
end

function MoveManager:EndDrag()
    self.dragRecord = nil
    if self.state == "dragging" then
        if self.inCombat and self.inCombat() then self:Interrupt(); return end
        self.state = "active"
        self.console:Keyboard(true)
    end
end

function MoveManager:ReleaseRecord(r, reason)
    r.retired = reason or "session"
    if self.dragRecord == r then RS.MoveOverlay:CancelDrag(r) end
    if self.selected == r then self:Select(nil)
    elseif self.nudge.target == r.target then self.nudge:Hide() end
    if r.hidden then self.hiddenCount=self.hiddenCount-1 end
    RS.MoveOverlay:ClearInteraction(r)
    ClearTemporaryHide(r)
    r.selected,r.sessionLevel,r.binding = nil,nil,nil
    -- Keep the provider association so an explicit unlock can reuse this overlay in the same session.
    if reason ~= "hidden" then r.module,r.generation = nil,nil end
    r.pressRevision = -1
    self.bindings[r] = nil
    local overlay = r.overlay
    if not (self.inCombat and self.inCombat()) or (overlay.IsProtected and not overlay:IsProtected()) then
        overlay:EnableMouse(false)
        r.mouseReleased = true
        overlay:Hide()
    end
end

function MoveManager:ReleaseProvider(name)
    for r in pairs(self.bindings) do
        if r.module.__rsMoveProviderName == name then self:ReleaseRecord(r, "unregistered") end
    end
    -- The unregistering extension owns its final lock (or its deferred lock).
    for i=#self.opened,1,-1 do
        if self.opened[i].__rsMoveProviderName == name then table.remove(self.opened,i) end
    end
    if self.state == "active" then self.console:Refresh() end
end

function MoveManager:StopSubscriptions()
    for key,stop in pairs(self.subscriptions) do
        self.subscriptions[key] = nil
        pcall(stop)
    end
end

function MoveManager:Interrupt(disabling)
    if self.state ~= "active" and self.state ~= "dragging" then return end
    self.state, self.interruptedGeneration = "combat_interrupted", self.generation
    self:StopSubscriptions()
    if self.sessionEvents then self.sessionEvents(false) end
    self.console:Hide()
    self.nudge:Hide()
    for r in pairs(self.bindings) do
        RS.MoveOverlay:CancelDrag(r)
        RS.MoveOverlay:ClearInteraction(r)
        if not (r.overlay.IsProtected and r.overlay:IsProtected()) then r.overlay:Hide() end
    end
    self.dragRecord=nil
    if not disabling and self.onCombatDeferred then self.onCombatDeferred() end
end

function MoveManager:Exit(callback, suppressRestore)
    if self.state == "exiting" or self.state == "entering" then return false end
    if self.state == "idle" and #self.opened == 0 and not next(self.externalOpened) then
        if callback then return callback() end
        return false
    end
    if self.inCombat and self.inCombat() then self:Interrupt(); return false end
    self.state = "exiting"
    RS.MoveManagerModule:FlushDeferredDragStops()
    self.console:Hide()
    self.nudge:Hide()
    if self.sessionEvents then self.sessionEvents(false) end
    self:StopSubscriptions()
    for r in pairs(self.bindings) do self:ReleaseRecord(r) end
    local failed = {}
    for _,module in ipairs(self.opened) do
        local ok, result = pcall(module.SetUnlocked,module,false)
        if not ok or result == false then failed[#failed+1] = module end
    end
    self.opened = failed
    for key,entry in pairs(self.externalOpened) do
        local ok,locked = true,true
        if self:IsExternalUnlocked(entry) then ok,locked=pcall(self.external.Lock,self.external,entry) end
        if ok and locked then
            self.externalState[key],self.externalOpened[key] = false,nil
        else
            self:Print(entry.name .. " 锁定失败，请手动操作。")
        end
    end
    self.externalRows = {}
    self.interruptedGeneration = nil
    if (#failed > 0 or next(self.externalOpened)) and suppressRestore then
        self:Print("移动收尾失败，未能锁定的实例将在下次进入前重试。")
        self.state,self.isMoveMode,self.origin = "idle",false,nil
        self:NotifyStateChanged()
        return false
    elseif #failed > 0 or next(self.externalOpened) then
        self.state,self.isMoveMode = "active",true
        if self.sessionEvents then self.sessionEvents(true) end
        self.console:Show()
        self:Print("部分模块仍在移动模式，请再次点击「锁定」。")
        self:NotifyStateChanged()
        return false
    end
    local origin = self.origin
    self.state,self.isMoveMode,self.origin = "idle",false,nil
    self:NotifyStateChanged()
    if callback then return callback() end
    if not suppressRestore and origin and origin.wasOpen and not self.system.mainWindow:IsOpen() then
        self.system:OpenMain(origin.pageId)
    end
    return true
end

function MoveManager:SetRsMoveMode(unlocked)
    if self.disabled then return false end
    if self.inCombat and self.inCombat() then
        self.pendingAllMove = nil
        self.pendingRsMoveMode = unlocked == true
        if self.onCombatDeferred then self.onCombatDeferred() end
        self:Print("战斗中暂不切换移动状态，脱战后会自动执行。")
        return false
    end
    if not unlocked then return self:Exit() end
    if self.state ~= "idle" then return self.isMoveMode end
    if #self.opened > 0 or next(self.externalOpened) then
        if not self:Exit(nil,true) then return false end
    end
    RS.MoveOverlay:EndStandalone()
    RS.MoveManagerModule:FlushDeferredDragStops()
    self.generation = self.generation+1
    self.state = "entering"
    local window = self.system and self.system.mainWindow
    self.origin = {wasOpen=window and window:IsOpen() or false, pageId=window and window.currentPage}
    if self.origin.wasOpen then self.system:CloseMain() end
    for _,module in ipairs(self:GetRsMoveModules()) do
        self.enteringModule = module
        local ok,result = pcall(module.SetUnlocked,module,true)
        if ok and result ~= false then
            -- A module may already be unlocked from its settings page. Show()
            -- does not fire again on an already visible, retained overlay.
            local frames = module._resources and module._resources.frames
            if frames then
                for record in pairs(RS.MoveOverlay.shown) do
                    if frames[record.overlay] then self:Bind(record) end
                end
            end
        end
        self.enteringModule = nil
        if ok and result ~= false then
            self.opened[#self.opened+1]=module
            local service=RS.MoveManagerModule
            if service and service.deferredMovements then service.deferredMovements[module]=nil end
        else
            pcall(module.SetUnlocked,module,false)
            self:ReleaseProvider(module.__rsMoveProviderName)
            self:Print(tostring(module.__rsMoveProviderName or module.name) .. " 解锁失败：" .. tostring(result))
        end
    end
    self.isMoveMode = #self.opened > 0 or self.enterAll == true
    self.state = "active"
    if not self.isMoveMode then
        self:Print("没有可解锁的动作条或标记模块。")
        self:Exit()
        return false
    end
    self:SortBindings()
    if self.sessionEvents then self.sessionEvents(true) end
    self.console:Show()
    self:NotifyStateChanged()
    return true
end

function MoveManager:FlushPendingRsMoveMode()
    if type(self.inCombat) == "function" and self.inCombat() then return false end
    if self.interruptedGeneration == self.generation then
        if not self:Exit(nil,true) then return false end
    end
    local pendingAll = self.pendingAllMove
    if pendingAll ~= nil then
        self.pendingAllMove = nil
        if pendingAll == "toggle" then
            return self:ToggleAllMove() ~= false
        end
        self:UnlockAllMove()
        return true
    end
    local pending = self.pendingRsMoveMode
    if pending == nil then return false end
    self.pendingRsMoveMode = nil
    return self:SetRsMoveMode(pending)
end

function MoveManager:ToggleMarkerAnchors()
    if self.state == "combat_interrupted" then return self:SetRsMoveMode(true) end
    return self:SetRsMoveMode(not self.isMoveMode)
end

function MoveManager:GetExternalStateKey(entry)
    return entry.stateKey or entry.addon or entry.id
end

function MoveManager:IsExternalUnlocked(entry)
    if type(entry.getState) == "function" then
        local ok, state = pcall(entry.getState, self.external, entry)
        return ok and state == true
    end
    return self.externalState[self:GetExternalStateKey(entry)] == true
end

function MoveManager:ToggleExternal(entryOrID)
    local entry = type(entryOrID) == "table" and entryOrID or self.external:GetEntry(entryOrID)
    if not self.external:IsMoveAvailable(entry) then return false end
    local key = self:GetExternalStateKey(entry)
    local wasUnlocked = self:IsExternalUnlocked(entry)
    local succeeded
    if wasUnlocked then
        succeeded = self.external:Lock(entry)
        if succeeded then self.externalState[key] = false end
    else
        succeeded = self.external:Unlock(entry)
        if succeeded then self.externalState[key] = true end
    end
    if succeeded and self.externalRows[key] then
        self.externalOpened[key] = not wasUnlocked and entry or nil
        self.externalRows[key].lockSent = wasUnlocked
        self.console:Refresh()
    end
    if not succeeded then self:Print(entry.name .. (wasUnlocked and " 锁定失败" or " 解锁失败") .. "，请手动操作。") end
    self:NotifyStateChanged()
    return succeeded
end

function MoveManager:TriggerExternalMoveCommands()
    local count, generation = 0,self.generation
    for _,entry in ipairs(self.external:GetEntries()) do
        local key = self:GetExternalStateKey(entry)
        if entry.includeInAll ~= false and self.external:IsMoveAvailable(entry) then
            local active = self:IsExternalUnlocked(entry)
            if not active then
                self.enteringModule = entry
                local ok, unlocked = pcall(self.external.Unlock,self.external,entry)
                self.enteringModule = nil
                if ok and unlocked then
                    self.externalState[key] = true
                    if self.isMoveMode then self.externalOpened[key] = entry end
                    count = count+1
                else
                    for record in pairs(self.bindings) do
                        if record.module == entry then self:ReleaseRecord(record) end
                    end
                end
            end
            if self.isMoveMode then
                local row = self.externalRows[key] or {entry=entry}
                row.lockSent = false
                self.externalRows[key]=row
                if entry.subscribe and not self.subscriptions[key] then
                    local ok,stop = pcall(entry.subscribe,self.external,row,function()
                        if self.generation == generation and self.state == "active" then self.console:Refresh() end
                    end)
                    if ok and type(stop)=="function" then self.subscriptions[key]=stop end
                end
            end
        end
    end
    if self.isMoveMode then
        self:SortBindings()
        self.console:Refresh()
    end
    self:NotifyStateChanged()
    return count
end

function MoveManager:IsAllUnlocked()
    if not self.isMoveMode then return false end
    local entries = self.external:GetEntries()
    local index = 1
    while index <= #entries do
        local entry = entries[index]
        if entry.includeInAll ~= false and self.external:IsMoveAvailable(entry)
            and not self:IsExternalUnlocked(entry) then
            return false
        end
        index = index + 1
    end
    return true
end

function MoveManager:ToggleAllMove()
    if self.disabled then return false end
    if type(self.inCombat) == "function" and self.inCombat() then
        self.pendingRsMoveMode = nil
        self.pendingAllMove = "toggle"
        if type(self.onCombatDeferred) == "function" then self.onCombatDeferred(true) end
        self:Print("战斗中暂不切换全部移动状态，脱战后会自动执行。")
        return false
    end
    if self:IsAllUnlocked() then
        return self:Exit()
    end
    self:UnlockAllMove()
    return true
end

function MoveManager:UnlockAllMove()
    if self.disabled then return 0 end
    if type(self.inCombat) == "function" and self.inCombat() then
        self.pendingRsMoveMode = nil
        self.pendingAllMove = "unlock"
        if type(self.onCombatDeferred) == "function" then self.onCombatDeferred(true) end
        self:Print("战斗中暂不解锁全部移动模块，脱战后会自动执行。")
        return 0
    end
    self.enterAll = true
    local entered = self:SetRsMoveMode(true)
    self.enterAll = nil
    if not entered then return 0 end
    local count = self:TriggerExternalMoveCommands()
    if count > 0 then
        self:Print(string.format(
            "已解锁 %d 个外部插件。提示：/rsm 仅切换 RS 模块，/rsm all 全部解锁。",
            count
        ))
    end
    return count
end

function MoveManager:OnMoveCommandAll()
    if self.allCommandMode == "unlock-only" then
        return self:UnlockAllMove()
    end
    return self:ToggleAllMove()
end

function MoveManager:OnMoveCommand(input)
    self.commandCount = self.commandCount + 1
    if TrimLower(input) == "all" then
        self:OnMoveCommandAll()
        return
    end
    self:ToggleMarkerAnchors()
end

function MoveManager:OpenExternalSettings(entryOrID)
    if self.nudge:IsShown() then self.nudge:Hide() end
    return self.external:OpenSettings(entryOrID)
end

function MoveManager:InvokeExternalAction(entryOrID)
    return self.external:InvokeAction(entryOrID)
end

function MoveManager:LockExternalModules()
    local entries = self.external:GetEntries()
    local locked = 0
    local index = 1
    while index <= #entries do
        local entry = entries[index]
        local key = self:GetExternalStateKey(entry)
        if entry.canMove and self.externalState[key] and self.external:IsAvailable(entry) and self:IsExternalUnlocked(entry)
            and self.external:Lock(entry) then
            self.externalState[key] = false
            locked = locked + 1
        end
        index = index + 1
    end
    if locked > 0 then self:NotifyStateChanged() end
    return locked
end

function MoveManager:RefreshPage(reason)
    local pages = self.system and self.system.pages
    if pages and type(pages.Refresh) == "function" then
        return pages:Refresh("movemanager", reason)
    end
    return false
end

function MoveManager:GetDiagnostics()
    local unlocked = 0
    for _, entry in ipairs(self.external:GetEntries()) do
        if entry.canMove and self.external:IsAvailable(entry) and self:IsExternalUnlocked(entry) then
            unlocked = unlocked + 1
        end
    end
    return {
        moveMode = self.isMoveMode,
        state = self.state,
        generation = self.generation,
        hiddenCount = self.hiddenCount,
        opened = #self.opened,
        externalUnlocked = unlocked,
        commands = self.commandCount,
        stateChanges = self.stateChanges,
        pendingRsMoveMode = self.pendingRsMoveMode,
        pendingAllMove = self.pendingAllMove,
    }
end

ClassicUI.MoveManager = MoveManager
