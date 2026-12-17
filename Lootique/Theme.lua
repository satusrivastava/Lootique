local _, addon = ...

-- Shared palette, fonts and widgets for the Lootique window. Every view builds from these pieces.
local theme = {}
addon.theme = theme

-- Themes. Every colour the window uses has a name, and each theme gives every name a value. Ledger is the
-- original look; the others swap the bright parchment for calmer surfaces. A theme is picked in Settings and
-- applied once at login, before any frame is built (frames keep the colours they were made with).
local PALETTES = {
    ledger = {
        accent = "#FFD100", border = "#8C7A5B", window = "#3A3431", panel = "#574738", divider = "#7D6650",
        field = "#2E2926", text = "#F4EAD5", secondary = "#CBBB9E", buttonTop = "#B0302C", buttonBottom = "#6A1616",
        active = "#7A2228", tab = "#3D3331", columnHeader = "#6C3836", saved = "#1E5A28", check = "#3EE63A",
        glow = { "#FFD100", 0.14 }, highlight = { "#FFFFFF", 0.08 },
        -- Item rows are parchment with dark ink.
        row = "#EECE9D", rowStripe = "#E3C08B", rowDivider = "#B8956A", rowHighlight = { "#8B1D1D", 0.10 },
        rowText = "#3B2414", rowSecondary = "#6E4F33", rowField = "#F8E6C2", chipBorder = "#A27C4E",
        rowRule = { "#9E2B25", 0.35 }, branch = { "#9E2B25", 0.45 }, groupRule = { "#9E2B25", 0.7 },
        headerRule = { "#9E2B25", 0.3 },
        -- Ledger scroll: wooden rollers, parchment bars, red ink.
        woodDark = "#24140A", woodLight = "#8A5C35", capDark = "#5A400E", capLight = "#F0D488", paperBar = "#EBCB94",
        headerBand = "#EBC37F", ink = "#9E2B25", inkHeading = "#8E2A1C", rollerText = "#EED9B4",
        rollerMuted = "#CBBB9E", rollerLabel = "#F4EAD5", wordmark = "#FFD100",
        sidebarTop = "#4E3A29", sidebarBottom = "#35261A", sidebarEdge = "#8A6A3A", sidebarMargin = "#8A6A3A",
        numeral = "#D9A45A", columnText = "#F4EAD5", columnAccent = "#FFD100", columnRule = "#24140A",
        columnDivider = { "#F4EAD5", 0.25 },
        -- Stamps, item names by quality, and stat tags by family.
        stampBisFill = "#9E2B25", stampBisText = "#EECE9D", stampGreat = "#9E2B25", stampGood = "#7A4A22",
        stampOkay = "#6E5A44", stampPvp = "#2E4A66", stampPvpText = "#EECE9D",
        quality0 = "#5E5E5E", quality1 = "#3B2414", quality2 = "#167A00", quality3 = "#0050B0", quality4 = "#7A2FB0",
        quality5 = "#B85A00",
        tagCaster = "#1F4E8C", tagPhysical = "#8E2A1C", tagTank = "#6B4A1E", tagEffect = "#2E6B2E", tagFire = "#B3360C",
        tagFrost = "#1D6FA5", tagNature = "#2F7D1C", tagShadow = "#5A2A8A", tagArcane = "#9A237F", tagAll = "#8A6410",
        tagDefault = "#3B2414", tagDot = "#8C7660",
        skillOrange = "#CC5C0A", skillYellow = "#997800", skillGreen = "#26801F", skillGrey = "#736B66",
        standingRed = "#B3211A", standingOrange = "#BF4D0D", standingYellow = "#8C7300", standingGreen = "#26801F",
        reqLevel = "#B3241C",
        barLabel = "#9E2B25", barCheck = "#9E2B25",
        style = { grain = true, shine = true, caps = true, doubleRule = true, numerals = "roman", labelShadow = 0.6,
            boldStamps = true, darkDialogs = true },
    },
    slate = {
        accent = "#E8C25A", border = "#2E333A", window = "#1B1E22", panel = "#1B1E22", divider = "#2E333A",
        field = "#111316", text = "#E6E8EB", secondary = "#8B949E", buttonTop = "#2D3238", buttonBottom = "#23272C",
        active = "#2A2E34", tab = "#1E2125", columnHeader = "#25292E", saved = "#1D3526", check = "#3FA35B",
        glow = { "#E8C25A", 0.10 }, highlight = { "#FFFFFF", 0.05 },
        row = "#202328", rowStripe = "#24272C", rowDivider = "#2C3036", rowHighlight = { "#FFFFFF", 0.04 },
        rowText = "#E6E8EB", rowSecondary = "#8B949E", rowField = "#24282D", chipBorder = "#E8C25A",
        rowRule = { "#2A2E34", 0.6 }, branch = { "#E8C25A", 0.45 }, groupRule = { "#3A4047", 1 },
        headerRule = { "#2E333A", 1 },
        woodDark = "#1C1F23", woodLight = "#1C1F23", capDark = "#1C1F23", capLight = "#1C1F23", paperBar = "#1C1F23",
        headerBand = "#1B1E22", ink = "#E8C25A", inkHeading = "#F1F3F5", rollerText = "#9AA3AD",
        rollerMuted = "#7D8690", rollerLabel = "#C5CBD2", wordmark = "#E8C25A", rollerEdge = "#2E333A",
        sidebarTop = "#111315", sidebarBottom = "#111315", sidebarEdge = "#30353C", sidebarMargin = { "#2E333A", 0 },
        numeral = "#6F7882", columnText = "#8B949E", columnAccent = "#E8C25A", columnRule = "#2E333A",
        columnDivider = { "#8B949E", 0.25 },
        stampBisFill = "#E8C25A", stampBisText = "#1B1E22", stampGreat = "#E8C25A", stampGood = "#9AA3AD",
        stampOkay = "#6F7882", stampPvp = "#7FAEE6", stampPvpText = "#111316",
        quality0 = "#9D9D9D", quality1 = "#E6E8EB", quality2 = "#4CD137", quality3 = "#4A9BFF", quality4 = "#B77CF5",
        quality5 = "#FF9A3D",
        tagCaster = "#7FAEE6", tagPhysical = "#E5917F", tagTank = "#CDA874", tagEffect = "#7CC48A", tagFire = "#FF8A5C",
        tagFrost = "#6FC3FF", tagNature = "#7CD46A", tagShadow = "#B58CF0", tagArcane = "#F08CD8", tagAll = "#E2C16B",
        tagDefault = "#E6E8EB", tagDot = "#5E666F",
        skillOrange = "#FF8040", skillYellow = "#F2D35A", skillGreen = "#5FCF5F", skillGrey = "#9A9A9A",
        standingRed = "#FF6B5B", standingOrange = "#FF9A4A", standingYellow = "#E8C85A", standingGreen = "#5FCF5F",
        reqLevel = "#FF6B5B",
        barLabel = "#7D8690", barCheck = "#C5CBD2",
        style = { grain = false, shine = false, caps = false, doubleRule = false, numerals = "arabic", labelShadow = 0,
            boldStamps = false, darkDialogs = true },
    },
    midnight = {
        accent = "#E9C46A", border = "#5C4630", window = "#1E1712", panel = "#1E1712", divider = "#4A3A2A",
        field = "#140F0B", text = "#EADBC0", secondary = "#B3A184", buttonTop = "#8E2A24", buttonBottom = "#541412",
        active = "#5A1C1C", tab = "#2A2018", columnHeader = "#4A2422", saved = "#1E4227", check = "#5CC46A",
        glow = { "#E9C46A", 0.12 }, highlight = { "#FFFFFF", 0.06 },
        row = "#2A221B", rowStripe = "#2E261E", rowDivider = "#3B3026", rowHighlight = { "#E9C46A", 0.06 },
        rowText = "#EADBC0", rowSecondary = "#AE9D80", rowField = "#3A3129", chipBorder = "#C9A24F",
        rowRule = { "#C9A24F", 0.14 }, branch = { "#C9A24F", 0.45 }, groupRule = { "#C9A24F", 0.45 },
        headerRule = { "#C9A24F", 0.25 },
        woodDark = "#140C07", woodLight = "#4E341F", capDark = "#4A3510", capLight = "#C9A24F", paperBar = "#271E17",
        headerBand = "#33281E", ink = "#C9A24F", inkHeading = "#E9C46A", rollerText = "#D9C6A3",
        rollerMuted = "#B3A184", rollerLabel = "#E6D7BA", wordmark = "#E9C46A",
        sidebarTop = "#1C1510", sidebarBottom = "#140F0B", sidebarEdge = "#5C4630", sidebarMargin = "#5C4630",
        numeral = "#B8894A", columnText = "#EADBC0", columnAccent = "#E9C46A", columnRule = "#120C08",
        columnDivider = { "#EADBC0", 0.2 },
        stampBisFill = "#8E2A1C", stampBisLine = "#C9A24F", stampBisText = "#F4E3C3", stampGreat = "#D4AE5A",
        stampGood = "#A8977B", stampOkay = "#8C7C64", stampPvp = "#3A5C80", stampPvpText = "#E6EEF6",
        quality0 = "#9D9D9D", quality1 = "#EADBC0", quality2 = "#4FD13A", quality3 = "#4A9BFF", quality4 = "#C9A0F5",
        quality5 = "#FF9A3D",
        tagCaster = "#8DB4E8", tagPhysical = "#E6907C", tagTank = "#D4AE76", tagEffect = "#8CCB8C", tagFire = "#FF8A5C",
        tagFrost = "#6FC3FF", tagNature = "#86D46E", tagShadow = "#B994F0", tagArcane = "#F08CD8", tagAll = "#E9C46A",
        tagDefault = "#EADBC0", tagDot = "#7C6A52",
        skillOrange = "#FF8040", skillYellow = "#F2D35A", skillGreen = "#5FCF5F", skillGrey = "#9A9A9A",
        standingRed = "#FF6B5B", standingOrange = "#FF9A4A", standingYellow = "#E8C85A", standingGreen = "#5FCF5F",
        reqLevel = "#FF6B5B",
        barLabel = "#C9A24F", barCheck = "#D9C6A3",
        style = { grain = false, shine = true, caps = true, doubleRule = true, numerals = "roman", labelShadow = 0.6,
            boldStamps = true, darkDialogs = true },
    },
    -- Linen: calm, dimmed paper rather than white. Each surface sits a clear step from the next (side panels,
    -- bars, boss bands, rows), and every text colour meets 4.5:1 on the surfaces it is drawn on.
    linen = {
        accent = "#7E2418", border = "#6B5A41", window = "#C3B497", panel = "#C3B497", divider = "#A8987C",
        field = "#F1ECE3", text = "#16110E", secondary = "#3B322A", buttonTop = "#F1ECE3", buttonBottom = "#E0D7C7",
        active = "#E3CFA2", tab = "#D9CFBD", columnHeader = "#6C3836", saved = "#CFE0CB", check = "#2E6B36",
        glow = { "#F1ECE3", 0.85 }, highlight = { "#000000", 0.06 },
        row = "#E8E0D2", rowStripe = "#DED5C5", rowDivider = "#BDAF97", rowHighlight = { "#5A1A12", 0.08 },
        rowText = "#16110E", rowSecondary = "#40362D", rowField = "#F1ECE3", chipBorder = "#A8833A",
        rowRule = { "#BDAF97", 1 }, branch = { "#7E2418", 0.5 }, groupRule = { "#9C7E48", 1 },
        headerRule = { "#9C7E48", 0.7 },
        woodDark = "#2B2622", woodLight = "#2B2622", capDark = "#2B2622", capLight = "#2B2622", paperBar = "#D9CFBD",
        headerBand = "#D8C39A", ink = "#7E2418", inkHeading = "#7E2418", rollerText = "#CFC4B4",
        rollerMuted = "#BDB2A3", rollerLabel = "#EDE5D8", wordmark = "#E3BE5C",
        sidebarTop = "#C3B497", sidebarBottom = "#C3B497", sidebarEdge = "#8C7A5D", sidebarMargin = { "#8C7A5D", 0 },
        numeral = "#553518", columnText = "#FFF4E6", columnAccent = "#F2D68A", columnRule = "#6C3836",
        columnDivider = { "#FFF4E6", 0.3 },
        stampBisFill = "#8E2A1C", stampBisText = "#FFF4E6", stampGreat = "#7E2418", stampGood = "#4E4235",
        stampOkay = "#584C3F", stampPvp = "#28425C", stampPvpText = "#FFF4E6",
        quality0 = "#505050", quality1 = "#16110E", quality2 = "#165509", quality3 = "#003F87", quality4 = "#521A86",
        quality5 = "#7E3A00",
        tagCaster = "#113C72", tagPhysical = "#7A1D0F", tagTank = "#4C330F", tagEffect = "#1A5222", tagFire = "#852607",
        tagFrost = "#0E4A75", tagNature = "#1F5410", tagShadow = "#42206C", tagArcane = "#6F185C", tagAll = "#5A4106",
        tagDefault = "#16110E", tagDot = "#7A6B57",
        skillOrange = "#723103", skillYellow = "#4F4100", skillGreen = "#134E10", skillGrey = "#4A4440",
        standingRed = "#861812", standingOrange = "#763006", standingYellow = "#544500", standingGreen = "#16520F",
        reqLevel = "#8F1B15",
        barLabel = "#7E2418", barCheck = "#16110E",
        style = { grain = false, shine = false, caps = false, doubleRule = false, numerals = "arabic", labelShadow = 0,
            boldStamps = false, darkDialogs = false, lightPanels = true },
    },
}
-- The order and names Settings shows.
theme.themes = {
    { key = "ledger", label = "Ledger" },
    { key = "slate", label = "Slate" },
    { key = "midnight", label = "Midnight Ledger" },
    { key = "linen", label = "Linen" },
}

-- Colour tables are made once and filled in place, so anything that kept one sees the theme's value.
theme.colors = {}
local colors = theme.colors
local function Fill(target, value)
    local hex, alpha = value, 1
    if type(value) == "table" then hex, alpha = value[1], value[2] end
    local r, g, b = hex:match("^#?(%x%x)(%x%x)(%x%x)$")
    target[1], target[2], target[3], target[4] = tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255, alpha
    return target
end
theme.key = "ledger"
theme.style = {}
function theme.SetPalette(key)
    if not PALETTES[key] then key = "ledger" end
    theme.key = key
    -- Missing names fall back to Ledger's, so a theme only ever adds looks, never holes.
    for name, value in pairs(PALETTES.ledger) do
        if name ~= "style" then
            colors[name] = Fill(colors[name] or {}, PALETTES[key][name] or value)
        end
    end
    colors.stampBisLine = Fill(colors.stampBisLine or {}, PALETTES[key].stampBisLine or PALETTES[key].stampBisFill
        or PALETTES.ledger.stampBisFill)
    for name, value in pairs(PALETTES[key].style) do theme.style[name] = value end
    colors.rollerEdge = PALETTES[key].rollerEdge and Fill(colors.rollerEdge or {}, PALETTES[key].rollerEdge) or nil
    if theme.OnPaletteChanged then theme.OnPaletteChanged() end
end
theme.SetPalette("ledger")

-- Item names on rows use the theme's quality tones, which stay readable on its rows. Dialogs pass onDark, and
-- get the game's own quality colours where the theme's dialogs are dark.
local rowNameColors = {
    [0] = colors.quality0, [1] = colors.quality1, [2] = colors.quality2, [3] = colors.quality3,
    [4] = colors.quality4, [5] = colors.quality5,
}

function theme.QualityTextColor(quality, onDark)
    if onDark and not theme.style.darkDialogs then onDark = false end
    local color = not onDark and rowNameColors[quality]
    if color then return color[1], color[2], color[3] end
    local blizzard = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if blizzard then return blizzard.r, blizzard.g, blizzard.b end
    local fallback = onDark and colors.text or colors.rowText
    return fallback[1], fallback[2], fallback[3]
end

function theme.QualityBorderColor(quality)
    local blizzard = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if blizzard then return blizzard.r, blizzard.g, blizzard.b end
    return colors.divider[1], colors.divider[2], colors.divider[3]
end

-- Class names on a light theme's panels: the game's class colours (Priest white, Rogue yellow) don't read on
-- paper, so each class gets a deep tone of its own hue that meets 4.5:1 on the side panels and rows.
local PANEL_CLASS_COLORS = {
    WARRIOR = "#5A3C1E", PALADIN = "#73244D", HUNTER = "#2D4C0F", ROGUE = "#4C4300", PRIEST = "#3E3E3E",
    SHAMAN = "#003D82", MAGE = "#05485C", WARLOCK = "#383A8E", DRUID = "#703000",
}
for token, hex in pairs(PANEL_CLASS_COLORS) do PANEL_CLASS_COLORS[token] = Fill({}, hex) end

-- onDark: the colour sits on something dark whatever the theme (the game's own dropdowns, menus and tooltips).
function theme.ClassColor(classToken, onDark)
    if theme.style.lightPanels and not onDark and PANEL_CLASS_COLORS[classToken or ""] then
        local color = PANEL_CLASS_COLORS[classToken]
        return color[1], color[2], color[3]
    end
    local color = classToken and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
    if color then return color.r, color.g, color.b end
    return colors.text[1], colors.text[2], colors.text[3]
end

-- Every label uses one face at a few sizes: the client's standard font (Friz Quadrata, or the locale's own) unless
-- Settings picks one of the light fonts Lootique ships. The "+" glyph and the wordmark always keep their own.
local standardFont = STANDARD_TEXT_FONT or (GameFontNormal and GameFontNormal:GetFont()) or "Fonts\\FRIZQT__.TTF"
-- The sizes at 100% Text size (Settings scales them from 80% to 120%, see theme.SetTextScale).
local fontSizes = {
    Heading = 14, Tab = 12, Item = 12, Body = 12, Small = 11, Stamp = 11, Plus = 18,
}
-- Fonts to pick from. scale evens out letter sizes, so each face takes about the room the game font does.
-- latinOnly: no Cyrillic letters, so Russian clients keep the game font. Korean and Chinese clients always do (none
-- of these has their letters).
local FONT_FOLDER = "Interface\\AddOns\\Lootique\\Media\\Fonts\\"
theme.fontChoices = {
    { key = "game", label = "Game font" },
    { key = "noto", label = "Noto Sans", file = FONT_FOLDER .. "NotoSans-Regular.ttf" },
    { key = "atkinson", label = "Atkinson Hyperlegible", file = FONT_FOLDER .. "AtkinsonHyperlegible-Regular.ttf",
        latinOnly = true },
    { key = "alegreya", label = "Alegreya", file = FONT_FOLDER .. "Alegreya-Regular.ttf", scale = 1.08 },
    -- The game's own narrow chat font, so nothing to download.
    { key = "narrow", label = "Arial Narrow", file = "Fonts\\ARIALN.TTF" },
}
local fontByKey = {}
for _, choice in ipairs(theme.fontChoices) do fontByKey[choice.key] = choice end
local GAME_FONT_ONLY = { koKR = true, zhCN = true, zhTW = true }

-- Whether a font can show this client's language.
function theme.FontAvailable(key)
    local choice = fontByKey[key]
    if not choice then return false end
    if not choice.file then return true end
    local locale = GetLocale and GetLocale() or "enUS"
    if GAME_FONT_ONLY[locale] then return false end
    return not (choice.latinOnly and locale == "ruRU")
end

theme.fontFace = "game"
theme.fonts = {}
-- Tabs and tickboxes sized to their text, fitted again when the Text size or font changes.
theme.fitted = setmetatable({}, { __mode = "k" })
local function ApplyFonts()
    local choice = theme.FontAvailable(theme.fontFace) and fontByKey[theme.fontFace] or fontByKey.game
    local scale = theme.textScale or 1
    for name, size in pairs(fontSizes) do
        local font = theme.fonts[name]
        if name == "Plus" then
            font:SetFont(standardFont, size, "")
        else
            local height = math.floor(size * scale * (choice.scale or 1) + 0.5)
            -- The standard font goes on first, so a file that fails to load leaves readable text. Classic Era's
            -- SetFont returns nothing, so a missing font can't be detected.
            font:SetFont(standardFont, height, "")
            if choice.file then font:SetFont(choice.file, height, "") end
        end
    end
end
for name in pairs(fontSizes) do
    local font = CreateFont("LootiqueFont" .. name)
    theme.fonts[name] = font
end

-- The one exception: the "Lootique" wordmark uses Morpheus, the client's own storybook font. The standard
-- font goes on first, so a client without Morpheus keeps it. Classic Era's SetFont returns nothing, so its
-- result can't be used to detect a missing font.
local wordmark = CreateFont("LootiqueFontWordmark")
wordmark:SetFont(standardFont, 22, "")
wordmark:SetFont("Fonts\\MORPHEUS.TTF", 32, "")
theme.fonts.Wordmark = wordmark

-- Settings "Font": the face for every Lootique label (sizes stay as they are). Unknown or unsupported keys use
-- the game font.
function theme.SetFontFace(key)
    theme.fontFace = fontByKey[key] and key or "game"
    ApplyFonts()
    theme.stampLaneDirty = true
end

-- Blizzard's own art, shipped with every Classic Era client since 1.0, so Lootique adds no image files.
theme.textures = {
    paper = "Interface\\Stationery\\StationeryTest1", -- the parchment of an opened letter
}

function theme.SetColor(target, color, alpha)
    target:SetColorTexture(color[1], color[2], color[3], alpha or color[4] or 1)
end

function theme.SetTextColor(label, color)
    label:SetTextColor(color[1], color[2], color[3], color[4] or 1)
end

-- Vertical gradient with a flat fallback for clients without the ColorMixin form of SetGradient.
function theme.SetGradient(texture, top, bottom)
    texture:SetColorTexture(1, 1, 1, 1)
    local ok = CreateColor and pcall(texture.SetGradient, texture, "VERTICAL",
        CreateColor(bottom[1], bottom[2], bottom[3], 1), CreateColor(top[1], top[2], top[3], 1))
    if not ok then
        texture:SetColorTexture((top[1] + bottom[1]) / 2, (top[2] + bottom[2]) / 2, (top[3] + bottom[3]) / 2, 1)
    end
end

function theme.Fill(frame, color, layer, sublevel)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel)
    texture:SetAllPoints()
    theme.SetColor(texture, color)
    return texture
end

-- Parchment grain laid over a flat fill. Low alpha keeps the palette and adds the feel of paper or leather.
function theme.Grain(frame, alpha, layer, sublevel)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
    texture:SetAllPoints()
    -- Themes without grain still get a texture (callers show and hide it), but an empty, see-through one.
    if not theme.style.grain then
        texture:SetAlpha(0)
        return texture
    end
    texture:SetTexture(theme.textures.paper)
    -- The letter's middle, away from its torn edges.
    texture:SetTexCoord(0.08, 0.92, 0.12, 0.88)
    texture:SetAlpha(alpha)
    return texture
end

-- A scroll's wooden roller: a shaded cylinder (two gradients meeting at a highlight) with gold end caps.
-- Built once from colour textures, so it costs nothing per frame.
function theme.Roller(frame)
    local function Cylinder(owner, dark, light, layer, sublevel)
        local upper = owner:CreateTexture(nil, layer, nil, sublevel)
        upper:SetPoint("TOPLEFT")
        upper:SetPoint("TOPRIGHT")
        upper:SetPoint("BOTTOM", owner, "CENTER", 0, 2)
        theme.SetGradient(upper, dark, light)
        local lower = owner:CreateTexture(nil, layer, nil, sublevel)
        lower:SetPoint("TOPLEFT", upper, "BOTTOMLEFT")
        lower:SetPoint("BOTTOMRIGHT")
        theme.SetGradient(lower, light, dark)
    end
    if theme.style.shine then
        Cylinder(frame, colors.woodDark, colors.woodLight, "BACKGROUND", -3)
    else
        -- Flat themes: one plain bar, with a hairline along its edges where the theme has one.
        theme.Fill(frame, colors.woodDark, "BACKGROUND", -3)
        if colors.rollerEdge then
            for _, edge in ipairs({ "TOP", "BOTTOM" }) do
                local line = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
                line:SetHeight(1)
                line:SetPoint(edge .. "LEFT")
                line:SetPoint(edge .. "RIGHT")
                theme.SetColor(line, colors.rollerEdge)
            end
        end
    end
    theme.Grain(frame, 0.06, "BACKGROUND", -2)
    if not theme.style.caps then return end
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        local cap = CreateFrame("Frame", nil, frame)
        cap:SetWidth(8)
        cap:SetPoint("TOP", 0, -3)
        cap:SetPoint("BOTTOM", 0, 3)
        cap:SetPoint(side, 0, 0)
        Cylinder(cap, colors.capDark, colors.capLight, "ARTWORK", 0)
    end
end

-- A ruled double line, as under a ledger's headings.
function theme.DoubleRule(parent, color, alpha, layer)
    local lines = {}
    -- Flat themes draw a single rule.
    for index = 1, theme.style.doubleRule and 2 or 1 do
        local line = parent:CreateTexture(nil, layer or "ARTWORK")
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", 0, (index - 1) * 3)
        line:SetPoint("BOTTOMRIGHT", 0, (index - 1) * 3)
        theme.SetColor(line, color, alpha)
        lines[index] = line
    end
    return lines
end

-- BiS rank badges look like ink stamps: BiS filled, the others outlined and lighter by rank. Every guide's
-- picks share these four words (see BisGuides.lua), plus BiS-PvP for the best PvP gear. The client has no bold font, so the label is drawn
-- twice: its shadow, in the same colour and one pixel to the right, thickens every stroke. The frame is
-- two pixels wide to match.
local STAMP = { height = 18, padding = 12, line = 2 }
local stampStyles = {
    BiS = { fill = colors.stampBisFill, line = colors.stampBisLine, text = colors.stampBisText },
    Great = { line = colors.stampGreat, text = colors.stampGreat },
    Good = { line = colors.stampGood, text = colors.stampGood },
    Okay = { line = colors.stampOkay, text = colors.stampOkay },
    -- The best PvP gear a guide doesn't rank: filled like BiS, in the theme's blue ink.
    ["BiS-PvP"] = { fill = colors.stampPvp, line = colors.stampPvp, text = colors.stampPvpText },
}
function theme.CreateStamp(parent)
    local stamp = CreateFrame("Frame", nil, parent)
    stamp:SetHeight(STAMP.height)
    stamp.fill = theme.Fill(stamp, colors.ink)
    -- Flat themes use a thin, unbolded stamp.
    stamp.border = theme.Border(stamp, colors.ink, theme.style.boldStamps and STAMP.line or 1)
    stamp.label = stamp:CreateFontString(nil, "OVERLAY")
    stamp.label:SetFontObject(theme.fonts.Stamp)
    -- Half a pixel left of centre, so the label and its shadow together sit in the middle.
    stamp.label:SetPoint("CENTER", -0.5, 0)
    stamp.label:SetShadowOffset(1, 0)
    function stamp:SetTag(tag)
        local style = stampStyles[tag] or stampStyles.Okay
        self.fill:SetShown(style.fill ~= nil)
        if style.fill then theme.SetColor(self.fill, style.fill) end
        self.border:SetColor(style.line)
        theme.SetTextColor(self.label, style.text)
        self.label:SetShadowColor(style.text[1], style.text[2], style.text[3], theme.style.boldStamps and 1 or 0)
        self.label:SetText(tag)
        self:SetWidth(math.ceil(self.label:GetStringWidth()) + 1 + STAMP.padding)
    end
    return stamp
end

-- The Notes column keeps a lane as wide as the widest stamp, so every note starts at the same place.
local stampLane
function theme.StampLaneWidth()
    if theme.stampLaneDirty then stampLane, theme.stampLaneDirty = nil, nil end
    if not stampLane then
        local widest = 0
        for tag in pairs(stampStyles) do
            widest = math.max(widest, theme.MeasureText(theme.fonts.Stamp, tag) + 1 + STAMP.padding)
        end
        stampLane = math.max(widest, 30) + 4
    end
    return stampLane
end

-- I, II, III... for any count: Blackrock Depths has more than twenty bosses.
function theme.RomanNumeral(number)
    local text = ""
    for _, step in ipairs({ { 50, "L" }, { 40, "XL" }, { 10, "X" }, { 9, "IX" }, { 5, "V" }, { 4, "IV" }, { 1, "I" } }) do
        while number >= step[1] do
            text, number = text .. step[2], number - step[1]
        end
    end
    return text
end

-- Boss numbers: Roman in the ledger themes, plain numbers in the flat ones.
function theme.ChapterNumber(number)
    if theme.style.numerals == "arabic" then return tostring(number) end
    return theme.RomanNumeral(number)
end

-- The width of a text in a font, from one hidden font string.
local measure
function theme.MeasureText(font, text)
    if not measure then
        measure = UIParent:CreateFontString(nil, "OVERLAY")
        measure:Hide()
    end
    measure:SetFontObject(font)
    measure:SetText(text)
    return math.ceil(measure:GetStringWidth() or 0)
end

-- "|cffRRGGBB" for a palette colour, to tint part of a text.
function theme.ColorCode(color)
    return ("|cff%02x%02x%02x"):format(math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5),
        math.floor(color[3] * 255 + 0.5))
end

-- Square-cornered border from four edge textures, so no 9-slice art is needed.
function theme.Border(frame, color, size, layer)
    size = size or 1
    local edges = {}
    local function Edge(a, b, horizontal)
        local edge = frame:CreateTexture(nil, layer or "BORDER")
        edge:SetPoint(a)
        edge:SetPoint(b)
        if horizontal then edge:SetHeight(size) else edge:SetWidth(size) end
        theme.SetColor(edge, color)
        edges[#edges + 1] = edge
    end
    Edge("TOPLEFT", "TOPRIGHT", true)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
    Edge("TOPLEFT", "BOTTOMLEFT", false)
    Edge("TOPRIGHT", "BOTTOMRIGHT", false)
    function edges:SetColor(newColor)
        for _, edge in ipairs(self) do theme.SetColor(edge, newColor) end
    end
    function edges:SetShown(shown)
        for _, edge in ipairs(self) do edge:SetShown(shown) end
    end
    return edges
end

function theme.Label(parent, font, color, layer)
    local label = parent:CreateFontString(nil, layer or "OVERLAY")
    label:SetFontObject(theme.fonts[font or "Body"])
    theme.SetTextColor(label, color or colors.text)
    label:SetShadowColor(0, 0, 0, theme.style.labelShadow or 0.6)
    label:SetShadowOffset(1, -1)
    return label
end

-- Dark ink on parchment, without the drop shadow light text uses.
function theme.RowLabel(parent, font, color, layer)
    local label = theme.Label(parent, font, color or colors.rowText, layer)
    label:SetShadowColor(0, 0, 0, 0)
    return label
end

function theme.Divider(parent, layer)
    local line = parent:CreateTexture(nil, layer or "ARTWORK")
    theme.SetColor(line, colors.divider)
    return line
end

-- The client's standard red button.
function theme.CreateButton(parent, text, width, height)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, height or 24)
    button:SetText(text)
    return button
end

-- Tabs come in three looks. "boxed" (default): dark with light text, red with gold text when active.
-- "roller": on the wooden header, outlined, turning into a parchment tag when active.
-- "ink": on parchment bars, plain ink words with a red-ink underline when active.
function theme.CreateTab(parent, text, font, onClick, style)
    style = style or "boxed"
    local tab = CreateFrame("Button", nil, parent)
    tab.fill = theme.Fill(tab, colors.tab)
    tab.border = theme.Border(tab, colors.divider)
    local label = theme.Label(tab, font or "Tab", colors.text)
    label:SetPoint("CENTER", 0, 0)
    tab:SetFontString(label)
    tab:SetText(text)
    local highlight = tab:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    theme.SetColor(highlight, style == "ink" and colors.rowHighlight or colors.highlight)
    if style == "roller" and not theme.style.shine then highlight:SetColorTexture(1, 1, 1, 0.06) end
    -- Flat themes have no wooden roller, so header tabs there read like the ink tabs: words with an underline.
    local flatRoller = style == "roller" and not theme.style.shine
    if style == "ink" or flatRoller then
        tab.fill:Hide()
        tab.border:SetShown(false)
        label:SetShadowColor(0, 0, 0, 0)
        tab.underline = tab:CreateTexture(nil, "ARTWORK")
        tab.underline:SetHeight(2)
        tab.underline:SetPoint("BOTTOMLEFT", 4, 0)
        tab.underline:SetPoint("BOTTOMRIGHT", -4, 0)
        theme.SetColor(tab.underline, flatRoller and colors.wordmark or colors.ink)
    end
    tab:SetScript("OnClick", onClick)
    function tab:Fit(padding)
        self.fitPadding = padding or 24
        self:SetSize(label:GetStringWidth() + self.fitPadding, 26)
    end
    -- After a Text size change: as wide as the text again, keeping the height a caller may have set.
    function tab:Refit()
        self:SetWidth(label:GetStringWidth() + (self.fitPadding or 24))
    end
    theme.fitted[tab] = true
    function tab:SetActive(active)
        self.active = active
        if style == "ink" then
            self.underline:SetShown(active == true)
            theme.SetTextColor(label, active and colors.rowText or colors.rowSecondary)
        elseif flatRoller then
            self.underline:SetShown(active == true)
            theme.SetTextColor(label, active and colors.rollerLabel or colors.rollerText)
        elseif style == "roller" then
            self.fill:SetShown(active == true)
            theme.SetColor(self.fill, colors.row)
            self.border:SetColor(active and colors.chipBorder or { colors.rollerText[1], colors.rollerText[2], colors.rollerText[3], 0.35 })
            theme.SetTextColor(label, active and colors.rowText or colors.rollerText)
            label:SetShadowColor(0, 0, 0, active and 0 or 0.6)
        else
            theme.SetColor(self.fill, active and colors.active or colors.tab)
            self.border:SetColor(active and colors.accent or colors.divider)
            theme.SetTextColor(label, active and colors.accent or colors.text)
        end
    end
    tab:Fit()
    tab:SetActive(false)
    return tab
end

-- Two or three joined buttons. The active one is red with gold text.
function theme.CreateSegmented(parent, options, width, onSelect)
    local group = CreateFrame("Frame", nil, parent)
    group.buttons = {}
    for _, option in ipairs(options) do
        local button = CreateFrame("Button", nil, group)
        button.fill = theme.Fill(button, colors.field)
        theme.Border(button, colors.divider)
        local label = theme.Label(button, "Body", colors.secondary)
        label:SetAllPoints()
        button:SetFontString(label)
        button:SetText(option.label)
        button:SetScript("OnClick", function() onSelect(option.key) end)
        local highlight = button:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        theme.SetColor(highlight, colors.highlight)
        button.key = option.key
        group.buttons[#group.buttons + 1] = button
    end
    -- Each segment is at least the given width, wider when a bigger text size or font needs it.
    function group:Refit()
        local x = 0
        for _, button in ipairs(self.buttons) do
            local fit = math.max(width, math.ceil(button:GetFontString():GetStringWidth() or 0) + 12)
            button:SetSize(fit, 24)
            button:ClearAllPoints()
            button:SetPoint("LEFT", x, 0)
            x = x + fit
        end
        self:SetSize(x, 24)
    end
    group:Refit()
    theme.fitted[group] = true
    function group:SetSelected(key)
        self.selected = key
        for _, button in ipairs(self.buttons) do
            local active = button.key == key
            theme.SetColor(button.fill, active and colors.active or colors.field)
            theme.SetTextColor(button:GetFontString(), active and colors.accent or colors.secondary)
        end
    end
    return group
end

-- The client's standard checkbox, plus a label.
function theme.CreateCheck(parent, text, onClick)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    local label = theme.Label(check, "Body", colors.text)
    label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    label:SetText(text)
    check.label = label
    function check:Refit() self:SetHitRectInsets(0, -label:GetStringWidth() - 4, 0, 0) end
    check:Refit()
    theme.fitted[check] = true
    check:SetScript("OnClick", function(self) onClick(self:GetChecked()) end)
    return check
end

-- A short hover tip for a control: a title and one plain line of help, the same look as Lootique's other tips.
-- title and text may be functions of the frame, for words that change. Hooked, so the frame's own OnEnter and
-- OnLeave keep working. anchor: a GameTooltip anchor, "ANCHOR_RIGHT" if left out.
local function ShowTip(self)
    local tip = self.lootiqueTip
    local title = tip.title
    if type(title) == "function" then title = title(self) end
    if not title or title == "" then return end
    local text = tip.text
    if type(text) == "function" then text = text(self) end
    GameTooltip:SetOwner(self, tip.anchor or "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    if text and text ~= "" then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
end
local function HideTip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end
function theme.SetTip(frame, title, text, anchor)
    if not frame then return end
    local hooked = frame.lootiqueTip ~= nil
    frame.lootiqueTip = { title = title, text = text, anchor = anchor }
    if hooked then return end
    frame:HookScript("OnEnter", ShowTip)
    frame:HookScript("OnLeave", HideTip)
    frame:HookScript("OnHide", HideTip)
end

-- Stat tags are tinted by family so a row scans at a glance, in tones that read on the theme's rows.
theme.tagColors = {}
local function TagColors()
    local tagColors = theme.tagColors
    local code = theme.ColorCode
    local caster, physical, tank = code(colors.tagCaster), code(colors.tagPhysical), code(colors.tagTank)
    tagColors.default, tagColors.dot = code(colors.tagDefault), code(colors.tagDot)
    for _, tag in ipairs({ "INT", "SPI", "SPH", "SPC", "SPW", "HEA", "MP5", "PEN" }) do tagColors[tag] = caster end
    for _, tag in ipairs({ "STR", "AGI", "HIT", "CRIT", "ATP", "WPS", "DPS" }) do tagColors[tag] = physical end
    for _, tag in ipairs({ "STA", "DEF", "DDG", "PRY", "BLK", "BKV", "ARM" }) do tagColors[tag] = tank end
    tagColors.PROC, tagColors.USE, tagColors.EQP = code(colors.tagEffect), code(colors.tagEffect), code(colors.tagEffect)
    -- Resistances take their element's colour.
    tagColors.FIR, tagColors.FRO, tagColors.NAT = code(colors.tagFire), code(colors.tagFrost), code(colors.tagNature)
    tagColors.SHA, tagColors.ARC, tagColors.ALL = code(colors.tagShadow), code(colors.tagArcane), code(colors.tagAll)
end

-- Everything that holds a theme colour outside the colour tables follows a theme change here.
function theme.OnPaletteChanged()
    TagColors()
    for name, font in pairs(theme.fonts) do
        local color = name == "Wordmark" and colors.wordmark or colors.text
        font:SetTextColor(color[1], color[2], color[3])
    end
end
theme.OnPaletteChanged()
ApplyFonts()

-- Dialog with a bronze border, gold title and close button.
function theme.CreateDialog(parent, title, width, height)
    local dialog = CreateFrame("Frame", nil, parent)
    dialog:Hide()
    dialog:SetSize(width, height)
    dialog:SetPoint("CENTER")
    dialog:SetFrameStrata("DIALOG")
    dialog:SetFrameLevel(parent:GetFrameLevel() + 20)
    dialog:EnableMouse(true)
    theme.Fill(dialog, colors.window)
    theme.Border(dialog, colors.border, 2)
    dialog.title = theme.Label(dialog, "Heading", colors.accent)
    dialog.title:SetPoint("TOPLEFT", 16, -12)
    dialog.title:SetText(title)
    local close = CreateFrame("Button", nil, dialog, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() dialog:Hide() end)
    return dialog
end

-- Input field with a bronze border, built on the stock edit box.
function theme.CreateInput(parent, width, maxLetters)
    local input = CreateFrame("EditBox", nil, parent)
    input:SetSize(width, 26)
    input:SetAutoFocus(false)
    input:SetMaxLetters(maxLetters or 80)
    input:SetFontObject(theme.fonts.Body)
    input:SetTextInsets(8, 8, 0, 0)
    theme.Fill(input, colors.field)
    theme.Border(input, colors.border)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    return input
end

-- Settings "Text size": every Lootique font above scaled together (the "+" glyph and the wordmark stay as they
-- are). Whole point sizes keep the text crisp. Widths measured from text are measured again by theme.RefitText.
theme.textScale = 1
function theme.SetTextScale(scale)
    theme.textScale = scale
    ApplyFonts()
    stampLane = nil
end

function theme.RefitText()
    stampLane = nil
    for widget in pairs(theme.fitted) do widget:Refit() end
end
