local _, addon = ...

local api = addon.api
local window, wishList, collections, activeCollection, activeSource
local browseItems, browseSources = {}, {}
local activeCategory
local browsingSpec = false
local activeSpecClass, activeSpec
local specByClass = {}
local allInstances = false
local showingList = false
local currentCharacter, viewedCharacter, customListID
local focusedItem, crossClassFocus
local hideSaved, switchingView = false, false
local searchAll = true
local searchByView = { browse = "", list = "" }
local requested, itemDetails = {}, {}
local requestQueue, queuedItems, requestPosition = {}, {}, 1
local searchTicker, indexTicker, statTicker, refreshPending
local statQueue, statQueued = {}, {}
local searchGeneration, releaseGeneration = 0, 0
local tooltipOwner
local Refresh, JumpToSource, OpenNoteEditor, UpdateSidebar, ReadItemDetails, UpdateView, SwitchView
local noteEditor, noteEntry, exportDialog, confirmDialog
local recommendations = {}
local stripes = setmetatable({}, { __mode = "k" })
-- Tokens in the Browser: which are open (by place and token), and for each shown row, its token parent or its
-- token details. The last two are rebuilt by every Refresh.
local tokenView = { expanded = {}, children = {}, parentOf = {}, info = {}, focusOpened = {} }
function tokenView.HasReward(tokenID, rewardID)
    for _, id in ipairs(addon.GetTokenRewards and addon.GetTokenRewards(tokenID) or {}) do
        if id == rewardID then return true end
    end
    return false
end
local theme = addon.theme
local colors = theme.colors

-- Window layout from the UI refresh design: header, navigation bar, filter row, sidebar and results, footer.
-- WINDOW_WIDTH and WINDOW_HEIGHT are the largest default size; the corner grip resizes the window between the
-- minimum and the screen. BASE_SCALE is the 100% scale (1.1.0's 80%), so the window suits a 1080p screen at the
-- game's default UI scale. A new window takes at most DEFAULT_SCREEN_SHARE of the screen's height.
local LAYOUT = {
    VIEW_AS_WIDTH = 190, VIEW_AS_NARROW = 150,
    WINDOW_WIDTH = 1180, WINDOW_HEIGHT = 830, MIN_WIDTH = 1060, MIN_HEIGHT = 560, BASE_SCALE = 0.8,
    DEFAULT_SCREEN_SHARE = 0.75, NAME_MIN_WIDTH = 220, NOTES_MIN_WIDTH = 120,
    -- Collections pages: Item fits the longest name on the page, and gear pages have a Source column too.
    COLLECTION_NAME_WIDTH = 260, COLLECTION_SOURCE_WIDTH = 140, COLLECTION_SOURCE_MAX_WIDTH = 210,
    COLLECTION_NOTES_WIDTH = 150, COLLECTION_NOTES_MAX_WIDTH = 480,
    BACK_WIDTH = 78, BACK_SHORT_WIDTH = 30,
    HEADER_HEIGHT = 60, NAV_HEIGHT = 40, FILTER_HEIGHT = 36, FOOTER_HEIGHT = 40,
    MARGIN = 12, ROW_HEIGHT = 44, SIDEBAR_ROW_HEIGHT = 24, SIDEBAR_HEADER_HEIGHT = 32,
    SIDEBAR_HEADER_GAP = 6, SOURCE_PANEL_WIDTH = 210, SOURCE_WIDTH = 150,
}
-- Background work: stat reads per slice, list redraws while data loads, and releasing indexes after closing.
local TIMING = {
    RESIZE_SECONDS = 0.1, STAT_SLICE_MS = 4, STAT_READS_PER_TICK = 16, REDRAW_SECONDS = 0.5, ROW_REDRAW_SECONDS = 0.15, ITEM_GIVE_UP_SECONDS = 15, RELEASE_AFTER_SECONDS = 300, SEARCH_DELAY = 0.25,
}
-- Boss headers in results, the Wish list header, and the By Class & Spec slot buttons.
local HEIGHTS = { groupHeader = 30, listHeader = 84, slotStrip = 36 }
local SIDEBAR_WIDTH = { gear = 168, browse = 210, list = 260 }
local RECOMMENDATION_SORT_KEY = "recommendation"
-- Slots where an armor type or a weapon type means something, for hiding filters that can't narrow a view.
local ARMOR_SLOTS = { head = true, shoulder = true, chest = true, wrist = true, hand = true, waist = true, legs = true,
    feet = true, offhand = true }
local WEAPON_SLOTS = { mainhand = true, offhand = true, ranged = true }
local PICK_OPTIONS = { 5, 8, 12, 20 }
local DEFAULT_PICKS = 8
local SEPARATOR = " \194\183 "
-- The crafting codex view (Codex.lua): Crafting pages of professions show recipes instead of items.
local codexView = {}
-- Window size and scale (see FitWindow). The scale in Settings is relative to LAYOUT.BASE_SCALE, from MIN_SCALE to
-- MAX_SCALE. The window still shrinks to fit a small screen.
local windowFit = { MIN_SCALE = 0.5, MAX_SCALE = 1.5, MIN_TEXT = 0.8, MAX_TEXT = 1.2 }

-- Column positions are set per view by LayoutColumns, measured from the left edge of a row.
local columns = {
    { key = "name", label = "Item" },
    { key = "level", label = "iLvl", align = "CENTER", width = 34 },
    { key = "source", label = "Source", width = LAYOUT.SOURCE_WIDTH },
    { key = "tags", label = "Tags", width = 120 },
    { key = "notes", label = "Notes", width = 152 },
}
local columnByKey = {}
for _, column in ipairs(columns) do columnByKey[column.key] = column end

local BIND_ON_EQUIP = Enum and Enum.ItemBind and Enum.ItemBind.OnEquip or 2

local function IsGlobalSearch()
    return not showingList and searchAll and window and window.search and window.search:GetText():find("%S") ~= nil
end

-- By Class & Spec, the one recommended gear view.
local function IsSpecView()
    return not showingList and not IsGlobalSearch() and browsingSpec
end

-- A Crafting page (Codex.lua), or nil for any other view.
function codexView.Page()
    return not showingList and not browsingSpec and not allInstances and activeCategory ~= nil
        and activeCategory.name == "Crafting" and activeCollection ~= nil and not IsGlobalSearch() and activeCollection.key
end

-- A gathering page (Mining, Herbalism, Skinning, Fishing) lists its finds with notes on where in the world they are.
-- Mining's smelting recipes (its Bars section) are a crafting page.
function codexView.Gathering()
    local key = codexView.Page()
    return key and addon.codex.IsGathering(key) and (activeSource == nil or addon.codex.IsGatherSection(activeSource))
        or false
end

-- A faction's page on the Reputation tab: a box on how to earn its reputation sits above the rewards.
function codexView.RepPage()
    return not showingList and not browsingSpec and not allInstances and activeCategory ~= nil
        and activeCategory.name == "Reputation" and activeCollection ~= nil and not IsGlobalSearch()
        and addon.reputation.IsFaction(activeCollection.key) and activeCollection.key or nil
end

-- A profession's page on the Professions tab (named "Crafting" inside) shows the crafting codex: recipes, what
-- they make, materials, notes and where to learn them.
function codexView.Active()
    local key = codexView.Page()
    return key and addon.codex.IsProfession(key) and not codexView.Gathering() or false
end

local function DefaultSortKey()
    return IsSpecView() and RECOMMENDATION_SORT_KEY or "level"
end

-- The logged-in character's own list is named after them, e.g. "Slashington's list".
local function CharacterListName(name)
    name = name or UnitName("player")
    return name and name ~= "" and (name .. "'s list") or "Character list"
end

-- The lowest and highest scale Settings allows (1 is 100%).
function addon.GetWindowScaleRange()
    return windowFit.MIN_SCALE, windowFit.MAX_SCALE
end

function addon.GetWindowScale()
    local scale = tonumber(addon.GetPreferences().windowScale)
    if not scale then return 1 end
    return math.max(windowFit.MIN_SCALE, math.min(windowFit.MAX_SCALE, scale))
end

-- The window's centre is saved in UIParent units, so it stays put when the scale changes.
local function PlaceWindow()
    local center = addon.GetPreferences().windowCenter
    local scale = window:GetScale()
    window:ClearAllPoints()
    if type(center) == "table" and tonumber(center[1]) and tonumber(center[2]) then
        window:SetPoint("CENTER", UIParent, "BOTTOMLEFT", center[1] / scale, center[2] / scale)
    else
        window:SetPoint("CENTER")
    end
end

local function SaveWindowPosition()
    local x, y = window:GetCenter()
    if x and y then
        local scale = window:GetScale()
        addon.GetPreferences().windowCenter = { x * scale, y * scale }
    end
end

-- The window's size is in its own units, so it stays the same when the scale changes. The room on screen, in
-- window units at this scale:
function windowFit.Room(scale)
    return (UIParent:GetWidth() - 24) / scale, (UIParent:GetHeight() - 24) / scale
end

function windowFit.Clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

-- The size the window should have: the size you dragged it to, else the default, which is at most three quarters
-- of the screen's height ("better slightly small than too big"). Never below the minimum or past the screen.
function windowFit.Size(scale, roomWidth, roomHeight)
    local saved = addon.GetPreferences().windowSize
    local width, height
    if type(saved) == "table" and tonumber(saved[1]) and tonumber(saved[2]) then
        width, height = tonumber(saved[1]), tonumber(saved[2])
    else
        width = LAYOUT.WINDOW_WIDTH
        height = math.min(LAYOUT.WINDOW_HEIGHT, UIParent:GetHeight() * LAYOUT.DEFAULT_SCREEN_SHARE / scale)
    end
    width = math.floor(width + 0.5)
    height = math.floor(height + 0.5)
    return windowFit.Clamp(width, LAYOUT.MIN_WIDTH, math.max(LAYOUT.MIN_WIDTH, math.floor(roomWidth))),
        windowFit.Clamp(height, LAYOUT.MIN_HEIGHT, math.max(LAYOUT.MIN_HEIGHT, math.floor(roomHeight)))
end

-- How far the corner grip may drag. SetResizeBounds is the current API; older clients had SetMinResize and
-- SetMaxResize instead.
function windowFit.SetBounds(roomWidth, roomHeight)
    local maxWidth = math.max(LAYOUT.MIN_WIDTH, math.floor(roomWidth))
    local maxHeight = math.max(LAYOUT.MIN_HEIGHT, math.floor(roomHeight))
    if window.SetResizeBounds then
        window:SetResizeBounds(LAYOUT.MIN_WIDTH, LAYOUT.MIN_HEIGHT, maxWidth, maxHeight)
    elseif window.SetMinResize then
        window:SetMinResize(LAYOUT.MIN_WIDTH, LAYOUT.MIN_HEIGHT)
        if window.SetMaxResize then window:SetMaxResize(maxWidth, maxHeight) end
    end
end

-- The scale the window gets and the room it has. A screen too small for even the smallest window at the chosen
-- scale shrinks the scale.
function windowFit.Target()
    local scale = addon.GetWindowScale() * LAYOUT.BASE_SCALE
    local roomWidth, roomHeight = windowFit.Room(scale)
    local fit = math.min(roomWidth / LAYOUT.MIN_WIDTH, roomHeight / LAYOUT.MIN_HEIGHT)
    if fit < 1 then
        scale = math.max(0.35, scale * fit)
        roomWidth, roomHeight = windowFit.Room(scale)
    end
    return scale, roomWidth, roomHeight
end

-- Settings shows the size as numbers; it hears about every change, the corner grip's included.
function windowFit.Changed()
    if addon.OnWindowResized then addon.OnWindowResized() end
end

-- The chosen scale and size. A screen too small for the window shrinks its height first (down to the minimum),
-- and only then the scale. While the grip is being dragged, the size is left alone.
local function FitWindow(force)
    local scale, roomWidth, roomHeight = windowFit.Target()
    windowFit.SetBounds(roomWidth, roomHeight)
    if window.sizing then return end
    local width, height = windowFit.Size(scale, roomWidth, roomHeight)
    local resized = math.abs(window:GetWidth() - width) > 0.5 or math.abs(window:GetHeight() - height) > 0.5
    if resized then window:SetSize(width, height) end
    if force or resized or math.abs(window:GetScale() - scale) > 0.001 then
        window:SetScale(scale)
        PlaceWindow()
    end
    return resized
end

-- The window's width and height, in its own units (they don't change with the scale), and the smallest and
-- largest it can be on this screen. Works before the window is first opened, for Settings.
function addon.GetWindowSize()
    local scale, roomWidth, roomHeight = windowFit.Target()
    local width, height = windowFit.Size(scale, roomWidth, roomHeight)
    return width, height, LAYOUT.MIN_WIDTH, LAYOUT.MIN_HEIGHT, math.max(LAYOUT.MIN_WIDTH, math.floor(roomWidth)),
        math.max(LAYOUT.MIN_HEIGHT, math.floor(roomHeight))
end

function windowFit.Apply()
    if window then
        FitWindow(true)
        if window:IsShown() then UpdateView() end
    end
    windowFit.Changed()
end

-- Settings: a scale from 0.5 to 1.5 (50% to 150%), kept to whole percents.
function addon.SetWindowScale(scale)
    scale = tonumber(scale) or 1
    scale = math.floor(math.max(windowFit.MIN_SCALE, math.min(windowFit.MAX_SCALE, scale)) * 100 + 0.5) / 100
    addon.GetPreferences().windowScale = scale ~= 1 and scale or nil
    windowFit.Apply()
end

-- Settings: a width and height typed in (nil keeps that side as it is). Kept between the minimum and the screen;
-- returns the size the window got.
function addon.SetWindowSize(width, height)
    local currentWidth, currentHeight, minWidth, minHeight, maxWidth, maxHeight = addon.GetWindowSize()
    width = math.floor(math.max(minWidth, math.min(maxWidth, tonumber(width) or currentWidth)) + 0.5)
    height = math.floor(math.max(minHeight, math.min(maxHeight, tonumber(height) or currentHeight)) + 0.5)
    addon.GetPreferences().windowSize = { width, height }
    windowFit.Apply()
    return width, height
end

-- Settings "Text size": the window's text from 80% to 120%, on top of the window scale.
function addon.GetTextSizeRange()
    return windowFit.MIN_TEXT, windowFit.MAX_TEXT
end

function addon.GetTextSize()
    local size = tonumber(addon.GetPreferences().textSize)
    if not size then return 1 end
    return math.max(windowFit.MIN_TEXT, math.min(windowFit.MAX_TEXT, size))
end

-- Applies the saved Text size: at login (before the window exists) and whenever Settings changes it.
function addon.ApplyTextSize()
    local size = addon.GetTextSize()
    if math.abs(size - theme.textScale) < 0.001 then return end
    theme.SetTextScale(size)
    addon.RefitWindowText()
end

-- After the text size or font changes: everything sized to its text is measured again.
function addon.RefitWindowText()
    theme.RefitText()
    if not window then return end
    if window.tagWidths then window.tagWidths = {} end
    -- Fitted again on the next frame too, in case the client applies the new font size only when it draws.
    C_Timer.After(0, function()
        theme.RefitText()
        if window.tagWidths then window.tagWidths = {} end
        -- The Settings page's spacing follows its text, so it is laid out again.
        if window.settingsPage then window.settingsPage:Rebuild() end
        if window:IsShown() then UpdateView() end
    end)
end

-- Settings "Theme": the saved theme is applied once at login, before the window is built. Picking another one
-- saves it, and it takes effect when the interface reloads (frames keep the colours they were made with).
function addon.GetTheme()
    local key = addon.GetPreferences().theme
    for _, option in ipairs(theme.themes) do
        if option.key == key then return key end
    end
    return theme.DEFAULT
end

function addon.ApplyTheme()
    theme.SetPalette(addon.GetTheme())
end

-- Saves a theme, the default one too, so a pick stays put if the default ever changes. Returns true when it differs from the one on screen, so a reload is needed to see it.
function addon.SetTheme(key)
    addon.GetPreferences().theme = key
    return addon.GetTheme() ~= theme.key
end

-- Settings "Font": applied at once. Fonts the client's language can't show fall back to the game font.
function addon.GetFont()
    local key = addon.GetPreferences().font
    if key and theme.FontAvailable(key) then return key end
    return "game"
end

function addon.ApplyFont()
    local key = addon.GetFont()
    if key == theme.fontFace then return end
    theme.SetFontFace(key)
    addon.RefitWindowText()
end

function addon.SetFont(key)
    addon.GetPreferences().font = key ~= "game" and key or nil
    addon.ApplyFont()
end

function addon.SetTextSize(size)
    size = tonumber(size) or 1
    size = math.floor(math.max(windowFit.MIN_TEXT, math.min(windowFit.MAX_TEXT, size)) * 100 + 0.5) / 100
    addon.GetPreferences().textSize = size ~= 1 and size or nil
    addon.ApplyTextSize()
end

-- Settings: puts the window back in the middle of the screen at its default size.
function addon.ResetWindowPosition()
    local preferences = addon.GetPreferences()
    preferences.windowCenter, preferences.windowSize = nil, nil
    windowFit.Apply()
end

local function CurrentSort()
    local view
    if showingList then
        view = "list"
    elseif IsGlobalSearch() then
        view = "search"
    elseif IsSpecView() then
        view = "spec"
    else
        view = activeCategory and ("catalog:" .. activeCategory.name) or "catalog"
    end
    -- Each view keeps its own sort, saved per character.
    local preferences = addon.GetPreferences()
    if type(preferences.sorts) ~= "table" then preferences.sorts = {} end
    local sort = preferences.sorts[view]
    if type(sort) ~= "table" or not (columnByKey[sort.key] or sort.key == RECOMMENDATION_SORT_KEY) then
        sort = { key = DefaultSortKey(), ascending = false }
        preferences.sorts[view] = sort
    end
    sort.ascending = sort.ascending == true
    return sort
end

local GetCharacterData, GetRoster = addon.GetCharacterData, addon.GetRoster

local function IsSavedItem(itemID, entry)
    return type(itemID) == "number" and itemID > 0
        and type(entry) == "table" and entry.id == itemID and type(entry.source) == "string"
end

local function ViewedProfile()
    local profile = viewedCharacter and GetRoster()[viewedCharacter]
    return type(profile) == "table" and type(profile.items) == "table" and profile or nil
end

local function ActiveCustomList()
    return customListID and addon.GetCustomList(customListID) or nil
end

local function DestinationItems()
    local custom = ActiveCustomList()
    return custom and custom.items or wishList
end

local function CanSaveItem(item)
    if ActiveCustomList() or item.isTrash or item.hasTrashSource or item.isBoE then return true end
    if addon.IsSetVisible(item) and addon.GetInventoryInfo(item.id).usable then return true end
    local details = ReadItemDetails(item.id)
    return details and details.bindType == BIND_ON_EQUIP
end

local classTokensByName = {}
for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
    for token, name in pairs(names) do classTokensByName[name] = token end
end

local function SavedClassToken(profile)
    if profile.classToken then return profile.classToken end
    if type(profile.class) == "string" then return classTokensByName[profile.class] or profile.class:upper() end
end

function addon.GetPreferences()
    local data = GetCharacterData()
    if type(data.settings) ~= "table" then data.settings = {} end
    return data.settings
end

-- Your own spec for BiS notes: the one picked in By Class & Spec for your class, else your saved role.
local function OwnSpec(classToken, preferences)
    local spec = preferences.slotSpecKey and addon.GetSpecByKey(preferences.slotSpecKey)
    if spec and spec.classToken == classToken then return spec end
    if not preferences.pveRole then return end
    local class = addon.GetSpecClass(classToken)
    for _, tree in ipairs(class and class.specs or {}) do
        if tree.bisRole == preferences.pveRole then return tree end
    end
end

-- Browse "View as": the class and spec whose rules the Browse tabs and search follow, which is which gear counts as
-- equippable, and the stamps, notes and tags. Nothing saved means your own character. Saved per character, apart
-- from the class picked in By Class & Spec, which keeps its own.
local viewAs = {}
function viewAs.Spec()
    local key = addon.GetPreferences().browseViewSpec
    if type(key) ~= "string" then return nil end
    return addon.GetSpecByKey(addon.renamedSpecs and addon.renamedSpecs[key] or key)
end

-- True when Browse follows another class, so your own character's rules don't apply.
function viewAs.OtherClass()
    local spec = viewAs.Spec()
    return spec ~= nil and spec.classToken ~= select(2, UnitClass("player"))
end

-- The class, guide and spec for Browse notes and stamps.
function viewAs.Context()
    local spec = viewAs.Spec()
    if spec then return spec.classToken, spec.bisRole, spec end
    local settings = addon.GetPreferences()
    local _, classToken = UnitClass("player")
    return classToken, settings.pveRole, OwnSpec(classToken, settings)
end

-- "Fury Warrior (you)" or another class's spec, in its class colour.
function viewAs.Text()
    local classToken, _, spec = viewAs.Context()
    local own = viewAs.Spec() == nil
    local name = spec and spec.title
    if not name then
        local class = addon.GetSpecClass(classToken)
        name = class and class.name or "Your class"
    end
    -- drawn on the game's dark dropdown field, so the game's class colours in every theme
    local r, g, b = theme.ClassColor(classToken, true)
    local text = ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), name)
    return own and (text .. " (you)") or text
end

-- Footer tickbox: catalogs and search show only gear the browsed class can use. On unless unticked.
local function ClassGearOnly()
    return addon.GetPreferences().classGearOnly ~= false
end

-- How many recommendations By Class & Spec shows per slot.
local function PicksPerSlot()
    local picks = tonumber(addon.GetPreferences().picksPerSlot)
    for _, option in ipairs(PICK_OPTIONS) do
        if option == picks then return picks end
    end
    return DEFAULT_PICKS
end

local function GetListFilters()
    local preferences = addon.GetPreferences()
    if type(preferences.listFilters) ~= "table" then preferences.listFilters = {} end
    local filters = preferences.listFilters
    if type(filters.rarity) == "table" and next(filters.rarity) then
        -- 1.4 and earlier had a Rarity picker on the Wish list. The filter row's Quality filter replaces it.
        local quality = addon.GetBrowserFilters("list").quality
        if not next(quality) then
            for rarity in pairs(filters.rarity) do quality[rarity] = true end
        end
    end
    filters.rarity = nil
    -- 0.10.27 and earlier also had a Hide acquired tickbox, which did what Needed does.
    if filters.hideAcquired == true and not filters.progress then filters.progress = "needed" end
    filters.hideAcquired = nil
    if filters.progress ~= "needed" and filters.progress ~= "acquired" then filters.progress = nil end
    return filters
end

local function MatchesProgress(item, listFilters)
    if not listFilters or not listFilters.progress then return true end
    local acquired = item.acquired == true
    return acquired == (listFilters.progress == "acquired")
end

local function LoadCollectionItems()
    if allInstances and collections then
        local items, message = addon.GetAllInstanceItems(activeCategory, collections)
        browseItems, browseSources = items, {}
        window.lootError = message
        return
    end
    if not activeCollection then
        browseItems, browseSources = {}, {}
        return
    end
    local items, sources, message = addon.GetCollectionItems(activeCollection)
    -- Reputation pages list standings from lowest to highest.
    browseItems, browseSources = items or {}, addon.reputation.SortSources(activeCollection.key, sources or {})
    window.lootError = message
end

local function ClearFocusedItem()
    focusedItem, crossClassFocus = nil, nil
    tokenView.focusOpened = {}
end

local function LoadCollections()
    local key = activeCollection and activeCollection.key or activeCategory.default
    collections, window.lootError = addon.GetCollections(activeCategory)
    if allInstances then
        LoadCollectionItems()
        return
    end
    activeCollection = nil
    for _, collection in ipairs(collections or {}) do
        if collection.key == key then
            activeCollection = collection
            break
        end
    end
    if not activeCollection then activeSource = nil end
    -- Dungeons and quests open on the first one that suits the player's level.
    if not activeCollection and (activeCategory.kind == "dungeons" or activeCategory.byLevel) then
        local level = UnitLevel("player") or 1
        for _, collection in ipairs(collections or {}) do
            local low = collection.startLevel or collection.minLevel
            if low and collection.maxLevel and level >= low and level <= collection.maxLevel then
                activeCollection = collection
                break
            end
        end
    end
    activeCollection = activeCollection or (collections and collections[1])
    LoadCollectionItems()
end

-- An item the server never answers for is given up on after a while, so its row stops saying "Loading...".
-- One shared timer checks every waiting item, rather than a timer per item.
local requestedAt, giveUpPending = {}, false
local function GiveUpOnSlowItems()
    giveUpPending = false
    local now, waiting, gaveUp = GetTime(), false, false
    for itemID, at in pairs(requestedAt) do
        if requested[itemID] ~= "pending" then
            requestedAt[itemID] = nil
        elseif now - at >= TIMING.ITEM_GIVE_UP_SECONDS then
            requested[itemID], requestedAt[itemID], gaveUp = "failed", nil, true
        else
            waiting = true
        end
    end
    if gaveUp and window and window:IsShown() and window.refresh then window.refresh(true) end
    if waiting then
        giveUpPending = true
        C_Timer.After(TIMING.ITEM_GIVE_UP_SECONDS / 2, GiveUpOnSlowItems)
    end
end

local function RequestItem(itemID)
    if requested[itemID] == nil and not api.IsItemDataCachedByID(itemID) then
        requested[itemID] = "pending"
        requestedAt[itemID] = GetTime()
        api.RequestLoadItemDataByID(itemID)
        if not giveUpPending then
            giveUpPending = true
            C_Timer.After(TIMING.ITEM_GIVE_UP_SECONDS, GiveUpOnSlowItems)
        end
    end
end

ReadItemDetails = function(itemID)
    if itemDetails[itemID] == nil and api.IsItemDataCachedByID(itemID) then
        local name, _, quality, level, minLevel, itemType, subType, _, _, icon, _, _, _, bindType = api.GetItemInfo(itemID)
        if name then
            itemDetails[itemID] = {
                name = name, sortName = name:lower(), quality = quality, level = level, icon = icon, bindType = bindType,
                itemType = itemType, subType = subType, minLevel = tonumber(minLevel),
            }
        end
    end
    return itemDetails[itemID]
end

local function SearchText()
    return window.search:GetText():match("^%s*(.-)%s*$"):lower()
end

local function CollectionName(entry)
    if type(entry.collection) == "string" then return entry.collection end
    return type(entry.raid) == "string" and entry.raid or ""
end

local function CurrentItems()
    if showingList then
        local items = {}
        local profile = ViewedProfile() or ActiveCustomList()
        for id, entry in pairs(profile and profile.items or wishList) do
            if IsSavedItem(id, entry) and (profile or entry.isTrash or entry.isBoE
                or (addon.IsSetVisible(entry) and addon.GetInventoryInfo(id).usable)) then
                items[#items + 1] = entry
            end
        end
        return items
    end
    if IsGlobalSearch() then return addon.GetGlobalSearchItems() end
    if IsSpecView() then return addon.GetIndexedSpecGear() end
    return browseItems
end

-- Filters a view shows. A filter is hidden where the view already decides it: Location on catalog tabs (the
-- sidebar picks the instance), Item type in By Class & Spec (always gear), Armor and Weapon when the picked
-- slots have no armor or weapon types, and every gear filter once Item type excludes gear.
local function VisibleFilters()
    local visible = { locations = true, types = true, slots = true, armor = true, weapon = true, quality = true,
        binding = true, stats = true }
    local specView = IsSpecView()
    if not showingList and not IsGlobalSearch() and not specView then visible.locations = false end
    -- By Class & Spec is always gear, and picks slots with the buttons under the filter row instead of the Slot dropdown.
    if specView then visible.types, visible.slots = false, "buttons" end
    local selected = addon.GetBrowserFilters()
    -- Quests lists gear only.
    if not showingList and not IsGlobalSearch() and activeCategory and activeCategory.name == "Quests" then
        visible.types = false
    end
    if visible.types and next(selected.types) and not selected.types.gear and not selected.types.tokens then
        visible.slots, visible.armor, visible.weapon, visible.stats = false, false, false, false
    end
    if visible.slots and next(selected.slots) then
        local armor, weapon = false, false
        for key in pairs(selected.slots) do
            armor = armor or ARMOR_SLOTS[key] == true
            weapon = weapon or WEAPON_SLOTS[key] == true
        end
        visible.armor, visible.weapon = visible.armor and armor, visible.weapon and weapon
    end
    return visible
end

-- The filter selections that apply to the current view.
local function SharedFilters()
    return addon.EffectiveBrowserFilters(addon.GetBrowserFilters(), VisibleFilters())
end

local function ViewFilters()
    local profile = showingList and (ViewedProfile() or ActiveCustomList())
    local gearView = IsSpecView()
    local _, classToken = UnitClass("player")
    -- By Class & Spec uses the class and spec picked in its sidebar. The Browse tabs and search use View as (your
    -- own class unless you picked another); the class tickbox decides what they list.
    local spec = gearView and activeSpec or nil
    local browseSpec = not gearView and not showingList and viewAs.OtherClass() and viewAs.Spec() or nil
    local viewClass = spec and spec.classToken or browseSpec and browseSpec.classToken or classToken
    local dualWield = browseSpec and addon.CanDualWield(browseSpec.classToken) or nil
    local shared = SharedFilters()
    if spec then
        -- The spec's own weapon setup: a one-hander counts for the off hand only for specs that dual wield, and a
        -- slot the spec doesn't use (Off Hand for two-handers, Ammo for all but Hunters) is ignored if picked.
        dualWield = addon.SpecDualWields(spec)
        local unused
        for key in pairs(shared.slots) do
            if not addon.SpecUsesSlot(spec, key) then unused = true end
        end
        if unused then
            local slots = {}
            for key, value in pairs(shared.slots) do
                if addon.SpecUsesSlot(spec, key) then slots[key] = value end
            end
            local copy = {}
            for field, value in pairs(shared) do copy[field] = value end
            copy.slots = slots
            shared = copy
        end
    elseif profile then
        dualWield = addon.CanDualWield(SavedClassToken(profile))
    end
    return {
        shared = shared,
        list = showingList and GetListFilters(),
        gearView = gearView,
        global = IsGlobalSearch(),
        spec = spec,
        classToken = viewClass,
        -- Browse tabs and search: the class tickbox alone decides whether other classes' gear is listed.
        anyClass = not ClassGearOnly(),
        otherClass = browseSpec ~= nil,
        dualWield = dualWield,
        -- Hunters hold a two-hander or two one-handers: each kind gets its own picks and its own section.
        splitWeapons = spec ~= nil and addon.SpecSplitsWeapons(spec),
        -- Fury Warriors and Rogues rank each hand apart: main hand and off hand picks in their own sections.
        handSections = spec ~= nil and addon.RanksWeaponHands(spec.bisRole),
        destination = DestinationItems(),
    }
end

-- Whether the Browse class (yours, or the one picked in View as) can use an item, for the Browse tabs and search.
local function UsableInView(item, inventory, filters)
    if filters.anyClass then return true end
    if not inventory.slots then
        -- Tier tokens and other class-marked items: show only the ones the class can turn in or use.
        local classToken = filters.classToken
        local restriction = addon.GetClassRestriction(item.id)
        if restriction and addon.classBits[classToken] and bit.band(restriction, addon.classBits[classToken]) == 0 then
            return false
        end
        return addon.IsSetVisible(item, classToken)
    end
    if filters.otherClass then return addon.CanClassUseGear(item, inventory, filters.classToken) end
    return inventory.usable and addon.IsSetVisible(item)
end

local function FilterCandidate(item, filters, forDisplay)
    local inventory = addon.GetInventoryInfo(item.id)
    if filters.list then
        -- The Wish list's own filter row, plus All / Needed / Acquired.
        if not MatchesProgress(item, filters.list) then return nil end
        return addon.FilterBrowserItem(item, inventory, filters.shared, forDisplay, filters.dualWield)
    end
    -- Items this client doesn't have, or that the server never sends, would sit on "Loading..." forever:
    -- the Browser leaves them out. (A wish list keeps them, named by number, so they can be removed.)
    if inventory.exists == false or requested[item.id] == "failed" then return nil end
    -- The item a wish list row jumped to always shows, and so does the token it comes from.
    local focused = focusedItem ~= nil and (focusedItem == item.id or tokenView.HasReward(item.id, focusedItem))
    if (not filters.global and activeSource and activeSource ~= item.sourceIndex)
        or (hideSaved and filters.destination[item.id] and not focused)
        or (windowFit.hideAcquired and not focused and addon.HasItem(item.id)) then return nil end

    if filters.gearView then
        if not inventory.slot or not addon.IsRecommendationSlot(inventory.slot.key)
            or not addon.IsPermanentGear(item.id)
            or not addon.CanClassUseGear(item, inventory, filters.classToken) then return nil end
    elseif not (crossClassFocus and focused) and not UsableInView(item, inventory, filters) then
        -- "Class equippable only" means exactly that: trash drops and Bind on Equip items the class can't wear
        -- are hidden too. Untick it to see them.
        return nil
    end
    if focused then return item end
    return addon.FilterBrowserItem(item, inventory, filters.shared, forDisplay, filters.dualWield)
end

local function Includes(text, search)
    return text and text:lower():find(search, 1, true)
end

local function NoteContext()
    local profile = showingList and (ViewedProfile() or ActiveCustomList())
    if profile then
        local spec = profile.specKey and addon.GetSpecByKey(profile.specKey)
        return SavedClassToken(profile), profile.pveRole, spec
    end
    if IsSpecView() and activeSpec then
        return activeSpec.classToken, activeSpec.bisRole, activeSpec
    end
    -- The Browse tabs and search: badges follow View as, which is your own spec unless you picked another.
    return viewAs.Context()
end

local function GearRankTag(item, classToken, role)
    if not classToken or not addon.GetInventoryInfo(item.id).slots then return end
    -- Settings can hide stamps everywhere but By Class & Spec, where the stamps are the point of the page.
    if addon.GetPreferences().guideStamps == false and not IsSpecView() then return end
    -- The third value: the guide ranks it below BiS but it is one of the spec's best for PvP. The fourth: the hand
    -- a one-hander is ranked for (a weapon listed under both hands says which one this row is).
    return addon.GetGearStamp(item.id, classToken, role, item.handView)
end

-- "BiS for PvP", the note for a PvP pick the guide ranks below BiS. Gear that is one of the spec's best for PvP
-- needs no "Good for PvP" note as well.
local PVP_PICK_NOTE = "BiS for PvP"

local function ItemTags(item)
    local classToken, role, spec = NoteContext()
    return addon.GetStatTags(item.id, classToken, role, spec and spec.role)
end

local function MatchesTags(item, search, exactTag)
    for _, tag in ipairs(ItemTags(item)) do
        if exactTag then
            if addon.TagMatchesCode(tag, exactTag) then return true end
        else
            local short, full = addon.GetTagName(tag)
            if Includes(tag, search) or Includes(short, search) or Includes(full, search) then return true end
        end
    end
    return false
end

-- Mage and Warlock gear for one school of spells: "for Fire" after the guide's stamp ("BiS for Fire"), or
-- "Fire spells only" for gear the guide doesn't rank. A guide note that only names the school ("Frost",
-- "Fire build") gives way to it.
local noteCell = {}
function noteCell.SchoolNote(item, classToken, tag, detail)
    local school = addon.GetPreferences().schoolNotes ~= false and addon.GetInventoryInfo(item.id).slots
        and addon.GetSpellSchool(item.id, classToken)
    if not school then return nil, detail end
    if detail == school or detail == school .. " build" then detail = nil end
    return tag and ("for " .. school) or (school .. " spells only"), detail
end

-- Who a stamp is for, as "for DPS" or "for Fury Warrior": the note a stamp gets when it has none of its own.
function noteCell.StampOwner(classToken, role, spec, item, tag)
    if not (spec and spec.classToken == classToken) then spec = addon.GetGuideSpecFor(classToken, role) end
    local audience = addon.GetStampAudience(item, spec, tag)
    return audience and ("for " .. audience)
end

-- Stamps show in By Class & Spec, and elsewhere unless Settings hides them; the Notes column keeps a lane for them.
function noteCell.StampsShown()
    return IsSpecView() or addon.GetPreferences().guideStamps ~= false
end

-- Where a Collections item comes from: its note where the Source column is showing, all of it where it isn't. A plain
-- "For Thunderfury" is left out when the detail beside it already names the item. Rows (short) say just the standing a
-- set piece needs, as "Revered"; hovering the note names the faction too.
function noteCell.OriginNote(item, detail, short)
    local note = addon.collections.NoteText(item, columnByKey.source.shown)
    if short and note and columnByKey.source.shown then note = note:gsub("Needs (%a+) %([^)]+%)$", "%1") end
    local use = note and detail and note:match("^For (.+)$")
    if use and detail:find(use, 1, true) then return nil end
    return note
end

-- The hand a one-hander's stamp is for, as "off hand", outside By Class & Spec (its Main hand and Off hand headings
-- already say it there).
function noteCell.HandWords(hand)
    return hand and not IsSpecView() and addon.handWords[hand] or nil
end

local function NoteText(item)
    local classToken, role, spec = NoteContext()
    local tag, detail, pvpPick, hand = GearRankTag(item, classToken, role)
    local school
    school, detail = noteCell.SchoolNote(item, classToken, tag, detail)
    local text = tag or ""
    local handWords = tag and noteCell.HandWords(hand)
    if handWords then text = text .. " " .. handWords end
    if school then text = text == "" and school or (text .. " " .. school) end
    if detail and detail ~= "" and detail ~= tag then text = text == "" and detail or (text .. " · " .. detail) end
    if pvpPick then text = text .. " · " .. PVP_PICK_NOTE end
    if type(item.note) == "string" and item.note ~= "" and item.note ~= text then
        text = text == "" and item.note or (text .. " · " .. item.note)
    elseif text == "" and item.questReward then
        text = item.questReward.quest
    end
    local pvp = not pvpPick and tag ~= addon.pvpStampTag and addon.GetPreferences().pvpNotes ~= false
        and addon.GetPvpNote(item, classToken, spec)
    if pvp then text = text == "" and pvp or (text .. " · " .. pvp) end
    for _, extra in ipairs({ addon.reputation.ItemNote(item) or false, noteCell.OriginNote(item, detail) or false }) do
        if extra then text = text == "" and extra or (text .. " · " .. extra) end
    end
    return text
end

local function MatchesReward(item, search)
    local reward = item.questReward
    return reward and (Includes(reward.quest, search) or Includes(reward.token, search))
end

local function MatchesDropGroup(item, search)
    local group = addon.GetDropGroup(item)
    return group and (Includes(group.heading, search) or Includes(group.sourceText, search))
end

local function MatchesQuery(item, details, search, searchID)
    if search == "" then return true end
    if searchID then return item.id == searchID end
    local inventory = addon.GetInventoryInfo(item.id)
    if (details and details.sortName:find(search, 1, true))
        or Includes(item.source, search) or Includes(item.legacyName, search) or Includes(CollectionName(item), search)
        or Includes(item.category and addon.CategoryLabel(item.category), search) or MatchesReward(item, search) or (type(item.note) == "string" and Includes(item.note, search))
        or MatchesDropGroup(item, search) or addon.collections.Matches(item, search)
        or Includes(inventory.label, search) then return true end
    for _, source in ipairs(item.sources or {}) do
        if Includes(source.source, search) or Includes(source.legacyName, search)
            or Includes(source.category and addon.CategoryLabel(source.category), search) or Includes(CollectionName(source), search)
            or MatchesReward(source, search) then return true end
    end
    return false
end

local function SortValue(item, field)
    if field == RECOMMENDATION_SORT_KEY then
        local recommendation = recommendations[item]
        return recommendation and recommendation.score
    elseif field == "source" then
        local origin = addon.collections.Origin(item)
        if origin then return (origin.place .. "\n" .. origin.source):lower() end
        return (CollectionName(item) .. "\n" .. item.source):lower()
    elseif field == "slot" then
        local slot = addon.GetInventoryInfo(item.id).slot
        return slot and slot.order
    elseif field == "notes" then
        return NoteText(item):lower()
    elseif field == "tags" then
        return table.concat(ItemTags(item), " ")
    end
    local details = ReadItemDetails(item.id)
    if details then return field == "name" and details.sortName or details.level end
end

local function StopSearchLoading()
    if searchTicker then
        searchTicker:Cancel()
        searchTicker = nil
    end
    requestQueue, queuedItems, requestPosition = {}, {}, 1
end

local function NeedsItemMetadata(sort, search, searchID, statFilter, detailFilter)
    return IsGlobalSearch() or statFilter or detailFilter or sort == "name" or sort == "level" or sort == "notes"
        or sort == "tags"
        or (not showingList and activeCategory ~= nil) or (search ~= "" and not searchID)
end

local function QueueItemLoading()
    local search = SearchText()
    local searchID = search:match("^%d+$") and tonumber(search)
    local sort = CurrentSort().key
    local filters = ViewFilters()
    local needsStats = filters.gearView or addon.HasStatFilters(filters.shared)
    local detailFilter = addon.HasDetailFilters(filters.shared)
    if not NeedsItemMetadata(sort, search, searchID, needsStats, detailFilter) then return end

    -- The codex lists every crafted item and recipe of a profession, whoever can use them; so do gathering pages.
    local everything = codexView.Active() or codexView.Gathering()
    -- Stats judge a tier token by the gear it turns into, and its rows open on that gear: load it too.
    local tokenGear = not everything and not filters.gearView and (detailFilter or addon.HasStatFilters(filters.shared))
    local function Queue(itemID)
        if queuedItems[itemID] or requested[itemID] or ReadItemDetails(itemID) then return end
        queuedItems[itemID] = true
        requestQueue[#requestQueue + 1] = itemID
    end
    for _, item in ipairs(CurrentItems()) do
        if not searchID or item.id == searchID then
            local token = tokenGear and addon.IsGearToken(item.id)
            if (token or not queuedItems[item.id] and not requested[item.id])
                and (everything or FilterCandidate(item, filters, false)) then
                Queue(item.id)
                for _, rewardID in ipairs(token and addon.GetTokenRewards(item.id) or {}) do Queue(rewardID) end
            end
        end
    end
    if searchTicker or requestPosition > #requestQueue then return end

    searchTicker = C_Timer.NewTicker(0.15, function(ticker)
        for index = requestPosition, math.min(requestPosition + 7, #requestQueue) do
            RequestItem(requestQueue[index])
        end
        requestPosition = requestPosition + 8
        if requestPosition > #requestQueue then
            ticker:Cancel()
            searchTicker = nil
        end
    end)
end

local function StopGearScan()
    if indexTicker then
        indexTicker:Cancel()
        indexTicker = nil
    end
end

-- Stats are read a few milliseconds at a time between frames (STAT_SLICE_MS), and the list redraws at
-- most twice a second while they load, instead of rebuilding after every small batch.

local function StopStatWarmup()
    if statTicker then
        statTicker:Cancel()
        statTicker = nil
    end
    statQueue, statQueued = {}, {}
end

local function QueueStatRead(itemID)
    if not statQueued[itemID] then
        statQueued[itemID] = true
        statQueue[#statQueue + 1] = itemID
    end
end

local function StartStatWarmup()
    if statTicker or #statQueue == 0 then return end
    local position, lastRedraw = 1, GetTime()
    statTicker = C_Timer.NewTicker(0.05, function(ticker)
        local started = debugprofilestop and debugprofilestop()
        local reads = 0
        while position <= #statQueue do
            addon.GetItemStatFlags(statQueue[position], true)
            position = position + 1
            reads = reads + 1
            if started and debugprofilestop() - started >= TIMING.STAT_SLICE_MS then break end
            if not started and reads >= TIMING.STAT_READS_PER_TICK then break end
        end
        local done = position > #statQueue
        if done then
            ticker:Cancel()
            statTicker = nil
            statQueue, statQueued = {}, {}
        end
        local now = GetTime()
        if done or now - lastRedraw >= TIMING.REDRAW_SECONDS then
            lastRedraw = now
            if window:IsShown() then Refresh(true) end
        end
    end)
end

local function ActiveIndex()
    if IsGlobalSearch() then return addon.GetGlobalSearchItems, addon.IndexGlobalSearchStep end
    if IsSpecView() then return addon.GetIndexedSpecGear, addon.IndexGearStep end
end

local function StartGearScan()
    local readIndex = ActiveIndex()
    if not readIndex then
        StopGearScan()
        return
    end
    local _, state = readIndex()
    if indexTicker or (state and state.done) then return end
    -- Index a few catalogs every 0.1 seconds, but rebuild the visible list at most twice a second.
    local lastRefresh = 0
    indexTicker = C_Timer.NewTicker(0.1, function()
        local read, step = ActiveIndex()
        if not read then StopGearScan(); return end
        step()
        local _, progress = read()
        local done = progress and progress.done
        if done then StopGearScan() end
        local now = GetTime()
        if done or now - lastRefresh >= TIMING.REDRAW_SECONDS then
            lastRefresh = now
            Refresh(true)
            QueueItemLoading()
        end
    end)
end

-- A search waits for a short pause in typing. Anything that changes the view itself cancels a pending one.
local function CancelPendingSearch()
    searchGeneration = searchGeneration + 1
end

-- Drops the search and gear indexes and the parsed catalogs. They are rebuilt the next time they're needed.
local function ReleaseIndexes()
    StopSearchLoading()
    StopGearScan()
    StopStatWarmup()
    browseItems, browseSources = {}, {}
    collections = nil
    recommendations = {}
    addon.ClearCatalogCache()
    addon.ClearGearIndex()
    addon.ClearBrowserFilterCache()
    -- Rows keep what they last showed (a profession's parsed crafts) until they're used again: let that go too.
    if window then
        window.scroll:ForEachFrame(addon.codex.HideRow)
        window.scroll:SetDataProvider(CreateDataProvider({}))
    end
    addon.codex.Release()
end

-- A closed window gives its indexes back after a few minutes. Opening it again cancels this.
local function ScheduleRelease()
    releaseGeneration = releaseGeneration + 1
    local generation = releaseGeneration
    C_Timer.After(TIMING.RELEASE_AFTER_SECONDS, function()
        if generation == releaseGeneration and window and not window:IsShown() then ReleaseIndexes() end
    end)
end

-- The filter row sits under the navigation bar in the Browser and under the header on the Wish list.
local function FilterRowTop()
    return showingList and LAYOUT.HEADER_HEIGHT or (LAYOUT.HEADER_HEIGHT + LAYOUT.NAV_HEIGHT)
end

-- Filter row, left to right: the guide stage (By Class & Spec), then the filters this view uses, broadest first.
local function LayoutFilterRow()
    local rowTop = FilterRowTop()
    window.filterRow:ClearAllPoints()
    window.filterRow:SetPoint("TOPLEFT", 2, -rowTop)
    window.filterRow:SetPoint("TOPRIGHT", -2, -rowTop)
    local filterY = -(rowTop + 6)
    local x = LAYOUT.MARGIN
    -- The guide stage (pre-raid to Naxxramas). By Class & Spec is PvE only; PvP shows up as item notes.
    local showStage = IsSpecView()
    window.stageToggle:SetShown(showStage)
    window.stageToggle:SetSelected(addon.GetBisStage())
    if showStage then
        window.stageToggle:ClearAllPoints()
        window.stageToggle:SetPoint("TOPLEFT", x, filterY)
        x = x + window.stageToggle:GetWidth() + 10
    end
    -- Crafting and gathering pages have filters of their own; recipes are for whoever you craft for, so no View as.
    local codexMode = codexView.Active() and "codex" or codexView.Gathering() and "gather" or nil
    window.codexFilters:Layout(codexMode, x, filterY, LAYOUT.MARGIN)
    if codexMode then
        window.viewAs:Hide()
        window.viewAsLabel:Hide()
        window.filterBar:Layout(nil, x, filterY, LAYOUT.MARGIN)
        window.slotStrip:Update(false)
        return
    end
    -- The Browse tabs and search: View as comes first, so it's easy to see whose rules Browse follows.
    local showViewAs = not showingList and not IsSpecView()
    local visible = VisibleFilters()
    window.viewAs:SetShown(showViewAs)
    window.viewAsLabel:SetShown(showViewAs)
    if showViewAs then
        -- Search shows every filter. In a window too narrow for them all, View as gives up its label and some width.
        local labelWidth = window.viewAsLabel:GetStringWidth() + 8
        local tight = window.filterBar:NeededWidth(visible, x + labelWidth + LAYOUT.VIEW_AS_WIDTH + 18, LAYOUT.MARGIN)
            > window:GetWidth()
        window.viewAs:SetWidth(tight and LAYOUT.VIEW_AS_NARROW or LAYOUT.VIEW_AS_WIDTH)
        window.viewAsLabel:SetShown(not tight)
        if not tight then
            window.viewAsLabel:ClearAllPoints()
            window.viewAsLabel:SetPoint("LEFT", window, "TOPLEFT", x, filterY - 12)
            x = x + labelWidth
        end
        window.viewAs:ClearAllPoints()
        window.viewAs:SetPoint("TOPLEFT", x, filterY)
        window.viewAs:OverrideText(viewAs.Text())
        x = x + window.viewAs:GetWidth() + 18
    end
    local syncWith = not showingList and (IsSpecView() and "spec" or "browse") or nil
    window.filterBar:Layout(visible, x, filterY, LAYOUT.MARGIN, syncWith)
    window.filterBar:UpdateLabels(false, visible)
    window.slotStrip:Update(IsSpecView())
end

local function ChangeFilters()
    if switchingView then return end
    StopSearchLoading()
    LayoutFilterRow()
    Refresh(windowFit.keepScroll)
    QueueItemLoading()
end

-- Footer "Hide acquired": leaves out items this character already has (AutoAcquire.lua's HasItem).
function addon.SetHideAcquired(checked)
    windowFit.hideAcquired = not not checked
    addon.GetPreferences().hideAcquired = windowFit.hideAcquired or nil
    if window then
        window.hideAcquired:SetChecked(windowFit.hideAcquired)
        if window:IsShown() then ChangeFilters() end
    end
end

-- Bags, bank or gear changed (AutoAcquire.lua batches the events): a page hiding acquired items redraws.
function addon.RefreshHideAcquired()
    if windowFit.hideAcquired and window and window:IsShown() and not showingList
        and not windowFit.SettingsShown() then ChangeFilters() end
end

function addon.SetHideSaved(checked)
    hideSaved = not not checked
    addon.GetPreferences().hideSaved = hideSaved
    if window then
        window.hideSaved:SetChecked(hideSaved)
        if window:IsShown() then ChangeFilters() end
    end
end

local function HideTooltip()
    if tooltipOwner and GameTooltip:IsOwned(tooltipOwner) then
        GameTooltip:Hide()
    end
    tooltipOwner = nil
end

local function HandleItemModifiers(entry)
    local preview = IsModifiedClick("DRESSUP")
    if not preview and not IsModifiedClick("CHATLINK") then return false end

    local _, link = api.GetItemInfo(entry.id)
    if preview then
        HideTooltip()
        DressUpItemLink(link or ("item:" .. entry.id))
    elseif not link then
        RequestItem(entry.id)
        UIErrorsFrame:AddMessage("Item link is still loading. Try again in a moment.", 1, 0.82, 0)
    elseif ChatFrameUtil and ChatFrameUtil.LinkItem then
        ChatFrameUtil.LinkItem(entry.id, link)
    elseif not HandleModifiedItemClick(link) then
        local openChat = ChatFrameUtil and ChatFrameUtil.OpenChat or ChatFrame_OpenChat
        if openChat then openChat(link) end
    end
    return true
end

-- Results layout ---------------------------------------------------------------------------------

local layoutVersion = 0
local SwitchList

-- One dungeon, raid or catalog is open, with its bosses or sources to pick from.
local function ShowsCatalog()
    return not showingList and not IsGlobalSearch() and not IsSpecView() and activeCollection ~= nil and not allInstances
        and not codexView.Active() and not codexView.Gathering()
end

-- The right-hand panel lists those bosses or sources. Collections list theirs in the sidebar, under the open
-- collection, so item names, sources and notes get the panel's room.
function windowFit.ShowsSourcePanel()
    return ShowsCatalog() and not addon.collections.PageKind(activeCategory, activeCollection)
end

-- With no boss or source picked, the results are grouped under a header for each one.
local function IsGroupedCollection()
    return ShowsCatalog() and activeSource == nil
end

local function AllSourcesLabel()
    return activeCategory and activeCategory.kind and "All bosses" or "All sources"
end

local function ShowsSidebar()
    return showingList or not IsGlobalSearch()
end

local function SidebarWidth()
    if showingList then return SIDEBAR_WIDTH.list end
    if IsSpecView() then return SIDEBAR_WIDTH.gear end
    return SIDEBAR_WIDTH.browse
end

local function BodyTop()
    return -(FilterRowTop() + LAYOUT.FILTER_HEIGHT + (IsSpecView() and HEIGHTS.slotStrip or 0))
end

-- Collections pages: Item is as wide as the longest name on the page (windowFit.nameWidth), so names show in full.
-- What's left goes to Source, up to its own longest line (windowFit.sourceWidth), then to Notes. A window too narrow
-- for all of it gives up Tags. Pages like Mounts and Companions, where item levels and tags say nothing, leave those
-- out, and Notes says where each one comes from.
-- Returns the width for Notes.
function windowFit.CollectionColumns(width, visible)
    local need = math.max(LAYOUT.COLLECTION_NAME_WIDTH, windowFit.nameWidth or 0)
    local spare = width - 6 - 30 - 12 - 10 - LAYOUT.COLLECTION_NOTES_WIDTH - need
    if visible.level then spare = spare - columnByKey.level.width - 10 end
    if visible.source then spare = spare - LAYOUT.COLLECTION_SOURCE_WIDTH - 10 end
    if visible.tags then
        visible.tags = spare >= columnByKey.tags.width + 10
        if visible.tags then spare = spare - columnByKey.tags.width - 10 end
    end
    local toSource = visible.source and math.max(0, math.min(spare,
        math.min(windowFit.sourceWidth or 0, LAYOUT.COLLECTION_SOURCE_MAX_WIDTH) - LAYOUT.COLLECTION_SOURCE_WIDTH)) or 0
    columnByKey.source.width = LAYOUT.COLLECTION_SOURCE_WIDTH + toSource
    -- With no room to spare, Notes shrinks before a name is cut.
    return math.max(LAYOUT.NOTES_MIN_WIDTH, math.min(LAYOUT.COLLECTION_NOTES_WIDTH + spare - toSource,
        LAYOUT.COLLECTION_NOTES_MAX_WIDTH))
end

-- Columns are measured from the right edge: action button, notes, tags, source, item level.
-- In a narrow window Notes gives up width (down to LAYOUT.NOTES_MIN_WIDTH) so Item keeps LAYOUT.NAME_MIN_WIDTH;
-- spare width in a wide window goes to Item. Collections pages share theirs out in windowFit.CollectionColumns.
local function LayoutColumns(width)
    local page = ShowsCatalog() and addon.collections.PageKind(activeCategory, activeCollection)
    local visible = { level = page ~= "plain", source = page == "gear" or not ShowsCatalog(), tags = page ~= "plain",
        notes = true }
    columnByKey.source.width = LAYOUT.SOURCE_WIDTH
    local nameLeft = showingList and 42 or 6
    local fixed = 6 + 30 + 12
    for _, key in ipairs({ "notes", "tags", "source", "level" }) do
        if visible[key] then fixed = fixed + columnByKey[key].width + 10 end
    end
    -- By Class & Spec has no boss panel, so its spare width goes to Notes rather than Item.
    local notesWidth = columnByKey.notes.width + (IsSpecView() and 52 or 0)
    fixed = fixed + notesWidth - columnByKey.notes.width
    local short = LAYOUT.NAME_MIN_WIDTH - (width - fixed - nameLeft)
    if short > 0 then notesWidth = math.max(LAYOUT.NOTES_MIN_WIDTH, notesWidth - short) end
    if page then notesWidth = windowFit.CollectionColumns(width - nameLeft, visible) end
    local right = width - 6 - 30 - 12
    for _, key in ipairs({ "notes", "tags", "source", "level" }) do
        local column = columnByKey[key]
        column.shown = visible[key]
        if column.shown then
            local columnWidth = key == "notes" and notesWidth or column.width
            column.right = right
            column.left = right - columnWidth
            right = column.left - 10
        end
    end
    local name = columnByKey.name
    name.shown, name.left, name.right = true, nameLeft, right
    layoutVersion = layoutVersion + 1
end

-- Rows ---------------------------------------------------------------------------------------------

local function HideRowTooltip(row)
    if tooltipOwner and (tooltipOwner == row or tooltipOwner == row.sourceButton or tooltipOwner == row.noteButton
        or tooltipOwner == row.tagButton or tooltipOwner == row.acquired or tooltipOwner == row.action) then
        HideTooltip()
    end
end

local function OwnTooltip(owner)
    tooltipOwner = owner
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
end

-- Badge text and note text for the Notes column. The badge appears only on items with a BiS note.
local function NoteParts(item)
    local classToken, role, spec = NoteContext()
    local tag, detail, pvpPick, hand = GearRankTag(item, classToken, role)
    local rewards = not tag and tokenView.children[item]
    if rewards then
        -- A token shows its best reward's stamp for your spec, and that reward's name.
        local order, best = { BiS = 1, Great = 2, Good = 3, Okay = 4, ["BiS-PvP"] = 5 }, nil
        for _, child in ipairs(rewards) do
            local childTag = GearRankTag(child, classToken, role)
            if childTag and (not tag or (order[childTag] or 9) < (order[tag] or 9)) then tag, best = childTag, child end
        end
        local details = best and ReadItemDetails(best.id)
        if best and not details then RequestItem(best.id) end
        detail = details and details.name or nil
    end
    local parts = {}
    local school, owner
    school, detail = noteCell.SchoolNote(item, classToken, tag, detail)
    -- "for Fire" after a stamp is red ink, like the stamp.
    if school and tag then school = theme.ColorCode(colors.ink) .. school .. "|r" end
    parts[#parts + 1] = school
    if detail and detail ~= "" and detail ~= tag then parts[#parts + 1] = detail end
    if pvpPick then parts[#parts + 1] = PVP_PICK_NOTE end
    if type(item.note) == "string" and item.note ~= "" then
        parts[#parts + 1] = item.note
    elseif not tag and item.questReward then
        parts[#parts + 1] = item.questReward.quest
    end
    if not pvpPick and tag ~= addon.pvpStampTag and addon.GetPreferences().pvpNotes ~= false then
        parts[#parts + 1] = addon.GetPvpNote(item, classToken, spec)
    end
    -- A stamp with nothing to say says who it's for, so no stamp sits beside blank parchment: "Good for DPS" when
    -- another spec of the group picks it too, "Good for Fury Warrior" when it's Fury's own pick. A one-hander's
    -- stamp names its hand first, in the same ink: "BiS off hand for Fury Warrior", or "BiS off hand · PvP rank 14".
    local handWords = tag and noteCell.HandWords(hand)
    if tag and #parts == 0 then
        owner = noteCell.StampOwner(classToken, role, spec, item, tag)
        local words = handWords and owner and (handWords .. " " .. owner) or handWords or owner
        if words then parts[1] = theme.ColorCode(colors.ink) .. words .. "|r" end
    elseif handWords then
        table.insert(parts, 1, theme.ColorCode(colors.ink) .. handWords .. "|r")
    end
    -- Faction rewards say when they're above your standing ("Needs Revered") and what a plain name hides; a stamp
    -- still says who it's for first.
    parts[#parts + 1] = addon.reputation.ItemNote(item)
    parts[#parts + 1] = noteCell.OriginNote(item, detail, true)
    return tag, table.concat(parts, SEPARATOR), owner
end

-- Tags are plain ink words joined by dots ("INT · MP5 · SPI"), left aligned and wrapping to two lines at most.
-- Each is tinted by family: caster blue, physical red, tank brown. The dot keeps to its word, so a wrapped
-- line never starts with one.
-- Lines are broken here rather than by the client: each tag stays whole, a dot only ever sits between two tags
-- on the same line, and when even two lines can't hold them all, the last line ends with "+N" (the hover lists
-- every tag). Tag widths are measured once per name with a hidden font string.
local function TagWidth(text)
    local widths = window.tagWidths
    if not widths then
        widths = {}
        window.tagWidths = widths
        window.tagMeasure = window:CreateFontString(nil, "OVERLAY")
        window.tagMeasure:SetFontObject(theme.fonts.Small)
        window.tagMeasure:Hide()
    end
    if not widths[text] then
        window.tagMeasure:SetText(text)
        widths[text] = math.ceil(window.tagMeasure:GetStringWidth())
    end
    return widths[text]
end

local function SetTags(row, tags)
    local maxWidth = columnByKey.tags.right - columnByKey.tags.left - 2
    local dotWidth = TagWidth("\194\160\194\183\194\160")
    local lines, widths, placed = { {}, {} }, { 0, 0 }, 0
    local current = 1
    for _, tag in ipairs(tags) do
        local name = addon.GetTagName(tag):gsub(" ", "\194\160")
        local tagWidth = TagWidth(name)
        local line = lines[current]
        if #line > 0 and widths[current] + dotWidth + tagWidth > maxWidth then
            if current == 2 then break end
            current = 2
            line = lines[2]
        end
        widths[current] = widths[current] + (#line > 0 and dotWidth or 0) + tagWidth
        line[#line + 1] = { text = (theme.tagColors[tag] or theme.tagColors.default) .. name .. "|r", width = tagWidth }
        placed = placed + 1
    end
    -- Out of room: the second line ends with "+N", giving up tags from its end until that fits.
    local left = #tags - placed
    if left > 0 then
        local line = lines[2]
        while #line > 1 and widths[2] + TagWidth("\194\160+" .. left) > maxWidth do
            local last = table.remove(line)
            widths[2] = widths[2] - last.width - dotWidth
            left = left + 1
        end
    end
    local dot = "\194\160" .. theme.tagColors.dot .. "\194\183|r\194\160"
    local text = {}
    for index, line in ipairs(lines) do
        local parts = {}
        for _, part in ipairs(line) do parts[#parts + 1] = part.text end
        text[index] = table.concat(parts, dot)
    end
    if left > 0 then text[2] = text[2] .. "\194\160" .. theme.tagColors.default .. "+" .. left .. "|r" end
    -- One line sits in the middle of the cell; two lines sit just above and below it.
    local lineCount = text[2] ~= "" and 2 or 1
    if row.tagLineCount ~= lineCount then
        row.tagLineCount = lineCount
        local y = lineCount == 2 and 1 or 0
        local point = lineCount == 2 and "BOTTOM" or ""
        row.tagText:ClearAllPoints()
        row.tagText:SetPoint(point .. "LEFT", row.tagButton, "LEFT", 0, y)
        row.tagText:SetPoint(point .. "RIGHT", row.tagButton, "RIGHT", 0, y)
    end
    row.tagText:SetText(text[1])
    row.tagText2:SetText(text[2])
    -- Stats not ready yet: look again shortly, once for all visible rows.
    local flags = row.item and addon.GetItemStatFlags(row.item.id, false)
    if flags and flags.retryAt then
        local due = flags.retryAt
        if not window.tagRetryAt or due < window.tagRetryAt then
            window.tagRetryAt = due
            C_Timer.After(math.max(0.05, due - GetTime() + 0.02), function()
                if window.tagRetryAt ~= due then return end
                window.tagRetryAt = nil
                if window:IsShown() and window.updateRow then window.scroll:ForEachFrame(window.updateRow) end
            end)
        end
    end
end

local function UpdateRowItem(row)
    local item = row.item
    if not item then return end
    local id = item.id
    local details = ReadItemDetails(id)
    if not details then RequestItem(id) end
    local inventory = addon.GetInventoryInfo(id)
    local quality = details and details.quality
    if details then
        row.name:SetTextColor(theme.QualityTextColor(quality))
        row.name:SetText(details.name)
    else
        -- Still loading from the server: a quiet placeholder rather than a raw item number. An item the
        -- server could not send says so, with its number, instead of loading forever.
        theme.SetTextColor(row.name, colors.rowSecondary)
        row.name:SetText((requested[id] == "failed" or inventory.exists == false)
            and ("Item " .. id .. " (not available)") or "Loading\226\128\166")
    end
    row.iconBorder:SetColorTexture(theme.QualityBorderColor(quality))
    local icon = details and details.icon or inventory.icon
    row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    local subtext = inventory.label or ""
    -- Non-gear says what it is: "Recipe · Engineering", "Quest", "Reagent".
    if subtext == "" and details and details.itemType then
        subtext = details.itemType
        if details.subType and details.subType ~= "" and details.subType ~= details.itemType then
            subtext = subtext .. SEPARATOR .. details.subType
        end
    end
    -- Gear says whether it can go on the Auction House, and the level it needs when that's above yours.
    if inventory.slots and details then
        if details.bindType == BIND_ON_EQUIP then subtext = subtext .. SEPARATOR .. "BoE" end
        local level = UnitLevel("player") or 0
        if details.minLevel and details.minLevel > level and level > 0 then
            subtext = subtext .. SEPARATOR .. theme.ColorCode(colors.reqLevel) .. "Req " .. details.minLevel .. "|r"
        end
    end
    -- A reward under its token needn't repeat the token's name; elsewhere it says which token it comes from.
    if not tokenView.parentOf[item] then
        local tokenName = item.questReward and item.questReward.token
        if not tokenName and item.fromToken then
            tokenName = api.GetItemInfo(item.fromToken)
            if not tokenName then RequestItem(item.fromToken) end
        end
        if tokenName then subtext = (subtext ~= "" and (subtext .. SEPARATOR) or "") .. tokenName end
    end
    local token = tokenView.info[item]
    if token then
        subtext = token.open and "|TInterface\\Buttons\\UI-MinusButton-Up:12:12|t Hide rewards"
            or ("|TInterface\\Buttons\\UI-PlusButton-Up:12:12|t Show %d %s"):format(token.count,
                token.count == 1 and "reward" or "rewards")
    end
    row.subtext:SetText(subtext)
    -- Item level only means something for gear: quest items, recipes and the like show a dash.
    row.level:SetText(details and inventory.slots and details.level or "-")

    local hasGearNote = inventory.slots ~= nil
    -- Tags show before the item has loaded: Lootique Data carries them for every gear item.
    if columnByKey.tags.shown then SetTags(row, hasGearNote and ItemTags(item) or {}) end
    local tag, note, owner = nil, "", nil
    local origin = addon.collections.Origin(item)
    if details and (hasGearNote or token or addon.reputation.ItemNote(item)) or origin and not hasGearNote then
        tag, note, owner = NoteParts(item)
    end
    row.stampOwner = owner
    row.badge:SetShown(tag ~= nil)
    if tag then row.badge:SetTag(tag) end
    -- Stamps sit centred in a lane of their own, so every note starts at the same place, stamp or not. A page of mounts
    -- or bags has no stamps to line up with.
    local lane = noteCell.StampsShown() and (tag or columnByKey.level.shown) and theme.StampLaneWidth() or 0
    row.badge:ClearAllPoints()
    row.badge:SetPoint("CENTER", row.noteButton, "LEFT", lane / 2, 0)
    row.notes:ClearAllPoints()
    row.notes:SetPoint("LEFT", row.noteButton, "LEFT", lane > 0 and lane + 4 or 0, 0)
    row.notes:SetPoint("RIGHT", row.noteButton, "RIGHT", 0, 0)
    local editable = showingList and not viewedCharacter and hasGearNote
    if note == "" and editable then
        row.notes:SetText("Add note\226\128\166")
        theme.SetTextColor(row.notes, colors.rowDivider)
    else
        row.notes:SetText(note)
        theme.SetTextColor(row.notes, colors.rowSecondary)
    end
end

local function AnchorColumn(region, key, row, y, height)
    local column = columnByKey[key]
    region:ClearAllPoints()
    region:SetShown(column.shown)
    if column.shown then
        region:SetPoint("TOPLEFT", row, "TOPLEFT", column.left, y or 0)
        region:SetSize(column.right - column.left, height or LAYOUT.ROW_HEIGHT)
    end
end

local function LayoutRow(row)
    -- A token's rewards sit indented under it, with a thin ink line down their left side.
    local indent = row.item and tokenView.parentOf[row.item] and 24 or 0
    if row.layoutVersion == layoutVersion and row.layoutIndent == indent then return end
    row.layoutVersion, row.layoutIndent = layoutVersion, indent
    local name = columnByKey.name
    row.iconFrame:ClearAllPoints()
    row.iconFrame:SetPoint("LEFT", row, "LEFT", name.left + indent, 0)
    if indent > 0 and not row.branch then
        row.branch = row.content:CreateTexture(nil, "ARTWORK")
        row.branch:SetWidth(2)
        theme.SetColor(row.branch, colors.branch)
    end
    if row.branch then
        row.branch:SetShown(indent > 0)
        row.branch:ClearAllPoints()
        row.branch:SetPoint("TOP", row, "TOPLEFT", name.left + 10, 0)
        row.branch:SetPoint("BOTTOM", row, "BOTTOMLEFT", name.left + 10, 0)
    end
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", name.left + 46 + indent, -7)
    row.name:SetPoint("RIGHT", row, "LEFT", name.right, 0)
    row.subtext:ClearAllPoints()
    -- Fixed second line, so a long name that is cut short can never push it into the next row.
    row.subtext:SetPoint("TOPLEFT", row, "TOPLEFT", name.left + 46 + indent, -24)
    row.subtext:SetPoint("RIGHT", row, "LEFT", name.right, 0)
    AnchorColumn(row.levelFrame, "level", row)
    AnchorColumn(row.sourceButton, "source", row)
    AnchorColumn(row.tagButton, "tags", row)
    AnchorColumn(row.noteButton, "notes", row)
    local used = 0
    for _, key in ipairs({ "level", "source", "tags", "notes", "action" }) do
        local column = columnByKey[key]
        local x = key == "action" and columnByKey.notes.right + 5 or (column.shown and column.left - 5)
        if x then
            used = used + 1
            local rule = row.rules[used]
            rule:ClearAllPoints()
            rule:SetPoint("TOP", row, "TOPLEFT", x, 0)
            rule:SetPoint("BOTTOM", row, "BOTTOMLEFT", x, 0)
            rule:Show()
        end
    end
    for index = used + 1, #row.rules do row.rules[index]:Hide() end
end

-- A Collections entry opens the pages its item really comes from (a boss, a profession).
local function ShowSourceMenu(owner, entry)
    local sources = entry.sources
    local pages = not (sources and #sources > 1) and addon.collections.Pages(entry) or {}
    if #pages == 1 then return JumpToSource(pages[1], entry.id) end
    if #pages > 1 then sources = pages end
    if sources and #sources > 1 and MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, menu)
            menu:CreateTitle("Browse source")
            for _, source in ipairs(sources) do
                local suffix = source.referenceOnly and " (listed)" or ""
                menu:CreateButton(CollectionName(source) .. " / " .. source.source .. suffix, function()
                    JumpToSource(source, entry.id)
                end)
            end
            menu:SetScrollMode(320)
        end)
    else
        JumpToSource(entry, entry.id)
    end
end

local function SaveEntry(entry)
    local destination = DestinationItems()
    if destination[entry.id] or not CanSaveItem(entry) then return end
    local saved = {
        id = entry.id, collection = CollectionName(entry), source = entry.source,
        setClassMask = entry.setClassMask, referenceOnly = entry.referenceOnly,
        category = entry.category, catalogKey = entry.catalogKey, sourceIndex = entry.sourceIndex,
        externalSource = entry.externalSource,
        isTrash = entry.isTrash or entry.hasTrashSource,
        questReward = entry.questReward,
        -- A reward saved from under its token remembers the token, so the list can say where it comes from.
        fromToken = entry.fromToken or (tokenView.parentOf[entry] and tokenView.parentOf[entry].id),
    }
    local details = ReadItemDetails(entry.id)
    saved.isBoE = details and details.bindType == BIND_ON_EQUIP or nil
    destination[entry.id] = saved
    if not customListID then viewedCharacter = nil end
end

local function BuildRow(row)
    row.built = true
    row:SetHeight(LAYOUT.ROW_HEIGHT)
    row.base = theme.Surface(row, "row", "BACKGROUND", -2)
    row.stripe = theme.Surface(row, "rowStripe", "BACKGROUND", -1)
    row.paper = theme.Grain(row, 0.35)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    theme.SetColor(highlight, colors.rowHighlight)
    row.divider = theme.Divider(row)
    theme.SetColor(row.divider, colors.rowDivider)
    row.divider:SetPoint("BOTTOMLEFT")
    row.divider:SetPoint("BOTTOMRIGHT")
    row.divider:SetHeight(1)

    -- Boss headers read like ledger chapters: red-ink name on a golden band over a double rule, with the
    -- instance and item count in muted ink. The band and rules live on one frame shown only for headers.
    row.headerBand = CreateFrame("Frame", nil, row)
    row.headerBand:SetAllPoints()
    theme.Surface(row.headerBand, "headerBand", "BACKGROUND", -2)
    theme.Grain(row.headerBand, 0.3, "BACKGROUND", -1)
    theme.DoubleRule(row.headerBand, colors.groupRule)
    row.headerTitle = theme.RowLabel(row.headerBand, "Heading", colors.inkHeading)
    row.headerTitle:SetPoint("BOTTOMLEFT", 8, 8)
    row.headerSubtitle = theme.RowLabel(row.headerBand, "Small", colors.rowSecondary)
    row.headerSubtitle:SetPoint("BOTTOMLEFT", row.headerTitle, "BOTTOMRIGHT", 8, 1)
    row.headerCount = theme.RowLabel(row.headerBand, "Small", colors.rowSecondary)
    row.headerCount:SetPoint("BOTTOMRIGHT", -8, 9)
    row.headerRule = row.headerBand:CreateTexture(nil, "ARTWORK")
    row.headerRule:SetHeight(1)
    row.headerRule:SetPoint("LEFT", row.headerSubtitle, "RIGHT", 10, 0)
    row.headerRule:SetPoint("RIGHT", row.headerCount, "LEFT", -10, 0)
    theme.SetColor(row.headerRule, colors.headerRule)

    row.content = CreateFrame("Frame", nil, row)
    row.content:SetAllPoints()
    local content = row.content
    -- Red-ink ledger column rules, placed by LayoutRow.
    row.rules = {}
    for index = 1, 5 do
        local rule = content:CreateTexture(nil, "BACKGROUND", nil, 1)
        rule:SetWidth(1)
        theme.SetColor(rule, colors.rowRule)
        row.rules[index] = rule
    end

    row.acquired = CreateFrame("Button", nil, content)
    row.acquired:SetSize(30, 30)
    row.acquired:SetPoint("LEFT", 6, 0)
    row.acquired.fill = theme.Fill(row.acquired, colors.rowField)
    theme.Border(row.acquired, colors.rowDivider)
    row.acquired.check = row.acquired:CreateTexture(nil, "ARTWORK")
    row.acquired.check:SetPoint("CENTER")
    row.acquired.check:SetSize(20, 20)
    row.acquired.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    row.acquired:SetScript("OnClick", function()
        local entry = row.item
        if not showingList or viewedCharacter or DestinationItems()[entry.id] ~= entry then return end
        entry.acquired = not entry.acquired or nil
        -- Unticking by hand keeps the item needed even while it's still in your bags.
        entry.keepNeeded = not entry.acquired or nil
        HideTooltip()
        Refresh(true)
    end)
    row.acquired:SetScript("OnEnter", function(self)
        OwnTooltip(self)
        GameTooltip:SetText(row.item.acquired == true and "Mark as needed" or "Mark as acquired")
        GameTooltip:Show()
    end)
    row.acquired:SetScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)

    row.iconFrame = CreateFrame("Frame", nil, content)
    row.iconFrame:SetSize(36, 36)
    row.iconBorder = row.iconFrame:CreateTexture(nil, "BACKGROUND")
    row.iconBorder:SetAllPoints()
    row.icon = row.iconFrame:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("TOPLEFT", 2, -2)
    row.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.name = theme.RowLabel(content, "Item")
    row.name:SetJustifyH("LEFT")
    row.name:SetMaxLines(1)
    row.name:SetWordWrap(false)
    row.subtext = theme.RowLabel(content, "Small", colors.rowSecondary)
    row.subtext:SetJustifyH("LEFT")
    row.subtext:SetMaxLines(1)

    row.levelFrame = CreateFrame("Frame", nil, content)
    row.level = theme.RowLabel(row.levelFrame, "Body")
    row.level:SetAllPoints()
    row.level:SetJustifyH("CENTER")

    row.sourceButton = CreateFrame("Button", nil, content)
    row.source = theme.RowLabel(row.sourceButton, "Body")
    row.source:SetPoint("TOPLEFT", 0, -8)
    row.source:SetPoint("RIGHT")
    row.source:SetJustifyH("LEFT")
    row.source:SetMaxLines(1)
    row.source:SetWordWrap(false)
    row.collection = theme.RowLabel(row.sourceButton, "Small", colors.rowSecondary)
    -- Fixed second line, as in the Item column, so a long boss name can't push it down.
    row.collection:SetPoint("TOPLEFT", 0, -24)
    row.collection:SetPoint("RIGHT")
    row.collection:SetJustifyH("LEFT")
    row.collection:SetMaxLines(1)
    row.collection:SetWordWrap(false)
    row.sourceButton:SetScript("OnClick", function(self)
        if not HandleItemModifiers(row.item) then ShowSourceMenu(self, row.item) end
    end)
    row.sourceButton:SetMotionScriptsWhileDisabled(true)
    row.sourceButton:SetScript("OnEnter", function(self)
        local origin = addon.collections.Origin(row.item)
        if not origin and not self:IsEnabled() then return end
        OwnTooltip(self)
        if origin then
            GameTooltip:SetText(origin.source)
            for _, text in ipairs({ origin.place, origin.note }) do
                if text ~= "" then GameTooltip:AddLine(text, 1, 1, 1, true) end
            end
            local pages = addon.collections.Pages(row.item)
            if #pages > 1 then
                local names = {}
                for _, page in ipairs(pages) do names[#names + 1] = page.source end
                GameTooltip:AddLine(table.concat(names, ", "), 0.94, 0.86, 0.70, true)
            end
            if self:IsEnabled() then
                local sources = row.item.sources
                GameTooltip:AddLine((#pages > 1 or sources and #sources > 1) and "There's more than one way to get it. Click to pick one."
                    or "Click to see everything from here.", 1, 1, 1)
            end
            GameTooltip:Show()
            return
        end
        local collection = CollectionName(row.item)
        GameTooltip:SetText(collection ~= "" and collection or "Loot source")
        GameTooltip:AddLine(row.item.source, 1, 1, 1, true)
        if row.item.referenceOnly then
            GameTooltip:AddLine("This boss doesn't drop it. It's part of a set, a chest or an event here.", 0.94, 0.86, 0.70, true)
        end
        local reward = row.item.questReward
        if reward then
            GameTooltip:AddLine(reward.quest .. SEPARATOR .. reward.token, 0.94, 0.86, 0.70, true)
            GameTooltip:AddLine("You pick one reward when you hand it in.", 1, 1, 1, true)
        elseif row.item.fromToken then
            local tokenName = api.GetItemInfo(row.item.fromToken)
            GameTooltip:AddLine("Comes from " .. (tokenName or "a token") .. ".", 0.94, 0.86, 0.70, true)
        end
        local sources = row.item.sources
        GameTooltip:AddLine(sources and #sources > 1 and "There's more than one way to get it. Click to pick one." or "Click to see everything from here.", 1, 1, 1)
        GameTooltip:Show()
    end)
    row.sourceButton:SetScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)

    row.tagButton = CreateFrame("Button", nil, content)
    -- One label per line: SetTags decides the break itself, so neither line ever wraps or hides.
    row.tagText = theme.RowLabel(row.tagButton, "Small", colors.rowText)
    row.tagText2 = theme.RowLabel(row.tagButton, "Small", colors.rowText)
    row.tagText2:SetPoint("TOPLEFT", row.tagButton, "LEFT", 0, -1)
    row.tagText2:SetPoint("TOPRIGHT", row.tagButton, "RIGHT", 0, -1)
    for _, label in ipairs({ row.tagText, row.tagText2 }) do
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
    end
    row.tagButton:SetScript("OnClick", function() HandleItemModifiers(row.item) end)
    row.tagButton:SetScript("OnEnter", function(self)
        local tags = ItemTags(row.item)
        if #tags == 0 then return end
        OwnTooltip(self)
        GameTooltip:SetText("Tags")
        local flags = addon.GetItemStatFlags(row.item.id, false) or {}
        for _, tag in ipairs(tags) do
            local short, full = addon.GetTagName(tag)
            GameTooltip:AddDoubleLine(short, full, 1, 0.82, 0, 1, 1, 1)
            local effect = tag == "PROC" and flags.procEffect or tag == "USE" and flags.useEffect
                or tag == "EQP" and flags.equipEffect or tag == "WPS" and flags.weaponSkillText
            if effect then GameTooltip:AddLine(effect, 0.6, 1, 0.6, true) end
        end
        GameTooltip:Show()
    end)
    row.tagButton:SetScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)

    row.noteButton = CreateFrame("Button", nil, content)
    row.badge = theme.CreateStamp(row.noteButton)
    row.notes = theme.RowLabel(row.noteButton, "Small", colors.rowSecondary)
    row.notes:SetJustifyH("LEFT")
    row.notes:SetMaxLines(2)
    row.noteButton:SetScript("OnClick", function()
        if HandleItemModifiers(row.item) then return end
        -- With no Source column, the note says where the item comes from, and opens that page.
        if not columnByKey.source.shown and addon.collections.HasPages(row.item) then
            return ShowSourceMenu(row.noteButton, row.item)
        end
        OpenNoteEditor(row.item)
    end)
    row.noteButton:SetScript("OnEnter", function(self)
        OwnTooltip(self)
        GameTooltip:SetText("Notes")
        local note = NoteText(row.item)
        -- A stamp with no note of its own shows who it's for, as the row does.
        if row.stampOwner then note = note .. " " .. row.stampOwner end
        if note ~= "" then GameTooltip:AddLine(note, 1, 1, 1, true) end
        if not columnByKey.source.shown and addon.collections.HasPages(row.item) then
            GameTooltip:AddLine(#addon.collections.Pages(row.item) > 1 and "There's more than one way to get it. Click to pick one." or "Click to see everything from here.",
                0.92, 0.79, 0.58)
        end
        if showingList and not viewedCharacter then GameTooltip:AddLine("Click to edit your note.", 0.92, 0.79, 0.58) end
        GameTooltip:Show()
    end)
    row.noteButton:SetScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)

    -- 30 px action button: red with a gold plus to save, dark green with a check once saved, or remove in a list.
    local action = CreateFrame("Button", nil, content)
    row.action = action
    action:SetSize(30, 30)
    action:SetPoint("RIGHT", -6, 0)
    action:SetMotionScriptsWhileDisabled(true)
    action.fill = action:CreateTexture(nil, "BACKGROUND")
    action.fill:SetAllPoints()
    action.border = theme.Border(action, colors.border)
    action.plus = action:CreateFontString(nil, "OVERLAY")
    action.plus:SetFontObject(theme.fonts.Plus)
    action.plus:SetPoint("CENTER", 0, 1)
    action.plus:SetText("+")
    theme.SetTextColor(action.plus, colors.accent)
    action.check = action:CreateTexture(nil, "ARTWORK")
    action.check:SetPoint("CENTER")
    action.check:SetSize(20, 20)
    action.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    action.remove = action:CreateTexture(nil, "ARTWORK")
    action.remove:SetPoint("CENTER")
    action.remove:SetSize(20, 20)
    action.remove:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    local actionHighlight = action:CreateTexture(nil, "HIGHLIGHT")
    actionHighlight:SetAllPoints()
    theme.SetColor(actionHighlight, colors.glow)
    action:SetScript("OnClick", function()
        local entry = row.item
        if HandleItemModifiers(entry) then return end
        local destination = DestinationItems()
        if showingList then
            if viewedCharacter then return end
            if destination[entry.id] == entry then destination[entry.id] = nil end
        elseif destination[entry.id] then
            -- The green tick removes the item again from the Add to list.
            destination[entry.id] = nil
        else
            SaveEntry(entry)
        end
        HideTooltip()
        Refresh(true)
    end)
    action:SetScript("OnEnter", function(self)
        OwnTooltip(self)
        local custom = ActiveCustomList()
        local listName = custom and custom.name or CharacterListName()
        if showingList then
            GameTooltip:SetText("Remove from list")
        elseif DestinationItems()[row.item.id] then
            GameTooltip:SetText("Saved to " .. listName)
            GameTooltip:AddLine("Click to remove it from the list.", 1, 1, 1, true)
        elseif self:IsEnabled() then
            GameTooltip:SetText("Add to " .. listName)
        else
            GameTooltip:SetText("Another class's gear")
            GameTooltip:AddLine("Your class can't use this. To save it for someone else, pick a custom list under Add to, bottom right.", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    action:SetScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)

    -- Right-click on a wish list row: move or copy the item to another list, or remove it.
    local function OpenListItemMenu(entry)
        if not MenuUtil or not MenuUtil.CreateContextMenu then return end
        local fromItems = ViewedProfile() and ViewedProfile().items or DestinationItems()
        local canEdit = not viewedCharacter
        local function Targets()
            local targets = {}
            if (customListID or viewedCharacter) and not wishList[entry.id] and (entry.isTrash or entry.isBoE
                or (addon.IsSetVisible(entry) and addon.GetInventoryInfo(entry.id).usable)) then
                targets[#targets + 1] = { name = CharacterListName(), items = wishList }
            end
            for _, list in ipairs(addon.GetCustomLists()) do
                if list.id ~= customListID and not list.items[entry.id] then
                    targets[#targets + 1] = { name = list.name, items = list.items }
                end
            end
            return targets
        end
        local function Done()
            HideTooltip()
            UpdateSidebar(true)
            Refresh(true)
        end
        MenuUtil.CreateContextMenu(row, function(_, menu)
            local name = api.GetItemInfo(entry.id)
            menu:CreateTitle(name or row.name:GetText())
            local targets = Targets()
            local function AddTargets(submenu, move)
                if #targets == 0 then
                    submenu:CreateTitle("No other list can take it")
                    return
                end
                for _, target in ipairs(targets) do
                    submenu:CreateButton(target.name, function()
                        target.items[entry.id] = move and entry or addon.CopyListEntry(entry)
                        if move then fromItems[entry.id] = nil end
                        Done()
                    end)
                end
            end
            if canEdit then AddTargets(menu:CreateButton("Move to"), true) end
            AddTargets(menu:CreateButton("Copy to"), false)
            if canEdit then
                menu:CreateButton("Remove from list", function()
                    if fromItems[entry.id] == entry then fromItems[entry.id] = nil end
                    Done()
                end)
            end
        end)
    end

    row:EnableMouse(true)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        -- A codex row opens its details, and closes them again.
        if self.codexElement then
            if button ~= "RightButton" then addon.codex.Toggle(self.codexElement) end
            return
        end
        if self.header then
            -- Group headers on the Wish list fold their group away, and open it again.
            if self.header.groupKey and button ~= "RightButton" then
                addon.ToggleListGroup(self.header.groupKey)
                Refresh(true)
            end
            return
        end
        if not self.item then return end
        if button == "RightButton" then
            if showingList then OpenListItemMenu(self.item) end
            return
        end
        if HandleItemModifiers(self.item) then return end
        -- A token opens to show the items it turns into, and closes again.
        if tokenView.info[self.item] then
            tokenView.Toggle(self.item)
            HideTooltip()
            Refresh(true)
        end
    end)
    row:SetScript("OnEnter", function(self)
        if not self.item then return end
        OwnTooltip(self)
        GameTooltip:SetHyperlink("item:" .. self.item.id)
        local sources = self.item.sources
        if self.item.externalSource then
            GameTooltip:AddLine(CollectionName(self.item) .. " / " .. self.item.source, 1, 0.82, 0, true)
        elseif sources and #sources > 1 then
            GameTooltip:AddLine("Sources", 1, 0.82, 0)
            for index = 1, math.min(5, #sources) do
                local source = sources[index]
                local suffix = source.referenceOnly and " (listed)" or ""
                GameTooltip:AddLine(CollectionName(source) .. " / " .. source.source .. suffix, 1, 1, 1, true)
            end
            if #sources > 5 then GameTooltip:AddLine("+" .. (#sources - 5) .. " more sources", 0.73, 0.73, 0.73) end
        end
        local token = tokenView.info[self.item]
        if token then
            GameTooltip:AddLine(token.open and "Click to hide its rewards." or "Click to see what it turns into.", 0.25, 1, 0.25)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)
    row:SetScript("OnHide", HideRowTooltip)
end

local function SetActionState(action, state)
    -- Blocked (another class's Bind on Pickup gear) is a plain grey button, not a faded red one; its tooltip
    -- says why it can't be saved.
    action:SetEnabled(state ~= "blocked")
    action:SetAlpha(1)
    action.plus:SetShown(state == "add" or state == "blocked")
    action.check:SetShown(state == "saved")
    action.remove:SetShown(state == "remove")
    if state == "saved" then
        theme.SetColor(action.fill, colors.saved)
        action.border:SetColor(colors.check)
    elseif state == "remove" then
        theme.SetColor(action.fill, colors.rowField)
        action.border:SetColor(colors.rowDivider)
    elseif state == "blocked" then
        theme.SetGradient(action.fill, colors.tab, colors.field)
        action.border:SetColor(colors.rowDivider)
    else
        theme.SetGradient(action.fill, colors.buttonTop, colors.buttonBottom)
        action.border:SetColor(colors.border)
    end
    if action.plus then theme.SetTextColor(action.plus, state == "blocked" and colors.secondary or colors.accent) end
end

-- The + on a codex row saves the crafted item (or, for an enchant, its formula) like any item row's +.
function codexView.SaveState(entry)
    local custom = ActiveCustomList()
    local listName = custom and custom.name or CharacterListName()
    if DestinationItems()[entry.id] then return "saved", listName end
    return CanSaveItem(entry) and "add" or "blocked", listName
end

function codexView.ToggleSave(entry)
    local destination = DestinationItems()
    if destination[entry.id] then
        destination[entry.id] = nil
    else
        SaveEntry(entry)
    end
    HideTooltip()
    Refresh(true)
end

-- The Source column's two lines: the boss, page or vendor, then the place. Recipe rows in a list of many places use
-- them too.
function codexView.ItemSource(entry)
    local origin = addon.collections.Origin(entry)
    -- Split loot names its part: "Bug Trio (Kri last)", "Secret Safe".
    local dropGroup = addon.GetDropGroup(entry)
    local label = dropGroup and dropGroup.sourceText
        or ((entry.source or "") .. (entry.questReward and " (quest)" or (entry.referenceOnly and " (listed)" or "")))
    local more = entry.sources and #entry.sources > 1 and ("  +" .. (#entry.sources - 1)) or ""
    if origin then return origin.source .. more, origin.place end
    return label .. more, CollectionName(entry)
end

-- A codex row (a craft, its details, column names over crafts, or a gathering find): the row keeps its paper and
-- stripes, Codex.lua draws the rest.
function codexView.InitRow(row, element)
    if row.item then HideRowTooltip(row) end
    row.item, row.header = nil, nil
    row:SetAlpha(1)
    row:SetHeight(element.extent or LAYOUT.ROW_HEIGHT)
    if row.headerToggle then row.headerToggle:Hide() end
    row.headerTitle:Hide()
    row.headerSubtitle:Hide()
    row.headerCount:Hide()
    row.headerRule:Hide()
    row.headerBand:Hide()
    row.content:Hide()
    row.base:Show()
    row.paper:Show()
    row.divider:SetShown(not element.isCraftCaptions)
    row.stripe:SetShown(stripes[element] == true)
    addon.codex.InitRow(row, element)
end

-- Item data arrived or the window was resized: redraw a row in place, codex or item.
function codexView.UpdateRow(row)
    if row.codexElement then
        addon.codex.UpdateRow(row)
    else
        UpdateRowItem(row)
    end
end

local function InitRow(row, element)
    if not row.built then BuildRow(row) end
    if element.isCraft or element.isCraftDetail or element.isCraftCaptions or element.isGather or element.isGuide then
        codexView.InitRow(row, element)
        return
    end
    if row.codexElement then addon.codex.HideRow(row) end
    if element.isHeader then
        if row.item then HideRowTooltip(row) end
        row.item = nil
        row.header = element
        row:SetAlpha(1)
        row:SetHeight(HEIGHTS.groupHeader)
        row.content:Hide()
        row.stripe:Hide()
        row.base:Hide()
        row.paper:Hide()
        row.divider:Hide()
        -- "Other drops" is a quieter sub-heading inside a boss's group.
        row.headerTitle:SetFontObject(theme.fonts[element.isSubHeader and "Body" or "Heading"])
        theme.SetTextColor(row.headerTitle, element.isSubHeader and colors.rowSecondary or colors.inkHeading)
        row.headerTitle:SetText(element.title)
        row.headerSubtitle:SetText(element.subtitle or "")
        row.headerCount:SetText(element.countText
            or element.count and (element.count == 1 and "1 item" or (element.count .. " items")) or "")
        -- Foldable groups show a plus or minus before the title.
        if element.groupKey then
            if not row.headerToggle then
                row.headerToggle = row.headerBand:CreateTexture(nil, "ARTWORK")
                row.headerToggle:SetSize(14, 14)
                row.headerToggle:SetPoint("BOTTOMLEFT", 8, 9)
            end
            row.headerToggle:SetTexture(element.collapsed and "Interface\\Buttons\\UI-PlusButton-Up"
                or "Interface\\Buttons\\UI-MinusButton-Up")
            row.headerToggle:Show()
            row.headerTitle:SetPoint("BOTTOMLEFT", 28, 8)
        else
            if row.headerToggle then row.headerToggle:Hide() end
            row.headerTitle:SetPoint("BOTTOMLEFT", 8, 8)
        end
        row.headerTitle:Show()
        row.headerSubtitle:Show()
        row.headerCount:Show()
        row.headerRule:Show()
        row.headerBand:Show()
        return
    end
    row:SetHeight(LAYOUT.ROW_HEIGHT)
    row.header = nil
    if row.headerToggle then row.headerToggle:Hide() end
    row.headerTitle:Hide()
    row.headerSubtitle:Hide()
    row.headerCount:Hide()
    row.headerRule:Hide()
    row.headerBand:Hide()
    row.divider:Show()
    row.base:Show()
    row.paper:Show()
    row.content:Show()
    if row.item and row.item.id ~= element.id then HideRowTooltip(row) end
    row.item = element
    LayoutRow(row)
    row.stripe:SetShown(stripes[element] == true)
    UpdateRowItem(row)

    local acquired = showingList and element.acquired == true
    row:SetAlpha(acquired and 0.6 or 1)
    row.acquired:SetShown(showingList)
    row.acquired:SetEnabled(showingList and not viewedCharacter)
    row.acquired.check:SetShown(acquired)
    theme.SetColor(row.acquired.fill, acquired and colors.saved or colors.rowField)

    local source, place = codexView.ItemSource(element)
    row.source:SetText(source)
    row.collection:SetText(place)
    -- A Collections page's own rows open the page an item really comes from, when Lootique has one.
    local clickable = CollectionName(element) ~= "" and not element.externalSource
    if clickable and columnByKey.source.shown and ShowsCatalog() then clickable = addon.collections.HasPages(element) end
    row.sourceButton:SetEnabled(clickable)

    if showingList then
        row.action:SetShown(not viewedCharacter)
        SetActionState(row.action, "remove")
    else
        row.action:Show()
        if DestinationItems()[element.id] then
            SetActionState(row.action, "saved")
        else
            SetActionState(row.action, CanSaveItem(element) and "add" or "blocked")
        end
    end
end

-- Measures the item names and sources a Collections page lists, for windowFit.CollectionColumns. Returns whether the
-- columns have to move. On one page they only ever grow, so they don't go back and forth as names load or filters
-- change. Each text is measured once per font and text size.
function windowFit.MeasureNames(elements)
    if not ShowsCatalog() or not addon.collections.PageKind(activeCategory, activeCollection) then return false end
    local font = theme.fontFace .. ":" .. (theme.textScale or 1)
    if windowFit.measuredFont ~= font then windowFit.measuredFont, windowFit.measured = font, {} end
    local function Width(fontName, text)
        local key = fontName .. text
        if not windowFit.measured[key] then
            windowFit.measured[key] = theme.MeasureText(theme.fonts[fontName], text) + 2
        end
        return windowFit.measured[key]
    end
    local page = activeCollection.key .. ":" .. font
    local same = windowFit.namePage == page
    local nameBefore, sourceBefore = windowFit.nameWidth or 0, windowFit.sourceWidth or 0
    local nameWidth, sourceWidth = same and nameBefore or 0, same and sourceBefore or 0
    for _, element in ipairs(elements) do
        local details = element.id and not element.isCraft and ReadItemDetails(element.id)
        if details and details.name then
            -- The icon and its margin, then the indent of a reward under its token.
            nameWidth = math.max(nameWidth, 46 + Width("Item", details.name) + (tokenView.parentOf[element] and 24 or 0))
            local source, place = codexView.ItemSource(element)
            sourceWidth = math.max(sourceWidth, Width("Body", source or ""), Width("Small", place or ""))
        end
    end
    windowFit.namePage, windowFit.nameWidth, windowFit.sourceWidth = page, nameWidth, sourceWidth
    return nameWidth ~= nameBefore or sourceWidth ~= sourceBefore
end

-- Counts and recommendations --------------------------------------------------------------------

local function IsListedForProfile(id, entry, allowOtherClasses)
    return IsSavedItem(id, entry) and (allowOtherClasses or entry.isTrash or entry.isBoE
        or (addon.IsSetVisible(entry) and addon.GetInventoryInfo(entry.id).usable))
end

local function ListCounts(list, allowOtherClasses)
    local total, acquired = 0, 0
    for id, entry in pairs(list or {}) do
        if IsListedForProfile(id, entry, allowOtherClasses) then
            total = total + 1
            if entry.acquired == true then acquired = acquired + 1 end
        end
    end
    return total, acquired
end

local function GearQualityMatches(item, details, filters, detailFilter)
    if not details then return false end
    if detailFilter and not addon.MatchesDetailFilters(filters.shared, details) then return false end
    if addon.HasQualityFilter(filters.shared) then return true end
    if (details.quality or 0) >= 3 then return true end
    return addon.GetCuratedPveTag(item.id, filters.classToken, filters.spec and filters.spec.bisRole) ~= nil
end

local function BuildShortlist(buckets)
    local items = {}
    recommendations = {}
    for _, ranked in pairs(buckets) do
        table.sort(ranked, function(a, b)
            if a.score == b.score then return a.item.id < b.item.id end
            return a.score > b.score
        end)
        local limit = math.min(#ranked, PicksPerSlot() * (ranked.bothHands and 2 or 1))
        for index = 1, limit do
            local pick = ranked[index]
            items[#items + 1] = pick.item
            recommendations[pick.item] = pick
        end
    end
    return items
end

-- Insert a header above each boss's drops, in the instance's own source order.
local function GroupBySource(items)
    local bySource = {}
    for _, item in ipairs(items) do
        local index = item.sourceIndex or 0
        bySource[index] = bySource[index] or {}
        table.insert(bySource[index], item)
    end
    local grouped = {}
    -- Stratholme goes side by side (Live, then Undead, then both), as its boss panel does.
    local sources = browseSources
    local sides = addon.GetSourceSides(activeCollection.key, browseSources)
    if sides then
        sources = {}
        for _, side in ipairs(sides) do
            for _, source in ipairs(side.sources) do sources[#sources + 1] = source end
        end
    end
    for _, source in ipairs(sources) do
        local group = bySource[source.index]
        if group then
            local side = addon.GetSourceSideName(activeCollection.key, source.name)
            grouped[#grouped + 1] = { isHeader = true, title = source.name, count = #group,
                subtitle = activeCollection.name .. (side and (SEPARATOR .. side) or "") }
            addon.AppendBossItems(grouped, group)
            bySource[source.index] = nil
        end
    end
    for _, group in pairs(bySource) do
        for _, item in ipairs(group) do grouped[#grouped + 1] = item end
    end
    return grouped
end

local function UpdateListTab()
    local total = ListCounts(wishList)
    window.listTab:SetText("Wish list (" .. total .. ")")
    window.listTab:Fit()
end

local function ActiveListName()
    local custom = ActiveCustomList()
    if custom then return custom.name end
    local profile = ViewedProfile()
    if profile then return CharacterListName(profile.name) end
    return CharacterListName()
end

local function UpdateListHeader(total, acquired)
    local header = window.listHeader
    local profile = ViewedProfile()
    header.name:SetText(ActiveListName())
    if profile then
        header.name:SetTextColor(theme.ClassColor(SavedClassToken(profile)))
    else
        theme.SetTextColor(header.name, colors.accent)
    end
    header.progress:SetText(("%d of %d acquired"):format(acquired, total))
    header.viewOnly:SetShown(profile ~= nil)
    local custom = ActiveCustomList()
    header.rename:SetShown(custom ~= nil)
    header.delete:SetShown(custom ~= nil)
    header.forget:SetShown(profile ~= nil)
    header.bar.ratio = total > 0 and acquired / total or 0
    header.bar:FitFill()
    local filters = GetListFilters()
    header.progressToggle:SetSelected(filters.progress or "all")
    header.viewToggle:SetSelected(addon.GetListView())
end

-- Tokens ----------------------------------------------------------------------------------------
-- A token (tier token, raid head, class book...) lists the items it turns into under it, folded until clicked.
-- While its token shows, a reward from the same boss leaves the main list, so each boss's list is shorter.

-- The catalog and boss a row was found under, and a token's place: that plus the token.
function tokenView.GroupKey(item)
    return (item.catalogKey or CollectionName(item)) .. "\n" .. tostring(item.sourceIndex or item.source or "")
end

function tokenView.Key(item)
    return tokenView.GroupKey(item) .. "\n" .. item.id
end

-- Whether a token turns into gear with the picked stats. Gear whose tooltip hasn't been read yet goes by its built-in
-- tags and is queued for StartStatWarmup, like any other row.
function tokenView.MatchesStats(itemID, filters)
    if not addon.IsGearToken(itemID) then return false end
    local matches = false
    for _, rewardID in ipairs(addon.GetTokenRewards(itemID)) do
        if not addon.GetItemStatFlags(rewardID, false) and ReadItemDetails(rewardID) then QueueStatRead(rewardID) end
        local flags = addon.GetKnownStatFlags(rewardID)
        matches = matches or (flags ~= nil and addon.MatchesStatFilters(flags, filters))
    end
    return matches
end

-- Works out each shown token's rewards under the current filters and returns the list without the rewards that
-- now sit under their token. A token none of whose rewards pass the filters stays a plain row (non-gear always
-- shows), with nothing to open.
function tokenView.Nest(items, filters, detailFilter)
    local rowsByGroup, anyToken = {}, false
    for _, item in ipairs(items) do
        local key = tokenView.GroupKey(item)
        rowsByGroup[key] = rowsByGroup[key] or {}
        rowsByGroup[key][item.id] = item
        if not anyToken and addon.GetTokenRewards(item.id) then anyToken = true end
    end
    if not anyToken then return items end
    local shownTokens = {}
    for _, item in ipairs(items) do
        local rewards = addon.GetTokenRewards(item.id)
        if rewards then
            local group = rowsByGroup[tokenView.GroupKey(item)]
            local cache = item.tokenChildren
            if not cache then
                cache = {}
                item.tokenChildren = cache
            end
            local shown = {}
            for _, rewardID in ipairs(rewards) do
                -- A reward the catalog lists itself (a raid quest reward) keeps its own row; the rest are made here.
                local child = group[rewardID]
                if not child then
                    child = cache[rewardID]
                    if not child then
                        child = {
                            id = rewardID, collection = item.collection, source = item.source, sourceIndex = item.sourceIndex,
                            category = item.category, catalogKey = item.catalogKey, legacyName = item.legacyName,
                            isTrash = item.isTrash, referenceOnly = item.referenceOnly, externalSource = item.externalSource,
                            fromToken = item.id, questReward = addon.GetRaidQuestRewards(item.id),
                        }
                        cache[rewardID] = child
                    end
                    child = FilterCandidate(child, filters, true)
                    if child and detailFilter then
                        local details = ReadItemDetails(child.id)
                        if details and not addon.MatchesDetailFilters(filters.shared, details) then child = nil end
                    end
                    if child and addon.HasStatFilters(filters.shared) then
                        local stats = addon.GetKnownStatFlags(child.id)
                        if stats and not addon.MatchesStatFilters(stats, filters.shared) then child = nil end
                    end
                end
                if child then
                    shown[#shown + 1] = child
                    -- Opens once for the item you jumped to; closing it again sticks.
                    local key = tokenView.Key(item)
                    if focusedItem == rewardID and tokenView.focusOpened[key] ~= rewardID then
                        tokenView.expanded[key] = true
                        tokenView.focusOpened[key] = rewardID
                    end
                end
            end
            if #shown > 0 then
                tokenView.children[item] = shown
                shownTokens[tokenView.GroupKey(item)] = shownTokens[tokenView.GroupKey(item)] or {}
                shownTokens[tokenView.GroupKey(item)][item.id] = true
            end
        end
    end
    local kept = {}
    for _, item in ipairs(items) do
        local key = tokenView.GroupKey(item)
        local underToken = false
        for _, tokenID in ipairs(addon.GetRewardTokens(item.id) or {}) do
            if shownTokens[key] and shownTokens[key][tokenID] then
                underToken = true
                break
            end
        end
        if not underToken then kept[#kept + 1] = item end
    end
    return kept
end

-- Puts the rewards of open tokens right under them.
function tokenView.Expand(elements)
    local children = tokenView.children
    if not children or not next(children) then return elements end
    local out = {}
    for _, element in ipairs(elements) do
        out[#out + 1] = element
        local shown = not element.isHeader and children[element]
        if shown then
            local open = tokenView.expanded[tokenView.Key(element)] == true
            tokenView.info[element] = { count = #shown, open = open }
            if open then
                for _, child in ipairs(shown) do
                    out[#out + 1] = child
                    tokenView.parentOf[child] = element
                end
            end
        end
    end
    return out
end

function tokenView.Toggle(item)
    local key = tokenView.Key(item)
    tokenView.expanded[key] = not tokenView.expanded[key] or nil
end

-- Refresh ---------------------------------------------------------------------------------------

-- The codex view's list: Codex.lua builds the rows; the status line counts recipes.
function codexView.Refresh(retainScroll)
    local codex = addon.codex
    -- A list entry saved before 1.3.0 names an old section: open the one the item is in now.
    local section = focusedItem and codex.SectionOf(activeCollection.key, focusedItem)
    if section and activeSource and section ~= activeSource then
        activeSource = section
        UpdateSidebar(true)
    end
    local search = SearchText()
    local elements, count, focusElement = codex.BuildElements({
        profession = activeCollection.key, section = activeSource, search = search, entries = browseItems,
        destination = DestinationItems(), hideSaved = hideSaved, focusedItem = focusedItem,
    })
    local stripe = false
    for _, element in ipairs(elements) do
        if element.isHeader then
            stripe = false
        elseif not element.isCraftDetail and not element.isCraftCaptions then
            stripes[element] = stripe or nil
            stripe = not stripe
        end
    end
    window.scroll:SetDataProvider(CreateDataProvider(elements), retainScroll)
    -- An item opened from a wish list is scrolled to once.
    if focusElement and codexView.scrolledTo ~= focusedItem and window.scroll.ScrollToElementData then
        pcall(window.scroll.ScrollToElementData, window.scroll, focusElement, ScrollBoxConstants
            and ScrollBoxConstants.AlignCenter, true)
    end
    codexView.scrolledTo = focusedItem
    window.codexHeader:UpdateArrows()
    window.emptyList:Hide()
    local message = (count == 1 and "1 recipe" or (count .. " recipes")) .. SEPARATOR .. activeCollection.name
    if activeSource then message = message .. SEPARATOR .. (codex.SectionName(activeSource) or "") end
    if count == 0 then
        if codex.HasFilters("codex") then
            message = "No recipes match these filters."
        elseif search ~= "" then
            message = "No recipes match your search."
        elseif hideSaved then
            message = "No unsaved recipes in this view."
        else
            message = "No recipes here."
        end
    end
    window.status:SetText(message)
end

-- A gathering page's list: every find with notes on where it is; the status line counts them.
function codexView.RefreshGather(retainScroll)
    local codex = addon.codex
    local key = activeCollection.key
    -- A list entry saved before 1.3.0 names an old section: open the one the item is in now.
    local section = focusedItem and codex.GatherSectionOf(key, focusedItem)
    if section and activeSource and section ~= activeSource then
        activeSource = section
        UpdateSidebar(true)
    end
    local search = SearchText()
    local elements, count, focusElement = codex.BuildGatherElements({
        profession = key, section = activeSource, search = search, entries = browseItems,
        destination = DestinationItems(), hideSaved = hideSaved, focusedItem = focusedItem,
    })
    -- Fishing opens with where to fish: each zone's skill against your own.
    local guide = key == "Fishing" and codex.FishingGuideElement(window.scroll:GetWidth())
    if guide then table.insert(elements, 1, guide) end
    local stripe = false
    for _, element in ipairs(elements) do
        if element.isHeader or element.isGuide then
            stripe = false
        else
            stripes[element] = stripe or nil
            stripe = not stripe
        end
    end
    window.scroll:SetDataProvider(CreateDataProvider(elements), retainScroll)
    if focusElement and codexView.scrolledTo ~= focusedItem and window.scroll.ScrollToElementData then
        pcall(window.scroll.ScrollToElementData, window.scroll, focusElement, ScrollBoxConstants
            and ScrollBoxConstants.AlignCenter, true)
    end
    codexView.scrolledTo = focusedItem
    window.emptyList:Hide()
    local message = codex.GatherNoun(key, count) .. SEPARATOR .. activeCollection.name
    if activeSource then message = message .. SEPARATOR .. (codex.GatherSectionName(key, activeSource) or "") end
    if count == 0 then
        if codex.HasFilters("gather") then
            message = "Nothing here matches these filters."
        elseif search ~= "" then
            message = "Nothing here matches your search."
        elseif hideSaved then
            message = "Everything here is saved."
        else
            message = "Nothing here."
        end
    end
    window.status:SetText(message)
end

-- Which column header the results show: "crafting" on crafting pages and for a search that finds only crafts,
-- "gather" on gathering pages, nil for the item header.
function codexView.HeaderMode()
    if codexView.Active() or (IsGlobalSearch() and codexView.craftsOnly) then return "crafting" end
    if codexView.Gathering() then return "gather" end
end

-- Shows the header the results need, if it isn't showing already.
function codexView.CheckHeader()
    local mode = codexView.HeaderMode()
    if window.codexHeader.mode == mode and window.columnHeader:IsShown() == (mode == nil) then return end
    local width = window:GetWidth() - (window.resultsInset or 0)
    window.codexHeader:Layout(width, mode)
    window.columnHeader:SetShown(mode == nil)
end

-- Back ------------------------------------------------------------------------------------------
-- The pages you came from this session, newest last, each with its search text and place in the list. Every redraw
-- notes the page it shows (windowFit.current), so any way of changing page is remembered.
windowFit.history = {}
windowFit.MAX_HISTORY = 30

function windowFit.CurrentPage()
    local page = { search = window.search:GetText(), focusedItem = focusedItem, crossClassFocus = crossClassFocus }
    if showingList then
        page.view, page.list, page.character, page.name = "list", customListID, viewedCharacter, ActiveListName()
        page.key = "list:" .. tostring(customListID) .. ":" .. tostring(viewedCharacter)
        return page
    end
    if browsingSpec then
        local class = activeSpecClass
        page.view, page.spec, page.class = "spec", activeSpec and activeSpec.key, class and class.token
        page.name = ((class and class.name or "") .. " " .. (activeSpec and activeSpec.name or "")):match("^%s*(.-)%s*$")
        page.place = "spec:" .. tostring(page.class) .. ":" .. tostring(page.spec)
    elseif activeCategory then
        local label = activeCategory.label or activeCategory.name
        page.view, page.category, page.all, page.source = "catalog", activeCategory, allInstances, activeSource
        page.collection = activeCollection and activeCollection.key
        page.name = allInstances and ("All " .. label:lower()) or activeCollection and activeCollection.name or label
        page.place = table.concat({ activeCategory.name, tostring(page.collection), tostring(allInstances),
            tostring(activeSource) }, ":")
    end
    page.key = page.place
    if IsGlobalSearch() then
        page.global, page.key = true, "search"
        page.name = "Search for \"" .. page.search:match("^%s*(.-)%s*$") .. "\""
    end
    return page
end

function windowFit.UpdateBack()
    local shown = windowFit.SettingsShown()
    window.back:SetEnabled(shown or #windowFit.history > 0)
end

function windowFit.RecordPage()
    local page, last, history = windowFit.CurrentPage(), windowFit.current, windowFit.history
    windowFit.current = page
    if last and last.key ~= page.key and not windowFit.goingBack then
        local top = history[#history]
        -- A profession page that opened on the section the item sits in is still the same page.
        local moved = page.focusedItem and page.focusedItem == last.focusedItem and page.category == last.category
            and page.collection == last.collection and not page.global and not last.global
        if last.global and top and top.key == page.key then
            -- The search was cleared: you're back on the page it started from.
            history[#history] = nil
        elseif not moved then
            last.scroll = window.scroll.GetScrollPercentage and window.scroll:GetScrollPercentage() or nil
            history[#history + 1] = last
            if #history > windowFit.MAX_HISTORY then table.remove(history, 1) end
        end
    end
    windowFit.UpdateBack()
end

Refresh = function(retainScroll)
    windowFit.RecordPage()
    UpdateListTab()
    if codexView.Active() then
        codexView.Refresh(retainScroll)
        codexView.CheckHeader()
        return
    end
    if codexView.Gathering() then
        codexView.RefreshGather(retainScroll)
        codexView.CheckHeader()
        return
    end
    tokenView.children = {}
    tokenView.parentOf = setmetatable({}, { __mode = "k" })
    tokenView.info = setmetatable({}, { __mode = "k" })

    local search = SearchText()
    local searchID = search:match("^%d+$") and tonumber(search)
    local statQuery = search:match("^stat:%s*(.-)%s*$")
    if statQuery then statQuery = addon.GetTagCode(statQuery) or statQuery:upper() end
    local tagQuery = search:match("^tag:%s*(.-)%s*$")
    if tagQuery then tagQuery = addon.GetTagCode(tagQuery) or tagQuery:upper() end
    local filters = ViewFilters()
    local gearView = filters.gearView
    local sort = CurrentSort()
    local statFilter = addon.HasStatFilters(filters.shared)
    local needsStats = statFilter or gearView
    local detailFilter = addon.HasDetailFilters(filters.shared)
    local needsMetadata = NeedsItemMetadata(sort.key, search, searchID, needsStats, detailFilter)
    local entries = CurrentItems()
    local items, waiting, statBudget, statsRemaining = {}, 0, 24, false
    local buckets = {}
    local acquired = 0
    for _, entry in ipairs(entries) do
        if showingList and entry.acquired == true then acquired = acquired + 1 end
        local item = (not searchID or entry.id == searchID)
            and FilterCandidate(entry, filters, true)
        if item then
            local details = ReadItemDetails(item.id)
            local eligible = true
            if gearView then
                eligible = GearQualityMatches(item, details, filters, detailFilter)
            elseif detailFilter then
                eligible = details and addon.MatchesDetailFilters(filters.shared, details)
            end
            local matches = eligible and not statQuery and not tagQuery and MatchesQuery(item, details, search, searchID)
            local checkNotes = eligible and not matches and search ~= "" and not searchID and details
                and addon.GetInventoryInfo(item.id).slots ~= nil
            if matches or checkNotes then
                local readStats = needsStats or checkNotes
                local stats = readStats and addon.GetItemStatFlags(item.id, false)
                if readStats and not stats and details then
                    if statBudget > 0 then
                        stats = addon.GetItemStatFlags(item.id, true)
                        statBudget = statBudget - 1
                    else
                        -- The rest are read between frames by StartStatWarmup.
                        statsRemaining = true
                        QueueStatRead(item.id)
                    end
                end
                local noteMatches
                if stats and checkNotes then
                    if statQuery then
                        noteMatches = addon.TagMatchesCode(addon.GetTopStatTag(item.id), statQuery)
                    elseif tagQuery then
                        noteMatches = MatchesTags(item, search, tagQuery)
                    else
                        noteMatches = Includes(NoteText(item), search) or MatchesTags(item, search)
                    end
                end
                local statsMatch = not statFilter or (stats and addon.MatchesStatFilters(stats, filters.shared))
                    or tokenView.MatchesStats(item.id, filters.shared)
                if focusedItem == item.id or statsMatch then
                    if not gearView then
                        if matches or noteMatches then items[#items + 1] = item end
                    elseif stats then
                        local inventory = addon.GetInventoryInfo(item.id)
                        local score, category, hand = addon.GetGearRecommendation(item, inventory, stats, details,
                            filters.classToken, filters.spec)
                        -- An earlier guide stage leaves out later raids' gear, unless the guide itself picks it.
                        if score and category ~= "curated" and addon.IsBeyondStage(item) then
                            score = nil
                        end
                        local slotKey = inventory.slot and inventory.slot.key
                        local handSection = filters.handSections and (slotKey == "mainhand" or slotKey == "offhand")
                        -- A weapon the guide picks for both hands (Death's Sting for Backstab Rogues) is listed under
                        -- each: the second row stands for it in its other hand.
                        local also = handSection and score and (matches or noteMatches)
                            and addon.GetAlsoHand(item.id, filters.classToken, filters.spec and filters.spec.bisRole)
                        if also then
                            local alsoSlot = also == "off" and "offhand" or "mainhand"
                            local alsoScore = addon.GetGearRecommendation(item, inventory, stats, details,
                                filters.classToken, filters.spec, also)
                            local slots = filters.shared.slots
                            if alsoScore and (not next(slots) or slots[alsoSlot]) then
                                if not buckets[alsoSlot] then buckets[alsoSlot] = {} end
                                table.insert(buckets[alsoSlot], { item = setmetatable({ handView = also },
                                    { __index = item }), score = alsoScore, category = "curated",
                                    section = also == "off" and 2 or 1 })
                            end
                        end
                        if handSection then
                            -- Fury and Rogue one-handers go to the hand they're ranked for, with picks for each
                            -- hand. A slot button for the other hand leaves them out.
                            slotKey = hand == "off" and "offhand" or hand == "main" and "mainhand" or slotKey
                            local slots = filters.shared.slots
                            if next(slots) and not slots[slotKey] then score = nil end
                        end
                        if score and (matches or noteMatches) then
                            -- Other specs that dual wield (Hunters) rank all their one-handers together, with picks
                            -- for both hands.
                            if filters.splitWeapons and inventory.equipLoc == "INVTYPE_2HWEAPON" then
                                slotKey = "twohand"
                            elseif not handSection and filters.dualWield and (slotKey == "mainhand" or slotKey == "offhand") then
                                slotKey = "hands"
                            end
                            if not buckets[slotKey] then buckets[slotKey] = { bothHands = slotKey == "hands" } end
                            local bucket = buckets[slotKey]
                            bucket[#bucket + 1] = { item = item, score = score, category = category,
                                section = handSection and (slotKey == "offhand" and 2 or 1) or nil }
                        end
                    end
                end
            end
            if needsMetadata and not details and (not requested[item.id] or requested[item.id] == "pending") then
                waiting = waiting + 1
            end
        end
    end
    if gearView then items = BuildShortlist(buckets) end
    -- Sort values are worked out once per item, including the tie-breakers, never inside the comparison.
    local sortValues, sourceKeys = {}, {}
    for _, item in ipairs(items) do sortValues[item] = SortValue(item, sort.key) end
    local function SourceKey(item)
        if not sourceKeys[item] then sourceKeys[item] = SortValue(item, "source") end
        return sourceKeys[item]
    end
    table.sort(items, function(a, b)
        local aValue, bValue = sortValues[a], sortValues[b]
        if aValue ~= bValue then
            if aValue == nil then return false end
            if bValue == nil then return true end
            if sort.ascending then return aValue < bValue end
            return aValue > bValue
        end
        if a.id ~= b.id then return a.id < b.id end
        return SourceKey(a) < SourceKey(b)
    end)
    -- Tokens list their rewards under them; a reward sitting under its token leaves the main list.
    if not showingList and not gearView then items = tokenView.Nest(items, filters, detailFilter) end
    local itemCount = #items
    local elements = items
    if showingList then
        local listFilters = GetListFilters()
        elements = addon.GroupWishList(items, addon.GetListView(), { showEquipped = not viewedCharacter and not customListID,
            acquiredHidden = listFilters.progress == "needed" })
    elseif IsGroupedCollection() then
        elements = GroupBySource(items)
    elseif IsGlobalSearch() and not gearView then
        -- Crafted items and recipes become crafting rows under their own heading, after the items.
        local crafts
        elements, crafts, itemCount = addon.codex.AppendSearchResults({}, items, entries, search)
        codexView.craftCount = crafts
        codexView.craftsOnly = crafts > 0 and itemCount == 0
    elseif ShowsCatalog() and activeSource and #items > 0 then
        -- A single boss keeps its name above the drops, so the list of bosses needn't be checked.
        for _, source in ipairs(browseSources) do
            if source.index == activeSource then
                local side = addon.GetSourceSideName(activeCollection.key, source.name)
                elements = { { isHeader = true, title = source.name, count = #items,
                    subtitle = activeCollection.name .. (side and (SEPARATOR .. side) or "") } }
                addon.AppendBossItems(elements, items)
                break
            end
        end
    end
    if gearView and filters.splitWeapons then
        elements = addon.SplitWeaponSections(items)
    elseif gearView and filters.handSections then
        elements = addon.SplitWeaponSections(items, "hands", function(item)
            local pick = recommendations[item]
            return pick and pick.section
        end)
    end
    -- Catalog lists that aren't grouped by boss still keep gear and other drops apart.
    if elements == items and not showingList and not IsSpecView() and not IsGlobalSearch() then
        elements = addon.AppendGearThenOther({}, items, ShowsCatalog() and "drops" or "list")
    end
    if not showingList and not gearView then elements = tokenView.Expand(elements) end
    -- A faction page opens with how to earn its reputation.
    local repKey = not gearView and codexView.RepPage()
    if repKey then
        local withGuide = { addon.reputation.GuideElement(repKey, window.scroll:GetWidth()) }
        for _, element in ipairs(elements) do withGuide[#withGuide + 1] = element end
        elements = withGuide
    end
    if windowFit.MeasureNames(elements) then windowFit.LayoutResults() end
    local stripe = false
    for _, element in ipairs(elements) do
        if element.isHeader or element.isGuide then
            stripe = false
        elseif not element.isCraftDetail and not element.isCraftCaptions then
            stripes[element] = stripe or nil
            stripe = not stripe
        end
    end
    window.scroll:SetDataProvider(CreateDataProvider(elements), retainScroll)
    StartStatWarmup()

    for _, column in ipairs(columns) do
        local button = window.headers[column.key]
        local field = gearView and column.key == "notes" and RECOMMENDATION_SORT_KEY or column.key
        button:SetSortArrow(sort.key == field and (sort.ascending and "up" or "down") or nil)
    end
    window.resetSort:SetShown(sort.key ~= DefaultSortKey() or sort.ascending)

    local total
    if showingList then
        local profile = ViewedProfile() or ActiveCustomList()
        total = ListCounts(profile and profile.items or wishList, profile)
        UpdateListHeader(total, acquired)
    end

    local readIndex = ActiveIndex()
    local progress = readIndex and select(2, readIndex())
    local message = itemCount == 1 and "1 item" or (itemCount .. " items")
    -- Search everywhere also counts its crafts.
    local crafts = IsGlobalSearch() and codexView.craftCount or 0
    if crafts > 0 then
        local craftText = crafts == 1 and "1 craft" or (crafts .. " crafts")
        message = itemCount > 0 and (message .. SEPARATOR .. craftText) or craftText
    end
    -- An empty list of your own gets a button to By Class & Spec.
    window.emptyList:SetShown(showingList and #entries == 0 and not viewedCharacter and not customListID)
    if showingList then
        if total ~= itemCount then message = ("%d of %d items"):format(itemCount, total) end
        message = message .. SEPARATOR .. acquired .. " acquired"
        if #entries == 0 then
            message = viewedCharacter and "This character has an empty wish list."
                or "Click + while browsing to save an item here."
        end
    elseif IsGroupedCollection() then
        message = message .. SEPARATOR .. activeCollection.name .. SEPARATOR .. AllSourcesLabel()
    elseif not gearView and not filters.global and activeCollection and activeSource and not allInstances then
        for _, source in ipairs(browseSources) do
            if source.index == activeSource then message = message .. SEPARATOR .. activeCollection.name .. SEPARATOR .. source.name end
        end
    end
    if (gearView or filters.global) and not (progress and progress.done) then
        message = message .. SEPARATOR .. "Getting gear ready\226\128\166"
    elseif (gearView or filters.global) and progress.catalogs == 0 and progress.firstIssue then
        message = itemCount > 0 and (message .. SEPARATOR .. progress.firstIssue) or progress.firstIssue
    elseif not showingList and not gearView and not filters.global and window.lootError then
        message = itemCount > 0 and (message .. SEPARATOR .. window.lootError) or window.lootError
    elseif waiting > 0 then
        message = message .. SEPARATOR .. "Loading item data (" .. waiting .. ")"
    elseif statsRemaining then
        message = message .. SEPARATOR .. "Checking gear stats"
    elseif itemCount == 0 and crafts == 0 and not showingList then
        if addon.HasBrowserFilters(filters.shared) then
            message = "No items match these filters."
        elseif search ~= "" then
            message = "No items match your search."
        elseif hideSaved and windowFit.hideAcquired then
            message = "Every item in this view is saved or already yours."
        elseif windowFit.hideAcquired then
            message = "You already have every item in this view."
        elseif hideSaved then
            message = "No unsaved items in this view."
        elseif filters.spec then
            message = "No matching gear found for " .. filters.spec.title .. "."
        else
            message = "No items are available in this catalog."
        end
    elseif gearView then
        message = message .. SEPARATOR .. "up to " .. PicksPerSlot() .. " recommendations per slot"
    end
    if (gearView or filters.global) and progress and progress.done and progress.catalogs > 0 and progress.failures > 0 then
        message = message .. SEPARATOR .. progress.failures .. " catalogs unavailable"
    end
    window.status:SetText(message)
    codexView.CheckHeader()
end

-- Sidebar ---------------------------------------------------------------------------------------

-- Shorter sidebar names for instances whose full names don't fit. The tooltip shows the full name.
local sidebarNames = { ["The Temple of Atal'Hakkar"] = "Sunken Temple",
    ["Stranglethorn Fishing Extravaganza"] = "Fishing Extravaganza",
    -- Sections, which are indented.
    ["Spikes, chains & spurs"] = "Spikes, chains, spurs", ["Two-hand weapon enchants"] = "Two-hand enchants",
    ["Epic one-hand weapons"] = "Epic one-hand", ["Epic two-hand weapons"] = "Epic two-hand",
    ["Epic ranged and shields"] = "Epic ranged, shields", ["Epic rings, necks, trinkets"] = "Epic accessories",
    ["Zandalar shoulder enchants"] = "Zandalar shoulders", ["Naxxramas shoulder enchants"] = "Naxxramas shoulders",
    ["Lesser arcanum librams"] = "Lesser arcanums", ["Enchanting and herb bags"] = "Profession bags",
    ["Gaily Wrapped Present"] = "Wrapped Present", ["Smokywood Pastures Special Gift"] = "Special Gift",
    ["Lunar Festival Fireworks Pack"] = "Fireworks Pack" }

local function SidebarName(name)
    return sidebarNames[name] or name:gsub("^Scarlet Monastery %- ", "SM: ")
end

-- Rows with sections under them (a profession, a collection, a class) open on a click and fold away on the next.
-- Folded rows by key, for this session; the page you leave open is saved folded or not (SaveBrowserPage).
windowFit.folded = {}

local function LevelText(collection)
    local low = collection.startLevel or collection.minLevel
    local high = collection.maxLevel
    if low and high then return low .. "\226\128\147" .. high end
end

local function IsNearLevel(collection, level)
    local low = collection.startLevel or collection.minLevel
    return low and collection.maxLevel and level >= low and level <= collection.maxLevel
end

local function SelectCollection(collection)
    activeCollection, activeSource, allInstances = collection, nil, false
    ClearFocusedItem()
    LoadCollectionItems()
    UpdateView()
end

local function SelectAllInstances()
    allInstances, activeCollection, activeSource = true, nil, nil
    ClearFocusedItem()
    LoadCollectionItems()
    UpdateView()
end

local function SelectSource(index)
    activeSource = index
    ClearFocusedItem()
    UpdateView()
end

local function SelectSpecClass(class)
    activeSpecClass = class
    -- Your own class opens on your own spec; other classes remember the spec last picked.
    activeSpec = specByClass[class.token] or OwnSpec(class.token, addon.GetPreferences()) or class.specs[1]
end

local function SidebarEntries()
    local entries = {}
    local function Add(entry)
        entry.level = entry.level or 1
        entries[#entries + 1] = entry
    end

    if showingList then
        local ownTotal, ownAcquired = ListCounts(wishList)
        Add({ label = "Character", group = true })
        Add({ label = CharacterListName(), right = ownAcquired .. "/" .. ownTotal,
            selected = not viewedCharacter and not customListID, onClick = function() SwitchList() end })
        local customLists = addon.GetCustomLists()
        if #customLists > 0 then Add({ label = "Custom lists", group = true }) end
        for _, list in ipairs(customLists) do
            local total, acquired = ListCounts(list.items, true)
            Add({ label = list.name, right = acquired .. "/" .. total, selected = customListID == list.id,
                onClick = function() SwitchList(list.id) end })
        end
        local alts = {}
        for key, profile in pairs(GetRoster()) do
            if key ~= currentCharacter and type(profile) == "table" and type(profile.name) == "string"
                and type(profile.items) == "table" and next(profile.items) then
                alts[#alts + 1] = { key = key, profile = profile }
            end
        end
        table.sort(alts, function(a, b) return a.profile.name < b.profile.name end)
        if #alts > 0 then Add({ label = "Alts" .. SEPARATOR .. "view only", group = true }) end
        for _, alt in ipairs(alts) do
            local total, acquired = ListCounts(alt.profile.items, true)
            Add({ label = alt.profile.name, right = acquired .. "/" .. total, classToken = SavedClassToken(alt.profile),
                tooltip = alt.profile.realm, selected = viewedCharacter == alt.key,
                onClick = function() SwitchList(nil, alt.key) end })
        end
        return entries
    end

    if IsSpecView() then
        for _, class in ipairs(addon.GetSpecClasses()) do
            local foldKey, picked = "class:" .. class.token, activeSpecClass == class
            local open = picked and not windowFit.folded[foldKey]
            Add({ label = class.name, classToken = class.token, open = open, selected = picked and not open,
                fold = open and "open" or "closed",
                -- Folded, the row names the spec you're looking at.
                right = picked and not open and #class.specs > 1 and activeSpec and activeSpec.name or nil,
                onClick = function()
                    if activeSpecClass == class then return windowFit.ToggleFold(foldKey) end
                    windowFit.folded[foldKey] = nil
                    SelectSpecClass(class)
                    ClearFocusedItem()
                    UpdateSidebar(true)
                    ChangeFilters()
                    windowFit.ShowSections()
                end })
            if open then
                for _, spec in ipairs(class.specs) do
                    Add({ label = spec.name, level = 2, selected = activeSpec == spec, onClick = function()
                        activeSpec = spec
                        specByClass[class.token] = spec
                        -- A spec of your own class is also your spec for BiS badges on the Browse tabs.
                        local _, playerClass = UnitClass("player")
                        if spec.classToken == playerClass then
                            local preferences = addon.GetPreferences()
                            preferences.slotSpecKey, preferences.pveRole = spec.key, spec.bisRole
                            preferences.specPickedByHand = true
                            addon.RegisterCurrentCharacter()
                        end
                        ClearFocusedItem()
                        UpdateSidebar(true)
                        ChangeFilters()
                    end })
                end
            end
        end
        return entries
    end

    -- Browse catalogs: instances or catalogs. The open one's bosses or sources are in the right-hand panel, or listed
    -- under it here for professions and Collections.
    local instance = activeCategory.kind ~= nil
    if instance and collections and #collections > 0 then
        Add({ label = activeCategory.allLabel or ("All " .. activeCategory.name), selected = allInstances,
            onClick = SelectAllInstances })
    end
    local function AddCollection(collection)
        local label = SidebarName(collection.name)
        local active = not allInstances and activeCollection == collection
        -- A profession in the crafting codex or with gathering notes lists its sections under it, and shows your skill.
        local codex = addon.codex
        local crafting = activeCategory.name == "Crafting"
        local gathering = crafting and codex.IsGathering(collection.key)
        local codexSections = crafting and (gathering or codex.IsProfession(collection.key))
        local skill = codexSections and codex.PlayerSkill(collection.key)
        -- A collection with more than one section lists them the same way.
        local folds = codexSections or (addon.collections.PageKind(activeCategory, collection) ~= nil
            and #collection.raw.sources > 1)
        local open = active and folds and not windowFit.folded[collection.key]
        -- A faction shows your standing with it.
        local standing, standingTip = addon.reputation.SidebarText(collection.key)
        -- Quest catalogs carry their level range in the name already.
        Add({ label = label, right = skill and tostring(skill) or standing
                or (not activeCategory.byLevel and LevelText(collection) or nil),
            tooltip = skill and ("Your " .. collection.name .. " skill: " .. skill) or standingTip
                or (label ~= collection.name and collection.name or nil),
            selected = active and not open, open = open, fold = folds and (open and "open" or "closed") or nil,
            onClick = function()
                if activeCollection == collection and not allInstances then
                    if folds then windowFit.ToggleFold(collection.key) elseif activeSource then SelectSource(nil) end
                    return
                end
                windowFit.folded[collection.key] = nil
                SelectCollection(collection)
                windowFit.ShowSections()
            end })
        if open and not codexSections then
            for _, entry in ipairs(windowFit.SourceEntries()) do
                -- "Lord Blackwood (Scholomance)" drops the place here; the page and the tooltip have it.
                local name = entry.label
                entry.label, entry.level = SidebarName(name):gsub(" %b()$", ""), 2
                if entry.label ~= name then entry.tooltip = name end
                Add(entry)
            end
        elseif open then
            -- Gathering pages list their finds first (all, then by section); Mining's smelting recipes follow.
            local total = 0
            local sections = gathering and codex.GatherSections(collection.key) or codex.Sections(collection.key)
            for _, section in ipairs(sections) do total = total + section.count end
            Add({ label = gathering and ("All " .. codex.GatherNoun(collection.key)) or "All recipes", level = 2,
                right = tostring(total), selected = activeSource == nil, onClick = function()
                    if activeSource then SelectSource(nil) end
                end })
            if gathering then
                for _, section in ipairs(sections) do
                    Add({ label = SidebarName(section.name), level = 2, right = tostring(section.count),
                        selected = activeSource == section.index,
                        onClick = function() if activeSource ~= section.index then SelectSource(section.index) end end })
                end
            end
            for _, section in ipairs(codex.IsProfession(collection.key) and codex.Sections(collection.key) or {}) do
                local label = SidebarName(section.name)
                Add({ label = label, level = 2, right = tostring(section.count), selected = activeSource == section.index,
                    tooltip = label ~= section.name and section.name or nil,
                    onClick = function() if activeSource ~= section.index then SelectSource(section.index) end end })
            end
        end
    end
    local list = collections or {}
    if activeCategory.kind == "dungeons" or activeCategory.byLevel then
        local level = UnitLevel("player") or 1
        local near, other = {}, {}
        for _, collection in ipairs(list) do
            if IsNearLevel(collection, level) then near[#near + 1] = collection else other[#other + 1] = collection end
        end
        if #near > 0 then
            Add({ label = "Near your level" .. SEPARATOR .. level, group = true })
            for _, collection in ipairs(near) do AddCollection(collection) end
            Add({ label = activeCategory.otherLabel or "Other dungeons", group = true })
        end
        for _, collection in ipairs(other) do AddCollection(collection) end
    elseif activeCategory.name == "Crafting" then
        -- Professions: the crafting ones first, then the gathering ones (Mining, Herbalism, Skinning, Fishing).
        local crafts, gathers = {}, {}
        for _, collection in ipairs(list) do
            local gather = collection.key == "Fishing" or addon.codex.IsGathering(collection.key)
            table.insert(gather and gathers or crafts, collection)
        end
        if #crafts > 0 then Add({ label = "Crafting", group = true }) end
        for _, collection in ipairs(crafts) do AddCollection(collection) end
        local order = { Mining = 1, Herbalism = 2, Skinning = 3, Fishing = 4 }
        table.sort(gathers, function(a, b) return (order[a.key] or 9) < (order[b.key] or 9) end)
        if #gathers > 0 then Add({ label = "Gathering", group = true }) end
        for _, collection in ipairs(gathers) do AddCollection(collection) end
    elseif activeCategory.groups then
        -- Collections: one header per group, catalogs in the group's order; anything not in a group comes last.
        local byKey, placed = {}, {}
        for _, collection in ipairs(list) do byKey[collection.key] = collection end
        for _, group in ipairs(activeCategory.groups) do
            local header = false
            for _, key in ipairs(group.keys) do
                local collection = byKey[key]
                if collection then
                    if not header then Add({ label = group.label, group = true }) header = true end
                    AddCollection(collection)
                    placed[collection] = true
                end
            end
        end
        local other = false
        for _, collection in ipairs(list) do
            if not placed[collection] then
                if not other then Add({ label = "Other", group = true }) other = true end
                AddCollection(collection)
            end
        end
    else
        for _, collection in ipairs(list) do AddCollection(collection) end
    end
    return entries
end

-- Group headers are taller than the rows under them.
function windowFit.SidebarExtent(_, entry)
    return entry.group and LAYOUT.SIDEBAR_HEADER_HEIGHT or LAYOUT.SIDEBAR_ROW_HEIGHT
end

local function InitSidebarRow(button, entry)
    if not button.label then
        button.glow = button:CreateTexture(nil, "BACKGROUND")
        button.glow:SetAllPoints()
        theme.SetColor(button.glow, colors.glow)
        button.bar = button:CreateTexture(nil, "ARTWORK")
        button.bar:SetPoint("TOPLEFT")
        button.bar:SetPoint("BOTTOMLEFT")
        button.bar:SetWidth(3)
        theme.SetColor(button.bar, colors.accent)
        local highlight = button:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        theme.SetColor(highlight, colors.highlight)
        button.highlight = highlight
        button.right = theme.Label(button, "Small", colors.secondary)
        button.right:SetPoint("RIGHT", -8, 0)
        button.label = theme.Label(button, "Body")
        button.label:SetPoint("RIGHT", button.right, "LEFT", -6, 0)
        -- Group headers: a larger name on a band over a rule, with a little room above it.
        button.band = theme.Fill(button, colors.sidebarBand, "BACKGROUND", 1)
        button.band:ClearAllPoints()
        button.band:SetPoint("TOPLEFT", 0, -LAYOUT.SIDEBAR_HEADER_GAP)
        button.band:SetPoint("BOTTOMRIGHT")
        button.rule = theme.Divider(button)
        theme.SetColor(button.rule, colors.sidebarRule)
        button.rule:SetPoint("BOTTOMLEFT")
        button.rule:SetPoint("BOTTOMRIGHT")
        button.rule:SetHeight(1)
        button.toggle = button:CreateTexture(nil, "ARTWORK")
        button.toggle:SetSize(12, 12)
        button.toggle:SetPoint("LEFT", 8, 0)
        button.number = theme.Label(button, "Small", colors.numeral)
        button.number:SetPoint("LEFT", 10, 0)
        button.label:SetJustifyH("LEFT")
        button.label:SetMaxLines(1)
        button:SetScript("OnClick", function(self)
            if self.entry.onClick then self.entry.onClick() end
        end)
        button:SetScript("OnEnter", function(self)
            local truncated = self.label.IsTruncated and self.label:IsTruncated()
            if not truncated and not self.entry.tooltip then return end
            OwnTooltip(self)
            GameTooltip:SetText(self.entry.label)
            if self.entry.tooltip then GameTooltip:AddLine(self.entry.tooltip, 1, 1, 1) end
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)
        button:SetScript("OnHide", function(self) if tooltipOwner == self then HideTooltip() end end)
    end
    button.entry = entry
    button:SetHeight(windowFit.SidebarExtent(nil, entry))
    button.band:SetShown(entry.group == true)
    button.rule:SetShown(entry.group == true)
    -- Rows that fold have a plus or minus before the name. The other rows of such a list keep its room (entry.indent).
    button.toggle:SetShown(entry.fold ~= nil)
    if entry.fold then
        button.toggle:SetTexture(entry.fold == "open" and "Interface\\Buttons\\UI-MinusButton-Up"
            or "Interface\\Buttons\\UI-PlusButton-Up")
    end
    local indent = entry.indent or (entry.number and 40) or (entry.level == 2 and 28) or 10
    button.number:SetText(entry.number or "")
    -- A header's name sits in the middle of its band.
    local drop = entry.group and -LAYOUT.SIDEBAR_HEADER_GAP / 2 or 0
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", indent, drop)
    button.label:SetPoint("RIGHT", button.right, "LEFT", -6, drop)
    button.label:SetFontObject(theme.fonts[entry.group and "Heading" or "Body"])
    button.label:SetText(entry.label)
    button.right:SetText(entry.right or "")
    button.glow:SetShown(entry.selected == true)
    button.bar:SetShown(entry.selected == true)
    button.highlight:SetShown(not entry.group)
    button:SetEnabled(not entry.group)
    if entry.group then
        theme.SetTextColor(button.label, colors.sidebarHeading)
    elseif entry.selected or entry.open then
        theme.SetTextColor(button.label, colors.accent)
    elseif entry.classToken then
        button.label:SetTextColor(theme.ClassColor(entry.classToken))
    else
        theme.SetTextColor(button.label, colors.text)
    end
end

local sidebarTitles = { dungeons = "Dungeons", raids = "Raids" }

-- The bosses or sources of the open catalog, "All" first, as rows for the right-hand panel or the sidebar.
function windowFit.SourceEntries()
    local entries = { { label = AllSourcesLabel(), level = 1, selected = activeSource == nil,
        onClick = function() if activeSource then SelectSource(nil) end end } }
    -- Bosses are numbered like chapters (I, II, III...) in dungeons and raids; trash and other sources aren't.
    -- Trash comes after the last boss; anything listed after it (such as tier sets) isn't a boss either.
    local afterTrash, trashSeen = {}, false
    for _, source in ipairs(browseSources) do
        trashSeen = trashSeen or source.isTrash == true
        afterTrash[source] = trashSeen
    end
    -- Class equippable only: a quest or other page that holds only another class's gear (Aquatic Form for a
    -- Warrior) isn't listed. Bosses always are, so their numerals stay put, and so is the page you're on.
    -- A page that belongs to one class (Class quests) is listed only for that class.
    local classPages, pageClass
    if ClassGearOnly() and not activeCategory.kind then
        local viewSpec = viewAs.OtherClass() and viewAs.Spec()
        local classToken = viewSpec and viewSpec.classToken or select(2, UnitClass("player"))
        pageClass = classToken
        local classBit = addon.classBits[classToken]
        classPages = {}
        for _, item in ipairs(browseItems) do
            if not classPages[item.sourceIndex] then
                local restriction = addon.GetClassRestriction(item.id)
                classPages[item.sourceIndex] = item.id == focusedItem or (addon.IsSetVisible(item, classToken)
                    and not (restriction and classBit and bit.band(restriction, classBit) == 0))
            end
        end
    end
    local widest = 0
    local function AddSources(sources)
        local chapter = 0
        for _, source in ipairs(sources) do
            local ownPage = not (pageClass and source.classToken and source.classToken ~= pageClass)
            if not classPages or (classPages[source.index] and ownPage) or source.index == activeSource then
                local number
                -- Shared loot pools, chests, set lists and the like sit among the bosses in a few instances; they get
                -- no numeral (Chest of The Seven, Knot Thimblejack's Cache, the Dark Coffer, Gordok Tribute, Defias
                -- Gunpowder).
                local lower = source.name:lower()
                local extra = lower:find("sets$") or lower:find("shared") or lower:find("chest") or lower:find("cache")
                    or lower:find("coffer") or lower:find("tribute") or lower:find("gunpowder")
                if activeCategory.kind and not afterTrash[source] and not extra then
                    chapter = chapter + 1
                    number = theme.ChapterNumber(chapter)
                    widest = math.max(widest, theme.MeasureText(theme.fonts.Small, number))
                end
                entries[#entries + 1] = { label = source.name, level = 1, selected = activeSource == source.index,
                    number = number, classToken = source.classToken,
                    onClick = function() if activeSource ~= source.index then SelectSource(source.index) end end }
            end
        end
    end
    -- Stratholme lists its Live and Undead sides apart, each numbered from I.
    local sides = addon.GetSourceSides(activeCollection.key, browseSources)
    if sides then
        for _, side in ipairs(sides) do
            entries[#entries + 1] = { label = side.name, group = true, level = 1 }
            AddSources(side.sources)
        end
    else
        AddSources(browseSources)
    end
    -- Names start just after the widest numeral (XXVIII is wider than XX), lined up on every row.
    local indent = math.max(40, 10 + widest + 8)
    for _, entry in ipairs(entries) do
        if entry.number then entry.indent = indent end
    end
    return entries
end

local function UpdateSourcePanel()
    local panel = window.sourcePanel
    panel.title:SetText(activeCategory.kind and "Bosses" or activeCategory.sourceTitle or "Sources")
    panel.scroll:SetDataProvider(CreateDataProvider(windowFit.SourceEntries()), panel.collection == activeCollection)
    panel.collection = activeCollection
end

UpdateSidebar = function(retainScroll)
    local panel = window.sidebar
    local title
    if showingList then
        title = "Lists"
    elseif IsSpecView() then
        title = "Classes & Specs"
    else
        title = sidebarTitles[activeCategory.kind] or activeCategory.label or activeCategory.name
    end
    panel.title:SetText(title)
    panel.newList:SetShown(showingList)
    local entries = SidebarEntries()
    -- In a list with rows that fold, names line up after the plus or minus, and sections sit further in.
    local folds = false
    for _, entry in ipairs(entries) do folds = folds or entry.fold ~= nil end
    if folds then
        for _, entry in ipairs(entries) do
            if not entry.group then entry.indent = entry.level == 2 and 36 or 25 end
        end
    end
    panel.entries = entries
    -- Keep the scroll position while the sidebar shows the same list, so picking an entry near the bottom
    -- doesn't jump back to the top. A different tab starts at the top.
    local context = showingList and "list" or IsSpecView() and "spec"
        or ("catalog:" .. tostring(activeCategory and activeCategory.name))
    local opened = not retainScroll and panel.context ~= context
    panel.scroll:SetDataProvider(CreateDataProvider(entries), not opened)
    panel.context = context
    if opened then windowFit.ShowSections() end
    panel.empty:SetShown(#entries == 0)
    panel.empty:SetText(showingList and "No lists yet." or "Nothing to browse here.")
end

-- Dialogs ---------------------------------------------------------------------------------------

OpenNoteEditor = function(item)
    if not showingList or viewedCharacter or DestinationItems()[item.id] ~= item
        or not addon.GetInventoryInfo(item.id).slots then return end
    HideTooltip()
    addon.CloseCustomListNameDialog()
    if confirmDialog then confirmDialog:Hide() end
    if exportDialog then exportDialog:Hide() end
    if not noteEditor then
        local editor = theme.CreateDialog(window, "Edit note", 520, 150)
        noteEditor = editor
        editor.itemName = theme.Label(editor, "Item", colors.text)
        editor.itemName:SetPoint("TOPLEFT", 16, -44)
        local input = theme.CreateInput(editor, 488, 240)
        input:SetPoint("TOPLEFT", 16, -68)
        editor.input = input
        local function Save(clear)
            if noteEntry and showingList and not viewedCharacter and DestinationItems()[noteEntry.id] == noteEntry then
                local text = input:GetText():match("^%s*(.-)%s*$")
                noteEntry.note = (not clear and text ~= "") and text or nil
                editor:Hide()
                Refresh(true)
            end
        end
        input:SetScript("OnEnterPressed", function() Save(false) end)
        input:SetScript("OnEscapePressed", function() editor:Hide() end)
        editor:SetScript("OnHide", function()
            noteEntry = nil
            input:ClearFocus()
        end)
        local clear = theme.CreateButton(editor, "Clear custom note", 140, 24)
        clear:SetPoint("BOTTOMLEFT", 16, 14)
        clear:SetScript("OnClick", function() Save(true) end)
        local save = theme.CreateButton(editor, "Save", 80, 24)
        save:SetPoint("BOTTOMRIGHT", -16, 14)
        save:SetScript("OnClick", function() Save(false) end)
        local cancel = theme.CreateButton(editor, "Cancel", 80, 24)
        cancel:SetPoint("RIGHT", save, "LEFT", -8, 0)
        cancel:SetScript("OnClick", function() editor:Hide() end)
    end
    local details = ReadItemDetails(item.id)
    noteEntry = item
    noteEditor.itemName:SetText(details and details.name or "Loading\226\128\166")
    noteEditor.itemName:SetTextColor(theme.QualityTextColor(details and details.quality, true))
    noteEditor.input:SetText(type(item.note) == "string" and item.note or "")
    noteEditor:Show()
    noteEditor.input:SetFocus()
    noteEditor.input:HighlightText()
end

-- Plain text the player can copy with Ctrl+C: one line per item with its source and a Wowhead link.
local function BuildExportText()
    local profile = ViewedProfile() or ActiveCustomList()
    local list = profile and profile.items or wishList
    local rows = {}
    for id, entry in pairs(list) do
        if IsListedForProfile(id, entry, profile) then rows[#rows + 1] = entry end
    end
    table.sort(rows, function(a, b)
        local aName = ReadItemDetails(a.id) and ReadItemDetails(a.id).sortName or ""
        local bName = ReadItemDetails(b.id) and ReadItemDetails(b.id).sortName or ""
        if aName ~= bName then return aName < bName end
        return a.id < b.id
    end)
    local missing = false
    local lines = { "Lootique" .. SEPARATOR .. ActiveListName() }
    for _, entry in ipairs(rows) do
        local details = ReadItemDetails(entry.id)
        if not details then
            RequestItem(entry.id)
            missing = missing or requested[entry.id] == "pending"
        end
        local name = details and details.name or ("Item " .. entry.id)
        local origin = addon.collections.Origin(entry)
        local source, place = entry.source, CollectionName(entry)
        if origin then source, place = origin.source, origin.place end
        if place ~= "" then source = source .. ", " .. place end
        lines[#lines + 1] = ("[%s] %s - %s - https://www.wowhead.com/classic/item=%d"):format(
            entry.acquired and "x" or " ", name, source, entry.id)
        if type(entry.note) == "string" and entry.note ~= "" then lines[#lines + 1] = "    " .. entry.note end
    end
    return table.concat(lines, "\n"), missing
end

-- Fills the export box. Items the client hasn't loaded yet show their number until their names arrive, when the
-- item event below runs this again.
function windowFit.FillExport()
    exportDialog.text, exportDialog.missing = BuildExportText()
    exportDialog.input:SetText(exportDialog.text)
    exportDialog.input:HighlightText()
end

local function OpenExportDialog()
    if noteEditor then noteEditor:Hide() end
    addon.CloseCustomListNameDialog()
    if confirmDialog then confirmDialog:Hide() end
    if not exportDialog then
        local dialog = theme.CreateDialog(window, "Export list", 620, 380)
        exportDialog = dialog
        local hint = theme.Label(dialog, "Small", colors.secondary)
        hint:SetPoint("TOPLEFT", 16, -42)
        hint:SetText("Press Ctrl+C to copy, then paste the list anywhere.")
        local scroll = CreateFrame("ScrollFrame", nil, dialog, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 16, -62)
        scroll:SetPoint("BOTTOMRIGHT", -34, 16)
        theme.Fill(scroll, colors.field)
        local input = CreateFrame("EditBox", nil, scroll)
        input:SetMultiLine(true)
        input:SetAutoFocus(false)
        input:SetFontObject(theme.fonts.Small)
        input:SetWidth(560)
        input:SetTextInsets(6, 6, 6, 6)
        input:SetScript("OnEscapePressed", function() dialog:Hide() end)
        -- Read-only: restore the generated text if the player types into it.
        input:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                self:SetText(dialog.text or "")
                self:HighlightText()
            end
        end)
        scroll:SetScrollChild(input)
        dialog.input = input
    end
    exportDialog:Show()
    exportDialog.input:SetFocus()
    windowFit.FillExport()
end

-- View switching --------------------------------------------------------------------------------

-- The Browser page to reopen next time, saved per character.
local function SaveBrowserPage()
    local page
    if browsingSpec then
        page = { view = "spec", spec = activeSpec and activeSpec.key }
    elseif activeCategory then
        page = { view = "catalog", category = activeCategory.name, collection = activeCollection and activeCollection.key,
            source = activeSource, all = allInstances or nil,
            folded = activeCollection and windowFit.folded[activeCollection.key] or nil }
    end
    addon.GetPreferences().browserPage = page
end

function windowFit.ToggleFold(key)
    windowFit.folded[key] = not windowFit.folded[key] or nil
    HideTooltip()
    UpdateSidebar(true)
    windowFit.ShowSections()
    SaveBrowserPage()
end

-- Scrolls the sidebar just far enough to show the sections of the open row, without pushing the row itself out of
-- sight. Runs when you open a row or come to a tab.
function windowFit.ShowSections()
    local scroll = window.sidebar.scroll
    if not scroll.GetScrollPercentage or not scroll.SetScrollPercentage then return end
    local top, first, last = 0, nil, nil
    for _, entry in ipairs(window.sidebar.entries or {}) do
        local height = windowFit.SidebarExtent(nil, entry)
        if entry.fold == "open" then first = top end
        if first and (entry.fold == "open" or (entry.level == 2 and last == top)) then last = top + height end
        top = top + height
    end
    local visible = scroll:GetHeight() or 0
    local range = top - visible
    if not first or visible <= 0 or range <= 0 then return end
    local offset = (scroll:GetScrollPercentage() or 0) * range
    if last > offset + visible then scroll:SetScrollPercentage(math.min(first, last - visible) / range, true) end
end

local function RestoreBrowserPage()
    local page = addon.GetPreferences().browserPage
    if type(page) ~= "table" then return end
    if page.view == "spec" then
        local spec = page.spec and addon.GetSpecByKey(page.spec)
        if spec then
            browsingSpec, activeCategory = true, nil
            SelectSpecClass(addon.GetSpecClass(spec.classToken))
            activeSpec = spec
        end
    elseif page.view == "slots" then
        -- By Slot was folded into By Class & Spec in 0.10.3: reopen that on your own class instead.
        browsingSpec, activeCategory = true, nil
    elseif page.view == "catalog" then
        for _, category in ipairs(addon.categories) do
            if category.name == page.category then
                activeCategory = category
                -- LoadCollections finds the collection by key once the catalog loads.
                allInstances = page.all == true
                activeCollection = not allInstances and page.collection and { key = page.collection } or nil
                activeSource = not allInstances and tonumber(page.source) or nil
                if activeCollection and page.folded == true then windowFit.folded[page.collection] = true end
            end
        end
    end
end

-- The header's right side (Search everywhere, then the search box) gives the search box up to 120 less width when
-- the tabs on the left would otherwise run into it: a narrow window or a large Text size.
function windowFit.FitHeader()
    local scope, search = window.searchScope, window.search
    local left = 12 + 50 + 8 + window.wordmark:GetStringWidth() + 18 + LAYOUT.BACK_WIDTH + 10
    for _, tab in ipairs({ window.browseTab, window.listTab, window.settingsTab, window.helpTab }) do
        left = left + tab:GetWidth() + 6
    end
    local scopeWidth = scope:IsShown() and (24 + scope.label:GetStringWidth() + 18) or 0
    local room = window:GetWidth() - left - 16 - 40 - scopeWidth
    -- No room for the word: Back is just its arrow.
    local short = room < 140
    if short then room = room + LAYOUT.BACK_WIDTH - LAYOUT.BACK_SHORT_WIDTH end
    window.back:SetWidth(short and LAYOUT.BACK_SHORT_WIDTH or LAYOUT.BACK_WIDTH)
    window.back:SetText(short and "<" or "< Back")
    search:SetWidth(math.max(140, math.min(260, math.floor(room))))
    scope:ClearAllPoints()
    scope:SetPoint("RIGHT", search, "LEFT", -(scope.label:GetStringWidth() + 18), 0)
end

-- Settings inside the window: the header's Settings tab (and right-click on the minimap button, /lq options) opens
-- the same options as the game's AddOns panel on a Lootique page over the body, so the window stays open. The
-- Browser and Wish list tabs close it.
function windowFit.OpenSettings()
    local page = window.settingsPage
    if not page then
        page = CreateFrame("Frame", nil, window)
        window.settingsPage = page
        page:SetPoint("TOPLEFT", 2, -LAYOUT.HEADER_HEIGHT)
        page:SetPoint("BOTTOMRIGHT", -2, 2)
        -- Above the body and its dropdowns, below the corner grip.
        page:SetFrameLevel(window:GetFrameLevel() + 15)
        page:EnableMouse(true)
        page:Hide()
        addon.CreateSettingsPage(page)
    end
    HideTooltip()
    if noteEditor then noteEditor:Hide() end
    if exportDialog then exportDialog:Hide() end
    addon.CloseCustomListNameDialog()
    if confirmDialog then confirmDialog:Hide() end
    addon.HideSetup()
    window.search:ClearFocus()
    page:Show()
    window.search:Hide()
    window.searchHint:Hide()
    window.searchScope:Hide()
    window.browseTab:SetActive(false)
    window.listTab:SetActive(false)
    window.settingsTab:SetActive(true)
    windowFit.UpdateBack()
end

function windowFit.SettingsShown()
    return window ~= nil and window.settingsPage ~= nil and window.settingsPage:IsShown()
end

-- Back to the Browser or the Wish list. The caller's UpdateView puts back the tabs and Search everywhere.
function windowFit.CloseSettings()
    if not windowFit.SettingsShown() then return end
    window.settingsPage:Hide()
    window.settingsTab:SetActive(false)
    window.search:Show()
    window.searchHint:Show()
    windowFit.UpdateBack()
end

function addon.OpenSettings()
    if not window or not window:IsShown() then addon.OpenWindow() end
    windowFit.OpenSettings()
end

-- The results' columns and their header buttons, for the window's width. Also runs while the window is resized.
function windowFit.LayoutResults()
    local width = window:GetWidth() - (window.resultsInset or 0)
    window.columnHeader:SetWidth(width)
    LayoutColumns(width)
    window.columnHeader:PlaceRules()
    for _, column in ipairs(columns) do
        local button = window.headers[column.key]
        button:SetShown(column.shown)
        if column.shown then
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", window.columnHeader, "TOPLEFT", column.left, 0)
            button:SetSize(column.right - column.left, 24)
            button:GetFontString():SetJustifyH(column.align or "LEFT")
        end
    end
    addon.codex.LayoutColumns(width)
    window.codexHeader:Layout(width, codexView.HeaderMode())
    window.columnHeader:SetShown(not window.codexHeader:IsShown())
    window.slotStrip:FitHint()
    if window.viewAs:IsVisible() and not windowFit.SettingsShown() then LayoutFilterRow() else window.filterBar:FitSync() end
    windowFit.FitHeader()
end

-- While the corner grip is dragged, the columns follow at most every TIMING.RESIZE_SECONDS, and only the rows on
-- screen are laid out again: the list itself is not rebuilt.
function windowFit.Relayout()
    windowFit.pending = false
    if not window:IsShown() or not window.resultsInset then return end
    windowFit.LayoutResults()
    -- Open codex details and gathering notes wrap to the new width, which changes their height: those lists are
    -- rebuilt.
    if addon.codex.HasExpanded() or codexView.Gathering() or codexView.RepPage() then
        Refresh(true)
        return
    end
    window.scroll:ForEachFrame(function(row)
        if row.item then
            LayoutRow(row)
            UpdateRowItem(row)
        elseif row.codexElement then
            addon.codex.UpdateRow(row)
        end
    end)
end

function windowFit.OnSizeChanged()
    if windowFit.pending or not window:IsShown() then return end
    windowFit.pending = true
    C_Timer.After(TIMING.RESIZE_SECONDS, windowFit.Relayout)
end

-- The corner grip: drag to resize. The size is saved per character when you let go.
function windowFit.CreateGrip()
    local grip = CreateFrame("Button", nil, window)
    window.resizeGrip = grip
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(window:GetFrameLevel() + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        HideTooltip()
        window.sizing = true
        window:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function() windowFit.StopSizing() end)
    grip:SetScript("OnEnter", function(self)
        OwnTooltip(self)
        GameTooltip:SetText("Drag to resize")
        GameTooltip:AddLine("Too big or too small? Reset the size in Settings.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)
    window:SetScript("OnSizeChanged", windowFit.OnSizeChanged)
end

-- Settings "Lock the window": no dragging, and no corner grip.
function addon.ApplyWindowLock()
    if window then window.resizeGrip:SetShown(not addon.GetPreferences().lockWindow) end
end

-- Settings "Close with Esc": the game closes the frames named in UISpecialFrames when you press Esc.
function addon.ApplyCloseOnEscape()
    if not window then return end
    local name = window:GetName()
    for index = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[index] == name then table.remove(UISpecialFrames, index) end
    end
    if addon.GetPreferences().closeOnEscape ~= false then UISpecialFrames[#UISpecialFrames + 1] = name end
end

function windowFit.StopSizing()
    if not window.sizing then return end
    window.sizing = nil
    window:StopMovingOrSizing()
    if window.SetUserPlaced then window:SetUserPlaced(false) end
    local width, height = window:GetWidth(), window:GetHeight()
    if width and height and width > 0 and height > 0 then
        addon.GetPreferences().windowSize = { math.floor(width + 0.5), math.floor(height + 0.5) }
    end
    SaveWindowPosition()
    -- Sizing anchors the window by a corner; put it back on its saved centre, at the saved size.
    FitWindow(true)
    windowFit.Relayout()
    windowFit.Changed()
end

UpdateView = function()
    -- Every Browser page outside By Class & Spec belongs to a catalog tab.
    if not browsingSpec and not activeCategory then activeCategory = addon.categories[1] end
    local browsing = not showingList
    if browsing then SaveBrowserPage() end
    addon.GetPreferences().lastView = showingList and "list" or nil
    local global = IsGlobalSearch()
    local specView = IsSpecView()
    local gearView = specView
    local catalogView = browsing and not global and not gearView
    window.globalSearchActive = global
    if catalogView then LoadCollections() end
    if noteEditor then noteEditor:Hide() end
    if exportDialog then exportDialog:Hide() end
    addon.CloseCustomListNameDialog()
    if confirmDialog then confirmDialog:Hide() end
    FitWindow()

    window.browseTab:SetActive(browsing)
    window.listTab:SetActive(showingList)
    window.navBar:SetShown(browsing)
    -- By Class & Spec keeps its own filters, apart from the Browse tabs and search.
    addon.SetBrowserFilterScope(showingList and "list" or specView and "spec" or "browse")
    for _, tab in ipairs(window.navTabs) do
        local active = (tab.spec and specView)
            or (tab.category and not gearView and activeCategory == tab.category)
        tab:SetActive(active and not global)
    end
    window.searchScope:SetShown(browsing)
    window.searchScope:SetChecked(searchAll)
    -- The Settings page stays over the body while the window redraws behind it (a new scale, an item loading).
    if windowFit.SettingsShown() then
        window.browseTab:SetActive(false)
        window.listTab:SetActive(false)
        window.searchScope:Hide()
    end
    windowFit.FitHeader()

    LayoutFilterRow()

    -- Body: sidebar on the left, results on the right.
    local top = BodyTop()
    local sidebarShown = ShowsSidebar()
    local sidebarWidth = SidebarWidth()
    window.sidebar:SetShown(sidebarShown)
    window.sidebar:SetPoint("TOPLEFT", 2, top)
    window.sidebar:SetWidth(sidebarWidth)
    local left = sidebarShown and (2 + sidebarWidth + LAYOUT.MARGIN) or LAYOUT.MARGIN
    window.results:SetPoint("TOPLEFT", left, top - LAYOUT.MARGIN)
    local sourcePanelShown = windowFit.ShowsSourcePanel()
    local right = sourcePanelShown and (2 + LAYOUT.SOURCE_PANEL_WIDTH + LAYOUT.MARGIN) or LAYOUT.MARGIN
    window.sourcePanel:SetShown(sourcePanelShown)
    window.sourcePanel:SetPoint("TOPRIGHT", -2, top)
    window.results:SetPoint("BOTTOMRIGHT", -right, LAYOUT.FOOTER_HEIGHT + 6)
    window.resultsInset = left + right + 20
    window.listHeader:SetShown(showingList)
    window.columnHeader:ClearAllPoints()
    window.columnHeader:SetPoint("TOPLEFT", window.results, "TOPLEFT", 0, showingList and -HEIGHTS.listHeader or 0)
    window.codexHeader:ClearAllPoints()
    window.codexHeader:SetPoint("TOPLEFT", window.results, "TOPLEFT", 0, 0)
    windowFit.LayoutResults()

    -- Footer: Hide saved and the Add to list while browsing.
    local custom = ActiveCustomList()
    window.destination:SetShown(browsing)
    window.hideSaved:SetShown(browsing)
    window.picks:SetShown(gearView)
    window.status:SetPoint("RIGHT", window.status:GetParent(), "RIGHT", -420, 0)
    -- Hide acquired sits left of Hide saved on item pages (crafting and gathering pages list recipes and finds).
    local hideAcquired = window.hideAcquired
    hideAcquired:SetShown(browsing and not codexView.Active() and not codexView.Gathering())
    if hideAcquired:IsShown() then
        hideAcquired:ClearAllPoints()
        hideAcquired:SetPoint("RIGHT", window.hideSaved, "LEFT", -(hideAcquired.label:GetStringWidth() + 18), 0)
        window.status:SetPoint("RIGHT", gearView and window.picks or hideAcquired, "LEFT", -16, 0)
    end
    -- The class tickbox belongs to the Browse tabs and search, and always checks your own class.
    local classOnly = window.classOnly
    classOnly:SetShown(browsing and not gearView and not codexView.Active() and not codexView.Gathering())
    if classOnly:IsShown() then
        local class = addon.GetSpecClass(ViewFilters().classToken)
        classOnly.className = class and class.name or "your class"
        classOnly:SetHitRectInsets(0, -classOnly.label:GetStringWidth() - 4, 0, 0)
        classOnly:SetChecked(ClassGearOnly())
        classOnly:ClearAllPoints()
        classOnly:SetPoint("RIGHT", hideAcquired, "LEFT", -(classOnly.label:GetStringWidth() + 18), 0)
        window.status:SetPoint("RIGHT", classOnly, "LEFT", -16, 0)
    end
    window.searchHint:SetText(showingList and "Type an item, stat or note to filter your list"
        or (codexView.Active() and not searchAll) and "Type a recipe, item, material or place to filter the list"
        or (codexView.Gathering() and not searchAll) and "Type an item or zone to filter the list"
        or "Type an item, stat or place to filter the list")
    if gearView then
        window.picks:GenerateMenu()
        window.picks:OverrideText("Show " .. PicksPerSlot() .. " per slot")
    end
    if browsing then
        window.destination:GenerateMenu()
        window.destination:OverrideText("Add to: " .. (custom and custom.name or CharacterListName()))
    end

    if sidebarShown then UpdateSidebar() end
    if sourcePanelShown then UpdateSourcePanel() end
    StartGearScan()
    ChangeFilters()
end

SwitchView = function(toList)
    windowFit.CloseSettings()
    CancelPendingSearch()
    searchByView[showingList and "list" or "browse"] = window.search:GetText()
    showingList = toList
    ClearFocusedItem()
    switchingView = true
    window.search:SetText(searchByView[showingList and "list" or "browse"])
    switchingView = false
    UpdateView()
end

-- The header's Back button: the page before this one, as you left it. From Settings, the page behind it.
function windowFit.GoBack()
    HideTooltip()
    if windowFit.SettingsShown() then
        windowFit.CloseSettings()
        UpdateView()
        return
    end
    local history, page = windowFit.history, nil
    repeat
        page = table.remove(history)
        -- A list or character removed since then has no page to go back to.
        local gone = page and page.view == "list" and ((page.list and not addon.GetCustomList(page.list))
            or (page.character and not GetRoster()[page.character]))
    until not gone
    if not page then
        windowFit.UpdateBack()
        return
    end
    CancelPendingSearch()
    searchByView[showingList and "list" or "browse"] = window.search:GetText()
    showingList = page.view == "list"
    if showingList then
        customListID, viewedCharacter = page.list, page.character
        if not page.character then addon.GetPreferences().addToList = page.list end
    elseif page.view == "spec" then
        browsingSpec, activeCategory, activeCollection, activeSource, allInstances = true, nil, nil, nil, false
        SelectSpecClass(addon.GetSpecClass(page.class))
        activeSpec = page.spec and addon.GetSpecByKey(page.spec) or activeSpec
    else
        browsingSpec, activeCategory, allInstances = false, page.category, page.all
        -- LoadCollections finds the catalog by its key.
        activeCollection, activeSource = page.collection and { key = page.collection } or nil, page.source
    end
    ClearFocusedItem()
    focusedItem, crossClassFocus = page.focusedItem, page.crossClassFocus
    switchingView = true
    window.search:SetText(page.search)
    switchingView = false
    windowFit.goingBack = true
    UpdateView()
    windowFit.goingBack = nil
    if page.scroll and window.scroll.SetScrollPercentage then window.scroll:SetScrollPercentage(page.scroll, true) end
end

-- Choosing a list in the Wish list sidebar also makes it the Add to destination, except for alts.
SwitchList = function(id, characterID)
    customListID, viewedCharacter = id, characterID
    -- The custom list you add to stays picked after a relog; an alt's list is only looked at.
    if not characterID then addon.GetPreferences().addToList = id end
    UpdateView()
end

local function IsSourceCollection(collection, entry)
    if entry.catalogKey then return collection.key == entry.catalogKey end
    return collection.name == CollectionName(entry)
end

JumpToSource = function(entry, itemID)
    if not showingList and not browsingSpec and not allInstances and activeCollection
        and IsSourceCollection(activeCollection, entry)
        and activeSource == entry.sourceIndex then
        return
    end
    local includeTarget = IsSpecView() or (showingList and (ViewedProfile() or ActiveCustomList()))
    for _, category in ipairs(addon.categories) do
        if not entry.category or entry.category == category.name then
            local catalogs = addon.GetCollections(category)
            for _, collection in ipairs(catalogs or {}) do
                if IsSourceCollection(collection, entry) then
                    local _, sources = addon.GetCollectionItems(collection)
                    local knownIndex, namedIndex
                    for _, source in ipairs(sources or {}) do
                        local nameMatches = source.name == entry.source or source.legacyName == entry.source
                        if source.index == entry.sourceIndex then
                            knownIndex = source.index
                            if nameMatches then break end
                        end
                        if nameMatches then namedIndex = source.index end
                    end
                    CancelPendingSearch()
                    searchByView[showingList and "list" or "browse"] = window.search:GetText()
                    showingList, allInstances, browsingSpec = false, false, false
                    activeCategory, activeCollection, activeSource = category, collection, namedIndex or knownIndex
                    focusedItem, crossClassFocus = itemID, includeTarget
                    tokenView.focusOpened = {}
                    switchingView = true
                    window.search:SetText("")
                    switchingView = false
                    UpdateView()
                    return
                end
            end
        end
    end
    UIErrorsFrame:AddMessage("This source is no longer in the loot tables.", 1, 0.82, 0)
end

local function OpenListNamePrompt(id)
    if noteEditor then noteEditor:Hide() end
    if exportDialog then exportDialog:Hide() end
    if confirmDialog then confirmDialog:Hide() end
    local _, classToken = UnitClass("player")
    local preferences = addon.GetPreferences()
    local spec = OwnSpec(classToken, preferences)
    local context = {
        classToken = spec and spec.classToken or classToken, pveRole = spec and spec.bisRole or preferences.pveRole,
        specKey = spec and spec.key,
    }
    if browsingSpec and activeSpec then
        context = { classToken = activeSpec.classToken, specKey = activeSpec.key, pveRole = activeSpec.bisRole }
    end
    addon.OpenCustomListNameDialog(window, id, function(savedID) SwitchList(savedID) end, context)
end

-- A yes-or-no question in the window's own dialog style, for steps that can't be undone.
local function OpenConfirmDialog(title, text, actionLabel, onConfirm)
    HideTooltip()
    if noteEditor then noteEditor:Hide() end
    if exportDialog then exportDialog:Hide() end
    addon.CloseCustomListNameDialog()
    if not confirmDialog then
        local dialog = theme.CreateDialog(window, title, 440, 150)
        confirmDialog = dialog
        dialog.text = theme.Label(dialog, "Body", colors.text)
        dialog.text:SetPoint("TOPLEFT", 16, -44)
        dialog.text:SetPoint("TOPRIGHT", -16, -44)
        dialog.text:SetJustifyH("LEFT")
        dialog.text:SetJustifyV("TOP")
        dialog.action = theme.CreateButton(dialog, actionLabel, 96, 24)
        dialog.action:SetPoint("BOTTOMRIGHT", -16, 14)
        dialog.action:SetScript("OnClick", function()
            local confirm = dialog.onConfirm
            dialog:Hide()
            if confirm then confirm() end
        end)
        local cancel = theme.CreateButton(dialog, "Cancel", 80, 24)
        cancel:SetPoint("RIGHT", dialog.action, "LEFT", -8, 0)
        cancel:SetScript("OnClick", function() dialog:Hide() end)
        dialog:SetScript("OnHide", function() dialog.onConfirm = nil end)
    end
    confirmDialog.title:SetText(title)
    confirmDialog.text:SetText(text)
    confirmDialog.action:SetText(actionLabel)
    confirmDialog.onConfirm = onConfirm
    confirmDialog:Show()
end

local function SelectCategory(category)
    if browsingSpec or activeCategory ~= category then
        browsingSpec = false
        activeCategory, activeCollection, activeSource = category, nil, nil
        ClearFocusedItem()
        allInstances = false
        UpdateView()
    end
end

-- ownSpec (the empty wish list's button) opens on your own class and spec, whatever was browsed last.
local function SelectSpecView(ownSpec)
    if ownSpec == true then
        local _, classToken = UnitClass("player")
        local class = classToken and addon.GetSpecClass(classToken)
        if class then
            SelectSpecClass(class)
            activeSpec = OwnSpec(classToken, addon.GetPreferences()) or addon.GetGuideSpecFor(classToken) or activeSpec
            specByClass[classToken] = activeSpec
        end
        if browsingSpec then
            ClearFocusedItem()
            UpdateView()
            return
        end
    elseif browsingSpec then
        return
    end
    browsingSpec = true
    activeCategory, activeCollection, activeSource = nil, nil, nil
    ClearFocusedItem()
    allInstances = false
    UpdateView()
end

local function SelectSort(field)
    local sort = CurrentSort()
    if sort.key == field then
        sort.ascending = not sort.ascending
    else
        sort.key = field
        sort.ascending = field ~= "level" and field ~= RECOMMENDATION_SORT_KEY
    end
    ChangeFilters()
end

-- Window ----------------------------------------------------------------------------------------

-- Building the window. These pieces run once and are only reached through CreateWindow.
local CreateWindow
do
    local function CreateHeader()
        local header = CreateFrame("Frame", nil, window)
        header:SetPoint("TOPLEFT", 2, -2)
        header:SetPoint("TOPRIGHT", -2, -2)
        header:SetHeight(LAYOUT.HEADER_HEIGHT - 2)
        theme.Roller(header)

        -- One line: logo, wordmark and page tabs on the left; search, its hint and scope on the right.
        local logo = header:CreateTexture(nil, "ARTWORK")
        logo:SetSize(50, 50)
        logo:SetPoint("LEFT", 12, 0)
        logo:SetTexture("Interface\\AddOns\\Lootique\\Media\\Lootique")
        local title = theme.Label(header, "Wordmark", colors.wordmark)
        window.wordmark = title
        title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
        title:SetShadowColor(0, 0, 0, 0.9)
        title:SetShadowOffset(2, -2)
        title:SetText("Lootique")

        window.browseTab = theme.CreateTab(header, "Browser", "Tab", function() SwitchView(false) end, "roller")
        -- Back sits first in the header, in the same place on every page. Grey while there is nowhere to go back to.
        local back = theme.CreateButton(header, "< Back", LAYOUT.BACK_WIDTH, 26)
        window.back = back
        back:SetPoint("LEFT", title, "RIGHT", 18, -1)
        back:SetScript("OnClick", windowFit.GoBack)
        theme.SetTip(back, "Back", function()
            local history = windowFit.history
            local page = windowFit.SettingsShown() and windowFit.current or history[#history]
            return page and page.name
        end)
        window.browseTab:SetPoint("LEFT", back, "RIGHT", 10, 0)
        window.listTab = theme.CreateTab(header, "Wish list (0)", "Tab", function() SwitchView(true) end, "roller")
        window.listTab:SetPoint("LEFT", window.browseTab, "RIGHT", 6, 0)
        local settings = theme.CreateTab(header, "Settings", "Tab", function() windowFit.OpenSettings() end, "roller")
        window.settingsTab = settings
        settings:SetPoint("LEFT", window.listTab, "RIGHT", 6, 0)
        -- Handy clicks that are easy to miss, on hover (or click) of a small "?".
        local help
        local function ShowHelp()
            OwnTooltip(help)
            GameTooltip:SetText("Handy clicks")
            GameTooltip:AddDoubleLine("Shift-click an item", "Link it in chat", 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("Ctrl-click an item", "Try it on", 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("Click a token", "See what it turns into", 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("Ctrl-click a slot button", "Pick several slots", 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("Right-click a wish list item", "Move or copy it", 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("Click a column name", "Sort by it", 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("Click a profession recipe", "Every way to learn it", 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("Click How to earn or Where to fish", "Fold it away", 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("Search tag:crit", "Gear with that stat", 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("Search pvp", "Gear good for PvP", 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddDoubleLine("/lq here", "Open the dungeon you're in", 1, 0.82, 0, 1, 1, 1)
            GameTooltip:AddLine("Not in Naxx yet? In By Class & Spec, pick the stage you're at to see what's best for you right now.", 1, 1, 1, true)
            GameTooltip:AddLine("Stamps show the best PvE gear. If you PvP, look for the dark BiS-PvP stamp, or \"Good for PvP\" in"
                .. " the notes.", 1, 1, 1, true)
            GameTooltip:AddLine("Don't want the stamps or notes? Turn them off in Settings.", 1, 1, 1, true)
            GameTooltip:Show()
        end
        help = theme.CreateTab(header, "?", "Tab", ShowHelp, "roller")
        window.helpTab = help
        help:SetPoint("LEFT", settings, "RIGHT", 6, 0)
        help:HookScript("OnEnter", ShowHelp)
        help:HookScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)

        local close = CreateFrame("Button", nil, header, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -8, 0)
        close:SetScript("OnClick", function() window:Hide() end)

        local search = CreateFrame("EditBox", nil, header, "SearchBoxTemplate")
        window.search = search
        search:SetSize(260, 24)
        search:SetPoint("BOTTOMRIGHT", -40, 8)
        search:SetAutoFocus(false)
        search:SetMaxLetters(80)
        search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        search:HookScript("OnTextChanged", function()
            if switchingView then return end
            CancelPendingSearch()
            -- Search everywhere switching on or off changes the layout, so that happens at once. Typing within
            -- a view waits for a short pause, so the list isn't rebuilt for every key.
            if IsGlobalSearch() ~= window.globalSearchActive then
                ClearFocusedItem()
                UpdateView()
                return
            end
            local generation = searchGeneration
            C_Timer.After(TIMING.SEARCH_DELAY, function()
                if generation ~= searchGeneration or not window:IsShown() then return end
                ClearFocusedItem()
                ChangeFilters()
            end)
        end)
        search:HookScript("OnEnter", function(self)
            OwnTooltip(self)
            GameTooltip:SetText("Search")
            GameTooltip:AddLine("Type a few letters of an item, a stat, a boss or a place.", 1, 1, 1, true)
            GameTooltip:AddLine("tag:crit shows gear with crit on it.", 1, 1, 1, true)
            GameTooltip:AddLine("stat:stamina shows gear that's mostly Stamina.", 1, 1, 1, true)
            GameTooltip:AddLine("Got an item ID? That works too.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        search:HookScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)

        local hint = theme.Label(header, "Small", colors.rollerMuted)
        window.searchHint = hint
        hint:SetPoint("BOTTOMLEFT", search, "TOPLEFT", -2, 3)
        hint:SetPoint("BOTTOMRIGHT", search, "TOPRIGHT", 0, 3)
        hint:SetJustifyH("LEFT")
        hint:SetWordWrap(false)

        -- Search everywhere looks through every Browser tab at once, not only the page that is open.
        local searchScope = theme.CreateCheck(header, "Search everywhere", function(checked)
            searchAll = not not checked
            addon.GetPreferences().searchAll = searchAll
            UpdateView()
        end)
        window.searchScope = searchScope
        theme.SetTextColor(searchScope.label, colors.rollerLabel)
        theme.SetTip(searchScope, "Search everywhere", "Tick this to search every tab at once, even professions."
            .. " Leave it off to search just the page you're on.")
        searchScope:SetPoint("RIGHT", search, "LEFT", -(searchScope.label:GetStringWidth() + 18), 0)
    end

    local function CreateNavBar()
        local nav = CreateFrame("Frame", nil, window)
        window.navBar = nav
        nav:SetPoint("TOPLEFT", 2, -LAYOUT.HEADER_HEIGHT)
        nav:SetPoint("TOPRIGHT", -2, -LAYOUT.HEADER_HEIGHT)
        nav:SetHeight(LAYOUT.NAV_HEIGHT)
        theme.Fill(nav, colors.paperBar)
        theme.Grain(nav, 0.3, "BACKGROUND", 1)
        theme.Shadow(nav, "TOP", 14, 0.6)
        local line = theme.Divider(nav)
        theme.SetColor(line, colors.rowDivider)
        line:SetPoint("BOTTOMLEFT")
        line:SetPoint("BOTTOMRIGHT")
        line:SetHeight(1)

        window.navTabs = {}
        local browseLabel = theme.RowLabel(nav, "Small", colors.barLabel)
        browseLabel:SetPoint("LEFT", LAYOUT.MARGIN, 0)
        browseLabel:SetText("BROWSE")
        local previous
        for _, category in ipairs(addon.categories) do
            local tab = theme.CreateTab(nav, category.label or category.name, "Tab", function() SelectCategory(category) end, "ink")
            tab.category = category
            if previous then
                tab:SetPoint("LEFT", previous, "RIGHT", 4, 0)
            else
                tab:SetPoint("LEFT", browseLabel, "RIGHT", 8, 0)
            end
            previous = tab
            window.navTabs[#window.navTabs + 1] = tab
        end

        local specTab = theme.CreateTab(nav, "By Class & Spec", "Tab", SelectSpecView, "ink")
        specTab.spec = true
        specTab:SetPoint("RIGHT", -LAYOUT.MARGIN, 0)
        local recommendedLabel = theme.RowLabel(nav, "Small", colors.barLabel)
        recommendedLabel:SetPoint("RIGHT", specTab, "LEFT", -8, 0)
        recommendedLabel:SetText("RECOMMENDED")
        window.navTabs[#window.navTabs + 1] = specTab
    end

    local function CreateFilterRow()
        local row = CreateFrame("Frame", nil, window)
        window.filterRow = row
        row:SetPoint("TOPLEFT", 2, -(LAYOUT.HEADER_HEIGHT + LAYOUT.NAV_HEIGHT))
        row:SetPoint("TOPRIGHT", -2, -(LAYOUT.HEADER_HEIGHT + LAYOUT.NAV_HEIGHT))
        row:SetHeight(LAYOUT.FILTER_HEIGHT)
        theme.Fill(row, colors.paperBar)
        theme.Grain(row, 0.3, "BACKGROUND", 1)
        local line = theme.Divider(row)
        theme.SetColor(line, colors.rowDivider)
        line:SetPoint("BOTTOMLEFT")
        line:SetPoint("BOTTOMRIGHT")
        line:SetHeight(1)

        -- Which guides set the badges and picks: pre-raid, Molten Core... Naxxramas (the default).
        window.stageToggle = theme.CreateSegmented(window, addon.bisStages, 58, function(key)
            addon.GetPreferences().bisStage = key ~= "naxx" and key or nil
            UpdateView()
        end)
        for _, button in ipairs(window.stageToggle.buttons) do
            local stage = addon.GetBisStageInfo(button.key)
            button:HookScript("OnEnter", function(self)
                OwnTooltip(self)
                GameTooltip:SetText(stage.key == "pre" and "Pre-raid gear" or (stage.name .. " gear"))
                GameTooltip:AddLine("See the best gear for your spec at this stage.", 1, 1, 1, true)
                GameTooltip:Show()
            end)
            button:HookScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)
        end

        -- Armor and weapon types the open view never shows have no place in its menus: what the spec doesn't use in
        -- By Class & Spec, and what the class can't use while "Class equippable only" is ticked.
        local function UsableKinds()
            local filters = ViewFilters()
            if filters.list or (not filters.gearView and filters.anyClass) then return nil end
            local class, spec = filters.classToken, filters.spec
            -- equipLoc: how a one-handed or two-handed weapon, shield or off-hand item is held (nil for the rest).
            local function SpecHolds(equipLoc, classID, subclass)
                return not spec or not equipLoc
                    or addon.FitsSpecWeapons({ equipLoc = equipLoc, classID = classID, subclassID = subclass }, spec)
            end
            return function(armor)
                if armor.relic then return class == "PALADIN" or class == "DRUID" or class == "SHAMAN" end
                return (not armor.subclass or addon.ClassUsesArmor(armor.subclass, class))
                    and SpecHolds(armor.equipLoc, 4, armor.subclass)
            end, function(subclass, equipLoc)
                return addon.ClassUsesWeapon(subclass, class) and SpecHolds(equipLoc, 2, subclass)
            end
        end
        window.filterBar = addon.CreateBrowserFilterBar(window, function()
            ClearFocusedItem()
            ChangeFilters()
        end, UsableKinds)
        window.codexFilters = addon.codex.CreateFilterBar(window, function()
            ClearFocusedItem()
            ChangeFilters()
        end)
        -- Above the row's parchment, which would otherwise cover parts of them (see CreateBrowserFilterBar).
        window.stageToggle:SetFrameLevel(row:GetFrameLevel() + 2)

        -- Browse tabs and search: View as, any class and spec from By Class & Spec, or your own character.
        window.viewAsLabel = theme.RowLabel(row, "Small", colors.barLabel)
        window.viewAsLabel:SetText("VIEW AS")
        local viewAsMenu = CreateFrame("DropdownButton", nil, window, "WowStyle1DropdownTemplate")
        window.viewAs = viewAsMenu
        viewAsMenu:SetSize(LAYOUT.VIEW_AS_WIDTH, 24)
        viewAsMenu:SetFrameLevel(row:GetFrameLevel() + 3)
        local function PickViewAs(spec)
            addon.GetPreferences().browseViewSpec = spec and spec.key or nil
            ClearFocusedItem()
            UpdateView()
        end
        viewAsMenu:SetupMenu(function(_, root)
            root:CreateTitle("View Browse as")
            local saved = addon.GetPreferences().browseViewSpec
            root:CreateRadio("Your character", function() return addon.GetPreferences().browseViewSpec == nil end,
                function() PickViewAs(nil) end)
            root:CreateDivider()
            for _, class in ipairs(addon.GetSpecClasses()) do
                local r, g, b = theme.ClassColor(class.token, true)
                local label = ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255),
                    class.name)
                local picked = false
                for _, spec in ipairs(class.specs) do picked = picked or spec.key == saved end
                local menu = root:CreateButton(picked and (label .. " \226\128\162") or label)
                for _, spec in ipairs(class.specs) do
                    menu:CreateRadio(spec.title, function() return addon.GetPreferences().browseViewSpec == spec.key end,
                        function() PickViewAs(spec) end)
                end
            end
            root:SetScrollMode(400)
        end)
        viewAsMenu:HookScript("OnEnter", function(self)
            OwnTooltip(self)
            GameTooltip:SetText("View as")
            GameTooltip:AddLine("Looking up gear for an alt or a friend? Pick their class and spec to see what's good for"
                .. " them. Your wish list won't change.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        viewAsMenu:HookScript("OnLeave", function(self) if tooltipOwner == self then HideTooltip() end end)

        -- By Class & Spec: one toggle per slot, any mix at once. All slots clears the picks.
        local strip = CreateFrame("Frame", nil, window)
        window.slotStrip = strip
        strip:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, 0)
        strip:SetPoint("TOPRIGHT", row, "BOTTOMRIGHT", 0, 0)
        strip:SetHeight(HEIGHTS.slotStrip)
        theme.Fill(strip, colors.paperBar)
        theme.Grain(strip, 0.3, "BACKGROUND", 1)
        local stripLine = theme.Divider(strip)
        theme.SetColor(stripLine, colors.rowDivider)
        stripLine:SetPoint("BOTTOMLEFT")
        stripLine:SetPoint("BOTTOMRIGHT")
        stripLine:SetHeight(1)
        -- A click shows just that slot; Ctrl-click adds or removes it, to pick several.
        local function Toggle(key)
            local slots = addon.GetBrowserFilters().slots
            if key and IsControlKeyDown() then
                slots[key] = not slots[key] or nil
            else
                for selected in pairs(slots) do slots[selected] = nil end
                if key then slots[key] = true end
            end
            ClearFocusedItem()
            ChangeFilters()
        end
        strip.buttons = {}
        strip.hint = theme.RowLabel(strip, "Small", colors.rowSecondary)
        strip.hint:SetPoint("RIGHT", -LAYOUT.MARGIN, 0)
        strip.hint:SetText("Ctrl-click to pick several")
        local allButton = theme.CreateTab(strip, "All slots", "Body", function() Toggle() end, "ink")
        allButton:Fit(16)
        allButton:SetHeight(24)
        allButton:SetPoint("LEFT", LAYOUT.MARGIN, 0)
        strip.allButton = allButton
        for _, slot in ipairs(addon.gearSlots) do
            if slot.key ~= "bag" and slot.key ~= "shirt" and slot.key ~= "tabard" then
                local button = theme.CreateTab(strip, slot.name, "Body", function() Toggle(slot.key) end, "ink")
                button:Fit(16)
                button:SetHeight(24)
                button.key = slot.key
                strip.buttons[#strip.buttons + 1] = button
            end
        end
        -- The hint only shows when the window is wide enough for it next to the slot buttons.
        function strip:FitHint()
            if not self:IsShown() then return end
            local used = LAYOUT.MARGIN + self.allButton:GetWidth()
            for _, button in ipairs(self.buttons) do
                if button:IsShown() then used = used + 4 + button:GetWidth() end
            end
            self.hint:SetShown(used + 16 + self.hint:GetStringWidth() + LAYOUT.MARGIN <= window:GetWidth() - 4)
        end
        function strip:Update(shown)
            self:SetShown(shown)
            if not shown then return end
            local slots = addon.GetBrowserFilters().slots
            -- Slots the spec doesn't use have no button: Ammo is for Hunters, and two-handers have no Off Hand.
            local anyPicked = false
            for key in pairs(slots) do anyPicked = anyPicked or addon.SpecUsesSlot(activeSpec, key) end
            self.allButton:SetActive(not anyPicked)
            local previous = self.allButton
            for _, button in ipairs(self.buttons) do
                local show = addon.SpecUsesSlot(activeSpec, button.key)
                button:SetShown(show)
                if show then
                    button:SetActive(slots[button.key] == true)
                    button:ClearAllPoints()
                    button:SetPoint("LEFT", previous, "RIGHT", 4, 0)
                    previous = button
                end
            end
            self:FitHint()
        end
    end

    local function CreateSidebar()
        local panel = CreateFrame("Frame", nil, window)
        window.sidebar = panel
        panel:SetPoint("BOTTOMLEFT", 2, LAYOUT.FOOTER_HEIGHT)
        local shade = panel:CreateTexture(nil, "BACKGROUND")
        shade:SetAllPoints()
        theme.SetGradient(shade, colors.sidebarTop, colors.sidebarBottom)
        -- A sublevel above the shade: at the same sublevel the two draw in either order.
        theme.Grain(panel, 0.06, "BACKGROUND", 1)
        -- Ledger margin: a double rule along the page edge.
        local margin = theme.Divider(panel)
        theme.SetColor(margin, colors.sidebarMargin)
        margin:SetWidth(1)
        margin:SetPoint("TOPRIGHT", -3, 0)
        margin:SetPoint("BOTTOMRIGHT", -3, 0)
        local edge = theme.Divider(panel)
        theme.SetColor(edge, colors.sidebarEdge)
        edge:SetPoint("TOPRIGHT")
        edge:SetPoint("BOTTOMRIGHT")
        edge:SetWidth(1)
        theme.Shadow(panel, "TOP", 14, 0.5)
        theme.Shadow(panel, "RIGHT", 22, 0.45)
        panel.title = theme.Label(panel, "Heading", colors.accent)
        panel.title:SetPoint("TOPLEFT", 10, -10)
        panel.newList = theme.CreateButton(panel, "New list", 76, 22)
        panel.newList:SetPoint("TOPRIGHT", -10, -8)
        panel.newList:SetScript("OnClick", function() OpenListNamePrompt() end)
        theme.SetTip(panel.newList, "New list", "Start another list, like one for your off spec or a friend.")
        panel.empty = theme.Label(panel, "Small", colors.secondary)
        panel.empty:SetPoint("TOPLEFT", 12, -44)
        panel.empty:SetPoint("TOPRIGHT", -12, -44)
        panel.empty:SetJustifyH("LEFT")
        local scroll = CreateFrame("Frame", nil, panel, "WowScrollBoxList")
        panel.scroll = scroll
        scroll:SetPoint("TOPLEFT", 0, -38)
        scroll:SetPoint("BOTTOMRIGHT", -14, 6)
        local bar = CreateFrame("EventFrame", nil, panel, "WowTrimScrollBar")
        bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 0, 0)
        bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 0, 0)
        local view = CreateScrollBoxListLinearView()
        view:SetElementExtent(LAYOUT.SIDEBAR_ROW_HEIGHT)
        if view.SetElementExtentCalculator then view:SetElementExtentCalculator(windowFit.SidebarExtent) end
        view:SetElementInitializer("Button", InitSidebarRow)
        ScrollUtil.InitScrollBoxListWithScrollBar(scroll, bar, view)
    end

    local function CreateSourcePanel()
        local panel = CreateFrame("Frame", nil, window)
        window.sourcePanel = panel
        panel:SetPoint("BOTTOMRIGHT", -2, LAYOUT.FOOTER_HEIGHT)
        panel:SetWidth(LAYOUT.SOURCE_PANEL_WIDTH)
        local shade = panel:CreateTexture(nil, "BACKGROUND")
        shade:SetAllPoints()
        theme.SetGradient(shade, colors.sidebarTop, colors.sidebarBottom)
        -- A sublevel above the shade: at the same sublevel the two draw in either order.
        theme.Grain(panel, 0.06, "BACKGROUND", 1)
        -- Ledger margin: a double rule along the page edge.
        local margin = theme.Divider(panel)
        theme.SetColor(margin, colors.sidebarMargin)
        margin:SetWidth(1)
        margin:SetPoint("TOPLEFT", 3, 0)
        margin:SetPoint("BOTTOMLEFT", 3, 0)
        local edge = theme.Divider(panel)
        theme.SetColor(edge, colors.sidebarEdge)
        edge:SetPoint("TOPLEFT")
        edge:SetPoint("BOTTOMLEFT")
        edge:SetWidth(1)
        theme.Shadow(panel, "TOP", 14, 0.5)
        theme.Shadow(panel, "LEFT", 22, 0.45)
        panel.title = theme.Label(panel, "Heading", colors.accent)
        panel.title:SetPoint("TOPLEFT", 10, -10)
        local scroll = CreateFrame("Frame", nil, panel, "WowScrollBoxList")
        panel.scroll = scroll
        scroll:SetPoint("TOPLEFT", 1, -38)
        scroll:SetPoint("BOTTOMRIGHT", -14, 6)
        local bar = CreateFrame("EventFrame", nil, panel, "WowTrimScrollBar")
        bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 0, 0)
        bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 0, 0)
        local view = CreateScrollBoxListLinearView()
        view:SetElementExtent(LAYOUT.SIDEBAR_ROW_HEIGHT)
        if view.SetElementExtentCalculator then view:SetElementExtentCalculator(windowFit.SidebarExtent) end
        view:SetElementInitializer("Button", InitSidebarRow)
        ScrollUtil.InitScrollBoxListWithScrollBar(scroll, bar, view)
    end

    local function CreateListHeader()
        local header = CreateFrame("Frame", nil, window.results)
        window.listHeader = header
        header:SetPoint("TOPLEFT")
        header:SetPoint("TOPRIGHT", -20, 0)
        header:SetHeight(HEIGHTS.listHeader - 8)
        header.name = theme.Label(header, "Heading", colors.accent)
        header.name:SetPoint("TOPLEFT", 0, -2)
        header.progress = theme.Label(header, "Body", colors.secondary)
        header.progress:SetPoint("BOTTOMLEFT", header.name, "BOTTOMRIGHT", 12, 1)
        header.viewOnly = theme.Label(header, "Small", colors.secondary)
        header.viewOnly:SetPoint("LEFT", header.progress, "RIGHT", 12, 0)
        header.viewOnly:SetText("View only")

        header.export = theme.CreateButton(header, "Export", 80, 24)
        header.export:SetPoint("TOPRIGHT", 0, 0)
        header.export:SetScript("OnClick", OpenExportDialog)
        header.rename = theme.CreateButton(header, "Rename", 80, 24)
        header.rename:SetPoint("RIGHT", header.export, "LEFT", -8, 0)
        header.rename:SetScript("OnClick", function() OpenListNamePrompt(customListID) end)
        -- Custom lists can be deleted; an alt's list can be forgotten until that character logs in again.
        header.delete = theme.CreateButton(header, "Delete", 80, 24)
        header.delete:SetPoint("RIGHT", header.rename, "LEFT", -8, 0)
        header.delete:SetScript("OnClick", function()
            local list = ActiveCustomList()
            if not list then return end
            local total = ListCounts(list.items, true)
            OpenConfirmDialog("Delete custom list", ("Delete %s and the %d %s on it? This can't be undone."):format(
                list.name, total, total == 1 and "item" or "items"), "Delete", function()
                addon.DeleteCustomList(list.id)
                if customListID == list.id then SwitchList() else UpdateView() end
            end)
        end)
        header.forget = theme.CreateButton(header, "Forget", 80, 24)
        header.forget:SetPoint("RIGHT", header.export, "LEFT", -8, 0)
        theme.SetTip(header.export, "Export", "Get this list as text you can copy and paste.")
        theme.SetTip(header.forget, "Forget", "Take this character off your Alts list. Log in on them again and"
            .. " they'll be back.")
        header.forget:SetScript("OnClick", function()
            local profile, key = ViewedProfile(), viewedCharacter
            if not profile then return end
            OpenConfirmDialog("Forget character", ("Remove %s from the Alts list? Nothing changes on that character, "
                .. "and the list comes back the next time %s logs in."):format(CharacterListName(profile.name), profile.name),
                "Forget", function()
                    GetRoster()[key] = nil
                    if viewedCharacter == key then SwitchList() else UpdateView() end
                end)
        end)

        header.bar = CreateFrame("Frame", nil, header)
        header.bar:SetPoint("TOPLEFT", 0, -32)
        header.bar:SetPoint("TOPRIGHT", 0, -32)
        header.bar:SetHeight(6)
        theme.Fill(header.bar, colors.field)
        theme.Border(header.bar, colors.divider)
        header.barFill = header.bar:CreateTexture(nil, "ARTWORK")
        header.barFill:SetPoint("TOPLEFT")
        header.barFill:SetPoint("BOTTOMLEFT")
        theme.SetColor(header.barFill, colors.accent)
        -- The bar's width is only known once the window has laid it out, so the fill follows its size.
        function header.bar:FitFill()
            local ratio, width = self.ratio or 0, self:GetWidth() or 0
            header.barFill:SetShown(ratio > 0 and width > 0)
            if ratio > 0 and width > 0 then header.barFill:SetWidth(math.max(1, width * ratio)) end
        end
        header.bar:SetScript("OnSizeChanged", header.bar.FitFill)

        header.progressToggle = theme.CreateSegmented(header, {
            { key = "all", label = "All" }, { key = "needed", label = "Needed" }, { key = "acquired", label = "Acquired" },
        }, 78, function(key)
            GetListFilters().progress = key ~= "all" and key or nil
            ChangeFilters()
        end)
        header.progressToggle:SetPoint("TOPLEFT", 0, -48)
        local progressTips = {
            all = "Everything on this list.",
            needed = "Just what you still need.",
            acquired = "Just what you've ticked off.",
        }
        for _, button in ipairs(header.progressToggle.buttons) do
            theme.SetTip(button, button:GetText(), progressTips[button.key])
        end

        header.viewLabel = theme.Label(header, "Small", colors.secondary)
        header.viewLabel:SetPoint("LEFT", header.progressToggle, "RIGHT", 20, 0)
        header.viewLabel:SetText("View")
        header.viewToggle = theme.CreateSegmented(header, addon.wishListViews, 78, function(key)
            addon.SetListView(key)
            header.viewToggle:SetSelected(key)
            Refresh()
        end)
        header.viewToggle:SetPoint("LEFT", header.viewLabel, "RIGHT", 8, 0)
        local viewTips = {
            list = "Everything in one list.",
            source = "Grouped by where it drops, so you know what to run.",
            slot = "Grouped by slot, next to what you're wearing now.",
        }
        for _, button in ipairs(header.viewToggle.buttons) do
            theme.SetTip(button, button:GetText(), viewTips[button.key])
        end
        -- Sorting is by the column headers, as in the Browser.
        header.sortHint = theme.Label(header, "Small", colors.secondary)
        header.sortHint:SetPoint("TOPRIGHT", 0, -53)
        header.sortHint:SetText("Click a column name to sort")
    end

    local function CreateColumnHeader()
        local header = CreateFrame("Frame", nil, window.results)
        window.columnHeader = header
        header:SetHeight(24)
        theme.Surface(header, "columnHeader")
        -- The header's shadow falls on the first rows, so it sits above them.
        if theme.style.shadows then
            local shade = CreateFrame("Frame", nil, window.results)
            shade:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
            shade:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT")
            shade:SetHeight(10)
            shade:SetFrameLevel(header:GetFrameLevel() + 10)
            theme.Shadow(shade, "TOP", 10, 0.55)
        end
        theme.DoubleRule(header, colors.columnRule)
        -- Faint column rules that line up with the red-ink rules on the rows below.
        header.rules = {}
        for index = 1, 5 do
            local rule = header:CreateTexture(nil, "ARTWORK")
            rule:SetWidth(1)
            theme.SetColor(rule, colors.columnDivider)
            header.rules[index] = rule
        end
        function header:PlaceRules()
            local used = 0
            for _, key in ipairs({ "level", "source", "tags", "notes", "action" }) do
                local column = columnByKey[key]
                local x = key == "action" and columnByKey.notes.right + 5 or (column.shown and column.left - 5)
                if x then
                    used = used + 1
                    local rule = self.rules[used]
                    rule:ClearAllPoints()
                    rule:SetPoint("TOP", self, "TOPLEFT", x, -4)
                    rule:SetPoint("BOTTOM", self, "BOTTOMLEFT", x, 4)
                    rule:Show()
                end
            end
            for index = used + 1, #self.rules do self.rules[index]:Hide() end
        end
        window.headers = {}
        for _, column in ipairs(columns) do
            local button = CreateFrame("Button", nil, header)
            local label = theme.Label(button, "Small", colors.columnText)
            label:SetAllPoints()
            button:SetFontString(label)
            button:SetScript("OnClick", function()
                local field = IsSpecView() and column.key == "notes" and RECOMMENDATION_SORT_KEY or column.key
                SelectSort(field)
            end)
            local highlight = button:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints()
            theme.SetColor(highlight, colors.highlight)
            -- The sorted column shows the client's own sort arrow (the auction house's), or ^ and v if the
            -- art is ever missing.
            local arrow = button:CreateTexture(nil, "OVERLAY")
            arrow:SetSize(9, 8)
            arrow:Hide()
            local hasArt = arrow:SetTexture("Interface\\Buttons\\UI-SortArrow") ~= false
            function button:SetSortArrow(direction)
                local text = column.label
                if direction and not hasArt then text = text .. (direction == "up" and " ^" or " v") end
                self:SetText(text)
                arrow:SetShown(direction ~= nil and hasArt)
                if direction and hasArt then
                    if direction == "up" then arrow:SetTexCoord(0, 0.5625, 1, 0) else arrow:SetTexCoord(0, 0.5625, 0, 1) end
                    local textWidth = label:GetStringWidth()
                    local x = column.align == "CENTER" and (self:GetWidth() + textWidth) / 2 + 2 or textWidth + 3
                    arrow:ClearAllPoints()
                    arrow:SetPoint("LEFT", self, "LEFT", x, 0)
                end
            end
            window.headers[column.key] = button
        end
        local reset = CreateFrame("Button", nil, header)
        reset:SetSize(48, 24)
        reset:SetPoint("RIGHT", 0, 0)
        local resetLabel = theme.Label(reset, "Small", colors.columnAccent)
        resetLabel:SetAllPoints()
        reset:SetFontString(resetLabel)
        reset:SetText("Reset")
        reset:SetScript("OnClick", function()
            local sort = CurrentSort()
            sort.key, sort.ascending = DefaultSortKey(), false
            ChangeFilters()
        end)
        theme.SetTip(reset, "Reset sort", "Put the list back in its normal order, with the best gear at the top.")
        window.resetSort = reset

        -- The crafting codex's own columns, in place of the item columns on a profession's page.
        window.codexHeader = addon.codex.CreateHeader(window.results)
        window.codexHeader:SetFrameLevel(header:GetFrameLevel() + 1)
        window.codexHeader.onSort = ChangeFilters
    end

    local function CreateFooter()
        local footer = CreateFrame("Frame", nil, window)
        footer:SetPoint("BOTTOMLEFT", 2, 2)
        footer:SetPoint("BOTTOMRIGHT", -2, 2)
        footer:SetHeight(LAYOUT.FOOTER_HEIGHT - 2)
        theme.Roller(footer)

        window.status = theme.Label(footer, "Body", colors.rollerMuted)
        window.status:SetPoint("LEFT", LAYOUT.MARGIN + 8, 0)
        window.status:SetPoint("RIGHT", footer, "RIGHT", -420, 0)
        window.status:SetJustifyH("LEFT")
        window.status:SetMaxLines(1)

        local destination = CreateFrame("DropdownButton", nil, footer, "WowStyle1DropdownTemplate")
        window.destination = destination
        destination:SetSize(230, 24)
        -- Clear of the resize grip in the corner.
        destination:SetPoint("RIGHT", -(LAYOUT.MARGIN + 14), 0)
        destination:SetDefaultText("Add to: " .. CharacterListName())
        destination:SetupMenu(function(_, root)
            root:CreateTitle("Add to")
            root:CreateRadio(CharacterListName(), function() return not customListID end, function() SwitchList() end)
            local customLists = addon.GetCustomLists()
            if #customLists > 0 then root:CreateTitle("Custom lists") end
            for _, list in ipairs(customLists) do
                root:CreateRadio(list.name, function() return customListID == list.id end, function() SwitchList(list.id) end)
            end
            root:CreateDivider()
            root:CreateButton("New custom list", function() OpenListNamePrompt() end)
            root:SetScrollMode(320)
        end)

        theme.SetTip(destination, "Add to", "Pick which list the + buttons save to.", "ANCHOR_TOP")

        local picks = CreateFrame("DropdownButton", nil, footer, "WowStyle1DropdownTemplate")
        window.picks = picks
        picks:SetSize(150, 24)
        picks:SetupMenu(function(_, root)
            root:CreateTitle("Recommendations per slot")
            for _, count in ipairs(PICK_OPTIONS) do
                root:CreateRadio(tostring(count), function() return PicksPerSlot() == count end, function()
                    addon.GetPreferences().picksPerSlot = count
                    window.picks:OverrideText("Show " .. count .. " per slot")
                    ChangeFilters()
                end)
            end
        end)

        window.hideSaved = theme.CreateCheck(footer, "Hide saved", addon.SetHideSaved)
        window.hideSaved:SetPoint("RIGHT", destination, "LEFT", -96, 0)
        theme.SetTextColor(window.hideSaved.label, colors.rollerLabel)
        theme.SetTip(window.hideSaved, "Hide saved", "Hide gear you've already saved to the list under Add to.",
            "ANCHOR_TOP")
        window.hideAcquired = theme.CreateCheck(footer, "Hide acquired", addon.SetHideAcquired)
        theme.SetTextColor(window.hideAcquired.label, colors.rollerLabel)
        theme.SetTip(window.hideAcquired, "Hide acquired", "Hide gear you already have on you, in your bags or in"
            .. " your bank, and anything you've ticked off your list.", "ANCHOR_TOP")
        -- Ticked by default. Unticked, catalogs and search also show gear and sets for other classes.
        window.classOnly = theme.CreateCheck(footer, "Class equippable only", function(checked)
            -- Ticked is the default, so only the unticked state is saved.
            if checked then
                addon.GetPreferences().classGearOnly = nil
            else
                addon.GetPreferences().classGearOnly = false
            end
            ClearFocusedItem()
            -- Pages holding only another class's gear come and go with the tickbox.
            if window.sourcePanel:IsShown() then UpdateSourcePanel() elseif window.sidebar:IsShown() then UpdateSidebar(true) end
            ChangeFilters()
        end)
        theme.SetTextColor(window.classOnly.label, colors.rollerLabel)
        theme.SetTip(window.classOnly, "Class equippable only", function(self)
            local who = self.className
            who = who and who ~= "your class" and ("a " .. who) or "your class"
            return "Only show gear " .. who .. " can equip. Untick it to see everything."
        end, "ANCHOR_TOP")
        picks:SetPoint("RIGHT", window.hideAcquired, "LEFT", -16, 0)
    end

    CreateWindow = function()
        window = CreateFrame("Frame", "LootiqueFrame", UIParent)
        window:Hide()
        window:SetSize(LAYOUT.WINDOW_WIDTH, LAYOUT.WINDOW_HEIGHT)
        window:SetFrameStrata("DIALOG")
        window:SetToplevel(true)
        window:SetClampedToScreen(true)
        window:SetMovable(true)
        window:SetResizable(true)
        window:EnableMouse(true)
        window:RegisterForDrag("LeftButton")
        -- Lootique saves the position itself (per character, in UIParent units), so the client's layout cache
        -- must not move the window as well.
        if window.SetDontSavePosition then window:SetDontSavePosition(true) end
        window:SetScript("OnDragStart", function()
            if not addon.GetPreferences().lockWindow then window:StartMoving() end
        end)
        window:SetScript("OnDragStop", function()
            window:StopMovingOrSizing()
            if window.SetUserPlaced then window:SetUserPlaced(false) end
            SaveWindowPosition()
        end)
        window:SetScript("OnHide", function()
            if window.sizing then windowFit.StopSizing() else window:StopMovingOrSizing() end
            -- The window opens on the Browser or the Wish list again, not on Settings.
            windowFit.CloseSettings()
            SaveBrowserPage()
            if window.search then window.search:ClearFocus() end
            if noteEditor then noteEditor:Hide() end
            if exportDialog then exportDialog:Hide() end
            addon.CloseCustomListNameDialog()
            if confirmDialog then confirmDialog:Hide() end
            HideTooltip()
            StopSearchLoading()
            StopGearScan()
            StopStatWarmup()
            CancelPendingSearch()
            ScheduleRelease()
        end)
        theme.Fill(window, colors.panel, "BACKGROUND", -8)
        theme.Grain(window, 0.12, "BACKGROUND", -7)
        theme.Border(window, colors.border, 2, "OVERLAY")
        addon.ApplyCloseOnEscape()
        -- The tag retry in SetTags is defined before UpdateRowItem, so it reaches it through the window.
        window.updateRow = UpdateRowItem
        window.refresh = Refresh
        addon.codex.Attach({
            RequestItem = RequestItem, ReadItemDetails = ReadItemDetails, OwnTooltip = OwnTooltip,
            HideTooltip = HideTooltip, HandleItemModifiers = HandleItemModifiers, SetActionState = SetActionState,
            Refresh = function(retainScroll) Refresh(retainScroll) end, ItemSource = codexView.ItemSource,
            SaveState = codexView.SaveState, ToggleSave = codexView.ToggleSave,
        })

        -- Dungeons is the landing view, unless an earlier session left the Browser on another page.
        activeCategory = addon.categories[1]
        local _, playerClass = UnitClass("player")
        SelectSpecClass(addon.GetSpecClass(playerClass) or addon.GetSpecClasses()[1])
        RestoreBrowserPage()

        CreateHeader()
        CreateNavBar()
        CreateFilterRow()
        CreateSidebar()
        CreateSourcePanel()
        CreateFooter()

        local results = CreateFrame("Frame", nil, window)
        window.results = results
        results:SetPoint("BOTTOMRIGHT", -LAYOUT.MARGIN, LAYOUT.FOOTER_HEIGHT + 6)
        CreateListHeader()
        CreateColumnHeader()

        local scroll = CreateFrame("Frame", nil, results, "WowScrollBoxList")
        window.scroll = scroll
        scroll:SetPoint("TOPLEFT", window.columnHeader, "BOTTOMLEFT", 0, -2)
        scroll:SetPoint("BOTTOMRIGHT", -20, 0)
        local bar = CreateFrame("EventFrame", nil, results, "WowTrimScrollBar")
        bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 4, 0)
        bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 4, 0)
        local view = CreateScrollBoxListLinearView()
        if view.SetElementExtentCalculator then
            view:SetElementExtentCalculator(function(_, element)
                return element.extent or (element.isHeader and HEIGHTS.groupHeader or LAYOUT.ROW_HEIGHT)
            end)
        else
            view:SetElementExtent(LAYOUT.ROW_HEIGHT)
        end
        view:SetPanExtent(LAYOUT.ROW_HEIGHT * 2)
        view:SetElementInitializer("Button", InitRow)
        ScrollUtil.InitScrollBoxListWithScrollBar(scroll, bar, view)

        -- An empty list of your own offers a first step: see what's good for your spec.
        local emptyList = theme.CreateButton(results, "See good gear for your spec", 240, 28)
        window.emptyList = emptyList
        emptyList:SetPoint("TOP", scroll, "TOP", 0, -60)
        emptyList:SetFrameLevel(scroll:GetFrameLevel() + 10)
        emptyList:SetScript("OnClick", function()
            SwitchView(false)
            SelectSpecView(true)
        end)
        emptyList:Hide()
        windowFit.CreateGrip()
        addon.ApplyWindowLock()
        FitWindow(true)
    end
end

local function LoadList()
    local data = GetCharacterData()
    if type(data.items) ~= "table" then data.items = {} end
    wishList = data.items
    for id, entry in pairs(wishList) do
        if not IsSavedItem(id, entry) then wishList[id] = nil end
    end
end

function addon.RegisterCurrentCharacter()
    if not wishList then LoadList() end
    local name, realm = UnitFullName("player")
    if not name or name == "" then return end
    if not realm or realm == "" then realm = GetRealmName() end
    currentCharacter = UnitGUID("player") or (name .. "-" .. (realm or ""))
    local class, classToken = UnitClass("player")
    local settings = addon.GetPreferences()
    local spec = OwnSpec(classToken, settings)
    GetRoster()[currentCharacter] = {
        name = name, realm = realm, class = class, classToken = classToken, items = wishList,
        pveRole = settings.pveRole, specKey = spec and spec.key,
    }
end

-- Your spec follows your talents: the tree with the most points picks it at login, whenever you spend or reset
-- points, and when the window opens. A spec picked by hand in By Class & Spec stays until your talents move to
-- another tree. Returns false while the talents can't be read (not sent yet, or no tree leads).
local function FollowTalents()
    local _, classToken = UnitClass("player")
    local preferences = addon.GetPreferences()
    local current = OwnSpec(classToken, preferences)
    local spec, tree = addon.GetTalentSpec(classToken, current and current.key)
    if not spec then return false end
    if preferences.specPickedByHand and preferences.talentTree == tree and current then return true end
    preferences.talentTree, preferences.specPickedByHand = tree, nil
    if spec == current then return true end
    preferences.slotSpecKey, preferences.pveRole = spec.key, spec.bisRole
    specByClass[classToken] = nil
    addon.RegisterCurrentCharacter()
    if window and window:IsShown() then
        if activeSpecClass and activeSpecClass.token == classToken then activeSpec = spec end
        UpdateSidebar(true)
        UpdateView()
    end
    return true
end

-- /lootique spec: what the client says about your talents and which spec Lootique picked from it, in one go.
function addon.PrintSpecReport()
    local _, classToken = UnitClass("player")
    local preferences = addon.GetPreferences()
    local before = OwnSpec(classToken, preferences)
    local followed = FollowTalents()
    local spec = OwnSpec(classToken, preferences)
    local out = DEFAULT_CHAT_FRAME
    local version = addon.api.GetAddOnMetadata and addon.api.GetAddOnMetadata("Lootique", "Version")
    out:AddMessage("|cffffd100Lootique|r " .. tostring(version or "") .. " spec check")
    for _, line in ipairs(addon.DescribeTalentReaders(3)) do
        out:AddMessage("  " .. line)
    end
    local talentSpec = addon.GetTalentSpec(classToken, spec and spec.key)
    out:AddMessage("  Talents point to: " .. (talentSpec and talentSpec.title or "nothing (no tree leads)"))
    out:AddMessage("  Your spec: " .. (spec and spec.title or "class default")
        .. (preferences.specPickedByHand and " (picked by hand in By Class & Spec)" or "")
        .. (before ~= spec and " (just updated)" or "") .. (followed and "" or " (talents give no clear tree yet)"))
end

-- Talent events come in bursts (one per point while learning), so the check runs once they settle. The client can
-- send talents a little after the world loads, so a login that can't read them yet looks again a few times.
local TALENT_RETRY_SECONDS = { 3, 10, 30 }
local talentEvents, talentCheckPending = CreateFrame("Frame"), false
local function CheckTalents(retry)
    if FollowTalents() or not TALENT_RETRY_SECONDS[retry] then return end
    C_Timer.After(TALENT_RETRY_SECONDS[retry], function() CheckTalents(retry + 1) end)
end
talentEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
talentEvents:RegisterEvent("CHARACTER_POINTS_CHANGED")
pcall(talentEvents.RegisterEvent, talentEvents, "PLAYER_TALENT_UPDATE")
talentEvents:SetScript("OnEvent", function(self, event)
    -- Saved data is migrated at login, before the world loads. One look at loading is enough; the rest is changes.
    local loading = event == "PLAYER_ENTERING_WORLD"
    if loading then self:UnregisterEvent(event) end
    if talentCheckPending then return end
    talentCheckPending = true
    C_Timer.After(TIMING.REDRAW_SECONDS, function()
        talentCheckPending = false
        if loading then CheckTalents(1) else FollowTalents() end
    end)
end)

-- Settings: Reload item data. Rebuilds everything read from the client and the loot tables this session.
function addon.ReloadItemData()
    ReleaseIndexes()
    requested, itemDetails = {}, {}
    addon.ClearItemStatCache()
    if window and window:IsShown() then UpdateView() end
end

-- Returns this character's own wish list (not custom lists or alts).
function addon.GetCharacterList()
    if not wishList then LoadList() end
    return wishList
end

-- Redraws the Reputation tab after your standing changed: the sidebar, notes and the How to earn box.
function addon.RefreshReputation()
    if not window or not window:IsShown() or showingList or not activeCategory
        or activeCategory.name ~= "Reputation" then return end
    UpdateSidebar(true)
    Refresh(true)
end

-- Redraws the window after a list changed outside it, such as an item ticked off automatically.
function addon.RefreshList()
    if not window or not window:IsShown() then return end
    if showingList then UpdateSidebar(true) end
    Refresh(true)
end

function addon.HasCharacterItems()
    if not wishList then LoadList() end
    return next(wishList) ~= nil
end

function addon.ClearCharacterList()
    if not wishList then LoadList() end
    for id in pairs(wishList) do wishList[id] = nil end
    if window and window:IsShown() then Refresh(true) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
events:SetScript("OnEvent", function(_, _, itemID, success)
    -- A late answer for an item already given up on still counts: the item comes back into the list.
    local state = requested[itemID]
    if state ~= "pending" and not (state == "failed" and success) then return end
    if success then addon.ForgetItemStats(itemID) end
    if success then ReadItemDetails(itemID) end
    requested[itemID] = success and "loaded" or "failed"
    -- Items arrive in bursts. A list that must be sorted or filtered again rebuilds at most twice a second;
    -- otherwise only the visible rows (a dozen or so) are redrawn, which is cheap enough to do sooner, so
    -- names, icons and tags show up almost as soon as the server sends them.
    if not window or not window:IsShown() then return end
    -- An item that failed (it drops out) or came back (it returns) changes which rows there are.
    if not success or state == "failed" then window.rebuildPending = true end
    if refreshPending then return end
    refreshPending = true
    local search = SearchText()
    local shared = SharedFilters()
    local rebuild
    if codexView.Active() then
        -- The codex sorts by skill unless a name column is picked; names only matter to a search, or to open
        -- details, whose height follows their text.
        rebuild = window.rebuildPending or search ~= "" or addon.codex.SortNeedsNames() or addon.codex.NeedsRebuild()
    elseif codexView.Gathering() then
        -- Gathering pages are in a fixed order: names only matter to a search.
        rebuild = window.rebuildPending or search ~= ""
    else
        rebuild = window.rebuildPending or NeedsItemMetadata(CurrentSort().key, search, search:match("^%d+$"),
            IsSpecView() or addon.HasStatFilters(shared), addon.HasDetailFilters(shared))
    end
    C_Timer.After(rebuild and TIMING.REDRAW_SECONDS or TIMING.ROW_REDRAW_SECONDS, function()
        refreshPending = false
        if not window:IsShown() then return end
        if exportDialog and exportDialog:IsShown() and exportDialog.missing then windowFit.FillExport() end
        if rebuild or window.rebuildPending then
            window.rebuildPending = nil
            Refresh(true)
        else
            window.scroll:ForEachFrame(codexView.UpdateRow)
        end
    end)
end)

-- Opens the window on the Browser (false), the Wish list (true), or where you last left it (nil).
function addon.OpenWindow(toWishList)
    if not currentCharacter then addon.RegisterCurrentCharacter() end
    FollowTalents()
    -- Reopened as it was, the list also keeps its place. After a relog, the last view comes from saved data.
    local reopened = window ~= nil and toWishList == nil
    if not window then
        if toWishList == nil and addon.GetPreferences().lastView == "list" then toWishList = true end
        CreateWindow()
    end
    -- Asked for the Browser or the Wish list by name: leave the Settings page.
    if toWishList ~= nil then windowFit.CloseSettings() end
    releaseGeneration = releaseGeneration + 1
    -- The header and footer tickboxes and the list you add to, as saved for this character.
    local preferences = addon.GetPreferences()
    hideSaved = preferences.hideSaved == true
    windowFit.hideAcquired = preferences.hideAcquired == true
    searchAll = preferences.searchAll ~= false
    window.hideSaved:SetChecked(hideSaved)
    window.hideAcquired:SetChecked(windowFit.hideAcquired)
    window.searchScope:SetChecked(searchAll)
    if not windowFit.listRestored then
        windowFit.listRestored = true
        local saved = preferences.addToList
        if saved and addon.GetCustomList(saved) then customListID = saved else preferences.addToList = nil end
    end
    addon.codex.RestoreSort()
    window:Show()
    window:Raise()
    if toWishList ~= nil and toWishList ~= showingList then
        SwitchView(toWishList)
    else
        windowFit.keepScroll = reopened
        UpdateView()
        windowFit.keepScroll = nil
    end
    addon.ShowSetup(window)
end

-- Opens the Browser on one catalog, such as the dungeon you are standing in. False if it is not in the
-- loot tables (or Lootique Data is turned off).
function addon.OpenCatalog(catalogKey)
    if not currentCharacter then addon.RegisterCurrentCharacter() end
    FollowTalents()
    if not window then CreateWindow() end
    for _, category in ipairs(addon.categories) do
        if category.kind == "dungeons" or category.kind == "raids" then
            for _, collection in ipairs(addon.GetCollections(category) or {}) do
                if collection.key == catalogKey then
                    CancelPendingSearch()
                    searchByView[showingList and "list" or "browse"] = window.search:GetText()
                    showingList, allInstances, browsingSpec = false, false, false
                    activeCategory, activeCollection, activeSource = category, collection, nil
                    ClearFocusedItem()
                    switchingView = true
                    window.search:SetText("")
                    switchingView = false
                    addon.OpenWindow(false)
                    return true
                end
            end
        end
    end
    return false
end

-- Opening the window inside a dungeon or raid starts on that place's page, the first time there
-- (Alerts.lua decides). True if it did.
function windowFit.OpenHere()
    local key = addon.CatalogToOpenHere and addon.CatalogToOpenHere()
    return key ~= nil and addon.OpenCatalog(key)
end

-- Minimap left-click: the Browser, on the page you last had open. Closes it if it is already showing.
function addon.ToggleBrowser()
    if window and window:IsShown() and not showingList then
        addon.CloseWindow()
    elseif not (window and window:IsShown()) and windowFit.OpenHere() then
        return
    else
        addon.OpenWindow(false)
    end
end

-- Minimap Ctrl-click: the Wish list. Closes it if it is already showing.
function addon.ToggleWishList()
    if window and window:IsShown() and showingList then
        addon.CloseWindow()
    else
        addon.OpenWindow(true)
    end
end

function addon.CloseWindow()
    if window then window:Hide() end
end

function addon.ToggleWindow()
    if window and window:IsShown() then
        addon.CloseWindow()
    elseif not windowFit.OpenHere() then
        addon.OpenWindow()
    end
end

SLASH_LOOTIQUE1 = "/lootique"
SLASH_LOOTIQUE2 = "/lq"
SlashCmdList.LOOTIQUE = function(message)
    local command = message and message:match("^%s*(%S+)")
    command = command and command:lower()
    if command == "options" then
        addon.OpenSettings()
    elseif command == "here" then
        addon.OpenCurrentInstance()
    elseif command == "spec" then
        addon.PrintSpecReport()
    else
        addon.ToggleWindow()
    end
end
