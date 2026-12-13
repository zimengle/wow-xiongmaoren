local _, ns = ...
local cards = ns.PlayerStatsAdapter
if not cards then return end

local Settings = {}
ns.PlayerStatsSettings = Settings
local globalModes = { white = "纯白", class = "职业色", stat = "分属性色", custom = "自定义色" }
local valueModes = { white = "纯白", label = "跟随标签", stat = "分属性色", classic = "经典WA配色", class = "职业色", row = "按单行色" }
local rowModes = { global = "跟随全局", class = "职业色", custom = "自定义色" }
local outlines = { [""] = "无描边", OUTLINE = "细描边", THICKOUTLINE = "粗描边" }
local layoutDirections = { ["label-left"] = "标签在左", ["value-left"] = "数值在左" }
local labelAligns = { LEFT = "左对齐", RIGHT = "右对齐" }
local anchorTargets = { screen = "屏幕", blizzard = "暴雪玩家头像", ellesmere = "EllesmereUI 玩家头像",
    elvui = "ElvUI 玩家头像", ndui = "NDui 玩家头像" }
local white = { 1, 1, 1 }

local function BuildPage(context, module)
    local selected = "ilvl"
    local buttons = {}
    local page = assert(ns.UI:CreateSettingsPage(context, { id = "player-stats",
        onRefresh = function()
            local selectedPreset = module:IsAutoPreset() and "auto" or module:Preset()
            for key, button in pairs(buttons) do button:SetSelected(selectedPreset == key) end
        end,
    }))
    if page:GetControl("fontSize") then return page end
    local function Update(key)
        return function(_, value)
            module.db.profile[key] = value
            module:ApplyAppearance()
            page:Refresh("appearance")
        end
    end
    local function Get(key)
        return function() return module.db.profile[key] end
    end

    if cards.presetOrder then
        local roles = page:Section("职责预设"):ActionRow({ columns = 3 })
        local _, auto = roles:Button("preset.auto", { text = "自动",
            onAction = function() module:ChoosePreset("auto") page:Refresh("preset") end })
        buttons.auto = auto
        auto:SetSelected(module:IsAutoPreset())
        for _, key in ipairs(cards.presetOrder) do
            local _, button = roles:Button("preset." .. key, { text = cards.presetNames[key],
                onAction = function() module:ChoosePreset(key) page:Refresh("preset") end })
            buttons[key] = button
            button:SetSelected(not module:IsAutoPreset() and module:Preset() == key)
        end
    end
    local selection = page:Section("显示属性（按职责全号共享）")
    local checks = selection:ToggleRow({ columns = 3 })
    local options, order = {}, {}
    for _, card in ipairs(cards.rows) do
        local id, label = card.id, card.label
        options[id], order[#order + 1] = label, id
        checks:Checkbox("show." .. id, { text = label, variant = "square",
            getText = function()
                local rank = module:RowIndex(id)
                return rank and (rank .. "  " .. label) or label
            end,
            getValue = function() return module:RowIndex(id) ~= nil end,
            onChange = function(_, value)
                selected = id
                module:SetRow(id, value)
                page:Refresh("selection")
            end,
        })
    end

    local edit = page:Section("单行顺序与配色")
    edit:FieldRow():Dropdown("editRow", { text = "属性行", options = options, order = order,
        getValue = function() return selected end,
        onChange = function(_, id) selected = id page:Refresh("edit") end })
    local sort = edit:ActionRow()
    local function AddMove(key, label, offset)
        sort:Button(key, { text = label,
            getEnabled = function()
                local index = module:RowIndex(selected)
                return index ~= nil and module:Rows()[index + offset] ~= nil
            end,
            onAction = function() module:MoveRow(selected, offset) page:Refresh("order") end })
    end
    AddMove("up", "上移", -1)
    AddMove("down", "下移", 1)
    local colors = edit:FieldRow()
    colors:Dropdown("rowMode", { text = "标签色", options = rowModes, order = { "global", "class", "custom" },
        getValue = function() return module.db.profile.rowModes[selected] or "global" end,
        onChange = function(_, mode)
            module.db.profile.rowModes[selected] = mode
            module:ApplyAppearance()
            page:Refresh("row-color")
        end })
    edit:Row():Color("rowColor", { text = "单行自定义色",
        getEnabled = function() return module.db.profile.rowModes[selected] == "custom" end,
        getValue = function() return module.db.profile.rowColors[selected] or white end,
        onChange = function(_, rgb)
            module.db.profile.rowColors[selected] = { rgb[1], rgb[2], rgb[3] }
            module:ApplyAppearance()
        end })

    local appearance = page:Section("面板外观")
    appearance:FieldRow():Dropdown("anchorTarget", { text = "依附目标",
        options = anchorTargets, order = { "screen", "blizzard", "ellesmere", "elvui", "ndui" },
        getValue = function() return module:AnchorTarget() end,
        onChange = function(_, value)
            module:SetAnchorTarget(value)
            page:Refresh("position")
        end })
    local anchorOrder = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
    for _, field in ipairs({ "point", "relativePoint" }) do
        appearance:FieldRow():Dropdown(field, { text = field == "point" and "自身锚点" or "依附锚点",
            options = ns.PlayerStatsView.AnchorNames, order = anchorOrder, getValue = Get(field),
            onChange = function(_, value) module:SetAnchor(field, value) end })
    end
    local styles = appearance:ActionRow({ columns = 2 })
    styles:Button("style.retail", { text = "正式服极简",
        onAction = function() module:ApplyStylePreset("retail") page:Refresh("style") end })
    styles:Button("style.classicWA", { text = "经典WA风格",
        onAction = function() module:ApplyStylePreset("classicWA") page:Refresh("style") end })
    local dimensions = appearance:DualRow()
    dimensions:Slider("fontSize", { text = "标签字号", min = 10, max = 32, step = 1,
        getValue = Get("fontSize"), onChange = Update("fontSize") })
    dimensions:Slider("valueScale", { text = "次行数值缩放%", min = 60, max = 160, step = 5,
        getValue = Get("valueScale"), onChange = Update("valueScale") })
    local boostRow = appearance:DualRow()
    boostRow:Slider("firstRowBoost", { text = "首行数值放大", min = 0, max = 48, step = 1,
        getValue = Get("firstRowBoost"), onChange = Update("firstRowBoost") })
    boostRow:Slider("digits", { text = "百分比小数位", min = 0, max = 2, step = 1,
        getValue = Get("digits"), onChange = Update("digits") })
    local gaps = appearance:DualRow()
    gaps:Slider("spacing", { text = "行距", min = 0, max = 16, step = 1,
        getValue = Get("spacing"), onChange = Update("spacing") })
    gaps:Slider("columnGap", { text = "列间距", min = 0, max = 40, step = 1,
        getValue = Get("columnGap"), onChange = Update("columnGap") })
    local alphas = appearance:DualRow()
    alphas:Slider("combatAlpha", { text = "战斗透明度%", min = 10, max = 100, step = 5,
        getValue = Get("combatAlpha"), onChange = Update("combatAlpha") })
    alphas:Slider("oocAlpha", { text = "脱战透明度%", min = 10, max = 100, step = 5,
        getValue = Get("oocAlpha"), onChange = Update("oocAlpha") })
    local dirRow = appearance:FieldRow()
    dirRow:Dropdown("layoutDirection", { text = "列顺序", options = layoutDirections,
        order = { "label-left", "value-left" }, getValue = Get("layoutDirection"), onChange = Update("layoutDirection") })
    local alignRow = appearance:FieldRow()
    alignRow:Dropdown("labelAlign", { text = "标签对齐", options = labelAligns, order = { "LEFT", "RIGHT" },
        getValue = Get("labelAlign"), onChange = Update("labelAlign") })
    local format = appearance:FieldRow()
    format:Dropdown("outline", { text = "描边", options = outlines, order = { "", "OUTLINE", "THICKOUTLINE" },
        getValue = Get("outline"), onChange = Update("outline") })
    local palette = appearance:FieldRow()
    palette:Dropdown("labelMode", { text = "全局标签色", options = globalModes,
        order = { "white", "class", "stat", "custom" }, getValue = Get("labelMode"), onChange = Update("labelMode") })
    appearance:Row():Color("customColor", { text = "全局自定义色",
        getEnabled = function() return module.db.profile.labelMode == "custom" end,
        getValue = Get("customColor"),
        onChange = function(_, rgb)
            module.db.profile.customColor = { rgb[1], rgb[2], rgb[3] }
            module:ApplyAppearance()
        end })
    local valPalette = appearance:FieldRow()
    valPalette:Dropdown("valueMode", { text = "数值色", options = valueModes,
        order = { "white", "label", "stat", "classic", "class", "row" },
        getValue = function() return module.db.profile.valueMode or (module.db.profile.followValue and "label" or "white") end,
        onChange = function(_, mode)
            module.db.profile.valueMode = mode
            module.db.profile.followValue = (mode == "label")
            module:ApplyAppearance()
            page:Refresh("appearance")
        end })
    appearance:ToggleRow():Checkbox("shortLabels", { text = "简短标签（2字）",
        getValue = Get("shortLabels"), onChange = Update("shortLabels") })

    local actions = page:FooterActions()
    actions:Button("preview", { action = "preview", text = "预览",
        getEnabled = function() return module:IsEnabled() and #module:Rows() > 0 end,
        getText = function() return module.previewMode and "取消预览" or "预览" end,
        onAction = function() module:SetPreview(not module.previewMode) page:Refresh("preview") end,
        onDeactivate = function() module:SetPreview(false) end })
    actions:Button("reset", { action = "resetPosition", text = "重置位置",
        onAction = function() module:ResetPosition() page:Refresh("position") end })
    actions:Button("defaults", { action = "restoreDefaults", text = "恢复默认",
        onAction = function()
            page:ShowTextDialog({ title = "恢复人物属性默认设置", confirmLabel = "恢复默认",
                description = "恢复当前配置下各职责的属性行、配色、外观和位置，以及当前角色的默认职责。",
                value = "各职责属性行和配色将恢复默认设置。",
                onConfirm = function()
                    if module:ResetDefaults() == false then return false, "请脱离战斗后重试。" end
                    page:Refresh("defaults")
                    return true
                end })
        end })
    page:Finish()
    return page
end

local function RefreshPage(context, reason)
    local page = ns.UI:GetSystem():GetSettingsPage(context)
    if page then page:Refresh(reason) end
end

function Settings:Register(module)
    local definition = {
        title = "人物属性", description = "查看角色属性，勾选要显示的行，可用 /rsm 移动面板。",
        group = "qol", navigationOrder = 23, showInNavigation = true,
        searchKeywords = { "角色", "人物属性", "装等", "攻强", "暴击", "急速" },
        navigationSwitch = {
            GetState = function(out)
                out.available, out.mutable = true, true
                out.enabled = ns.Assembly:IsModuleEnabled("PlayerStats")
                out.active, out.pending, out.reason = module:IsEnabled(), false, nil
                return out
            end,
            SetEnabled = function(value) return ns.Assembly:SetModuleEnabled("PlayerStats", value == true) end,
        },
        build = function(context) return BuildPage(context, module) end,
        onRefresh = RefreshPage,
        onShow = function(context) RefreshPage(context, "show") end,
        onHide = function() module:SetPreview(false) end,
    }
    ns.UI:GetSystem():RegisterPage("player-stats", definition)
end
