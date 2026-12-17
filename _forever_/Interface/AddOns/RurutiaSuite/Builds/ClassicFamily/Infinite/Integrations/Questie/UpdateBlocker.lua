local _, ns = ...
if not (ns.Build and ns.Build.GetID and ns.Build.GetID() == "classic-infinite"
    and ns.Build.HasModule("ExtraTools")) then return end

-- QuestieComms 12.20 sends each line as three separate arguments. Never
-- inspect the chat frame, the serialized packet or the player's version.
local function IsNotice(target, locale, owner, color, text, reset)
    local secret = _G.issecretvalue
    if secret and (secret(owner) or secret(color) or secret(text) or secret(reset)) then return false end
    if owner ~= target then return false end
    if color ~= "|cffff0000" or reset ~= "|r" or type(text) ~= "string" then return false end
    return text == locale("You have an outdated version of Questie!")
        or text == locale("Please consider updating!")
end

local Blocker = {}
ns.QuestieUpdateBlocker = Blocker

function Blocker:Detach()
    local target = self.target
    if not target then return end
    if target.Print == self.wrapper then target.Print = self.original end
    self.target, self.wrapper, self.original = nil, nil, nil
end

function Blocker:Sync(module)
    if not module.runtimeActive or not module:GetProfile().questieUpdateBlocker then
        self:Detach()
        return
    end
    local target, loader = _G.Questie, _G.QuestieLoader
    if self.target or type(target) ~= "table" or type(target.Print) ~= "function"
        or type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return end
    if module.adapter:IsInCombat() then return end
    local ok, locale = pcall(loader.ImportModule, loader, "l10n")
    if not ok or not locale then return end
    local original = target.Print
    local function Wrapper(...)
        if self.wrapper == Wrapper and select("#", ...) == 4 then
            -- A restricted value or changed translation API must fail open.
            local readable, matched = pcall(IsNotice, target, locale, ...)
            if readable and matched then return end
        end
        return original(...)
    end
    self.target, self.original, self.wrapper = target, original, Wrapper
    target.Print = Wrapper
end
