local _, addon = ...

local filterKeys = { "locations", "slots", "types", "armor", "weapons", "quality", "binding", "requireStats",
    "excludeStats" }
local itemTypes = {
    { key = "gear", name = "Gear" },
    { key = "tokens", name = "Tier tokens & turn-ins" },
    { key = "recipes", name = "Recipes" },
    { key = "consumables", name = "Consumables" },
    { key = "materials", name = "Crafting materials" },
    { key = "bags", name = "Bags & quivers" },
    { key = "cosmetic", name = "Shirts & tabards" },
    { key = "collectibles", name = "Mounts & pets" },
    { key = "quest", name = "Quest items & keys" },
    { key = "other", name = "Other items" },
}
-- Things you equip that aren't combat gear have an item type of their own instead of a slot.
local typeBySlot = { bag = "bags", shirt = "cosmetic", tabard = "cosmetic" }

local itemClass = Enum and Enum.ItemClass or {}
local miscClass = Enum and Enum.ItemMiscellaneousSubclass or {}
local armorClass = Enum and Enum.ItemArmorSubclass or {}
local weaponSubclass = Enum and Enum.ItemWeaponSubclass or {}
-- One entry per weapon type the game has, grouped by how it's held, like the auction house. `slots` are the gear
-- slots a group's weapons can go in.
local weaponGroups = {
    { name = "One-handed", all = "All one-handed", equipLoc = "INVTYPE_WEAPON",
        slots = { "mainhand", "offhand" }, types = {
        { key = "axe1", name = "Axes", subclass = weaponSubclass.Axe1H or 0 },
        { key = "dagger", name = "Daggers", subclass = weaponSubclass.Dagger or 15 },
        { key = "fist", name = "Fist weapons", subclass = weaponSubclass.Unarmed or 13 },
        { key = "mace1", name = "Maces", subclass = weaponSubclass.Mace1H or 4 },
        { key = "sword1", name = "Swords", subclass = weaponSubclass.Sword1H or 7 },
    } },
    { name = "Two-handed", all = "All two-handed", equipLoc = "INVTYPE_2HWEAPON",
        slots = { "mainhand" }, types = {
        { key = "axe2", name = "Axes", subclass = weaponSubclass.Axe2H or 1 },
        { key = "mace2", name = "Maces", subclass = weaponSubclass.Mace2H or 5 },
        { key = "polearm", name = "Polearms", subclass = weaponSubclass.Polearm or 6 },
        { key = "staff", name = "Staves", subclass = weaponSubclass.Staff or 10 },
        { key = "sword2", name = "Swords", subclass = weaponSubclass.Sword2H or 8 },
        { key = "fishing", name = "Fishing poles", subclass = weaponSubclass.Fishingpole or 20 },
    } },
    { name = "Ranged", all = "All ranged", slots = { "ranged" }, types = {
        { key = "bow", name = "Bows", subclass = weaponSubclass.Bows or 2 },
        { key = "crossbow", name = "Crossbows", subclass = weaponSubclass.Crossbow or 18 },
        { key = "gun", name = "Guns", subclass = weaponSubclass.Guns or 3 },
        { key = "thrown", name = "Thrown", subclass = weaponSubclass.Thrown or 16 },
        { key = "wand", name = "Wands", subclass = weaponSubclass.Wand or 19 },
    } },
}
-- Quality names come from the client, so they match its language, in the client's quality colours.
local qualityLabels = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local function QualityLabel(quality)
    local label = _G["ITEM_QUALITY" .. quality .. "_DESC"] or qualityLabels[quality]
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color and color.hex then return color.hex .. label .. "|r" end
    return label
end
local BODY_SLOTS = { "head", "shoulder", "chest", "wrist", "hand", "waist", "legs", "feet" }
local armorTypes = {
    { key = "cloth", name = "Cloth", subclass = armorClass.Cloth or 1, slots = BODY_SLOTS },
    { key = "leather", name = "Leather", subclass = armorClass.Leather or 2, slots = BODY_SLOTS },
    { key = "mail", name = "Mail", subclass = armorClass.Mail or 3, slots = BODY_SLOTS },
    { key = "plate", name = "Plate", subclass = armorClass.Plate or 4, slots = BODY_SLOTS },
    { key = "shield", name = "Shields", subclass = armorClass.Shield or 6, slots = { "offhand" },
        equipLoc = "INVTYPE_SHIELD", divider = true },
    { key = "held", name = "Held in off-hand", slots = { "offhand" }, equipLoc = "INVTYPE_HOLDABLE" },
    { key = "relic", name = "Librams, idols & totems", slots = { "ranged" }, relic = true },
}
local bindings = {
    { key = "pickup", name = "Bind on Pickup" },
    { key = "equip", name = "Bind on Equip or use" },
    { key = "none", name = "No binding" },
}
-- The client's bind types: 1 on pickup, 2 on equip, 3 on use, 4 quest item.
local bindingByType = { [1] = "pickup", [2] = "equip", [3] = "equip", [4] = "pickup" }

local armorBySubclass, weaponBySubclass = {}, {}
local slotsByKind = {} -- gear slots by armor or weapon key
for _, armor in ipairs(armorTypes) do
    if armor.subclass then armorBySubclass[armor.subclass] = armor.key end
    slotsByKind[armor.key] = armor.slots
end
for _, group in ipairs(weaponGroups) do
    for _, weapon in ipairs(group.types) do
        weaponBySubclass[weapon.subclass] = weapon.key
        slotsByKind[weapon.key] = group.slots
    end
end
local typesByClass = {
    [itemClass.Consumable or 0] = "consumables",
    [itemClass.Gem or 3] = "materials",
    [itemClass.Reagent or 5] = "materials",
    [itemClass.Projectile or 6] = "consumables",
    [itemClass.Tradegoods or 7] = "materials",
    [itemClass.ItemEnhancement or 8] = "consumables",
    [itemClass.Recipe or 9] = "recipes",
    [itemClass.Questitem or 12] = "quest",
    [itemClass.Key or 13] = "quest",
    [itemClass.Battlepet or 17] = "collectibles",
}
local legacyLocations, collectibleIDs

function addon.ClearBrowserFilterCache()
    legacyLocations, collectibleIDs = nil, nil
end

-- The client files some mounts and pets under junk, so everything in the Mounts and Companions collections counts.
local function IsCollectible(itemID)
    if not collectibleIDs then
        collectibleIDs = {}
        for _, category in ipairs(addon.categories) do
            for _, collection in ipairs(category.name == "Collections" and addon.GetCollections(category) or {}) do
                if collection.key == "Mounts" or collection.key == "Companions" then
                    for _, item in ipairs(addon.GetCollectionItems(collection, true) or {}) do
                        collectibleIDs[item.id] = true
                    end
                end
            end
        end
    end
    return collectibleIDs[itemID] == true
end

local function ItemType(itemID, inventory)
    if inventory.slot then return typeBySlot[inventory.slot.key] or "gear" end
    if addon.IsGearToken(itemID) then return "tokens" end
    local misc = inventory.classID == (itemClass.Miscellaneous or 15)
    if misc and (inventory.subclassID == (miscClass.CompanionPet or 2) or inventory.subclassID == (miscClass.Mount or 5))
        or IsCollectible(itemID) then
        return "collectibles"
    end
    return typesByClass[inventory.classID] or "other"
end

-- The Armor or Weapon entry a piece of gear belongs to, or nil (cloaks, jewelry, tools).
local function GearKind(inventory)
    if inventory.classID == (itemClass.Weapon or 2) then return weaponBySubclass[inventory.subclassID] end
    if inventory.equipLoc == "INVTYPE_HOLDABLE" then return "held" end
    if inventory.equipLoc == "INVTYPE_RELIC" then return "relic" end
    local slot = inventory.slot and inventory.slot.key
    if inventory.classID ~= (itemClass.Armor or 4) or slot == "back" or typeBySlot[slot] then return nil end
    return armorBySubclass[inventory.subclassID]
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

-- Which set of filters a saved selection was made with. 2 (after 1.4.3): one weapon list instead of handedness and family,
-- and no options that repeated another filter or matched nothing.
local FILTER_LAYOUT = 2
local GEAR_TYPES = { gear = true, tokens = true, bags = true, cosmetic = true }

-- Carries selections saved by 1.4.3 or earlier over to the filters that replaced them.
local function UpgradeFilters(filters)
    filters.layout = FILTER_LAYOUT
    local function Selected(key) return type(filters[key]) == "table" and filters[key] or {} end
    local hands, families = Selected("weaponHands"), Selected("weaponFamilies")
    if next(hands) or next(families) then
        local handKeys = { "onehand", "twohand", "ranged" }
        local weapons = {}
        for index, group in ipairs(weaponGroups) do
            for _, weapon in ipairs(group.types) do
                if (not next(hands) or hands[handKeys[index]]) and (not next(families) or families[weapon.key:gsub("%d", "")]) then
                    weapons[weapon.key] = true
                end
            end
        end
        filters.weapons = weapons
    end
    filters.weaponHands, filters.weaponFamilies = nil, nil

    local slots, types, armor = Selected("slots"), Selected("types"), Selected("armor")
    types.enhancements = nil
    local moved = {}
    for slot, itemType in pairs(typeBySlot) do
        if slots[slot] then moved[itemType] = true end
        slots[slot] = nil
    end
    if slots.unslotted then
        for _, itemType in ipairs(itemTypes) do
            if not GEAR_TYPES[itemType.key] or itemType.key == "tokens" then moved[itemType.key] = true end
        end
        slots.unslotted = nil
    end
    -- With real gear slots ticked too, those win: a slot and an item type together narrow each other.
    if next(moved) and not next(slots) and (not next(types) or types.gear) then filters.types = moved end
    if armor.cloak and next(armor) == "cloak" and next(armor, "cloak") == nil and not next(slots) then
        filters.slots = { back = true }
    end
    armor.cloak, armor.nonarmor = nil, nil
    Selected("quality")[0] = nil
    Selected("requireStats").armor, Selected("excludeStats").armor = nil, nil
end

local function CopyFilters(filters)
    local copy = { layout = FILTER_LAYOUT }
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
    if filters.layout ~= FILTER_LAYOUT then UpgradeFilters(filters) end
    for _, key in ipairs(filterKeys) do
        if type(filters[key]) ~= "table" then filters[key] = {} end
    end
    return filters
end

-- Each dropdown and the selections it owns.
local filterFields = {
    locations = { "locations" }, types = { "types" }, slots = { "slots" }, armor = { "armor" },
    weapon = { "weapons" }, quality = { "quality" }, binding = { "binding" }, stats = { "requireStats", "excludeStats" },
}
local none = setmetatable({}, { __newindex = function() end })

-- The gear slots the ticked armor and weapon types go in.
local function KindSlots(filters)
    local covered = {}
    for _, field in ipairs({ "armor", "weapons" }) do
        for key in pairs(filters[field]) do
            for _, slot in ipairs(slotsByKind[key] or {}) do covered[slot] = true end
        end
    end
    return covered
end

-- The selections that apply in a view. A filter the view hides keeps its selection but has no effect.
function addon.EffectiveBrowserFilters(filters, visible)
    local effective = {}
    for dropdown, fields in pairs(filterFields) do
        for _, field in ipairs(fields) do effective[field] = visible[dropdown] and filters[field] or none end
    end
    effective.kindSlots = KindSlots(effective)
    return effective
end

function addon.HasBrowserFilters(filters)
    for _, key in ipairs(filterKeys) do
        if next(filters[key]) then return true end
    end
    return false
end

function addon.HasQualityFilter(filters)
    return next(filters.quality) ~= nil
end

-- Quality and Binding need the item's details from the client.
function addon.HasDetailFilters(filters)
    return next(filters.quality) ~= nil or next(filters.binding) ~= nil
end

function addon.MatchesDetailFilters(filters, details)
    return (not next(filters.quality) or filters.quality[details.quality] == true)
        and (not next(filters.binding) or filters.binding[bindingByType[details.bindType] or "none"] == true)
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

-- Slot, Armor and Weapon together. Armor and Weapon add up (Plate and Swords shows both), and each only narrows the
-- slots its types go in: Leather with Head and Neck ticked shows leather helms and every necklace.
local function MatchesGear(inventory, filters, dualWield)
    if not inventory.slots then return false end
    local slots = filters.slots
    local anySlot, anyKind = next(slots) ~= nil, next(filters.armor) ~= nil or next(filters.weapons) ~= nil
    local kind = anyKind and GearKind(inventory)
    local kindMatches = kind and (filters.armor[kind] or filters.weapons[kind]) or false
    if not anySlot then return kindMatches or not anyKind end
    if dualWield == nil then dualWield = inventory.dualWield end
    local covered = anyKind and not kindMatches and (filters.kindSlots or KindSlots(filters)) or none
    for index, key in ipairs(inventory.slots) do
        if slots[key] and (index == 1 or dualWield) and not covered[key] then return true end
    end
    return false
end

local function HasGearFilters(filters)
    return next(filters.slots) ~= nil or next(filters.armor) ~= nil or next(filters.weapons) ~= nil
end

-- A tier token (or anything else that turns into gear) counts as the gear it can become.
local function TokenMatchesGear(itemID, filters, dualWield)
    if not addon.IsGearToken(itemID) then return false end
    for _, rewardID in ipairs(addon.GetTokenRewards(itemID)) do
        if MatchesGear(addon.GetInventoryInfo(rewardID), filters, dualWield) then return true end
    end
    return false
end

function addon.FilterBrowserItem(item, inventory, filters, forDisplay, dualWield)
    -- What a token turns into is listed under it, whatever its own type.
    if next(filters.types) and not item.fromToken and not filters.types[ItemType(item.id, inventory)] then return nil end
    if HasGearFilters(filters) and not MatchesGear(inventory, filters, dualWield) and (inventory.slots
        or not TokenMatchesGear(item.id, filters, dualWield)) then return nil end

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
            local label = addon.CategoryLabel(category.name)
            local menu = root:CreateButton(label)
            local function AllSelected()
                for _, catalog in ipairs(catalogs) do
                    if not selection[LocationKey(category.name, catalog.key)] then return false end
                end
                return true
            end
            menu:CreateCheckbox("All " .. label, AllSelected, function()
                local value = not AllSelected()
                for _, catalog in ipairs(catalogs) do
                    selection[LocationKey(category.name, catalog.key)] = value or nil
                end
                onChange()
            end)
            menu:CreateDivider()
            -- Collections go under the same headers as in the sidebar; one in no group goes last.
            local left = {}
            for _, catalog in ipairs(catalogs) do left[catalog.key] = catalog end
            local function Add(catalog)
                AddCheckbox(menu, catalog.name, selection, LocationKey(category.name, catalog.key), onChange)
                left[catalog.key] = nil
            end
            for _, group in ipairs(category.groups or {}) do
                local titled = false
                for _, key in ipairs(group.keys) do
                    if left[key] then
                        if not titled then menu:CreateTitle(group.label); titled = true end
                        Add(left[key])
                    end
                end
            end
            if category.groups and next(left) then menu:CreateTitle("Other") end
            for _, catalog in ipairs(catalogs) do
                if left[catalog.key] then Add(catalog) end
            end
            menu:SetScrollMode(320)
        end
    end
end

-- Weapon types under One-handed, Two-handed and Ranged, each with a tick for the whole group. `usable` leaves out
-- types the view never shows; one that is still ticked stays, so it can be unticked.
local function AddWeaponOptions(root, selection, onChange, usable)
    for _, group in ipairs(weaponGroups) do
        local types = {}
        for _, weapon in ipairs(group.types) do
            if selection[weapon.key] or usable(weapon, group) then types[#types + 1] = weapon end
        end
        if #types > 0 then root:CreateTitle(group.name) end
        if #types > 1 then
            local function AllSelected()
                for _, weapon in ipairs(types) do
                    if not selection[weapon.key] then return false end
                end
                return true
            end
            root:CreateCheckbox(group.all, AllSelected, function()
                local value = not AllSelected()
                for _, weapon in ipairs(types) do selection[weapon.key] = value or nil end
                onChange()
            end)
        end
        for _, weapon in ipairs(types) do AddCheckbox(root, weapon.name, selection, weapon.key, onChange) end
    end
end

-- Every stat with a tag, plus any resistance and the three kinds of effect. Armor is left out: nearly every armor
-- piece has it.
local function AddStatOptions(menu, selected, opposite, onChange)
    for _, group in ipairs(addon.statGroups) do
        menu:CreateTitle(group.title)
        if group.title == "Resistance" then
            AddCheckbox(menu, "Any resistance", selected, "resistance", onChange, opposite)
        end
        for _, stat in ipairs(group.stats) do
            if stat[1] ~= "armor" then
                AddCheckbox(menu, addon.GetStatMenuLabel(stat), selected, stat[1], onChange, opposite)
            end
        end
    end
    menu:CreateTitle("Effects")
    AddCheckbox(menu, "Use effect (Use)", selected, "useEffect", onChange, opposite)
    AddCheckbox(menu, "Effect on hit or when struck (Proc)", selected, "procEffect", onChange, opposite)
    AddCheckbox(menu, "Other equip effect (Equip)", selected, "equipEffect", onChange, opposite)
end

local labels = {
    locations = "Location", types = "Item type", slots = "Slot", armor = "Armor", weapon = "Weapon",
    quality = "Quality", binding = "Binding", stats = "Stats",
}

-- usableKinds() gives two tests for the open view, usesArmor(armor type) and usesWeapon(subclass, equipLoc), or nothing when it
-- lists every class's gear.
function addon.CreateBrowserFilterBar(parent, onChange, usableKinds)
    local bar = {}
    local widths = { locations = 100, slots = 76, types = 96, armor = 84, weapon = 92, quality = 84, binding = 84,
        stats = 76 }
    -- Broadest to narrowest: where it drops, what kind of item, which slot, armor or weapon type, quality, binding, stats.
    local order = { "locations", "types", "slots", "armor", "weapon", "quality", "binding", "stats" }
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
        for _, slot in ipairs(addon.gearSlots) do
            if not typeBySlot[slot.key] then AddCheckbox(menu, slot.name, selection, slot.key, refresh) end
        end
    end)
    NewMenu(labels.types, "types", function(menu, selection, refresh)
        for _, category in ipairs(itemTypes) do AddCheckbox(menu, category.name, selection, category.key, refresh) end
    end)
    NewMenu(labels.armor, "armor", function(menu, selection, refresh)
        local usesArmor = usableKinds()
        local listed = false
        for _, armor in ipairs(armorTypes) do
            if selection[armor.key] or not usesArmor or usesArmor(armor) then
                if armor.divider and listed then menu:CreateDivider() end
                AddCheckbox(menu, armor.name, selection, armor.key, refresh)
                listed = true
            end
        end
    end)
    NewMenu(labels.weapon, "weapon", function(menu, _, refresh)
        local _, usesWeapon = usableKinds()
        AddWeaponOptions(menu, addon.GetBrowserFilters().weapons, refresh, function(weapon, group)
            return not usesWeapon or usesWeapon(weapon.subclass, group.equipLoc)
        end)
    end)
    NewMenu(labels.quality, "quality", function(menu, selection, refresh)
        for quality = 1, #qualityLabels do
            AddCheckbox(menu, QualityLabel(quality), selection, quality, refresh)
        end
    end)
    NewMenu(labels.binding, "binding", function(menu, selection, refresh)
        for _, binding in ipairs(bindings) do AddCheckbox(menu, binding.name, selection, binding.key, refresh) end
    end)
    NewMenu(labels.stats, "stats", function(menu, _, refresh)
        local filters = addon.GetBrowserFilters()
        local exclude = menu:CreateButton("Leave out items with")
        AddStatOptions(exclude, filters.excludeStats, filters.requireStats, refresh)
        exclude:SetScrollMode(320)
        menu:CreateDivider()
        AddStatOptions(menu, filters.requireStats, filters.excludeStats, refresh)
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
    addon.theme.SetTip(sync, "Sync filters between Browse and Recommended", "Ticked: the Browse tabs, search and"
        .. " By Class & Spec all use the same filters. Unticked: By Class & Spec keeps its own.", "ANCHOR_TOP")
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
        for _, key in ipairs({ "locations", "slots", "types", "armor", "quality", "binding" }) do
            local count = CountSelected(filters[key])
            self[key]:OverrideText(count == 0 and labels[key] or (labels[key] .. " (" .. count .. ")"))
        end
        local weapons = CountSelected(filters.weapons)
        self.weapon:OverrideText(weapons == 0 and labels.weapon or (labels.weapon .. " (" .. weapons .. ")"))
        local stats = CountSelected(filters.requireStats) + CountSelected(filters.excludeStats)
        self.stats:OverrideText(stats == 0 and labels.stats or (labels.stats .. " (" .. stats .. ")"))
        local effective = visible and addon.EffectiveBrowserFilters(filters, visible) or filters
        clear:SetEnabled(hasViewFilters or addon.HasBrowserFilters(effective))
    end

    -- The window width it takes for the view's filters from `left`, a bare Sync tickbox and a short Clear button.
    function bar:NeededWidth(visible, left, rightInset)
        local width = left + sync:GetWidth() + 2 + GAP + GAP / 2 + CLEAR_SHORT_WIDTH + rightInset
        for _, key in ipairs(order) do
            if visible[key] == true then width = width + widths[key] + 6 end
        end
        return width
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
