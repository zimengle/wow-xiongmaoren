local _, ns = ...
local adapter = ns.ExtraToolsAdapter
if not adapter then return end

local Data = ns.ExtraToolsData
local PTRFeedback = ns.ExtraToolsPTRFeedback
-- 保留两套旧主界面共同使用的稳定 key；同一页只注册一次，避免别名页重复建 Frame。
local Settings = { pageId = "extratools", registered = false }
local SettingsBuilder = ns.UI and ns.UI.SettingsBuilder

local function SetRootBoolean(module, key, value)
    return module:SetBoolean(nil, key, value)
end

local function SetSectionBoolean(module, section, key, value)
    return module:SetBoolean(section, key, value)
end

local function AddModuleStatus(page, module)
    page:Section(""):Row():Label("extraToolsModuleStatus", {
        text = "本页 RS 功能已停用，重新开启后恢复原有选择。外部插件仍由自身设置控制。",
        getVisible = function() return not module:IsEnabled() end,
        wordWrap = true, labelFill = true, textToken = "color.text.muted",
    })
end

local function GetFastLootTooltip(module)
    local text = "本次自动拾取时更快捡完物品（只管拾取速度，不控制是否开启自动拾取）；"
        .. "开启时自动接管并关闭 EllesmereUI、北极星的同类快速拾取，保留游戏原有的修饰键切换。"
        .. "背包满、锁定或需要确认的物品仍由原生界面处理。"
    local status = module:GetFastLootStatus()
    if status.reason == "unsupported" then
        return text .. "|n|cffff5555当前游戏版本暂不支持快速拾取。|r"
    end
    if status.reason == "conflict" then
        return text .. "|n|cffffaa00" .. tostring(status.message or "") .. "|r"
    end
    return text
end

local function BuildFastLootCheckbox(row, page, module)
    if not module:IsFastLootAvailable() then return end
    row:Checkbox("fastLoot", {
        text = "快速拾取",
        value = module:GetProfile().fastLoot,
        getValue = function() return module:GetProfile().fastLoot end,
        getEnabled = function() return module:IsFastLootAvailable() end,
        getVisible = function() return module:IsFastLootAvailable() end,
        tooltip = function() return GetFastLootTooltip(module) end,
        onChange = function(_, value)
            module:SetBoolean(nil, "fastLoot", value)
            if page then page:Refresh("fast-loot") end
        end,
    })
end

local function GetAutoRepairTooltip(module)
    local text = "打开可修理商人时自动修理装备，默认开启。"
        .. "当 EllesmereUI、北极星、NDui 或 ElvUI 开启自动修理时，RS 自动避让。"
    local owner = type(module.GetAutoRepairOwner) == "function" and module:GetAutoRepairOwner() or nil
    if owner then
        return text .. "|n|cffffaa00当前已由 " .. tostring(owner.label or owner.id) .. " 接管自动修理，RS 自动避让。|r"
    end
    return text
end

local function BuildQuestAutomation(container, page, module)
    AddModuleStatus(container, module)
    local convenienceSection = container:Section("便捷功能")
    local convenience = convenienceSection:QuadRow()
    convenience:Checkbox("autoSellJunk", {
        text = "自动出售垃圾",
        value = module:GetProfile().autoSellJunk,
        getValue = function() return module:GetProfile().autoSellJunk end,
        getEnabled = function()
            return module.adapter:CanSellJunk()
        end,
        tooltip = module.adapter.buildId == "classic-infinite" and "打开商人时自动出售有售价的灰色垃圾，默认开启。Elles 或 NDui 接管自动售卖时，RS 会让位。"
                or "打开商人时自动出售灰色垃圾，默认开启；需要客户端支持一键出售垃圾。",
        onChange = function(_, value) module:SetBoolean(nil, "autoSellJunk", value) end,
    })
    convenience:Checkbox("autoRepair", {
        text = "自动修理",
        value = module:GetProfile().autoRepair,
        getValue = function() return module:GetProfile().autoRepair end,
        getEnabled = function()
            return type(module.adapter.CanAutoRepair) == "function" and module.adapter:CanAutoRepair()
        end,
        tooltip = function() return GetAutoRepairTooltip(module) end,
        onChange = function(_, value)
            module:SetBoolean(nil, "autoRepair", value)
            page:Refresh("auto-repair")
        end,
    })
    convenience:Checkbox("autoRepairGuild", {
        text = "公会资金修理",
        value = module:GetProfile().autoRepairGuild,
        getValue = function() return module:GetProfile().autoRepairGuild end,
        getEnabled = function()
            return type(module.adapter.CanAutoRepair) == "function" and module.adapter:CanAutoRepair()
                and module:GetProfile().autoRepair == true
        end,
        tooltip = "在有权限的公会内优先使用公会银行资金修理，不足部分由个人金币补齐；无权限时自动使用个人金币。",
        onChange = function(_, value) module:SetBoolean(nil, "autoRepairGuild", value) end,
    })
    if type(module.CanControlSystemAutoLoot) == "function" and module:CanControlSystemAutoLoot() then
        convenience:Checkbox("systemAutoLoot", {
            text = "自动拾取",
            value = module:GetSystemAutoLoot(),
            getValue = function() return module:GetSystemAutoLoot() end,
            getEnabled = function() return module:CanControlSystemAutoLoot() end,
            tooltip = function() return module:GetAutoLootTooltip() end,
            onChange = function(control, value)
                module:SetSystemAutoLoot(value)
                if control then control:SetValue(module:GetSystemAutoLoot(), true) end
                page:Refresh("system-auto-loot")
            end,
        })
    end
    BuildFastLootCheckbox(convenience, page, module)
    if module.adapter.buildId == "classic-infinite" then
        convenienceSection:Row():Checkbox("autoConfirmOwnEnchant", {
            text = "自动确认附魔",
            getValue = function() return module:GetProfile().autoConfirmOwnEnchant == true end,
            tooltip = "给自己装备覆盖附魔时自动确认弹窗（仅对自己生效，交易栏给他人附魔仍需手动确认）",
            onChange = function(_, value) module:SetBoolean(nil, "autoConfirmOwnEnchant", value) end,
        })
    end
    if type(module.GetActiveExternalAutoLootSources) == "function" or type(module.GetBypassingAutoLootSources) == "function" then
        local function HasAutoLootConflict()
            if module:GetSystemAutoLoot() then return false end
            if type(module.GetActiveExternalAutoLootSources) == "function" then
                return #module:GetActiveExternalAutoLootSources() > 0
            end
            return #module:GetBypassingAutoLootSources() > 0
        end
        convenienceSection:Row():Label("autoLootConflictNotice", {
            text = module:GetAutoLootConflictText(),
            getText = function() return module:GetAutoLootConflictText() end,
            getVisible = HasAutoLootConflict,
            wordWrap = true,
            labelFill = true,
        })
        convenienceSection:ActionRow():Button("disableExternalAutoLoot", {
            text = "关闭外部拾取",
            tooltip = "一键关闭已开启的第三方快速拾取（如 EllesmereUI、北极星）。",
            getVisible = HasAutoLootConflict,
            onAction = function()
                module:DisableBypassingAutoLootSources()
                page:Refresh("auto-loot-conflict")
            end,
        })
    end
    local quest = ns.QuestAutomation
    if quest then
        if not page.dryRun then quest.settingsPage = page end
        local section = container:Section("任务辅助")
        section:QuadRow():Checkbox("questAutomation", {
            text = "RS自动交接",
            value = quest.db.profile.enabled == true,
            getValue = function() return quest.db.profile.enabled == true end,
            getEnabled = function() return quest.runtimeActive == true end,
            tooltip = "控制RS自身的自动接取与交付，默认关闭。第三方界面接管时RS暂停，按住Shift临时跳过。",
            onChange = function(_, value) quest:SetNativeAutomationEnabled(value); page:Refresh("quest-automation") end,
        })
        local actions = section:QuadRow()
        for _, option in ipairs({ { "autoTurnIn", "自动交任务" }, { "autoAccept", "自动接任务" } }) do
            local key, label = option[1], option[2]
            actions:Checkbox("questAutomation_" .. key, {
                text = label,
                value = quest:GetAutomationState()[key] == true,
                getValue = function() return quest:GetAutomationState()[key] == true end,
                getEnabled = function() return quest:GetAutomationState().owner == "native" end,
                tooltip = "总开关开启时生效；关闭总开关会保留此项选择。",
                onChange = function(_, value) quest:SetAutomationOption(key, value) end,
            })
        end
        local tracker = ns.QuestAutomationTrackerIntegration
        if tracker and tracker.supportsRaidCollapse then
            local function CollapseOption(key, text, condition)
                actions:Checkbox(key, {
                    text = text,
                    getValue = function() return quest.db.profile[key] end,
                    getEnabled = function() return quest.runtimeActive == true end,
                    tooltip = condition .. " 两项都开启时，退团且离开团本后恢复。战斗中延后处理。Questie 自带的副本最小化或隐藏优先。",
                    onChange = function(_, value)
                        quest.db.profile[key] = value == true
                        tracker:ConfigureRaid(quest)
                    end,
                })
            end
            CollapseOption("collapseTrackerInRaidGroup", "进团折叠Questie", "加入团队时折叠追踪栏，在副本外也生效。")
            CollapseOption("collapseTrackerInRaids", "进团本折叠Questie", "进入团队副本时折叠追踪栏，五人本不触发此项。")
        end
        section:GridRow(1, { height = 48 }):Label("questAutomationOwner", {
            text = quest:GetAutomationState().description,
            getText = function() return quest:GetAutomationState().description end,
            wordWrap = true, labelFill = true,
        })
        if ns.QuestAutomationProviders then
            local external = container:Section("插件自动交接")
            external:Description("Elles、Questie 和北极星显示各插件当前设置。RXP 登录时应用保存的选择，首次默认关闭。")
            local row = external:QuadRow()
            for _, option in ipairs(ns.QuestAutomationProviders.options) do
                local key = option.key
                row:Checkbox("questProvider_" .. key, {
                    text = option.label,
                    getValue = function() return quest:GetExternalAutomationState(key).enabled end,
                    getEnabled = function() return quest.runtimeActive and quest:GetExternalAutomationState(key).available end,
                    tooltip = key == "rxp" and "修改 RXP 当前配置，并保存登录时应用的选择。多个角色可能共用 RXP 配置。"
                        or "直接修改插件当前设置，登录时由插件自行加载。",
                    onChange = function(_, value)
                        quest:SetExternalAutomationEnabled(key, value)
                        page:Refresh("quest-provider")
                    end,
                })
            end
        end
        local voice = section:FieldRow({ columns = 4, preserveColumns = true, responsive = false })
        voice:SoundDropdown("questCompletionSound", {
            text = "任务完成语音",
            value = quest:GetCompletionSound(),
            getValue = function() return quest:GetCompletionSound() end,
            options = ns.QuestAutomationData.soundOptions,
            order = ns.QuestAutomationData.soundOrder,
            getEnabled = function() return quest.runtimeActive == true end,
            tooltip = "任务目标完成、变为可交任务时播放，默认工作完成。选择无可关闭；交任务时不会再次播放。",
            onChange = function(_, value) quest:SetCompletionSound(value) end,
            getPreviewEnabled = function(value) return ns.QuestAutomationData.completionSounds[value] ~= nil end,
            onPreview = function(value) return quest:PlayCompletionSound(true, value) end,
            onStopPreview = function() quest:StopCompletionSound(true) end,
        })
        section:Row():Slider("questCompletionCooldown", {
            text = "播音冷却（秒）", min = 0, max = 30, step = 1,
            value = quest:GetCompletionCooldown(),
            getValue = function() return quest:GetCompletionCooldown() end,
            getEnabled = function() return quest.runtimeActive and quest:GetCompletionSound() ~= "none" end,
            tooltip = "默认 10 秒。冷却内完成的其他任务不播报，也不延长冷却；0 秒为每个任务完成都播。试听不受冷却影响。",
            onChange = function(_, value) quest:SetCompletionCooldown(value) end,
        })
        page:SetDeactivateHandler(function() quest:StopCompletionSound(true) end)
    end
end

local function BagSortBlocked(module)
    if not module:IsEnabled() then return "请先启用本页功能。" end
    if module._bagSortPending then return "正在等待客户端更新整理方向。" end
end

local function FinishBagSort(page, module, ok, reason, verify)
    if not ok then
        if reason then module:Notify(reason) end
    elseif verify then
        local pending = {}
        module._bagSortPending = pending
        module:Schedule(1, function()
            if module._bagSortPending ~= pending then return end
            module._bagSortPending = nil
            local verified, message = verify()
            if not verified and message then module:Notify(message) end
            page:Refresh("bag-sort-settled")
        end, "Bag sort preference readback")
    end
    page:Refresh("bag-sort-change")
end

local BAG_SORT_ALIASES = { "背包反序整理", "背包反向整理", "背包整理", "从底部开始排列" }

local function BuildProviderBagSort(row, page, module, label)
    local bagSort = ns.ExtraToolsBagSortIntegration
    if bagSort then
        row:Checkbox("providerBagSort", {
            text = label,
            searchAliases = BAG_SORT_ALIASES,
            getValue = function() return bagSort:GetState() end,
            getEnabled = function() local _, mutable = bagSort:GetState(); return mutable and not BagSortBlocked(module) end,
            tooltip = function()
                local _, _, description = bagSort:GetState()
                return (BagSortBlocked(module) or description) .. "|n开启后物品靠底部、空格留在顶部，不反转物品自身顺序。"
            end,
            onEnter = function() page:Refresh("bag-sort-hover") end,
            onChange = function(_, value)
                if BagSortBlocked(module) then return end
                FinishBagSort(page, module, bagSort:SetEnabled(value))
            end,
        })
    end
end

local function BuildPartyPets(page, module, row)
    local petText, petWidth = ns.EllesmerePartyPetText, ns.EllesmerePartyPetWidth
    if not petText and not petWidth then return end
    local rows = {}
    local function PetTextEnabled()
        return module:GetProfile().ellesmerePartyPetText ~= false
    end
    if petText then
        row:Checkbox("ellesmerePartyPetText", {
            text = "队伍宠物文字",
            tooltip = "居中显示小队和团队宠物姓名，隐藏血量数字，保留血条。关闭后跟随 Elles。",
            getValue = PetTextEnabled,
            onChange = function(_, value)
                module:GetProfile().ellesmerePartyPetText = value == true
                petText:Sync(module)
                page:Refresh("party-pet-text")
            end,
        })
        local function AddOffset(key, label, tooltip)
            rows[#rows + 1] = {
                kind = "slider", key = key, text = label, min = petText.minOffset, max = petText.maxOffset, step = 1,
                tooltip = tooltip,
                getValue = function() return petText:GetOffset(module, key) end,
                getEnabled = function() return module.runtimeActive and PetTextEnabled() end,
                onChange = function(_, value)
                    module:GetProfile()[key] = value
                    petText:Sync(module)
                end,
            }
        end
        AddOffset("ellesmerePartyPetNameX", "宠物姓名 X", "向右为正，0 为水平居中。")
        AddOffset("ellesmerePartyPetNameY", "宠物姓名 Y", "向上为正，0 为垂直居中。")
    end

    if petWidth then
        rows[#rows + 1] = {
            kind = "slider", key = "ellesmerePartyPetWidth", text = "宠物额外宽度",
            min = petWidth.minOffset, max = petWidth.maxOffset, step = 1,
            tooltip = "调整小队宠物框宽度：负数缩窄，0 与队员框同宽。",
            getValue = function() return petWidth:GetValue() end,
            getEnabled = function() return module.runtimeActive and petWidth:IsAvailable() end,
            onChange = function(control, value)
                if not module.runtimeActive or not petWidth:SetValue(value) then
                    control:SetValue(petWidth:GetValue(), true)
                end
            end,
        }
    end
    row:Popover("ellesmerePetDetails", {
        title = "队伍宠物", attachTo = petText and "ellesmerePartyPetText" or nil,
        button = not petText and { text = "队伍宠物" } or nil, rows = rows,
    })
end

local function BuildStatFont(module, section, actions)
    local fonts = ns.EllesmereStatFonts
    if fonts then
        local options, order = { follow = "跟随 Elles" }, { "follow" }
        for size = 11, 18 do
            local key = tostring(size)
            options[key] = key
            order[#order + 1] = key
        end
        local control = {
            text = "角色属性字号", options = options, order = order,
            tooltip = "人物和宠物共用正文字号，分组标题大一号。选择「跟随 Elles」恢复原字号。",
            getValue = function() return fonts:GetChoice(module) end,
            getEnabled = function() return not module.adapter:IsInCombat() end,
            onChange = function(control, value)
                if module.adapter:IsInCombat() or not options[value] then
                    control:SetValue(fonts:GetChoice(module), true)
                    return
                end
                module:GetProfile().ellesmereStatFont = value
                fonts:Sync(module)
            end,
        }
        if actions then
            control.kind, control.key = "dropdown", "ellesmereStatFont"
            actions:Popover("ellesmereFontDetails", {
                title = "角色属性", button = { text = "角色属性字号" }, rows = { control },
            })
        else
            section:FieldRow():Dropdown("ellesmereStatFont", control)
        end
    end
end

local function BuildEllesmereOptions(ellesmereOptions, module)
    local profile = module:GetProfile()
    ellesmereOptions:Checkbox("ellesmereMinimapVolume", {
        text = "小地图音量",
        tooltip = "EllesmereUI 小地图已加载时，按住 Ctrl + 鼠标滚轮以 10% 为一档调节系统主音量；普通滚轮仍缩放小地图。",
        value = profile.ellesmereMinimapVolume,
        getValue = function() return module:GetProfile().ellesmereMinimapVolume end,
        onChange = function(_, value) SetRootBoolean(module, "ellesmereMinimapVolume", value) end,
    })

    local keyring = ns.EllesmereKeyringOption
    if keyring then
        ellesmereOptions:Checkbox("ellesmereKeyring", {
            text = "钥匙扣",
            tooltip = "控制 Elles 背包顶部的 Keyring Icon。首次登录默认开启一次，之后保留你在 RS 或 Elles 中的选择。",
            getValue = function()
                local current = keyring:GetProfile()
                return current and current.bagShowKeyringIcon == true or false
            end,
            getEnabled = function() return module.runtimeActive and keyring:IsAvailable() and not module.adapter:IsInCombat() end,
            onChange = function(_, value) keyring:Set(module, value) end,
        })
    end

    if ns.EllesmereTimerIntegration then
        ellesmereOptions:Checkbox("ellesmereTimerCompact", {
            text = "首领计时精简",
            tooltip = "正式服 Elles 首领行采用 Warp 样式：时间差、本次耗时、首领名称，13号字右对齐；隐藏灰色历史耗时。关闭后恢复原设置。",
            getValue = function() return module:GetProfile().ellesmereTimerCompact ~= false end,
            onChange = function(_, value) SetRootBoolean(module, "ellesmereTimerCompact", value) end,
        })
    end

    local runes = ns.EUICNRuneCompat
    if runes then
        ellesmereOptions:Checkbox("euiCNRuneCompat", {
            text = "国服符文兼容",
            tooltip = "识别国服特供消耗品「潮誓强化符文」。缺少符文增益时提供虚触与潮誓选择；道标文字始终显示「道标」。",
            getValue = function() return runes.db and runes.db.profile.enabled == true end,
            getEnabled = function()
                return not InCombatLockdown() and (runes:GetProvider() ~= nil or runes.db.profile.enabled == true)
            end,
            onChange = function(_, value) runes:SetFeatureEnabled(value) end,
        })
    end
end

local function BuildPanelCleanup(page, actions)
    if ns.EUIPanelCleanup then
        actions:Button("euiPanelCleanup", {
            text = "面板位置清理", matchToggleColumn = true,
            tooltip = "选择要保留的面板，再点击「一键清理」清除其他面板的位置和缩放。",
            onAction = function() ns.EUIPanelCleanup:ShowSettings(page) end,
        })
    end
end

local function BuildEllesmereTab(page, module, tab)
    local row = tab:Section("功能增强"):QuadRow()
    if ns.EllesmereDualSpec then
        row:Checkbox("ellesmereDualSpec", {
            text = "双天赋信息条",
            tooltip = "显示天赋图标和名称，悬停查看三系点数。学会双天赋后左键切换主副天赋，右键打开天赋面板，中键打开法术书。未加点时显示职业图标和当前天赋组。",
            getValue = function() return module:GetProfile().ellesmereDualSpec ~= false end,
            getEnabled = function() return not module.adapter:IsInCombat() end,
            onChange = function(_, value) SetRootBoolean(module, "ellesmereDualSpec", value) end,
        })
        row:Popover("ellesmereSpecDetails", {
            attachTo = "ellesmereDualSpec", title = "双天赋信息条",
            rows = { {
                kind = "slider", key = "ellesmereDualSpecIconScale",
                text = "双天赋图标缩放", min = 50, max = 100, step = 5,
                tooltip = "天赋和职业图标会跟随 Elles 的文字缩放。这里可单独微调图标大小，文字位置不变。",
                getValue = function() return ns.EllesmereDualSpec:GetScale(module) end,
                getEnabled = function() return module.runtimeActive and module:GetProfile().ellesmereDualSpec ~= false and not module.adapter:IsInCombat() end,
                onChange = function(_, value)
                    if module.adapter:IsInCombat() then return end
                    module:GetProfile().ellesmereDualSpecIconScale = value
                    ns.EllesmereDualSpec:RefreshAppearance()
                end,
            } },
        })
    end
    BuildPartyPets(page, module, row)
    BuildEllesmereOptions(row, module)
    if ns.EllesmereTargetType then ns.EllesmereTargetType:Settings(tab, module) end
    if ns.EllesmereStatFonts or ns.EUIPanelCleanup then
        local actions = tab:Section("其他设置"):ActionRow()
        BuildStatFont(module, nil, actions)
        BuildPanelCleanup(page, actions)
    end
end

local function BuildPluginsRetail(page, module)
    AddModuleStatus(page, module)
    local profile = module:GetProfile()
    page:Section("集合石"):QuadRow():Checkbox("showFloatingWindow", {
        text = "显示悬浮窗",
        tooltip = "默认关闭。战斗或大秘境中登录时跳过自动同步；手动修改会在脱战后生效。",
        value = module:GetMeetingStoneShown(),
        getValue = function() return module:GetMeetingStoneShown() end,
        onChange = function(_, value) module:SetMeetingStoneShown(value) end,
    })

    local definitions = {
        {
            "bwHideDungeonNames",
            "隐藏副本名",
            "隐藏 BigWigs 在部分副本界面中额外显示的副本名称文字；不会隐藏计时条、首领名称或其他战斗信息。", "BigWigs",
        },
        { "detailsNumberFix", "修复数字显示", "修正 Details 的数字缩写显示。", "Details" },
        { "tinyInspectYellowSpamFix", "修复黄字报错", "抑制战场或随机团队中由 TinyInspect 引起的黄字刷屏。", "TinyInspect" },
    }
    local row
    local index
    for index = 1, #definitions do
        local entry = definitions[index]
        local key, label, tooltip = entry[1], entry[2], entry[3]
        row = page:Section(entry[4]):QuadRow()
        row:Checkbox(key, {
            text = label, value = profile[key],
            getValue = function() return module:GetProfile()[key] end,
            tooltip = tooltip,
            onChange = function(_, value) SetRootBoolean(module, key, value) end,
        })
    end

    local ellesmere = page:Section("EllesmereUI")
    BuildStatFont(module, ellesmere)
    BuildEllesmereOptions(ellesmere:QuadRow(), module)
    if ns.EUIPanelCleanup then BuildPanelCleanup(page, ellesmere:Row()) end
end

local function BuildCelestial(page, module, tab, actions, visible)
    AddModuleStatus(tab, module)
    local profile = module:GetCelestialBarDB()
    local section = tab:Section("特殊能量条移动")
    local toggles = section:QuadRow()
    toggles:Checkbox("celestialSimpleMode", {
        text = "使用简洁模式", value = profile.simpleMode,
        getValue = function() return module:GetCelestialBarDB().simpleMode end,
        tooltip = "使用更精简的特殊能量条外观。",
        onChange = function(_, value) SetSectionBoolean(module, "celestialBar", "simpleMode", value) end,
    })
    local sliders = {
        { "celestialWidth", "宽度", "width", Data.CELESTIAL.minWidth, Data.CELESTIAL.maxWidth },
        { "celestialHeight", "高度", "height", Data.CELESTIAL.minHeight, Data.CELESTIAL.maxHeight },
        { "celestialFontSize", "字号", "fontSize", Data.CELESTIAL.minFontSize, Data.CELESTIAL.maxFontSize },
    }
    local rows = {}
    local index
    for index = 1, #sliders do
        local entry = sliders[index]
        local key, label, field = entry[1], entry[2], entry[3]
        local minimum, maximum = entry[4], entry[5]
        rows[#rows + 1] = { kind = "slider", key = key,
            text = label, value = profile[field], min = minimum, max = maximum, step = 1,
            getValue = function() return module:GetCelestialBarDB()[field] end,
            onChange = function(_, value)
                local current = module:GetCelestialBarDB()
                current[field] = Data.ClampNumber(value, minimum, maximum, current[field])
                module:RefreshCelestialBar()
            end,
        }
    end
    section:ActionRow():Popover("celestialAppearance", {
        title = "特殊能量条外观", button = { text = "样式调整" }, rows = rows,
    })
    actions:Button("celestialPreview", { action = "preview", onDeactivate = function() if ns.CelestialBar.celestialPreviewMode then ns.CelestialBar:SetCelestialBarPreview(false) end end,
        getVisible = visible,
        text = module.celestialPreviewMode and "取消预览" or "预览模式",
        getText = function() return module.celestialPreviewMode and "取消预览" or "预览模式" end,
        onAction = function(control)
            module:SetCelestialBarPreview(not module.celestialPreviewMode)
            control:SetText(module.celestialPreviewMode and "取消预览" or "预览模式")
        end,
    })
    actions:Button("celestialResetPosition", { action = "resetPosition",
        text = "重置位置", getVisible = visible, onAction = function() module:ResetCelestialBarPosition() end,
    })
    actions:Button("celestialResetDefaults", { action = "restoreDefaults",
        text = "恢复默认", getVisible = visible,
        tooltip = "仅恢复特殊能量条的显示、位置与外观设置。",
        onAction = function()
            page:ClosePopovers()
            page:ShowTextDialog({
                title = "恢复特殊能量条默认设置", confirmLabel = "恢复默认",
                description = "恢复特殊能量条默认设置？",
                value = "将重置特殊能量条的显示、位置和外观。",
                onConfirm = function()
                    module:ResetCelestialBarDefaults()
                    page:Refresh("reset-celestial-defaults")
                    return true
                end,
            })
        end,
    })

end

local function BuildBags(page, module)
    local row = page:Section("背包"):QuadRow()
    local adapter = module.adapter
    local function NativeState()
        local value, mutable, reason = adapter:GetBagSortState()
        local blocked = BagSortBlocked(module)
        if blocked then return value, false, blocked end
        if not mutable then return value, false, reason end
        local provider = ns.ExtraToolsBagSortIntegration
        if provider then
            local owned, ownershipReason = provider:GetOwnershipState()
            if owned ~= false then return value, false, ownershipReason end
        end
        return value, mutable, reason
    end
    row:Checkbox("nativeBagSort", {
        text = "原生反向整理",
        searchAliases = BAG_SORT_ALIASES,
        getValue = function() return NativeState() end,
        getEnabled = function() local _, mutable = NativeState(); return mutable end,
        tooltip = function() local _, _, reason = NativeState(); return reason end,
        onEnter = function() page:Refresh("bag-sort-hover") end,
        onChange = function(_, value)
            local _, mutable, reason = NativeState()
            if mutable then
                FinishBagSort(page, module, adapter:SetBagSortEnabled(value))
            elseif reason then module:Notify(reason) end
        end,
    })
    -- Keep disabled controls non-clickable, but let their native OnEnter/OnLeave fire.
    local nativeFrame = page:GetControl("nativeBagSort").frame
    if nativeFrame and nativeFrame.SetMotionScriptsWhileDisabled then
        nativeFrame:SetMotionScriptsWhileDisabled(true)
    end
    BuildProviderBagSort(row, page, module, "Elles反向整理")
end

local function BuildBlizzardActions(page, module, terrain)
    local actions = page:FooterActions({ columns = 2 })
    local function editable() return not ns.TerrainIndicatorAdapter:InCombat() end
    actions:Button("blizzardResetPosition", { action = "resetPosition",
        text = "重置位置", tooltip = "将区域类型移回小地图底部。", getEnabled = editable,
        onAction = function() return terrain:ResetPosition() end,
    })
    actions:Button("blizzardResetDefaults", { action = "restoreDefaults",
        text = "恢复默认", tooltip = "恢复本页的 RS 设置和区域类型位置。", getEnabled = editable,
        onAction = function()
            if not editable() then return false end
            page:ClosePopovers()
            page:ShowTextDialog({
                title = "恢复暴雪界面增强默认设置", confirmLabel = "恢复默认", mode = "view",
                description = "恢复本页的 RS 设置？",
                value = "包括区域类型的样式、大小和位置，以及当前角色的平砍计时。保留原生和 Elles 背包整理设置。",
                onConfirm = function()
                    if not editable() then return false, "战斗结束后再恢复默认设置。" end
                    if not terrain:ResetDefaults() then return false, "区域类型恢复失败，请重试。" end
                    if ns.SwingTimerPolicy then
                        ns.SwingTimerPolicy:SetMode("auto")
                        ns.SwingTimerPolicy:SetManaged(true)
                    end
                    local ok, reason = module:ResetBlizzardDefaults()
                    page:Refresh("reset-blizzard-defaults")
                    return ok, reason
                end,
            })
        end,
    })
end

local function BuildBlizzard(page, module, features)
    AddModuleStatus(page, module)
    if ns.TerrainIndicator then
        ns.TerrainIndicator:BuildSettings(page)
        BuildBlizzardActions(page, module, ns.TerrainIndicator)
    end
    if features.backpack then BuildBags(page, module) end
    if features.guildInviteMenu then
        page:Section("玩家右键菜单"):QuadRow():Checkbox("guildInviteMenu", {
            text = "右键邀请入会",
            tooltip = "在玩家右键菜单中邀请加入公会。加载 NDui 时由 NDui 提供。",
            getValue = function() return module:GetBlizzardUIDB().guildInviteMenu ~= false end,
            onChange = function(_, value) SetSectionBoolean(module, "blizzardUI", "guildInviteMenu", value) end,
        })
    end
    if features.lootSparkles then
        page:Section("物品提示"):QuadRow():Checkbox("lootSparkles", {
            text = "拾取物闪光",
            getValue = function() return module:GetBlizzardUIDB().lootSparkles end,
            value = module:GetBlizzardUIDB().lootSparkles,
            tooltip = "开启拾取物闪光，不改动角色轮廓设置。关闭此项恢复启用前的闪光设置。旧版曾关闭的轮廓将按保存的原值恢复，保留后续手动调整。",
            onChange = function(_, value) SetSectionBoolean(module, "blizzardUI", "lootSparkles", value) end,
        })
    end
    if ns.SwingTimerPolicySettings and ns.SwingTimerPolicy then
        ns.SwingTimerPolicySettings:BuildSection(page, ns.SwingTimerPolicy)
    end
    if features.windowDrag then
        page:Section("暴雪窗口移动解锁"):QuadRow():Checkbox("unlockWindowDrag", {
            text = "解锁拖动",
            tooltip = "直接拖动窗口空白处或标题。关闭后回到原位，不保存位置。"
                .. "BlizzMove 或 Elles 窗口移位已经接管的窗口保持原方式。",
            value = module:GetBlizzardUIDB().unlockWindowDrag,
            getValue = function() return module:GetBlizzardUIDB().unlockWindowDrag end,
            onChange = function(_, value)
                SetSectionBoolean(module, "blizzardUI", "unlockWindowDrag", value)
            end,
        })
    end
    if features.merchantExpansion then
        local merchant = page:Section("商人界面")
        local row = merchant:QuadRow()
        local function addOption(key, label, tooltip)
            row:Checkbox(key, {
                text = label, tooltip = tooltip,
                getValue = function() return module:GetBlizzardUIDB()[key] end,
                onChange = function(_, value)
                    SetSectionBoolean(module, "blizzardUI", key, value)
                    page:Refresh("merchant-options")
                end,
                onEnter = function() page:Refresh("merchant-options") end,
            })
        end
        addOption("merchantExpansion", "界面拓展", "将商人窗口扩为四列。Elles 管理商品布局时，沿用 Elles 的布局。")
        addOption("merchantSearch", "商品搜索", "RS 可按商品名称或物品 ID 搜索。Elles 自带搜索框时，请用它按名称搜索；此开关只控制 RS 搜索框。")
        merchant:Description(function()
            local db = module:GetBlizzardUIDB()
            local enabled = module:IsEnabled()
            local layoutOwned, searchOwned = ns.ExtraToolsProviderRegistry:OwnsMerchantLayout()
            local layout = layoutOwned and "Elles 布局" or (enabled and db.merchantExpansion and "RS 四列布局" or "原生布局")
            local search = searchOwned and "Elles 搜索（名称）"
                or (enabled and db.merchantSearch and "RS 搜索（名称或物品 ID）" or "RS 搜索已关闭")
            return layout .. " · " .. search
        end)
    end
    if features.knownRecipeTint then
        page:Section("配方提示"):QuadRow():Checkbox("knownRecipeTint", {
            text = "已学配方染色",
            tooltip = "商人、拍卖行和公会银行里，已经学会的配方染成绿色，默认开启。"
                .. "检测到你另外装了 Already Known? 时由它负责，这里不重复染色。",
            value = module:GetBlizzardUIDB().knownRecipeTint,
            getValue = function() return module:GetBlizzardUIDB().knownRecipeTint end,
            onChange = function(_, value)
                SetSectionBoolean(module, "blizzardUI", "knownRecipeTint", value)
            end,
        })
    end
    local blizzard = module:GetBlizzardUIDB()
    local blizzardUI = page:Section("隐藏暴雪界面元素")
    local options = blizzardUI:QuadRow()
    local optionCount = 0
    local function optionRow()
        if optionCount % 4 == 0 then options = blizzardUI:QuadRow() end
        optionCount = optionCount + 1
        return options
    end

    if module.adapter.family == "classic" and module.adapter.buildId ~= "classic-infinite" then
        optionRow():Checkbox("hideMicroMenu", {
            text = "隐藏微型菜单",
            tooltip = "默认在已加载的 NDui、ElvUI 或 EllesmereUI 启用动作条时隐藏；手动选择优先。关闭隐藏时恢复显示原生菜单。",
            value = blizzard.hideMicroMenu,
            getValue = function() return module:GetBlizzardUIDB().hideMicroMenu end,
            getEnabled = function() return true end,
            onChange = function(_, value) SetSectionBoolean(module, "blizzardUI", "hideMicroMenu", value) end,
        })
    end
    if features.backpack then
        local function ExternalMenuHidden()
            return type(module.IsExternalMicroMenuAutoHidden) == "function"
                and module:IsExternalMicroMenuAutoHidden()
        end
        optionRow():Checkbox("hideBackpackButton", {
            text = "隐藏背包按钮",
            tooltip = "隐藏暴雪原生背包按钮；检测到其他组件接管时会锁定此项。",
            value = blizzard.hideBackpackButton or ExternalMenuHidden(),
            enabled = not ExternalMenuHidden(),
            getValue = function()
                return module:GetBlizzardUIDB().hideBackpackButton or ExternalMenuHidden()
            end,
            getEnabled = function() return not ExternalMenuHidden() end,
            onChange = function(_, value) SetSectionBoolean(module, "blizzardUI", "hideBackpackButton", value) end,
        })
    end
    if features.endCaps then
        optionRow():Checkbox("hideGryphons", {
            text = "隐藏狮鹫图标",
            tooltip = "隐藏主动作条左右两侧的狮鹫装饰。",
            value = blizzard.hideGryphons,
            getValue = function() return module:GetBlizzardUIDB().hideGryphons end,
            onChange = function(_, value) SetSectionBoolean(module, "blizzardUI", "hideGryphons", value) end,
        })
    end
    if PTRFeedback and PTRFeedback.IsAvailable() then
        optionRow():Checkbox("hidePTRFeedback", {
            text = "隐藏测试服窗口",
            tooltip = "发现暴雪的测试服反馈窗口时，自动隐藏窗口和虫子按钮。",
            value = blizzard.hidePTRFeedback,
            getValue = function() return module:GetBlizzardUIDB().hidePTRFeedback end,
            onChange = function(_, value)
                SetSectionBoolean(module, "blizzardUI", "hidePTRFeedback", value)
            end,
        })
    end
    if features.minimapEventButton then
        -- The requested label needs a full row at small UI scales.
        blizzardUI:Row():Checkbox("hideMinimapEventButton", {
            text = "隐藏小地图活动按钮",
            tooltip = module.adapter.buildId == "classic-titan" and "仅国服时光服生效"
                or "隐藏小地图上的活动链接（仅存在该按钮时生效），关闭后随活动显示。",
            value = blizzard.hideMinimapEventButton,
            getValue = function() return module:GetBlizzardUIDB().hideMinimapEventButton end,
            onChange = function(_, value)
                SetSectionBoolean(module, "blizzardUI", "hideMinimapEventButton", value)
            end,
        })
    end
    if features.addonCompartment then
        optionRow():Checkbox("hideAddonCompartment", {
            text = "隐藏插件收纳栏",
            tooltip = "隐藏暴雪小地图旁的插件收纳栏按钮。",
            value = module:GetProfile().hideAddonCompartment,
            getValue = function() return module:GetProfile().hideAddonCompartment end,
            onChange = function(_, value) SetRootBoolean(module, "hideAddonCompartment", value) end,
        })
    end
    if features.editMode then
        local import = page:Section("编辑模式导入辅助")
        local importOptions = import:QuadRow()
        importOptions:Checkbox("enableLeftHint", {
            text = "左侧提示文字",
            value = module:GetProfile().enableLeftHint,
            getValue = function() return module:GetProfile().enableLeftHint end,
            tooltip = "在导入界面左侧显示操作提示文字。",
            onChange = function(_, value) SetRootBoolean(module, "enableLeftHint", value) end,
        })
        importOptions:Checkbox("enableImportCopyButton", {
            text = "显示复制按钮",
            value = module:GetProfile().enableImportCopyButton,
            getValue = function() return module:GetProfile().enableImportCopyButton end,
            tooltip = "在导入界面显示用于复制内容的快捷按钮。",
            onChange = function(_, value) SetRootBoolean(module, "enableImportCopyButton", value) end,
        })
    end
end

local function BuildLFG(page, module)
    AddModuleStatus(page, module)
    local lfg = module:GetLFGToolsDB()
    local lfgTools = page:Section("随机本快捷工具")
    local checks = {
        { "showLeaveButton", "显示退队", "showLeaveButton", "显示离开副本队伍的快捷按钮。" },
        { "showTeleportButton", "显示传送", "showTeleportButton", "显示传送出或进入随机副本的快捷按钮。" },
        { "useNDuiPosition", "NDui 独立坐标", "useNDuiPosition", "使用适配 NDui 的独立按钮位置。" },
        { "useElvUIPosition", "ElvUI 独立坐标", "useElvUIPosition", "使用适配 ElvUI 的独立按钮位置。" },
    }
    local row
    local index
    for index = 1, #checks do
        local entry = checks[index]
        local key, label, field, tooltip = entry[1], entry[2], entry[3], entry[4]
        if index == 1 or index == 5 then
            row = lfgTools:QuadRow()
        end
        row:Checkbox(key, {
            text = label, value = lfg[field],
            getValue = function() return module:GetLFGToolsDB()[field] end,
            tooltip = tooltip,
            onChange = function(_, value) SetSectionBoolean(module, "lfgTools", field, value) end,
        })
    end
    lfgTools:ActionRow():Popover("lfgAppearance", {
        title = "组队工具外观", button = { text = "样式调整" }, rows = {
            { kind = "slider", key = "lfgScale",
                text = "缩放", min = 0.5, max = 2, step = 0.05, value = lfg.scale,
                getValue = function() return module:GetLFGToolsDB().scale end,
                onChange = function(_, value)
                    module:GetLFGToolsDB().scale = tonumber(value) or 1
                    module:UpdateLFGTools()
                end,
            },
            { kind = "slider", key = "lfgAlpha",
                text = "透明度", min = 0.2, max = 1, step = 0.05, value = lfg.alpha,
                getValue = function() return module:GetLFGToolsDB().alpha end,
                onChange = function(_, value)
                    module:GetLFGToolsDB().alpha = tonumber(value) or 1
                    module:UpdateLFGTools()
                end,
            },
        },
    })
    if ns.RoleGuardSettings and ns.RoleGuard then
        ns.RoleGuardSettings:BuildSection(page, ns.RoleGuard)
    end
    if ns.AutoRole then
        local function IsAutoRoleEnabled() return ns.Assembly:IsModuleEnabled("AutoRole") end
        page:Section("小队职责"):QuadRow():Checkbox("autoRoleEnabled", {
            text = "自动设置队伍职责",
            tooltip = "组队后按当前天赋设置你的职责。手动改过后，会保留到天赋变化。已加载 ForeverAutoRole 时由它处理。",
            value = IsAutoRoleEnabled(),
            getValue = IsAutoRoleEnabled,
            onChange = function(control, value)
                if not ns.Assembly:SetModuleEnabled("AutoRole", value) then
                    control:SetValue(IsAutoRoleEnabled(), true)
                end
            end,
        })
    end
    local actions = page:FooterActions({ columns = 3 })
    local visible = function() return true end
    actions:Button("lfgPreview", { action = "preview", onDeactivate = function() if ns.LFGTools.lfgToolsPreviewMode then ns.LFGTools:SetLFGToolsPreview(false) end end,
        getVisible = visible,
        text = module.lfgToolsPreviewMode and "取消预览" or "预览模式",
        getText = function() return module.lfgToolsPreviewMode and "取消预览" or "预览模式" end,
        onAction = function(control)
            module:SetLFGToolsPreview(not module.lfgToolsPreviewMode)
            control:SetText(module.lfgToolsPreviewMode and "取消预览" or "预览模式")
        end,
    })
    actions:Button("lfgResetPosition", { action = "resetPosition",
        text = "重置位置", getVisible = visible, onAction = function() module:ResetLFGToolsPosition() end,
    })
    actions:Button("lfgResetDefaults", { action = "restoreDefaults",
        text = "恢复默认", getVisible = visible,
        tooltip = "仅恢复组队工具的显示、位置与外观设置。",
        onAction = function()
            page:ClosePopovers()
            page:ShowTextDialog({
                title = "恢复组队工具默认设置", confirmLabel = "恢复默认",
                description = "恢复组队工具默认设置？",
                value = "将重置组队工具的显示、位置和外观。",
                onConfirm = function()
                    module:ResetLFGToolsDefaults()
                    page:Refresh("reset-lfg-defaults")
                    return true
                end,
            })
        end,
    })
end

local function BuildOtherPlugins(page, module)
    local mh = ns.MeetingHornIntegration
    if mh and type(mh.SupportsFloatingFrameHide) == "function" and mh:SupportsFloatingFrameHide() then
        page:Section("集结号"):QuadRow():Checkbox("meetingHornHideFloating", {
            text = "登录隐藏悬浮窗", value = module:GetProfile().meetingHornHideFloating,
            getValue = function() return module:GetProfile().meetingHornHideFloating end,
            tooltip = "每次登录或重载时检查集结号悬浮窗，未隐藏则自动隐藏并保存设置。关闭后由集结号自行管理。",
            onChange = function(_, value)
                if SetRootBoolean(module, "meetingHornHideFloating", value) and value and module:IsEnabled() then
                    module:ApplyMeetingHornHide()
                end
            end,
        })
    end
    local blocker = module:GetUpdateBlockerDB()
    page:Section(module.adapter.buildId == "classic-infinite" and "ElvUI" or "ElvUI 更新屏蔽"):QuadRow():Checkbox("elvuiUpdateBlocker", {
        text = "屏蔽 ElvUI 更新提醒", value = blocker.enabled,
        getValue = function() return module:GetUpdateBlockerDB().enabled end,
        tooltip = "阻止 ElvUI 显示版本更新提醒。",
        onChange = function(_, value) SetSectionBoolean(module, "elvuiUpdateBlocker", "enabled", value) end,
    })
    if ns.CompactBisTooltip then
        page:Section("Forever Leveling BiS"):QuadRow():Checkbox("compactBisTooltip", {
            text = "精简装备提示", value = module:GetProfile().compactBisTooltip,
            getValue = function() return module:GetProfile().compactBisTooltip end,
            tooltip = "隐藏进度条、分区底色和边框，简体中文下显示专精简称。保留原有排名和百分比。",
            onChange = function(_, value) SetRootBoolean(module, "compactBisTooltip", value) end,
        })
    end
    if ns.EnableMailLoggerWhisper then
        page:Section("MailLogger"):QuadRow():Checkbox("mailLoggerLoginWhisper", {
            text = "登录开启交易密语", value = module:GetProfile().mailLoggerLoginWhisper,
            getValue = function() return module:GetProfile().mailLoggerLoginWhisper end,
            tooltip = "登录或重载时，开启 MailLogger 向交易对象发送密语的选项。关闭后由 MailLogger 自行管理。",
            onChange = function(_, value) SetRootBoolean(module, "mailLoggerLoginWhisper", value) end,
        })
    end
    if ns.QuestieUpdateBlocker then
        page:Section("Questie"):QuadRow():Checkbox("questieUpdateBlocker", {
            text = "屏蔽普通更新提醒", value = module:GetProfile().questieUpdateBlocker,
            getValue = function() return module:GetProfile().questieUpdateBlocker end,
            tooltip = "屏蔽 Questie 已经过期、请考虑更新插件两行提示。保留大版本更新和通信异常提醒。",
            onChange = function(_, value) SetRootBoolean(module, "questieUpdateBlocker", value) end,
        })
    end
    if not module.adapter.features.minimapVolume then
        page:Section("说明"):Description("其他第三方插件专属增强仅在正式服或无限服提供。")
    end
end

local function BuildPluginsClassic(page, module)
    AddModuleStatus(page, module)
    if module.adapter.buildId == "classic-infinite" then
        local tabs = page:Tabs("pluginTabs", {
            default = "ellesmere",
            onChange = function(_, key)
                page:ClosePopovers()
                if key ~= "ellesmere" and ns.EUIPanelCleanup then ns.EUIPanelCleanup:HideSettings(page) end
            end,
        })
        BuildEllesmereTab(page, module, tabs:Tab("ellesmere", { title = "EllesmereUI" }))
        return BuildOtherPlugins(tabs:Tab("other", { title = "其他插件" }), module)
    end
    BuildOtherPlugins(page, module)
end

local function BuildPage(context, module, features, pageId, builder)
    local resolvedId = pageId or Settings.pageId
    local page, reason = ns.UI:CreateSettingsPage(context, { id = resolvedId })
    if not page then
        error("Unable to create ExtraTools settings page: " .. tostring(reason), 2)
    end
    context.extraToolsSettingsPage = page
    context.extraToolsSettingsPageId = resolvedId
    if context.extraToolsSettingsBuilt then
        Settings:Refresh(context, module)
        page:Refresh("reuse")
        return page
    end

    if builder then builder(page, module, features) end
    context.extraToolsSettingsBuilt = true
    page:Finish()
    return page
end

function Settings:Refresh(context, module)
    local page = context and context.extraToolsSettingsPage
    if not page then return false end
    local bagSort = ns.ExtraToolsBagSortIntegration
    local bagControl = page:GetControl("providerBagSort")
    if bagSort and bagControl then
        local enabled, mutable = bagSort:GetState()
        bagControl:SetValue(enabled, true)
        bagControl:SetEnabled(mutable and not BagSortBlocked(module))
    end
    local nativeBagControl = page:GetControl("nativeBagSort")
    if nativeBagControl then
        local value, mutable = module.adapter:GetBagSortState()
        if bagSort and bagSort:GetOwnershipState() ~= false then mutable = false end
        nativeBagControl:SetValue(value, true)
        nativeBagControl:SetEnabled(mutable and not BagSortBlocked(module))
    end
    local celestialPreview = page:GetControl("celestialPreview")
    local lfgPreview = page:GetControl("lfgPreview")
    if celestialPreview then
        celestialPreview:SetText(module.celestialPreviewMode and "取消预览" or "预览模式")
    end
    if lfgPreview then
        lfgPreview:SetText(module.lfgToolsPreviewMode and "取消预览" or "预览模式")
    end
    if ns.RoleGuardSettings and ns.RoleGuard then
        ns.RoleGuardSettings:Refresh(page, ns.RoleGuard)
    end
    if ns.SwingTimerPolicySettings and ns.SwingTimerPolicy and page:GetControl("swingTimerManaged") then
        ns.SwingTimerPolicySettings:Refresh(page, ns.SwingTimerPolicy)
    end
    return true
end

local function FeatureSwitch(module)
    return {
        allowToggleWhilePending = module.GetPendingReloadReason ~= nil,
        GetState = function(out)
            out.available = module ~= nil
            out.enabled = module and ns.Assembly:IsModuleEnabled(module:GetName()) or false
            out.mutable = out.available and not module.adapter:IsInCombat()
            out.active = module and module.runtimeActive == true or false
            local reloadReason
            if module and not out.enabled and module.GetPendingReloadReason then
                reloadReason = module:GetPendingReloadReason()
            end
            out.pending = reloadReason ~= nil
            out.reason = not out.mutable and "战斗结束后可更改。" or reloadReason
            return out
        end,
        SetEnabled = function(value) return module:SetEnabled(value) end,
    }
end

-- Only keep builders available on this client. Hidden routes still register
-- their original visibility and navigation callbacks.
local BuildPlugins = adapter.family == "retail" and BuildPluginsRetail or BuildPluginsClassic
local BuildCelestialPage = adapter.features.celestialBar and function(page, module)
    BuildCelestial(page, module, page, page:FooterActions({ columns = 3 }), function() return true end)
end

function Settings:Register(module, features)
    if self.registered then return true end
    local system = ns.UI and ns.UI.GetSystem and ns.UI:GetSystem()
    if not system or type(system.RegisterPage) ~= "function" then return false end

    local pageSpecs = {
        {
            id = "blizzard-ui",
            title = "暴雪界面增强",
            group = "interface",
            order = 70,
            description = "隐藏暴雪原生界面元素，并管理平砍计时与编辑模式导入辅助。",
            searchKeywords = {
                "暴雪界面增强", "暴雪窗口移动解锁", "解锁拖动", "商人界面", "界面拓展", "隐藏", "背包", "狮鹫", "暴雪",
                "平砍", "Swing Timer", "插件收纳栏", "编辑模式", "导入提示", "复制按钮",
                "界面增强", "原生反向整理", "背包反序", "从底部开始排列",
                "背包反向整理", "Elles反向整理",
                module.adapter.family == "classic" and module.adapter.buildId ~= "classic-infinite" and "微型菜单" or nil,
            },
            builder = function(page, module, currentFeatures)
                BuildBlizzard(page, module, currentFeatures)
            end,
            onShow = function()
                if ns.SwingTimerPolicy then ns.SwingTimerPolicy:SetSettingsVisible(true) end
            end,
            onHide = function(context)
                if ns.SwingTimerPolicy then ns.SwingTimerPolicy:SetSettingsVisible(false) end
                if ns.SwingTimerPolicySettings and context and context.extraToolsSettingsPage then
                    ns.SwingTimerPolicySettings:Refresh(context.extraToolsSettingsPage, ns.SwingTimerPolicy)
                end
            end,
        },
        {
            id = "quest",
            title = "任务与拾取",
            group = "qol",
            order = 60,
            description = "自动出售垃圾、自动修理、自动拾取、快速拾取、任务自动交接与完成语音。",
            searchKeywords = {
                "任务与拾取", "任务", "拾取", "自动出售垃圾", "自动修理", "公会资金修理", "修理", "自动拾取", "快速拾取",
                "任务自动交接", "自动接任务", "自动交任务", "任务完成语音", "播音冷却", "工作完成", "Bingo", "Shift", "体验优化",
                module.adapter.buildId == "classic-infinite" and "进团折叠Questie" or nil,
                module.adapter.buildId == "classic-infinite" and "进团本折叠Questie" or nil,
            },
            builder = function(page, module)
                BuildQuestAutomation(page, page, module)
            end,
        },
        {
            id = "lfg-tools",
            title = "组队工具",
            group = "qol",
            order = 70,
            description = "配置退队、传送快捷按钮的显示样式与队伍职责设置。",
            searchKeywords = {
                "组队工具", "组队", "职责", "随机本工具", "随机本", "传送", "退队", "进组职责保护",
                "NDui 独立坐标", "ElvUI 独立坐标", "体验优化",
            },
            builder = function(page, module)
                BuildLFG(page, module)
            end,
            visible = function()
                return features.lfgTools == true
            end,

            onHide = function()
                if ns.LFGTools.lfgToolsPreviewMode then ns.LFGTools:SetLFGToolsPreview(false) end
            end,
        },
        {
            id = "celestial",
            title = "特殊能量条",
            group = "qol",
            order = 80,
            description = "显示、移动并调整特殊能量条外观。",
            searchKeywords = { "特殊能量条", "天神能量条", "天神条", "天神", "简洁模式", "体验优化" },
            builder = BuildCelestialPage,
            visible = function()
                return features.celestialBar == true
            end,
            onHide = function()
                if ns.CelestialBar.celestialPreviewMode then ns.CelestialBar:SetCelestialBarPreview(false) end
            end,
        },
        {
            id = "extratools",
            title = "插件增强",
            group = "qol",
            order = 50,
            description = "",
            searchKeywords = {
                "管理工具", "插件增强", "EllesmereUI", "ElvUI", "BigWigs",
                "Details", "TinyInspect", "集合石", "国服符文兼容",
                "小地图音量", "角色属性字号", "面板位置清理", "更新屏蔽", "钥匙扣",
                ns.MeetingHornIntegration and type(ns.MeetingHornIntegration.SupportsFloatingFrameHide) == "function"
                    and ns.MeetingHornIntegration:SupportsFloatingFrameHide() and "集结号 悬浮窗" or nil,
                ns.CompactBisTooltip and "Forever Leveling BiS 精简装备提示 专精简称" or nil,
                ns.QuestieUpdateBlocker and "Questie" or nil,
                ns.EllesmereTargetType and "目标类型 亡灵 敌对" or nil,
            },
            builder = BuildPlugins,
            onHide = function(context)
                if ns.EUIPanelCleanup then ns.EUIPanelCleanup:HideSettings(context.extraToolsSettingsPage) end
            end,
        },
    }

    ns.ExtraToolsPageDefinitions = ns.ExtraToolsPageDefinitions or {}
    local owners = {
        ["blizzard-ui"] = ns.BlizzardEnhancements, quest = ns.LootTools,
        ["lfg-tools"] = ns.LFGTools, celestial = ns.CelestialBar, extratools = ns.PluginEnhancements,
    }
    local function MakeDefinition(spec)
        local module = assert(owners[spec.id], spec.id)
        local definition = {
            title = spec.title,
            description = spec.description,
            group = spec.group,
            navigationOrder = spec.order,
            searchKeywords = spec.searchKeywords,
            showInNavigation = true,
            build = function(context)
                return BuildPage(context, module, features, spec.id, spec.builder)
            end,
            onShow = function(context)
                Settings:Refresh(context, module)
                if spec.onShow then spec.onShow(context) end
            end,
            onHide = function(context)
                Settings:Refresh(context, module)
                if spec.onHide then spec.onHide(context) end
            end,
            onRefresh = function(context) Settings:Refresh(context, module) end,
        }
        if spec.visible then definition.visible = spec.visible end
        definition.navigationSwitch = FeatureSwitch(module)
        return definition
    end

    for _, spec in ipairs(pageSpecs) do
        local definition = MakeDefinition(spec)
        ns.ExtraToolsPageDefinitions[spec.id] = definition
        local registered = system:RegisterPage(spec.id, definition)
        if spec.id == "extratools" then
            ns.ExtraToolsPageDefinition = definition
            self.registered = registered and true or false
        end
    end
    return self.registered
end

ns.ExtraToolsSettings = Settings
