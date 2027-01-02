-- 文件职责：职业提醒与通用文字提醒两个设置页；共享中心文字样式/位置入口。
-- 边界：按客户端能力装配；配置沿用旧namespace，运行资源由新版Runtime管理。
local _, ns = ...
if not ns.Build.HasModule("ClassReminders") then return end
local Settings = {}

local function CanEdit(module)
    return not module.adapter:IsInCombat()
end

local function PageSwitch(module, key)
    return {
        GetState = function(out)
            out.available, out.mutable = true, not module.adapter:IsInCombat()
            out.enabled = module.db.profile[key] ~= false
            out.active = module:IsEnabled() and out.enabled
            out.pending = false
            out.reason = not out.mutable and "战斗结束后可更改。" or nil
            return out
        end,
        SetEnabled = function(value) return module:SetPageEnabled(key, value) end,
    }
end

local function ShareSupportsFeast(adapter)
    return type(adapter.SupportsFeast) == "function" and adapter:SupportsFeast() == true
end

local function RegisterRestoreDefaults(page, module, key, title)
    local footer = page.footer or page:FooterActions()
    footer:Button("restoreDefaults", {
        action = "restoreDefaults", text = "恢复默认",
        getEnabled = function() return CanEdit(module) end,
        onAction = function()
            page:ShowTextDialog({
                title = "恢复" .. title .. "默认设置", confirmLabel = "恢复默认",
                description = "恢复本页默认设置？",
                value = "确认后恢复本页默认提醒开关，不影响共享文字样式和位置。", onConfirm = function()
                    if not module:RestorePageDefaults(key) then return false end
                    page:Refresh("defaults")
                    return true
                end,
            })
        end,
    })
end

local function AddArmorOptions(row, module, key, members)
    local rows = {}
    for _, member in ipairs(members) do
        local id = member.id
        local name = module.adapter:GetSpellName(id) or member.label
        local icon = module.adapter:GetTexture(id) or 134400
        rows[#rows + 1] = {
            kind = "checkbox", key = tostring(id), text = "|T" .. icon .. ":16:16:0:0:64:64:5:59:5:59|t " .. name,
            getValue = function() return module:IsArmorSpellEnabled(id) end,
            getEnabled = function() return CanEdit(module) end,
            onChange = function(control, value)
                if not module:SetArmorSpellEnabled(id, value) then
                    control:SetValue(module:IsArmorSpellEnabled(id), true)
                end
            end,
        }
    end
    row:Popover(key .. "Spells", {attachTo = key, title = "护甲法术", rows = rows,
        tooltip = "设置护甲提醒法术"})
end

local weaponWarningOptions = {
    poison = {title = "毒药提醒", tooltip = "设置毒药提醒"},
    shamanWeapon = {title = "武器附魔", tooltip = "设置萨满武器附魔提醒"},
}
local warningMinutes = {[0] = "到期才提醒", [1] = "剩 1 分钟", [2] = "剩 2 分钟", [3] = "剩 3 分钟", [5] = "剩 5 分钟"}
local warningOrder = {0, 1, 2, 3, 5}

local function AddInfiniteOptions(row, module, key)
    local function Option(kind, option, text)
        return {
            kind = kind, key = option, text = text,
            getValue = function() return module.db.profile[option] end,
            getEnabled = function() return CanEdit(module) and module.db.profile[key] == true end,
            onChange = function(control, value)
                local ok = module:SetSetting(option, value)
                if not ok then control:SetValue(module.db.profile[option], true) end
                return ok
            end,
        }
    end
    if key == "importantAuras" then
        local rows = {}
        local function Monitor(option, label, spellID)
            local icon = module.adapter:GetTexture(spellID) or 134400
            local entry = Option("checkbox", option, "|T" .. icon .. ":18:18:0:0:64:64:5:59:5:59|t " .. label)
            entry.compact = true
            rows[#rows + 1] = entry
            return entry
        end
        local function RefreshOnChange(entry)
            local change = entry.onChange
            entry.onChange = function(control, value)
                if not change(control, value) then return false end
                control.settingsPopoverOwner:Refresh()
                return true
            end
        end
        if module.isMage then
            RefreshOnChange(Monitor("arcaneBlast", "奥冲层数", 400573))
            Monitor("flamestrike", "烈焰风暴", 10216).tooltip = "成功施放后显示 8 秒倒计时，再次施放会重新计时。奥冲显示时排在它后面，否则排在首位。"
        end
        for _, group in ipairs(module.burstGroups) do
            local entry = Monitor(group.key, group.label, group.icon)
            if group.key == "garrote" then entry.tooltip = "只显示你施加在当前目标上的锁喉，切换目标时同步更新。" end
            if group.key == "burstPotion" then entry.tooltip = "法术爆破、狂乱和屠兽药水" end
        end
        local function FullRow(kind, option, text)
            local entry = Option(kind, option, text)
            entry.fullRow = true
            rows[#rows + 1] = entry
            return entry
        end
        local tank = FullRow("checkbox", "armorTankOnly", "灵感、先祖坚韧仅坦克显示")
        tank.compact = true
        tank.tooltip = "优先使用队伍职责，未分配时按当前天赋判断。关闭后所有职责都可显示这两项。"
        if module.isMage then
            local mode = FullRow("dropdown", "blastHighlightMode", "奥冲剩余时间高亮")
            mode.options = {fixed = "手动设置", smart = "智能匹配读条", off = "关闭高亮"}
            mode.order = {"fixed", "smart", "off"}
            mode.getVisible = function() return module.db.profile.arcaneBlast end
            mode.getEnabled = function()
                return CanEdit(module) and module.db.profile.importantAuras and module.db.profile.arcaneBlast
            end
            RefreshOnChange(mode)
            local seconds = FullRow("slider", "blastHighlightSeconds", "低于几秒")
            seconds.min, seconds.max, seconds.step, seconds.valueSuffix = 0.1, 5, 0.01, " 秒"
            seconds.sliderValueWidth = 84
            seconds.getVisible = function()
                return mode.getVisible() and module.db.profile.blastHighlightMode == "fixed"
            end
            seconds.getEnabled = function() return mode.getEnabled() and seconds.getVisible() end
        end
        local size = FullRow("slider", "auraIconSize", "图标大小")
        size.min, size.max, size.step = 16, 80, 1
        size.tooltip = "默认 40。输入 /rsm 解锁后可边调整边预览，未启用的图标不会占位。"
        local columns = FullRow("slider", "auraColumns", "每行图标数")
        columns.min, columns.max, columns.step = 1, 8, 1
        columns.tooltip = "默认每行 5 个，包含奥冲或锁喉。图标从当前位置向右排列。"
        local direction = FullRow("dropdown", "auraRowDirection", "换行方向")
        direction.options = {UP = "向上（默认）", DOWN = "向下"}
        direction.order = {"UP", "DOWN"}
        local strata = FullRow("dropdown", "blastFrameStrata", "显示层级")
        strata.options = {LOW = "低", MEDIUM = "中", HIGH = "高（默认）", DIALOG = "对话框",
            FULLSCREEN = "全屏", FULLSCREEN_DIALOG = "全屏对话框"}
        strata.order = {"LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG"}
        local level = FullRow("slider", "blastFrameLevel", "同层顺序")
        level.min, level.max, level.step = 1, 100, 1
        level.tooltip = "显示层级相同时，数字越大越靠前。默认 20。"
        row:Popover("importantAuraOptions", {
            attachTo = key, title = "重要光环", columns = 2, preset = "iconChoices", rows = rows,
            tooltip = "从当前位置向右排列，满行后默认向上换行，空位自动补齐。",
            getTitle = function()
                local p = module.db.profile
                if not module.isMage or not p.arcaneBlast or p.blastHighlightMode ~= "smart" then return "重要光环" end
                local cast = module:BlastCastSeconds()
                if cast then return string.format("重要光环（奥冲读条约 %.3f 秒）", cast) end
                return string.format("重要光环（急速未知，使用 %.2f 秒）", p.blastHighlightSeconds)
            end,
        })
    elseif key == "food" then
        local duration = Option("dropdown", "foodDuration", "提示时长")
        duration.options, duration.order = {[3] = "3 秒", [5] = "5 秒", [10] = "10 秒", [0] = "常驻"}, {3, 5, 10, 0}
        row:Popover("foodOptions", {attachTo = key, title = "食物提醒", tooltip = "设置食物提醒", rows = {
            duration, Option("checkbox", "foodOwnedOnly", "仅背包有属性食物时才提醒"),
        }})
    elseif weaponWarningOptions[key] then
        local config = weaponWarningOptions[key]
        local warning = Option("dropdown", key .. "WarnMinutes", "提前提醒")
        warning.options, warning.order = warningMinutes, warningOrder
        row:Popover(key .. "Options", {
            attachTo = key, title = config.title, tooltip = config.tooltip, rows = {
                Option("checkbox", key .. "Main", "检查主手"),
                Option("checkbox", key .. "Off", "检查副手"),
                warning,
            },
        })
    end
end

local function BuildClassPage(context, module)
    if context.classReminderPage then
        context.classReminderPage:Refresh("show")
        return context.classReminderPage
    end
    local page = assert(ns.UI:CreateSettingsPage(context, { id = "classreminders" }))
    context.classReminderPage = page
    local shared = ns.CenterTextSettings.Build(page, module.adapter, { includeMove = true })
    if shared then shared.RegisterResetPosition({ columns = 1 }) end
    RegisterRestoreDefaults(page, module, "classEnabled", "职业提醒")
    local groups = module.settingGroups or {{"职业提醒", module.adapter.settingOptions or {
        {"weapon", "主手附魔"}, {"beacon", "道标提醒"},
    }}}
    for _, group in ipairs(groups) do
        local row = page:Section(group[1]):QuadRow()
        for _, spec in ipairs(group[2]) do
            local key = spec[1]
            if key ~= "feast" then
                row:Checkbox(key, {
                    text = spec[2],
                    value = module.db.profile[key],
                    getValue = function() return module.db.profile[key] end,
                    getEnabled = function() return CanEdit(module) end,
                    onChange = function(control, value)
                        local ok = module:SetSetting(key, value)
                        if not ok then control:SetValue(module.db.profile[key], true) end
                        if ok and module.settingGroups and (key == "food" or key == "importantAuras" or weaponWarningOptions[key]) then
                            page:Refresh("reminder-options")
                        end
                        return ok
                    end,
                })
                if spec[3] then AddArmorOptions(row, module, key, spec[3]) end
                if module.settingGroups then AddInfiniteOptions(row, module, key) end
            end
        end
    end
    page:Finish()
    return page
end

local function BuildGeneralTextPage(context, module)
    if context.generalTextPage then
        context.generalTextPage:Refresh("show")
        return context.generalTextPage
    end
    local page = assert(ns.UI:CreateSettingsPage(context, { id = "general-text" }))
    context.generalTextPage = page
    local shared = ns.CenterTextSettings.Build(page, module.adapter, { includeMove = true })
    if shared then shared.RegisterResetPosition({ columns = 1 }) end
    RegisterRestoreDefaults(page, module, "generalEnabled", "通用文字提醒")
    local section = page:Section("通用文字提醒")
    section:QuadRow():Checkbox("feast", {
        text = "大餐提醒",
        tooltip = "队友放餐桌或大餐时在屏幕中央提醒。",
        value = module.db.profile.feast,
        getValue = function() return module.db.profile.feast end,
        getEnabled = function()
            return CanEdit(module) and ShareSupportsFeast(module.adapter)
        end,
        onChange = function(control, value)
            local ok = module:SetSetting("feast", value)
            if not ok then control:SetValue(module.db.profile.feast, true) end
            return ok
        end,
    })
    page:Finish()
    return page
end

function Settings:Refresh(context, module)
    if context and context.classReminderPage then
        context.classReminderPage:Refresh("show")
    end
    if context and context.generalTextPage then
        context.generalTextPage:Refresh("show")
    end
    return true
end

function Settings:Register(module)
    local classDefinition = {
        title = "职业提醒",
        group = "class",
        navigationOrder = 10,
        description = module.adapter.description or "骑士主手附魔与道标提醒。",
        searchKeywords = {
            "职业工具箱", "职业提醒", "Class", "奥术智慧", "霜甲术", "冰甲术", "魔甲术", "熔岩护甲", "护甲提醒",
            "主手附魔", "道标", "中心文字",
        },
        showInNavigation = true,
        navigationSwitch = PageSwitch(module, "classEnabled"),
        build = function(context) return BuildClassPage(context, module) end,
        onShow = function(context) Settings:Refresh(context, module) end,
        onRefresh = function(context) Settings:Refresh(context, module) end,
    }
    if module.settingGroups then
        local keywords = classDefinition.searchKeywords
        keywords[#keywords + 1] = "烈焰风暴"
        keywords[#keywords + 1] = "奥冲层数"
        keywords[#keywords + 1] = "奥术冲击"
        for _, keyword in ipairs({"重要光环", "图标大小", "每行图标数", "换行方向", "锁喉", "绞喉", "奥术强化", "能量灌注", "激活", "爆发药水", "真言术：盾",
            "灵感", "先祖坚韧", "先祖治疗", "法术爆破", "狂乱药水", "屠兽药水",
            "怒吼", "食物", "毒药", "武器附魔", "萨满", "风怒", "火舌", "冰封", "石化"}) do
            keywords[#keywords + 1] = keyword
        end
    end
    ns.ClassReminderPageDefinition = classDefinition

    local generalDefinition = {
        title = "通用文字提醒",
        group = "qol",
        navigationOrder = 90,
        description = "露露大餐等通用文字提醒，显示在共享中心文字组。",
        searchKeywords = { "通用文字提醒", "大餐", "大餐提醒", "中心文字", "体验优化" },
        showInNavigation = true,
        navigationSwitch = PageSwitch(module, "generalEnabled"),
        visible = function() return ShareSupportsFeast(module.adapter) end,
        build = function(context) return BuildGeneralTextPage(context, module) end,
        onShow = function(context) Settings:Refresh(context, module) end,
        onRefresh = function(context) Settings:Refresh(context, module) end,
    }
    ns.GeneralTextPageDefinition = generalDefinition

    local system = ns.UI and ns.UI.GetSystem and ns.UI:GetSystem()
    if not system then return false end
    self.classRegistered = system:RegisterPage("classreminders", classDefinition) and true or false
    self.generalRegistered = system:RegisterPage("general-text", generalDefinition) and true or false
    return self.classRegistered
end

ns.ClassReminderSettings = Settings
