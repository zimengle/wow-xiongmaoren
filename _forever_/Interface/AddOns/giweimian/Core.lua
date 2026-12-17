local _, ns = ...
local locale = GetLocale()
local zh = locale == "zhCN" or locale == "zhTW"

function ns.L(cn, en)
    if zh or not en then return cn end
    return en
end

function ns.EnSafe(s)
    if zh or not s then return s end
    return (s:gsub("（", " ("):gsub("）", ")"):gsub("、", ", "):gsub("·", "-"):gsub("→", "->"):gsub("：", ": "))
end

function ns.Secret(value)
    return issecretvalue and issecretvalue(value) or false
end

function ns.Print(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff4de6e6giweimian|r  " .. tostring(text))
end

function ns.QuietToday(set)
    local today = date("%Y-%m-%d")
    if set ~= nil then
        ns.db.quietDay = set and today or nil
        if set then ns.Print(ns.L("今天不再弹出换层求助，明天自动恢复。", "Layer requests muted until tomorrow.")) end
    end
    return ns.db.quietDay == today
end
