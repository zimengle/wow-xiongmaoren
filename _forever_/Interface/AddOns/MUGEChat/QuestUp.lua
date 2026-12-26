local _,M=...
local Q={}
M.QuestUp=Q

-- The Forever tracker exposes the grow direction as an option. It already
-- owns folding, scrolling, secure item buttons and the user's saved position.
-- Only change where its original header and scroll viewport sit in that box.
local function parts(host)
    local title,list
    for _,f in ipairs({host:GetChildren()}) do
        if not M.read(f.IsForbidden,f) then
            local kind=M.read(f.GetObjectType,f)
            if kind=="Button" and f.count and f.toggle and f.text then title=f end
            if kind=="ScrollFrame" and f:GetScrollChild() then list=f end
        end
    end
    if not title or not list then return end
    local left,top,right,bottom
    for i=1,list:GetNumPoints() do
        local p,_,_,x,y=list:GetPoint(i)
        if p=="TOPLEFT" then left,top=x,-y end
        if p=="BOTTOMRIGHT" then right,bottom=x,y end
    end
    if not left or not right or not bottom or not top or top+bottom<title:GetHeight() then return end
    return {host=host,title=title,list=list,left=left,right=right,bottom=bottom,
        overlap=title:GetHeight()-top}
end

local function layout(v,up)
    local host,title,list=v.host,v.title,v.list
    local h=title:GetHeight()
    local below=host.topLineBelow==true
    if v.up==up and v.height==h and v.below==below then return false end
    if not up and v.up==nil then return false end
    title:ClearAllPoints()
    local edge=up and "BOTTOM" or "TOP"
    title:SetPoint(edge.."LEFT",host,edge.."LEFT",0,0)
    title:SetPoint(edge.."RIGHT",host,edge.."RIGHT",0,0)
    -- Keep the exact viewport height used by EUI's scroll range. With the
    -- header at the bottom reserve its full height, including the fold sign.
    list:ClearAllPoints()
    local top=up and v.bottom-v.overlap or h-v.overlap
    list:SetPoint("TOPLEFT",host,"TOPLEFT",v.left,-top)
    list:SetPoint("BOTTOMRIGHT",host,"BOTTOMRIGHT",v.right,up and h or v.bottom)
    if host.topLine and (below or v.below) then
        local point=up and below and "BOTTOM" or "TOP"
        local y=below and (up and h-1 or 1-h) or 0
        host.topLine:ClearAllPoints()
        for _,side in ipairs({"LEFT","RIGHT"}) do
            host.topLine:SetPoint(point..side,host,point..side,0,y)
        end
    end
    v.up,v.height,v.below=up,h,below
    return true
end

local function schedule()
    if Q.queued then return end
    Q.queued=true
    C_Timer.After(0,function() Q.queued=nil Q:apply() end)
end

function Q:apply()
    local root=_G.EllesmereUI
    local ns=root and root._ModuleNS and root._ModuleNS.EllesmereUIQuestTracker
    local api=ns and ns.EQT
    local host=_G.EUI_CustomQuestTracker
    if not host or not api or not api.Cfg or not api.SetCustomGrowUp or not api.RefreshCustom
        or M.read(host.IsForbidden,host) then return end
    if M.read(InCombatLockdown) or root._unlockActive then return end
    if not self.view or self.view.host~=host then
        self.view=parts(host)
        if not self.view then return end
    end
    if self.api~=api then
        self.api=api
        if hooksecurefunc then
            for _,key in ipairs({"SetCustomGrowUp","ApplyBackground","RestyleAll","SyncPosition"}) do
                if type(api[key])=="function" then pcall(hooksecurefunc,api,key,schedule) end
            end
        end
    end
    -- Use the options page's own conversion once, so the same rectangle is
    -- filled from its opposite edge. Later preferences in EUI take precedence.
    local requested=self.requested
    if requested==nil and not M.db.questDirectionSet then requested=true end
    if requested~=nil then
        if (api.Cfg("customGrowUp")==true)~=requested then api.SetCustomGrowUp(requested) end
        M.db.questDirectionSet=true
        self.requested=nil
    end
    if layout(self.view,api.Cfg("customGrowUp")==true) then api.RefreshCustom() end
end

function Q:queue(direction)
    if direction=="down" or direction=="up" then self.requested=direction=="up" end
    local root=_G.EllesmereUI
    if root and not self.listening and root.RegisterUnlockModeListener then
        self.listening=pcall(root.RegisterUnlockModeListener,root,"MUGEChatQuestUp",function(active)
            if not active then schedule() end
        end)
    end
    schedule()
end
