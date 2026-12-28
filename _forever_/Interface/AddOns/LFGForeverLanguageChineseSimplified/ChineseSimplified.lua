-- LFG Forever - Language Pack Chinese Simplified -- ChineseSimplified.lua
--
-- DATA ONLY. This file fills this addon's own table (the second vararg the
-- client hands every addon file) with the Simplified Chinese words for LFG
-- Forever. LFG Forever's core/locale.lua finds this addon by its TOC field
-- (X-LFGForever-LanguagePack), loads it, and reads this table back with
-- C_AddOns.GetAddOnLocalTable (AllowAddOnTableAccess in the TOC). It runs no
-- code, registers nothing and writes no global.
--
-- Keys are LFG Forever's (addons/LFGForever/core/locale.lua). A key left out,
-- or a value LFG Forever refuses, shows in English. Above each entry is the
-- English it replaces, for reviewers.
--
-- SIMPLIFIED CHINESE (zh-CN), a machine-drafted translation awaiting review
-- by a Simplified Chinese speaker in the client. Where LFG Forever borrows a
-- word from the game (core/locale.lua's Blizzard(...) keys), the value is
-- Blizzard's own zhCN text, exactly, so the pack says what a zhCN client
-- already shows: "Lvl", the level formats' ASCII "(%d)", "搜寻中……" and
-- Role Check's 职责确认 beside its error's 职责检查 included.
--
-- TRANSLATION RULES (the spec holds this file to them):
--   * keep %s and %d in *_FORMAT values, in the same number and order; no
--     positional %2$s; a literal percent sign is %%;
--   * keep %class%, %level%, %talents%, %role% and %dungeon% as they are, and the
--     names "LFG Forever", "Discord", /lfg;
--   * only characters Blizzard's zhCN strings use (GlobalStrings/zhCN.lua):
--     Simplified characters, no Traditional ones, no rare glyphs;
--   * Blizzard's zhCN typography: full-width ，。：！？（）, quotes “”, the
--     ellipsis ……, no ASCII quote or parenthesis in the pack's own words, and
--     no space between Chinese and a Latin word or number ("在Discord上");
--   * Settings row labels (*_LABEL under SETTINGS_) fit one line: a Chinese
--     character is about two Latin letters wide, so 14 characters at most;
--   * dungeon, zone and category names are the game's: they stay as the
--     client shows them, and examples quote them that way.
--
-- GLOSSARY: 坦克, 治疗者, 伤害输出 (Tank / Healer / Damage; Blizzard's, also
-- in the pack's own sentences); 职责 (role); 悄悄话 (whisper); 队伍 (group);
-- 队长 (group leader); 列出 (to list), 你列出的信息 (your listing); 活动
-- (activity); 筛选条件, 我的筛选条件 (filter, My filters; the tab: 筛选);
-- 地下城, 团队副本 (dungeon, raid); 公会成员 (guild member); 职业 (class);
-- 天赋 (talents); 申请加入 (Ask to Join); 设置 (LFG Forever's settings);
-- 暴雪的寻求组队 (Blizzard's Group Finder, LFG_TITLE). The player is 你,
-- never 您, as Blizzard's zhCN writes.
local _, pack = ...

-- The table layout LFG Forever reads (core/locale.lua, LANGUAGE_PACK_API).
pack.api = 1

-- For people; LFG Forever does not show it yet. Blizzard's zhCN ZHCN.
pack.language = "简体中文"

pack.strings = {

	-- core/main.lua
	-- settings can't be opened during combat.
	COMBAT_SETTINGS = "战斗中无法打开设置。",
	-- %s %s loaded. Type %s
	LOADED_VERSION_FORMAT = "%s %s已加载。请输入%s。",
	-- %s loaded. Type %s
	LOADED_FORMAT = "%s已加载。请输入%s。",

	-- core/relations.lua
	-- Guild Member
	RELATION_GUILD = "公会成员",
	-- Friend
	RELATION_FRIEND = "好友",

	-- core/settings.lua
	-- Whisper log size
	SETTINGS_WHISPER_LOG_SIZE_LABEL = "悄悄话记录数量",
	-- How many received whispers the Whispers tab keeps. When there are more, the oldest are removed.
	SETTINGS_WHISPER_LOG_SIZE_TOOLTIP = "悄悄话标签页保留多少条收到的悄悄话。超过时，最早的悄悄话会被移除。",
	-- Whisper in a popup
	SETTINGS_WHISPER_IN_POPUP_LABEL = "用弹出窗口发悄悄话",
	-- When on, Ask to Join, Send Message and Whisper open a small popup to type your whisper in. When off, they open Blizzard's chat box, which can cause Lua errors in chat until you /reload.
	SETTINGS_WHISPER_IN_POPUP_TOOLTIP = "开启时，申请加入、发送信息和悄悄话会打开一个小弹出窗口，供你输入悄悄话。关闭时，它们会打开暴雪的聊天输入框，在你/reload之前可能导致聊天出现Lua错误。",
	-- Auto-whisper on Ask to Join
	SETTINGS_ASK_TO_JOIN_AUTO_WHISPER_LABEL = "申请加入时自动发送悄悄话",
	-- When on, Ask to Join whispers the group leader your message. When off, it opens a whisper so you can type your own.
	SETTINGS_ASK_TO_JOIN_AUTO_WHISPER_TOOLTIP = "开启时，申请加入会用悄悄话把你的消息发送给队长。关闭时，会打开悄悄话让你自己输入。",
	-- Message
	SETTINGS_ASK_TO_JOIN_MESSAGE_LABEL = "消息",
	-- The message sent to the group leader. Placeholders are marked with %%, for example %class% becomes your class. Hover the ? icon to see all available placeholders. Leave it empty to type your own each time. Up to 200 characters. Saved for this character.
	SETTINGS_ASK_TO_JOIN_MESSAGE_TOOLTIP = "发送给队长的消息。变量用%%标记，例如%class%会替换为你的职业。将鼠标悬停在“?”图标上，可查看所有可用变量。留空则每次自己输入。最多200个字符。仅为此角色保存。",
	-- Placeholders
	SETTINGS_PLACEHOLDERS_TITLE = "变量",
	-- your class, in English
	SETTINGS_PLACEHOLDER_CLASS = "你的职业，以英语显示",
	-- your class, in your game's client language
	SETTINGS_PLACEHOLDER_CLASS_CLIENT = "你的职业，以游戏客户端的语言显示",
	-- your level
	SETTINGS_PLACEHOLDER_LEVEL = "你的等级",
	-- your main talent tree, the one with the most points, in English
	SETTINGS_PLACEHOLDER_TALENTS = "你的主天赋树，即点数最多的那一个，以英语显示",
	-- your main talent tree, the one with the most points, in your game's client language
	SETTINGS_PLACEHOLDER_TALENTS_CLIENT = "你的主天赋树，即点数最多的那一个，以游戏客户端的语言显示",
	-- the roles you selected in Blizzard's Group Finder, in English
	SETTINGS_PLACEHOLDER_ROLE = "你在暴雪的寻求组队中选择的职责，以英语显示",
	-- the roles you selected in Blizzard's Group Finder, in your game's client language
	SETTINGS_PLACEHOLDER_ROLE_CLIENT = "你在暴雪的寻求组队中选择的职责，以游戏客户端的语言显示",
	-- the dungeon you are trying to join, in your game's client language
	SETTINGS_PLACEHOLDER_GROUP_DUNGEON = "你想加入的地下城，以游戏客户端的语言显示",
	-- the dungeon you are trying to join, in English
	SETTINGS_PLACEHOLDER_GROUP_DUNGEON_EN = "你想加入的地下城，以英语显示",
	-- Auto-whisper on Invite
	SETTINGS_INVITE_AUTO_WHISPER_LABEL = "邀请时自动发送悄悄话",
	-- When on, inviting a player from the players list also whispers them your message. When off, it only invites.
	SETTINGS_INVITE_AUTO_WHISPER_TOOLTIP = "开启时，从玩家列表邀请玩家，也会用悄悄话把你的消息发送给对方。关闭时，只会邀请。",
	-- Message
	SETTINGS_INVITE_MESSAGE_LABEL = "消息",
	-- The message sent to players you invite. Placeholders are marked with %%, for example %dungeon% becomes the dungeon of your listing. Hover the ? icon to see all available placeholders. Leave it empty to invite without a whisper. Up to 200 characters. Saved for this character.
	SETTINGS_INVITE_MESSAGE_TOOLTIP = "发送给你邀请的玩家的消息。变量用%%标记，例如%dungeon%会替换为你列出的地下城。将鼠标悬停在“?”图标上，可查看所有可用变量。留空则只邀请，不发送悄悄话。最多200个字符。仅为此角色保存。",
	-- the dungeons of your listing in your game's client language, or with no listing, the activities selected in the activity filter
	SETTINGS_PLACEHOLDER_DUNGEON = "你列出的地下城，以游戏客户端的语言显示；没有列出时，则为活动筛选条件中选择的活动",
	-- the dungeons of your listing in English, or with no listing, the activities selected in the activity filter
	SETTINGS_PLACEHOLDER_DUNGEON_EN = "你列出的地下城，以英语显示；没有列出时，则为活动筛选条件中选择的活动",
	-- Enable advanced messaging
	SETTINGS_ENABLE_ADVANCED_MESSAGING_LABEL = "启用高级消息",
	-- Adds two boxes under Playstyle and Languages on the Filters tab. Text you type there is added to the end of your Ask to Join and Invite whispers.
	SETTINGS_ADVANCED_MESSAGING_TOOLTIP = "在筛选标签页的游戏风格和语言下方添加两个输入框。你在其中输入的文字会添加到你的申请加入和邀请悄悄话的末尾。",
	-- Search
	SETTINGS_SEARCH_HEADER = "搜索",
	-- Show all level activities
	SETTINGS_SHOW_ALL_LEVELS_LABEL = "显示所有等级的活动",
	-- Show activities for every dungeon and raid, not only the ones suggested for your level.
	SETTINGS_SHOW_ALL_LEVELS_TOOLTIP = "显示所有地下城和团队副本的活动，而不只是推荐给你当前等级的活动。",
	-- Show suggested level ranges
	SETTINGS_SHOW_LEVEL_RANGES_LABEL = "显示推荐等级范围",
	-- Show each activity's suggested level range after its name in the activity dropdown, for example Deadmines (17 - 24).
	-- (The example is the menu's own text, zhCN's "(%d - %d)" with ASCII
	-- parentheses; the spec pins it to LEVEL_RANGE_FORMAT.)
	SETTINGS_SHOW_LEVEL_RANGES_TOOLTIP = "在活动下拉菜单中，于每个活动的名称后显示推荐等级范围，例如Deadmines (17 - 24)。",
	-- Mark guild members
	SETTINGS_MARK_GUILDMATES_LABEL = "标记公会成员",
	-- Show a guild icon beside guildmates and list them first.
	SETTINGS_MARK_GUILDMATES_TOOLTIP = "在公会成员旁显示公会图标，并把他们排在最前面。",
	-- Mark friends
	SETTINGS_MARK_FRIENDS_LABEL = "标记好友",
	-- Show a friends icon beside your WoW and Battle.net friends and list them first.
	SETTINGS_MARK_FRIENDS_TOOLTIP = "在你的魔兽世界好友和战网好友旁显示好友图标，并把他们排在最前面。",
	-- Sort players by
	SETTINGS_PLAYER_SORT_LABEL = "玩家排序方式",
	-- How players are ordered in the Players list. Your own listing comes first, then friends and guild members.
	SETTINGS_PLAYER_SORT_PARTS_TOOLTIP = "玩家列表中玩家的排列顺序。你自己列出的信息排在最前面，然后是好友和公会成员。",
	-- Newest listings
	PLAYER_SORT_NEWEST = "最新列出",
	-- New listings at the top.
	PLAYER_SORT_NEWEST_TOOLTIP = "新列出的排在最上面。",
	-- Oldest listings
	PLAYER_SORT_OLDEST = "最早列出",
	-- The longest-listed players at the top.
	PLAYER_SORT_OLDEST_TOOLTIP = "列出最久的玩家排在最上面。",
	-- Highest level
	PLAYER_SORT_LEVEL_HIGH = "最高等级",
	-- Higher levels at the top.
	PLAYER_SORT_LEVEL_HIGH_TOOLTIP = "等级较高的排在最上面。",
	-- Lowest level
	PLAYER_SORT_LEVEL_LOW = "最低等级",
	-- Lower levels at the top.
	PLAYER_SORT_LEVEL_LOW_TOOLTIP = "等级较低的排在最上面。",
	-- Class
	PLAYER_SORT_CLASS = "职业",
	-- Listings grouped by class.
	PLAYER_SORT_CLASS_TOOLTIP = "列出的信息按职业分组。",
	-- Role
	PLAYER_SORT_ROLE = "职责",
	-- Tanks at the top, then healers, then damage.
	PLAYER_SORT_ROLE_TOOLTIP = "坦克排在最上面，其次是治疗者，然后是伤害输出。",
	-- Show listing notes
	SETTINGS_SHOW_LISTING_NOTES_LABEL = "显示列出信息备注",
	-- Show the details text players and groups wrote for their listing on a line of its own in the players list. Takes effect on your next search.
	SETTINGS_SHOW_LISTING_NOTES_TOOLTIP = "在玩家列表中，将玩家和队伍为列出的信息写下的说明单独显示在一行。下次搜索时生效。",
	-- Hide players for
	SETTINGS_HIDE_DURATION_LABEL = "隐藏玩家时间",
	-- How long a player or group stays hidden after you click Hide this player or Hide this group. A change applies to the next ones you hide.
	SETTINGS_HIDE_DURATION_TOOLTIP = "点击“隐藏此玩家”或“隐藏此队伍”后，玩家或队伍保持隐藏的时间。更改只对之后隐藏的对象生效。",
	-- Until next reload
	HIDE_DURATION_RELOAD = "直到下次重新加载",
	-- 1 hour
	HIDE_DURATION_HOUR = "1小时",
	-- 1 day
	HIDE_DURATION_DAY = "1天",
	-- 1 week
	HIDE_DURATION_WEEK = "1周",
	-- 1 month
	HIDE_DURATION_MONTH = "1个月",
	-- Hidden players and groups
	SETTINGS_RESET_HIDDEN_LABEL = "已隐藏的玩家和队伍",
	-- Show every player and group you hid again.
	SETTINGS_RESET_HIDDEN_TOOLTIP = "重新显示你隐藏的所有玩家和队伍。",
	-- all hidden players and groups are shown again., after "LFG Forever: "
	HIDDEN_LISTINGS_SHOWN = "已重新显示所有隐藏的玩家和队伍。",
	-- Raid manager
	RAID_MANAGER = "团队管理",
	-- Enable Raid manager
	SETTINGS_ENABLE_RAID_MANAGER_LABEL = "启用团队管理",
	-- Adds a Raid manager tab to plan and manage your raid: its groups, roles and loot rules.
	SETTINGS_RAID_MANAGER_TOOLTIP = "添加团队管理标签页，用来规划和管理你的团队：队伍、职责和拾取规则。",
	-- Raid controls
	RAID_CONTROLS_SECTION_TITLE = "团队控制",
	-- Raid settings
	RAID_SETTINGS_SECTION_TITLE = "团队设置",
	-- Raid groups
	RAID_GROUPS_SECTION_TITLE = "团队队伍",
	-- Raid settings still apply
	RAID_SETTINGS_COLLAPSED_TITLE = "团队设置仍然有效",
	-- This section is collapsed, but its loot rules are still in use.
	RAID_SETTINGS_COLLAPSED_TOOLTIP = "此部分已收起，但其中的战利品规则仍在使用。",
	-- Players don't fit their cells
	RAID_GROUPS_COLLAPSED_TITLE = "有玩家不符合所在格",
	-- Some players do not match their cell's required class or role.
	RAID_GROUPS_COLLAPSED_TOOLTIP = "部分玩家不符合所在格要求的职业或职责。",
	-- Soft reserve
	RAID_SOFT_RESERVE = "软预约",
	-- Players reserve items before the raid on a site such as https://softres.it/. A reserved item is rolled for only by the players who reserved it.
	RAID_SOFT_RESERVE_TOOLTIP = "玩家在团队副本开始前于https://softres.it/等网站预约物品。只有预约该物品的玩家可以为它掷骰。",
	-- Hard reserve
	RAID_HARD_RESERVE = "硬预约",
	-- Items hard reserved by the raid leader.
	RAID_HARD_RESERVE_TOOLTIP = "团队队长硬预约的物品。",
	-- MS>OS
	RAID_MS_OS = "MS>OS",
	-- Main spec over off spec rolls.
	RAID_MS_OS_TOOLTIP = "主天赋掷骰优先于副天赋。",
	-- Reserves per player
	RAID_SOFT_RESERVES = "每人预约数",
	-- Soft reserve link
	RAID_SOFT_RESERVE_LINK = "软预约链接",
	-- Paste the raid's soft reserve link
	RAID_SOFT_RESERVE_LINK_PLACEHOLDER = "粘贴团队的软预约链接",
	-- Hard reserved items
	RAID_HARD_RESERVES = "硬预约物品",
	-- Item names, separated by commas
	RAID_HARD_RESERVE_ITEMS_PLACEHOLDER = "物品名称，以逗号分隔",
	-- Loot council
	RAID_LOOT_COUNCIL = "战利品委员会",
	-- Custom rules for the raid's loot council.
	RAID_LOOT_COUNCIL_TOOLTIP = "团队战利品委员会的自定义规则。",
	-- Loot council rules
	RAID_LOOT_COUNCIL_RULES = "战利品委员会规则",
	-- Type the loot council's rules
	RAID_LOOT_COUNCIL_PLACEHOLDER = "输入战利品委员会的规则",
	-- Raid size
	RAID_SIZE = "团队规模",
	-- Auto
	RAID_SIZE_AUTO = "自动",
	-- How many players the Raid groups grid plans for.
	RAID_SIZE_TOOLTIP = "团队队伍网格所规划的玩家人数。",
	-- Auto takes the size from your Group Finder listing.
	RAID_SIZE_AUTO_TOOLTIP = "自动：使用你在暴雪的寻求组队中列出的信息的规模。",
	-- Auto-response
	RAID_AUTO_MESSAGE = "自动回复",
	-- Type your auto-response
	RAID_AUTO_MESSAGE_PLACEHOLDER = "输入你的自动回复",
	-- While Raid manager is ON, this message is added to your invites and sent as an automatic reply to whispers, with its placeholders filled in as below.
	RAID_AUTO_MESSAGE_TOOLTIP = "团队管理开启时，这条信息会加入你的邀请，并作为悄悄话的自动回复发送，其中的变量会如下方所示填入。",
	-- Copy
	RAID_AUTO_MESSAGE_COPY = "复制",
	-- Copy the auto-response.
	RAID_AUTO_MESSAGE_COPY_TOOLTIP = "复制自动回复。",
	-- Copy the message with Ctrl+C.
	RAID_AUTO_MESSAGE_COPY_POPUP_TEXT = "按Ctrl+C复制信息。",
	-- Longer than one chat message (%d characters), so %s lists roles only.
	RAID_NOTE_SHORTENED_FORMAT = "超过一条聊天信息的长度（%d个字符），因此%s只列出职责。",
	-- Too long for one chat message: %d / %d characters.
	RAID_NOTE_TOO_LONG_FORMAT = "太长，无法作为一条聊天信息：%d/%d个字符。",
	-- who the raid still needs, from its empty cells: roles, classes and talent trees, or "none"
	RAID_NOTE_HELP_WANTED = "团队还需要谁，依据空的格：职责、职业和天赋，或“none”",
	-- the ticked loot rules, such as "2 SR, HR: items, MS>OS, Loot Council: rules"
	RAID_NOTE_HELP_LOOT_RULES = "勾选的战利品规则，例如“2 SR, HR, MS>OS”",
	-- how many items each player may soft reserve, while Soft reserve is ticked
	RAID_NOTE_HELP_SR_NUMBER = "勾选软预约时，每名玩家可以预约的物品数量",
	-- the soft reserve link, while Soft reserve is ticked
	RAID_NOTE_HELP_SR_LINK = "勾选软预约时，软预约的链接",
	-- the hard reserved items, while Hard reserve is ticked
	RAID_NOTE_HELP_HR_ITEMS = "勾选硬预约时，硬预约的物品",
	-- Raid manager
	RAID_AUTO_RESPOND = "团队管理",
	-- Raid manager: ON
	RAID_AUTO_RESPOND_ON = "团队管理：开启",
	-- Raid manager: OFF
	RAID_AUTO_RESPOND_OFF = "团队管理：关闭",
	-- Turn it ON to answer whispers with your Auto-response and add your loot rules to the invites you send.
	RAID_AUTO_RESPOND_TOOLTIP = "开启后，会用你的自动回复回应悄悄话，并在你发送的邀请末尾附上你的战利品规则。",
	-- Raid manager sends nothing while your Auto-response is empty.
	RAID_AUTO_RESPOND_EMPTY = "自动回复为空时，团队管理不会发送任何内容。",
	-- Raid manager sends nothing while your Auto-response is too long for one chat message (%d / %d characters).
	RAID_AUTO_RESPOND_TOO_LONG_FORMAT = "自动回复太长，无法作为一条聊天信息（%d/%d个字符）时，团队管理不会发送任何内容。",
	-- Raid manager is OFF: your raid is full.
	RAID_AUTO_RESPOND_OFF_FULL = "团队管理已关闭：你的团队已满。",
	-- Raid manager is OFF: your Group Finder listing ended.
	RAID_AUTO_RESPOND_OFF_LISTING = "团队管理已关闭：你在暴雪的寻求组队中列出的信息已结束。",
	-- Raid manager is OFF: the raid was reset or a template was applied.
	RAID_AUTO_RESPOND_OFF_PLAN = "团队管理已关闭：团队已重设，或已应用模板。",
	-- Answers whispers with your Auto-response and adds your loot rules to the invites you send. Click to open the Raid manager.
	RAID_AUTO_RESPOND_INDICATOR_TOOLTIP = "用你的自动回复回应悄悄话，并在你发送的邀请末尾附上你的战利品规则。点击以打开团队管理。",
	-- Send loot rules
	RAID_SEND_LOOT_RULES = "发送战利品规则",
	-- Post your loot rules in party or raid chat.
	RAID_SEND_LOOT_RULES_TOOLTIP = "在小队或团队聊天中发布你的战利品规则。",
	-- Send loot rules has nothing to send: tick a loot rule in Raid settings, or fill in its text.
	RAID_SEND_LOOT_RULES_NOTHING = "“发送战利品规则”没有可发送的内容：请在团队设置中勾选一条战利品规则，或填写它的文本。",
	-- Join a party or raid to send your loot rules.
	RAID_SEND_LOOT_RULES_SOLO = "加入小队或团队后才能发送你的战利品规则。",
	-- Your loot rules can't be sent during a boss fight or while the game hides chat.
	RAID_SEND_LOOT_RULES_LOCKED = "首领战期间或游戏隐藏聊天时，无法发送你的战利品规则。",
	-- Apply groups
	RAID_APPLY_GROUPS = "应用小队",
	-- Move everyone in your raid into the group the Raid groups grid shows them in.
	RAID_APPLY_GROUPS_TOOLTIP = "将团队中的每个人移动到团队队伍中显示的小队。",
	-- Join a raid to move its players into groups.
	RAID_APPLY_GROUPS_NOT_RAID = "加入团队后才能把玩家移动到各自的小队。",
	-- Only the raid leader or an assistant can move players into groups.
	RAID_APPLY_GROUPS_NOT_LEADER = "只有团队领袖或团队助理才能把玩家移动到各自的小队。",
	-- Moving players into their groups...
	RAID_APPLY_GROUPS_MOVING = "正在把玩家移动到各自的小队……",
	-- Some players in your raid can't be read yet. Try again in a moment.
	RAID_APPLY_GROUPS_UNREAD = "暂时无法读取团队中的部分玩家。请稍后再试。",
	-- Everyone is already in their group.
	RAID_APPLY_GROUPS_IN_PLACE = "所有人都已在自己的小队中。",
	-- Groups can't be changed during combat or a boss fight.
	RAID_APPLY_GROUPS_COMBAT = "战斗中或首领战期间无法调整小队。",
	-- Groups can't be changed while these players are in combat:
	RAID_APPLY_GROUPS_IN_COMBAT = "以下玩家正在战斗中，无法调整小队：",
	-- %s stopped before everyone was in their group.
	RAID_APPLY_GROUPS_STOPPED_FORMAT = "%s在所有人进入自己的小队之前停止了。",
	-- My templates
	MY_TEMPLATES = "我的模板",
	-- Save new template
	SAVE_NEW_TEMPLATE = "保存新模板",
	-- Reset raid
	RESET_RAID = "重设团队",
	-- Name your new template:
	RAID_TEMPLATE_PROMPT = "为新的模板命名：",
	-- My templates holds up to %d templates. Delete one to save a new template.
	RAID_TEMPLATES_FULL_FORMAT = "我的模板最多可保存%d个。删除一个才能保存新的模板。",
	-- Type a name for your new template.
	RAID_TEMPLATE_EMPTY = "输入新模板的名称。",
	-- Use at most %d letters.
	RAID_TEMPLATE_TOO_LONG_FORMAT = "最多只能使用%d个字。",
	-- You already have a template named "%s". It will be overwritten.
	RAID_TEMPLATE_OVERWRITE_WARNING_FORMAT = "你已经有名为“%s”的模板。它将被覆盖。",
	-- template "%s" saved.
	RAID_TEMPLATE_SAVED_FORMAT = "已保存模板“%s”。",
	-- template "%s" overwritten.
	RAID_TEMPLATE_OVERWRITTEN_FORMAT = "已覆盖模板“%s”。",
	-- template "%s" applied.
	RAID_TEMPLATE_APPLIED_FORMAT = "已应用模板“%s”。",
	-- template "%s" deleted.
	RAID_TEMPLATE_DELETED_FORMAT = "已删除模板“%s”。",
	-- Reset Raid settings and Raid groups to their defaults?
	RESET_RAID_CONFIRM = "将团队设置和团队队伍重设为默认值？",
	-- The Raid groups grid (machine drafts, for a native speaker to review).
	-- Group %d (Blizzard's GROUP_NUMBER)
	RAID_GROUP_NUMBER_FORMAT = "小队%d",
	-- 1 player is not visible due to the raid size.
	RAID_NOT_VISIBLE_ONE = "因团队规模限制，有1名玩家未显示。",
	-- %d players are not visible due to the raid size.
	RAID_NOT_VISIBLE_FORMAT = "因团队规模限制，有%d名玩家未显示。",
	-- Choose a bigger Raid size in Raid settings to see them.
	RAID_NOT_VISIBLE_TOOLTIP = "在团队设置中选择更大的团队规模即可看到他们。",
	-- Any
	RAID_CELL_ANY = "任何人",
	-- %s (%s): a class and its role
	RAID_CELL_CLASS_ROLE_FORMAT = "%s（%s）",
	-- %s: %s, a role and the picks a cell wants ("Damage: Warrior, Hunter")
	RAID_CELL_ROLE_PICKS_FORMAT = "%s：%s",
	-- ", ", between two picks
	RAID_CELL_PICKS_SEPARATOR = "、",
	-- Role (Blizzard's ROLE)
	RAID_CELL_ROLE = "职责",
	-- Classes
	RAID_CELL_CLASSES = "职业",
	-- Reset cell
	RAID_CELL_RESET = "重置此格",
	-- Set role to %s (the role's icon, then its word)
	RAID_CELL_SET_ROLE_FORMAT = "设置职责：%s",
	-- Click to choose what this cell wants.
	RAID_CELL_CLICK_TO_CHANGE = "点击选择此格需要的对象。",
	-- This cell wants %s.
	RAID_MEMBER_WANTS_FORMAT = "此格需要%s。",
	-- No role chosen yet.
	RAID_MEMBER_NO_ROLE = "尚未选择职责。",
	-- Offline (Blizzard's PLAYER_OFFLINE)
	RAID_MEMBER_OFFLINE = "离线",
	-- Drag to move this player in your plan.
	RAID_MEMBER_DRAG_HINT = "拖拽以在你的计划中移动此玩家。",
	-- %s's role will be set to %s when combat ends.
	RAID_ROLE_AFTER_COMBAT_FORMAT = "战斗结束后，%s的职责将设为%s。",
	-- Arms Warrior
	RAID_SPEC_WARRIOR_ARMS = "武器战士",
	-- Fury Warrior
	RAID_SPEC_WARRIOR_FURY = "狂怒战士",
	-- Protection Warrior
	RAID_SPEC_WARRIOR_PROTECTION = "防护战士",
	-- Holy Paladin
	RAID_SPEC_PALADIN_HOLY = "神圣圣骑士",
	-- Protection Paladin
	RAID_SPEC_PALADIN_PROTECTION = "防护圣骑士",
	-- Retribution Paladin
	RAID_SPEC_PALADIN_RETRIBUTION = "惩戒圣骑士",
	-- Beast Mastery Hunter
	RAID_SPEC_HUNTER_BEAST_MASTERY = "野兽控制猎人",
	-- Marksmanship Hunter
	RAID_SPEC_HUNTER_MARKSMANSHIP = "射击猎人",
	-- Survival Hunter
	RAID_SPEC_HUNTER_SURVIVAL = "生存猎人",
	-- Assassination Rogue
	RAID_SPEC_ROGUE_ASSASSINATION = "刺杀潜行者",
	-- Combat Rogue
	RAID_SPEC_ROGUE_COMBAT = "战斗潜行者",
	-- Subtlety Rogue
	RAID_SPEC_ROGUE_SUBTLETY = "敏锐潜行者",
	-- Discipline Priest
	RAID_SPEC_PRIEST_DISCIPLINE = "戒律牧师",
	-- Holy Priest
	RAID_SPEC_PRIEST_HOLY = "神圣牧师",
	-- Shadow Priest
	RAID_SPEC_PRIEST_SHADOW = "暗影牧师",
	-- Elemental Shaman
	RAID_SPEC_SHAMAN_ELEMENTAL = "元素萨满祭司",
	-- Enhancement Shaman
	RAID_SPEC_SHAMAN_ENHANCEMENT = "增强萨满祭司",
	-- Restoration Shaman
	RAID_SPEC_SHAMAN_RESTORATION = "恢复萨满祭司",
	-- Arcane Mage
	RAID_SPEC_MAGE_ARCANE = "奥术法师",
	-- Fire Mage
	RAID_SPEC_MAGE_FIRE = "火焰法师",
	-- Frost Mage
	RAID_SPEC_MAGE_FROST = "冰霜法师",
	-- Affliction Warlock
	RAID_SPEC_WARLOCK_AFFLICTION = "痛苦术士",
	-- Demonology Warlock
	RAID_SPEC_WARLOCK_DEMONOLOGY = "恶魔学识术士",
	-- Destruction Warlock
	RAID_SPEC_WARLOCK_DESTRUCTION = "毁灭术士",
	-- Balance Druid
	RAID_SPEC_DRUID_BALANCE = "平衡德鲁伊",
	-- Feral Druid (Tank)
	RAID_SPEC_DRUID_FERAL_TANK = "野性战斗德鲁伊（坦克）",
	-- Feral Druid (Damage)
	RAID_SPEC_DRUID_FERAL_DAMAGE = "野性战斗德鲁伊（伤害输出）",
	-- Restoration Druid
	RAID_SPEC_DRUID_RESTORATION = "恢复德鲁伊",
	-- Open LFG Forever
	BINDING_OPEN_WINDOW = "打开LFG Forever",
	-- Keybindings (Blizzard's zhCN SETTINGS_KEYBINDINGS_LABEL)
	KEYBINDINGS = "快捷键",
	-- Set the key on Blizzard's Keybindings page.
	SETTINGS_KEYBINDING_TOOLTIP = "在暴雪的快捷键页面设置按键。",
	-- Player ratings
	PLAYER_RATINGS = "玩家评价",
	-- Enable player ratings
	SETTINGS_ENABLE_PLAYER_RATINGS_LABEL = "启用玩家评价",
	-- Rate recent allies on how they behaved and played, so next time you know who to invite and who to avoid.
	SETTINGS_PLAYER_RATINGS_TOOLTIP = "按行为和表现评价近期往来的玩家，下次就知道该邀请谁、该避开谁。",
	-- Ask for a note when rating
	SETTINGS_ASK_FOR_PLAYER_NOTE_LABEL = "评价时询问备注",
	-- After you rate a player with the stars, open a box to write a note about them.
	SETTINGS_ASK_FOR_PLAYER_NOTE_TOOLTIP = "用星星评价玩家后，打开一个窗口，为其写下备注。",
	-- core/onestarwarning.lua: the popup when a player you rated 1 star is in
	-- your group, its chat lines, and the settings row that turns it off.
	-- A 1-star player is in your group (the popup's title)
	ONE_STAR_WARNING_TITLE = "队伍中有1颗星玩家",
	-- Player (a label; the player's name is beside it)
	ONE_STAR_WARNING_PLAYER = "玩家",
	-- Rating (a label; the three stars are beside it)
	ONE_STAR_WARNING_RATING = "评价",
	-- Note (a label; your note about the player is beside it)
	ONE_STAR_WARNING_NOTE = "备注",
	-- No note (in grey, in the note's place, for a player with none)
	ONE_STAR_WARNING_NO_NOTE = "无备注",
	-- Don't show this again (the popup's checkbox; Blizzard's CONFIRM_POPUP_DONT_SHOW_AGAIN)
	ONE_STAR_WARNING_DONT_SHOW = "不再显示",
	-- Send to chat (the popup's button)
	ONE_STAR_WARNING_SEND = "发送到聊天",
	-- %s is no longer rated 1 star, so nothing was sent. (after "LFG Forever: ")
	ONE_STAR_WARNING_NOT_ONE_STAR_FORMAT = "%s的评价已不是1颗星，因此没有发送任何内容。",
	-- Join a party or raid to send your rating. (after "LFG Forever: ")
	ONE_STAR_WARNING_SEND_SOLO = "加入小队或团队后才能发送你的评价。",
	-- Your rating can't be sent during a boss fight or while the game hides chat. (after "LFG Forever: ")
	ONE_STAR_WARNING_SEND_LOCKED = "首领战期间或游戏隐藏聊天时，无法发送你的评价。",
	-- Warn about 1-star players
	SETTINGS_WARN_ABOUT_ONE_STAR_LABEL = "警告1颗星玩家",
	-- Shows a popup when a player you rated 1 star is in your group, whether they join you or you join them. Not shown during combat.
	SETTINGS_WARN_ABOUT_ONE_STAR_TOOLTIP = "你评为1颗星的玩家在你的队伍中时，显示提示窗口，无论是对方加入你还是你加入对方。战斗中不会显示。",
	-- Show minimap button
	SETTINGS_MINIMAP_BUTTON_LABEL = "显示小地图按钮",
	-- Show a button on the edge of the minimap that opens and closes LFG Forever. Drag it to move it. /lfg works either way.
	SETTINGS_MINIMAP_BUTTON_TOOLTIP = "在小地图边缘显示一个打开和关闭LFG Forever的按钮。拖拽即可移动。无论是否显示，都可以使用/lfg。",
	-- Enable chat messages
	SETTINGS_ENABLE_CHAT_MESSAGES_LABEL = "启用聊天信息",
	-- Shows LFG Forever's messages in your chat, including the load message. Whispers you send are not affected.
	SETTINGS_CHAT_MESSAGES_TOOLTIP = "在你的聊天窗口中显示LFG Forever的信息，包括加载信息。你发送的悄悄话不受影响。",
	-- Show character links
	SETTINGS_SHOW_CHARACTER_LINKS_LABEL = "显示角色链接",
	-- Shows View character armory and View Warcraft Logs in the right-click menus.
	SETTINGS_SHOW_CHARACTER_LINKS_TOOLTIP = "在右键菜单中显示“在英雄榜查看角色”和“查看Warcraft Logs”。",
	-- Character link region
	SETTINGS_CHARACTER_LINK_REGION_LABEL = "角色链接地区",
	-- Which region View character armory and View Warcraft Logs link to. Auto uses your game's region.
	SETTINGS_CHARACTER_LINK_REGION_TOOLTIP = "“在英雄榜查看角色”和“查看Warcraft Logs”链接的地区。自动会使用你游戏的地区。",
	-- Auto
	ARMORY_REGION_AUTO = "自动",
	-- Americas
	ARMORY_REGION_US = "美洲",
	-- Europe (Blizzard's own EUROPE, as the zhCN client has it)
	ARMORY_REGION_EU = "欧洲",
	-- Korea (Blizzard's own KOREA, as the zhCN client has it)
	ARMORY_REGION_KR = "韩国",
	-- Taiwan (Blizzard's own TAIWAN, as the zhCN client has it)
	ARMORY_REGION_TW = "中国台湾",
	-- LFG Forever is also available in other languages. Each one is a separate addon on CurseForge, for example "%s".
	SETTINGS_LANGUAGE_PACKS_FORMAT = "LFG Forever也有其他语言版本。每种语言都是CurseForge上的一个独立插件，例如“%s”。",
	-- Found a bug or have an idea?
	SETTINGS_REPORT_BUG_LABEL = "发现错误或有好点子？",
	-- Tell us on Discord.
	SETTINGS_REPORT_BUG_TOOLTIP = "在Discord上告诉我们。",
	-- Copy the link with Ctrl+C and paste it into your browser.
	REPORT_BUG_POPUP_TEXT = "按Ctrl+C复制链接，然后粘贴到你的浏览器中。",
	-- Report a bug
	REPORT_BUG = "报告错误",
	-- Copy the name with Ctrl+C.
	COPY_CHARACTER_NAME_POPUP_TEXT = "按Ctrl+C复制名称。",
	-- View character armory (the three lists' right-click menu)
	VIEW_ARMORY = "在英雄榜查看角色",
	-- View Warcraft Logs (under it; the site's name stays)
	VIEW_WARCRAFT_LOGS = "查看Warcraft Logs",
	-- Tell %s:  (Blizzard's own CHAT_WHISPER_SEND, as the zhCN client has it)
	WHISPER_POPUP_PROMPT_FORMAT = "告诉%s： ",
	-- Send (Blizzard's own SEND_LABEL, as the zhCN client has it)
	WHISPER_POPUP_SEND = "发送",
	-- Your whisper can't be sent during a boss fight or while the game hides chat.
	WHISPER_POPUP_SEND_LOCKED = "首领战期间或游戏隐藏聊天时，无法发送你的悄悄话。",
	-- Collapse (Compact mode's toggle; Blizzard's own CONTEXT_ACTION_LABEL_COLLAPSE, as the zhCN client has it)
	COMPACT_COLLAPSE = "收起",
	-- Hide the filters, whispers and player ratings to make the window narrower. Your filters still apply.
	COMPACT_COLLAPSE_TOOLTIP = "隐藏筛选条件和悄悄话以缩小窗口。你的筛选条件仍然有效。",
	-- Expand (Blizzard's own CONTEXT_ACTION_LABEL_EXPAND, as the zhCN client has it)
	COMPACT_EXPAND = "展开",
	-- Show the filters, whispers and player ratings again.
	COMPACT_EXPAND_TOOLTIP = "再次显示筛选条件和悄悄话。",
	-- The filters are hidden, but they are still used in your search.
	COMPACT_FILTERS_TOOLTIP = "筛选条件已隐藏，但仍会用于你的搜索。",
	-- Export ratings and notes
	SETTINGS_EXPORT_RATINGS_LABEL = "导出评价和备注",
	-- Puts all your ratings and notes into one string to copy and share. Other players can add it with the Import button below.
	SETTINGS_EXPORT_RATINGS_TOOLTIP = "将你所有的评价和备注放进一段文本，方便复制和分享。其他玩家可以用下方的“导入”按钮添加。",
	-- Export
	EXPORT = "导出",
	-- Import ratings and notes
	SETTINGS_IMPORT_RATINGS_LABEL = "导入评价和备注",
	-- Paste a string from another player to add their ratings and notes. Your own ratings and notes will not change.
	SETTINGS_IMPORT_RATINGS_TOOLTIP = "粘贴其他玩家分享的文本，以添加其中的评价和备注。你自己的评价和备注不会改变。",
	-- Import
	IMPORT = "导入",
	-- Player ratings and notes
	SETTINGS_RESET_PLAYER_RATINGS_LABEL = "玩家评价和备注",
	-- Delete every rating and note you gave to other players, on all your characters.
	SETTINGS_RESET_PLAYER_RATINGS_TOOLTIP = "删除你在所有角色上给其他玩家的每一条评价和备注。",
	-- Window scale
	SETTINGS_WINDOW_SCALE_LABEL = "窗口缩放",
	-- Makes the LFG Forever window and its text bigger or smaller. Tooltips, menus and popups keep the game's size.
	SETTINGS_WINDOW_SCALE_TOOLTIP = "放大或缩小LFG Forever窗口及其文字。鼠标提示、菜单和弹出窗口保持游戏的大小。",
	-- Window position and size
	SETTINGS_RESET_WINDOW_LABEL = "窗口位置和大小",
	-- Move the LFG Forever window back to where it first opened, at its original size.
	SETTINGS_RESET_WINDOW_TOOLTIP = "将LFG Forever窗口移回首次打开时的位置，并恢复原始大小。",
	-- Miscellaneous
	MISCELLANEOUS = "其它",
	-- Reset
	RESET = "重置",
	-- Close
	CLOSE = "关闭",

	-- core/listpanel.lua
	-- Ask to Join
	ASK_TO_JOIN = "申请加入",
	-- Ask to join again
	ASK_TO_JOIN_AGAIN = "重新申请加入",
	-- Group Invite
	GROUP_INVITE = "组队邀请",
	-- Send Message
	SEND_MESSAGE = "发送信息",
	-- Suggest Invite
	SUGGEST_INVITE = "提议邀请",
	-- Report Advertisement
	REPORT_ADVERTISEMENT = "举报广告",
	-- Your party is full.
	PARTY_FULL = "你的队伍已经满了",
	-- Hide this player
	HIDE_PLAYER = "隐藏此玩家",
	-- Hide this group
	HIDE_GROUP = "隐藏此队伍",
	-- Delist
	DELIST = "移出列表",
	-- Bosses Defeated:
	BOSSES_DEFEATED = "击败首领：",
	-- Lvl (Blizzard's zhCN LEVEL_ABBR is the Latin "Lvl")
	LEVEL_ABBR = "Lvl",
	-- %d |4activity:activities;
	ACTIVITY_COUNT_FORMAT = "%d项活动",
	-- Searching...
	SEARCHING = "搜寻中……",
	-- Players
	LIST_DIVIDER_PLAYERS = "玩家",
	-- Groups
	LIST_DIVIDER_GROUPS = "队伍",
	-- Collapse the Groups list
	LIST_COLLAPSE_GROUPS = "收起队伍列表",
	-- Collapse the Players list
	LIST_COLLAPSE_PLAYERS = "收起玩家列表",
	-- Expand the Groups list
	LIST_EXPAND_GROUPS = "展开队伍列表",
	-- Expand the Players list
	LIST_EXPAND_PLAYERS = "展开玩家列表",
	-- No groups found. If you can't find what you're looking for, consider starting a group.
	NO_RESULTS = "未找到队伍。如果你找不到想要的队伍，可以自己创建一支。",
	-- Search Failed. Please wait a moment and try again.
	SEARCH_FAILED = "搜索失败。请稍后再试。",
	-- Listings are hidden during boss fights. Click Search after the fight.
	LISTINGS_HIDDEN = "首领战期间，列出的信息会被隐藏。战斗结束后请点击“搜索”。",

	-- core/whisperlog.lua
	-- Whispers
	WHISPERS_TAB_TITLE = "悄悄话",
	-- Messages from players
	WHISPERS_SECTION_TITLE = "玩家发来的消息",
	-- Location
	LOCATION = "所在地区",
	-- Not found
	LOCATION_NOT_FOUND = "找不到",
	-- Look up where this player is now, with /who.
	LOCATION_TOOLTIP = "用/who查询这名玩家现在的所在地区。",
	-- Looked up %s ago. Click to look again.
	LOCATION_LOOKED_UP_FORMAT = "%s前查询过。点击以再次查询。",
	-- No whispers yet.
	NO_WHISPERS = "还没有收到悄悄话。",
	-- Remove
	REMOVE = "移除",
	-- Invite
	INVITE = "邀请",
	-- ...
	CONTINUED = "……",

	-- core/playerratings.lua
	-- Recent allies
	RECENT_ALLIES_SECTION_TITLE = "近期往来",
	-- No recent allies yet.
	NO_RECENT_ALLIES = "还没有近期往来的玩家。",
	-- Recent Allies are not available.
	RECENT_ALLIES_UNAVAILABLE = "近期往来功能无法使用。",
	-- Open %s > %s to load your allies. (Friends, Recent Allies)
	RECENT_ALLIES_NOT_READY_FORMAT = "打开%s > %s以载入你的近期往来。",
	-- Friends
	FRIENDS = "好友",
	-- Recent Allies
	RECENT_ALLIES = "近期往来",
	-- Recent Activities
	RECENT_ACTIVITIES = "最近活动",
	-- %s ago
	RECENT_ALLY_TIME_FORMAT = "%s前",
	-- Level %d  %s  %s (the level, a divider, the race)
	RECENT_ALLY_LEVEL_RACE_FORMAT = "等级 %d  %s  %s",
	-- the note icon, then %s
	RECENT_ALLY_NOTE_FORMAT = "|TInterface\\FriendsFrame\\UI-FriendsFrame-Note:0:0:0:0:1:1:0:1:0:1:255:209:0|t %s",
	-- core/playerratings.lua: a player from LFG Forever's own list of the last
	-- party members, on top of the tab.
	-- Grouped Together (the activity on their second line and in their tooltip)
	PARTY_MEMBER_ACTIVITY = "一起组队",
	-- Level %d (the tooltip's level line)
	PARTY_MEMBER_LEVEL_FORMAT = "等级 %d",
	-- %s joined your party. You rated the player 1 star %s. (a chat line; the
	-- first %s is the name, the second the gold star icon, after "1 star")
	PARTY_ONE_STAR_JOINED_FORMAT = "%s加入了你的队伍。你给这位玩家评了1颗星%s。",
	-- core/playerratings.lua: the rating stars' tooltip, its first line drawn as
	-- the tooltip's title, then one line per rating.
	-- Rated players are marked in red, silver or green in the LFG player listings and the Whispers tab.
	PLAYER_RATING_MARKED = "评价过的玩家会在LFG玩家列表和“悄悄话”标签页中以红色、银色或绿色标示。",
	-- 1 star - I don't want to group with this player
	PLAYER_RATING_ONE_STAR_LINE = "1颗星：我不想和这位玩家组队",
	-- 2 stars - I'm fine grouping with this player
	PLAYER_RATING_TWO_STARS_LINE = "2颗星：我可以和这位玩家组队",
	-- 3 stars - I want to group with this player
	PLAYER_RATING_THREE_STARS_LINE = "3颗星：我想和这位玩家组队",
	-- core/playerratings.lua: Clear player rating, the link, the popup it opens
	-- and the chat line once a rating is cleared. Each %s is the player's name.
	-- Clear player rating (the link on the Recent allies title line)
	CLEAR_PLAYER_RATING = "清除玩家评价",
	-- Enter the player's character name: (the popup's label)
	CLEAR_PLAYER_RATING_PROMPT = "输入玩家的角色名：",
	-- Type a player's name. (why Okay is off: the box is empty)
	CLEAR_PLAYER_RATING_EMPTY = "输入玩家的名称。",
	-- No rating saved for "%s". (why Okay is off: nobody rated that name)
	CLEAR_PLAYER_RATING_UNKNOWN_FORMAT = "“%s”没有已保存的评价。",
	-- rating for "%s" cleared. (after "LFG Forever: ")
	PLAYER_RATING_CLEARED_FORMAT = "已清除“%s”的评价。",
	-- Delete all player ratings and notes?\nRatings: %d. Notes: %d. This can't be undone.
	RESET_PLAYER_RATINGS_CONFIRM_FORMAT = "删除所有玩家评价和备注？\n评价：%d。备注：%d。此操作无法撤销。",
	-- all player ratings and notes deleted. (after "LFG Forever: ")
	PLAYER_RATINGS_DELETED = "已删除所有玩家评价和备注。",
	-- Copy the string with Ctrl+C.\nRatings: %d. Notes: %d. Anyone who imports it sees your notes too.
	EXPORT_RATINGS_POPUP_FORMAT = "按Ctrl+C复制文本。\n评价：%d。备注：%d。导入它的人也会看到你的备注。",
	-- Your ratings and notes are too many to fit in one string.
	EXPORT_RATINGS_TOO_MANY = "你的评价和备注太多，无法放入一段文本。",
	-- Paste the string with Ctrl+V
	IMPORT_RATINGS_HINT = "按Ctrl+V粘贴文本",
	-- New: %d rating(s), %d note(s). (the line above the Import box)
	IMPORT_RATINGS_NEW_FORMAT = "新增：%d条评价，%d条备注。",
	-- Kept as yours: %d rating(s), %d note(s). (its second line)
	IMPORT_RATINGS_KEPT_FORMAT = "保留你的：%d条评价，%d条备注。",
	-- This is not a ratings string from LFG Forever.
	IMPORT_RATINGS_NOT_OURS = "这不是LFG Forever的评价文本。",
	-- This string is from a newer LFG Forever. Update the addon to import it.
	IMPORT_RATINGS_NEWER = "此文本来自更新版本的LFG Forever。请更新插件后再导入。",
	-- Nothing new: you already have all of it.
	IMPORT_RATINGS_NOTHING_NEW = "没有新内容：你已经拥有全部内容。",
	-- imported %d rating(s) and %d note(s). (after "LFG Forever: ")
	RATINGS_IMPORTED_FORMAT = "已导入%d条评价和%d条备注。",

	-- core/playernotes.lua: a player's note, its line in the tooltips, and
	-- Rate a player: the menus' entry and its popup.
	-- Note: (before the note in the tooltips)
	NOTE_COLON = "备注：",
	-- Rate a player (the last entry of the player menus)
	RATE_PLAYER = "评价玩家",
	-- Rate %s (the popup's first line, above the three stars; %s is the
	-- player's name)
	RATE_PLAYER_PROMPT_FORMAT = "评价%s",
	-- Note (optional): (the small label over the popup's note box)
	PLAYER_NOTE_OPTIONAL = "备注（可选）：",

	-- core/rateleavers.lua
	-- Players left your party. Do you want to rate them? %s
	RATE_LEAVERS_FORMAT = "有玩家离开了你的队伍。要评价他们吗？%s",
	-- Rate them
	RATE_LEAVERS_LINK = "评价他们",
	-- turn on %s in the settings to rate players.
	RATE_LEAVERS_TURNED_OFF_FORMAT = "请在设置中开启%s来评价玩家。",

	-- core/filterpanel.lua
	-- Find players
	ROLE_SECTION_TITLE = "寻找玩家",
	-- Find players by class
	CLASS_SECTION_TITLE = "按职业寻找玩家",
	-- Find groups
	GROUP_SECTION_TITLE = "寻找队伍",
	-- Filters still apply
	COLLAPSED_FILTERS_TITLE = "筛选条件仍然有效",
	-- This section is collapsed, but its filters are still used in your search.
	COLLAPSED_FILTERS_TOOLTIP = "此部分已收起，但其中的筛选条件仍会用于你的搜索。",
	-- Filters
	FILTERS_TAB_TITLE = "筛选",
	-- Reset filters (Blizzard's zhCN CONTEXT_ACTION_LABEL_RESET_FILTERS)
	RESET_FILTERS = "重设筛选条件",
	-- Unselect all (Blizzard's zhCN UNCHECK_ALL)
	UNSELECT_ALL = "撤选所有",
	-- Select all (Blizzard's zhCN CHECK_ALL)
	SELECT_ALL = "勾选所有",
	-- Clear chat
	CLEAR_CHAT = "清除悄悄话",
	-- Player level range
	LEVEL_RANGE_LABEL = "玩家等级范围",
	-- Dungeon distance
	DUNGEON_DISTANCE = "地下城距离",
	-- Near the dungeon
	DUNGEON_DISTANCE_NEAR = "地下城附近",
	-- Within 3 zones
	DUNGEON_DISTANCE_WITHIN_3 = "3个区域以内",
	-- Same continent
	DUNGEON_DISTANCE_CONTINENT = "同一大陆",
	-- Anywhere
	DUNGEON_DISTANCE_ANYWHERE = "任何地方",
	-- How many zones players are from the dungeon's entrance. Players whose location is unknown stay shown.
	DUNGEON_DISTANCE_TOOLTIP = "玩家与地下城入口相隔几个区域。所在地区不明的玩家仍会显示。",
	-- My filters
	MY_FILTERS = "我的筛选条件",
	-- Save new filter
	SAVE_NEW_FILTER = "保存新筛选条件",
	-- Playstyle
	PLAYSTYLE_ROW_LABEL = "游戏风格",
	-- All
	PLAYSTYLE_ALL = "全部",
	-- %d selected
	PLAYSTYLES_SELECTED_FORMAT = "已选择%d种风格",
	-- Languages
	LANGUAGES_ROW_LABEL = "语言",
	-- All
	LANGUAGES_ALL = "全部",
	-- %d selected
	LANGUAGES_SELECTED_FORMAT = "已选择%d种语言",
	-- Default languages are locked by Blizzard. They are always searched and can't be unselected.
	LANGUAGE_LOCKED_BY_BLIZZARD_TOOLTIP = "默认语言由暴雪锁定。它们总会被搜索，也无法取消勾选。",
	-- No languages available.
	LANGUAGES_NONE_AVAILABLE = "没有可用的语言。",
	-- Add to Ask to Join whisper
	ASK_TO_JOIN_ADDITION_PLACEHOLDER = "附加到申请加入悄悄话",
	-- Add to Invite whisper
	INVITE_ADDITION_PLACEHOLDER = "附加到邀请悄悄话",
	-- Temporary text added to the end of your Ask to Join whisper.
	ASK_TO_JOIN_ADDITION_TOOLTIP = "临时文字，会添加到你的申请加入悄悄话的末尾。",
	-- Temporary text added to the end of your Invite whisper.
	INVITE_ADDITION_TOOLTIP = "临时文字，会添加到你的邀请悄悄话的末尾。",
	-- For example: "%s"
	WHISPER_ADDITION_EXAMPLE_FORMAT = "例如：“%s”",
	-- German
	LANGUAGE_NAME_DEDE = "德语",
	-- English
	LANGUAGE_NAME_ENUS = "英语",
	-- Spanish (EU)
	LANGUAGE_NAME_ESES = "西班牙语（欧洲）",
	-- Spanish (Latin American)
	LANGUAGE_NAME_ESMX = "西班牙语（拉丁美洲）",
	-- French
	LANGUAGE_NAME_FRFR = "法语",
	-- Italian
	LANGUAGE_NAME_ITIT = "意大利语",
	-- Korean
	LANGUAGE_NAME_KOKR = "韩语",
	-- Portuguese
	LANGUAGE_NAME_PTBR = "葡萄牙语",
	-- Russian
	LANGUAGE_NAME_RURU = "俄语",
	-- Chinese (Simplified)
	LANGUAGE_NAME_ZHCN = "中文（简体）",
	-- Chinese (Traditional)
	LANGUAGE_NAME_ZHTW = "中文（繁体）",
	-- Tank
	ROLE_TANK = "坦克",
	-- Healer
	ROLE_HEALER = "治疗者",
	-- Damage
	ROLE_DAMAGE = "伤害输出",
	-- Warrior. The class names are the game's zhCN ones; the client builds
	-- them itself (LOCALIZED_CLASS_NAMES_MALE), so no dumped string lists them.
	CLASS_WARRIOR = "战士",
	-- Paladin
	CLASS_PALADIN = "圣骑士",
	-- Hunter
	CLASS_HUNTER = "猎人",
	-- Rogue (zhCN's own sentences say 潜行者: COMBO_POINTS_ROGUE_TOOLTIP)
	CLASS_ROGUE = "潜行者",
	-- Priest
	CLASS_PRIEST = "牧师",
	-- Shaman (in no zhCN sentence: second-hand)
	CLASS_SHAMAN = "萨满祭司",
	-- Mage
	CLASS_MAGE = "法师",
	-- Warlock
	CLASS_WARLOCK = "术士",
	-- Druid
	CLASS_DRUID = "德鲁伊",
	-- Tank role available (Blizzard's zhCN LFG_LIST_NEEDS_TANK)
	GROUP_TANK_AVAILABLE = "坦克职责可用",
	-- Healer role available (LFG_LIST_NEEDS_HEALER)
	GROUP_HEALER_AVAILABLE = "治疗者职责可用",
	-- Damage role available (LFG_LIST_NEEDS_DAMAGE)
	GROUP_DAMAGE_AVAILABLE = "伤害输出职责可用",
	-- Has tank (LFG_LIST_HAS_TANK)
	GROUP_HAS_TANK = "已有坦克",
	-- Has healer (LFG_LIST_HAS_HEALER)
	GROUP_HAS_HEALER = "已有治疗者",
	GROUP_NO_BOSSES_DEFEATED = "未击败首领",
	GROUP_NO_BOSSES_DEFEATED_TOOLTIP = "显示未击败首领的队伍。",
	-- No bosses defeated (Find players)
	PLAYER_NO_BOSSES_DEFEATED = "未击败首领",
	-- Show players without defeated bosses.
	PLAYER_NO_BOSSES_DEFEATED_TOOLTIP = "显示未击败首领的玩家。",
	-- No groups with...
	GROUP_CLASSES_NONE = "排除职业……",
	-- No %s
	GROUP_CLASSES_ONE_FORMAT = "排除%s",
	-- No %d classes
	GROUP_CLASSES_COUNT_FORMAT = "排除%d种职业",
	-- Show groups without chosen classes.
	GROUP_CLASSES_TOOLTIP = "显示没有所选职业的队伍。",
	-- Show groups without %s.
	GROUP_CLASSES_EXCLUDED_TOOLTIP_FORMAT = "显示没有%s的队伍。",
	-- ", " (between the classes in the sentence above)
	GROUP_CLASSES_LIST_SEPARATOR = "、",
	-- " or " (before the last class)
	GROUP_CLASSES_LIST_LAST_SEPARATOR = "或",
	-- Chinese has no plural: the class names below are the names above.
	-- Warriors
	CLASS_PLURAL_WARRIOR = "战士",
	-- Paladins
	CLASS_PLURAL_PALADIN = "圣骑士",
	-- Hunters
	CLASS_PLURAL_HUNTER = "猎人",
	-- Rogues
	CLASS_PLURAL_ROGUE = "潜行者",
	-- Priests
	CLASS_PLURAL_PRIEST = "牧师",
	-- Shamans
	CLASS_PLURAL_SHAMAN = "萨满祭司",
	-- Mages
	CLASS_PLURAL_MAGE = "法师",
	-- Warlocks
	CLASS_PLURAL_WARLOCK = "术士",
	-- Druids
	CLASS_PLURAL_DRUID = "德鲁伊",
	-- Has class
	GROUP_WITH_CLASSES_NONE = "已有职业",
	-- Has %s
	GROUP_WITH_CLASSES_HAS_FORMAT = "已有%s",
	-- Has %d classes
	GROUP_WITH_CLASSES_COUNT_FORMAT = "已有%d种职业",
	-- Show groups with chosen classes.
	GROUP_WITH_CLASSES_TOOLTIP = "显示有所选职业的队伍。",
	-- Show groups with %s.
	GROUP_WITH_CLASSES_REQUIRED_TOOLTIP_FORMAT = "显示有%s的队伍。",
	-- ", " (between the classes in the sentence above)
	GROUP_WITH_CLASSES_LIST_SEPARATOR = "、",
	-- " and " (before the last class)
	GROUP_WITH_CLASSES_LIST_LAST_SEPARATOR = "和",
	-- Chinese has no plural: the class names below are the names above, after
	-- 已有 as in 已有坦克.
	-- Warrior
	CLASS_HAS_WARRIOR = "战士",
	-- Paladin
	CLASS_HAS_PALADIN = "圣骑士",
	-- Hunter
	CLASS_HAS_HUNTER = "猎人",
	-- Rogue
	CLASS_HAS_ROGUE = "潜行者",
	-- Priest
	CLASS_HAS_PRIEST = "牧师",
	-- Shaman
	CLASS_HAS_SHAMAN = "萨满祭司",
	-- Mage
	CLASS_HAS_MAGE = "法师",
	-- Warlock
	CLASS_HAS_WARLOCK = "术士",
	-- Druid
	CLASS_HAS_DRUID = "德鲁伊",
	-- Chinese has no plural: the class names below are the names above.
	-- Warriors
	CLASS_WITH_WARRIOR = "战士",
	-- Paladins
	CLASS_WITH_PALADIN = "圣骑士",
	-- Hunters
	CLASS_WITH_HUNTER = "猎人",
	-- Rogues
	CLASS_WITH_ROGUE = "潜行者",
	-- Priests
	CLASS_WITH_PRIEST = "牧师",
	-- Shamans
	CLASS_WITH_SHAMAN = "萨满祭司",
	-- Mages
	CLASS_WITH_MAGE = "法师",
	-- Warlocks
	CLASS_WITH_WARLOCK = "术士",
	-- Druids
	CLASS_WITH_DRUID = "德鲁伊",
	-- None
	CATEGORY_NONE = "无",
	-- (%d) (Blizzard's zhCN, with ASCII parentheses)
	LEVEL_SINGLE_FORMAT = "(%d)",
	-- (%d - %d)
	LEVEL_RANGE_FORMAT = "(%d - %d)",
	-- Search
	SEARCH = "搜索",
	-- Search Again
	SEARCH_AGAIN = "重新搜索",
	-- Name your new filter:
	MY_FILTER_PROMPT = "为新的筛选条件命名：",
	-- My filters holds up to %d filters. Delete one to save a new filter.
	MY_FILTERS_FULL_FORMAT = "我的筛选条件最多可保存%d个。删除一个才能保存新的筛选条件。",
	-- Type a name for your new filter.
	MY_FILTER_EMPTY = "输入新筛选条件的名称。",
	-- Use at most %d letters.
	MY_FILTER_TOO_LONG_FORMAT = "最多只能使用%d个字。",
	-- You already have a filter named "%s". It will be overwritten.
	MY_FILTER_OVERWRITE_WARNING_FORMAT = "你已经有名为“%s”的筛选条件。它将被覆盖。",
	-- filter "%s" saved.
	MY_FILTER_SAVED_FORMAT = "已保存筛选条件“%s”。",
	-- filter "%s" overwritten.
	MY_FILTER_OVERWRITTEN_FORMAT = "已覆盖筛选条件“%s”。",
	-- filter "%s" applied. Click Search to use it.
	MY_FILTER_APPLIED_FORMAT = "已应用筛选条件“%s”。点击“搜索”来使用。",
	-- filter "%s" deleted.
	MY_FILTER_DELETED_FORMAT = "已删除筛选条件“%s”。",
	-- Okay
	OKAY = "确定",
	-- Cancel
	CANCEL = "取消",
	-- Delete
	DELETE = "删除",
	-- Role Check (Blizzard's zhCN ROLE_POLL)
	ROLE_CHECK = "职责确认",
	-- Only your group leader can initiate a Role Check. (zhCN's own wording,
	-- 职责检查, differs from the button's 职责确认; both are Blizzard's.)
	ROLE_CHECK_ONLY_LEADER = "只有你的队伍领袖才能进行职责检查。",
	-- Settings
	SETTINGS = "设置",
	-- Filter by activity (Blizzard's zhCN, 过滤 as Blizzard writes it here)
	ACTIVITY_HEADER_DEFAULT = "按活动过滤",
	-- %d |4activity:activities; selected
	ACTIVITY_HEADER_FORMAT = "已选择%d项活动",
	-- No results found
	ACTIVITY_SEARCH_NO_RESULTS = "没有找到相关结果",
	-- Set Favorite
	SET_FAVORITE = "设置为偏好",
	-- Remove Favorite
	REMOVE_FAVORITE = "从偏好中移除",
	-- Favorites are listed at the top of this list.
	FAVORITES_LISTED_AT_TOP = "偏好会显示在此列表的最上方。",
	-- %s is no longer offered at your level and was unselected. If you still want to join %s, turn on "%s" in the settings.
	ACTIVITY_NO_LONGER_OFFERED_FORMAT = "%s已不再提供给你的等级，已取消选择。如果你仍想加入%s，请在设置中开启“%s”。",
	-- %s are no longer offered at your level and were unselected. If you still want to join them, turn on "%s" in the settings.
	ACTIVITIES_NO_LONGER_OFFERED_FORMAT = "%s已不再提供给你的等级，已取消选择。如果你仍想加入这些活动，请在设置中开启“%s”。",
	-- ", " (between the activities in the sentence above)
	ACTIVITY_LIST_SEPARATOR = "、",
	-- " and " (before the last one)
	ACTIVITY_LIST_LAST_SEPARATOR = "和",
	-- %d more (after three names: "A, B, C and 2 more")
	ACTIVITY_LIST_MORE_FORMAT = "其他%d项",
	-- Category
	CATEGORY = "分类",

	-- core/window.lua
	-- the group finder can't be opened during combat.
	COMBAT_WINDOW = "战斗中无法打开寻求组队。",
	-- Create Listing
	TAB_CREATE_LISTING = "创建列表",
	-- Group Browser
	TAB_GROUP_BROWSER = "队伍浏览器",
	-- Who List
	TAB_WHO_LIST = "名单列表",

	-- core/minimap.lua
	-- Left-click to open or close.
	MINIMAP_LEFT_CLICK = "左键点击以打开或关闭。",
	-- Right-click for settings.
	MINIMAP_RIGHT_CLICK = "右键点击以打开设置。",
	-- Drag to move.
	MINIMAP_DRAG = "拖拽以移动。",
}
