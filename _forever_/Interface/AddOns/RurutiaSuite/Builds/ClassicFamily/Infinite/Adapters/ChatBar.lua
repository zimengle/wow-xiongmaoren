local _, ns = ...
if ns.Build.GetID() == "classic-infinite" then
    local adapter = ns.ChatBarAdapterBase.New("classic-infinite", "无限（Forever）")
    function adapter:IsChatMessagingLocked()
        local locked = _G.C_ChatInfo and _G.C_ChatInfo.InChatMessagingLockdown
        if type(locked) ~= "function" then return false end
        local ok, value = pcall(locked)
        return not ok or value ~= false
    end
    ns.ChatBarInput.Install(adapter)

    -- Hover may precede the first click. Check availability without loading optional addons.
    local function Available(name)
        if adapter:IsAddOnLoaded(name) then return true end
        local info = _G.C_AddOns and _G.C_AddOns.GetAddOnInfo or _G.GetAddOnInfo
        if type(info) ~= "function" then return false end
        local ok, found, _, _, loadable = pcall(info, name)
        return ok and found == name and loadable == true
    end

    -- 按屏幕从上到下配置。菜单从底部向上布局，在露露系列上方同一位置依次插入。
    local suiteItems = { toolbox = true, combat = true, class = true, timeline = true, trinkets = true }
    local bisShortcut = {
        id = "foreverlevelingbis", label = "毕业装查询",
        open = function() return adapter:OpenForeverLevelingBiS() end,
    }
    local shortcuts = {
        { id = "lycheepedia", label = "荔枝百科", slash = "LYCHEEPEDIA" },
        { id = "lycheetools", label = "荔枝工具箱", slash = "LYCHEETOOLS" },
    }
    for _, entry in ipairs(shortcuts) do
        local key = entry.slash
        entry.open = function() return adapter:RunSlash(key, nil, false) end
    end
    local GetBasePopupItems = adapter.GetPopupItems
    function adapter:GetPopupItems()
        local items = GetBasePopupItems(self)
        local commands = _G.SlashCmdList
        local insertAt = 1
        while items[insertAt] and suiteItems[items[insertAt].id] do
            insertAt = insertAt + 1
        end
        if Available("ForeverLevelingBiS") then
            table.insert(items, insertAt, bisShortcut)
        end
        for _, entry in ipairs(shortcuts) do
            if commands and type(commands[entry.slash]) == "function" then
                table.insert(items, insertAt, entry)
            end
        end
        return items
    end

    local OpenAtlasLoot = adapter.OpenAtlasLoot
    local HandleBaseLoot = adapter.HandleLoot

    function adapter:GetLootLabels()
        local middle = Available("DungeonsForever") and "地图待办" or nil
        if Available("ForeverLevelingBiS") then
            return "掉落查询", middle, "毕业装Bis"
        end
        return "掉落查询", middle
    end

    local function CurrentWing(lp)
        if not (_G.IsInInstance and _G.IsInInstance()) then return end
        if not lp.MapService and lp.PackageRegistry:CanReadPackage("Lycheepedia_Map") then
            lp.PackageRegistry:Ensure("Lycheepedia_Map")
        end
        if lp.MapService then return lp.MapService:ResolveCurrentInstance() end
    end

    local function RecentDungeon(lp)
        local router = lp.Router
        local current = router.current
        if current and current.view == "dungeons" and current.state and current.state.mode == "detail" then
            return current.state
        end
        for i = #router.history, 1, -1 do
            local route = router.history[i]
            if route.view == "dungeons" and route.state and route.state.mode == "detail" then
                return route.state
            end
        end
    end

    local function DefaultWing(lp)
        for _, ref in ipairs(lp.Settings:GetChar().recent or {}) do
            if ref[1] == 2 then return ref[2] end
        end
        local registry = lp.PackageRegistry
        if registry:Ensure("Lycheepedia_UI") and registry:Ensure("Lycheepedia_Modules") then
            local view = registry:GetView("dungeons")
            for _, wing in ipairs(view:GetSortedWings("all")) do
                if (wing.dropCount or 0) > 0 then return wing.wingId end
            end
        end
    end

    local function OpenLycheepediaDrops(keepOpen)
        local addon = _G.Lycheepedia
        local api = addon and addon.GetAPI and addon.GetAPI(1)
        if not (api and api.Navigate and addon.GetInternal) then
            return _G.Lycheepedia_Toggle and _G.Lycheepedia_Toggle(keepOpen)
        end
        local lp = addon.GetInternal()
        local ui = lp.UI
        local active = ui and ui.activeViewId == "dungeons" and ui.activeView
        if active and active.mode == "detail" and active.detailTab == "bosses" and active.bossSubTab == "drops"
            and ui.shell:IsShown() and not ui._hiding then
            return keepOpen or _G.Lycheepedia_Toggle()
        end
        local last = active and active.mode == "detail" and active or RecentDungeon(lp)
        local ok, instance = pcall(CurrentWing, lp)
        local wing = (ok and instance) or (last and last.selectedWingId) or DefaultWing(lp)
        if not wing then return false end
        local boss = last and last.selectedWingId == wing and last.selectedBossId or nil
        -- Lycheepedia 1.1.3 subscribes to navigation only when Show creates the shell.
        if (not lp.UI or not lp.UI.shell) and api.Open and not api.Open() then return false end
        return api.Navigate({
            view = "dungeons", ref = {2, wing}, tab = "bosses", selectRef = boss and {3, boss},
            state = {mode = "detail", selectedWingId = wing, selectedBossId = boss,
                detailTab = "bosses", bossSubTab = "drops"},
        })
    end

    local function OpenJournal(self, keepOpen)
        local journal = _G.DF_NS
        if type(journal) == "table" then
            if keepOpen then
                if type(journal.Open) == "function" then return journal.Open() ~= false end
                local frame = journal.MainFrame
                if frame and type(frame.IsShown) == "function" and frame:IsShown() then return true end
            end
            if type(journal.Toggle) == "function" then journal.Toggle(); return true end
            if type(journal.Open) == "function" then journal.Open(); return true end
        end
        return self:RunSlash("DUNGEONSFOREVER", nil, false)
    end

    function adapter:OpenAtlasLoot()
        -- 只在点击前两边均已加载时双开，按需加载仍走原有优先顺序。
        local both = self:IsAddOnLoaded("Lycheepedia") and self:IsAddOnLoaded("DungeonsForever")
        if both then
            local okA, drops = pcall(OpenLycheepediaDrops, true)
            local okB, journal = pcall(OpenJournal, self, true)
            if (okA and drops) or (okB and journal) then return true end
        else
            if self:LoadOptionalAddon("Lycheepedia") then
                local ok, toggled = pcall(OpenLycheepediaDrops)
                if ok and toggled then return true end
            end
            if self:LoadOptionalAddon("DungeonsForever") and OpenJournal(self) then return true end
        end
        return OpenAtlasLoot(self)
    end

    function adapter:ToggleLootMiddle()
        if not self:LoadOptionalAddon("DungeonsForever") then
            self:Notify("未安装或无法加载无限副本手册。")
            return false
        end
        local journal = _G.DF_NS
        local hint = type(journal) == "table" and journal.ZoneHint
        local cfg = type(hint) == "table" and type(hint.CFG) == "function" and hint.CFG()
        if type(cfg) ~= "table" then
            self:Notify("无限副本手册的地图待办模块未启用。")
            return false
        end
        local enabled = cfg.on == false
        cfg.on = enabled
        if type(journal.SyncZoneHintCard) == "function" then
            pcall(journal.SyncZoneHintCard)
        elseif type(journal.MainFrame) == "table" and type(journal.MainFrame.SyncZoneHintCard) == "function" then
            pcall(journal.MainFrame.SyncZoneHintCard)
        end
        if enabled then
            if type(hint.Refresh) == "function" then
                hint.Refresh()
            elseif type(journal.ZoneOrb) == "table" and type(journal.ZoneOrb.Refresh) == "function" then
                journal.ZoneOrb.Refresh()
            end
        elseif type(journal.ZoneOrb) == "table" and type(journal.ZoneOrb.Hide) == "function" then
            journal.ZoneOrb.Hide()
        elseif type(hint.CheckNow) == "function" then
            hint.CheckNow("manual")
        end
        self:Notify(enabled and "地图待办已开启。" or "地图待办已关闭。")
        return true
    end

    function adapter:OpenForeverLevelingBiS()
        if not self:LoadOptionalAddon("ForeverLevelingBiS") then
            self:Notify("未安装或无法加载 Forever Leveling BiS。")
            return false
        end
        local ok, ran = pcall(self.RunSlash, self, "FOREVERLEVELINGBIS", nil, false)
        if ok and ran then return true end
        local compartment = _G.ForeverLevelingBiS_OnAddonCompartmentClick
        if type(compartment) == "function" and pcall(compartment) then
            return true
        end
        self:Notify("未能打开 Forever Leveling BiS，请检查插件状态。")
        return false
    end

    function adapter:HandleLoot(rightButton, mouseButton)
        local isLeft = not rightButton and (mouseButton == nil or mouseButton == "LeftButton")
        if isLeft and type(_G.IsShiftKeyDown) == "function" and _G.IsShiftKeyDown() == true then
            return self:OpenForeverLevelingBiS()
        end
        return HandleBaseLoot(self, rightButton, mouseButton)
    end

    ns.ChatBarAdapter = adapter
end
