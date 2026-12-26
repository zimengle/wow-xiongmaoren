local addon, M = ...
M.addon = addon
M.ui, M.drafts, M.joined, M.counters = {}, {}, {}, {}
M.mode, M.offset, M.listOffset, M.panelOffset = "chat", 0, 0, 0
M.maxThreads, M.maxTotal = 96, 3000
M.defaults = {width=678, height=398, scale=1, alpha=0.95, fontSize=13, limit=150, hidden=true, alerts=true, native=true, onlyMuge=false}
M.minFont,M.maxFont=11,20

function M.restricted(value)
    return (issecretvalue and issecretvalue(value)) or (canaccessvalue and not canaccessvalue(value))
end

function M.clean(value)
    if M.restricted(value) then return nil end
    return value
end

function M.read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return M.clean(a), M.clean(b), M.clean(c), M.clean(d) end
    return nil
end

function M.clamp(n, low, high)
    return math.max(low, math.min(high, n))
end

function M.matches(text, term)
    return term == "" or string.find(string.lower(text or ""), string.lower(term), 1, true) ~= nil
end

-- Some Forever events append an empty or internal realm suffix to the
-- two-part character name. Keep ordinary names and Battle.net routes intact.
function M.fullCharacter(name)
    if not M.forever or type(name)~="string" then return name end
    local full,realm=name:match("^([^%s%-]+ [^%s%-]+)%-(.*)$")
    if full and (realm=="" or realm:lower():gsub("%s",""):match("^camwow%w+realm%d+%a+$")) then return full end
    return name
end

-- Addon service endpoints can be reported as short names, full names or
-- with a dangling realm separator. They aren't player destinations.
function M.invalidRoute(name)
    if type(name)~="string" or not name:find("^[Ss]%d") then return false end
    local faction=(name:match("^([^-]+)%-") or name):lower():match("^s%d+(%a+)$")
    return faction=="alliance" or faction=="horde"
end

function M.key(name)
    name=M.fullCharacter(name)
    local base, realm = name:match("^(.-)%-(.+)$")
    if realm and realm:lower() == M.realm then name = base end
    return name:lower()
end

function M.current()
    return M.db.threads[M.active]
end

function M.useNative(t)
    t=t or M.current()
    return M.db.native and t and t.kind~="GROUP" and (not t.bn or M.BN.canDock(t)) or false
end

function M.print(text)
    if M.db and M.db.onlyMuge and UIErrorsFrame and UIErrorsFrame.AddMessage then
        if pcall(UIErrorsFrame.AddMessage,UIErrorsFrame,"MUGE  "..text,.48,.92,.76) then return end
    end
    print("|cff6bdda8MUGE|r  "..text)
end

-- Coalesce dirty regions during bursts. No permanent update loop.
function M.invalidate(content, panel)
    M.redraw = M.redraw or content
    M.repanel = M.repanel or panel
    if M.pending or not M.ui.root then return end
    M.pending = true
    C_Timer.After(0.07, function()
        M.pending = false
        M.render()
    end)
end

function M.collapse()
    M.autoCompact=nil
    M.db.hidden=true
    M.compact=nil
    M.ui.root:Hide()
    M.place()
end

function M.expand(keepNotifications)
    M.autoCompact=nil
    if keepNotifications~=true then M.Overlay:clear() end
    M.compact=nil
    M.db.hidden=false
    M.ui.root:Show()
    -- Opening settings or the hub may restore an unrelated previous thread.
    -- Only an explicit selection acknowledges that conversation.
    M.place()
end

function M.toggle()
    if M.db.hidden or M.compact then M.expand() else M.collapse() end
end

function M.openCompact(t,waitForJoin,passive)
    if not t or M.db.threads[t.id]~=t then return end
    if not M.Dock:canSwitch(t) then
        M.print("请先处理正在编辑的草稿，再切换频道。")
        if not M.db.hidden then M.ui.status:SetText("请先处理当前草稿") end
        return
    end
    if M.Overlay.selected then M.Overlay:closeReply() end
    M.autoCompact=nil
    M.compact,M.db.hidden=true,false
    M.ui.root:Show()
    M.select(t.id,nil,passive)
    M.place()
    if not waitForJoin then M.focusInput() end
    return true
end

function M.select(id, mode, passive, lootOnly)
    local t = M.db.threads[id]
    if not t then return end
    local u = M.ui
    if (M.active~=id or M.Live.view) and not M.Dock:canSwitch(t) then
        if M.Live.view then M.Live.view.hint:SetText("请先处理当前草稿") end
        u.status:SetText("请先处理当前草稿")
        return false
    end
    M.Copy:close()
    if M.NoticeHistory.kind then M.NoticeHistory:close() end
    M.cancelHold()
    if M.active~=id then M.Dock:release(true) end
    if not passive then
        M.autoCompact=nil
        M.Overlay:clear(id)
    end
    if M.active ~= id then
        M.drafts[M.active] = u.input:GetText() ~= "" and u.input:GetText() or nil
        M.active, M.db.active = id, id
        u.input:SetText(M.drafts[id] or "")
    end
    if t.bn then M.BN.restore(t) end
    if mode~="whispers" or M.mode~="whispers" or not t.bn then M.bnOnly=false end
    M.lootOnly = id=="SYSTEM" and lootOnly or nil
    M.mode, M.offset, M.panelOffset = mode or "chat", 0, 0
    M.scrollPixels=0
    M.closePopup()
    u.find:SetText("")
    u.find:Hide()
    u.find:ClearFocus()
    u.search:ClearFocus()
    u.status:SetText("")
    if not passive then
        M.readThread(t,M.lootOnly)
        if t.kind=="GROUP" then M.Groups.refresh(t) end
    end
    M.redraw, M.repanel = true, true
    M.render()
    return true
end

BINDING_HEADER_MUGECHAT = "MUGE Chat"
BINDING_NAME_MUGECHAT_TOGGLE = "打开或收起完整聊天中心"
BINDING_NAME_MUGECHAT_FOCUS = "输入当前会话"
BINDING_NAME_MUGECHAT_VOICE = "打开游戏语音面板"
BINDING_NAME_MUGECHAT_DICTATE = "当前会话转写（游戏原生语音）"
function MUGEChat_Key(action, state)
    if not M.ui.root then return end
    if action == "toggle" then M.toggle()
    elseif action == "focus" then
        if M.db.hidden then M.toggle() end
        M.focusInput()
    elseif action == "dictate" then M.dictateKey(state)
    elseif action == "voice" then M.voiceKey(state) end
end
