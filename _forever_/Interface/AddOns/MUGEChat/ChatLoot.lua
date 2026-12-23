-- Read-only loot previews. A kill or a roll is never evidence of ownership.
-- A loot slot is not a receipt. Character money can also change silently.
local _,M=...
local L={events={}}
M.Loot=L
local window,rolls,recent=nil,{},{}
local function item(link)
    if type(link)~="string" or #link>1024 then return end
    return link:match("|H(item:%d+[^|]*)|h.-|h")
end

-- A local loot slot and a group roll can describe the same instance. Pair
-- opposite sources one-for-one so two copies in the same chest survive.
local function fresh(origin,key)
    local now=GetTime()
    for i=#recent,1,-1 do
        local r=recent[i]
        if now-r.at>8 then table.remove(recent,i)
        elseif r.key==key and r.origin~=origin then
            table.remove(recent,i)
            return false
        end
    end
    if #recent>=128 then table.remove(recent,1) end
    recent[#recent+1]={at=now,origin=origin,key=key}
    M.counters.lootItems=(M.counters.lootItems or 0)+1
    return true
end

local function quantity(count)
    return type(count)=="number" and count>1 and " ×"..count or ""
end

-- With auto-loot the window may close before an uncached hyperlink loads.
-- Keep a real item-slot name for that window only. Prefer the link if it
-- becomes available before the slot is cleared. Never infer a recipient.
local function namedSlot(w,i)
    if not w or not w.names[i] then return end
    local text=w.names[i]
    w.names[i]=nil
    if not w[i] then
        w[i]=true
        M.counters.lootItems=(M.counters.lootItems or 0)+1
        M.lootPreview(text)
    end
end

local function closed()
    local w=window
    window=nil
    if w then
        for i=1,w.size do namedSlot(w,i) end
    end
end

local function scan(w)
    if window~=w then return end
    local n=M.read(GetNumLootItems)
    if type(n)~="number" or n<1 then return end
    local lines={}
    local itemType=Enum and Enum.LootSlotType and Enum.LootSlotType.Item or LOOT_SLOT_ITEM
    w.size=math.max(w.size,math.min(n,128))
    for i=1,math.min(n,128) do
        local link=M.read(GetLootSlotLink,i)
        local id=item(link)
        if id and w[i]~=id and w[i]~=true then
            w.names[i]=nil
            w[i]=id
            local _,_,count=M.read(GetLootSlotInfo,i)
            local amount=quantity(count)
            if fresh("slot",id..amount) then
                lines[#lines+1]=link..amount
                -- Keep a whole link intact and the bubble readable.
                if #lines==3 then M.lootPreview(table.concat(lines,"\n")) lines={} end
            end
        elseif not id and not w[i] and itemType~=nil and M.read(GetLootSlotType,i)==itemType then
            local _,name,count=M.read(GetLootSlotInfo,i)
            if type(name)=="string" and name~="" and #name<512 and not name:find("[|%c]") then
                w.names[i]=name..quantity(count)
            end
        end
    end
    if #lines>0 then M.lootPreview(table.concat(lines,"\n")) end
end

local function opened()
    if window then scan(window) return end
    local w={names={},size=0}
    window=w
    scan(w)
    -- Links may be uncached at LOOT_READY. Never inspect a later window
    -- from an older callback, and never poll during normal gameplay.
    for _,delay in ipairs({.15,.75}) do
        C_Timer.After(delay,function() if window==w then scan(w) end end)
    end
end

local function killed()
    -- Some clients have already populated slots, others only expose them
    -- at LOOT_READY / LOOT_OPENED. Never invent loot from a boss table.
    local count=M.read(GetNumLootItems)
    if type(count)=="number" and count>0 then opened() end
end

local function startRoll(id)
    id=M.clean(id)
    if type(id)~="number" or rolls[id] then return end
    local token={}
    rolls[id]=token
    local function readRoll()
        if rolls[id]~=token or token.ready then return end
        local link=M.read(GetLootRollItemLink,id)
        local key=item(link)
        if not key then return end
        token.ready=true
        local _,_,count=M.read(GetLootRollItemInfo,id)
        local amount=quantity(count)
        if fresh("roll",key..amount) then
            M.lootPreview("掷骰  "..link..amount)
        end
    end
    readRoll()
    if not token.ready then
        C_Timer.After(.15,readRoll)
        C_Timer.After(.75,readRoll)
    end
    C_Timer.After(180,function() if rolls[id]==token then rolls[id]=nil end end)
end

-- GetMoney returns the character's carried coins, in copper. The reference
-- balance is session-only. Never treat login, zoning or a failed read as a
-- change from/to zero.
local balance,coins,leaving=nil,{},false
local function readCoins()
    local n=M.read(GetMoney)
    if type(n)=="number" and n>=0 and n%1==0 then return n end
end
local function baseline()
    balance,coins,leaving=readCoins(),{},false
end
function L.hasBalance()
    return balance~=nil
end

-- Either the native receipt or the balance event can arrive first. Match
-- exactly one opposite-source observation with the same signed amount.
local function paired(delta,native)
    local now=GetTime()
    while coins[1] and now-coins[1].at>1.5 do table.remove(coins,1) end
    for i,v in ipairs(coins) do
        if v.delta==delta and v.native~=native then
            table.remove(coins,i)
            return true
        end
    end
    if #coins>=64 then table.remove(coins,1) end
    coins[#coins+1]={at=now,delta=delta,native=native}
end

local function changed()
    if leaving then return end
    local old=balance
    balance=readCoins()
    if not old or not balance then coins={} return end
    local delta=balance-old
    if delta==0 then return end
    M.Activity.track(delta>0 and "moneyIn" or "moneyOut")
    if not paired(delta,false) then M.moneyNotice(delta) end
end

function L.moneyText(delta)
    local n=math.abs(delta)
    local gold,silver,copper=math.floor(n/10000),math.floor(n/100)%100,n%100
    local parts={}
    if gold>0 then parts[#parts+1]=gold.." 金币" end
    if silver>0 then parts[#parts+1]=silver.." 银币" end
    if copper>0 then parts[#parts+1]=copper.." 铜币" end
    return (delta>0 and "你获得了 " or "你失去了 ")..table.concat(parts," ").."。"
end

-- Only monetary receipts belong here. Do not interpret prices, item links,
-- player speech or the balance printed by other addons as transactions.
local function icon(path)
    path=path:lower()
    if path:find("goldicon",1,true) then return "金" end
    if path:find("silvericon",1,true) then return "银" end
    if path:find("coppericon",1,true) then return "铜" end
    return "?"
end
function L.chatMoney(body,system)
    if system and (not body:find("^你") or body:find("|H",1,true)) then return end
    local text=body:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("|T(.-)|t",icon)
        :gsub("[%s,]",""):gsub("枚",""):gsub("币",""):gsub("。$",""):gsub("%.$","")
    local negative=text:find("失去",1,true) or text:find("花费",1,true) or text:find("支付",1,true)
        or text:find("扣除",1,true) or text:find("消耗",1,true) or text:find("^%-")
    if system then
        local rest=text:match("^你获得了(.+)$") or text:match("^你拾取了(.+)$")
            or text:match("^你失去了(.+)$") or text:match("^你花费了(.+)$") or text:match("^你支付了(.+)$")
        if not rest or rest:gsub("%d+金",""):gsub("%d+银",""):gsub("%d+铜","")~="" then return end
    end
    local gold=tonumber(text:match("(%d+)金")) or 0
    local silver=tonumber(text:match("(%d+)银")) or 0
    local copper=tonumber(text:match("(%d+)铜")) or 0
    local n=gold*10000+silver*100+copper
    if n<=0 then return end
    local delta=negative and -n or n
    return delta,balance~=nil and paired(delta,true)
end

function L.reset()
    window,rolls,recent=nil,{},{}
    baseline()
end

function L.register(listen)
    local events=L.events
    if type(GetMoney)=="function" then
        events.PLAYER_MONEY=changed
        events.PLAYER_LEAVING_WORLD=function() balance,coins,leaving=nil,{},true end
        baseline()
    end
    if type(GetNumLootItems)=="function" and (type(GetLootSlotLink)=="function"
        or (type(GetLootSlotInfo)=="function" and type(GetLootSlotType)=="function")) then
        events.LOOT_READY=opened
        events.LOOT_OPENED=opened
        events.LOOT_CLOSED=closed
        events.LOOT_SLOT_CLEARED=function(id)
            id=M.clean(id)
            if type(id)=="number" then namedSlot(window,id) end
        end
        events.LOOT_SLOT_CHANGED=function() if window then scan(window) end end
        events.BOSS_KILL=killed
        events.ENCOUNTER_END=function(_,_,_,_,success)
            success=M.clean(success)
            if success==1 or success==true then killed() end
        end
    end
    if type(GetLootRollItemLink)=="function" then
        events.START_LOOT_ROLL=startRoll
        events.CANCEL_LOOT_ROLL=function(id)
            id=M.clean(id)
            if type(id)=="number" then rolls[id]=nil end
        end
    end
    for name in pairs(events) do listen(name) end
end
