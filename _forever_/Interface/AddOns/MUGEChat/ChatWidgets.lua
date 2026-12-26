local _, M = ...
local W = {}
M.W = W
-- Keep normal HUD frames below the chat. Independent dialogs opened from
-- the chat must also clear its history, editor and settings children.
W.chatLevel=48
function W.frontPanel(f)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(W.chatLevel+48)
end
W.gold,W.mint,W.muted,W.white={1,.78,.43},{.24,.87,.54},{.62,.65,.67},{.94,.95,.95}
W.systemYellow={1,.89,.24}
W.base,W.dark,W.list={.102,.108,.115},{.074,.08,.087},{.136,.144,.154}
W.line,W.green,W.red={.208,.22,.231},{.035,.69,.35},{.98,.286,.308}
W.incoming,W.outgoing,W.ink={.188,.20,.213},{.413,.805,.497},{.044,.128,.071}
W.subtle,W.active,W.hover={.51,.55,.58},{.14,.235,.192},{.24,.25,.26}
local atlas="Interface\\AddOns\\"..M.addon.."\\Icons.tga"
local icons = {chat=0,contacts=1,raid=2,party=3,guild=4,whispers=5,stars=6,settings=7,
    find=8,pin=9,bell=10,volume=11,mic=12,emoji=13,quick=14,close=15,more=16,
    grip=17,plus=18,down=19,lines=20,send=21,bookmark=22,mute=23,
    tailLeft=25,tailRight=26,brand=27,world=28,city=28,trade=29,reply=30,say=31,clubs=31}

function W.at(f,x,y,w,h)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT",f:GetParent(),"TOPLEFT",x,-y)
    if w then f:SetWidth(w) end
    if h then f:SetHeight(h) end
    return f
end

function W.tint(obj,c)
    obj:SetTextColor(c[1],c[2],c[3])
end

function W.measure(text)
    return math.ceil((text.GetUnboundedStringWidth and text:GetUnboundedStringWidth() or text:GetStringWidth()) or 0)+2
end

function W.color(f,c,a)
    if f.slices then
        for i,tex in ipairs(f.slices) do
            if i<=4 then tex:SetVertexColor(c[1],c[2],c[3],a or 1)
            else tex:SetColorTexture(c[1],c[2],c[3],a or 1) end
        end
        return
    end
    if not f.bg then
        f.bg=f:CreateTexture(nil,"BACKGROUND")
        f.bg:SetAllPoints()
    end
    f.bg:SetColorTexture(c[1],c[2],c[3],a or 1)
end

-- Four mirrored corners and three stretches. No per-message masks or resize
-- callbacks for bubbles. All pieces are created once with the pooled widget.
function W.round(f,r,c,a)
    if not f.slices then
        if f.bg then f.bg:Hide() end
        local t={}
        f.slices=t
        local function piece()
            local tex=f:CreateTexture(nil,"BACKGROUND")
            t[#t+1]=tex
            return tex
        end
        local l,h,t0,b=1.5/256,30.5/256,97.5/128,126.5/128
        for i,p in ipairs({"TOPLEFT","TOPRIGHT","BOTTOMLEFT","BOTTOMRIGHT"}) do
            local tex=piece()
            tex:SetTexture(atlas)
            tex:SetSize(r,r)
            tex:SetPoint(p,f,p,0,0)
            tex:SetTexCoord(i%2==1 and l or h,i%2==1 and h or l,i<=2 and t0 or b,i<=2 and b or t0)
        end
        local center=piece()
        center:SetPoint("TOPLEFT",f,"TOPLEFT",r,0)
        center:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-r,0)
        for _,p in ipairs({"LEFT","RIGHT"}) do
            local edge=piece()
            edge:SetWidth(r)
            edge:SetPoint("TOP"..p,f,"TOP"..p,0,-r)
            edge:SetPoint("BOTTOM"..p,f,"BOTTOM"..p,0,r)
        end
    end
    W.color(f,c,a)
    return f
end

function W.frame(parent,c,kind)
    local f=CreateFrame(kind or "Frame",nil,parent)
    if c then W.color(f,c) end
    return f
end

-- Apply fonts to our own widgets only. Rebinding a row on every new message
-- must not recreate the font or change the game's shared font objects.
function W.font(t,size,flags)
    flags=flags or ""
    if t.mugeSize==size and t.mugeFlags==flags then return end
    local font=GameFontNormal:GetFont()
    if t:SetFont(font or STANDARD_TEXT_FONT,size,flags)~=false then
        t.mugeSize,t.mugeFlags=size,flags
    end
end

function W.text(parent,size,c,align)
    local t=parent:CreateFontString(nil,"OVERLAY","GameFontNormal")
    W.font(t,size)
    t:SetJustifyH(align or "LEFT")
    t:SetJustifyV("MIDDLE")
    t:SetWordWrap(false)
    t:SetShadowOffset(0,0)
    W.tint(t,c or W.white)
    return t
end

function W.icon(parent,name,size)
    local tex=parent:CreateTexture(nil,"ARTWORK")
    tex:SetTexture(name=="camera" and ("Interface\\AddOns\\"..M.addon.."\\Camera.tga") or atlas)
    tex:SetSize(size,size)
    tex:SetPoint("CENTER")
    W.glyph(tex,name)
    return tex
end

function W.glyph(tex,name,c)
    if name=="markers" then
        tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
        tex:SetTexCoord(0,1,0,1)
        tex:SetVertexColor(1,1,1)
        return
    end
    if name=="camera" then tex:SetTexCoord(0,1,0,1) tex:SetVertexColor(unpack(c or W.muted)) return end
    local arrow=name=="back" or name=="forward"
    local i=arrow and icons.down or icons[name] or 0
    local x,y=i%8/8,math.floor(i/8)/4
    local r,b=x+1/8,y+1/4
    if name=="back" then tex:SetTexCoord(x,b, r,b, x,y, r,y)
    elseif name=="forward" then tex:SetTexCoord(r,y, x,y, r,b, x,b)
    else tex:SetTexCoord(x,r,y,b) end
    tex:SetVertexColor(unpack(c or W.muted))
end

function W.button(parent,caption,click,icon)
    local b=W.frame(parent,nil,"Button")
    b.caption=caption
    if icon then b.icon=W.icon(b,icon,18)
    elseif caption then
        b.text=W.text(b,12,W.white,"CENTER")
        b.text:SetAllPoints()
        b.text:SetText(caption)
    end
    b:SetScript("OnClick",click)
    local hi=b:CreateTexture(nil,"HIGHLIGHT")
    b.hi=hi
    hi:SetAllPoints()
    hi:SetColorTexture(1,1,1,0.055)
    b:SetScript("OnEnter",function(self)
        if self.tip or (self.icon and self.caption) then
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText(self.tip or self.caption,1,0.89,0.68,1,true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    return b
end

function W.field(parent,prompt,change)
    local e=W.round(W.frame(parent,nil,"EditBox"),5,W.dark)
    e:SetFontObject(ChatFontNormal or GameFontNormal)
    e:SetTextInsets(8,7,0,0)
    e:SetAutoFocus(false)
    e:SetMaxLetters(100)
    e.hint=W.text(e,12,W.muted)
    e.hint:SetPoint("LEFT",8,0)
    e.hint:SetText(prompt)
    e:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    e:SetScript("OnTextChanged",function(self,user)
        self.hint:SetShown(self:GetText()=="")
        if change then change(self:GetText(),user) end
    end)
    return e
end

-- The chat hub may be folded when a toast is clicked. These small panels
-- live independently of the hub and never borrow its draft editor.
function W.cursorPanel(name,width)
    local p=W.round(CreateFrame("Frame",name,UIParent),8,W.list,.99)
    W.frontPanel(p)
    p:SetWidth(width)
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    p:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames,name) end
    p.title=W.at(W.text(p,12,W.mint),12,6,width-46,21)
    p.close=W.at(W.button(p,"关闭",function() p:Hide() end,"close"),width-30,4,25,25)
    p:SetScript("OnEvent",function(self)
        if M.read(self.IsMouseOver,self)==false then self:Hide() end
    end)
    p:SetScript("OnShow",function(self)
        local x,y=M.read(GetCursorPosition)
        self:ClearAllPoints()
        if x and y then
            local scale=UIParent:GetEffectiveScale()
            self:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",x/scale-8,y/scale+10)
        else self:SetPoint("CENTER",UIParent,"CENTER") end
        local ok,res=pcall(self.RegisterEvent,self,"GLOBAL_MOUSE_DOWN")
        self.listening=ok and res~=false
    end)
    p:SetScript("OnHide",function(self)
        if self.listening then self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
        if self.release then self:release() end
    end)
    return p
end

function W.badge(parent)
    local b=W.round(W.frame(parent),6,W.red)
    b.n=W.text(b,10,{1,1,1},"CENTER")
    b.n:SetAllPoints()
    b:Hide()
    return b
end

function W.count(b,n)
    b:SetShown(n>0)
    if n>0 then
        b:SetWidth(n>99 and 23 or n>=10 and 18 or 14)
        b.n:SetText(n>99 and "99+" or tostring(n))
    end
end

function W.avatar(parent)
    local a=W.round(W.frame(parent),5,W.line)
    a.face=W.icon(a,"chat",19)
    a.photo=a:CreateTexture(nil,"ARTWORK")
    a.photo:SetAllPoints()
    if a.CreateMaskTexture and a.photo.AddMaskTexture then
        local mask=a:CreateMaskTexture()
        mask:SetTexture("Interface\\AddOns\\"..M.addon.."\\AvatarMask.tga","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints()
        a.photo:AddMaskTexture(mask)
    end
    a.initial=W.text(a,15,W.white,"CENTER")
    a.initial:SetAllPoints()
    return a
end

local hues={{.24,.64,.78},{.76,.52,.30},{.29,.70,.52},{.62,.50,.83},{.82,.42,.49},{.35,.55,.84}}
local function identity(name)
    local h=0
    for i=1,#name do h=(h*31+name:byte(i))%997 end
    return hues[h%#hues+1]
end
function W.showAvatar(a,name,icon,color,class)
    local self=not icon and name==M.player
    local tc=not icon and class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    local photo=false
    if self and SetPortraitTexture then
        if a.who~="player" then
            a.photo:SetTexCoord(.12,.88,.12,.88)
            if pcall(SetPortraitTexture,a.photo,"player") then a.who="player" end
        end
        photo=a.who=="player"
    end
    if not photo and tc then
        if a.who~=class then
            a.photo:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
            a.photo:SetTexCoord(tc[1]+.012,tc[2]-.012,tc[3]+.012,tc[4]-.012)
            a.who=class
        end
        photo=true
    end
    a.photo:SetShown(photo)
    a.face:SetShown(icon~=nil)
    a.initial:SetShown(not icon and not photo)
    local c=icon and (color or W.mint) or identity(name)
    W.color(a,icon and {c[1]*.23+.04,c[2]*.23+.04,c[3]*.23+.04} or
        {c[1]*.72,c[2]*.72,c[3]*.72})
    if icon then W.glyph(a.face,icon,c)
    elseif not photo then
        a.initial:SetText(name:match("^.[\128-\191]*") or "?")
        W.tint(a.initial,W.white)
    end
end

function W.channelArt(t)
    if t.bn then return "whispers",{.38,.85,1} end
    if t.kind=="WHISPER" then return nil,W.classColor(t.class) end
    local key=t.kind=="CHANNEL" and M.channelCategory(t.name) or t.kind
    if key=="世界" then return "world",{.36,.79,.97} end
    if key=="交易" then return "trade",W.gold end
    if key=="寻求组队" then return "party",{.47,.74,1} end
    if key=="SAY" then return "brand",W.mint end
    if key=="SYSTEM" or key=="YELL" then return t.icon,W.gold end
    return t.icon or "chat",key=="GUILD" and W.mint or {.53,.76,.96}
end

function W.classColor(class)
    local c=class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and {c.r,c.g,c.b} or W.white
end

function W.wheel(f,fn)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel",function(_,delta) fn(delta) end)
end
