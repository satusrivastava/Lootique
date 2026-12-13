local _, addon = ...

-- Shared palette, fonts and widgets for the Lootique window. Every view builds from these pieces.
local theme = {}
addon.theme = theme

local function Hex(value, alpha)
    local r, g, b = value:match("^#?(%x%x)(%x%x)(%x%x)$")
    return { tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255, alpha or 1 }
end

-- Lighter, WoW-style palette: warm grey frame, brown panels, parchment rows and red accents.
theme.colors = {
    accent = Hex("#FFD100"),
    border = Hex("#8C7A5B"),
    window = Hex("#3A3431"),
    panel = Hex("#574738"),
    divider = Hex("#7D6650"),
    field = Hex("#2E2926"),
    text = Hex("#F4EAD5"),
    secondary = Hex("#CBBB9E"),
    buttonTop = Hex("#B0302C"),
    buttonBottom = Hex("#6A1616"),
    active = Hex("#7A2228"),
    tab = Hex("#3D3331"),
    columnHeader = Hex("#6C3836"),
    saved = Hex("#1E5A28"),
    check = Hex("#3EE63A"),
    glow = Hex("#FFD100", 0.14),
    highlight = Hex("#FFFFFF", 0.08),
    -- Item rows are parchment with dark ink.
    row = Hex("#EECE9D"),
    rowStripe = Hex("#E3C08B"),
    rowDivider = Hex("#B8956A"),
    rowHighlight = Hex("#8B1D1D", 0.10),
    rowText = Hex("#3B2414"),
    rowSecondary = Hex("#6E4F33"),
    rowField = Hex("#F8E6C2"),
    chipBorder = Hex("#A27C4E"),
    -- Ledger scroll: wooden rollers, parchment bars, red ink.
    woodDark = Hex("#24140A"),
    woodLight = Hex("#8A5C35"),
    capDark = Hex("#5A400E"),
    capLight = Hex("#F0D488"),
    paperBar = Hex("#EBCB94"),
    headerBand = Hex("#EBC37F"),
    ink = Hex("#9E2B25"),
    inkHeading = Hex("#8E2A1C"),
    rollerText = Hex("#EED9B4"),
    sidebarTop = Hex("#4E3A29"),
    sidebarBottom = Hex("#35261A"),
    sidebarEdge = Hex("#8A6A3A"),
    numeral = Hex("#D9A45A"),
}
local colors = theme.colors

-- Item names on parchment rows use darker quality tones so they stay readable. Dialogs pass onDark.
local rowNameColors = {
    [0] = Hex("#5E5E5E"), [1] = Hex("#3B2414"), [2] = Hex("#167A00"), [3] = Hex("#0050B0"),
    [4] = Hex("#7A2FB0"), [5] = Hex("#B85A00"),
}

function theme.QualityTextColor(quality, onDark)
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

function theme.ClassColor(classToken)
    local color = classToken and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
    if color then return color.r, color.g, color.b end
    return colors.text[1], colors.text[2], colors.text[3]
end

-- Every label uses the client's standard font (Friz Quadrata, or the locale's own), at a few sizes.
local standardFont = STANDARD_TEXT_FONT or (GameFontNormal and GameFontNormal:GetFont()) or "Fonts\\FRIZQT__.TTF"
-- The sizes at 100% Text size (Settings scales them from 80% to 120%, see theme.SetTextScale).
local fontSizes = {
    Heading = 14, Tab = 12, Item = 12, Body = 12, Small = 11, Stamp = 11, Plus = 18,
}
theme.fonts = {}
-- Tabs and tickboxes sized to their text, fitted again when the Text size changes.
theme.fitted = setmetatable({}, { __mode = "k" })
for name, size in pairs(fontSizes) do
    local font = CreateFont("LootiqueFont" .. name)
    font:SetFont(standardFont, size, "")
    font:SetTextColor(colors.text[1], colors.text[2], colors.text[3])
    theme.fonts[name] = font
end

-- The one exception: the "Lootique" wordmark uses Morpheus, the client's own storybook font. The standard
-- font goes on first, so a client without Morpheus keeps it. Classic Era's SetFont returns nothing, so its
-- result can't be used to detect a missing font.
local wordmark = CreateFont("LootiqueFontWordmark")
wordmark:SetFont(standardFont, 22, "")
wordmark:SetFont("Fonts\\MORPHEUS.TTF", 32, "")
wordmark:SetTextColor(colors.accent[1], colors.accent[2], colors.accent[3])
theme.fonts.Wordmark = wordmark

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
    Cylinder(frame, colors.woodDark, colors.woodLight, "BACKGROUND", -3)
    theme.Grain(frame, 0.06, "BACKGROUND", -2)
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
    for index = 1, 2 do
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
    BiS = { fill = colors.ink, line = colors.ink, text = colors.row },
    Great = { line = colors.ink, text = colors.ink },
    Good = { line = Hex("#7A4A22"), text = Hex("#7A4A22") },
    Okay = { line = Hex("#6E5A44"), text = Hex("#6E5A44") },
    -- The best PvP gear a guide doesn't rank: filled like BiS, in blue-black ink.
    ["BiS-PvP"] = { fill = Hex("#2E4A66"), line = Hex("#2E4A66"), text = colors.row },
}
function theme.CreateStamp(parent)
    local stamp = CreateFrame("Frame", nil, parent)
    stamp:SetHeight(STAMP.height)
    stamp.fill = theme.Fill(stamp, colors.ink)
    stamp.border = theme.Border(stamp, colors.ink, STAMP.line)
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
        self.label:SetShadowColor(style.text[1], style.text[2], style.text[3], 1)
        self.label:SetText(tag)
        self:SetWidth(math.ceil(self.label:GetStringWidth()) + 1 + STAMP.padding)
    end
    return stamp
end

-- The Notes column keeps a lane as wide as the widest stamp, so every note starts at the same place.
local stampLane
function theme.StampLaneWidth()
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
    label:SetShadowColor(0, 0, 0, 0.6)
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
    if style == "ink" then
        tab.fill:Hide()
        tab.border:SetShown(false)
        label:SetShadowColor(0, 0, 0, 0)
        tab.underline = tab:CreateTexture(nil, "ARTWORK")
        tab.underline:SetHeight(2)
        tab.underline:SetPoint("BOTTOMLEFT", 4, 0)
        tab.underline:SetPoint("BOTTOMRIGHT", -4, 0)
        theme.SetColor(tab.underline, colors.ink)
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
    group:SetSize(width * #options, 24)
    group.buttons = {}
    for index, option in ipairs(options) do
        local button = CreateFrame("Button", nil, group)
        button:SetSize(width, 24)
        button:SetPoint("LEFT", (index - 1) * width, 0)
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
        group.buttons[index] = button
    end
    function group:SetSelected(key)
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

-- Stat tags are tinted by family so a row scans at a glance. Dark enough to read on parchment.
do
    local caster, physical, tank = "|cff1f4e8c", "|cff8e2a1c", "|cff6b4a1e"
    local tagColors = { default = "|cff3b2414", dot = "|cff8c7660" }
    for _, tag in ipairs({ "INT", "SPI", "SPH", "SPC", "SPW", "HEA", "MP5", "PEN" }) do tagColors[tag] = caster end
    for _, tag in ipairs({ "STR", "AGI", "HIT", "CRIT", "ATP", "WPS", "DPS" }) do tagColors[tag] = physical end
    for _, tag in ipairs({ "STA", "DEF", "DDG", "PRY", "BLK", "BKV", "ARM" }) do tagColors[tag] = tank end
    tagColors.PROC, tagColors.USE = "|cff2e6b2e", "|cff2e6b2e"
    -- Resistances take their element's colour, darkened to read on parchment.
    tagColors.FIR, tagColors.FRO, tagColors.NAT = "|cffb3360c", "|cff1d6fa5", "|cff2f7d1c"
    tagColors.SHA, tagColors.ARC, tagColors.ALL = "|cff5a2a8a", "|cff9a237f", "|cff8a6410"
    theme.tagColors = tagColors
end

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
    for name, size in pairs(fontSizes) do
        if name ~= "Plus" then theme.fonts[name]:SetFont(standardFont, math.floor(size * scale + 0.5), "") end
    end
    stampLane = nil
end

function theme.RefitText()
    stampLane = nil
    for widget in pairs(theme.fitted) do widget:Refit() end
end
