local _, addon = ...

local theme = addon.theme
local colors = theme.colors

-- Keybind ----------------------------------------------------------------------------------------
-- One key opens and closes Lootique where you last left it. Bindings.xml adds it to the game's Options, under
-- Keybindings > Lootique, where it can be changed or cleared like any other key.
local ACTION = "LOOTIQUE_TOGGLE"
local DEFAULT_KEY = "CTRL-SHIFT-B"
local BIND_DELAY_SECONDS = 3
BINDING_HEADER_LOOTIQUE = "Lootique"
BINDING_NAME_LOOTIQUE_TOGGLE = "Open or close Lootique"

function Lootique_Toggle()
    if LootiqueFrame and LootiqueFrame:IsShown() then addon.CloseWindow() else addon.OpenWindow() end
end

local function KeyText(key)
    local modifiers = ""
    for _, modifier in ipairs({ { "ALT%-", "Alt+" }, { "CTRL%-", "Ctrl+" }, { "SHIFT%-", "Shift+" }, { "META%-", "Cmd+" } }) do
        local rest, found = key:gsub("^" .. modifier[1], "")
        if found > 0 then key, modifiers = rest, modifiers .. modifier[2] end
    end
    return modifiers .. (GetBindingText and GetBindingText(key) or key)
end

-- The key that opens Lootique, such as "Ctrl+Shift+B", or nil while it has none.
function addon.GetToggleKeyText()
    local key = GetBindingKey and GetBindingKey(ACTION)
    return key and KeyText(key) or nil
end

local events = CreateFrame("Frame")

-- Gives the keybind its default key, once per set of keybindings (the account's, or this character's own), so a key
-- you change or clear stays that way. A key that already does something else is left alone. Keybindings can't be
-- changed in combat, so that waits until it ends.
local function BindDefaultKey()
    if not (GetBindingKey and GetBindingAction and SetBinding and SaveBindings and GetCurrentBindingSet) then return end
    if InCombatLockdown and InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local character = addon.GetCharacterData()
    addon.GetRoster()
    local set = GetCurrentBindingSet()
    local ownSet = Enum and Enum.BindingSet and Enum.BindingSet.Character or 2
    local holder = set == ownSet and character or LootiqueRosterDB
    if holder.keybindOffered then return end
    -- A character that moves from the account's keybindings to its own starts with a copy of them.
    holder.keybindOffered, character.keybindOffered = true, true
    if GetBindingKey(ACTION) then return end
    local taken = GetBindingAction(DEFAULT_KEY)
    if taken and taken ~= "" then return end
    if SetBinding(DEFAULT_KEY, ACTION) then SaveBindings(set) end
end

-- First-time setup -------------------------------------------------------------------------------
-- A small dialog the first time each character opens the window: pick a theme and a size. Everything in it is also
-- in Settings.
local CARD = { WIDTH = 130, PREVIEW = 78, GAP = 10, PER_ROW = 4 }
local MARGIN = 16
local BLACK, SHADE = { 0, 0, 0 }, { 0, 0, 0, 0.65 }
local SIZES = { { key = 0.85, label = "Small" }, { key = 1, label = "Normal" }, { key = 1.2, label = "Large" } }
local dialog

-- A theme's window in miniature, in that theme's own colours: header, side panel, column header and item rows.
local function DrawPreview(card, key)
    local preview = CreateFrame("Frame", nil, card)
    preview:SetPoint("TOPLEFT", 2, -2)
    preview:SetPoint("TOPRIGHT", -2, -2)
    preview:SetHeight(CARD.PREVIEW)
    local function Block(name, x, y, width, height, layer)
        local block = preview:CreateTexture(nil, layer or "ARTWORK")
        block:SetPoint("TOPLEFT", x, -y)
        block:SetSize(width, height)
        theme.SetColor(block, theme.PaletteColor(key, name))
    end
    local width, side = CARD.WIDTH - 4, 30
    Block("woodLight", 0, 0, width, 14, "BACKGROUND")
    Block("wordmark", 5, 5, 34, 4)
    Block("rollerText", 46, 6, 16, 2)
    Block("rollerText", 67, 6, 16, 2)
    Block("sidebarTop", 0, 14, side, CARD.PREVIEW - 14, "BACKGROUND")
    for index = 0, 4 do Block("numeral", 5, 20 + index * 11, index % 2 == 0 and 19 or 14, 2) end
    Block("columnHeader", side, 14, width - side, 8, "BACKGROUND")
    Block("columnText", side + 5, 17, 14, 2)
    local rowHeight = (CARD.PREVIEW - 22) / 4
    for index, quality in ipairs({ "quality4", "quality3", "quality2", "quality4" }) do
        local y = 22 + (index - 1) * rowHeight
        Block(index % 2 == 1 and "row" or "rowStripe", side, y, width - side, rowHeight, "BACKGROUND")
        Block(quality, side + 5, y + 4, index % 2 == 1 and 40 or 32, 3)
        Block("rowSecondary", side + 5, y + 9, 24, 1)
        if index <= 2 then Block("stampBisFill", width - 23, y + 4, 17, 6) end
    end
end

local function CreateCard(parent, option)
    local card = CreateFrame("Button", nil, parent)
    card.key = option.key
    card.border = theme.Border(card, colors.divider, 2, "OVERLAY")
    DrawPreview(card, option.key)
    card.label = theme.Label(card, "Body", colors.text)
    card.label:SetPoint("BOTTOM", 0, 6)
    card.label:SetText(option.label)
    card:SetSize(CARD.WIDTH, CARD.PREVIEW + 14 + math.ceil(card.label:GetStringHeight()))
    local highlight = card:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    theme.SetColor(highlight, colors.highlight)
    return card
end

-- Lifts the setup off the window behind it: the window goes dark, and the setup gets a header bar like the window's
-- own, a brighter surface and a frame in the theme's accent colour.
local TITLE_HEIGHT = 34
local function StandOut(setup, parent)
    local shade = CreateFrame("Frame", nil, parent)
    shade:SetAllPoints()
    shade:SetFrameLevel(parent:GetFrameLevel() + 40)
    shade:Hide()
    theme.Fill(shade, SHADE)
    -- The dark part takes clicks, so nothing behind the setup is pressed by accident. Dragging still moves the window.
    shade:EnableMouse(true)
    shade:RegisterForDrag("LeftButton")
    for _, script in ipairs({ "OnDragStart", "OnDragStop" }) do
        shade:SetScript(script, function() parent:GetScript(script)(parent) end)
    end
    setup.shade = shade
    setup:SetFrameLevel(parent:GetFrameLevel() + 45)
    setup:SetScript("OnShow", function() shade:Show() end)
    setup:SetScript("OnHide", function() shade:Hide() end)

    if not theme.style.lightPanels then
        theme.SetColor(theme.Fill(setup, colors.text, "BACKGROUND", 1), colors.text, 0.07)
    end
    theme.Border(setup, colors.accent, 2, "OVERLAY")
    local edge = CreateFrame("Frame", nil, setup)
    edge:SetPoint("TOPLEFT", -3, 3)
    edge:SetPoint("BOTTOMRIGHT", 3, -3)
    theme.Border(edge, BLACK, 3)

    local bar = CreateFrame("Frame", nil, setup)
    bar:SetPoint("TOPLEFT", 2, -2)
    bar:SetPoint("TOPRIGHT", -2, -2)
    bar:SetHeight(TITLE_HEIGHT)
    theme.Roller(bar)
    -- A new title on the bar, so the bar can't cover it.
    local title = setup.title:GetText()
    setup.title:Hide()
    setup.title = theme.Label(bar, "Heading", colors.wordmark)
    setup.title:SetPoint("LEFT", bar, "LEFT", MARGIN, 0)
    setup.title:SetText(title)
    setup.close:ClearAllPoints()
    setup.close:SetPoint("RIGHT", bar, "RIGHT", -8, 0)
    setup.close:SetFrameLevel(bar:GetFrameLevel() + 5)
end

local function CreateSetup(parent)
    local width = 2 * MARGIN + CARD.PER_ROW * CARD.WIDTH + (CARD.PER_ROW - 1) * CARD.GAP
    local setup = theme.CreateDialog(parent, "Welcome to Lootique", width, 100)
    StandOut(setup, parent)
    local picked = addon.GetTheme()
    local y = -(TITLE_HEIGHT + 14)

    local function Line(text, font, color)
        local label = theme.Label(setup, font, color)
        label:SetPoint("TOPLEFT", MARGIN, y)
        label:SetWidth(width - 2 * MARGIN)
        label:SetJustifyH("LEFT")
        label:SetText(text)
        y = y - math.ceil(label:GetStringHeight()) - 10
        return label
    end

    Line("Pick a theme and a size. You can change both later in Settings.", "Body", colors.text)

    local cards = {}
    for index, option in ipairs(theme.themes) do
        local card = CreateCard(setup, option)
        local column, row = (index - 1) % CARD.PER_ROW, math.floor((index - 1) / CARD.PER_ROW)
        card:SetPoint("TOPLEFT", MARGIN + column * (CARD.WIDTH + CARD.GAP), y - row * (card:GetHeight() + CARD.GAP))
        cards[index] = card
    end
    y = y - math.ceil(#cards / CARD.PER_ROW) * (cards[1]:GetHeight() + CARD.GAP) - 6

    local sizeLabel = theme.Label(setup, "Body", colors.text)
    sizeLabel:SetPoint("TOPLEFT", MARGIN, y - 6)
    sizeLabel:SetText("Window size")
    local sizes = theme.CreateSegmented(setup, SIZES, 84, function(scale)
        addon.SetWindowScale(scale)
        setup.Update()
    end)
    sizes:SetPoint("LEFT", sizeLabel, "RIGHT", 14, 0)
    y = y - 38

    -- Update fills this in with the key as it is now.
    local keyLine = Line(" ", "Small", colors.secondary)

    local done = theme.CreateButton(setup, "Done", 130, 24)
    done:SetPoint("BOTTOMRIGHT", -MARGIN, 14)
    local note = theme.Label(setup, "Small", colors.secondary)
    note:SetPoint("LEFT", setup, "BOTTOMLEFT", MARGIN, 26)
    note:SetPoint("RIGHT", done, "LEFT", -10, 0)
    note:SetJustifyH("LEFT")
    note:SetText("The new theme shows after a quick reload.")
    setup:SetHeight(-y + 42)

    -- Finished (Done or the X): it doesn't come back on this character. Closing the whole window leaves it for next time.
    local function Finish()
        addon.GetPreferences().setupDone = true
        setup:Hide()
    end
    for _, card in ipairs(cards) do
        card:SetScript("OnClick", function()
            picked = card.key
            setup.Update()
        end)
    end
    setup.close:SetScript("OnClick", Finish)
    done:SetScript("OnClick", function()
        Finish()
        if addon.SetTheme(picked) then
            addon.GetPreferences().openAfterReload = true
            ReloadUI()
        end
    end)

    function setup.Update()
        for _, card in ipairs(cards) do
            local active = card.key == picked
            card.border:SetColor(active and colors.accent or colors.divider)
            theme.SetTextColor(card.label, active and colors.accent or colors.text)
        end
        local keyText = addon.GetToggleKeyText()
        keyLine:SetText(keyText and ("Press " .. keyText .. " to open Lootique any time, where you last left it.")
            or "Lootique has no key yet. Pick one in the game's Options, under Keybindings > Lootique.")
        local scale, current = addon.GetWindowScale(), nil
        for _, size in ipairs(SIZES) do
            if math.abs(size.key - scale) < 0.001 then current = size.key end
        end
        sizes:SetSelected(current)
        local reload = picked ~= theme.key
        done:SetText(reload and "Save and reload" or "Done")
        note:SetShown(reload)
    end
    setup.cards, setup.sizes, setup.done, setup.keyLine = cards, sizes, done, keyLine
    return setup
end

-- Called whenever the window opens.
function addon.ShowSetup(parent)
    if addon.GetPreferences().setupDone then return end
    dialog = dialog or CreateSetup(parent)
    dialog.Update()
    dialog:Show()
end

function addon.HideSetup()
    if dialog then dialog:Hide() end
end

events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event)
    self:UnregisterEvent(event)
    if event == "PLAYER_REGEN_ENABLED" then
        BindDefaultKey()
        return
    end
    -- The game loads your keybindings around the same time, so this waits a moment.
    C_Timer.After(BIND_DELAY_SECONDS, BindDefaultKey)
    -- The reload was for the theme picked in the setup: show it.
    local preferences = addon.GetPreferences()
    if preferences.openAfterReload then
        preferences.openAfterReload = nil
        C_Timer.After(1, function() addon.OpenWindow() end)
    end
end)
