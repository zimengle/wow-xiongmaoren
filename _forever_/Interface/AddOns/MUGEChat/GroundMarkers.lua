local _,M=...
local W=M.W
local G={buttons={}}
M.Ground=G
_G["BINDING_NAME_CLICK MUGEChatGroundToggle:LeftButton"]="地面光柱轮盘"

-- Clockwise from the top. Texture indexes are raid *target* indexes.
-- The secure action expects a different index for a *ground* marker.
local markers={
    {5,"星星",0,62},{6,"圆圈",44,44},{3,"菱形",62,0},{2,"三角",44,-44},
    {7,"月亮",0,-62},{1,"方块",-44,-44},{4,"红叉",-62,0},{8,"骷髅",-44,44},
}

local function decorate(b,tip)
    local hi=b:CreateTexture(nil,"HIGHLIGHT")
    hi:SetAllPoints()
    hi:SetColorTexture(1,1,1,.09)
    b:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText(tip,1,.89,.68,1,true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
end

local function action(f,index,m)
    local b=CreateFrame("Button",nil,f,"SecureActionButtonTemplate")
    b:SetAttribute("useOnKeyDown",false)
    b:SetAttribute("type1","worldmarker")
    b:SetAttribute("action1",m and "set" or "clear")
    if m then
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        b:SetAttribute("marker",tostring(m[1]))
        b:SetAttribute("type2","worldmarker")
        b:SetAttribute("action2","clear")
        b:SetSize(36,36)
        b:SetPoint("CENTER",f,"CENTER",m[3],m[4])
        W.round(b,12,W.list)
        local icon=b:CreateTexture(nil,"ARTWORK")
        icon:SetSize(27,27)
        icon:SetPoint("CENTER")
        icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_"..index)
        decorate(b,m[2].."光柱\n左键选择地面位置，右键清除这根光柱")
    else
        -- No marker argument means clear all. Never use a target marker command.
        b:RegisterForClicks("LeftButtonUp")
        b:SetSize(46,46)
        b:SetPoint("CENTER")
        W.round(b,22,{.32,.13,.15})
        local label=W.text(b,12,{1,.5,.5},"CENTER")
        label:SetAllPoints()
        label:SetText("清空")
        decorate(b,"左键清除全部地面光柱")
    end
    -- Leave the native action intact. The wheel stays up between placements.
    return b
end

local function build()
    local f=CreateFrame("Frame","MUGEChatGroundWheel",UIParent,"SecureHandlerBaseTemplate")
    f:Hide()
    W.frontPanel(f)
    f:SetClampedToScreen(true)
    f:SetSize(194,224)
    f:SetPoint("CENTER")
    f:EnableMouse(true)
    W.round(f,12,W.dark,.97)
    W.at(W.text(f,12,W.white,"CENTER"),27,5,140,20):SetText("地面光柱")
    local close=CreateFrame("Button",nil,f,"SecureHandlerClickTemplate")
    W.at(close,165,4,23,23)
    W.icon(close,"close",16)
    close:SetAttribute("_onclick",[[self:GetParent():Hide()]])
    decorate(close,"收起轮盘，保留已放置的光柱")
    for i,m in ipairs(markers) do G.buttons[i]=action(f,i,m) end
    G.clear=action(f)
    local hint=W.at(W.text(f,10,W.muted,"CENTER"),4,197,186,21)
    local function refresh()
        for i,m in ipairs(markers) do
            local active=M.read(IsRaidMarkerActive,m[1])
            W.color(G.buttons[i],active and W.active or W.list)
        end
        local limited=M.read(IsInRaid)==true and M.read(UnitIsGroupLeader,"player")==false
            and M.read(UnitIsGroupAssistant,"player")==false
        hint:SetText(M.read(IsRaidMarkerSystemEnabled)==false and "当前不可放置，请检查队伍状态"
            or limited and "团队中需团长或助理权限" or "左键连续放置  ·  右键单独清除")
    end
    f:SetScript("OnShow",refresh)
    -- Read actual game state after a ground click, never infer it from
    -- selecting an icon (the player may cancel targeting or lack permission).
    f:SetScript("OnEvent",function(self)
        if self:IsVisible() then refresh() end
    end)
    for _,event in ipairs({"RAID_TARGET_UPDATE","GROUP_ROSTER_UPDATE","PLAYER_REGEN_ENABLED","PLAYER_ENTERING_WORLD"}) do
        if M.read(C_EventUtils and C_EventUtils.IsEventValid,event)~=false then
            pcall(f.RegisterEvent,f,event)
        end
    end
    -- Keep the protected hierarchy separate from the draggable, fading bar.
    local toggle=CreateFrame("Button","MUGEChatGroundToggle",UIParent,"SecureHandlerClickTemplate")
    toggle:SetSize(1,1)
    toggle:SetPoint("CENTER")
    toggle:EnableMouse(false)
    if SecureHandlerSetFrameRef then SecureHandlerSetFrameRef(toggle,"wheel",f)
    else toggle:SetFrameRef("wheel",f) end
    toggle:SetAttribute("_onclick",[[
        local w=self:GetFrameRef("wheel")
        if w:IsShown() then w:Hide() else w:Show() end
    ]])
    G.wheel,G.key,G.close=f,toggle,close
end

function G:prepare()
    if self.wheel or self.failed or M.read(InCombatLockdown) then return end
    if type(PlaceRaidMarker)~="function" or type(ClearRaidMarker)~="function" then return end
    local ok,err=pcall(build)
    if not ok then self.failed=tostring(err) end
end

function G:toggle(anchor)
    if M.read(InCombatLockdown) then
        M.print(self.key and "战斗中请使用按键设置中的「地面光柱轮盘」" or "脱战后可打开地面光柱")
        return
    end
    self:prepare()
    local f=self.wheel
    if not f then
        M.print(self.failed and "光柱轮盘初始化失败，请重载界面" or "当前客户端未提供地面光柱操作")
        return
    end
    if f:IsShown() then f:Hide() return end
    f:ClearAllPoints()
    local x,y=M.read(anchor and anchor.GetCenter,anchor)
    if x and y then
        local scale=anchor:GetEffectiveScale()/UIParent:GetEffectiveScale()
        local half=anchor:GetHeight()*scale/2+7
        x,y=x*scale,y*scale
        if y+half+f:GetHeight()<=UIParent:GetHeight() then
            f:SetPoint("BOTTOM",UIParent,"BOTTOMLEFT",x,y+half)
        else
            f:SetPoint("TOP",UIParent,"BOTTOMLEFT",x,y-half)
        end
    else f:SetPoint("CENTER") end
    f:Show()
end
