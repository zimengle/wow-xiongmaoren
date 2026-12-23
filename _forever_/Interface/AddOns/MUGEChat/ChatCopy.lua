local _,M=...
local u,W=M.ui,M.W
local C={}
M.Copy=C

-- Only the selection surface is plain text. Leave links and formatting intact
-- on the original FontString and never write to the saved message.
local function plain(text)
    if not text:find("|",1,true) then return text end
    return (text:gsub("||","\1"):gsub("|H.-|h(.-)|h","%1")
        :gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|cn[%w_]+:",""):gsub("|r","")
        :gsub("|T.-|t",""):gsub("|A.-|a",""):gsub("\1","|"))
end

C.plain=plain

local function release(e)
    if C.edit~=e then return end
    C.edit=nil
    C.messages,C.thread,C.term,C.mode=nil,nil,nil,nil
    C.button:Hide()
    e:SetAlpha(0)
    e.label:Show()
    e.links:Show()
    e:HighlightText(0,0)
    if C.deferred then C.deferred=nil M.invalidate(true) end
end

function C:close()
    local e=self.edit
    if not e then return end
    release(e)
    e:ClearFocus()
end

-- A new message may otherwise rebind the selected pooled row in mid-drag.
function C:holding()
    if not self.edit then return false end
    if self.thread~=M.current() or self.mode~=M.mode or self.term~=u.find:GetText()
        or self.messages~=M.current().messages then
        self:close()
        return false
    end
    self.deferred=true
    return true
end

local function showButton(e)
    if C.edit~=e or not e:HasFocus() then return end
    local b=C.button
    local x,y=M.read(GetCursorPosition)
    local scale=u.chat:GetEffectiveScale()
    local left,top=u.chat:GetLeft(),u.chat:GetBottom()+u.chat:GetHeight()
    x=x and x/scale-left or 60
    y=y and top-y/scale or 90
    W.at(b,M.clamp(x-46,5,u.chat:GetWidth()-99),
        M.clamp(y<80 and y+16 or y-40,4,u.chat:GetHeight()-31),94,26)
    b:Show()
end

function C:selectAll(e)
    if not e:IsVisible() or e.source=="" then return end
    e:SetFocus()
    e:HighlightText()
    showButton(e)
end

-- EditBox has native Ctrl+C but no selection getter. Only on an explicit
-- local copy click, replace the selection in our disposable view with a
-- sentinel, then restore it. GetCursorPosition and HighlightText use bytes.
-- This never operates on a Blizzard edit box or reads the system clipboard.
local function selected(e)
    local before=e.source
    e.probing=true
    e:Insert("~")
    local after=e:GetText()
    local stop=e:GetCursorPosition()
    e:SetText(before)
    e.probing=nil
    local n=#before-#after+1
    if n<1 or stop<1 or stop+n-1>#before or after:sub(stop,stop)~="~"
        or before:sub(1,stop-1)~=after:sub(1,stop-1)
        or before:sub(stop+n)~=after:sub(stop+1) then return end
    e:HighlightText(stop-1,stop+n-1)
    return before:sub(stop,stop+n-1)
end

local function store(value)
    C.clip=value
    C.paste:Show()
    u.status:SetText("已复制到 MUGEChat")
end

-- No clipboard API. Make the native edit selection available even when
-- the hub is folded, and also support MUGEChat's own paste button.
function C:offer(value,isName)
    if not value or value=="" then return end
    self:close()
    if not self.offerPanel then
        local p=W.cursorPanel("MUGEChatCopySelection",274)
        p:SetHeight(96)
        p.edit=W.at(W.field(p,""),9,32,256,32)
        p.hint=W.at(W.text(p,11,W.muted),12,67,250,21)
        p.hint:SetText("已存到插件，可在聊天框点「粘贴」")
        p.edit:SetMaxLetters(0)
        if p.edit.SetHighlightColor then p.edit:SetHighlightColor(.12,.55,1,.8) end
        p.edit:SetScript("OnEscapePressed",function() p:Hide() end)
        p.edit:SetScript("OnEnterPressed",function() p:Hide() end)
        p.edit:SetScript("OnMouseUp",function(e,key)
            if p.isName and key=="LeftButton" then e:HighlightText() end
        end)
        p.edit:SetScript("OnKeyUp",function(_,key)
            if key=="C" and M.read(IsControlKeyDown) then p:Hide() end
        end)
        p.release=function() p.edit:ClearFocus() p.edit:SetText("") end
        self.offerPanel=p
    end
    local p=self.offerPanel
    p:Hide()
    M.autoCompact=nil
    store(value)
    p.isName=isName
    p.title:SetText(isName and "按 Ctrl+C 复制角色名" or "按 Ctrl+C 复制消息")
    p.edit:SetText(value)
    p:Show()
    p.edit:SetFocus()
    p.edit:HighlightText()
end

function C:offerName(name)
    if not M.Groups.validPlayer(name) then return end
    -- The address suffix is private to the group transport. Preserve both
    -- parts of a Forever character name, including the space between them.
    local value=M.fullCharacter((name:gsub("@%d+$","")))
    if not M.Groups.validPlayer(value) or value:find("@",1,true) then return end
    self:offer(value,true)
    return true
end

local function copy()
    local e=C.edit
    if not e or not e:IsVisible() or not e:HasFocus() then return end
    local value=selected(e)
    if not value then C.button:Hide() return end
    store(value)
    C.button:Hide()
end

local function paste(_,key)
    if C.offerPanel then C.offerPanel:Hide() end
    if key=="RightButton" then
        C.clip=nil
        C.paste:Hide()
        u.status:SetText("")
        return
    end
    if not C.clip then return end
    if C.clip:find("^%s*/") or C.clip:find("[%c]") or #C.clip>255 then
        u.status:SetText("命令或长文本请用 Ctrl+C")
        return
    end
    C:close()
    M.insert(C.clip)
end

function C:build()
    self.button=W.round(W.button(u.chat,"复制   Ctrl+C",copy),6,W.active)
    self.button.tip="点击复制到 MUGEChat。按 Ctrl+C 复制到系统剪贴板。"
    W.tint(self.button.text,W.mint)
    self.button:SetFrameLevel(u.chat:GetFrameLevel()+16)
    self.button:Hide()
    self.paste=W.round(W.button(u.compose,"粘贴",paste),5,W.active)
    self.paste.tip="粘贴到当前草稿，右键清除临时复制内容"
    self.paste:RegisterForClicks("LeftButtonUp","RightButtonUp")
    W.tint(self.paste.text,W.mint)
    self.paste:Hide()
end

function C:surface(row)
    local e=W.frame(row.body,nil,"EditBox")
    e.label=row.text
    e.links=row.links
    e:SetAutoFocus(false)
    e:SetMultiLine(true)
    W.font(e,M.db.fontSize)
    e:SetJustifyH("LEFT")
    e:SetJustifyV("TOP")
    e:SetSpacing(1)
    e:SetTextInsets(0,0,0,0)
    e:SetMaxLetters(0)
    e:EnableMouse(true)
    if e.SetHighlightColor then e:SetHighlightColor(.12,.55,1,.68) end
    e:SetAlpha(0)
    e:SetScript("OnEditFocusGained",function(self)
        if C.edit and C.edit~=self then C:close() end
        C.edit=self
        C.thread,C.mode,C.term,C.messages=M.current(),M.mode,u.find:GetText(),M.current().messages
        M.autoCompact=nil
        self.label:Hide()
        self.links:Hide()
        self:SetAlpha(1)
    end)
    e:SetScript("OnEditFocusLost",release)
    e:SetScript("OnHide",release)
    e:SetScript("OnEscapePressed",function() C:close() end)
    e:SetScript("OnEnterPressed",function() C:close() end)
    e:SetScript("OnTextChanged",function(self,user)
        if user and not self.probing and self:GetText()~=self.source then
            self:SetText(self.source)
            C:close()
        end
    end)
    e:SetScript("OnMouseDown",function(self,key)
        C.button:Hide()
        if key=="LeftButton" then
            self.mx,self.my=M.read(GetCursorPosition)
            if not self:HasFocus() then self:SetFocus() end
        end
    end)
    e:SetScript("OnMouseUp",function(self,key)
        if key=="RightButton" then
            C:close()
            row.toggleStar()
        elseif key=="LeftButton" and self.source~="" then
            local x,y=M.read(GetCursorPosition)
            local click=not x or not self.mx or (math.abs(x-self.mx)<3 and math.abs(y-self.my)<3)
            C_Timer.After(0,function()
                if C.edit~=self then return end
                if click then self:HighlightText() end
                showButton(self)
            end)
        end
    end)
    e:SetScript("OnKeyUp",function(self,key)
        if key=="A" and M.read(IsControlKeyDown) then showButton(self)
        elseif key=="C" and M.read(IsControlKeyDown) then C:close() end
    end)
    return e
end

function C:bind(row,m,w,h,color,x,y)
    local e=row.copyBox
    if e.raw~=m.message then
        e.raw=m.message
        e.source=plain(m.message)
        e:SetText(e.source)
    end
    W.at(e,x,y,w,h)
    W.tint(e,color)
end
