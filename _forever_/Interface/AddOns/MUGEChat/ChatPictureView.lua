local _,M=...
local W,P=M.W,M.Pictures
-- Draw only a validated palette, never a file or remote texture.
local function clear(f)
    f.render=nil
    for i=1,f.used do f.tiles[i]:Hide() end
    f.used=0
end

local function paint(f,pic)
    clear(f)
    if not pic then return end
    f.render=pic
    local w,h=pic.w,pic.h
    local size=math.min(264/w,146/h,8)
    local x0,y0=(268-w*size)/2,(150-h*size)/2
    local nextPixel=1
    local function batch()
        if f.render~=pic or not f:IsVisible() then return end
        for _=1,96 do
            if nextPixel>#pic.data then f.render=nil return end
            local x,y=(nextPixel-1)%w,math.floor((nextPixel-1)/w)
            local c=pic.data:sub(nextPixel,nextPixel)
            local n=1
            while x+n<w and pic.data:sub(nextPixel+n,nextPixel+n)==c do n=n+1 end
            f.used=f.used+1
            local tile=f.tiles[f.used] or f.canvas:CreateTexture(nil,"ARTWORK")
            f.tiles[f.used]=tile
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT",f.canvas,"TOPLEFT",x0+x*size,-y0-y*size)
            tile:SetSize(n*size,size)
            if tile.SetSnapToPixelGrid then tile:SetSnapToPixelGrid(false) end
            if tile.SetTexelSnappingBias then tile:SetTexelSnappingBias(0) end
            tile:SetColorTexture(unpack(pic.colors[c]))
            tile:Show()
            nextPixel=nextPixel+n
        end
        if nextPixel>#pic.data then f.render=nil return end
        C_Timer.After(.016,batch)
    end
    batch()
end

P.clearPreview,P.paintPreview=clear,paint
if M.Desktop then return end

-- Game-only viewer. A picture can be forwarded only after explicit acceptance
-- and checksum verification. The optional external original is never forwarded.
local panel
local function cached(j)
    if not j or not j.done or not j.token then return false end
    local t=M.db.threads[j.msg.conversationId]
    if not t then return false end
    for _,m in ipairs(t.messages) do if m==j.msg then return true end end
    return false
end
local function private(t)
    return t and t.kind=="WHISPER" and not t.bn and t.id=="dm:"..M.key(t.name)
        and not M.remoteRealm(t.name) and M.db.threads[t.id]==t
end
function P.canForward(t)
    if P.ready and private(t) then
        for _,j in ipairs(P.cache) do if cached(j) then return true end end
    end
    return false
end

local function show(f,j)
    f.job=j
    local preview=j and j.token and P.decode(j.token)
    paint(f,preview)
    f.canvas:SetShown(preview~=nil)
    f.empty:SetShown(not preview)
    f.empty:SetText(not j and "小图已过期" or j and j.done and "没有可显示的小图" or "等待传输")
    f.back:SetShown(f.list~=nil)
    f.next:SetShown(f.list~=nil)
    f.action:Show()
    if f.list then
        f.title:SetText("转发给  "..f.target.name)
        f.hint:SetText(("%d / %d    仅转发当前小图"):format(f.index,#f.list))
        f.action.text:SetText("发送小图")
    elseif j and not j.done then
        f.title:SetText("私聊图片  ·  "..j.peer)
        if j.wait and not j.msg.isSelf then
            f.empty:SetText("来自  "..j.peer)
            f.hint:SetText((j.full and "含原图数据，仅显示小图" or "接收小图").."  ·  约 "..P.estimate(j.len).." 秒")
            f.action.text:SetText("接收")
        else
            f.hint:SetText(j.label)
            f.action.text:SetText("取消传输")
        end
    else
        f.title:SetText("私聊图片")
        f.hint:SetText(j and j.label or "重载后仅保留聊天记录")
        f.action.text:SetText("完成")
    end
end
local function submit(f)
    local j=f.job
    if not f:IsVisible() then return end
    if f.list then
        local t=f.target
        if not private(t) or M.current()~=t or M.Overlay.selected or not M.ui.chat:IsVisible() then
            f.hint:SetText("会话已变，请重新选择收件人") return
        end
        if not cached(j) then f.hint:SetText("小图已过期") return end
        if f.render then f.hint:SetText("请等预览完成后确认") return end
        local token=P.parts(j.token)
        local sent,err=P.start(t,token)
        if not sent then f.hint:SetText(err) return end
        f.list,f.target=nil,nil
        show(f,sent)
    elseif not j or j.done then f:Hide()
    elseif j.wait and not j.msg.isSelf then
        if not P.accept(j) then f.hint:SetText("当前无法接收，请稍后再试") end
    else P.cancel(j) end
end
local function open()
    if panel then panel:Hide() panel:Show() return panel end
    local f=W.round(W.frame(UIParent),10,W.list)
    panel=f
    P.panel=f
    f.used,f.tiles=0,{}
    f:SetSize(292,270)
    W.frontPanel(f)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetPoint("CENTER",UIParent,"CENTER")
    f.title=W.at(W.text(f,13,W.white),12,6,241,24)
    W.at(W.button(f,"关闭",function() f:Hide() end,"close"),258,6,24,24)
    f.canvas=W.at(W.round(W.frame(f),6,W.dark),12,38,268,150)
    f.empty=W.at(W.text(f,12,W.muted,"CENTER"),12,80,268,58)
    f.hint=W.at(W.text(f,11,W.muted,"CENTER"),8,192,276,28)
    local function step(n)
        if not f.list then return end
        f.index=(f.index-1+n)%#f.list+1
        show(f,f.list[f.index])
    end
    f.back=W.at(W.round(W.button(f,"上一张",function() step(-1) end),5,W.active),12,227,67,30)
    f.next=W.at(W.round(W.button(f,"下一张",function() step(1) end),5,W.active),84,227,67,30)
    f.action=W.at(W.round(W.button(f,"接收",function() submit(f) end),5,W.green),160,227,120,30)
    f:SetScript("OnHide",function()
        clear(f)
        f.job,f.list,f.target,f.index=nil,nil,nil,nil
    end)
    return f
end
function P.album(t)
    if not P.canForward(t) or M.current()~=t then return end
    M.closePopup()
    local f=open()
    f.target,f.index,f.list=t,1,{}
    local seen={}
    for i=#P.cache,1,-1 do
        local j=P.cache[i]
        if cached(j) and not seen[j.token] then
            seen[j.token]=true
            f.list[#f.list+1]=j
        end
    end
    show(f,f.list[1])
end
function P.view(m)
    local f=open()
    for _,j in ipairs(P.cache) do
        if j.msg==m and (not j.done or not j.token or cached(j)) then show(f,j) return end
    end
    show(f,nil)
end
function P.onChange(j)
    if panel and panel:IsVisible() and not panel.list and panel.job==j then show(panel,j) end
end
