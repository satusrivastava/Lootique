local _, addon = ...

local TITLE = "Lootique"
local DEFAULT_MINIMAP_ANGLE = 215
local CLEAR_CHARACTER = "LOOTIQUE_CLEAR_CHARACTER"
local RESET_SETTINGS = "LOOTIQUE_RESET_SETTINGS"
local SWITCH_THEME = "LOOTIQUE_SWITCH_THEME"
local minimapButton

local function PositionMinimapButton()
    if not minimapButton then return end

    local angle = math.rad(tonumber(addon.GetPreferences().minimapAngle) or DEFAULT_MINIMAP_ANGLE)
    local x, y = math.cos(angle), math.sin(angle)
    if GetMinimapShape and GetMinimapShape() == "SQUARE" then
        local edge = math.max(math.abs(x), math.abs(y))
        x, y = x / edge, y / edge
    end
    local radiusX, radiusY = Minimap:GetWidth() / 2 + 5, Minimap:GetHeight() / 2 + 5
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", radiusX * x, radiusY * y)
end

local function UpdateMinimapVisibility()
    if minimapButton then
        minimapButton:SetShown(addon.GetPreferences().showMinimapButton ~= false)
    end
end

local function FollowMinimapCursor()
    local x, y = Minimap:GetCenter()
    if not x or not y then return end

    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    addon.GetPreferences().minimapAngle = math.deg(math.atan2(cursorY / scale - y, cursorX / scale - x))
    PositionMinimapButton()
end

local function HideMinimapTooltip(button)
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

local function CreateMinimapButton()
    if not Minimap then return end

    local button = CreateFrame("Button", "LootiqueMinimapButton", Minimap)
    minimapButton = button
    button:SetSize(31, 31)
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:SetClampedToScreen(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetPoint("TOPLEFT", 7, -5)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 5.5, -4.5)
    icon:SetTexture("Interface\\AddOns\\Lootique\\Media\\Lootique")

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    button:SetScript("OnClick", function(self, mouseButton)
        HideMinimapTooltip(self)
        if mouseButton == "RightButton" then
            addon.OpenSettings()
        elseif IsControlKeyDown() then
            addon.ToggleWishList()
        else
            addon.ToggleBrowser()
        end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText(TITLE)
        GameTooltip:AddLine("Left-click to open the Browser where you left it.", 1, 1, 1)
        GameTooltip:AddLine("Ctrl-click to open your wish list.", 1, 1, 1)
        GameTooltip:AddLine("Right-click for settings. Drag to move.", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", HideMinimapTooltip)
    button:SetScript("OnDragStart", function(self)
        HideMinimapTooltip(self)
        self:SetScript("OnUpdate", FollowMinimapCursor)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        HideMinimapTooltip(self)
    end)
    Minimap:HookScript("OnSizeChanged", PositionMinimapButton)

    PositionMinimapButton()
    UpdateMinimapVisibility()
end

-- Settings pages --------------------------------------------------------------------------------
-- The same options appear twice: on the game's AddOns panel (Options > AddOns > Lootique), in the game's look, and
-- on the Settings page inside the Lootique window, in Lootique's own look. Both are built by BuildSettings from one
-- list, so they always offer the same options, and every change refreshes both.
local PAGE_WIDTH = 600
local LEFT = 16
local INDENT = 26
local HELP_WIDTH = 540
local theme = addon.theme
local colors = theme.colors

-- The two looks. Font objects (by name for the game's own), and text colours (nil keeps the font's colour).
local SKINS = {
    game = {
        heading = "GameFontNormal", label = "GameFontHighlight", help = "GameFontHighlightSmall", status = "GameFontNormal",
        helpColor = { 0.75, 0.75, 0.75 }, labelColor = { 1, 1, 1 }, dimColor = { 0.5, 0.5, 0.5 },
        ruleColor = { 1, 0.82, 0, 0.25 },
    },
    lootique = {
        heading = theme.fonts.Heading, label = theme.fonts.Body, help = theme.fonts.Small, status = theme.fonts.Body,
        headingColor = colors.inkHeading, labelColor = colors.rowText, helpColor = colors.rowSecondary,
        dimColor = colors.rowDivider, statusColor = colors.ink, ruleColor = colors.ink, ruleAlpha = 0.35,
        plain = true,
    },
}

local function Text(parent, skin, kind)
    local label = parent:CreateFontString(nil, "ARTWORK")
    local font = skin[kind]
    label:SetFontObject(type(font) == "string" and _G[font] or font)
    local color = skin[kind .. "Color"]
    if color then label:SetTextColor(color[1], color[2], color[3], color[4] or 1) end
    -- Ink on parchment has no drop shadow.
    if skin.plain then label:SetShadowColor(0, 0, 0, 0) end
    return label
end

local function NewLayout(content, skin)
    local layout = { content = content, skin = skin, y = -12, refreshers = {} }

    function layout:Space(height) self.y = self.y - height end

    function layout:Heading(text)
        self:Space(10)
        local label = Text(content, skin, "heading")
        label:SetPoint("TOPLEFT", LEFT, self.y)
        label:SetText(text)
        local rule = content:CreateTexture(nil, "ARTWORK")
        local color = skin.ruleColor
        rule:SetColorTexture(color[1], color[2], color[3], skin.ruleAlpha or color[4] or 1)
        rule:SetHeight(1)
        rule:SetPoint("LEFT", label, "RIGHT", 8, 0)
        rule:SetPoint("RIGHT", content, "RIGHT", -LEFT, 0)
        self:Space(math.max(22, label:GetStringHeight() + 8))
    end

    -- indent: how far right of the page's left edge the text starts (under a tickbox's label).
    function layout:Help(text, indent)
        indent = indent or 0
        local label = Text(content, skin, "help")
        label:SetPoint("TOPLEFT", LEFT + 2 + indent, self.y + 2)
        label:SetWidth(HELP_WIDTH - indent)
        label:SetJustifyH("LEFT")
        label:SetText(text)
        self:Space(math.max(14, label:GetStringHeight()) + 6)
        return label
    end

    function layout:Label(text, x, y)
        local label = Text(content, skin, "label")
        label:SetPoint("TOPLEFT", x, (y or self.y) - 5)
        label:SetText(text)
        return label
    end

    -- A tickbox bound to a preference. default: the value while the preference is unset.
    -- parent: another tickbox from this page; this one is greyed out while that one is off.
    function layout:Check(text, help, key, default, onChange, parent)
        local indent = parent and INDENT or 0
        local check = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
        check:SetSize(24, 24)
        check:SetPoint("TOPLEFT", LEFT + indent - 1, self.y)
        local label = Text(content, skin, "label")
        label:SetPoint("LEFT", check, "RIGHT", 3, 0)
        label:SetText(text)
        check.label = label
        check:SetHitRectInsets(0, -label:GetStringWidth() - 3, 0, 0)
        check.children = {}
        if parent then table.insert(parent.children, check) end

        local function Value()
            local value = addon.GetPreferences()[key]
            if value == nil then return default end
            return value == true
        end
        local function Shade()
            for _, child in ipairs(check.children) do
                local on = check:GetChecked() and check:IsEnabled()
                child:SetEnabled(on)
                local color = on and skin.labelColor or skin.dimColor
                child.label:SetTextColor(color[1], color[2], color[3])
                if child.Shade then child.Shade() end
            end
        end
        check.Shade = Shade
        check:SetScript("OnClick", function(self)
            local checked = self:GetChecked() and true or false
            -- Store only changes from the default, so Reset settings and new defaults stay simple.
            if checked == default then checked = nil end
            addon.GetPreferences()[key] = checked
            checked = self:GetChecked() and true or false
            Shade()
            if onChange then onChange(checked) end
            layout.Changed()
        end)
        table.insert(self.refreshers, function()
            check:SetChecked(Value())
            if not parent then Shade() end
        end)
        self:Space(26)
        if help then self:Help(help, indent + 27) end
        return check
    end

    -- Buttons side by side on one row.
    function layout:Buttons(buttons, indent)
        local x = LEFT + 2 + (indent or 0)
        local made = {}
        for _, spec in ipairs(buttons) do
            local button = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
            button:SetSize(spec.width or 170, 22)
            button:SetPoint("TOPLEFT", x, self.y)
            button:SetText(spec.text)
            button:SetScript("OnClick", spec.onClick)
            x = x + (spec.width or 170) + 8
            made[#made + 1] = button
        end
        self:Space(28)
        return made
    end

    function layout:Refresh()
        for _, refresh in ipairs(self.refreshers) do refresh() end
    end

    return layout
end

local function Dropdown(parent, width, getText, build)
    local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    dropdown:SetSize(width, 24)
    dropdown:SetupMenu(function(_, root) build(root, dropdown) end)
    dropdown.Update = function() dropdown:OverrideText(getText()) end
    return dropdown
end

-- A number with - and + beside it. Typing a number and pressing Enter (or clicking elsewhere) applies it; Escape
-- puts the current value back. set applies a value and may change it (kept within limits); the box then shows what
-- get returns. Sync shows the current value unless you are typing in the box.
local function NumberField(parent, skin, width, get, set, step, suffix, onChange)
    local field = CreateFrame("Frame", nil, parent)
    local minus = CreateFrame("Button", nil, field, "UIPanelButtonTemplate")
    minus:SetSize(22, 22)
    minus:SetPoint("LEFT", 0, 0)
    minus:SetText("-")
    local box
    if skin == SKINS.lootique then
        box = theme.CreateInput(field, width, 4)
        box:SetHeight(22)
        box:SetTextInsets(2, 2, 0, 0)
        box:SetPoint("LEFT", minus, "RIGHT", 6, 0)
    else
        box = CreateFrame("EditBox", nil, field, "InputBoxTemplate")
        box:SetSize(width, 20)
        box:SetPoint("LEFT", minus, "RIGHT", 9, 0)
        box:SetAutoFocus(false)
        box:SetMaxLetters(4)
    end
    box:SetNumeric(true)
    box:SetJustifyH("CENTER")
    local right = box
    if suffix then
        local label = Text(field, skin, "label")
        label:SetPoint("LEFT", box, "RIGHT", 3, 0)
        label:SetText(suffix)
        right = label
    end
    local plus = CreateFrame("Button", nil, field, "UIPanelButtonTemplate")
    plus:SetSize(22, 22)
    plus:SetPoint("LEFT", right, "RIGHT", 4, 0)
    plus:SetText("+")
    field:SetSize(22 + 9 + width + (suffix and 16 or 0) + 4 + 22, 22)
    field.box = box

    function field.Update() box:SetText(tostring(get())) end
    function field.Sync()
        if not box:HasFocus() then field.Update() end
    end
    local function Apply(value)
        if value and value ~= get() then
            set(value)
            if onChange then onChange() end
        end
        field.Update()
    end
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self)
        field.Update()
        self:ClearFocus()
    end)
    box:HookScript("OnEditFocusLost", function(self) Apply(tonumber(self:GetText())) end)
    minus:SetScript("OnClick", function() box:ClearFocus(); Apply(get() - step) end)
    plus:SetScript("OnClick", function() box:ClearFocus(); Apply(get() + step) end)
    return field
end

-- Every option on these pages, cleared by Reset settings. Lists, filters and Browser pages are not here.
local SETTING_KEYS = {
    "showMinimapButton", "openInstance", "minimapAngle", "windowScale", "windowCenter", "windowSize", "lockWindow", "closeOnEscape", "textSize", "theme", "font",
    "tooltipLine", "tooltipAlts", "tooltipRank", "guideStamps", "pvpStamps", "pvpNotes", "schoolNotes",
    "autoAcquired",
    "dropAlert", "alertSound", "alertSoundKey", "instanceReminder",
}

-- Every built page. A change on one refreshes them all, so the two pages always agree.
local pages = {}
local function RefreshPages()
    for _, page in ipairs(pages) do
        if page.active then page.Refresh() end
    end
end

local function SetStatus(text)
    for _, page in ipairs(pages) do
        if page.active then page.status:SetText(text) end
    end
end

-- The size numbers follow the window: the corner grip, a scale that no longer fits, Reset.
addon.OnWindowResized = function()
    for _, page in ipairs(pages) do
        if page.active then page.SyncWindow() end
    end
end

-- Builds every option into `content` in a look from SKINS. Returns the page: Refresh, SyncWindow, status.
local function BuildSettings(content, skin)
    local page = { active = true }
    local layout = NewLayout(content, skin)
    layout.Changed = RefreshPages
    local version = addon.api.GetAddOnMetadata and addon.api.GetAddOnMetadata("Lootique", "Version")

    -- Display
    layout:Heading("Display")
    layout:Check("Show minimap button", "Left-click opens the Browser, Ctrl-click your wish list, right-click"
        .. " these settings. Drag it to move it.", "showMinimapButton", true, UpdateMinimapVisibility)
    layout:Check("Open on the dungeon or raid you're in", "The minimap button and /lq show that place's loot, on the"
        .. " wing you're in. Only the first time in each place, so pages you pick stay put.",
        "openInstance", true)
    layout:Check("Lock the window", "Stops the Lootique window from being dragged or resized by accident.",
        "lockWindow", false, addon.ApplyWindowLock)
    layout:Check("Close with Esc", "Pressing Esc closes the Lootique window.", "closeOnEscape", true,
        addon.ApplyCloseOnEscape)
    layout:Label("Keybind", LEFT + 4)
    local keybind = layout:Label("", LEFT + 110)
    table.insert(layout.refreshers, function() keybind:SetText(addon.GetToggleKeyText() or "Not set") end)
    layout:Space(24)
    layout:Help("Opens and closes Lootique where you last left it. Change it in the game's Options, under"
        .. " Keybindings > Lootique.")
    -- Theme and font: picked from a list. A new theme needs a reload, so it asks first.
    layout:Label("Theme", LEFT + 4)
    local themePicker = Dropdown(content, 170, function()
        local key = addon.GetTheme()
        for _, option in ipairs(theme.themes) do
            if option.key == key then return option.label end
        end
        return ""
    end, function(root)
        for _, option in ipairs(theme.themes) do
            root:CreateRadio(option.label, function() return addon.GetTheme() == option.key end, function()
                if option.key == addon.GetTheme() then return end
                StaticPopup_Show(SWITCH_THEME, option.label, nil, option.key)
            end)
        end
    end)
    themePicker:SetPoint("TOPLEFT", LEFT + 110, layout.y)
    table.insert(layout.refreshers, themePicker.Update)
    layout:Space(30)
    layout:Help("Ledger is the original parchment look, Linen is plain and light, and Herbarium is green. The others"
        .. " are dark, and Black Lotus is the darkest. Switching reloads your interface.")
    layout:Label("Font", LEFT + 4)
    local fontPicker = Dropdown(content, 170, function()
        local key = addon.GetFont()
        for _, option in ipairs(theme.fontChoices) do
            if option.key == key then return option.label end
        end
        return ""
    end, function(root, dropdown)
        for _, option in ipairs(theme.fontChoices) do
            if theme.FontAvailable(option.key) then
                root:CreateRadio(option.label, function() return addon.GetFont() == option.key end, function()
                    addon.SetFont(option.key)
                    dropdown.Update()
                    RefreshPages()
                end)
            end
        end
    end)
    fontPicker:SetPoint("TOPLEFT", LEFT + 110, layout.y)
    table.insert(layout.refreshers, fontPicker.Update)
    layout:Space(30)
    layout:Help("The lettering in the Lootique window. Noto Sans is clean and plain, Atkinson Hyperlegible is made"
        .. " to be easy to read, Alegreya is a book font and Arial Narrow is the game's chat font. The \"Lootique\""
        .. " title keeps its own.")
    -- Window scale, text size and window size: numbers to type in, or nudge with - and +.
    local minScale, maxScale = addon.GetWindowScaleRange()
    layout:Label("Window scale", LEFT + 4)
    local scale = NumberField(content, skin, 40, function() return math.floor(addon.GetWindowScale() * 100 + 0.5) end,
        function(percent) addon.SetWindowScale(percent / 100) end, 5, "%", RefreshPages)
    scale:SetPoint("TOPLEFT", LEFT + 110, layout.y)
    table.insert(layout.refreshers, scale.Sync)
    layout:Space(28)
    layout:Help(("Makes everything in the Lootique window bigger or smaller, from %d%% to %d%%. Type a number or use"
        .. " - and +."):format(math.floor(minScale * 100 + 0.5), math.floor(maxScale * 100 + 0.5)))
    local minText, maxText = addon.GetTextSizeRange()
    layout:Label("Text size", LEFT + 4)
    local textSize = NumberField(content, skin, 40, function() return math.floor(addon.GetTextSize() * 100 + 0.5) end,
        function(percent) addon.SetTextSize(percent / 100) end, 5, "%", RefreshPages)
    textSize:SetPoint("TOPLEFT", LEFT + 110, layout.y)
    table.insert(layout.refreshers, textSize.Sync)
    layout:Space(28)
    layout:Help(("Makes the text in the Lootique window bigger or smaller, from %d%% to %d%%, on top of the window"
        .. " scale."):format(math.floor(minText * 100 + 0.5), math.floor(maxText * 100 + 0.5)))
    layout:Label("Window size", LEFT + 4)
    layout:Label("Width", LEFT + 110)
    local width = NumberField(content, skin, 44, function() return (addon.GetWindowSize()) end,
        function(value) addon.SetWindowSize(value, nil) end, 10, nil, RefreshPages)
    width:SetPoint("TOPLEFT", LEFT + 152, layout.y)
    layout:Label("Height", LEFT + 290)
    local height = NumberField(content, skin, 44, function() return select(2, addon.GetWindowSize()) end,
        function(value) addon.SetWindowSize(nil, value) end, 10, nil, RefreshPages)
    height:SetPoint("TOPLEFT", LEFT + 336, layout.y)
    function page.SyncWindow()
        scale.Sync()
        width.Sync()
        height.Sync()
    end
    table.insert(layout.refreshers, page.SyncWindow)
    layout:Space(28)
    local _, _, minWidth, minHeight = addon.GetWindowSize()
    layout:Help(("The window's width and height (at least %d by %d, at most your screen). You can also drag its"
        .. " bottom-right corner. Lootique remembers the size for this character."):format(minWidth, minHeight))
    layout:Buttons({
        { text = "Reset window size and position", width = 210, onClick = function() addon.ResetWindowPosition() end },
        { text = "Reset minimap position", onClick = function()
            addon.GetPreferences().minimapAngle = nil
            PositionMinimapButton()
        end },
    })

    -- Item tooltips
    layout:Heading("Item tooltips")
    local tooltipLine = layout:Check("Show your lists in item tooltips", "Adds a Lootique line to any item"
        .. " that one of your lists still needs, and names the lists. Items you already have get no line.",
        "tooltipLine", true)
    layout:Check("Include your other characters", "Also names your alts whose lists still need the item.",
        "tooltipAlts", true, nil, tooltipLine)
    layout:Check("Show how your spec's guide ranks it", "Adds a Lootique line such as \"BiS for Fury\" to gear your"
        .. " spec's best-in-slot guide ranks, wherever you see it: loot rolls, the Auction House, links in chat.",
        "tooltipRank", true)

    -- Notes and hints in the Lootique window
    local function Redraw() if addon.RefreshList then addon.RefreshList() end end
    layout:Heading("Notes and hints")
    layout:Check("Show guide stamps outside By Class & Spec", "BiS, Great, Good and Okay stamps from your spec's"
        .. " guide on the Browse tabs, in search and on your lists. By Class & Spec always shows them.",
        "guideStamps", true, Redraw)
    layout:Check("Show BiS-PvP stamps", "Marks your spec's best PvP gear. PvE comes first: gear the guide ranks keeps"
        .. " its own stamp and says \"BiS for PvP\" beside it.", "pvpStamps", true, Redraw)
    layout:Check("Show PvP notes", "Adds \"Good for PvP: high Stamina\" to gear with lots of Stamina and stats your"
        .. " spec uses.", "pvpNotes", true, Redraw)
    layout:Check("Show spell school notes", "For Mages and Warlocks: gear that only helps one school of spells says"
        .. " so, such as \"BiS for Fire\" or \"Frost spells only\".", "schoolNotes", true, Redraw)

    -- Wish list
    layout:Heading("Wish list")
    layout:Check("Tick off items when you get them", "Checks your bags, bank and equipped gear for items on this"
        .. " character's own list, with a private note in your chat window (only you see it).", "autoAcquired", true,
        function(checked)
            if checked and addon.ScanAcquired then addon.ScanAcquired() end
        end)

    -- Alerts
    layout:Heading("Alerts")
    local dropAlert = layout:Check("Tell me when a wanted item drops", "Shows a private note in your chat window"
        .. " (only you see it) when an item from your lists is in the loot you open or comes up for a roll. Alts"
        .. " count only for items you can mail to them. Lootique never loots or rolls for you.", "dropAlert", true,
        addon.UpdateAlertEvents)
    local sound = layout:Check("Play a sound", nil, "alertSound", false, nil, dropAlert)
    local soundPicker = Dropdown(content, 130, function()
        local chosen = addon.GetAlertSound()
        return chosen and chosen.label or ""
    end, function(root, dropdown)
        for _, option in ipairs(addon.alertSounds) do
            root:CreateRadio(option.label, function() return addon.GetAlertSound() == option end, function()
                addon.GetPreferences().alertSoundKey = option.key
                dropdown.Update()
                addon.PlayAlertSound()
                RefreshPages()
            end)
        end
    end)
    soundPicker:SetPoint("LEFT", sound.label, "RIGHT", 14, 0)
    table.insert(layout.refreshers, soundPicker.Update)
    local test = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    test:SetSize(70, 22)
    test:SetPoint("LEFT", soundPicker, "RIGHT", 8, 0)
    test:SetText("Test")
    test:SetScript("OnClick", addon.PlayAlertSound)
    -- The picker follows the tickbox: greyed out while sounds or alerts are off.
    local shadeSound = sound.Shade
    sound.Shade = function()
        shadeSound()
        local on = sound:GetChecked() and sound:IsEnabled()
        soundPicker:SetEnabled(on)
        test:SetEnabled(on)
    end
    sound:HookScript("OnClick", sound.Shade)
    layout:Space(4)
    layout:Check("Remind me when I enter a dungeon or raid", "Shows a private note in your chat window"
        .. " (only you see it) with how many items on your lists drop there. Type /lq here inside to open that"
        .. " place in the Browser.", "instanceReminder", true,
        addon.UpdateAlertEvents)

    -- Data
    layout:Heading("Data")
    layout:Buttons({
        { text = "Reload item data", onClick = function()
            addon.ReloadItemData()
            SetStatus("Item data reloaded.")
        end },
    })
    layout:Help("Reads item names, stats and the loot tables again. Your lists stay as they are.")
    layout:Buttons({
        { text = "Clear character wish list", onClick = function()
            if addon.HasCharacterItems() then
                StaticPopup_Show(CLEAR_CHARACTER)
            else
                SetStatus("This character's wish list is already empty.")
            end
        end },
    })
    layout:Help("Removes every saved item from this character's own list. Your other lists stay.")
    layout:Buttons({
        { text = "Reset settings", onClick = function() StaticPopup_Show(RESET_SETTINGS) end },
    })
    layout:Help("Puts every option here back to how it started, for this character. Your lists,"
        .. " filters and Browser pages stay as they are.")
    page.status = Text(content, skin, "status")
    page.status:SetPoint("TOPLEFT", LEFT + 2, layout.y)
    layout:Space(20)

    -- About. Short and friendly; licence and data notices live in the LICENSE and README files.
    layout:Heading("About")
    layout:Help(table.concat({
        TITLE .. (version and (" " .. version) or "") .. ", created by Bonkington-Firemaw and inspired by AtlasLoot.",
        "Made for everyone still chasing that one last drop. Good luck on your rolls!",
        "BiS picks follow Wowhead's best-in-slot guides.",
        "Type /lq to open Lootique, or /lq here inside a dungeon or raid.",
    }, "\n\n"))
    content:SetHeight(-layout.y + 12)

    function page.Refresh()
        layout:Refresh()
        sound.Shade()
    end
    pages[#pages + 1] = page
    return page
end

-- Popups shared by both pages.
local function RegisterPopups()
    StaticPopupDialogs[SWITCH_THEME] = {
        text = "Switch Lootique to the %s theme? This reloads your interface.",
        button1 = RELOADUI or "Reload",
        button2 = CANCEL or "Cancel",
        OnAccept = function(_, key)
            addon.SetTheme(key)
            ReloadUI()
        end,
        OnCancel = function()
            RefreshPages()
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    StaticPopupDialogs[CLEAR_CHARACTER] = {
        text = "Clear all saved items from this character's Lootique wish list?",
        button1 = DELETE or "Delete",
        button2 = CANCEL or "Cancel",
        OnAccept = function()
            addon.ClearCharacterList()
            SetStatus("Character wish list cleared.")
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    StaticPopupDialogs[RESET_SETTINGS] = {
        text = "Put every Lootique setting back to how it started? Your lists stay as they are.",
        button1 = RESET or "Reset",
        button2 = CANCEL or "Cancel",
        OnAccept = function()
            local preferences = addon.GetPreferences()
            for _, key in ipairs(SETTING_KEYS) do preferences[key] = nil end
            addon.SetWindowScale(1)
            addon.SetTextSize(1)
            addon.ApplyFont()
            addon.ResetWindowPosition()
            addon.ApplyWindowLock()
            addon.ApplyCloseOnEscape()
            PositionMinimapButton()
            UpdateMinimapVisibility()
            addon.UpdateAlertEvents()
            -- Tick off items when you get them is on again by default, so catch up on what you already have.
            if addon.ScanAcquired then addon.ScanAcquired() end
            RefreshPages()
            SetStatus("Settings reset.")
            -- Back to the Ledger theme: that one shows after a reload.
            if addon.GetTheme() ~= theme.key then StaticPopup_Show(SWITCH_THEME, "Ledger", nil, "ledger") end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
end

-- The game's AddOns panel: title, version, Open buttons, then every option in the game's look.
local function RegisterSettings()
    RegisterPopups()
    if not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then return end

    local panel = CreateFrame("Frame")
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 18, -16)
    title:SetText(TITLE)
    local version = addon.api.GetAddOnMetadata and addon.api.GetAddOnMetadata("Lootique", "Version")
    local versionText = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    versionText:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 6, 1)
    versionText:SetText(version or "")

    local openList = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openList:SetSize(130, 22)
    openList:SetPoint("TOPRIGHT", -36, -12)
    openList:SetText("Open wish list")
    openList:SetScript("OnClick", function() addon.OpenWindow(true) end)
    local openBrowser = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBrowser:SetSize(130, 22)
    openBrowser:SetPoint("RIGHT", openList, "LEFT", -8, 0)
    openBrowser:SetText("Open Browser")
    openBrowser:SetScript("OnClick", function() addon.OpenWindow(false) end)

    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -44)
    scroll:SetPoint("BOTTOMRIGHT", -30, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(PAGE_WIDTH, 1)
    scroll:SetScrollChild(content)
    local page = BuildSettings(content, SKINS.game)
    page.Refresh()

    panel.OnRefresh = page.Refresh
    panel:SetScript("OnShow", function()
        page.Refresh()
        page.status:SetText("")
    end)
    panel:Hide()
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, TITLE))
end

-- The Settings page inside the Lootique window: parchment, ink headings, a wooden roller along the bottom. Built
-- into `parent` (the window's page frame). Rebuild lays it out again after a Text size change, since its spacing
-- follows the text.
function addon.CreateSettingsPage(parent)
    theme.Surface(parent, "row", "BACKGROUND", -1)
    theme.Grain(parent, 0.25, "BACKGROUND", 0)
    local footer = CreateFrame("Frame", nil, parent)
    footer:SetPoint("BOTTOMLEFT")
    footer:SetPoint("BOTTOMRIGHT")
    footer:SetHeight(38)
    theme.Roller(footer)
    local note = theme.Label(footer, "Small", colors.rollerText)
    note:SetPoint("LEFT", 20, 0)
    note:SetText("Changes apply at once (a new theme after a reload). The same settings are also in the game's"
        .. " Options, under AddOns > Lootique.")

    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local page
    -- One layout per text size, kept for reuse: stepping the size up and down doesn't build the page again each
    -- time (WoW never frees frames).
    local built = {}
    function parent:Rebuild()
        if page then
            page.active = false
            for index = #pages, 1, -1 do
                if pages[index] == page then table.remove(pages, index) end
            end
        end
        if self.content then self.content:Hide() end
        local key = math.floor((theme.textScale or 1) * 100 + 0.5) .. theme.fontFace
        local layout = built[key]
        if layout then
            layout.page.active = true
            pages[#pages + 1] = layout.page
            layout.content:Show()
        else
            local content = CreateFrame("Frame", nil, scroll)
            content:SetSize(PAGE_WIDTH + 2 * LEFT, 1)
            layout = { content = content, page = BuildSettings(content, SKINS.lootique) }
            built[key] = layout
        end
        page = layout.page
        self.content = layout.content
        scroll:SetScrollChild(layout.content)
        if scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
        page.Refresh()
        page.status:SetText("")
    end
    -- The page column sits in the middle of the window.
    function parent:Center()
        local x = math.max(0, math.floor(((self:GetWidth() or 0) - PAGE_WIDTH - 2 * LEFT) / 2))
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", x, -10)
        scroll:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", x, 6)
        scroll:SetWidth(PAGE_WIDTH + 2 * LEFT)
    end
    parent:SetScript("OnShow", function(self)
        self:Center()
        if page then
            page.Refresh()
            page.status:SetText("")
        end
    end)
    parent:SetScript("OnSizeChanged", parent.Center)
    parent:Rebuild()
    parent:Center()
end


local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    -- Saved data is checked and migrated before anything reads it.
    addon.MigrateSavedData()
    addon.ApplyTheme()
    addon.ApplyTextSize()
    addon.ApplyFont()
    addon.RegisterCurrentCharacter()
    RegisterSettings()
    CreateMinimapButton()
end)
