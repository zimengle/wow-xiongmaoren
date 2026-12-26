local _,M=...
local S={}
M.Sound=S
local options={
    {"Lime","青柠双音"},{"Drop","水滴"},{"Chime","风铃"},{"Wood","木音"},{"Game","游戏轻点"},
}
local labels={}
for _,v in ipairs(options) do labels[v[1]]=v[2] end

function S:init(d)
    if d.ringMode==nil then d.ringMode="all"
    elseif d.ringMode~="direct" and d.ringMode~="all" then d.ringMode="off" end
    if not labels[d.ringtone] then d.ringtone="Chime" end
    local n=d.ringVolume
    if type(n)~="number" or n<50 or n>250 or n%50~=0 then d.ringVolume=250 end
end

local function play(key)
    if not labels[key] then return false end
    local ok,played
    if key=="Game" then
        ok,played=pcall(PlaySound,SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856,"SFX")
    else
        -- Pre-render the levels. Never change the shared SFX mixer or stack copies.
        local level=M.db.overlay.ringVolume
        local suffix=level==100 and "" or tostring(level)
        ok,played=pcall(PlaySoundFile,"Interface\\AddOns\\"..M.addon.."\\"..key..suffix..".mp3","SFX")
    end
    return ok and M.clean(played)==true
end

-- Only live messages already accepted by the notification rules reach here.
-- Allow a private alert to break through a burst of guild notifications.
function S:notify(t,m)
    if t.kind=="SYSTEM" or m.system then return end
    local d=M.db.overlay
    local direct=t.kind=="WHISPER" or m.mention
    if d.ringMode=="off" or (d.ringMode=="direct" and not direct) then return end
    local now=GetTime()
    if self.last and now-self.last<2 and (not direct or self.lastDirect) then return end
    self.last,self.lastDirect=now,direct==true
    play(d.ringtone)
end

function S:settings(cell,adjust)
    local d=M.db.overlay
    local function mode(key)
        d.ringMode=key
        M.popup("sound")
    end
    cell(1,1,12,57,"关闭",function() mode("off") end,d.ringMode=="off")
    cell(1,2,73,121,"私聊和 @我",function() mode("direct") end,d.ringMode=="direct")
    cell(1,3,198,92,"全部通知",function() mode("all") end,d.ringMode=="all")
    local function preview(key)
        local label=labels[key]..(key=="Game" and "  ·  固定" or "  "..d.ringVolume.."%")
        M.ui.dialog.heading:SetText(play(key) and ("试听  ·  "..label) or "无法播放，请检查游戏音效")
    end
    if not d.enabled then M.ui.dialog.heading:SetText("提示铃声  ·  通知已关闭") end
    if d.ringtone=="Game" then
        cell(2,1,12,278,"游戏轻点音量固定，选下方自制铃声可调")
    else
        adjust(2,"铃声音量   "..d.ringVolume.."%",function(delta)
            d.ringVolume=M.clamp(d.ringVolume+50*delta,50,250)
            M.popup("sound")
            preview(d.ringtone)
        end)
    end
    for i,opt in ipairs(options) do
        local key,name=opt[1],opt[2]
        local current=d.ringtone==key
        local game=key=="Game"
        cell(i+2,1,12,game and 126 or 197,(current and "已选  ·  " or "")..name,function()
            d.ringtone=key
            mode(d.ringMode=="off" and "direct" or d.ringMode)
        end,current and d.ringMode~="off")
        cell(i+2,2,game and 142 or 213,game and 56 or 77,"试听",function() preview(key) end)
    end
    cell(7,3,202,88,"返回设置",function() M.popup("settings") end)
end
