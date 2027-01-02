local addon = LFGEnhanced
local Readable = addon.Filters.Readable
local theme = addon.Theme and addon.Theme.colors
local Options = {}
addon.Options = Options

local DEFAULT_TEMPLATE = "inv for [activity], [level] [class] [role]"
local DEFAULT_RECRUIT_TEMPLATE = "[activity]? need [role]"
local LEGACY_RECRUIT_TEMPLATE = "[activity]? need [role]. Have [party]"
local LEGACY_DEFAULT_TEMPLATE = "[level] [class] looking to join [activity] as [role]. Could I get an invite?"
local ENGLISH_CLASSES = { DRUID = "Druid", HUNTER = "Hunter", MAGE = "Mage", PALADIN = "Paladin",
    PRIEST = "Priest", ROGUE = "Rogue", SHAMAN = "Shaman", WARLOCK = "Warlock", WARRIOR = "Warrior" }
local WHISPER_LANGUAGES = {
    enUS = { name = "English", request = DEFAULT_TEMPLATE, recruit = DEFAULT_RECRUIT_TEMPLATE },
    frFR = { name = "Français", request = "Une place pour [activity] ? [class] [level], [role]", recruit = "[activity] ? Besoin de [role]" },
    ptBR = { name = "Português", request = "Tem vaga para [activity]? [class] nível [level], [role]", recruit = "[activity]? Precisamos de [role]" },
    esES = { name = "Español", request = "¿Hay sitio para [activity]? [class] nivel [level], [role]", recruit = "¿[activity]? Necesitamos [role]" },
    deDE = { name = "Deutsch", request = "Platz für [activity]? [class] Stufe [level], [role]", recruit = "[activity]? Suchen [role]" },
    itIT = { name = "Italiano", request = "Posto per [activity]? [class] livello [level], [role]", recruit = "[activity]? Cerchiamo [role]" },
    ruRU = { name = "Русский", request = "Возьмёте в [activity]? [class] [level], [role]", recruit = "[activity]? Нужен [role]" },
    koKR = { name = "Korean", request = "[activity] 초대 부탁드려요. [level]레벨 [class], [role]", recruit = "[activity] [role] 구해요" },
    zhCN = { name = "Simplified Chinese", request = "求组[activity]，[level]级[class]，[role]", recruit = "[activity]招募[role]" },
    zhTW = { name = "Traditional Chinese", request = "求組[activity]，[level]級[class]，[role]", recruit = "[activity]招募[role]" },
}
WHISPER_LANGUAGES.esMX = { name = "Español (AL)", request = WHISPER_LANGUAGES.esES.request,
    recruit = WHISPER_LANGUAGES.esES.recruit }

-- Only placeholder values use these words; custom message text stays untouched.
local FIELD_WORDS = {
    frFR = { classes = { DRUID="Druide", HUNTER="Chasseur", MAGE="Mage", PALADIN="Paladin", PRIEST="Prêtre",
        ROGUE="Voleur", SHAMAN="Chaman", WARLOCK="Démoniste", WARRIOR="Guerrier" }, tank="Tank", healer="Soigneur", dps="DPS", ["or"]="ou" },
    ptBR = { classes = { DRUID="Druida", HUNTER="Caçador", MAGE="Mago", PALADIN="Paladino", PRIEST="Sacerdote",
        ROGUE="Ladino", SHAMAN="Xamã", WARLOCK="Bruxo", WARRIOR="Guerreiro" }, tank="Tanque", healer="Curador", dps="DPS", ["or"]="ou" },
    esES = { classes = { DRUID="Druida", HUNTER="Cazador", MAGE="Mago", PALADIN="Paladín", PRIEST="Sacerdote",
        ROGUE="Pícaro", SHAMAN="Chamán", WARLOCK="Brujo", WARRIOR="Guerrero" }, tank="Tanque", healer="Sanador", dps="DPS", ["or"]="o" },
    deDE = { classes = { DRUID="Druide", HUNTER="Jäger", MAGE="Magier", PALADIN="Paladin", PRIEST="Priester",
        ROGUE="Schurke", SHAMAN="Schamane", WARLOCK="Hexenmeister", WARRIOR="Krieger" }, tank="Tank", healer="Heiler", dps="DPS", ["or"]="oder" },
    itIT = { classes = { DRUID="Druido", HUNTER="Cacciatore", MAGE="Mago", PALADIN="Paladino", PRIEST="Sacerdote",
        ROGUE="Ladro", SHAMAN="Sciamano", WARLOCK="Stregone", WARRIOR="Guerriero" }, tank="Difensore", healer="Guaritore", dps="DPS", ["or"]="o" },
    ruRU = { classes = { DRUID="Друид", HUNTER="Охотник", MAGE="Маг", PALADIN="Паладин", PRIEST="Жрец",
        ROGUE="Разбойник", SHAMAN="Шаман", WARLOCK="Чернокнижник", WARRIOR="Воин" }, tank="Танк", healer="Лекарь", dps="Боец", ["or"]="или" },
    koKR = { classes = { DRUID="드루이드", HUNTER="사냥꾼", MAGE="마법사", PALADIN="성기사", PRIEST="사제",
        ROGUE="도적", SHAMAN="주술사", WARLOCK="흑마법사", WARRIOR="전사" }, tank="방어 전담", healer="치유 전담", dps="공격 전담", ["or"]="또는" },
    zhCN = { classes = { DRUID="德鲁伊", HUNTER="猎人", MAGE="法师", PALADIN="圣骑士", PRIEST="牧师",
        ROGUE="潜行者", SHAMAN="萨满祭司", WARLOCK="术士", WARRIOR="战士" }, tank="坦克", healer="治疗", dps="伤害输出", ["or"]="或" },
    zhTW = { classes = { DRUID="德魯伊", HUNTER="獵人", MAGE="法師", PALADIN="聖騎士", PRIEST="牧師",
        ROGUE="盜賊", SHAMAN="薩滿", WARLOCK="術士", WARRIOR="戰士" }, tank="坦克", healer="治療者", dps="傷害輸出", ["or"]="或" },
}
FIELD_WORDS.esMX = FIELD_WORDS.esES
local FIELD_ROLE_KEYS = { tank="tank", healer="healer", heals="healer", damage="dps", damager="dps", dps="dps", ["or"]="or" }

local whisperLanguageChoices, availableWhisperLanguages, defaultWhisperLanguage
local function WhisperLanguageChoices()
    if whisperLanguageChoices then return whisperLanguageChoices end
    local choices, available = {}, {}
    -- Whisper text can use all supported locales, independently of region restrictions.
    for _, code in ipairs({ GetLocale(), GetAvailableLocales(true) }) do
        if WHISPER_LANGUAGES[code] and not available[code] then
            choices[#choices + 1], available[code] = code, true
        end
    end
    if #choices == 0 then
        choices[1], available.enUS = "enUS", true
    end
    whisperLanguageChoices, availableWhisperLanguages = choices, available
    defaultWhisperLanguage = available.enUS and "enUS" or choices[1]
    return choices
end
local INVITE_TEMPLATE_VERSION = 2
local CASUAL_ROLES = { tank = "tank", healer = "heals", heals = "heals", damager = "dps", damage = "dps", dps = "dps" }
local MAX_TEMPLATE_BYTES, MAX_WHISPER_BYTES = 1024, 255
local TOKEN_KEYS = { level = true, class = true, role = true, activity = true, location = true }
local TOKENS = { "level", "class", "role", "activity", "location" }
local REQUEST_MESSAGE_ROLES = { AUTO = "Auto", TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }
local RECRUIT_TOKEN_KEYS = { activity = true, role = true, groupsize = true }
local RECRUIT_TOKENS = { "activity", "role", "groupsize" }
local window
local listeners = {}
local FEATURES = {
    { key = "whisperList", label = "Whispers list below Group Finder",
        hint = "Show the Whispers button and your LFG conversations list. Turning this off keeps your saved conversations." },
    { key = "detailsPanel", label = "Chat and group details panel",
        hint = "Show the full panel, keep only group/player information, or hide it. Hidden keeps saved messages; right-click a listing to Whisper in WoW's normal chat." },
    { key = "themedInvites", label = "Themed group invitations",
        hint = "Use the addon's appearance and group details for LFG invitations. Turn off to use Blizzard's normal invitation windows." },
    { key = "inviteWhisper", label = "Send custom whisper with invite",
        hint = "Send your Invite Player whisper when inviting a player." },
    { key = "raidComp", label = "Raid Comp", independent = true,
        hint = "Show the Raid Comp tab and allow sharing and importing compositions." },
    { key = "minimapButton", label = "Hide minimap button", independent = true,
        hint = "Type /lfgo to open Settings and show the button again." },
    { key = "locationColumn", label = "Location column", independent = true,
        hint = "Show distance to the activity in Groups and Players." },
}
local FEATURE_KEYS = {}
for _, feature in ipairs(FEATURES) do FEATURE_KEYS[feature.key] = true end
local DETAILS_PANEL_MODES = { full = "Info + chat", info = "Info only", hidden = "Hidden" }
local HIDE_LISTING_SHORTCUTS = { CTRL = "Ctrl + left mouse",
    ALT = "Alt + left mouse", NONE = "Disabled" }
local INTERFACE_LANGUAGES = { enUS = "English", esES = "Spanish (Spain)", esMX = "Spanish (Latin America)",
    frFR = "French", deDE = "German", ptBR = "Portuguese", ruRU = "Russian",
    zhCN = "Chinese (Simplified)", zhTW = "Chinese (Traditional)", itIT = "Italian", koKR = "Korean", trTR = "Turkish" }
local INTERFACE_LANGUAGE_ORDER = { "enUS", "esES", "esMX", "frFR", "deDE", "ptBR", "ruRU", "zhCN", "zhTW", "itIT", "koKR", "trTR" }
local OPTIONS_WIDTH, OPTIONS_HEIGHT = 1100, 536

-- Saved variables may not have been restored when this file first loads.
-- Getters return defaults without creating or replacing the character database.
local function Database(create)
    local db = Readable(LFGEnhancedCharacterDB, "table")
    if not db and create then
        db = {}
        LFGEnhancedCharacterDB = db
    end
    if not db then return nil end
    local options = Readable(db.options, "table")
    if not options and create then
        options = {}
        db.options = options
    end
    return options
end

local function Normalize(text)
    return text:gsub("[%z\1-\32\127]+", " "):match("^ *(.-) *$")
end

local function ValidateTemplate(value, tokenKeys)
    value = Readable(value, "string")
    if not value then return nil, "Enter an invite message." end
    if #value > MAX_TEMPLATE_BYTES then return nil, "The message template is too long." end
    if value:find("|", 1, true) then return nil, "Use plain text in the message; chat links and formatting are not supported." end
    value = Normalize(value)
    if value == "" then return nil, "Enter an invite message." end
    local unknown, removedParty
    local remaining = value:gsub("%[([^%[%]]+)%]", function(token)
        local key = token:match("^%s*(.-)%s*$"):lower()
        if tokenKeys == RECRUIT_TOKEN_KEYS and key == "party" then removedParty = true end
        if not (tokenKeys or TOKEN_KEYS)[key] then unknown = unknown or token end
        return ""
    end)
    if removedParty then return nil, "Placeholder [party] is no longer supported. Remove it from this message." end
    if unknown then return nil, "Unknown placeholder [" .. unknown .. "]. Choose one of the buttons below." end
    if remaining:find("[%[%]]") then return nil, "Complete each placeholder using matching [ and ] brackets." end
    return value
end

local function Changed(key)
    if type(addon.OnOptionsChanged) == "function" then addon.OnOptionsChanged(key) end
    for listener in pairs(listeners) do listener(key) end
end

function Options:AddListener(listener)
    if type(listener) == "function" then listeners[listener] = true end
end

function Options:RemoveListener(listener)
    listeners[listener] = nil
end

function Options:ResetWindowSize()
    local db = Readable(LFGEnhancedCharacterDB, "table")
    if db then db.browseWidth, db.browseHeight = nil, nil end
    if addon.ResetBrowseSize then addon.ResetBrowseSize() end
end

function Options:ResetDefaults()
    local position = addon.GetBrowseResetPosition and addon.GetBrowseResetPosition()
    local db = Readable(LFGEnhancedCharacterDB, "table")
    if db then
        -- Settings share this table with tutorial progress and update notices.
        -- Conversations live in a separate database and are never touched here.
        for key in pairs(db) do
            if key ~= "tutorial" and key ~= "versionNotice" then db[key] = nil end
        end
    end
    if position then
        if not db then db = {}; LFGEnhancedCharacterDB = db end
        db.browseResetPosition = position
    end
end

function Options:IsFeatureEnabled(key)
    if not FEATURE_KEYS[key] then return false end
    local db = Database(false)
    local features = db and Readable(db.features, "table")
    local enabled = features and Readable(features[key], "boolean")
    if enabled == nil then return key ~= "locationColumn" end
    return enabled
end

function Options:SetFeatures(values)
    values = Readable(values, "table")
    if not values then return false end
    local normalized, changed = {}, nil
    for _, feature in ipairs(FEATURES) do
        local current = self:IsFeatureEnabled(feature.key)
        local value = Readable(values[feature.key])
        -- Keep newer preferences when an older caller only supplies the original four features.
        if value == nil and feature.independent then value = current end
        if type(value) ~= "boolean" then return false end
        normalized[feature.key] = value
        if value ~= current then changed = not changed and feature.independent and feature.key or "features" end
    end
    if changed then
        Database(true).features = normalized
        Changed(changed)
    end
    return true
end

-- A shortcut can change a feature before the Settings window has been built.
function Options:SetFeatureEnabled(key, enabled)
    if not FEATURE_KEYS[key] or type(enabled) ~= "boolean" then return false end
    local values = {}
    for _, item in ipairs(FEATURES) do values[item.key] = self:IsFeatureEnabled(item.key) end
    values[key] = enabled
    if not self:SetFeatures(values) then return false end
    if window and window:IsShown() then window.featureButtons[key]:SetFeatureEnabled(enabled) end
    return true
end

function Options:GetDetailsPanelMode()
    if not self:IsFeatureEnabled("detailsPanel") then return "hidden" end
    local db = Database(false)
    return db and Readable(db.detailsPanelInfoOnly, "boolean") == true and "info" or "full"
end

function Options:SetDetailsPanelMode(mode)
    mode = Readable(mode, "string")
    if not DETAILS_PANEL_MODES[mode] then return false end
    if mode ~= self:GetDetailsPanelMode() then
        local db = Database(true)
        db.features = Readable(db.features, "table") or {}
        db.features.detailsPanel = mode ~= "hidden"
        db.detailsPanelInfoOnly = mode == "info"
        Changed("features")
    end
    return true
end

function Options:GetColorblindMode()
    local db = Database(false)
    return db ~= nil and Readable(db.colorblindMode, "boolean") == true
end

function Options:SetColorblindMode(enabled)
    enabled = Readable(enabled, "boolean")
    if enabled == nil then return false end
    local previous = self:GetColorblindMode()
    Database(true).colorblindMode = enabled
    if previous ~= enabled then Changed("colorblindMode") end
    return true
end

function Options:GetDetachChat()
    local db = Database(false)
    -- Keep the existing opt-in preference; only its presentation/behavior changes.
    return db ~= nil and Readable(db.keepDetailsOpen, "boolean") == true
end

function Options:SetDetachChat(enabled)
    enabled = Readable(enabled, "boolean")
    if enabled == nil then return false end
    if enabled ~= self:GetDetachChat() then
        local db = Database(true)
        db.keepDetailsOpen = enabled
        db.detachedChatGeometry = nil
        Changed("detachChat")
    end
    return true
end

function Options:GetHideListingModifier()
    local db = Database(false)
    local modifier = db and Readable(db.hideListingModifier, "string")
    return modifier and HIDE_LISTING_SHORTCUTS[modifier] and modifier or "CTRL"
end

function Options:SetHideListingModifier(modifier)
    modifier = Readable(modifier, "string")
    if not modifier or not HIDE_LISTING_SHORTCUTS[modifier] then return false end
    if modifier ~= self:GetHideListingModifier() then
        Database(true).hideListingModifier = modifier
        Changed("hideListingModifier")
    end
    return true
end

function Options:IsHideListingClick(button)
    if button ~= "LeftButton" then return false end
    local modifier = self:GetHideListingModifier()
    if modifier == "NONE" then return false end
    return not IsShiftKeyDown()
        and (not not IsControlKeyDown()) == (modifier == "CTRL")
        and (not not IsAltKeyDown()) == (modifier == "ALT")
end

function Options:GetInterfaceLanguage()
    return addon.Locale.GetPreference()
end

function Options:GetTheme()
    local db = Database(false)
    local id = db and Readable(db.theme, "string")
    return addon.Theme and addon.Theme.IsSupported(id) and id or "original"
end

function Options:SetTheme(id)
    id = Readable(id, "string")
    if not addon.Theme or not addon.Theme.IsSupported(id) then return false end
    if id ~= self:GetTheme() then Database(true).theme = id end
    -- The current palette stays fixed until reload: no render, action or preview work.
    return true
end

function Options:SetInterfaceLanguage(language)
    language = Readable(language, "string")
    if not addon.Locale.IsSupported(language) then return false end
    if language ~= self:GetInterfaceLanguage() then
        Database(true).interfaceLanguage = language
        Changed("interfaceLanguage")
    end
    return true
end

function Options:GetWhisperLanguage()
    WhisperLanguageChoices()
    local db = Database(false)
    local language = db and Readable(db.whisperLanguage, "string")
    return language and availableWhisperLanguages[language] and language or defaultWhisperLanguage
end

function Options:SetWhisperLanguage(language)
    WhisperLanguageChoices()
    language = Readable(language, "string")
    if not language or not availableWhisperLanguages[language] then return false end
    if language ~= self:GetWhisperLanguage() then
        Database(true).whisperLanguage = language
        Changed("whisperLanguage")
    end
    return true
end

function Options:GetWhisperFieldLanguage()
    WhisperLanguageChoices()
    local db = Database(false)
    local language = db and Readable(db.whisperFieldLanguage, "string")
    return availableWhisperLanguages[language] and FIELD_WORDS[language] and language or "enUS"
end

function Options:SetWhisperFieldLanguage(language)
    WhisperLanguageChoices()
    language = Readable(language, "string")
    if language ~= "enUS" and not (availableWhisperLanguages[language] and FIELD_WORDS[language]) then return false end
    if language ~= self:GetWhisperFieldLanguage() then
        -- Formatting reads this on demand; do not notify Browse or replace drafts.
        Database(true).whisperFieldLanguage = language
    end
    return true
end

function Options:GetInviteTemplate()
    local db = Database(false)
    local language = self:GetWhisperLanguage()
    if language ~= "enUS" then
        local templates = db and Readable(db.inviteTemplates, "table")
        local saved = templates and Readable(templates[language], "string")
        return saved and Normalize(saved) ~= "" and saved or WHISPER_LANGUAGES[language].request
    end
    local saved = db and Readable(db.inviteTemplate, "string")
    if not saved or Normalize(saved) == "" then return DEFAULT_TEMPLATE end
    -- The activity token replaces the old dungeon alias. Keep the stored text
    -- untouched until Save, and show any other obsolete tokens for correction.
    local migrated = saved:gsub("%[([^%[%]]+)%]", function(token)
        if token:match("^%s*(.-)%s*$"):lower() == "dungeon" then return "[activity]" end
        return "[" .. token .. "]"
    end)
    local version = Readable(db.inviteTemplateVersion, "number")
    if (not version or version < INVITE_TEMPLATE_VERSION)
        and Normalize(migrated) == LEGACY_DEFAULT_TEMPLATE then
        -- Old default copies are not custom wording. Keep reads non-mutating;
        -- an explicit Save records the version and preserves future choices.
        return DEFAULT_TEMPLATE
    end
    return migrated
end

function Options:GetRequestMessageRole()
    local db = Database(false)
    local role = db and Readable(db.requestMessageRole, "string")
    return REQUEST_MESSAGE_ROLES[role] and role or "AUTO"
end

function Options:SetRequestMessageRole(role)
    role = Readable(role, "string")
    if not role or not REQUEST_MESSAGE_ROLES[role] then return false end
    if role ~= self:GetRequestMessageRole() then
        Database(true).requestMessageRole = role ~= "AUTO" and role or nil
        Changed("requestMessageRole")
        if window and window.RefreshRequestMessageRole then window:RefreshRequestMessageRole() end
    end
    return true
end

function Options:SetInviteTemplate(text)
    local normalized, problem = ValidateTemplate(text)
    if not normalized then return false, problem end
    local previous = self:GetInviteTemplate()
    local db = Database(true)
    local language = self:GetWhisperLanguage()
    if language == "enUS" then db.inviteTemplate, db.inviteTemplateVersion = normalized, INVITE_TEMPLATE_VERSION
    else
        db.inviteTemplates = Readable(db.inviteTemplates, "table") or {}
        db.inviteTemplates[language] = normalized
    end
    if previous ~= normalized then Changed("inviteTemplate") end
    return true
end

function Options:GetRecruitTemplate()
    local db = Database(false)
    local language = self:GetWhisperLanguage()
    if language ~= "enUS" then
        local templates = db and Readable(db.recruitTemplates, "table")
        local saved = templates and Readable(templates[language], "string")
        return saved and Normalize(saved) ~= "" and saved or WHISPER_LANGUAGES[language].recruit
    end
    local saved = db and Readable(db.recruitTemplate, "string")
    -- Migrate only the previous default. Custom obsolete text stays visible
    -- for correction, and reading settings never rewrites saved variables.
    if saved == LEGACY_RECRUIT_TEMPLATE then return DEFAULT_RECRUIT_TEMPLATE end
    return saved and Normalize(saved) ~= "" and saved or DEFAULT_RECRUIT_TEMPLATE
end

function Options:SetRecruitTemplate(text)
    local normalized, problem = ValidateTemplate(text, RECRUIT_TOKEN_KEYS)
    if not normalized then return false, problem end
    local previous = self:GetRecruitTemplate()
    local db, language = Database(true), self:GetWhisperLanguage()
    if language == "enUS" then db.recruitTemplate = normalized
    else
        db.recruitTemplates = Readable(db.recruitTemplates, "table") or {}
        db.recruitTemplates[language] = normalized
    end
    if previous ~= normalized then Changed("recruitTemplate") end
    return true
end

local function FormatTemplate(context, normalized, casualClass, casualRole)
    context = Readable(context, "table") or {}
    local fieldLanguage = Options:GetWhisperFieldLanguage()
    local words = FIELD_WORDS[fieldLanguage]
    local missing
    local message = normalized:gsub("%[([^%[%]]+)%]", function(token)
        local key = token:match("^%s*(.-)%s*$"):lower()
        local value = Readable(context[key])
        if type(value) == "number" then value = tostring(value) end
        if type(value) ~= "string" or value == "" then
            missing = missing or key
            return ""
        end
        if key == "activity" and addon.ActivityAliases then
            value = addon.ActivityAliases:ShortName(value, Readable(context.activityID, "number"), fieldLanguage) or value
        elseif key == "class" then
            local classes = words and words.classes or ENGLISH_CLASSES
            value = classes[Readable(context.classToken, "string") or value:upper()]
                or (value == "[class]" and value) or "Player"
            if casualClass and not words then value = value:gsub("[A-Z]", string.lower) end
        elseif key == "role" and words then
            value = value:gsub("[A-Za-z]+", function(word)
                return words[FIELD_ROLE_KEYS[word:lower()]] or word
            end)
        elseif casualRole and key == "role" then
            value = CASUAL_ROLES[value:lower()] or value
        end
        -- Custom literal wording is preserved; only placeholders are filled.
        -- Character and listing names are data, never chat markup or code.
        return Normalize(value:gsub("|", ""))
    end)
    if missing then return nil, "Couldn't fill [" .. missing .. "] for this group. Try checking the listing again." end
    message = Normalize(message)
    if message == "" then return nil, "The invite message is empty." end
    if #message > MAX_WHISPER_BYTES then
        return nil, ("The invite message is %d bytes; shorten it to fit the 255-byte whisper limit."):format(#message)
    end
    return message
end

function Options:FormatInvite(context, template)
    local normalized, problem = ValidateTemplate(template == nil and self:GetInviteTemplate() or template)
    if not normalized then return nil, problem end
    return FormatTemplate(context, normalized, normalized == DEFAULT_TEMPLATE, normalized == DEFAULT_TEMPLATE)
end

function Options:FormatRecruit(context, template, omitActivity)
    local normalized, problem = ValidateTemplate(template == nil and self:GetRecruitTemplate() or template, RECRUIT_TOKEN_KEYS)
    if not normalized then return nil, problem end
    if omitActivity then
        local first = normalized:match("^%[([^%[%]]+)%]")
        local leading = first and first:match("^%s*(.-)%s*$"):lower() == "activity"
        normalized = normalized:gsub("( *)%[([^%[%]]+)%]([,;:?!%.]?)", function(spaces, token, punctuation)
            if token:match("^%s*(.-)%s*$"):lower() == "activity" then
                return punctuation ~= "" and punctuation or spaces
            end
            return spaces .. "[" .. token .. "]" .. punctuation
        end)
        if leading then normalized = normalized:gsub("^[ ,;:?!%.%-]+", "") end
    end
    return FormatTemplate(context, normalized, false, true)
end

local function Call(fn, ...)
    if type(fn) == "function" then
        local ok, value = pcall(fn, ...)
        if ok then return Readable(value) end
    end
end

local function PreviewContext(template)
    local requests = addon.Requests
    local role = requests and type(requests.PlayerRole) == "function" and type(requests.UsesRole) == "function"
        and requests.UsesRole(template) and Call(requests.PlayerRole)
    local classOK, className, classToken = pcall(UnitClass, "player")
    if not classOK then className, classToken = nil, nil end
    local level = Readable(Call(UnitLevel, "player"), "number")
    local activity, activityID
    local entry = C_LFGList and Readable(Call(C_LFGList.GetActiveEntryInfo), "table")
    local ids = entry and Readable(entry.activityIDs, "table")
    if ids then
        activityID = Readable(ids[1], "number")
        local info = activityID and Readable(Call(C_LFGList.GetActivityInfoTable, activityID), "table")
        activity = info and (Readable(info.fullName, "string") or Readable(info.shortName, "string"))
    end
    return { level = level and level > 0 and tostring(level) or "[level]",
        class = Readable(className, "string") or "[class]", classToken = Readable(classToken, "string"), role = role or "[role]",
        activity = activity or "[activity]", activityID = activityID,
        location = addon.Requests and Call(addon.Requests.PlayerLocation, template) }
end

local function RecruitPreviewContext(template)
    local context = addon.Requests and Readable(Call(addon.Requests.BuildRecruitContext, nil, template), "table") or {}
    return { activity = Readable(context.activity, "string") or "[activity]", activityID = Readable(context.activityID, "number"),
        role = Readable(context.role, "string") or "[role]",
        groupsize = Readable(context.groupsize, "number") or "[groupsize]" }
end

local function Font(name, fallback, size)
    if not _G[name] then
        local font = CreateFont(name)
        font:CopyFontObject(addon.Locale.Font(fallback))
        font:SetFontHeight(size)
    end
    return name
end

local function Label(parent, text, font)
    local label = parent:CreateFontString(nil, "ARTWORK", font)
    label:SetText(text)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    return label
end

local function FrameBorder(parent, r, g, b)
    parent:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
    if theme and theme.border and not r then parent:SetBackdropBorderColor(unpack(theme.border))
    else parent:SetBackdropBorderColor(r or 0.71, g or 0.56, b or 0.33, 0.9) end
end

local function Fill(parent, r, g, b, inset, color)
    local fill = parent:CreateTexture(nil, "BACKGROUND")
    if inset then
        fill:SetPoint("TOPLEFT", inset, -inset)
        fill:SetPoint("BOTTOMRIGHT", -inset, inset)
    else
        fill:SetAllPoints()
    end
    if color then fill:SetColorTexture(unpack(color))
    else fill:SetColorTexture(r, g, b, 1) end
    return fill
end

local function Button(parent, text, width, font, action, style, usesNativeSound)
    local onClick = action
    if not usesNativeSound then
        onClick = function(...)
            addon.Appearance:PlayClickSound()
            return action(...)
        end
    end
    if style == "warm" or (theme and theme.flat) then
        local button, label, paper = addon.CreateWarmPanelButton(parent, function(owner, value)
            return Label(owner, value, font)
        end, text)
        button.label = label
        button:SetSize(width, 30)
        label:SetFontObject(_G[font])
        label:SetTextColor(unpack(theme and theme.buttonText or { 0.95, 0.81, 0.51 }))
        addon.StyleGoldPanelButton(button, label, paper)
        button:SetScript("OnClick", onClick)
        return button
    end
    local primary = style == "primary"
    local button = CreateFrame("Button", nil, parent, primary and "UIPanelButtonTemplate" or "UIMenuButtonStretchTemplate")
    button:SetSize(width, 30)
    local nativeText = button:GetFontString()
    if nativeText then nativeText:Hide() end
    button.label = Label(button, text, font)
    button.label:SetPoint("CENTER")
    button.label:SetJustifyH("CENTER")
    button.label:SetJustifyV("MIDDLE")
    local hovered = false
    local function Paint()
        local enabled = button:IsEnabled()
        if enabled and hovered then
            button.label:SetTextColor(1, 0.96, 0.84)
        elseif primary then
            button.label:SetTextColor(1, 0.88, 0.54)
        else
            button.label:SetTextColor(0.95, 0.88, 0.76)
        end
        button:SetAlpha(enabled and 1 or 0.45)
    end
    button:SetScript("OnClick", onClick)
    button:HookScript("OnEnter", function() hovered = button:IsEnabled(); Paint() end)
    button:HookScript("OnLeave", function() hovered = false; Paint() end)
    button:HookScript("OnDisable", function() hovered = false; Paint() end)
    button:HookScript("OnEnable", Paint)
    button:HookScript("OnHide", function() hovered = false; Paint() end)
    Paint()
    return button
end

local function Card(parent, previous, height)
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    if previous then
        card:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -12)
        card:SetPoint("TOPRIGHT", previous, "BOTTOMRIGHT", 0, -12)
    else
        card:SetPoint("TOPLEFT")
        card:SetPoint("TOPRIGHT")
    end
    card:SetHeight(height)
    Fill(card, 0.15, 0.12, 0.09, 3, theme and theme.card)
    FrameBorder(card)
    return card
end

local function CharacterCount(text)
    -- Count UTF-8 code points for display; send validation still measures bytes.
    local _, count = text:gsub("[^\128-\191]", "")
    return count
end

local function WhisperPreview(message, recipient)
    local format = Readable(CHAT_WHISPER_INFORM_GET, "string") or "To %s: "
    local ok, prefix = pcall(string.format, format, "[" .. recipient .. "]")
    return (ok and prefix or "To [" .. recipient .. "]: ") .. message
end

local function WhisperPreviewColor()
    local colors = Readable(ChatTypeInfo, "table")
    local whisper = colors and Readable(colors.WHISPER_INFORM, "table")
    return whisper and Readable(whisper.r, "number") or 1,
        whisper and Readable(whisper.g, "number") or 0.5,
        whisper and Readable(whisper.b, "number") or 1
end

local function BuildWindow()
    local resetRoots = {}
    local reloadRequested = false
    local function ReloadSettings()
        reloadRequested = true
        ReloadUI()
    end
    StaticPopupDialogs.LFGHOWITSHOULDBERESETALL = {
        text = addon.Locale.Text("Reset all addon settings to their defaults?\n\nIncludes filters, sorting, languages, message templates, controller settings and window size. Reloads the UI. Whisper history and tutorial progress are kept."),
        button1 = addon.Locale.Text("Reset"), button2 = addon.Locale.Text("Cancel"),
        OnAccept = function() Options:ResetDefaults(); ReloadSettings() end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopupDialogs.LFGHOWITSHOULDBERESETSIZE = {
        text = addon.Locale.Text("Reset the window size to its default?"),
        button1 = addon.Locale.Text("Reset"), button2 = addon.Locale.Text("Cancel"),
        OnAccept = function() Options:ResetWindowSize() end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
    local function ConfirmReset(which, other)
        StaticPopup_Hide(other)
        local popup = StaticPopup_Show(which)
        if popup and addon.Gamepad then
            local accept, cancel = popup:GetButton1(), popup:GetButton2()
            if not resetRoots[popup] then
                addon.Gamepad:RegisterControl(accept, addon.Locale.Text("Reset"), { nativeAction = true })
                addon.Gamepad:RegisterControl(cancel, addon.Locale.Text("Cancel"), { nativeAction = true })
                resetRoots[popup] = addon.Gamepad:RegisterRoot(popup, addon.Locale.Text("Reset confirmation"), 100,
                    function() StaticPopup_Hide(popup.which) end, cancel,
                    function() return popup.which == "LFGHOWITSHOULDBERESETALL"
                        or popup.which == "LFGHOWITSHOULDBERESETSIZE" end)
            else
                addon.Gamepad:ResetRootFocus(popup, cancel)
            end
        end
    end
    local titleFont = Font("LFGEnhancedOptionsTitleFont", GameFontNormalLarge, 20)
    local headingFont = Font("LFGEnhancedOptionsHeadingFont", GameFontNormal, 14)
    local textFont = Font("LFGEnhancedOptionsTextFont", GameFontHighlight, 14)
    local smallFont = Font("LFGEnhancedOptionsSmallFont", GameFontHighlightSmall, 13)
    local frame = CreateFrame("Frame", "LFGEnhancedOptionsFrame", UIParent, "BackdropTemplate")
    frame:SetSize(OPTIONS_WIDTH, OPTIONS_HEIGHT)
    frame:SetPoint("CENTER")
    -- Stay above our windows while leaving Blizzard's dialogs in front.
    frame:SetFrameStrata("HIGH")
    frame:SetFrameLevel(40)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    FrameBorder(frame)
    Fill(frame, 0.095, 0.075, 0.058, 3, theme and theme.window)
    frame:Hide()
    UISpecialFrames[#UISpecialFrames + 1] = "LFGEnhancedOptionsFrame"

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 8, -8)
    header:SetPoint("TOPRIGHT", -8, -8)
    header:SetHeight(48)
    Fill(header, 0.19, 0.145, 0.092, nil, theme and theme.headerTop)
    local title = Label(header, addon.Locale.Text("LFG - How It Should Be Options"), titleFont)
    title:SetPoint("CENTER")
    title:SetJustifyH("CENTER")
    title:SetJustifyV("MIDDLE")
    title:SetTextColor(unpack(theme and theme.heading or { 1, 0.84, 0.48 }))
    local close = addon.CreateClosePanelButton(frame, Label)
    close:SetSize(32, 32)
    close:SetPoint("TOPRIGHT", -10, -10)
    local function CloseSettings()
        addon.Appearance:PlayClickSound()
        frame:Hide()
    end
    close:SetScript("OnClick", CloseSettings)
    local rule = header:CreateTexture(nil, "BORDER")
    if theme and theme.rowRule then rule:SetColorTexture(unpack(theme.rowRule))
    else rule:SetColorTexture(0.71, 0.56, 0.33, 0.6) end
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")

    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", 200, -72)
    content:SetPoint("BOTTOMRIGHT", -20, 64)

    local footerRow = math.ceil(#FEATURES / 2)
    local featureFooterY = -40 - footerRow * 32
    local featuresCard = Card(content, nil, 42 - featureFooterY)
    local featuresTitle = Label(featuresCard, addon.Locale.Text("Features"), headingFont)
    featuresTitle:SetPoint("TOPLEFT", 16, -14)
    featuresTitle:SetTextColor(unpack(theme and theme.heading or { 0.96, 0.79, 0.47 }))
    local hideShortcut = CreateFrame("DropdownButton", nil, featuresCard, "WowStyle1DropdownTemplate")
    hideShortcut:SetSize(180, 26)
    hideShortcut:SetPoint("TOPRIGHT", featuresCard, "TOP", -12, featureFooterY)
    hideShortcut.Text:SetFontObject(_G[textFont])
    local hideShortcutLabel = Label(featuresCard, addon.Locale.Text("Hide Listing shortcut"), textFont)
    hideShortcutLabel:SetPoint("TOPLEFT", 16, featureFooterY)
    hideShortcutLabel:SetPoint("RIGHT", hideShortcut, "LEFT", -12, 0)
    hideShortcutLabel:SetJustifyV("MIDDLE")
    hideShortcutLabel:SetHeight(26)
    hideShortcut:SetupMenu(function(_, menu)
        for _, modifier in ipairs({ "CTRL", "ALT", "NONE" }) do
            addon.Locale.MenuText(menu:CreateRadio(addon.Locale.Text(HIDE_LISTING_SHORTCUTS[modifier]),
                function() return Options:GetHideListingModifier() == modifier end,
                function()
                    Options:SetHideListingModifier(modifier)
                    hideShortcut:OverrideText(addon.Locale.Text(HIDE_LISTING_SHORTCUTS[Options:GetHideListingModifier()]))
                end))
        end
    end)
    local featureButtons = {}
    for index, feature in ipairs(FEATURES) do
        local row = CreateFrame("Frame", nil, featuresCard)
        local gridRow, gridColumn = math.floor((index - 1) / 2), (index - 1) % 2
        -- Place the minimap checkbox beside the shortcut, below the group details toggle.
        local minimap = feature.key == "minimapButton"
        local top = minimap and featureFooterY or -40 - gridRow * 32
        if gridColumn == 0 then
            row:SetPoint("TOPLEFT", featuresCard, "TOPLEFT", 16, top)
            row:SetPoint("TOPRIGHT", featuresCard, "TOP", -12, top)
        else
            row:SetPoint("TOPLEFT", featuresCard, "TOP", 12, top)
            row:SetPoint("TOPRIGHT", featuresCard, "TOPRIGHT", -16, top)
        end
        row:SetHeight(26)
        local button
        local text = Label(row, addon.Locale.Text(feature.label), textFont)
        text:SetJustifyV("MIDDLE")
        text:SetTextColor(unpack(theme and theme.text or { 0.98, 0.92, 0.82 }))
        if minimap then
            button = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            button:SetSize(26, 26)
            button:SetPoint("LEFT")
            text:SetPoint("LEFT", button, "RIGHT", 6, 0)
            text:SetPoint("RIGHT")
            function button:SetFeatureEnabled(enabled)
                self:SetChecked(not enabled)
            end
            button:SetScript("OnClick", function(self)
                addon.Appearance:PlayClickSound()
                Options:SetFeatureEnabled(feature.key, not self:GetChecked())
            end)
        else
            local selectorWidth = feature.key == "detailsPanel" and 140 or 110
            text:SetPoint("LEFT")
            text:SetPoint("RIGHT", row, "RIGHT", -selectorWidth - 12, 0)
            button = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
            button:SetSize(selectorWidth, 26)
            button:SetPoint("RIGHT")
            button.Text:SetFontObject(_G[textFont])
            button.Text:SetJustifyH("LEFT")
            button.Text:SetJustifyV("MIDDLE")
            button.Text:SetTextColor(unpack(theme and theme.buttonText or { 0.95, 0.81, 0.51 }))
            function button:SetFeatureEnabled(enabled)
                self.featureEnabled = enabled == true
                self:OverrideText(addon.Locale.Text(feature.key == "detailsPanel" and DETAILS_PANEL_MODES[Options:GetDetailsPanelMode()]
                    or self.featureEnabled and "Enable" or "Disable"))
            end
            button:SetupMenu(function(_, menu)
                if feature.key == "detailsPanel" then
                    for _, mode in ipairs({ "full", "info", "hidden" }) do
                        addon.Locale.MenuText(menu:CreateRadio(addon.Locale.Text(DETAILS_PANEL_MODES[mode]), function() return Options:GetDetailsPanelMode() == mode end,
                            function()
                                Options:SetDetailsPanelMode(mode)
                                button:SetFeatureEnabled(Options:IsFeatureEnabled(feature.key))
                            end))
                    end
                    return
                end
                addon.Locale.MenuText(menu:CreateRadio(addon.Locale.Text("Enable"), function() return button.featureEnabled == true end,
                    function() Options:SetFeatureEnabled(feature.key, true) end))
                addon.Locale.MenuText(menu:CreateRadio(addon.Locale.Text("Disable"), function() return button.featureEnabled == false end,
                    function() Options:SetFeatureEnabled(feature.key, false) end))
            end)
        end
        button:SetScript("OnEnter", function()
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            GameTooltip:SetText(addon.Locale.Text(feature.label))
            GameTooltip:AddLine(addon.Locale.Text(feature.hint), 0.90, 0.84, 0.74, true)
            GameTooltip:Show()
        end)
        local function HideHint() if GameTooltip:IsOwned(button) then GameTooltip:Hide() end end
        button:SetScript("OnLeave", HideHint)
        button:SetScript("OnHide", HideHint)
        featureButtons[feature.key] = button
        if addon.Gamepad then
            if minimap then
                addon.Gamepad:RegisterControl(button, addon.Locale.Text(feature.label))
            else
                addon.Gamepad:RegisterControl(button, function() return addon.Locale.Text(feature.label) .. ": " .. button.Text:GetText() end)
            end
            addon.Gamepad:SetNavigationRow(button, minimap and "options-feature-shortcut" or "options-feature-" .. gridRow, gridColumn + 1)
        end
    end

    local colorblindCard = Card(content, nil, 88)
    local colorblind = CreateFrame("CheckButton", nil, colorblindCard, "UICheckButtonTemplate")
    colorblind:SetSize(26, 26)
    colorblind:SetPoint("TOPLEFT", 13, -12)
    colorblind:SetScript("OnClick", function(self)
        addon.Appearance:PlayClickSound()
        Options:SetColorblindMode(self:GetChecked() == true)
    end)
    local checkboxTitle = Label(colorblindCard, addon.Locale.Text("Colorblind mode"), headingFont)
    checkboxTitle:SetPoint("TOPLEFT", 46, -12)
    checkboxTitle:SetPoint("TOPRIGHT", colorblindCard, "TOP", -12, -12)
    checkboxTitle:SetHeight(26)
    checkboxTitle:SetJustifyV("MIDDLE")
    checkboxTitle:SetTextColor(unpack(theme and theme.heading or { 0.96, 0.79, 0.47 }))
    local detachY = featureFooterY + 32
    local detachChat = CreateFrame("CheckButton", nil, featuresCard, "UICheckButtonTemplate")
    detachChat:SetSize(26, 26)
    detachChat:SetPoint("TOPLEFT", featuresCard, "TOP", 12, detachY)
    detachChat:SetScript("OnClick", function(self)
        addon.Appearance:PlayClickSound()
        Options:SetDetachChat(self:GetChecked() == true)
    end)
    local detachChatText = Label(featuresCard, addon.Locale.Text("Detach group details (right window) from main window"), textFont)
    detachChatText:SetPoint("TOPLEFT", featuresCard, "TOP", 44, detachY)
    detachChatText:SetPoint("TOPRIGHT", -16, detachY)
    detachChatText:SetHeight(26)
    detachChatText:SetJustifyV("MIDDLE")
    local explanation = Label(colorblindCard,
        addon.Locale.Text("Show class icons with role badges, so class and role are visible without relying on color."), smallFont)
    explanation:SetPoint("TOPLEFT", 16, -44)
    explanation:SetPoint("TOPRIGHT", colorblindCard, "TOP", -12, -44)
    explanation:SetHeight(28)
    explanation:SetWordWrap(true)
    explanation:SetMaxLines(2)
    explanation:SetTextColor(unpack(theme and theme.text or { 0.90, 0.84, 0.74 }))

    local appearanceCard = Card(content, nil, 318)
    local themeLabel = Label(appearanceCard, addon.Locale.Text("Theme"), headingFont)
    themeLabel:SetPoint("TOPLEFT", 16, -12)
    themeLabel:SetPoint("TOPRIGHT", -16, -12)
    themeLabel:SetHeight(26)
    themeLabel:SetJustifyV("MIDDLE")
    themeLabel:SetTextColor(unpack(theme and theme.heading or { 0.96, 0.79, 0.47 }))
    local themeChoices = {}
    local function UpdateThemeChoices()
        local selected = Options:GetTheme()
        for id, button in pairs(themeChoices) do
            local checked = selected == id
            button.selected:SetChecked(checked)
            button.activeMark:SetShown(checked)
            if checked then button:SetBackdropBorderColor(unpack(theme and theme.heading or { 1, 0.84, 0.48, 1 }))
            else button:SetBackdropBorderColor(unpack(theme and theme.border or { 0.36, 0.31, 0.24, 1 })) end
        end
    end
    for index, choice in ipairs(addon.Theme.choices) do
        local id = choice.id
        local button = CreateFrame("Button", nil, appearanceCard, "BackdropTemplate")
        button:SetSize(272, 216)
        button:SetPoint("TOPLEFT", 16 + (index - 1) * 288, -52)
        Fill(button, 0.04, 0.03, 0.02, 3, theme and theme.window)
        FrameBorder(button)
        local preview = button:CreateTexture(nil, "ARTWORK")
        preview:SetPoint("CENTER", button, "CENTER", 0, 18)
        preview:SetSize(260, 260 / choice.aspect)
        local selected = CreateFrame("CheckButton", nil, button, "UICheckButtonTemplate")
        selected:SetSize(28, 28)
        selected:SetPoint("BOTTOMLEFT", 10, 8)
        selected:EnableMouse(false)
        local label = Label(button, addon.Locale.Text(choice.label), headingFont)
        label:SetPoint("LEFT", selected, "RIGHT", 6, 0)
        label:SetPoint("RIGHT", button, "BOTTOMRIGHT", -12, 22)
        label:SetHeight(28)
        label:SetJustifyV("MIDDLE")
        label:SetTextColor(unpack(theme and theme.heading or { 0.96, 0.79, 0.47 }))
        local activeMark = button:CreateTexture(nil, "OVERLAY")
        activeMark:SetPoint("BOTTOMLEFT", 4, 4)
        activeMark:SetPoint("BOTTOMRIGHT", -4, 4)
        activeMark:SetHeight(2)
        activeMark:SetColorTexture(unpack(theme and theme.heading or { 1, 0.84, 0.48, 1 }))
        button:SetScript("OnClick", function()
            addon.Appearance:PlayClickSound()
            Options:SetTheme(id)
            UpdateThemeChoices()
        end)
        button.selected, button.activeMark, button.preview = selected, activeMark, preview
        button.label, button.choice = label, choice
        themeChoices[id] = button
        if addon.Gamepad then
            addon.Gamepad:RegisterControl(button, addon.Locale.Text(choice.label))
            addon.Gamepad:SetNavigationRow(button, "options-theme-choices", index)
        end
    end
    appearanceCard:SetScript("OnShow", function()
        for _, button in pairs(themeChoices) do
            if not button.previewLoaded then
                button.preview:SetTexture("Interface\\AddOns\\LFG - How It Should Be\\" .. button.choice.preview)
                button.preview:SetTexCoord(unpack(button.choice.texCoords))
                button.previewLoaded = true
            end
        end
    end)
    local themeHelp = Label(appearanceCard, addon.Locale.Text("Reload UI to apply."), smallFont)
    themeHelp:SetPoint("BOTTOMLEFT", 16, 12)
    themeHelp:SetPoint("BOTTOMRIGHT", -120, 12)
    themeHelp:SetHeight(26)
    themeHelp:SetJustifyV("MIDDLE")
    local themeReload = Button(appearanceCard, addon.Locale.Text("Reload UI"), 88, smallFont,
        ReloadSettings, "warm")
    themeReload:SetHeight(26)
    themeReload:SetPoint("BOTTOMRIGHT", -16, 12)
    for _, control in ipairs({ themeChoices.original, themeChoices.dark, themeChoices.classic, themeReload }) do
        control:HookScript("OnEnter", function()
            GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
            GameTooltip:SetText(addon.Locale.Text("Theme"))
            GameTooltip:AddLine(addon.Locale.Text("Reload UI to apply."), 0.90, 0.84, 0.74, true)
            GameTooltip:Show()
        end)
        local function HideThemeHint() if GameTooltip:IsOwned(control) then GameTooltip:Hide() end end
        control:HookScript("OnLeave", HideThemeHint)
        control:HookScript("OnHide", HideThemeHint)
    end

    local languageCard = Card(content, nil, 50)
    local interfaceLanguage = CreateFrame("DropdownButton", nil, languageCard, "WowStyle1DropdownTemplate")
    interfaceLanguage:SetSize(220, 26)
    interfaceLanguage.Text:SetFontObject(_G[textFont])
    local interfaceLanguageLabel = Label(languageCard, addon.Locale.Text("Addon language"), headingFont)
    interfaceLanguageLabel:SetPoint("TOPLEFT", 16, -12)
    interfaceLanguageLabel:SetWidth(math.ceil(interfaceLanguageLabel:GetUnboundedStringWidth()))
    interfaceLanguageLabel:SetHeight(26)
    interfaceLanguageLabel:SetJustifyV("MIDDLE")
    interfaceLanguageLabel:SetTextColor(unpack(theme and theme.heading or { 0.96, 0.79, 0.47 }))
    interfaceLanguage:SetPoint("LEFT", interfaceLanguageLabel, "RIGHT", 12, 0)
    local interfaceReload = Button(languageCard, addon.Locale.Text("Reload UI"), 88, smallFont,
        ReloadSettings, "warm")
    interfaceReload:SetHeight(26)
    interfaceReload:SetPoint("LEFT", interfaceLanguage, "RIGHT", 8, 0)
    interfaceLanguage:SetupMenu(function(_, menu)
        for _, code in ipairs(INTERFACE_LANGUAGE_ORDER) do
            addon.Locale.MenuText(menu:CreateRadio(addon.Locale.Text(INTERFACE_LANGUAGES[code]),
                function() return Options:GetInterfaceLanguage() == code end,
                function()
                    Options:SetInterfaceLanguage(code)
                    interfaceLanguage:OverrideText(addon.Locale.Text(INTERFACE_LANGUAGES[Options:GetInterfaceLanguage()]))
                end))
        end
    end)
    for _, control in ipairs({ interfaceLanguage, interfaceReload }) do
        control:HookScript("OnEnter", function()
            GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
            GameTooltip:SetText(addon.Locale.Text("Addon language"))
            GameTooltip:AddLine(addon.Locale.Text("Reload UI to apply."), 0.90, 0.84, 0.74, true)
            GameTooltip:Show()
        end)
        local function HideLanguageHint() if GameTooltip:IsOwned(control) then GameTooltip:Hide() end end
        control:HookScript("OnLeave", HideLanguageHint)
        control:HookScript("OnHide", HideLanguageHint)
    end

    local messageRow = Card(content, nil, 386)
    local messagesTitle = Label(messageRow, addon.Locale.Text("Custom Whispers"), headingFont)
    messagesTitle:SetPoint("TOPLEFT", 16, -14)
    messagesTitle:SetSize(154, 20)
    messagesTitle:SetJustifyV("MIDDLE")
    messagesTitle:SetTextColor(unpack(theme and theme.heading or { 0.96, 0.79, 0.47 }))
    local messageIntro = Label(messageRow,
        addon.Locale.Text("Edit your default messages for joining groups and inviting players."), smallFont)
    messageIntro:SetPoint("TOPLEFT", 16, -44)
    messageIntro:SetPoint("TOPRIGHT", -16, -44)
    messageIntro:SetHeight(16)
    messageIntro:SetJustifyV("MIDDLE")
    messageIntro:SetTextColor(unpack(theme and theme.text or { 0.90, 0.84, 0.74 }))
    local languageDropdown = CreateFrame("DropdownButton", nil, messageRow, "WowStyle1DropdownTemplate")
    languageDropdown:SetSize(154, 26)
    languageDropdown:SetPoint("TOPRIGHT", -16, -12)
    languageDropdown:OverrideText(addon.Locale.Text("Languages"))
    local messageHelp = Label(messageRow,
        addon.Locale.Text("Fields in [brackets] have a separate language. Missing translations use English."), smallFont)
    messageHelp:SetPoint("TOPLEFT", 16, -354)
    messageHelp:SetPoint("TOPRIGHT", -16, -354)
    messageHelp:SetHeight(16)
    messageHelp:SetWordWrap(true)
    messageHelp:SetMaxLines(1)
    messageHelp:SetTextColor(unpack(theme and theme.muted or { 0.78, 0.73, 0.67 }))

    local function BuildMessageCard(config)
        local card = CreateFrame("Frame", nil, messageRow)
        card:SetHeight(284)
        if config.key == "request" then
            card:SetPoint("TOPLEFT", messageRow, "TOPLEFT", 0, -82)
            card:SetPoint("TOPRIGHT", messageRow, "TOP", -6, -82)
        else
            card:SetPoint("TOPLEFT", messageRow, "TOP", 6, -82)
            card:SetPoint("TOPRIGHT", messageRow, "TOPRIGHT", 0, -82)
        end
        local heading = Label(card, addon.Locale.Text(config.title), headingFont)
        heading:SetPoint("TOPLEFT", 16, 0)
        heading:SetHeight(26)
        heading:SetJustifyV("MIDDLE")
        heading:SetTextColor(unpack(theme and theme.heading or { 0.96, 0.79, 0.47 }))
        local editorBox = CreateFrame("Frame", nil, card, "BackdropTemplate")
        editorBox:SetPoint("TOPLEFT", 16, -34)
        editorBox:SetPoint("TOPRIGHT", -16, -34)
        editorBox:SetHeight(68)
        Fill(editorBox, 0.105, 0.083, 0.062, 3, theme and theme.input)
        FrameBorder(editorBox)
        local editorScroll = CreateFrame("ScrollFrame", nil, editorBox)
        editorScroll:SetPoint("TOPLEFT", 10, -8)
        editorScroll:SetPoint("BOTTOMRIGHT", -10, 8)
        local edit = CreateFrame("EditBox", nil, editorScroll)
        edit:SetSize(512, 52)
        editorScroll:SetScrollChild(edit)
        edit:SetFontObject(_G[textFont])
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:EnableMouse(true)
        edit:SetBlinkSpeed(0.5)
        edit:SetMaxLetters(MAX_TEMPLATE_BYTES)
        edit:SetTextColor(unpack(theme and theme.text or { 0.94, 0.89, 0.80 }))
        local loadingEditor = false
        local view = { card = card, editor = edit, editorBox = editorBox, editorScroll = editorScroll }

        -- Share the native caret fallback without changing input or selection.
        local caret = edit:CreateTexture(nil, "OVERLAY", nil, 7)
        caret:SetColorTexture(1, 0.96, 0.78, 1)
        caret:SetSize(2, 16)
        caret:Hide()
        local cursorX, cursorY, cursorHeight = 0, 0, 16
        local blinkElapsed, blinkActive, caretFocused = 0, false, false
        local caretAlpha
        local function SetCaretAlpha(alpha)
            if caretAlpha ~= alpha then
                caretAlpha = alpha
                caret:SetAlpha(alpha)
            end
        end
        local function HideCaret()
            edit:SetScript("OnUpdate", nil)
            blinkElapsed, blinkActive, caretFocused = 0, false, false
            caret:Hide()
            SetCaretAlpha(1)
        end
        local function BlinkCaret(_, elapsed)
            if not caretFocused or not edit:HasFocus() or not frame:IsShown() then HideCaret(); return end
            blinkElapsed = (blinkElapsed + elapsed) % 1
            SetCaretAlpha(blinkElapsed < 0.5 and 1 or 0)
        end
        local function ShowCaret(resetBlink)
            if not caretFocused or not edit:HasFocus() or not frame:IsShown() then HideCaret(); return end
            local x = math.max(0, math.min(cursorX, edit:GetWidth() - 2))
            caret:ClearAllPoints()
            caret:SetPoint("TOPLEFT", edit, "TOPLEFT", x, cursorY)
            caret:SetHeight(cursorHeight)
            if resetBlink or not blinkActive then blinkElapsed = 0; SetCaretAlpha(1) end
            caret:Show()
            if not blinkActive then blinkActive = true; edit:SetScript("OnUpdate", BlinkCaret) end
        end
        edit:SetScript("OnEditFocusGained", function(self)
            caretFocused = true
            local position = Readable(Call(self.GetCursorPosition, self), "number")
            if position then self:SetCursorPosition(position) end
            ShowCaret(true)
        end)
        edit:SetScript("OnEditFocusLost", HideCaret)
        edit:SetScript("OnHide", HideCaret)
        local function FocusMessage(_, button)
            if button == "LeftButton" then edit:SetFocus(); edit:SetCursorPosition(#edit:GetText()) end
        end
        editorBox:EnableMouse(true)
        editorBox:SetScript("OnMouseDown", FocusMessage)
        editorScroll:EnableMouse(true)
        editorScroll:SetScript("OnMouseDown", FocusMessage)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus(); frame:Hide() end)
        edit:SetScript("OnTabPressed", function(self) self:ClearFocus() end)
        local measure = Label(editorBox, "", textFont)
        measure:SetWidth(512)
        measure:SetWordWrap(true)
        measure:Hide()
        local function SetEditorScroll(value)
            editorScroll:SetVerticalScroll(math.max(0, math.min(editorScroll:GetVerticalScrollRange(), value)))
        end
        editorScroll:EnableMouseWheel(true)
        editorScroll:SetScript("OnMouseWheel", function(_, delta)
            SetEditorScroll(editorScroll:GetVerticalScroll() - delta * 16)
        end)
        edit:SetScript("OnCursorChanged", function(_, x, y, _, height)
            local nextX, nextY = Readable(x, "number") or cursorX, Readable(y, "number") or cursorY
            local nextHeight = math.max(12, Readable(height, "number") or cursorHeight)
            local moved = nextX ~= cursorX or nextY ~= cursorY or nextHeight ~= cursorHeight
            cursorX, cursorY, cursorHeight = nextX, nextY, nextHeight
            ShowCaret(moved)
            local top, bottom = -cursorY, -cursorY + cursorHeight
            local offset = editorScroll:GetVerticalScroll()
            if top < offset then SetEditorScroll(top)
            elseif bottom > offset + editorScroll:GetHeight() then SetEditorScroll(bottom - editorScroll:GetHeight()) end
        end)

        local insertLabel = Label(card, addon.Locale.Text("Insert:"), smallFont)
        insertLabel:SetPoint("TOPLEFT", 16, -112)
        insertLabel:SetSize(52, 22)
        insertLabel:SetJustifyV("MIDDLE")
        insertLabel:SetTextColor(unpack(theme and theme.muted or { 0.78, 0.73, 0.67 }))
        local placeholderButtons = {}
        for index, token in ipairs(config.tokens) do
            local value = "[" .. token .. "]"
            local button = CreateFrame("Button", nil, card, "BackdropTemplate")
            button:SetSize(78, 22)
            local column, row = (index - 1) % 4, math.floor((index - 1) / 4)
            button:SetPoint("TOPLEFT", 76 + column * 86, -112 - row * 28)
            -- Flat colors and symmetric corners; only these field buttons use this art.
            button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\AddOns\\LFG - How It Should Be\\FieldButtonBorder.tga", edgeSize = 8,
                insets = { left = 8, right = 8, top = 8, bottom = 8 } })
            button:SetBackdropColor(26 / 255, 22 / 255, 16 / 255, 1)
            button:SetBackdropBorderColor(1, 1, 1, 1)
            local highlight = button:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetPoint("TOPLEFT", 3, -3)
            highlight:SetPoint("BOTTOMRIGHT", -3, 3)
            highlight:SetColorTexture(1, 0.82, 0.42, 0.10)
            local caption = token == "groupsize" and "Group size" or token:sub(1, 1):upper() .. token:sub(2)
            local label = Label(button, addon.Locale.Text(caption), smallFont)
            label:SetPoint("CENTER")
            label:SetJustifyH("CENTER")
            label:SetJustifyV("MIDDLE")
            label:SetTextColor(unpack(theme and theme.text or { 0.90, 0.84, 0.74 }))
            if token == "location" or token == "groupsize" then
                button:SetWidth(math.max(78, math.ceil(label:GetUnboundedStringWidth()) + 16))
            end
            button.label = label
            button:SetScript("OnClick", function()
                addon.Appearance:PlayClickSound()
                edit:SetFocus()
                edit:Insert(value)
            end)
            button:HookScript("OnEnter", function()
                GameTooltip:SetOwner(button, "ANCHOR_TOP")
                GameTooltip:SetText(addon.Locale.Format("Insert %s", value))
                GameTooltip:AddLine(addon.Locale.Text("Filled automatically with player or activity details."), 0.90, 0.84, 0.74, true)
                GameTooltip:Show()
            end)
            local function HideFieldHint() if GameTooltip:IsOwned(button) then GameTooltip:Hide() end end
            button:HookScript("OnLeave", HideFieldHint)
            button:HookScript("OnHide", HideFieldHint)
            placeholderButtons[index] = button
            if addon.Gamepad then
                addon.Gamepad:RegisterControl(button, addon.Locale.Format("Insert %s into %s", value, addon.Locale.Text(config.title)))
                addon.Gamepad:SetNavigationRow(button, "options-" .. config.key .. "-placeholders-" .. row, column + 1)
            end
        end
        local previewTitle = Label(card, addon.Locale.Text("Preview"), smallFont)
        previewTitle:SetPoint("TOPLEFT", 16, -174)
        previewTitle:SetHeight(16)
        previewTitle:SetJustifyV("MIDDLE")
        previewTitle:SetTextColor(0.85, 0.80, 0.87)
        local counter = Label(card, "", smallFont)
        counter:SetPoint("TOPRIGHT", -16, -174)
        counter:SetHeight(16)
        counter:SetJustifyV("MIDDLE")
        counter:SetJustifyH("RIGHT")
        counter:SetTextColor(unpack(theme and theme.text or { 0.90, 0.84, 0.74 }))
        local previewBox = CreateFrame("Frame", nil, card, "BackdropTemplate")
        previewBox:SetPoint("TOPLEFT", 16, -198)
        previewBox:SetPoint("TOPRIGHT", -16, -198)
        previewBox:SetHeight(58)
        Fill(previewBox, 0.035, 0.03, 0.04, 1, theme and theme.input)
        previewBox:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        previewBox:SetBackdropBorderColor(0.31, 0.27, 0.33, 0.8)
        local preview = Label(previewBox, "", textFont)
        preview:SetFontObject(addon.Locale.Font(Readable(ChatFontNormal) or _G[textFont]))
        preview:SetPoint("TOPLEFT", 10, -7)
        preview:SetPoint("BOTTOMRIGHT", -10, 7)
        preview:SetWordWrap(true)
        preview:SetMaxLines(3)
        local status = Label(card, "", smallFont)
        status:SetPoint("TOPLEFT", 16, -264)
        status:SetPoint("TOPRIGHT", -16, -264)
        status:SetHeight(16)
        status:SetWordWrap(true)
        status:SetMaxLines(1)
        local previewValues = {}
        local openingTemplates, openingText = {}, nil
        local undo = Button(card, addon.Locale.Text("Undo"), 58, smallFont, function()
            edit:SetText(openingText)
        end, "warm")
        undo:SetPoint("TOPRIGHT", -16, 0)
        undo:SetHeight(26)
        undo:SetEnabled(false)
        undo:Hide()
        view.undo = undo
        function view:Refresh(persist, context)
            local template, problem = ValidateTemplate(edit:GetText(), config.tokenKeys)
            local message
            previewValues = {}
            if template then
                context = context or config.context(template)
                -- Remember only fields this preview uses, including the stable
                -- class/activity IDs used by the formatter's translations.
                for token in template:gmatch("%[([^%[%]]+)%]") do
                    local key = token:match("^%s*(.-)%s*$"):lower()
                    previewValues[key] = context[key] or false
                    if key == "class" then previewValues.classToken = context.classToken or false end
                    if key == "activity" then previewValues.activityID = context.activityID or false end
                end
                message, problem = config.format(context, template)
            end
            if persist and template and message then config.save(template) end
            preview:SetText(message and WhisperPreview(message, config.recipient) or problem and addon.Locale.Text(problem) or "")
            if message then preview:SetTextColor(WhisperPreviewColor())
            else preview:SetTextColor(1, 0.42, 0.31) end
            counter:SetText(message and addon.Locale.Format("%d/255 characters", CharacterCount(message)) or addon.Locale.Text("Check message"))
            local applied = template and template == Normalize(config.get())
            status:SetText(problem and addon.Locale.Text("Not applied. Check the message above.")
                or applied and "" or addon.Locale.Text("Not applied. Edit this message to apply it."))
            status:SetTextColor(problem and 1 or 0.90, problem and 0.42 or 0.84, problem and 0.31 or 0.74)
            local changed = edit:GetText() ~= openingText
            undo:SetEnabled(changed)
            undo:SetShown(changed)
        end
        function view:RefreshContext()
            if not next(previewValues) then return end
            local context = config.context(edit:GetText())
            for key, previous in pairs(previewValues) do
                if (context[key] or false) ~= previous then
                    self:Refresh(false, context)
                    return
                end
            end
        end
        if config.key == "request" then
            function view:RefreshRole()
                if previewValues.role == nil then return end
                local role = addon.Requests and Call(addon.Requests.PlayerRole)
                if (role or false) == previewValues.role then return end
                local context = {}
                for key, value in pairs(previewValues) do context[key] = value end
                context.role = role
                self:Refresh(false, context)
            end
        end
        function view:ClearFocus() edit:ClearFocus(); HideCaret() end
        function view:Load(text, beginSession)
            if beginSession then openingTemplates = {} end
            local language = Options:GetWhisperLanguage()
            if openingTemplates[language] == nil then openingTemplates[language] = config.get() end
            openingText = openingTemplates[language]
            loadingEditor = true
            edit:SetText(text or config.get())
            loadingEditor = false
            editorScroll:SetVerticalScroll(0)
            self:ClearFocus()
            self:Refresh()
        end
        local function UpdateEditorSize()
            measure:SetText(edit:GetText() .. "\n")
            edit:SetHeight(math.max(52, math.ceil(measure:GetStringHeight()) + 4))
            editorScroll:UpdateScrollChildRect()
        end
        local function UpdateCardWidth()
            local width = card:GetWidth()
            if width <= 0 then width = 444 end
            local editorWidth = math.max(1, width - 52)
            edit:SetWidth(editorWidth)
            measure:SetWidth(editorWidth)
            UpdateEditorSize()
        end
        card:SetScript("OnSizeChanged", UpdateCardWidth)
        UpdateCardWidth()
        local editorText
        edit:SetScript("OnTextChanged", function(_, byUser)
            local text = edit:GetText()
            if text ~= editorText then
                -- Native editor notifications can repeat without a new value.
                -- Remember it before sizing, which may notify the editor again.
                editorText = text
                UpdateEditorSize()
                if not loadingEditor then view:Refresh(true) end
            end
            if byUser then ShowCaret(true) end
        end)
        if addon.Gamepad then
            addon.Gamepad:RegisterControl(edit, addon.Locale.Text(config.title), { focusFrame = editorBox })
            addon.Gamepad:SetNavigationRow(edit, "options-" .. config.key .. "-editor", 1)
            addon.Gamepad:RegisterControl(undo, addon.Locale.Format("Undo %s", addon.Locale.Text(config.title)))
            addon.Gamepad:SetNavigationRow(undo, "options-" .. config.key .. "-undo", 1)
        end
        view.preview, view.previewBox, view.counter, view.status = preview, previewBox, counter, status
        view.placeholderButtons, view.caret = placeholderButtons, caret
        view.previewTitle = previewTitle
        return view
    end

    local request = BuildMessageCard({
        key = "request", title = "Request to Join", recipient = "Group leader",
        tokens = TOKENS, tokenKeys = TOKEN_KEYS, context = PreviewContext,
        get = function() return Options:GetInviteTemplate() end,
        save = function(text) return Options:SetInviteTemplate(text) end,
        format = function(context, template) return Options:FormatInvite(context, template) end,
    })
    local messageRole = CreateFrame("DropdownButton", nil, request.card, "WowStyle1DropdownTemplate")
    messageRole:SetPoint("TOPLEFT", request.placeholderButtons[5], "TOPRIGHT", 8, 2)
    messageRole:SetPoint("TOPRIGHT", -16, -138)
    messageRole:SetHeight(26)
    messageRole.Text:SetFontObject(_G[textFont])
    messageRole.Text:ClearAllPoints()
    messageRole.Text:SetPoint("LEFT", messageRole, "LEFT", 8, 0)
    messageRole.Text:SetPoint("RIGHT", messageRole.Arrow, "LEFT", 0, 3)
    messageRole.Text:SetHeight(18)
    local function UpdateMessageRoleText()
        messageRole:OverrideText(addon.Locale.Format("Preferred role: %s", addon.Locale.Text(REQUEST_MESSAGE_ROLES[Options:GetRequestMessageRole()])))
    end
    UpdateMessageRoleText()
    messageRole:SetupMenu(function(_, menu)
        for _, role in ipairs({ "AUTO", "TANK", "HEALER", "DAMAGER" }) do
            addon.Locale.MenuText(menu:CreateRadio(addon.Locale.Text(REQUEST_MESSAGE_ROLES[role]),
                function() return Options:GetRequestMessageRole() == role end,
                function() Options:SetRequestMessageRole(role) end))
        end
    end)
    messageRole:HookScript("OnEnter", function()
        GameTooltip:SetOwner(messageRole, "ANCHOR_TOP")
        GameTooltip:SetText(addon.Locale.Text("Preferred role"))
        GameTooltip:AddLine(addon.Locale.Text("The whisper checks the roles you selected in Group Finder.\nIf just one of those roles is needed, it uses that role.\nIf several are needed, it uses your preferred role if it fits. Otherwise, Auto picks."), 0.90, 0.84, 0.74, true)
        GameTooltip:Show()
    end)
    local function HideMessageRoleHint() if GameTooltip:IsOwned(messageRole) then GameTooltip:Hide() end end
    messageRole:HookScript("OnLeave", HideMessageRoleHint); messageRole:HookScript("OnHide", HideMessageRoleHint)
    function frame:RefreshRequestMessageRole()
        UpdateMessageRoleText()
        if self:IsShown() and self.selectedPage == "messages" then request:RefreshRole() end
    end
    request.messageRole = messageRole
    local recruit = BuildMessageCard({
        key = "recruit", title = "Invite Player", recipient = "Player",
        tokens = RECRUIT_TOKENS, tokenKeys = RECRUIT_TOKEN_KEYS, context = RecruitPreviewContext,
        get = function() return Options:GetRecruitTemplate() end,
        save = function(text) return Options:SetRecruitTemplate(text) end,
        format = function(context, template) return Options:FormatRecruit(context, template) end,
    })
    local messageEditors = { request = request, recruit = recruit }
    local function LoadWhisperLanguage(beginSession)
        for _, view in pairs(messageEditors) do view:Load(nil, beginSession) end
    end
    languageDropdown:SetupMenu(function(_, menu)
        local messageMenu = addon.Locale.MenuText(menu:CreateButton(addon.Locale.Format("Message: %s", WHISPER_LANGUAGES[Options:GetWhisperLanguage()].name)))
        for _, code in ipairs(WhisperLanguageChoices()) do
            addon.Locale.MenuText(messageMenu:CreateRadio(WHISPER_LANGUAGES[code].name, function() return Options:GetWhisperLanguage() == code end,
                function()
                    if code ~= Options:GetWhisperLanguage() and Options:SetWhisperLanguage(code) then LoadWhisperLanguage() end
                end))
        end
        local fieldMenu = addon.Locale.MenuText(menu:CreateButton(addon.Locale.Format("[Fields]: %s", WHISPER_LANGUAGES[Options:GetWhisperFieldLanguage()].name)))
        -- Always offer English, even on clients whose locale list omits it.
        local function AddLanguage(code)
            addon.Locale.MenuText(fieldMenu:CreateRadio(WHISPER_LANGUAGES[code].name, function() return Options:GetWhisperFieldLanguage() == code end,
                function()
                    if code ~= Options:GetWhisperFieldLanguage() and Options:SetWhisperFieldLanguage(code) then
                        for _, view in pairs(messageEditors) do view:Refresh() end
                    end
                end))
        end
        AddLanguage("enUS")
        for _, code in ipairs(WhisperLanguageChoices()) do
            if code ~= "enUS" then AddLanguage(code) end
        end
    end)
    local navigation = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    navigation:SetPoint("TOPLEFT", 20, -72)
    navigation:SetPoint("BOTTOMLEFT", 20, 64)
    navigation:SetWidth(166)
    Fill(navigation, 0.15, 0.12, 0.09, 3, theme and theme.card)
    FrameBorder(navigation)
    local pages = { features = featuresCard, accessibility = colorblindCard, appearance = appearanceCard,
        language = languageCard, messages = messageRow }
    local tabs, UpdatePreviewEvents, messageSessionOpen = {}, nil, false
    function frame:SelectPage(key, force)
        if not pages[key] or (self.selectedPage == key and not force) then return false end
        local changed = self.selectedPage ~= key
        if self.selectedPage == "messages" and key ~= "messages" then
            for _, view in pairs(messageEditors) do view:ClearFocus() end
        end
        self.selectedPage = key
        for name, page in pairs(pages) do page:SetShown(name == key) end
        for name, tab in pairs(tabs) do tab.activeMark:SetShown(name == key) end
        if key == "messages" and self:IsShown() then
            if not messageSessionOpen then
                LoadWhisperLanguage(true)
                messageSessionOpen = true
            elseif changed then
                for _, view in pairs(messageEditors) do view:RefreshContext() end
            end
        end
        if UpdatePreviewEvents then UpdatePreviewEvents() end
        if changed and addon.Gamepad and addon.Gamepad.IsUsingController and addon.Gamepad:IsUsingController()
            and addon.Gamepad.QueueRefresh then addon.Gamepad:QueueRefresh() end
        return true
    end
    local pageOrder = { { "features", "Features" }, { "accessibility", "Accessibility" },
        { "appearance", "Appearance" }, { "language", "Language" }, { "messages", "Custom Whispers" } }
    for index, entry in ipairs(pageOrder) do
        local key, caption = entry[1], addon.Locale.Text(entry[2])
        local tab = Button(navigation, caption, 150, textFont, function() frame:SelectPage(key) end, "warm")
        tab:SetHeight(44)
        tab:SetPoint("TOPLEFT", 8, -8 - (index - 1) * 52)
        tab.label:ClearAllPoints()
        tab.label:SetPoint("TOPLEFT", 11, -4)
        tab.label:SetPoint("BOTTOMRIGHT", -8, 4)
        tab.label:SetWordWrap(true)
        tab.label:SetMaxLines(2)
        tab.activeMark = tab:CreateTexture(nil, "OVERLAY")
        tab.activeMark:SetColorTexture(unpack(theme and (theme.accent or theme.heading) or { 1, 0.84, 0.48, 1 }))
        tab.activeMark:SetPoint("TOPLEFT", 2, -4)
        tab.activeMark:SetPoint("BOTTOMLEFT", 2, 4)
        tab.activeMark:SetWidth(3)
        tabs[key] = tab
        if addon.Gamepad then
            addon.Gamepad:RegisterControl(tab, caption)
            addon.Gamepad:SetNavigationRow(tab, "options-tab-" .. key, 1)
        end
    end
    if addon.Gamepad then
        local firstControls = { features = featureButtons.whisperList, accessibility = colorblind,
            appearance = themeChoices.original, language = interfaceLanguage, messages = languageDropdown }
        local function PageFirstControl() return firstControls[frame.selectedPage] end
        for index, entry in ipairs(pageOrder) do
            local tab = tabs[entry[1]]
            if index > 1 then addon.Gamepad:SetNavigationRoute(tab, "up", tabs[pageOrder[index - 1][1]]) end
            if index < #pageOrder then addon.Gamepad:SetNavigationRoute(tab, "down", tabs[pageOrder[index + 1][1]]) end
            addon.Gamepad:SetNavigationRoute(tab, "right", PageFirstControl)
        end
    end
    -- Blizzard's reset confirmation plays its own sound when it opens.
    local reset = Button(frame, addon.Locale.Text("Reset All Settings"), 174, headingFont, function()
        ConfirmReset("LFGHOWITSHOULDBERESETALL", "LFGHOWITSHOULDBERESETSIZE")
    end, "warm", true)
    reset:SetPoint("BOTTOMLEFT", 20, 16)
    reset:HookScript("OnEnter", function()
        GameTooltip:SetOwner(reset, "ANCHOR_TOP")
        GameTooltip:SetText(addon.Locale.Text("Reset All Settings"))
        GameTooltip:AddLine(addon.Locale.Text("Restores options, filters, messages, controller preferences and window size, then reloads the UI. Whisper history is kept."), 0.90, 0.84, 0.74, true)
        GameTooltip:Show()
    end)
    local function HideResetHint() if GameTooltip:IsOwned(reset) then GameTooltip:Hide() end end
    reset:HookScript("OnLeave", HideResetHint)
    reset:HookScript("OnHide", HideResetHint)
    local resetSize = Button(frame, addon.Locale.Text("Reset Window Size"), 176, headingFont, function()
        ConfirmReset("LFGHOWITSHOULDBERESETSIZE", "LFGHOWITSHOULDBERESETALL")
    end, "warm", true)
    resetSize:SetPoint("LEFT", reset, "RIGHT", 8, 0)
    local closeFooter = addon.CreateBurgundyPanelButton(frame, Label, addon.Locale.Text("Close"), _G[headingFont])
    closeFooter:SetSize(94, 30)
    closeFooter:SetScript("OnClick", CloseSettings)
    closeFooter:SetPoint("BOTTOMRIGHT", -20, 16)
    local tutorial
    if type(addon.IsTutorialEnabled) == "function" and addon.IsTutorialEnabled() == true and addon.Tutorial then
        tutorial = Button(frame, addon.Locale.Text("Replay tutorial"), 132, headingFont, function()
            if type(addon.IsTutorialEnabled) == "function" and addon.IsTutorialEnabled() == true
                and addon.Tutorial and addon.ReplayTutorial then
                frame:Hide()
                addon.ReplayTutorial()
            end
        end, "warm")
        tutorial:SetPoint("LEFT", resetSize, "RIGHT", 132, 0)
    end
    if addon.Gamepad then
        local controller = Button(frame, addon.Locale.Text("Controller"), 116, headingFont, function() addon.Gamepad:ShowSettings() end, "warm")
        controller:SetPoint("LEFT", resetSize, "RIGHT", 8, 0)
        addon.Gamepad:RegisterControl(colorblind, addon.Locale.Text("Colorblind mode"))
        addon.Gamepad:RegisterControl(detachChat, addon.Locale.Text("Detach group details (right window) from main window"))
        addon.Gamepad:RegisterControl(hideShortcut, addon.Locale.Text("Hide Listing shortcut"))
        addon.Gamepad:RegisterControl(themeReload, addon.Locale.Text("Reload UI"))
        addon.Gamepad:RegisterControl(interfaceLanguage, addon.Locale.Text("Addon language"))
        addon.Gamepad:RegisterControl(interfaceReload, addon.Locale.Text("Reload UI"))
        addon.Gamepad:RegisterControl(languageDropdown, addon.Locale.Text("Whisper languages"))
        addon.Gamepad:SetNavigationRow(colorblind, "options-colorblind", 1)
        addon.Gamepad:SetNavigationRow(detachChat, "options-feature-" .. (footerRow - 1), 2)
        addon.Gamepad:SetNavigationRow(hideShortcut, "options-feature-shortcut", 1)
        addon.Gamepad:SetNavigationRow(themeReload, "options-theme-reload", 2)
        addon.Gamepad:SetNavigationRow(interfaceLanguage, "options-interface-language", 1)
        addon.Gamepad:SetNavigationRow(interfaceReload, "options-interface-language", 2)
        addon.Gamepad:SetNavigationRow(languageDropdown, "options-whisper-language", 1)
        addon.Gamepad:SetNavigationRow(reset, "options-footer", 1)
        addon.Gamepad:SetNavigationRow(resetSize, "options-footer", 2)
        addon.Gamepad:SetNavigationRow(controller, "options-footer", 3)
        if tutorial then addon.Gamepad:SetNavigationRow(tutorial, "options-footer", 4) end
        addon.Gamepad:SetNavigationRow(closeFooter, "options-footer", tutorial and 5 or 4)
        addon.Gamepad:RegisterRoot(frame, addon.Locale.Text("Addon options"), 70, function() frame:Hide() end, featureButtons.whisperList)
    end
    local previewEvents = { "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM",
        "LFG_LIST_ROLE_UPDATE", "LFG_LIST_ACTIVE_ENTRY_UPDATE", "ZONE_CHANGED_NEW_AREA" }
    UpdatePreviewEvents = function()
        local active = frame:IsShown() and frame.selectedPage == "messages"
        for _, event in ipairs(previewEvents) do
            if active then frame:RegisterEvent(event) else frame:UnregisterEvent(event) end
        end
    end
    frame:SetScript("OnEvent", function(_, event)
        if frame:IsShown() and frame.selectedPage == "messages" then
            if event == "ZONE_CHANGED_NEW_AREA" then
                if addon.Requests and addon.Requests.UsesLocation and addon.Requests.UsesLocation(request.editor:GetText()) then
                    request:RefreshContext()
                end
            else
                for _, view in pairs(messageEditors) do view:RefreshContext() end
            end
        end
    end)
    frame:SetScript("OnShow", function()
        reloadRequested = false
        messageSessionOpen = false
        colorblind:SetChecked(Options:GetColorblindMode())
        detachChat:SetChecked(Options:GetDetachChat())
        hideShortcut:OverrideText(addon.Locale.Text(HIDE_LISTING_SHORTCUTS[Options:GetHideListingModifier()]))
        interfaceLanguage:OverrideText(addon.Locale.Text(INTERFACE_LANGUAGES[Options:GetInterfaceLanguage()]))
        UpdateMessageRoleText()
        UpdateThemeChoices()
        for key, button in pairs(featureButtons) do button:SetFeatureEnabled(Options:IsFeatureEnabled(key)) end
        frame:SelectPage("features", true)
    end)
    frame:SetScript("OnHide", function()
        if not frame:IsShown() and not reloadRequested and addon.Theme and addon.Theme.IsInitialized() then
            Options:SetTheme(addon.Theme.GetActive())
        end
        messageSessionOpen = false
        for _, event in ipairs(previewEvents) do frame:UnregisterEvent(event) end
        for _, view in pairs(messageEditors) do view:ClearFocus() end
    end)
    frame.featureButtons, frame.colorblind = featureButtons, colorblind
    frame.colorblindHelp = explanation
    frame.whisperHelp, frame.whisperExamplesTitle = messageHelp, request.previewTitle
    frame.whisperIntro = messageIntro
    frame.detachChat, frame.whisperLanguage = detachChat, languageDropdown
    frame.detachChatLabel = detachChatText
    frame.hideListingShortcut = hideShortcut
    frame.hideListingShortcutLabel = hideShortcutLabel
    frame.interfaceLanguage, frame.interfaceReload = interfaceLanguage, interfaceReload
    frame.interfaceLanguageLabel = interfaceLanguageLabel
    frame.languageCard = languageCard
    frame.appearanceCard, frame.themeChoices, frame.themeReload = appearanceCard, themeChoices, themeReload
    frame.themeLabel = themeLabel
    frame.featureCard, frame.featuresCard, frame.colorblindCard = featuresCard, featuresCard, colorblindCard
    frame.contentFrame, frame.content, frame.messageRow = content, content, messageRow
    frame.pages, frame.navigationTabs, frame.navigationFrame = pages, tabs, navigation
    frame.messageEditors = messageEditors
    frame.editor, frame.preview, frame.status = request.editor, request.preview, request.status
    frame:SelectPage("features")
    return frame
end

local function FitWindow()
    local width = Readable(Call(UIParent.GetWidth, UIParent), "number")
    local height = Readable(Call(UIParent.GetHeight, UIParent), "number")
    if width and height and width > 40 and height > 40 then
        window:SetScale(math.min(1, (width - 40) / OPTIONS_WIDTH, (height - 40) / OPTIONS_HEIGHT))
    end
end

function Options:Toggle()
    if not window then window = BuildWindow() end
    if not window:IsShown() then FitWindow() end
    window:SetShown(not window:IsShown())
end

function Options:Show(page)
    if not window then window = BuildWindow() end
    FitWindow()
    window:Show()
    if page then window:SelectPage(page) end
end

function Options:ShowLocationColumn()
    self:Show("features")
    local row = window.featureButtons.locationColumn:GetParent()
    local outline = window.locationHighlight
    if not outline then
        outline = CreateFrame("Frame", nil, row, "BackdropTemplate")
        outline:SetPoint("TOPLEFT", -6, 3)
        outline:SetPoint("BOTTOMRIGHT", 6, -3)
        outline:EnableMouse(false)
        outline:SetBackdrop({ edgeFile = "Interface\\AddOns\\LFG - How It Should Be\\RaidCompBorder.tga", edgeSize = 8 })
        outline:SetBackdropBorderColor(1, 0.80, 0.14, 1)
        local pulse = outline:CreateAnimationGroup()
        for step = 1, 6 do
            local fade = pulse:CreateAnimation("Alpha")
            local dim = step % 2 == 1
            fade:SetOrder(step)
            fade:SetDuration(0.65)
            fade:SetSmoothing("IN_OUT")
            fade:SetFromAlpha(dim and 1 or 0.3)
            fade:SetToAlpha(dim and 0.3 or 1)
        end
        pulse:SetScript("OnFinished", function() outline:Hide() end)
        outline:SetScript("OnHide", function()
            pulse:Stop()
            if outline:IsShown() then outline:Hide() end
        end)
        outline.pulse = pulse
        window.locationHighlight = outline
    end
    outline:Show()
    outline.pulse:Play()
end

function Options:GetTutorialFrame() return window end

function Options:ShowTutorialSection(stepID)
    if not window then window = BuildWindow() end
    self:Show()
    window:SelectPage(stepID == "optionsMessages" and "messages" or "features")
end

function Options:GetTutorialTargets()
    if not window or not window:IsVisible() then return {} end
    local featureClicks, messageClicks = {}, {}
    for _, feature in ipairs(FEATURES) do featureClicks[#featureClicks + 1] = window.featureButtons[feature.key] end
    for _, key in ipairs({ "request", "recruit" }) do
        local view = window.messageEditors[key]
        messageClicks[#messageClicks + 1] = view.editor
        for _, button in ipairs(view.placeholderButtons) do messageClicks[#messageClicks + 1] = button end
    end
    messageClicks[#messageClicks + 1] = window.whisperLanguage
    local visibleClicks = { features = { window.detachChat, window.hideListingShortcut },
        accessibility = { window.colorblind }, appearance = { window.themeChoices.original, window.themeChoices.dark, window.themeChoices.classic, window.themeReload },
        language = { window.interfaceLanguage, window.interfaceReload }, messages = messageClicks }
    for _, button in ipairs(featureClicks) do visibleClicks.features[#visibleClicks.features + 1] = button end
    local generalClicks = {}
    for _, button in ipairs(visibleClicks[window.selectedPage] or {}) do generalClicks[#generalClicks + 1] = button end
    for _, button in pairs(window.navigationTabs) do generalClicks[#generalClicks + 1] = button end
    local page = window.pages[window.selectedPage]
    return { general = { frame = page, bounds = { page, window.navigationFrame }, clicks = generalClicks },
        features = { frame = window.featuresCard, clicks = featureClicks },
        colorblind = { frame = window.colorblindCard, clicks = { window.colorblind } },
        messages = { frame = window.messageRow, clicks = messageClicks } }
end

SLASH_LFGHOWITSHOULDBEOPTIONS1 = "/lfgoptions"
SLASH_LFGHOWITSHOULDBEOPTIONS2 = "/lfgo"
SlashCmdList.LFGHOWITSHOULDBEOPTIONS = function() Options:Toggle() end

