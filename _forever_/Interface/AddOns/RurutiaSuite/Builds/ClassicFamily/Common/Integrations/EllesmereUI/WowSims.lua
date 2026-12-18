local _, ns = ...
if not ns.Build.IsFamily("classic") then return end

local elles = _G.EllesmereUI
if not (elles and elles.RegisterSkin) then return end

local function GetButton()
    local button, parent = _G.WSECharacterFrameButton, _G.CharacterFrame
    if button and parent and button:GetParent() == parent then return button end
end

local registered, applied, skin
function ns.IsEllesmereWowSimsSkinApplied()
    return applied == true
end

local function Apply(owner)
    if applied or not skin or not owner.runtimeActive or not skin.IsEnabled() then return end
    local button = GetButton()
    if not button then return end
    if elles.GetBlizzWindowStyle then
        local style = elles.GetBlizzWindowStyle("charsheet")
        if style ~= "eui" and style ~= "modern" then return end
    end

    skin.Button(button)
    skin.StateButtonLabel(button)
    skin.Font(button.Text or button:GetFontString())
    applied = true
end

function ns.RegisterEllesmereWowSimsSkin(owner)
    if registered then
        Apply(owner)
        return true
    end
    if not GetButton() then return false end

    elles.RegisterSkin("RurutiaSuite_WowSims", function(provider)
        skin = provider
        Apply(owner)
    end)
    registered = true
    return true
end
