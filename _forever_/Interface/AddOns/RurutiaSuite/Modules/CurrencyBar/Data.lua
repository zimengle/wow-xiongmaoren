-- 文件职责：定义各构建货币目录、默认差异和有界布局常量。
-- 不负责：读取 C_CurrencyInfo、解析 WorldMapFrame、创建 Frame 或注册事件。

local _, ns = ...

if ns.Build and ns.Build.HasModule and not ns.Build.HasModule("CurrencyBar") then return end

local forever = ns.Build and ns.Build.GetCapability
    and ns.Build.GetCapability("currencyBarCatalog") == "forever"

local DEFAULT_ENABLED = forever and {
    [3469] = true,
    [3402] = true,
    [515] = true,
    [1792] = false,
    [3468] = false,
} or {
    [3446] = true,
    [3445] = true,
    [3444] = true,
    [3443] = true,
    [3442] = false,
}

ns.CurrencyBarData = {
    content = forever and {
        client = "forever",
        interface = "1.60",
        label = "无限服",
    } or {
        client = "retail",
        interface = "12.1",
        season = 2,
        label = "至暗之夜第 2 赛季",
        verifiedAt = "2026-08-18",
    },
    defaultMaxLevel = forever and 60 or 90,
    showNames = not forever,
    capColor = forever and { 1, 0, 0, 1 } or nil,
    settingsSection = forever and "显示货币" or "显示纹章",
    settingsDescription = forever and "勾选的货币数量为 0 时自动隐藏，安德麦雷亚尔除外。" or "配置大地图底部的当前赛季升级纹章。",
    maxEntries = 5,
    currencies = forever and {
        { currencyID = 3469, label = "安德麦雷亚尔", iconFallback = 133799, hideMax = true },
        { currencyID = 3402, label = "商人青睐", iconFallback = 135725, hideAtZero = true },
        { currencyID = 515, label = "暗月奖券", iconFallback = 134481, hideAtZero = true },
        { currencyID = 1792, label = "荣誉点数", iconFallback = 134400, hideAtZero = true },
        { currencyID = 3468, label = "等级点数", iconFallback = 2022762, hideAtZero = true },
    } or {
        { currencyID = 3446, label = "神话", displayTier = 5 },
        { currencyID = 3445, label = "英雄", displayTier = 4 },
        { currencyID = 3444, label = "勇士", displayTier = 3 },
        { currencyID = 3443, label = "老兵", displayTier = 2 },
        { currencyID = 3442, label = "冒险者", displayTier = 1 },
    },
    defaultEnabledCurrencies = DEFAULT_ENABLED,
    displayTierColors = {
        [1] = { 0.62, 0.62, 0.62, 1 },
        [2] = { 0.12, 1.00, 0.12, 1 },
        [3] = { 0.00, 0.70, 1.00, 1 },
        [4] = { 0.64, 0.21, 0.93, 1 },
        [5] = { 1.00, 0.50, 0.00, 1 },
    },
    defaults = {
        enabled = true,
        attachment = "worldMap",
        alignment = "RIGHT",
        scale = 1,
    },
    layout = {
        height = 28,
        backgroundHeight = 20,
        padding = 5,
        iconSize = 18,
        iconCrop = 0.07,
        iconTextPadding = 1,
        nameQuantityPadding = 1,
        groupGap = 3,
        fontSize = 14,
        minScale = 0.75,
        maxScale = 1.50,
        defaultScale = 1,
        defaultOffsets = {
            RIGHT = { x = -32.3, y = -4.3 },
            LEFT = { x = 145, y = 6 },
        },
        anchorKeys = {
            RIGHT = "worldMapBottomRight",
            LEFT = "worldMapBottomLeft",
        },
    },
}
