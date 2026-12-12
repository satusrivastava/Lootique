local _, addon = ...

local TITLE = "Lootique"
local DEFAULT_MINIMAP_ANGLE = 215
local CLEAR_CHARACTER = "LOOTIQUE_CLEAR_CHARACTER"
local RESET_SETTINGS = "LOOTIQUE_RESET_SETTINGS"
local settingsCategory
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

-- Settings panel ----------------------------------------------------------------------------------
-- One scrolling page in sections. Each option has a line of plain help under it. Controls are laid out
-- top to bottom by a small cursor, so adding an option never means moving every number below it.
local PAGE_WIDTH = 600
local LEFT = 16
local INDENT = 26
local HELP_WIDTH = 540

local function NewLayout(content)
    local layout = { content = content, y = -12, refreshers = {} }

    function layout:Space(height) self.y = self.y - height end

    function layout:Heading(text)
        self:Space(10)
        local label = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        label:SetPoint("TOPLEFT", LEFT, self.y)
        label:SetText(text)
        local rule = content:CreateTexture(nil, "ARTWORK")
        rule:SetColorTexture(1, 0.82, 0, 0.25)
        rule:SetHeight(1)
        rule:SetPoint("LEFT", label, "RIGHT", 8, 0)
        rule:SetPoint("RIGHT", content, "RIGHT", -LEFT, 0)
        self:Space(22)
    end

    -- indent: how far right of the page's left edge the text starts (under a tickbox's label).
    function layout:Help(text, indent)
        indent = indent or 0
        local label = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        label:SetPoint("TOPLEFT", LEFT + 2 + indent, self.y + 2)
        label:SetWidth(HELP_WIDTH - indent)
        label:SetJustifyH("LEFT")
        label:SetTextColor(0.75, 0.75, 0.75)
        label:SetText(text)
        self:Space(math.max(14, label:GetStringHeight()) + 6)
        return label
    end

    -- A tickbox bound to a preference. default: the value while the preference is unset.
    -- parent: another tickbox from this page; this one is greyed out while that one is off.
    function layout:Check(text, help, key, default, onChange, parent)
        local indent = parent and INDENT or 0
        local check = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
        check:SetSize(24, 24)
        check:SetPoint("TOPLEFT", LEFT + indent - 1, self.y)
        local label = check:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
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
                child.label:SetTextColor(on and 1 or 0.5, on and 1 or 0.5, on and 1 or 0.5)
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

-- Every option on this page, cleared by Reset settings. Lists, filters and Browser pages are not here.
local SETTING_KEYS = {
    "showMinimapButton", "minimapAngle", "windowScale", "windowCenter",
    "tooltipLine", "tooltipAlts", "tooltipRank", "guideStamps", "pvpStamps", "upgradeArrows", "pvpNotes", "schoolNotes",
    "autoAcquired",
    "dropAlert", "alertSound", "alertSoundKey", "instanceReminder",
}

local function RegisterSettings()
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

    local layout = NewLayout(content)
    local status

    -- Display
    layout:Heading("Display")
    layout:Check("Show minimap button", "Left-click opens the Browser, Ctrl-click your wish list, right-click"
        .. " these settings. Drag it to move it.", "showMinimapButton", true, UpdateMinimapVisibility)
    local scaleLabel = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    scaleLabel:SetPoint("TOPLEFT", LEFT + 4, layout.y - 5)
    scaleLabel:SetText("Window size")
    local function ScaleText(value) return ("%d%%"):format(math.floor(value * 100 + 0.5)) end
    local scale = Dropdown(content, 110, function() return ScaleText(addon.GetWindowScale()) end, function(root, dropdown)
        for _, value in ipairs(addon.GetWindowScales()) do
            root:CreateRadio(ScaleText(value), function() return addon.GetWindowScale() == value end, function()
                addon.SetWindowScale(value)
                dropdown.Update()
            end)
        end
    end)
    scale:SetPoint("TOPLEFT", LEFT + 110, layout.y)
    table.insert(layout.refreshers, scale.Update)
    layout:Space(28)
    layout:Help("Makes the Lootique window bigger or smaller. It still shrinks to fit small screens.")
    layout:Buttons({
        { text = "Reset window position", onClick = function() addon.ResetWindowPosition() end },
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
    layout:Check("Show green upgrade arrows", "A small green arrow on an item's icon when your spec's guide ranks it"
        .. " above what you wear in that slot.", "upgradeArrows", true, Redraw)
    layout:Check("Show PvP notes", "Adds \"Good for PvP: high Stamina\" to gear with lots of Stamina and stats your"
        .. " spec uses.", "pvpNotes", true, Redraw)
    layout:Check("Show spell school notes", "For Mages and Warlocks: gear that only helps one school of spells says"
        .. " so, such as \"BiS for Fire\" or \"Frost spells only\".", "schoolNotes", true, Redraw)

    -- Wish list
    layout:Heading("Wish list")
    layout:Check("Tick off items when you get them", "Checks your bags, bank and equipped gear for items on this"
        .. " character's own list.", "autoAcquired", true, function(checked)
        if checked and addon.ScanAcquired then addon.ScanAcquired() end
    end)

    -- Alerts
    layout:Heading("Alerts")
    local dropAlert = layout:Check("Tell me when a wanted item drops", "Says so in chat when an item from your"
        .. " lists is in the loot you open or comes up for a roll. Alts count only for items you can mail to"
        .. " them. Lootique never loots or rolls for you.", "dropAlert", true, addon.UpdateAlertEvents)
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
    layout:Check("Remind me when I enter a dungeon or raid", "Says in chat how many items on your lists drop"
        .. " there. Type /lq here inside to open that place in the Browser.", "instanceReminder", true,
        addon.UpdateAlertEvents)

    -- Data
    layout:Heading("Data")
    layout:Buttons({
        { text = "Reload item data", onClick = function()
            addon.ReloadItemData()
            status:SetText("Item data reloaded.")
        end },
    })
    layout:Help("Reads item names, stats and the loot tables again. Your lists stay as they are.")
    layout:Buttons({
        { text = "Clear character wish list", onClick = function()
            if addon.HasCharacterItems() then
                StaticPopup_Show(CLEAR_CHARACTER)
            else
                status:SetText("This character's wish list is already empty.")
            end
        end },
    })
    layout:Help("Removes every saved item from this character's own list. Your other lists stay.")
    layout:Buttons({
        { text = "Reset settings", onClick = function() StaticPopup_Show(RESET_SETTINGS) end },
    })
    layout:Help("Puts every option on this page back to how it started, for this character. Your lists,"
        .. " filters and Browser pages stay as they are.")
    status = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    status:SetPoint("TOPLEFT", LEFT + 2, layout.y)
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

    local function RefreshPanel()
        layout:Refresh()
        sound.Shade()
    end

    StaticPopupDialogs[CLEAR_CHARACTER] = {
        text = "Clear all saved items from this character's Lootique wish list?",
        button1 = DELETE or "Delete",
        button2 = CANCEL or "Cancel",
        OnAccept = function()
            addon.ClearCharacterList()
            status:SetText("Character wish list cleared.")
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
            addon.ResetWindowPosition()
            PositionMinimapButton()
            UpdateMinimapVisibility()
            addon.UpdateAlertEvents()
            -- Tick off items when you get them is on again by default, so catch up on what you already have.
            if addon.ScanAcquired then addon.ScanAcquired() end
            RefreshPanel()
            status:SetText("Settings reset.")
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }

    panel.OnRefresh = RefreshPanel
    panel:SetScript("OnShow", function()
        RefreshPanel()
        status:SetText("")
    end)
    panel:Hide()
    settingsCategory = Settings.RegisterCanvasLayoutCategory(panel, TITLE)
    Settings.RegisterAddOnCategory(settingsCategory)
end

function addon.OpenSettings()
    if settingsCategory and Settings.OpenToCategory then
        addon.CloseWindow()
        Settings.OpenToCategory(settingsCategory:GetID())
    else
        DEFAULT_CHAT_FRAME:AddMessage(TITLE .. ": The AddOns settings panel is unavailable.")
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    -- Saved data is checked and migrated before anything reads it.
    addon.MigrateSavedData()
    addon.RegisterCurrentCharacter()
    RegisterSettings()
    CreateMinimapButton()
end)
