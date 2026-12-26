-- Service coordinates for the six Forever capitals, in map percentages.
-- A transport outside the city deliberately uses the outdoor map instead.
local _,M=...
local W=M.W
local G={cities={}}
M.City=G
local labels={"常用","职业","专业"}
local aliases={
    ["银行"]="存钱 仓库",["拍卖行"]="拍卖所 AH 交易行",["邮箱"]="信箱 邮件",
    ["旅店"]="炉石 旅馆 客栈",["修理"]="修装备 维修",["理发店"]="理发师 发型 美容",
    ["武器大师"]="武器训练师",["兽栏管理员"]="宠物 寄存",["公会注册员"]="公会注册 公会会长",
    ["战场军官"]="战场管理员 排战场 PVP",["潜行者"]="盗贼",["圣骑士"]="奶骑 骑士",
    ["萨满祭司"]="萨满",["采药"]="草药学 采集",["工程学"]="工程",["锻造"]="铁匠",
    ["炼金"]="炼金术",["蝙蝠管理员"]="飞行点 飞行管理员 鸟点",["飞行管理员"]="飞行点 鸟点 飞行大师",
    ["飞艇去奥格"]="飞艇管理员 奥格瑞玛",["飞艇去幽暗"]="飞艇管理员 幽暗城",
    ["飞艇去荆棘谷"]="飞艇管理员 格罗姆高营地"}
local function city(id,name,services,classes,trades)
    local c={id=id,name=name,places={}}
    G.cities[id]=c
    for group,list in ipairs({services,classes,trades}) do
        for _,v in ipairs(list) do
            local title=v[1]
            local suffix=group>1 and "训练师" or ""
            c.places[#c.places+1]={title=title,group=group,x=v[2],y=v[3],map=v[4] or id,zone=v[5] or name,
                keywords=title..suffix.." "..(aliases[title] or "").." "..labels[group]..suffix.." "..(v[5] or "")}
        end
    end
end
city(1458,"幽暗城",{
    {"银行",66,44},{"拍卖行",64,52.2},{"邮箱",67.9,38.4},{"旅店",67.6,38.2},
    {"蝙蝠管理员",63.4,48.6},{"飞艇去奥格",60.7,58.8,1420,"提瑞斯法林地"},
    {"理发店",70,47.3},{"修理",61.8,42},{"公会注册员",69.7,44.8},{"武器大师",57,32.8},
    {"兽栏管理员",67.4,38},{"战场军官",56.2,85.6},{"飞艇去荆棘谷",61.9,59.1,1420,"提瑞斯法林地"}
},{
    {"战士",47.2,15.2},{"法师",85.2,14.2},{"牧师",49.2,18.2},{"潜行者",83.8,71.6},
    {"术士",86,15.6},{"圣骑士",47.6,14.8},{"传送门",84.2,16},{"恶魔",85.8,15.6}
},{
    {"炼金",46.6,74.4},{"采药",54.2,49.8},{"锻造",60,28.6},{"采矿",56,37},
    {"工程学",75.6,73.2},{"附魔",62.2,60.6},{"裁缝",70.2,29.6},{"制皮",70.6,58.6},
    {"剥皮",70.4,59.2},{"烹饪",62.2,44.6},{"钓鱼",81,31.2},{"急救",73.4,55.6}
})
city(1454,"奥格瑞玛",{
    {"银行",49.6,69.4},{"拍卖行",55.6,62.8},{"邮箱",50.4,70.7},{"旅店",54,68.6},
    {"飞行管理员",45.2,63.8},{"飞艇去幽暗",50.8,13.9,1411,"杜隆塔尔"},
    {"理发店",47.1,53.9},{"修理",47.4,68.6},{"武器大师",81.4,19.4},{"公会注册员",43.6,74.6},
    {"兽栏管理员",70,15},{"战场军官",79.2,30.4},{"飞艇去荆棘谷",50.6,12.7,1411,"杜隆塔尔"},{"幻化",46.1,54}
},{
    {"战士",79.6,31.2},{"法师",38.4,85.4},{"牧师",35.8,87.6},{"潜行者",42.8,51.4},
    {"术士",48,46.2},{"猎人",66.2,18.2},{"萨满祭司",38.8,36.6},{"传送门",38.6,85.8},
    {"宠物",66.4,15},{"恶魔",47.6,46.8},{"骑术",69.2,13.2}
},{
    {"炼金",56.6,33.2},{"采药",55.4,39.6},{"锻造",79.8,23.4},{"采矿",73,26.4},
    {"工程学",75.8,24.4},{"附魔",53.8,38.4},{"裁缝",62.8,49.4},{"制皮",62.8,44.4},
    {"剥皮",63.2,45.2},{"烹饪",57.4,53.6},{"钓鱼",69.6,29.2},{"急救",34,84.4}
})
city(1456,"雷霆崖",{
    {"银行",47.2,58.8},{"拍卖行",40.4,52.2},{"邮箱",45,59.2},{"旅店",45.8,64.4},
    {"飞行管理员",46.8,50},{"武器大师",41,62.2},{"理发店",35.5,54.1},{"修理",41.2,62},
    {"兽栏管理员",45,59.2},{"战场军官",58.6,77},{"公会注册员",37.3,63.5}
},{
    {"战士",57.6,87.2},{"猎人",58.2,87.8},{"萨满祭司",23,20.8},{"德鲁伊",76.4,27.6},
    {"法师",22.6,14.8},{"牧师",25.4,15.4},{"圣骑士",25.4,14.6},{"传送门",22.2,16.8},{"宠物",54.2,83.6}
},{
    {"炼金",46.8,33.6},{"采药",49.8,39.8},{"锻造",39.4,55.4},{"采矿",34.6,57.6},
    {"附魔",45,38},{"裁缝",44.2,45},{"制皮",41.8,42.8},{"剥皮",44.6,43},
    {"烹饪",51,52.8},{"钓鱼",56,46.8},{"急救",29.4,21.4}
})
city(1453,"暴风城",{
    {"银行",64.1,80.5},{"拍卖行",60.8,71.3},{"邮箱",61.8,75.8},{"旅店",60.4,75.2},
    {"飞行管理员",70.9,72.7},{"矿道地铁",68.5,30.8},{"理发店",61.4,64.9},{"修理",63.9,68.5},
    {"武器大师",63.8,69},{"公会注册员",63.9,77},{"兽栏管理员",42.4,64},{"战场军官",79.4,37},{"幻化",48,84.6}
},{
    {"战士",80.2,61},{"法师",49.5,85.9},{"牧师",49.7,44.9},{"潜行者",77.2,65.3},
    {"术士",39.3,85},{"圣骑士",48.5,50},{"猎人",67.3,36.4},{"德鲁伊",35.9,67.3},
    {"传送门",50.2,86},{"宠物",67.3,36.7},{"恶魔",39.6,84.5}
},{
    {"炼金",55.6,85.7},{"采药",31.4,63},{"锻造",63.6,37.1},{"采矿",59.1,37.7},
    {"工程学",62.1,30.5},{"附魔",53,74.3},{"裁缝",53.4,81.5},{"制皮",71.7,62.8},
    {"剥皮",72.1,62.4},{"烹饪",78.2,53.1},{"钓鱼",55.1,69.5},{"急救",52.8,44.9}
})
city(1455,"铁炉堡",{
    {"银行",34.6,59},{"拍卖行",24,72},{"邮箱",32.9,64.9},{"旅店",18.6,51.4},
    {"飞行管理员",55.8,48},{"武器大师",61.4,89.2},{"理发店",26.7,50.3},{"修理",31.8,57.8},
    {"公会注册员",35.9,84.7},{"兽栏管理员",69.4,84},{"战场军官",69.8,89.2}
},{
    {"战士",67,89.6},{"法师",27,8.2},{"牧师",23.8,9},{"潜行者",51.6,14.6},
    {"术士",50.8,6.6},{"圣骑士",23.4,5},{"猎人",70.8,90},{"萨满祭司",47.4,13.4},
    {"传送门",25.6,7.4},{"宠物",70.8,85.4},{"恶魔",53,6.2}
},{
    {"炼金",66.4,55.2},{"采药",55.6,58.8},{"锻造",52.2,41.6},{"采矿",50.2,26},
    {"工程学",68.4,44},{"附魔",60,45.4},{"裁缝",43.6,28},{"制皮",39,32.8},
    {"剥皮",39.6,32.4},{"烹饪",60,36.8},{"钓鱼",48.2,6.6},{"急救",54.8,58.6}
})
city(1457,"达纳苏斯",{
    {"银行",39.8,42.4},{"拍卖行",56.4,52.2},{"邮箱",41.4,41.4},{"旅店",67.2,15.8},
    {"飞行管理员",58.4,94,1438,"泰达希尔"},{"武器大师",57.6,46.4},{"理发店",58.9,50.2},{"修理",59,46},
    {"公会注册员",69.8,23},{"兽栏管理员",39.4,10},{"战场军官",58,36.8}
},{
    {"战士",58.4,35},{"猎人",39.6,5.8},{"牧师",38.4,80.8},{"潜行者",36.8,21.8},
    {"德鲁伊",35.2,8},{"传送门",40.4,82},{"骑术",38.4,15.8},{"宠物",42.2,8.8}
},{
    {"炼金",55,23.8},{"采药",48,68.4},{"附魔",58.6,13.2},{"裁缝",63.4,22.2},{"制皮",64.4,21.4},
    {"剥皮",64.2,21.8},{"烹饪",49,21.2},{"钓鱼",47.6,56.6},{"急救",51.6,12.6}
})

local region={[1420]=1458,[1411]=1454,[1412]=1456,[1429]=1453,[1426]=1455,[1438]=1457}
local order={1458,1454,1456,1453,1455,1457}
local function current()
    local map=M.read(C_Map and C_Map.GetBestMapForUnit,"player")
    return G.cities[map] and map or region[map]
end
function G.open(query)
    if M.db.hidden or M.compact then M.expand() end
    local id=current() or G.last
    query=(query or ""):match("^%s*(.-)%s*$")
    for _,k in ipairs(order) do
        local name=G.cities[k].name
        if query:sub(1,#name)==name then
            id,query=k,query:sub(#name+1):gsub("^%s+","")
            break
        end
    end
    M.popup("city",{id=id,q=query,page=1,group=1})
end

local function xy(pos)
    if not pos then return end
    local x,y=M.read(pos.GetXY,pos)
    x,y=x or M.clean(pos.x),y or M.clean(pos.y)
    if type(x)=="number" and type(y)=="number" and x>=0 and x<=1 and y>=0 and y<=1 then return x,y end
end

-- Render the game's own first art layer on demand. Last tiles can be partial.
-- The grid and dots stay usable if the map textures aren't exposed.
local width,height=252,168
local function dot(parent,color)
    local f=W.frame(parent,W.dark)
    W.at(W.frame(f,color),2,2,7,7)
    return f
end
local function buildMap(p)
    local map=W.at(W.frame(p,W.list),25,40,width,height)
    map.tiles={}
    for i=1,9 do
        W.at(W.frame(map,W.line),width*i/10,0,1,height)
        W.at(W.frame(map,W.line),0,height*i/10,width,1)
    end
    map.art=W.at(W.frame(map),0,0,width,height)
    map.me=dot(map.art,{.18,.84,1})
    map.target=dot(map.art,W.systemYellow)
    p.cityMap=map
    return map
end
local function draw(map,id)
    for _,t in ipairs(map.tiles) do t:Hide() end
    local layers=M.read(C_Map and C_Map.GetMapArtLayers,id)
    local layer=layers and layers[1]
    local tiles=M.read(C_Map and C_Map.GetMapArtLayerTextures,id,1)
    if not layer or not tiles then return false end
    local w,h,tw,th=layer.layerWidth,layer.layerHeight,layer.tileWidth,layer.tileHeight
    if not w or not h or not tw or not th or math.min(w,h,tw,th)<=0 then return false end
    local cols,rows=math.ceil(w/tw),math.ceil(h/th)
    if cols*rows>64 or #tiles<cols*rows then return false end
    for i=1,cols*rows do
        local x,y=(i-1)%cols*tw,math.floor((i-1)/cols)*th
        local dx,dy=math.min(tw,w-x),math.min(th,h-y)
        local t=map.tiles[i] or map.art:CreateTexture(nil,"ARTWORK")
        map.tiles[i]=t
        W.at(t,x*width/w,y*height/h,dx*width/w,dy*height/h)
        t:SetTexture(tiles[i])
        t:SetTexCoord(0,dx/tw,0,dy/th)
        t:Show()
    end
    return true
end
local function coords(v) return ("%.1f, %.1f"):format(v.x,v.y) end
local function mark(v)
    local cm=C_Map
    if M.read(InCombatLockdown) then return "战斗中请先查看上方位置，脱战再标记" end
    if not cm or not cm.SetUserWaypoint or M.read(cm.CanSetUserWaypointOnMap,v.map)==false then
        return "地图不支持标记，黄点是目的地"
    end
    local x,y=v.x/100,v.y/100
    local point=M.read(UiMapPoint and UiMapPoint.CreateFromCoordinates,v.map,x,y)
    if not point then
        local pos=M.read(CreateVector2D,x,y)
        if pos then point={uiMapID=v.map,position=pos} end
    end
    if not point then return "请按上方黄点和坐标查找" end
    local ok=M.read(cm.SetUserWaypoint,point)
    if ok==nil then
        local wp=M.read(cm.GetUserWaypoint)
        local px,py=xy(wp and wp.position)
        ok=px and wp.uiMapID==v.map and math.abs(px-x)<.001 and math.abs(py-y)<.001
    end
    if ok~=true then return "未确认标记，请按黄点和坐标查找" end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint,true) end
    return "已标记"..v.title.."  ·  按 M 查看地图"
end
local function detail(p,state,cell)
    local v=state.place
    p.heading:SetText(v.zone.."  ·  "..v.title)
    local map=p.cityMap or buildMap(p)
    local ok,art=pcall(draw,map,v.map)
    if not ok then for _,t in ipairs(map.tiles) do t:Hide() end end
    map:Show()
    W.at(map.target,width*v.x/100-5.5,height*v.y/100-5.5,11,11)
    local x,y=xy(M.read(C_Map and C_Map.GetPlayerMapPosition,v.map,"player"))
    if x and (x>0 or y>0) then W.at(map.me,width*x-5.5,height*y-5.5,11,11):Show() else map.me:Hide() end
    local label=(ok and art and "" or "网格  ·  ").."|cffffdf3a黄点 "..coords(v).."|r"
    if map.me:IsShown() then label=label.."   |cff33d6ff蓝点 你|r"
    elseif v.map~=state.id then label=label.."  ·  城外" end
    local info=cell(6,1,12,278,label)
    cell(7,1,12,75,"返回",function() state.place=nil M.popup("city",state) end)
    cell(7,2,91,84,"刷新位置",function() M.popup("city",state) end)
    cell(7,3,179,111,"地图标记",function()
        info.text:SetText(mark(v))
        info.tip=label
    end,true)
end

function G.panel(state,cell,row)
    local p=M.ui.dialog
    local function show() M.popup("city",state) end
    local c=G.cities[state.id]
    if not c then
        p.heading:SetText("主城问路  ·  选择城市")
        local here=current()
        cell(1,1,12,136,"部落")
        cell(1,2,152,138,"联盟")
        for i,k in ipairs(order) do
            local id=k
            cell(2+(i-1)%3,i<=3 and 1 or 2,i<=3 and 12 or 152,136,G.cities[id].name,function()
                state.id,state.page=id,1
                show()
            end,here==id)
        end
        row(6,"点选主城后可搜索服务与训练师")
        row(7,"关闭",M.closePopup)
        return
    end
    G.last=c.id
    if state.place then detail(p,state,cell) return end
    p.heading:SetText("主城问路  ·  "..c.name)
    cell(1,1,12,67,"换主城",function() state.id=nil show() end)
    for i,title in ipairs(labels) do
        local group=i
        cell(1,i+1,12+i*70,67,title,function()
            state.group,state.page,state.q=group,1,""
            show()
        end,state.q=="" and state.group==group)
    end
    local field=W.at(p.edit,12,74,278,30)
    field.hint:SetText("搜全城服务、职业或专业")
    field:SetText(state.q)
    field:Show()
    local function results()
        for i=3,7 do for _,b in ipairs(p.rows[i]) do b:Hide() end end
        local items={}
        for _,v in ipairs(c.places) do
            if state.q=="" and v.group==state.group or state.q~="" and M.matches(v.keywords,state.q) then
                items[#items+1]=v
            end
        end
        local pages=math.max(1,math.ceil(#items/8))
        state.page=M.clamp(state.page,1,pages)
        for j=1,8 do
            local v=items[(state.page-1)*8+j]
            if v then
                local slot=(j-1)%2
                local b=cell(3+math.floor((j-1)/2),1+slot,12+slot*140,137,v.title,function() state.place=v show() end)
                b.tip=v.zone.."  "..coords(v).."\n点击查看位置"
            end
        end
        if #items==0 then row(4,"本城未收录，试试换主城") end
        cell(7,1,12,67,"上页",function() state.page=(state.page-2)%pages+1 results() end)
        cell(7,2,83,136,state.page.." / "..pages.."   ·   点选看图",nil,true)
        cell(7,3,223,67,"下页",function() state.page=state.page%pages+1 results() end)
    end
    p.onSearch=function()
        state.q,state.page=field:GetText():match("^%s*(.-)%s*$"),1
        for i=1,3 do
            local active=state.q=="" and state.group==i
            local b=p.rows[1][i+1]
            W.color(b,active and W.active or W.list)
            W.tint(b.text,active and W.mint or W.white)
        end
        results()
    end
    field:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    results()
end
