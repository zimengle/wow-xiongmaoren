local _, ns = ...
if not ns.Build.HasModule("CombatLog") then return end

local Settings = {}
ns.CombatLogSettings = Settings
local API = ns.CombatLogAdapter
local scopes = API.mythic and { "Raid", "Party", "Mythic" } or { "Raid", "Party" }
local names = { Raid = "团本", Party = "5人本", Mythic = "大秘境（M+）" }
local labels = {
    missing = "|cffff6060● 未安装|r", unloaded = "|cffff6060● 未加载|r",
    unavailable = "|cffff6060● 不可用|r",
    [false] = "|cffff6060● 关|r", [true] = "|cff00e340● 开|r",
}
local tips = {
    missing = "未安装 Transcriptor，安装后才能记录技能。",
    unloaded = "未加载 Transcriptor，请在插件列表中启用 Transcriptor。",
    unavailable = "Transcriptor 接口不可用，请检查插件版本。",
}

function Settings:Confirm(module, request)
    if not StaticPopupDialogs or not StaticPopup_Show then return end
    local key = "RURUTIASUITE_LOG_" .. request.channel.prefix
    request.dialog = key
    local other = request.other
    StaticPopupDialogs[key] = {
        text = other .. " 已开启" .. request.channel.title .. "自动记录。两边同时控制可能提前停录。\n\n使用 RS 会关闭 " .. other .. " 的这项自动记录，其他设置不变。",
        button1 = "使用 RS", button2 = other == "MRT 和 Elles" and "保留原设置" or "保留 " .. other,
        timeout = 0, whileDead = true, hideOnEscape = false,
        OnAccept = function(_, data) module:Choose(data, true) end,
        OnCancel = function(_, data) module:Choose(data, false) end,
    }
    return StaticPopup_Show(key, nil, nil, request)
end

local function AddGroup(page, module, channel, title)
    local section = page:Section(title, { textToken = "color.text.normal" })
    local switches = section:QuadRow({ preserveColumns = true })
    switches:Checkbox(channel.prefix.."Auto", {
        text = "自动记录", tooltip = "默认勾选团本。关闭自动记录时也能调整副本范围。",
        onChange = function(_, value) module:ToggleAutoLogging(channel, value) end,
    })
    switches:Checkbox(channel.prefix.."Boss", {
        text = "仅首领战", tooltip = "开启后只录首领战，关闭后记录副本全程。",
        onChange = function(_, value) module:SetOption(channel.prefix.."Boss", value) end,
    })
    if channel == module.log then
        switches:Checkbox("advancedCombatLogging", {
            text = "开启高级战斗日志", tooltip = "与游戏系统设置同步。",
            onChange = function(_, value) module:SetAdvanced(value) end,
        })
        switches:Checkbox("notify", {
            text = "聊天提示", tooltip = "RS 开始或停止记录时，在聊天窗口显示提示。",
            onChange = function(_, value) module:SetOption("notify", value) end,
        })
    else
        switches:Checkbox("prePull", {
            text = "提前5秒录制", tooltip = "仅首领战生效。收到开怪倒数后，提前5秒开始记录技能。",
            onChange = function(_, value) module:SetOption("prePull", value) end,
        })
    end
    local row = section:QuadRow({ preserveColumns = true })
    for _, suffix in ipairs(scopes) do
        local key = channel.prefix .. suffix
        row:Checkbox(key, {
            text = names[suffix],
            onChange = function(_, value) module:SetOption(key, value) end,
        })
    end
    local header = section.header
    header.options.tooltipTitle = ""
    header:SetOnEnter(function() end)
    header:SetOnLeave(function() end)
    return { header = header, title = title, channel = channel, row = row }
end

function Settings:Refresh(page, module)
    if not page then return end
    local enabled = module:IsEnabled() or module:GetState() == "enabling"
    local advanced = ns.CombatLogAdapter.GetAdvanced()
    local toggle = page:GetControl("advancedCombatLogging")
    toggle:SetValue(advanced == true, true)
    toggle:SetEnabled(enabled and advanced ~= nil)
    local p = module.db.profile
    page:GetControl("notify"):SetValue(p.notify, true)
    page:GetControl("notify"):SetEnabled(enabled)
    page:GetControl("prePull"):SetValue(p.prePull, true)
    for _, group in ipairs(page.logGroups) do
        local channel, header = group.channel, group.header
        local state = channel.status()
        local ready = enabled and (state == "idle" or state == "recording")
        local active, other
        if ready then active, other = module:IsAutoLogging(channel) end
        local note = other and "    " .. other .. " 自动记录|cff00e340开|r" or ""
        local request = module.request
        local pending = request and request.channel == channel and not request.shown
        local auto = page:GetControl(channel.prefix.."Auto")
        auto:SetValue(active == true, true)
        auto:SetEnabled(ready)
        local boss = page:GetControl(channel.prefix.."Boss")
        boss:SetValue(p[channel.prefix.."Boss"], true)
        boss:SetEnabled(ready)
        local scope = p[channel.prefix.."BossScope"]
        if scope and names[scope] and p[channel.prefix..scope] then
            note = note .. "    " .. names[scope] .. "仅首领战"
        end
        if pending then note = note .. "    等待选择" end
        if ready and channel.wait then note = note .. "    等待接管" end
        local status = channel == module.tr and labels[state] or labels[active == true]
        header:SetText(group.title .. "   " .. status .. note)
        if channel == module.tr then
            page:GetControl("prePull"):SetEnabled(ready and (p.trBoss or scope ~= nil))
        end
        header.options.tooltip = channel == module.tr and tips[state] or nil
        header.frame:EnableMouse(header.options.tooltip ~= nil)
        group.row.component.frame:SetAlpha(ready and 1 or 0.45)
        for _, suffix in ipairs(scopes) do
            local key = channel.prefix .. suffix
            local control = page:GetControl(key)
            control:SetValue(p[key], true)
            control:SetEnabled(ready)
        end
    end
end

local function BuildPage(context, module)
    local page = assert(ns.UI:CreateSettingsPage(context, { id = "combat-log" }))
    context.logPage = page
    if page.logGroups then return page end
    page.logGroups = {
        AddGroup(page, module, module.log, "战斗日志（CombatLog）"),
        AddGroup(page, module, module.tr, "技能记录（Transcriptor）"),
    }
    page:FooterActions():Button("defaults", {
        action = "restoreDefaults", text = "恢复默认",
        onAction = function()
            if not module:IsEnabled() then return end
            page:ShowTextDialog({
                title = "恢复战斗日志默认设置", confirmLabel = "恢复默认",
                description = "恢复本模块默认设置？",
                value = "战斗日志只勾选团本，关闭自动记录，开启系统高级战斗日志和聊天提示。技能记录仅录团本首领战，倒数提前5秒开始。",
                onConfirm = function() module:ResetDefaults(); return true end,
            })
        end,
    })
    page:Finish()
    return page
end

function Settings:Register(module)
    ns.UI:GetSystem():RegisterPage("combat-log", {
        title = "战斗日志", description = "设置战斗日志和技能记录的自动开启方式。",
        group = "qol", navigationOrder = 20.5, showInNavigation = true,
        searchKeywords = { "自动记录", "CombatLog", "高级战斗日志", "TR", "Transcriptor", "技能记录", "首领战", "5人本", "五人本", "团本", "大秘境", "M+" },
        navigationSwitch = {
            GetState = function(out)
                out.available, out.mutable = true, true
                out.enabled = ns.Assembly:IsModuleEnabled("CombatLog")
                out.active, out.pending, out.reason = module:IsEnabled(), false, nil
                return out
            end,
            SetEnabled = function(value) return ns.Assembly:SetModuleEnabled("CombatLog", value == true) end,
        },
        build = function(context) return BuildPage(context, module) end,
        onShow = function(context) module:SetVisiblePage(context.logPage) end,
        onRefresh = function() module:RefreshSettings() end,
        onHide = function() module:SetVisiblePage(nil) end,
    })
end
