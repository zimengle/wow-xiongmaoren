local addon = LFGEnhanced
local Readable = addon.Filters.Readable
-- Owned presentation is initialized once; preferences apply on the next reload.
local Theme = { colors = {}, choices = {
    { id = "original", label = "Original", preview = "ThemeOriginalPreview.tga",
        texCoords = { 0, 0.8544921875, 0, 1 }, aspect = 1.708984375 },
    { id = "dark", label = "Dark", preview = "ThemeDarkPreview.tga",
        texCoords = { 0, 0.8212890625, 0, 1 }, aspect = 1.642578125 },
} }
addon.Theme = Theme

local factories = {
    dark = function() return {
        flat = true,
        window = { .045, .048, .055, 1 }, panel = { .055, .058, .065, 1 },
        card = { .075, .079, .088, 1 }, headerTop = { .105, .11, .125, 1 },
        headerBottom = { .065, .069, .078, 1 }, border = { .24, .25, .28, 1 },
        input = { .025, .028, .034, 1 }, inputBorder = { .30, .31, .34, 1 },
        text = { .91, .92, .94, 1 }, muted = { .63, .65, .69, 1 },
        heading = { .94, .95, .97, 1 }, button = { .13, .14, .16, 1 },
        buttonHover = { 1, 1, 1, .10 }, buttonBorder = { .32, .34, .38, 1 },
        buttonText = { .94, .95, .97, 1 }, buttonDanger = { .32, .075, .075, 1 },
        selection = { .35, .43, .54, .30 }, hover = { .70, .78, .90, .12 },
        rowTint = { .70, .75, .83 }, rowRule = { .35, .37, .42, .22 },
        scroll = { .43, .46, .52, 1 }, artTint = { .55, .58, .64, 1 },
    } end,
}
local initialized, active = false, "original"

function Theme.IsSupported(id)
    return id == "original" or id == "dark"
end

function Theme.MuteColor(r, g, b)
    r, g, b = Readable(r, "number"), Readable(g, "number"), Readable(b, "number")
    if not r or not g or not b or r ~= r or g ~= g or b ~= b
        or math.abs(r) == math.huge or math.abs(g) == math.huge or math.abs(b) == math.huge then return end
    local middle = (math.min(r, g, b) + math.max(r, g, b)) * .5
    return math.max(0, math.min(1, (r * .35 + middle * .65) * .86)),
        math.max(0, math.min(1, (g * .35 + middle * .65) * .86)),
        math.max(0, math.min(1, (b * .35 + middle * .65) * .86))
end

function Theme:Initialize(id)
    if initialized then return end
    initialized = true
    active = self.IsSupported(id) and id or "original"
    local palette = factories[active] and factories[active]()
    if palette then for key, value in pairs(palette) do self.colors[key] = value end end
    factories = nil
end

function Theme.GetActive() return active end
function Theme.IsInitialized() return initialized end
