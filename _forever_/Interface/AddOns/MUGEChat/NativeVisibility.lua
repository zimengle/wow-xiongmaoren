local _,M=...
local V={hidden={},faded={},watched={},alphaHooks={}}
M.Visibility=V

-- The chat frames own the editor and the game's chat state. Never close a
-- chat window, unregister its events, change its parent or edit another DB.
local function blocked(frame)
    if M.read(frame.IsForbidden,frame) then return true end
    return M.read(InCombatLockdown) and frame.IsProtected and M.read(frame.IsProtected,frame)~=false
end

local function hide(frame)
    if not frame or type(frame.Hide)~="function" or type(frame.IsShown)~="function"
        or blocked(frame) then return end
    if not V.watched[frame] and frame.HookScript then
        V.watched[frame]=pcall(frame.HookScript,frame,"OnShow",function()
            if M.db.onlyMuge then V:queue() end
        end)
    end
    if M.read(frame.IsShown,frame) and pcall(frame.Hide,frame) then V.hidden[frame]=true end
end

-- ChatBarForever 1.0 registers its namespace and its frame under the same
-- name. Only touch existing widgets. Calling EnsureBar would create a bar
-- even for a player who disabled it in the other add-on's settings.
local function hideShortcuts()
    local ns=_G.ChatBarForever
    local module=ns and (ns.ChatBar or M.read(ns.GetModule,ns,"ChatBar"))
    local view=module and module.view
    local bar=module and (module.bar or (view and view.frame))
    if not bar and ns and ns.IsShown and ns.Hide then bar=ns end
    if bar then
        hide(bar)
    elseif ns and not V.scanned and UIParent.GetChildren then
        -- Some builds retain only the namespace in _G. The installed
        -- adapter parents the named bar directly to UIParent.
        V.scanned=true
        local ok,children=pcall(function() return {UIParent:GetChildren()} end)
        if ok then
            for _,frame in ipairs(children) do
                if not M.read(frame.IsForbidden,frame) and M.read(frame.GetName,frame)=="ChatBarForever" then
                    V.namedBar=frame
                    break
                end
            end
        end
    end
    if V.namedBar and V.namedBar~=bar then hide(V.namedBar) end
    hide(module and module.copyButton or _G.ChatBarCopyButton)
    -- The view may be created after login or re-enabled in its own settings.
    local class=ns and ns.ChatBarView
    if class and class~=V.barHook and type(class.EnsureBar)=="function" and hooksecurefunc then
        if pcall(hooksecurefunc,class,"EnsureBar",function()
            if M.db.onlyMuge then V.scanned=nil V:queue() end
        end) then V.barHook=class end
    end
end

local function captureMouse(f)
    return {click=M.read(f.IsMouseClickEnabled or f.IsMouseEnabled,f),
        motion=M.read(f.IsMouseMotionEnabled,f),wheel=M.read(f.IsMouseWheelEnabled,f)}
end
local function mouse(f,old,on)
    if old.click~=nil and f.EnableMouse then
        pcall(f.EnableMouse,f,on==true or (on==nil and old.click))
    end
    if old.motion~=nil and f.EnableMouseMotion then
        pcall(f.EnableMouseMotion,f,on==true or (on==nil and old.motion))
    end
    if old.wheel~=nil and f.EnableMouseWheel and on~=true then
        pcall(f.EnableMouseWheel,f,on==nil and old.wheel)
    end
end

-- Stock UI fallback. Keep the parent shown so Enter, / and reply still work.
local function fade(cf)
    local a=M.read(cf.GetAlpha,cf)
    if type(a)~="number" or not cf.SetAlpha then return end
    if not V.faded[cf] then
        local state=captureMouse(cf)
        state.alpha=a
        V.faded[cf]=state
    end
    -- Blizzard may rewrite the alpha without ever hiding/showing the frame.
    -- Watch only the stock renderer. In skin mode it owns its own fade.
    if not V.alphaHooks[cf] and hooksecurefunc and not M.read(InCombatLockdown) then
        V.alphaHooks[cf]=pcall(hooksecurefunc,cf,"SetAlpha",function(_,alpha)
            if V.enabled and M.db.onlyMuge and V.faded[cf] and not V.skin
                and type(M.clean(alpha))=="number" and alpha>0 and not blocked(cf) then
                pcall(cf.SetAlpha,cf,0)
            end
        end)
    end
    if a~=0 then pcall(cf.SetAlpha,cf,0) end
    mouse(cf,V.faded[cf],false)
end

-- Use the installed skin's own whole-stack visibility transition, including
-- its independently parented message renderer, sidebar, tabs and hit regions.
local function skin()
    local root=_G.EllesmereUI
    local ns=root and root._ModuleNS and root._ModuleNS.EllesmereUIChat
    local api=ns and ns.ECHAT
    if not api or type(api.SetChatAlpha)~="function" or type(api.RefreshVisibility)~="function" then return end
    if V.hooked~=api and hooksecurefunc then
        if pcall(hooksecurefunc,api,"SetChatAlpha",function(a)
            if not M.db.onlyMuge or not V.enabled or V.skin~=api
                or V.resetting or type(M.clean(a))~="number" or a==0 then return end
            -- The installed skin recalculates visibility *after* the combat
            -- event. Reset its target before its first animation frame.
            V.resetting=true
            local ok=pcall(api.SetChatAlpha,0)
            V.resetting=nil
            if not ok or V.editor or M.Dock.live then V:queue() end
        end) then V.hooked=api end
    end
    if pcall(api.SetChatAlpha,0) then V.skin=api return true end
end

-- The skin also fades the *editor* and disables mouse input. Override that
-- part only while a real Blizzard editor has focus, even with IM-style chat.
function V:focus(box)
    if not M.db.onlyMuge or not self.enabled or not box or not box:IsVisible()
        or M.read(box.HasFocus,box)~=true or blocked(box) then return end
    if self.editor and self.editor.box~=box then self:blur(self.editor.box) end
    if not self.editor then
        local state=captureMouse(box)
        state.ignore=M.read(box.IsIgnoringParentAlpha,box)
        state.box=box
        self.editor=state
    end
    if self.editor.ignore~=nil and box.SetIgnoreParentAlpha then pcall(box.SetIgnoreParentAlpha,box,true) end
    if box.SetAlpha then pcall(box.SetAlpha,box,1) end
    mouse(box,self.editor,true)
end

function V:blur(box)
    local state=self.editor
    if not state or state.box~=box then return end
    self.editor=nil
    if state.ignore~=nil and box.SetIgnoreParentAlpha then pcall(box.SetIgnoreParentAlpha,box,state.ignore) end
    mouse(box,state)
end

local function restore()
    V.enabled=false
    V.scanned,V.namedBar=nil,nil
    if V.editor then V:blur(V.editor.box) end
    for cf,state in pairs(V.faded) do
        pcall(cf.SetAlpha,cf,state.alpha)
        mouse(cf,state)
        V.faded[cf]=nil
    end
    for frame in pairs(V.hidden) do
        V.hidden[frame]=nil
        pcall(frame.Show,frame)
    end
    if V.skin then pcall(V.skin.RefreshVisibility) V.skin=nil end
end

function V:apply()
    -- Defer actual mode switches during lockdown. Continue maintaining the
    -- existing hidden mode, leaving protected widgets to PLAYER_REGEN_ENABLED.
    if M.read(InCombatLockdown) and (not self.enabled or not M.db.onlyMuge) then return end
    if not M.db.onlyMuge then
        if self.enabled then restore() end
        return
    end
    self.enabled=true
    hideShortcuts()
    if not skin() then
        for _,name in ipairs({"GeneralDockManager","ChatFrameMenuButton","ChatFrameChannelButton",
            "ChatFrameToggleVoiceDeafenButton","ChatFrameToggleVoiceMuteButton","QuickJoinToastButton"}) do
            hide(_G[name])
        end
        for i=1,20 do
            local name="ChatFrame"..i
            local cf=_G[name]
            if cf and not blocked(cf) then
                fade(cf)
                hide(cf.FontStringContainer)
                hide(cf.ScrollBar)
                hide(cf.ScrollToBottomButton)
                hide(_G[name.."Tab"])
                hide(_G[name.."ButtonFrame"])
            end
        end
    end
    local s=M.Dock.live or self.editor
    if s then self:focus(s.box) end
    -- Allow the initial fade (including its last mouse-state write) to finish.
    if self.skin and not self.recheck then
        self.recheck=true
        C_Timer.After(.6,function()
            V.recheck=nil
            if V.editor then V:focus(V.editor.box) end
        end)
    end
end

function V:queue()
    if self.queued then return end
    self.queued=true
    C_Timer.After(0,function() V.queued=nil V:apply() end)
end

function V:label()
    return M.db.onlyMuge and "显示原生聊天框" or "隐藏原生聊天框"
end

function V:toggle()
    self:set(not M.db.onlyMuge,true)
end

function V:set(only,keepInput)
    M.db.onlyMuge=only
    if only then
        if not keepInput then M.db.native=true end
        local d=M.db.overlay
        if not d.chip and not d.bar then d.bar,d.chip=true,true end
    else
        M.autoCompact=nil
        if M.Dock.live and M.Dock.live.external and (not keepInput or M.Dock:canSwitch(nil)) then M.Dock:release() end
    end
    self:apply()
    M.place()
    if M.read(InCombatLockdown) then M.print("聊天界面将在脱战后切换") end
end
