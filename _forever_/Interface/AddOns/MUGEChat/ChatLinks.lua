local _,M=...
local L={}
M.Links=L

-- Only dispatch game content links. Never interpret plain [names], URLs,
-- add-on commands, or the display name as the target of a click.
local content={
    item=true,quest=true,spell=true,enchant=true,trade=true,achievement=true,
    currency=true,talent=true,glyph=true,keystone=true,instancelock=true,
    battlepet=true,mount=true,journal=true,transmogappearance=true,
    transmogillusion=true,transmogset=true,recipe=true,profession=true,
}
local function valid(f,link)
    if not f:IsVisible() or type(link)~="string" or link:find("[|%c]") then return end
    local kind=link:match("^(%a+):.+")
    if not content[kind] or not f.mugeText or not f.mugeText:find("|H"..link.."|h",1,true) then return end
    return kind
end

local function dressable(link)
    local test=C_Item and C_Item.IsDressableItemByID or IsDressableItem
        or C_Item and C_Item.IsEquippableItem or IsEquippableItem
    return M.read(test,link)
end

local function clearTip(f)
    if L.tip~=f then return end
    L.tip=nil
    if GameTooltip and M.read(GameTooltip.IsOwned,GameTooltip,f) then GameTooltip:Hide() end
end

local function preview(f,link,kind)
    if not GameTooltip or not GameTooltip.SetHyperlink then return end
    GameTooltip:SetOwner(f,"ANCHOR_CURSOR")
    L.tip=f
    local ok,result=pcall(GameTooltip.SetHyperlink,GameTooltip,link)
    if not ok or M.clean(result)==false then clearTip(f) return end
    if GameTooltip.AddLine then
        local hint="左键查看详情"
        if kind=="item" and dressable(link) then
            local key=M.read(GetModifiedClick,"DRESSUP") or "CTRL"
            hint=hint.."    "..key.."+左键试穿"
        end
        if f.mugeBubble then hint=hint.."    Alt+左键复制" end
        GameTooltip:AddLine(hint,.43,.92,.68)
    end
    GameTooltip:Show()
end

-- The bubble's FontString lives above the selection EditBox. It listens for
-- movement, but only a real hyperlink takes clicks away from text selection.
local function capture(f,on)
    if (f.mugeBubble or (f.mugePass and f.SetMouseMotionEnabled)) and f.SetMouseClickEnabled then f:SetMouseClickEnabled(on) end
end

local function leave(f)
    f.mugeHover=nil
    clearTip(f)
    capture(f,false)
end

local function enter(f,link)
    link=M.clean(link)
    local kind=valid(f,link)
    if not kind then leave(f) return end
    f.mugeHover=link
    capture(f,true)
    preview(f,link,kind)
end

local function click(f,link,text,button)
    link,text,button=M.clean(link),M.clean(text),M.clean(button)
    local kind=valid(f,link)
    if not kind or (f.mugeHover and f.mugeHover~=link) then return end
    if button=="RightButton" and f.mugeBubble then f.mugeBubble.toggleStar() return end
    if button~="LeftButton" then return end
    clearTip(f)
    if f.mugeBubble and M.read(IsAltKeyDown) then
        M.Copy:selectAll(f.mugeBubble.copyBox)
        return
    end
    local dress=M.read(IsModifiedClick,"DRESSUP")
    if dress==nil then dress=M.read(IsControlKeyDown) end
    if kind=="item" and dress and DressUpItemLink and dressable(link)~=false then
        -- Keep the full instance string (suffixes, enchantments, bonuses).
        local ok,result=pcall(DressUpItemLink,link)
        if ok and M.clean(result)~=false then return end
    end
    if SetItemRef and type(text)=="string" then
        local ok=pcall(SetItemRef,link,text,button,DEFAULT_CHAT_FRAME or ChatFrame1)
        if ok then return end
    end
    if ItemRefTooltip and ItemRefTooltip.SetHyperlink then
        local ok=pcall(function()
            ItemRefTooltip:SetOwner(UIParent,"ANCHOR_PRESERVE")
            ItemRefTooltip:SetHyperlink(link)
            ItemRefTooltip:Show()
        end)
        if ok then return end
    end
    preview(f,link,kind)
end

function L:attach(f,bubble)
    if not f.SetHyperlinksEnabled then return end
    f.mugeBubble=bubble
    f:SetHyperlinksEnabled(true)
    f:SetScript("OnHyperlinkEnter",enter)
    f:SetScript("OnHyperlinkLeave",leave)
    f:SetScript("OnHyperlinkClick",click)
    f:SetScript("OnHide",leave)
    if bubble then
        f:SetFrameLevel(bubble.copyBox:GetFrameLevel()+1)
        f:EnableMouse(true)
        capture(f,false)
    end
end

function L:write(f,label,value)
    if f.mugeText~=value then
        if f.mugeHover then leave(f) end
        f.mugeText=value
        if f.mugeBubble and f.SetMouseMotionEnabled then
            f:SetMouseMotionEnabled(value:find("|H",1,true)~=nil)
        end
    end
    label:SetText(value)
end
