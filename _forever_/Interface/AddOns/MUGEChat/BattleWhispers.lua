local _,M=...
-- Battle.net account whispers and character whispers share a list, never
-- an address. Game account IDs are only for add-on data, not BN whispers.
local B={incoming=0,outgoing=0,restricted=0,skipped=0}
M.BN=B
local live=setmetatable({},{__mode="k"})
local sessions,serial={},0
local function number(x)
    x=M.clean(x)
    if type(x)=="number" and x>0 and x==math.floor(x) then return x end
end
local function label(x)
    x=M.clean(x)
    if type(x)=="string" and x~="" and #x<=256 and not x:find("[|%c]") then return x end
end
local function account(id)
    local api=C_BattleNet
    if not api or not id then return end
    local info=M.read(api.GetAccountInfoByID,id)
    if type(info)=="table" then
        if number(info.bnetAccountID)==id then return info end
        return
    end
    -- After login the friend list may already be populated while the
    -- direct account lookup is still nil. Only accept the exact account ID.
    if api.GetFriendAccountInfo then
        local count=M.read(BNGetNumFriends)
        for i=1,type(count)=="number" and count or 0 do
            info=M.read(api.GetFriendAccountInfo,i)
            if type(info)=="table" and number(info.bnetAccountID)==id then return info end
        end
    end
end

-- This local history key is not a send address. Do not save the full
-- BattleTag, account name, editor token or session-specific account IDs.
local function historyKey(tag)
    if not tag or not tag:match("^.+#%d+$") then return end
    local a,b=5381,65599
    for i=1,#tag do
        local byte=tag:byte(i)
        a=(a*131+byte)%2147483647
        b=(b*257+byte)%2147483629
    end
    return ("bn:%08x%08x"):format(a,b)
end
function B.fromToken(token)
    if not label(token) then return end
    return number(M.read(BNet_GetBNetIDAccount,token))
end

-- Some builds return a full BattleTag on the chat line instead of the
-- editor token. Only an exact, unique tag can replace token resolution.
function B.resolve(token)
    local id=B.fromToken(token)
    if id then return id end
    if not label(token) or not historyKey(token) or not C_BattleNet or not C_BattleNet.GetFriendAccountInfo then return end
    local count=M.read(BNGetNumFriends)
    for i=1,type(count)=="number" and count or 0 do
        local info=M.read(C_BattleNet.GetFriendAccountInfo,i)
        if type(info)=="table" and label(info.battleTag)==token then
            if id then return end
            id=number(info.bnetAccountID)
            if not id then return end
        end
    end
    return id
end
-- Alerts contain tokens, unlike broadcasts and whispers. Resolve a display
-- name only, without opening a thread or persisting an account ID.
local presence={FRIEND_ONLINE="上线了",FRIEND_OFFLINE="下线了"}
local alerts={
    FRIEND_REQUEST="你收到了一条战网好友申请。",
    FRIEND_PENDING="你有待处理的战网好友申请。",
    FRIEND_REMOVED="一位战网好友已从好友列表中移除。",
    BATTLETAG_FRIEND_REMOVED="一位战网好友已从好友列表中移除。",
    FRIEND_ADDED="已添加新的战网好友。",
    BATTLETAG_FRIEND_ADDED="已添加新的战网好友。",
}
function B.alert(code,peer,id)
    local state=presence[code]
    if not state then return alerts[code] end
    local info=account(number(id))
    local name=info and label(info.battleTag)
    if not name and (not info or M.clean(info.isBattleTagFriend)~=false) then name=label(peer) end
    name=name and name:match("^%s*([^#]+)")
    name=name and name:match("^(.-)%s*$")
    local who=name and name~="" and name~="战网好友" and ("战网好友「"..name.."」") or "一位战网好友"
    return who..state.."。"
end

local function nativeToken(id,info,token)
    if not id or not (ChatFrameUtil and ChatFrameUtil.SendBNetTell or ChatFrame_SendBNetTell) then return end
    if M.read(C_BattleNet and C_BattleNet.GetDefaultTitleWhisperTarget,id) then return end
    if B.fromToken(token)==id then return token end
    if info then
        local name=label(info.accountName)
        if B.fromToken(name)==id then return name end
        local tag=label(info.battleTag)
        if B.fromToken(tag)==id then return tag end
    end
end

local function bind(t,id,info,token)
    local tag=info and label(info.battleTag)
    live[t]={id=id,tag=tag,token=nativeToken(id,info,token)}
    sessions[id]=t.id
end
function B.thread(id,peer,info)
    id=number(id)
    peer=label(peer)
    if not id and not peer then return end
    if not id then
        local resolved=B.resolve(peer)
        local current=account(resolved)
        if current and (label(current.accountName)==peer or label(current.battleTag)==peer) then
            id,info=resolved,current
        end
    end
    info=info or account(id)
    if info and number(info.bnetAccountID)~=id then return end
    local tag=info and label(info.battleTag)
    local alias=(tag or peer or ""):match("^([^#]+)")
    if not alias or (info and not tag and M.clean(info.isBattleTagFriend)==false) then alias="战网好友" end
    local key=historyKey(tag)
    local old=id and M.db.threads[sessions[id]]
    if old and old.bn and live[old] and (not tag or not live[old].tag or live[old].tag==tag) then
        key=old.id
    end
    -- Missing identifiers must not silently route an alias to a character.
    if not key then
        serial=serial+1
        key="bn:session:"..M.db.loads..":"..serial
    end
    local t=M.thread(key,alias,"WHISPER")
    if not t then return end
    t.bn=true
    t.desc="战网私聊"
    if tag or not t.name then t.name=alias end
    if id and (not live[t] or info or not live[t].tag) then bind(t,id,info,peer) end
    return t
end

-- Only look up saved friends when the player opens an old thread.
function B.restore(t)
    if not t.bn or not C_BattleNet then return end
    local e=live[t]
    if e then
        local info=account(e.id)
        if info and ((e.tag and label(info.battleTag)==e.tag) or (not e.tag and B.fromToken(e.token)==e.id)) then
            bind(t,e.id,info,e.token)
            return
        end
    end
    if t.id:find("^bn:session:") then return end
    local n=M.read(BNGetNumFriends)
    if type(n)~="number" then return end
    local found
    for i=1,n do
        local info=M.read(C_BattleNet.GetFriendAccountInfo,i)
        if type(info)=="table" and historyKey(label(info.battleTag))==t.id and number(info.bnetAccountID) then
            if found then return end
            found=info
        end
    end
    if found then bind(t,found.bnetAccountID,found) end
end

function B.target(t)
    local e=live[t]
    if e then
        local info=account(e.id)
        if info and ((e.tag and label(info.battleTag)==e.tag)
            or (not e.tag and B.fromToken(e.token)==e.id)) then return "BN_WHISPER",e.id end
        if not e.tag and not (C_BattleNet and C_BattleNet.GetAccountInfoByID) and B.fromToken(e.token)==e.id then
            return "BN_WHISPER",e.id
        end
    end
    return nil,"战网账号暂未确认，请从战网好友重新打开"
end
function B.canDock(t)
    local e=live[t]
    return e and e.token~=nil or false
end

-- A label alone is not a Battle.net address. The line's token must
-- resolve through the game, and agree with any already known account.
function B.historyPeer(token,known)
    local id=B.resolve(token)
    if not id then return end
    if known then
        local kind,target=B.target(known)
        if kind=="BN_WHISPER" and target==id then return known end
        return
    end
    local info=account(id)
    if info and label(info.battleTag) then return B.thread(id,nil,info) end
end
function B.compose(t,id)
    local e=live[t]
    local tell=ChatFrameUtil and ChatFrameUtil.SendBNetTell or ChatFrame_SendBNetTell
    if not e or e.id~=id or B.fromToken(e.token)~=id or M.read(C_BattleNet and C_BattleNet.GetDefaultTitleWhisperTarget,id) then return false end
    return pcall(tell,e.token)
end
function B.send(id,text)
    local api=C_BattleNet and C_BattleNet.SendWhisper or BNSendWhisper
    if type(api)~="function" then
        B.lastSubmit="没有战网发送接口"
        return false,"游戏未提供战网发送接口"
    end
    local ok,success=pcall(api,id,text)
    if not ok or M.clean(success)~=true then
        B.lastSubmit=not ok and "接口调用失败" or M.clean(success)==false and "游戏拒绝" or "接口未确认"
        return false,"战网未确认 · 已留草稿"
    end
    B.lastSubmit="游戏已接受"
    return true,"战网已提交"
end
local function unavailable(reason)
    M.ui.status:SetText(reason)
    M.print(reason)
end
function B.open(t)
    if not t or not t.bn or M.db.threads[t.id]~=t then
        unavailable("无法打开战网会话，请检查会话上限")
        return
    end
    -- Contact searches can contain a character name that does not occur
    -- anywhere in the account nickname. Do not filter the new conversation.
    M.ui.search:SetText("")
    M.ui.search.hint:SetText("搜索私聊或战网昵称")
    M.battleOnly=false
    M.listOffset=0
    t.recent=time()
    if M.select(t.id,"whispers") then M.focusInput() end
end
function B.openFriend(person)
    local id=number(person.accountID)
    local info=account(id)
    local tag=info and label(info.battleTag)
    if not info or (person.tag and tag~=person.tag) or
        (not person.tag and (not person.token or label(info.accountName)~=person.token)) then
        unavailable("无法核对战网好友，请刷新通讯录")
        return
    end
    B.open(B.thread(id,nil,info))
end

function B.diagnostic(bus)
    local function registered(event)
        local ok=M.read(bus.IsEventRegistered,bus,"CHAT_MSG_BN_WHISPER"..event)
        return ok==true and "已监听" or ok==false and "未监听" or "未知"
    end
    local count,received,sent=0,0,0
    for _,t in pairs(M.db.threads) do
        if t.bn then
            count=count+1
            for _,m in ipairs(t.messages) do
                if m.isSelf then sent=sent+1 else received=received+1 end
            end
        end
    end
    local current=M.current()
    local state="未选择战网会话"
    if current and current.bn then
        state=B.target(current) and "当前战网账号已核实" or "当前会话只读，账号尚未核实"
    end
    M.popup("diag",{
        "战网私聊  ·  收"..registered("").."  发"..registered("_INFORM"),
        ("本次事件  ·  收 %d  发 %d"):format(B.incoming,B.outgoing),
        ("本次接入  ·  收 %d  发 %d"):format(M.counters.BN_WHISPER or 0,M.counters.BN_WHISPER_INFORM or 0),
        ("受限 %d  ·  其他跳过 %d"):format(B.restricted,B.skipped),
        ("已存 %d 个会话  ·  收 %d  发 %d"):format(count,received,sent),
        state,
        "战网发送  ·  "..(B.lastSubmit or "尚未使用插件发送"),
    })
end

function B.contact(t)
    local kind,id=B.target(t)
    if not kind then return nil,id end
    local match
    for _,p in pairs(M.bnetList(true)) do
        if p.accountID==id and not p.locked then
            if match then return nil,"请在战网好友里选择具体角色" end
            match=p
        end
    end
    if not match then return nil,"好友当前没有可邀请的角色" end
    return {name=match.name,friend=match}
end
function B.menu(t)
    local contact,reason=B.contact(t)
    if not contact then M.ui.status:SetText(reason) return end
    M.playerMenu(contact)
end
function B.forget(t)
    live[t]=nil
    for id,key in pairs(sessions) do
        if key==t.id then sessions[id]=nil end
    end
end
function B.disconnect()
    sessions={}
    live=setmetatable({},{__mode="k"})
end
