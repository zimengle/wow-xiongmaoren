-- Personal events and read-only meter snapshots have independent lifetimes.
local _,M=...
local A=M.Activity
local E=A.events
local C={countOnAccept={UNIT_COMBAT=true,COMBAT_TEXT_UPDATE=true,UNIT_SPELLCAST_SUCCEEDED=true}}
M.Combat=C
local function valid(v)
    v=M.clean(v)
    if type(v)=="number" and v>0 and v<1e15 then return v end
end
local allowed={["施法"]=true,["战斗"]=true,["首领"]=true,["受击"]=true,["治疗"]=true}
function C.restore(db)
    local rows={}
    local saved=type(db.combatHistory)=="table" and db.combatHistory or {}
    for i=math.max(1,#saved-149),#saved do
        local m=saved[i]
        if type(m)=="table" and allowed[m.tag] and type(m.message)=="string" and #m.message<=4096
            and valid(m.timestamp) and m.timestamp<=time()+60 then
            rows[#rows+1]={seq=#rows+1,tag=m.tag,message=m.message,timestamp=m.timestamp,
                noticeKey=m.noticeKey==m.tag and m.tag or nil}
        end
    end
    db.combatHistory,A.lists.combat=rows,rows
end

-- Match each mirrored floating-text event once. Equal consecutive hits from
-- the same source remain separate, even when they happen on the same frame.
local recent={}
function C.duplicate(origin,action,amount)
    local now=GetTime()
    for i=#recent,1,-1 do
        local v=recent[i]
        if now-v.at>.15 then table.remove(recent,i)
        elseif v.origin~=origin and v.action==action and v.amount==amount then
            table.remove(recent,i)
            return true
        end
    end
    if #recent>=32 then table.remove(recent,1) end
    recent[#recent+1]={at=now,origin=origin,action=action,amount=amount}
end

local floating={DAMAGE="WOUND",SPELL_DAMAGE="WOUND",DAMAGE_SHIELD="WOUND",DAMAGE_CRIT="WOUND",
    SPELL_DAMAGE_CRIT="WOUND",HEAL="HEAL",PERIODIC_HEAL="HEAL",HEAL_CRIT="HEAL",PERIODIC_HEAL_CRIT="HEAL"}
function E.COMBAT_TEXT_UPDATE(kind)
    kind=M.clean(kind)
    local action=floating[kind]
    if not action or not C_CombatText then return end
    local unit=M.read(C_CombatText.GetActiveUnit)
    if unit and unit~="player" then return end
    local first,second=M.read(C_CombatText.GetCurrentEventInfo)
    local n=first
    if action=="HEAL" then n=second end
    if valid(n) or action=="HEAL" and n==0 then
        A.hit("COMBAT_TEXT_UPDATE",action,kind:find("CRIT") and "CRITICAL",n)
    end
end

local function spell(id)
    local text=M.read(C_Spell and C_Spell.GetSpellLink or GetSpellLink,id)
    if type(text)~="string" or text=="" then text=M.read(C_Spell and C_Spell.GetSpellName or GetSpellInfo,id) end
    if type(text)=="string" and text~="" then return text end
    return "技能 #"..id
end
local trade
function E.UNIT_SPELLCAST_START(unit,cast)
    if M.clean(unit)~="player" then return end
    trade=nil
    if not UnitCastingInfo then return end
    local ok,_,_,_,_,_,craft=pcall(UnitCastingInfo,"player")
    if ok and M.clean(craft)==true then trade=M.clean(cast) end
end
function E.UNIT_SPELLCAST_SUCCEEDED(unit,cast,id)
    if M.clean(unit)~="player" or not valid(id) or trade and trade==M.clean(cast) then return end
    A.track("UNIT_SPELLCAST_SUCCEEDED")
    A.recordCombat("施法","你使用了 "..spell(id))
end

-- Only include a source identified as this character. Never substitute
-- the group amount, assume the first source, or combine different fights.
local metrics={{"DamageDone",0,"造成伤害","输出"},{"DamageTaken",7,"受到伤害","受击"},{"HealingDone",2,"造成治疗","治疗"}}
local function session(dm,id,detail)
    local current=Enum and Enum.DamageMeterSessionType and Enum.DamageMeterSessionType.Current or 1
    local totals,rows,personal={},{},{}
    local function push(tag,text) rows[#rows+1]={seq=#rows+1,tag=tag,message=text} end
    for _,spec in ipairs(metrics) do
        local k=Enum and Enum.DamageMeterType and Enum.DamageMeterType[spec[1]] or spec[2]
        local data=M.read(id and dm.GetCombatSessionFromID or (not id and dm.GetCombatSessionFromType),id or current,k)
        local sources=data and M.clean(data.combatSources)
        if type(sources)=="table" then
            for _,entry in ipairs(sources) do
                local src=M.clean(entry)
                local guid=src and M.clean(src.sourceGUID)
                if src and (M.clean(src.isLocalPlayer)==true or guid and guid==M.playerGUID) then
                    local amount=valid(src.totalAmount)
                    if amount then
                        totals[#totals+1]=spec[3].." "..math.floor(amount)
                        personal[spec[4]]=totals[#totals]
                        if detail and (guid or M.playerGUID) then
                            local fn=id and dm.GetCombatSessionSourceFromID or (not id and dm.GetCombatSessionSourceFromType)
                            local result=M.read(fn,id or current,k,guid or M.playerGUID)
                            local list=result and M.clean(result.combatSpells)
                            local values={}
                            if type(list)=="table" then
                                for _,item in ipairs(list) do
                                    local v=M.clean(item)
                                    if v and valid(v.spellID) and valid(v.totalAmount) then
                                        values[#values+1]={id=v.spellID,n=v.totalAmount}
                                    end
                                end
                            end
                            table.sort(values,function(a,b) return a.n>b.n end)
                            for i=math.min(8,#values),1,-1 do
                                push(spec[4],spell(values[i].id).."   "..math.floor(values[i].n))
                            end
                        end
                    end
                    break
                end
            end
        end
    end
    if #totals>0 then
        push("统计",(id and "上次" or "当前").."  ·  "..table.concat(totals,"   "))
        rows[#rows].personal=personal
        rows[#rows].summary=id and "上次合计" or "当前合计"
    end
    return rows
end
local function meter(detail)
    local dm=C_DamageMeter
    if not dm or M.read(dm.IsDamageMeterAvailable)==false then return {} end
    local rows=session(dm,nil,detail)
    if #rows>0 or M.read(InCombatLockdown) then return rows end
    local sessions=M.read(dm.GetAvailableCombatSessions)
    local latest
    if type(sessions)=="table" then
        for _,item in ipairs(sessions) do
            local s=M.clean(item)
            local id=s and valid(s.sessionID)
            if id and (not latest or id>latest) then latest=id end
        end
    end
    return latest and session(dm,latest,detail) or {}
end
function C.meter(detail)
    local ok,rows=pcall(meter,detail)
    if ok then return rows end
    return {}
end

local function safeLog()
    return C_CombatLog and not M.read(InCombatLockdown) and
        M.read(C_CombatLog.IsCombatLogRestricted)==false
end
-- Bracket the native filter stream like the stock combat tab. Do not change
-- filter selections, chat-frame visibility, file logging, or clear any lines.
local owned
function C.release()
    if not owned or not safeLog() then return end
    if not M.read(owned.IsVisible,owned) and M.read(C_CombatLog.AreFilteredEventsEnabled)~=false then
        pcall(C_CombatLog.SetFilteredEventsEnabled,false)
        if M.read(C_CombatLog.AreFilteredEventsEnabled)==true then return end
    end
    owned=nil
end
-- Listen to the verified log's redraws only. Do not read hook arguments.
-- Late backfill, falls and periodic healing can arrive without a meter event.
local observed={}
local function onNativeChange()
    local h=M.NoticeHistory
    if h.simple or h.kind=="native" then C.changed() end
end
local function requestNative()
    local f=A.nativeFrame()
    if not f then return end
    if hooksecurefunc and not observed[f] then
        observed[f]=true
        for _,key in ipairs({"AddMessage","BackFillMessage","Clear"}) do
            if type(f[key])=="function" then pcall(hooksecurefunc,f,key,onNativeChange) end
        end
    end
    if not safeLog() or not C_CombatLog.RefilterEntries then return end
    local log=C_CombatLog
    if M.read(log.AreFilteredEventsEnabled)==false and M.read(f.IsVisible,f)==false
        and pcall(log.SetFilteredEventsEnabled,true) and M.read(log.AreFilteredEventsEnabled)==true then owned=f end
    if M.read(log.AreFilteredEventsEnabled)==true and (M.read(f.GetNumMessages,f) or 0)==0 then
        pcall(log.RefilterEntries)
    end
end

function C.snapshot(h,manual)
    h.reason,h.source=nil,nil
    if h.simple then
        if manual then requestNative() end
        M.CombatView:update(manual)
    elseif h.kind=="native" then
        if manual then requestNative() end
        local rows,why=A.native()
        if #rows>0 then h.snapshot,h.source=rows,"原生文字" return end
        rows=C.meter(true)
        if #rows>0 then h.snapshot,h.source=rows,"原生统计 · 本人" return end
        h.snapshot,h.reason={},why
        if #A.lists.combat>0 then
            h.snapshot,h.source,h.reason=A.lists.combat,"原生无文字 · 本人事件",nil
        end
    elseif h.kind=="combat" then
        local log=A.lists.combat
        local stats=C.meter(false)
        if #stats>0 then
            local combined={}
            for i,m in ipairs(log) do combined[i]=m end
            combined[#combined+1]=stats[1]
            h.snapshot=combined
        elseif #log==0 then
            h.snapshot=A.native()
        else h.snapshot=log end
    end
end
local function watching()
    local h=M.NoticeHistory
    if (h.kind=="native" or h.kind=="combat") and h.frame:IsVisible() then return h end
end
local pending
function C.changed()
    if pending or not watching() then return end
    pending=true
    C_Timer.After(.25,function()
        pending=nil
        local h=watching()
        if h then C.snapshot(h) h:render() end
    end)
end
function C.transition(entered)
    if entered then return end
    local h=watching()
    if h and (h.simple or h.kind=="native") then requestNative() else C.release() end
    if h then C_Timer.After(.65,C.changed) end
end
E.DAMAGE_METER_CURRENT_SESSION_UPDATED=C.changed
E.DAMAGE_METER_COMBAT_SESSION_UPDATED=C.changed
E.DAMAGE_METER_RESET=C.changed
E.PLAYER_LOGOUT=C.release

function C.diagnostic()
    if M.db.hidden or M.compact then M.expand() end
    local function status(name)
        return A.registered[name] and tostring(A.counts[name] or 0) or "不支持"
    end
    local log=A.native()
    M.popup("diag",{"本人记录 "..#A.lists.combat.."  ·  筛选 "..(M.db.combatTag or "全部"),
        "进战 "..status("PLAYER_REGEN_DISABLED").."  ·  脱战 "..status("PLAYER_REGEN_ENABLED"),
        "本人成功施法  "..status("UNIT_SPELLCAST_SUCCEEDED"),
        "受击与治疗  "..status("UNIT_COMBAT").."  ·  浮字 "..status("COMBAT_TEXT_UPDATE"),
        A.nativeFrame() and "原生可读文字  "..#log.." 行" or "未找到原生战斗页",
        "本人统计  "..(#C.meter(false)>0 and "有数据" or C_DamageMeter and "暂无可读数值" or "接口不可用"),
        "战斗记录限制  "..(M.read(C_CombatLog and C_CombatLog.IsCombatLogRestricted)==true and "是" or safeLog() and "否" or "未知")})
end
