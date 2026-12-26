local _,M=...
-- BattleTags are transient search labels only. Resolve an actual character
-- before enabling any action. Never use an account display name as a target.
local friends,refreshing
local function field(x)
    x=M.clean(x)
    if type(x)=="string" and x~="" and not x:find("[|%c]") then return x end
end
local function number(x)
    x=M.clean(x)
    if type(x)=="number" and x>0 and x==math.floor(x) then return x end
end

function M.remoteRealm(name)
    if type(name)=="string" then return tonumber(name:match("@(%d+)$")) end
end

-- Forever names are region-wide. Shard numbers, including the realm
-- portion of a GUID, are not the identity used by character whispers.
local function ruleset(text)
    text=field(text)
    if not text then return end
    local value=text:lower():gsub("%s+","")
    value=value:match("realm%d+([a-z]+)$") or value
    if value=="普通" or value=="normal" or value=="pve" then return "pve" end
    if value=="角色扮演" or value=="roleplay" or value=="rp" then return "rp" end
    if value=="rppvp" or value=="角色扮演pvp" or value=="roleplaypvp" then return "rppvp" end
    if value=="专家模式" or value=="hardcore" or value=="hc" then return "hc" end
    if value=="pvp" then return "pvp" end
end

local function myRules()
    local rules=Enum and Enum.GameRule
    local active=C_GameRules and C_GameRules.IsGameRuleActive
    if rules and active then
        local function is(rule)
            if rule then return M.read(active,rule) end
        end
        if is(rules.HardcoreRuleset) then return "hc" end
        local pvp,rp=is(rules.PvPRuleset),is(rules.RPRuleset)
        if pvp and rp then return "rppvp" end
        if pvp then return "pvp" end
        if rp then return "rp" end
        if pvp==false and rp==false then return "pve" end
    end
    return ruleset(M.realm) or ruleset(M.read(GetRealmName))
end

local function friendRules(g)
    local rich=field(g.richPresence)
    return ruleset(g.realmName) or ruleset(g.realmDisplayName)
        or ruleset(rich and rich:match("^.-%s+%-%s+(.-)%s+%-%s+"))
end

-- A remote address is internal to invitation groups. Never try a plain
-- whisper if the Battle.net friend changes characters or becomes unavailable.
local function classify(g)
    local app=field(g.clientProgram)
    local project=number(g.wowProjectID)
    if app~=(BNET_CLIENT_WOW or "WoW") and app~="WoW" then
        return nil,(app=="App" or app=="BSAp") and "仅战网在线" or "未进入魔兽"
    end
    if M.clean(g.isInCurrentRegion)==false then return nil,"其他地区" end
    if project and WOW_PROJECT_ID and project~=WOW_PROJECT_ID then return nil,"其他版本" end
    local name=M.fullCharacter(field(g.characterName))
    if not M.Groups.validPlayer(name) or name:find("@",1,true) then return nil,"未取得角色名" end
    local id=number(g.gameAccountID)
    local ours,theirs=number(M.read(GetRealmID)),number(g.realmID)
    local same=id and M.read(C_BattleNet.IsGameAccountOnSameRealm,id)
    local here,away=myRules(),friendRules(g)
    local different=M.forever and here and away and here~=away
    local function localName(value)
        local r=field(value)
        if not r then return false end
        return r:lower():gsub("%s","")==M.realm or r==M.read(GetRealmName)
    end
    local exact=(ours and ours==theirs) or same==true or localName(g.realmName) or localName(g.realmDisplayName)
    local full=M.forever and name:match("^%S+ %S+$")
    if not different and (exact or (M.forever and here and here==away) or full) then
        return name
    end
    if ours and theirs and ours~=theirs and id and project and project==WOW_PROJECT_ID and M.Groups.bnReady then
        return name.."@"..theirs,nil,true
    end
    return nil,different and "规则集不同" or "服务器待确认"
end

local function loadFriends()
    local api=C_BattleNet
    local items,byID={},{}
    local count,online=M.read(BNGetNumFriends)
    if not api or type(api.GetFriendAccountInfo)~="function" or type(count)~="number" then
        return items,"当前无法读取战网好友",byID
    end
    for i=1,count do
        local info=M.read(api.GetFriendAccountInfo,i)
        if type(info)=="table" then
            local tag=field(info.battleTag)
            local alias=tag and tag:match("^([^#]+)")
            local games,seen={},{}
            local function add(g)
                if type(g)~="table" or not M.clean(g.isOnline) or M.clean(g.isAppearOffline) then return end
                local id=number(g.gameAccountID)
                local char=M.fullCharacter(field(g.characterName))
                local key=id or ((char or "")..":"..(field(g.clientProgram) or ""))
                local current=seen[key]
                -- The primary record can be richer than an entry returned by
                -- GetFriendGameAccountInfo (and vice versa). Keep one per game.
                local name,reason,remote=classify(g)
                if current and (not name or not current.locked) then return end
                local status=(M.clean(g.isGameAFK) or M.clean(info.isAFK)) and "离开"
                    or (M.clean(g.isGameBusy) or M.clean(info.isDND)) and "忙碌" or "在线"
                local person={name=name or char or alias or "战网好友",bnet=true,alias=alias,bnetID=id,accountID=number(info.bnetAccountID),tag=tag,
                    token=not tag and field(info.accountName) or nil,
                    remote=remote,locked=reason,class=field(g.classFilename),char=char,
                    status=remote and "战网邀请" or status,realm=field(g.realmDisplayName),rules=friendRules(g)}
                local detail=reason or (remote and "战网邀请" or "战网好友").." · "..status
                if person.rules then detail=detail.." · "..person.rules:upper() end
                person.detail=alias and alias.." · "..detail or detail
                if not current then games[#games+1]=key end
                seen[key]=person
            end
            -- Always use the account's primary presence, even when the
            -- secondary API reports a positive but incomplete account list.
            add(M.clean(info.gameAccountInfo))
            local n=M.read(api.GetFriendNumGameAccounts,i)
            if type(n)=="number" and type(api.GetFriendGameAccountInfo)=="function" then
                for j=1,n do add(M.read(api.GetFriendGameAccountInfo,i,j)) end
            end
            local wow=false
            for _,k in ipairs(games) do if seen[k].char then wow=true end end
            for index,k in ipairs(games) do
                local p=seen[k]
                if not p.locked then
                    local key=M.key(p.name)
                    if key~=M.key(M.player) then
                        items[key]=p
                        if p.remote then byID[p.bnetID]=p end
                    end
                elseif p.char or not wow then
                    p.listKey="bn:"..i..":"..index
                    items[p.listKey]=p
                end
            end
        end
    end
    return items,(online and online>0) and "战网在线信息暂未同步，请刷新" or "暂无在线战网好友",byID
end

function M.bnetList(force)
    if not friends or force or GetTime()-friends.when>30 then
        local items,empty,byID=loadFriends()
        friends={items=items,empty=empty,byID=byID,when=GetTime()}
    end
    return friends.items,friends.empty
end

function M.bnetChanged()
    friends=nil
    if refreshing then return end
    refreshing=true
    C_Timer.After(.35,function()
        refreshing=nil
        local u=M.ui
        if not u.root or not u.root:IsVisible() then return end
        if M.mode=="contacts" then M.invalidate(false,true) end
        if u.dialog:IsVisible() and u.dialog.refreshContacts then u.dialog.refreshContacts() end
    end)
end

function M.checkBnet(recipients)
    if not recipients or not next(recipients) then return true end
    local live=M.bnetList(true)
    for k,old in pairs(recipients) do
        local new=live[k]
        if old.locked or not new or new.locked or old.bnetID~=new.bnetID or old.tag~=new.tag then return false end
    end
    return true
end

-- Check the active game account again on each incoming/outgoing fragment.
-- Never store BattleTag, account ID or nickname in group data.
local function verified(person)
    if not person or not person.remote or not M.Groups.bnReady then return end
    local game=M.read(C_BattleNet.GetGameAccountInfoByID,person.bnetID)
    if type(game)~="table" or not M.clean(game.isOnline) or M.clean(game.isAppearOffline)
        or number(game.gameAccountID)~=person.bnetID then return end
    local name=classify(game)
    if name and M.key(name)==M.key(person.name) then return person end
end
function M.bnetSender(id)
    if not number(id) then return end
    M.bnetList()
    local p=verified(friends.byID[id])
    return p and p.name
end
function M.bnetDestination(name)
    local items=M.bnetList()
    local p=verified(items[M.key(name)])
    return p and p.bnetID
end

-- Serialize group names from the receiver's point of view, never by
-- stripping a different realm's suffix to guess a local character.
function M.nameForMember(name,recipient)
    local remote=M.remoteRealm(recipient)
    if not remote then return name end
    local realm=M.remoteRealm(name)
    if realm then return realm==remote and name:gsub("@%d+$","") or name end
    local bare,home=name:match("^(.-)%-(.+)$")
    if home and home:lower()==M.realm then name=bare end
    local ours=number(M.read(GetRealmID))
    return ours and name.."@"..ours or name
end
