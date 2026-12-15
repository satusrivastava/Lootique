local _, addon = ...

local filterKeys = { "locations", "slots", "types", "armor", "weaponHands", "weaponFamilies", "quality",
    "requireStats", "excludeStats" }
local itemTypes = {
    { key = "gear", name = "Equippable gear" },
    { key = "consumables", name = "Consumables" },
    { key = "materials", name = "Crafting materials" },
    { key = "recipes", name = "Recipes" },
    { key = "enhancements", name = "Item enhancements" },
    { key = "collectibles", name = "Mounts & pets" },
    { key = "quest", name = "Quest items & keys" },
    { key = "other", name = "Other items" },
}

local itemClass = Enum and Enum.ItemClass or {}
local miscClass = Enum and Enum.ItemMiscellaneousSubclass or {}
local armorClass = Enum and Enum.ItemArmorSubclass or {}
local weaponClass = itemClass.Weapon or 2
local weaponSubclass = Enum and Enum.ItemWeaponSubclass or {}
local weaponHands = {
    { key = "onehand", name = "One-Handed" },
    { key = "twohand", name = "Two-Handed" },
    { key = "ranged", name = "Ranged" },
}
local handsByEquipLoc = {
    INVTYPE_WEAPON = "onehand", INVTYPE_WEAPONMAINHAND = "onehand", INVTYPE_WEAPONOFFHAND = "onehand",
    INVTYPE_2HWEAPON = "twohand", INVTYPE_RANGED = "ranged", INVTYPE_RANGEDRIGHT = "ranged",
    INVTYPE_THROWN = "ranged",
}
local weaponFamilies = {
    { key = "axe", name = "Axes", subclasses = { weaponSubclass.Axe1H or 0, weaponSubclass.Axe2H or 1 } },
    { key = "bow", name = "Bows", subclasses = { weaponSubclass.Bows or 2 } },
    { key = "crossbow", name = "Crossbows", subclasses = { weaponSubclass.Crossbow or 18 } },
    { key = "dagger", name = "Daggers", subclasses = { weaponSubclass.Dagger or 15 } },
    { key = "fishing", name = "Fishing poles", subclasses = { weaponSubclass.Fishingpole or 20 } },
    { key = "fist", name = "Fist weapons", subclasses = { weaponSubclass.Unarmed or 13 } },
    { key = "gun", name = "Guns", subclasses = { weaponSubclass.Guns or 3 } },
    { key = "mace", name = "Maces", subclasses = { weaponSubclass.Mace1H or 4, weaponSubclass.Mace2H or 5 } },
    { key = "polearm", name = "Polearms", subclasses = { weaponSubclass.Polearm or 6 } },
    { key = "staff", name = "Staves", subclasses = { weaponSubclass.Staff or 10 } },
    { key = "sword", name = "Swords", subclasses = { weaponSubclass.Sword1H or 7, weaponSubclass.Sword2H or 8 } },
    { key = "thrown", name = "Thrown", subclasses = { weaponSubclass.Thrown or 16 } },
    { key = "wand", name = "Wands", subclasses = { weaponSubclass.Wand or 19 } },
}
local familyBySubclass = {}
for _, family in ipairs(weaponFamilies) do
    for _, subclass in ipairs(family.subclasses) do familyBySubclass[subclass] = family.key end
end
-- Quality names come from the client, so they match its language, in the client's quality colours.
local qualityLabels = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local function QualityLabel(quality)
    local label = _G["ITEM_QUALITY" .. quality .. "_DESC"] or qualityLabels[quality]
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color and color.hex then return color.hex .. label .. "|r" end
    return label
end
local armorTypes = {
    { key = "cloth", name = "Cloth", subclass = armorClass.Cloth or 1 },
    { key = "leather", name = "Leather", subclass = armorClass.Leather or 2 },
    { key = "mail", name = "Mail", subclass = armorClass.Mail or 3 },
    { key = "plate", name = "Plate", subclass = armorClass.Plate or 4 },
    { key = "shield", name = "Shields", subclass = armorClass.Shield or 6 },
    { key = "cloak", name = "Cloaks" },
    { key = "nonarmor", name = "Non-armor" },
}
local armorBySubclass = {}
for _, armor in ipairs(armorTypes) do
    if armor.subclass then armorBySubclass[armor.subclass] = armor.key end
end
local typesByClass = {
    [itemClass.Consumable or 0] = "consumables",
    [itemClass.Gem or 3] = "materials",
    [itemClass.Reagent or 5] = "materials",
    [itemClass.Projectile or 6] = "consumables",
    [itemClass.Tradegoods or 7] = "materials",
    [itemClass.ItemEnhancement or 8] = "enhancements",
    [itemClass.Recipe or 9] = "recipes",
    [itemClass.Questitem or 12] = "quest",
    [itemClass.Key or 13] = "quest",
    [itemClass.Battlepet or 17] = "collectibles",
}
local legacyLocations

function addon.ClearBrowserFilterCache()
    legacyLocations = nil
end

local function ItemType(inventory)
    if inventory.slots then return "gear" end
    if inventory.classID == (itemClass.Miscellaneous or 15)
        and (inventory.subclassID == (miscClass.CompanionPet or 2) or inventory.subclassID == (miscClass.Mount or 5)) then
        return "collectibles"
    end
    return typesByClass[inventory.classID] or "other"
end

local function ArmorType(inventory)
    local slot = inventory.slot and inventory.slot.key
    if slot == "back" then return "cloak" end
    if slot and slot ~= "shirt" and slot ~= "tabard" and inventory.classID == (itemClass.Armor or 4) then
        return armorBySubclass[inventory.subclassID] or "nonarmor"
    end
    return "nonarmor"
end

-- The Browse tabs, By Class & Spec and the Wish list each keep their own filter selections. With "Sync filters"
-- ticked (off by default), By Class & Spec uses the Browse tabs' selections.
local scopeFields = { browse = "browserFilters", spec = "specBrowserFilters", list = "listBrowserFilters" }
local activeScope = "browse"

function addon.SetBrowserFilterScope(scope)
    activeScope = scopeFields[scope] and scope or "browse"
end

function addon.BrowserFiltersSynced()
    return addon.GetPreferences().syncFilters == true
end

local function CopyFilters(filters)
    local copy = {}
    for _, key in ipairs(filterKeys) do
        copy[key] = {}
        for selected, value in pairs(filters[key]) do copy[key][selected] = value end
    end
    return copy
end

-- Ticking or unticking never changes what the open view shows: ticked, the filters you see become the shared ones;
-- unticked, By Class & Spec starts from the shared filters and keeps its own from then on.
function addon.SetBrowserFiltersSynced(synced)
    synced = synced == true
    if synced == addon.BrowserFiltersSynced() then return end
    local preferences = addon.GetPreferences()
    if synced then
        if activeScope == "spec" then preferences.browserFilters = CopyFilters(addon.GetBrowserFilters("spec")) end
        preferences.syncFilters = true
    else
        preferences.syncFilters = nil
        preferences.specBrowserFilters = CopyFilters(addon.GetBrowserFilters("browse"))
    end
end

function addon.GetBrowserFilters(scope)
    local preferences = addon.GetPreferences()
    scope = scope or activeScope
    if scope == "spec" and preferences.syncFilters == true then scope = "browse" end
    local field = scopeFields[scope]
    if type(preferences[field]) ~= "table" then preferences[field] = {} end
    local filters = preferences[field]
    for _, key in ipairs(filterKeys) do
        if type(filters[key]) ~= "table" then filters[key] = {} end
    end
    return filters
end

-- Each dropdown and the selections it owns.
local filterFields = {
    locations = { "locations" }, types = { "types" }, slots = { "slots" }, armor = { "armor" },
    weapon = { "weaponHands", "weaponFamilies" }, quality = { "quality" }, stats = { "requireStats", "excludeStats" },
}
local none = setmetatable({}, { __newindex = function() end })

-- The selections that apply in a view. A filter the view hides keeps its selection but has no effect.
function addon.EffectiveBrowserFilters(filters, visible)
    local effective = {}
    for dropdown, fields in pairs(filterFields) do
        for _, field in ipairs(fields) do effective[field] = visible[dropdown] and filters[field] or none end
    end
    return effective
end

function addon.HasBrowserFilters(filters)
    return next(filters.locations) ~= nil or next(filters.types) ~= nil or next(filters.armor) ~= nil
        or next(filters.slots) ~= nil or addon.HasStatFilters(filters)
        or addon.HasWeaponFilter(filters) or addon.HasQualityFilter(filters)
end

function addon.HasWeaponFilter(filters)
    return next(filters.weaponHands) ~= nil or next(filters.weaponFamilies) ~= nil
end

function addon.HasQualityFilter(filters)
    return next(filters.quality) ~= nil
end

function addon.MatchesQualityFilter(filters, quality)
    return not addon.HasQualityFilter(filters) or filters.quality[quality] == true
end

function addon.HasStatFilters(filters)
    return next(filters.requireStats) ~= nil or next(filters.excludeStats) ~= nil
end

function addon.MatchesStatFilters(flags, filters)
    for key in pairs(filters.requireStats) do
        if not flags[key] then return false end
    end
    for key in pairs(filters.excludeStats) do
        if flags[key] then return false end
    end
    return true
end

local function LocationKey(category, catalogKey)
    if category and catalogKey then return category .. "/" .. catalogKey end
end

local function MatchesLocation(item, selected)
    local key = LocationKey(item.category, item.catalogKey)
    if key then return selected[key] == true end

    -- Older saved entries only have the display name of the selected catalog.
    local name = item.collection or item.raid
    if not name then return false end
    if not legacyLocations then
        legacyLocations = {}
        for _, category in ipairs(addon.categories) do
            for _, catalog in ipairs(addon.GetCollections(category) or {}) do
                local keys = legacyLocations[catalog.name] or {}
                keys[#keys + 1] = LocationKey(category.name, catalog.key)
                legacyLocations[catalog.name] = keys
            end
        end
    end
    for _, catalogKey in ipairs(legacyLocations[name] or {}) do
        if selected[catalogKey] then return true end
    end
    return false
end

local function MatchesSlots(inventory, selected, dualWield)
    if not inventory.slots then return selected.unslotted end
    if dualWield == nil then dualWield = inventory.dualWield end
    for index, key in ipairs(inventory.slots) do
        if selected[key] and (index == 1 or dualWield) then return true end
    end
    return false
end

local function MatchesWeaponType(inventory, filters)
    if not addon.HasWeaponFilter(filters) then return true end
    if inventory.classID ~= weaponClass then return false end
    return (not next(filters.weaponHands) or filters.weaponHands[handsByEquipLoc[inventory.equipLoc]] == true)
        and (not next(filters.weaponFamilies) or filters.weaponFamilies[familyBySubclass[inventory.subclassID]] == true)
end

function addon.FilterBrowserItem(item, inventory, filters, forDisplay, dualWield)
    if next(filters.types) and not filters.types[ItemType(inventory)] then return nil end
    if next(filters.armor) and not filters.armor[ArmorType(inventory)] then return nil end
    if next(filters.slots) and not MatchesSlots(inventory, filters.slots, dualWield) then return nil end
    if not MatchesWeaponType(inventory, filters) then return nil end

    local locations = filters.locations
    if not next(locations) then return item end
    if not item.sources then
        return MatchesLocation(item, locations) and item or nil
    end

    local matching = {}
    for _, source in ipairs(item.sources) do
        if MatchesLocation(source, locations) then
            if not forDisplay then return item end
            matching[#matching + 1] = source
        end
    end
    if #matching == 0 then return nil end
    if #matching == #item.sources then return item end

    -- Display and save a source that matched the selection while leaving the indexed item intact.
    local primary = matching[1]
    return {
        id = item.id, sources = matching, setClassMask = item.setClassMask,
        collection = primary.collection, source = primary.source, referenceOnly = primary.referenceOnly,
        category = primary.category, catalogKey = primary.catalogKey, sourceIndex = primary.sourceIndex,
        questReward = primary.questReward or item.questReward,
    }
end

local function CountSelected(selection)
    local count = 0
    for _ in pairs(selection) do count = count + 1 end
    return count
end

local function AddCheckbox(menu, label, selection, key, onChange, opposite)
    menu:CreateCheckbox(label, function() return selection[key] == true end, function()
        if selection[key] then
            selection[key] = nil
        else
            selection[key] = true
            if opposite then opposite[key] = nil end
        end
        onChange()
    end)
end

local function AddLocationOptions(root, selection, onChange)
    legacyLocations = nil
    for _, category in ipairs(addon.categories) do
        local catalogs = addon.GetCollections(category)
        if catalogs and #catalogs > 0 then
            local menu = root:CreateButton(category.name)
            local function AllSelected()
                for _, catalog in ipairs(catalogs) do
                    if not selection[LocationKey(category.name, catalog.key)] then return false end
                end
                return true
            end
            menu:CreateCheckbox("All " .. category.name, AllSelected, function()
                local value = not AllSelected()
                for _, catalog in ipairs(catalogs) do
                    selection[LocationKey(category.name, catalog.key)] = value or nil
                end
                onChange()
            end)
            menu:CreateDivider()
            for _, catalog in ipairs(catalogs) do
                AddCheckbox(menu, catalog.name, selection, LocationKey(category.name, catalog.key), onChange)
            end
            menu:SetScrollMode(320)
        end
    end
end

local function AddStatMenu(root, label, selected, opposite, onChange)
    local menu = root:CreateButton(label)
    for _, group in ipairs(addon.statGroups) do
        menu:CreateTitle(group.title)
        for _, stat in ipairs(group.stats) do
            AddCheckbox(menu, addon.GetStatMenuLabel(stat), selected, stat[1], onChange, opposite)
        end
    end
    menu:SetScrollMode(320)
end

local labels = {
    locations = "Location", types = "Item type", slots = "Slot", armor = "Armor", weapon = "Weapon",
    quality = "Quality", stats = "Stats",
}

function addon.CreateBrowserFilterBar(parent, onChange)
    local bar = {}
    local widths = { locations = 100, slots = 76, types = 96, armor = 84, weapon = 92, quality = 84, stats = 76 }
    -- Broadest to narrowest: where it drops, what kind of item, which slot, armor or weapon type, quality, stats.
    local order = { "locations", "types", "slots", "armor", "weapon", "quality", "stats" }
    local function NewMenu(label, key, build)
        local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
        dropdown:SetSize(widths[key], 24)
        -- The filter row's parchment is another child of the window. At the same frame level the two can
        -- draw in either order, and the parchment then hides the dropdown's text box. Sit clearly above it.
        dropdown:SetFrameLevel(parent:GetFrameLevel() + 3)
        dropdown:SetDefaultText(label)
        dropdown:SetupMenu(function(_, root)
            root:CreateTitle(label)
            build(root, addon.GetBrowserFilters()[key], onChange)
            root:SetScrollMode(320)
        end)
        bar[key] = dropdown
    end

    NewMenu(labels.locations, "locations", AddLocationOptions)
    NewMenu(labels.slots, "slots", function(menu, selection, refresh)
        for _, slot in ipairs(addon.gearSlots) do AddCheckbox(menu, slot.name, selection, slot.key, refresh) end
        menu:CreateDivider()
        AddCheckbox(menu, "No equipment slot", selection, "unslotted", refresh)
    end)
    NewMenu(labels.types, "types", function(menu, selection, refresh)
        for _, category in ipairs(itemTypes) do AddCheckbox(menu, category.name, selection, category.key, refresh) end
    end)
    NewMenu(labels.armor, "armor", function(menu, selection, refresh)
        for _, armor in ipairs(armorTypes) do AddCheckbox(menu, armor.name, selection, armor.key, refresh) end
    end)
    NewMenu(labels.weapon, "weapon", function(menu, _, refresh)
        local filters = addon.GetBrowserFilters()
        menu:CreateTitle("Handedness")
        for _, weapon in ipairs(weaponHands) do
            AddCheckbox(menu, weapon.name, filters.weaponHands, weapon.key, refresh)
        end
        menu:CreateTitle("Weapon family")
        for _, weapon in ipairs(weaponFamilies) do
            AddCheckbox(menu, weapon.name, filters.weaponFamilies, weapon.key, refresh)
        end
    end)
    NewMenu(labels.quality, "quality", function(menu, selection, refresh)
        for quality = 0, #qualityLabels do
            AddCheckbox(menu, QualityLabel(quality), selection, quality, refresh)
        end
    end)
    NewMenu(labels.stats, "stats", function(menu, _, refresh)
        local filters = addon.GetBrowserFilters()
        AddStatMenu(menu, "Require all checked stats", filters.requireStats, filters.excludeStats, refresh)
        AddStatMenu(menu, "Exclude any checked stat", filters.excludeStats, filters.requireStats, refresh)
    end)
    local clear = addon.theme.CreateButton(parent, "Clear filters", 96, 24)
    clear:SetFrameLevel(parent:GetFrameLevel() + 3)
    clear:SetScript("OnClick", function()
        local filters = addon.GetBrowserFilters()
        for _, key in ipairs(filterKeys) do
            for selected in pairs(filters[key]) do filters[key][selected] = nil end
        end
        onChange(true)
    end)
    bar.clear = clear

    -- Sync filters, left of Clear filters on the Browse tabs, search and By Class & Spec. Its label names the other
    -- side and gets shorter when the row is short of room (a narrow window, many filters, bigger text).
    local sync = addon.theme.CreateCheck(parent, "", function(checked)
        addon.SetBrowserFiltersSynced(checked)
        onChange(true)
    end)
    bar.sync = sync
    sync:SetFrameLevel(parent:GetFrameLevel() + 3)
    addon.theme.SetTextColor(sync.label, addon.theme.colors.barCheck)
    sync:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Sync filters between Browse and Recommended", 1, 1, 1)
        GameTooltip:AddLine("Ticked: the Browse tabs, search and By Class & Spec all use the same filters. "
            .. "Unticked: By Class & Spec keeps its own.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    sync:SetScript("OnLeave", GameTooltip_Hide)
    local syncLabels = {
        browse = { "Sync filters with Recommended", "Sync with Recommended", "Sync filters", "Sync" },
        spec = { "Sync filters with Browse", "Sync with Browse", "Sync filters", "Sync" },
    }
    local CLEAR_WIDTH, CLEAR_SHORT_WIDTH, GAP = 96, 56, 12
    local layoutEnd, layoutRight, syncFor

    -- Picks the longest label that fits between the last filter and Clear filters. If even "Sync" doesn't fit,
    -- Clear filters gets shorter too, and as a last resort the tickbox goes without a label (its tooltip says it).
    function bar:FitSync()
        local show = syncFor ~= nil and clear:IsShown()
        sync:SetShown(show)
        clear:SetText("Clear filters")
        clear:SetWidth(CLEAR_WIDTH)
        if not show then return end
        local right = (parent:GetWidth() or 0) - layoutRight
        local function Needs() return sync:GetWidth() + 2 + sync.label:GetStringWidth() + 4 + GAP end
        local room = right - CLEAR_WIDTH - layoutEnd - GAP / 2
        local fitted = false
        for _, text in ipairs(syncLabels[syncFor]) do
            sync.label:SetText(text)
            if Needs() <= room then fitted = true; break end
        end
        if not fitted then
            clear:SetText("Clear")
            clear:SetWidth(CLEAR_SHORT_WIDTH)
            room = right - CLEAR_SHORT_WIDTH - layoutEnd - GAP / 2
            if Needs() > room then sync.label:SetText("") end
        end
        sync.label:SetShown(sync.label:GetText() ~= "")
        local labelWidth = sync.label:GetText() ~= "" and (2 + sync.label:GetStringWidth() + 4) or 0
        sync:ClearAllPoints()
        sync:SetPoint("RIGHT", clear, "LEFT", -(labelWidth + GAP), 0)
        sync:Refit()
        sync:SetChecked(addon.BrowserFiltersSynced())
    end

    function bar:UpdateLabels(hasViewFilters, visible)
        sync:SetChecked(addon.BrowserFiltersSynced())
        local filters = addon.GetBrowserFilters()
        for _, key in ipairs({ "locations", "slots", "types", "armor", "quality" }) do
            local count = CountSelected(filters[key])
            self[key]:OverrideText(count == 0 and labels[key] or (labels[key] .. " (" .. count .. ")"))
        end
        local weapons = CountSelected(filters.weaponHands) + CountSelected(filters.weaponFamilies)
        self.weapon:OverrideText(weapons == 0 and labels.weapon or (labels.weapon .. " (" .. weapons .. ")"))
        local stats = CountSelected(filters.requireStats) + CountSelected(filters.excludeStats)
        self.stats:OverrideText(stats == 0 and labels.stats or (labels.stats .. " (" .. stats .. ")"))
        local effective = visible and addon.EffectiveBrowserFilters(filters, visible) or filters
        clear:SetEnabled(hasViewFilters or addon.HasBrowserFilters(effective))
    end

    -- Lay out the filters the view uses, left to right from `left`, with Clear filters `rightInset` from the right
    -- edge, where it stays when the window is resized. syncWith: "browse" or "spec" shows Sync filters for that
    -- side, nil hides it (the Wish list).
    function bar:Layout(visible, left, y, rightInset, syncWith)
        clear:SetShown(visible ~= nil)
        clear:ClearAllPoints()
        clear:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -rightInset, y)
        local x = left
        for _, key in ipairs(order) do
            local show = visible ~= nil and visible[key] == true
            self[key]:SetShown(show)
            if show then
                self[key]:ClearAllPoints()
                self[key]:SetPoint("TOPLEFT", x, y)
                x = x + widths[key] + 6
            end
        end
        layoutEnd, layoutRight, syncFor = x, rightInset, syncLabels[syncWith] and syncWith or nil
        self:FitSync()
    end

    return bar
end
