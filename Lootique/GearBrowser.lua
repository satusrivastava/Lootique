local _, addon = ...

addon.gearSlots = {
    { key = "head", name = "Head" },
    { key = "neck", name = "Neck" },
    { key = "shoulder", name = "Shoulders" },
    { key = "back", name = "Back" },
    { key = "chest", name = "Chest" },
    { key = "wrist", name = "Wrists" },
    { key = "hand", name = "Hands" },
    { key = "waist", name = "Waist" },
    { key = "legs", name = "Legs" },
    { key = "feet", name = "Feet" },
    { key = "finger", name = "Finger" },
    { key = "trinket", name = "Trinket" },
    { key = "mainhand", name = "Main Hand" },
    { key = "offhand", name = "Off Hand" },
    { key = "ranged", name = "Ranged" },
    { key = "ammo", name = "Ammo" },
    { key = "bag", name = "Bags" },
    { key = "shirt", name = "Shirt" },
    { key = "tabard", name = "Tabard" },
}

local slotByKey = {}
for index, slot in ipairs(addon.gearSlots) do
    slot.order = index
    slotByKey[slot.key] = slot
end

local gearCategories = {}
local questsCategory, collectionsCategory
for _, category in ipairs(addon.categories) do
    if category.name == "Collections" then
        collectionsCategory = category
    elseif category.name == "Quests" then
        questsCategory = category
    else
        gearCategories[#gearCategories + 1] = category
    end
end
-- Prefer direct drops, vendors, and recipes when the catalog also lists the item as a quest reward or in a collection.
if questsCategory then gearCategories[#gearCategories + 1] = questsCategory end
if collectionsCategory then gearCategories[#gearCategories + 1] = collectionsCategory end

local inventorySlots = {
    INVTYPE_HEAD = { "head" },
    INVTYPE_NECK = { "neck" },
    INVTYPE_SHOULDER = { "shoulder" },
    INVTYPE_CLOAK = { "back" },
    INVTYPE_CHEST = { "chest" },
    INVTYPE_ROBE = { "chest" },
    INVTYPE_WRIST = { "wrist" },
    INVTYPE_HAND = { "hand" },
    INVTYPE_WAIST = { "waist" },
    INVTYPE_LEGS = { "legs" },
    INVTYPE_FEET = { "feet" },
    INVTYPE_FINGER = { "finger" },
    INVTYPE_TRINKET = { "trinket" },
    INVTYPE_WEAPON = { "mainhand", "offhand", label = "One-Hand" },
    INVTYPE_2HWEAPON = { "mainhand", label = "Two-Hand" },
    INVTYPE_WEAPONMAINHAND = { "mainhand" },
    INVTYPE_WEAPONOFFHAND = { "offhand" },
    INVTYPE_SHIELD = { "offhand", label = "Shield" },
    INVTYPE_HOLDABLE = { "offhand" },
    INVTYPE_RANGED = { "ranged" },
    INVTYPE_RANGEDRIGHT = { "ranged" },
    INVTYPE_THROWN = { "ranged", label = "Thrown" },
    INVTYPE_RELIC = { "ranged", label = "Relic" },
    INVTYPE_AMMO = { "ammo" },
    INVTYPE_BAG = { "bag" },
    INVTYPE_QUIVER = { "bag", label = "Quiver" },
    INVTYPE_BODY = { "shirt" },
    INVTYPE_TABARD = { "tabard" },
}

local inventoryByID = {}
local scan
-- The shipped tables parse quickly, so each frame reads several catalogs.
local CATALOGS_PER_STEP = 12
local GetItemInfoInstant = addon.api.GetItemInfoInstant or function() end
local armorClass = Enum and Enum.ItemClass and Enum.ItemClass.Armor or 4
local weaponClass = Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2
local maxArmor = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2,
    DRUID = 2, MAGE = 1, PRIEST = 1, WARLOCK = 1 }
local dualWield = { WARRIOR = true, HUNTER = true, ROGUE = true }

function addon.CanDualWield(classToken)
    return not maxArmor[classToken] or dualWield[classToken] == true
end

local armorRestrictions = {
    [6] = "|WARRIOR|PALADIN|SHAMAN|", -- Shields
    [7] = "|PALADIN|", [8] = "|DRUID|", [9] = "|SHAMAN|", -- Librams, idols, totems
    [11] = "|PALADIN|DRUID|SHAMAN|",
}
local weaponRestrictions = {
    [0] = "|WARRIOR|PALADIN|HUNTER|SHAMAN|", -- One- and two-handed axes
    [1] = "|WARRIOR|PALADIN|HUNTER|SHAMAN|",
    [2] = "|WARRIOR|HUNTER|ROGUE|", -- Bows and guns
    [3] = "|WARRIOR|HUNTER|ROGUE|",
    [4] = "|WARRIOR|PALADIN|ROGUE|PRIEST|SHAMAN|DRUID|", -- Maces
    [5] = "|WARRIOR|PALADIN|SHAMAN|DRUID|",
    [6] = "|WARRIOR|PALADIN|HUNTER|", -- Polearms
    [7] = "|WARRIOR|PALADIN|HUNTER|ROGUE|MAGE|WARLOCK|", -- Swords
    [8] = "|WARRIOR|PALADIN|HUNTER|",
    [10] = "|WARRIOR|HUNTER|PRIEST|SHAMAN|MAGE|WARLOCK|DRUID|", -- Staves
    [13] = "|WARRIOR|HUNTER|ROGUE|SHAMAN|DRUID|", -- Fist weapons
    [15] = "|WARRIOR|HUNTER|ROGUE|PRIEST|SHAMAN|MAGE|WARLOCK|DRUID|", -- Daggers
    [16] = "|WARRIOR|HUNTER|ROGUE|", -- Thrown
    [18] = "|WARRIOR|HUNTER|ROGUE|", -- Crossbows
    [19] = "|PRIEST|MAGE|WARLOCK|", -- Wands
}

local function GearIsUsable(itemID, equipLoc, classID, subclass, playerClass)
    if not maxArmor[playerClass] then return true end
    local restriction = addon.GetClassRestriction(itemID)
    if restriction and bit.band(restriction, addon.classBits[playerClass] or 0) == 0 then return false end
    local classes
    if classID == armorClass and equipLoc ~= "INVTYPE_CLOAK" then
        if subclass and subclass >= 1 and subclass <= 4 then return subclass <= maxArmor[playerClass] end
        classes = armorRestrictions[subclass]
    elseif classID == weaponClass then
        classes = weaponRestrictions[subclass]
    end
    return not classes or classes:find("|" .. playerClass .. "|", 1, true) ~= nil
end

-- Whether a class can learn a weapon type (an item subclass, such as 1 for two-handed axes).
function addon.ClassUsesWeapon(subclass, classToken)
    local classes = weaponRestrictions[subclass]
    return not classes or classes:find("|" .. classToken .. "|", 1, true) ~= nil
end

-- Whether a class can wear an armor type (an item subclass, such as 4 for plate or 6 for shields).
function addon.ClassUsesArmor(subclass, classToken)
    if not maxArmor[classToken] then return true end
    if subclass >= 1 and subclass <= 4 then return subclass <= maxArmor[classToken] end
    local classes = armorRestrictions[subclass]
    return not classes or classes:find("|" .. classToken .. "|", 1, true) ~= nil
end

function addon.GetInventoryInfo(itemID)
    if inventoryByID[itemID] == nil then
        local knownID, _, _, equipLoc, icon, classID, subclass = GetItemInfoInstant(itemID)
        local slots = inventorySlots[equipLoc]
        local _, playerClass = UnitClass("player")
        local usable = not slots or GearIsUsable(itemID, equipLoc, classID, subclass, playerClass)
        inventoryByID[itemID] = {
            slot = slots and slotByKey[slots[1]],
            label = slots and (slots.label or slotByKey[slots[1]].name),
            slots = slots,
            equipLoc = equipLoc,
            icon = icon,
            classID = classID,
            subclassID = subclass,
            usable = usable,
            dualWield = addon.CanDualWield(playerClass),
        }
        -- exists is false when the client has never heard of the item (a later expansion's or season's item
        -- in the loot tables), and stays nil when the client can't say.
        if addon.api.GetItemInfoInstant then inventoryByID[itemID].exists = knownID ~= nil end
    end
    return inventoryByID[itemID]
end

function addon.CanClassUseGear(item, inventory, classToken)
    if not inventory.slots or not addon.IsSetVisible(item, classToken) then return false end
    if not classToken then return inventory.usable end
    local checks = inventory.classChecks
    if not checks then
        checks = {}
        inventory.classChecks = checks
    end
    if checks[classToken] == nil then
        checks[classToken] = GearIsUsable(item.id, inventory.equipLoc, inventory.classID, inventory.subclassID, classToken)
    end
    return checks[classToken]
end

-- Whether a piece is the armor type a class wears at 60 (plate for a warrior, leather for a rogue...).
-- Cloaks, jewelry, shields, weapons and anything else without an armor type always count.
function addon.IsClassArmorType(inventory, classToken)
    local subclass = inventory.subclassID
    if inventory.classID ~= armorClass or inventory.equipLoc == "INVTYPE_CLOAK" or not maxArmor[classToken]
        or not subclass or subclass < 1 or subclass > 4 then
        return true
    end
    return subclass == maxArmor[classToken]
end

-- A token that turns into gear (a tier token, a raid head, a class book) sits with the gear.
function addon.IsGearToken(itemID)
    local rewards = addon.GetTokenRewards and addon.GetTokenRewards(itemID)
    if not rewards then return false end
    if rewards.isGear == nil then
        rewards.isGear = false
        for _, rewardID in ipairs(rewards) do
            if addon.GetInventoryInfo(rewardID).slots then
                rewards.isGear = true
                break
            end
        end
    end
    return rewards.isGear
end

-- Within a boss (or a whole list), gear comes first and everything else (quest items, reagents) follows under a
-- small "Other drops" heading, keeping each part's own order. Recipes the crafting codex knows come last under
-- "Recipes", as codex rows (recipe, what it makes, materials) with their own captions. recipeMode is "drops" on a
-- page whose boss or source is already named above, "list" where each row needs its own Source. Appends to out.
local function IsGearRow(item)
    return addon.GetInventoryInfo(item.id).slots ~= nil or addon.IsGearToken(item.id)
end

-- Gear, other drops and (when codex is given) recipes, each in the list's own order. Mounts, companions and the like
-- stay in one list.
local function SplitDrops(items, codex)
    local gear, others, recipes = {}, {}, {}
    for _, item in ipairs(items) do
        if IsGearRow(item) and not addon.collections.IsPlain(item) then
            gear[#gear + 1] = item
        elseif codex and codex.CraftForRecipe(item.id) then
            recipes[#recipes + 1] = item
        else
            others[#others + 1] = item
        end
    end
    return gear, others, recipes
end

-- "Other drops" gets its heading unless everything listed is other drops. On a Collections page it says "Other items",
-- or nothing where the items are all of a kind (mounts, holiday treats).
local function AppendGearAndOther(out, gear, others, total)
    for _, item in ipairs(gear) do out[#out + 1] = item end
    if #others == 0 then return end
    if #others < total and not addon.collections.IsPlain(others[1]) then
        out[#out + 1] = { isHeader = true, isSubHeader = true, count = #others,
            title = others[1].category == "Collections" and "Other items" or "Other drops" }
    end
    for _, item in ipairs(others) do out[#out + 1] = item end
end

local function AppendRecipes(out, recipes, recipeMode)
    if #recipes == 0 then return end
    out[#out + 1] = { isHeader = true, isSubHeader = true, title = "Recipes",
        countText = #recipes == 1 and "1 recipe" or (#recipes .. " recipes") }
    -- The recipes are a table of their own, with their own column names.
    out[#out + 1] = { isCraftCaptions = true, mode = recipeMode, extent = 22 }
    for _, item in ipairs(recipes) do addon.codex.AppendRecipe(out, item, recipeMode) end
end

function addon.AppendGearThenOther(out, items, recipeMode)
    local gear, others, recipes = SplitDrops(items, recipeMode and addon.codex)
    AppendGearAndOther(out, gear, others, #items)
    AppendRecipes(out, recipes, recipeMode)
    return out
end

-- A boss whose loot depends on something (which of the Bug Trio dies last, which Twin Emperor, which chest
-- in the vault) lists each part under its own small heading, in the loot data's order, after the boss's own
-- drops. Within a part, gear still comes first. Recipes from every part come last. See addon.GetDropGroup.
function addon.AppendBossItems(out, items)
    local codex = addon.codex
    local parts, order, plain, recipes = {}, {}, {}, {}
    for _, item in ipairs(items) do
        local group = addon.GetDropGroup(item)
        if codex and codex.CraftForRecipe(item.id) then
            recipes[#recipes + 1] = item
        elseif group then
            if not parts[group] then
                parts[group] = {}
                order[#order + 1] = group
            end
            table.insert(parts[group], item)
        else
            plain[#plain + 1] = item
        end
    end
    local gear, others = SplitDrops(plain)
    AppendGearAndOther(out, gear, others, #plain + (#order == 0 and #recipes or 0))
    table.sort(order, function(a, b) return a.order < b.order end)
    for _, group in ipairs(order) do
        local part = parts[group]
        out[#out + 1] = { isHeader = true, isSubHeader = true, title = group.heading, count = #part }
        local partGear, partOthers = SplitDrops(part)
        for _, item in ipairs(partGear) do out[#out + 1] = item end
        for _, item in ipairs(partOthers) do out[#out + 1] = item end
    end
    -- A boss page needn't say where its recipes come from; a Collections page does.
    AppendRecipes(out, recipes, #recipes > 0 and recipes[1].category == "Collections" and "list" or "drops")
    return out
end

-- Instances with two halves list their bosses by side in the boss panel and in the boss list. Bosses are named
-- (a data rebuild may renumber sources); anything not named (trash, plans) is on both sides.
local instanceSides = {
    Stratholme = {
        sides = { { key = "live", name = "Live side" }, { key = "undead", name = "Undead side" },
            { key = "both", name = "Both sides" } },
        live = { "Skul", "Stratholme Courier", "Hearthsinger Forresten", "The Unforgiven", "Postmaster Malown",
            "Timmy the Cruel", "Malor the Zealous", "Crimson Hammersmith", "Cannon Master Willey", "Archivist Galford",
            "Balnazzar", "Sothos and Jarien's Heirlooms - Tier 0.5 Sets" },
        undead = { "Magistrate Barthilas", "Stonespine", "Baroness Anastari", "Black Guard Swordsmith", "Nerub'enkan",
            "Maleki the Pallid", "Ramstein the Gorger", "Baron Rivendare", "Atiesh", "Balzaphon" },
    },
}

local function SideLayout(collectionKey)
    local layout = collectionKey and instanceSides[collectionKey]
    if layout and not layout.byName then
        layout.byName, layout.byKey = {}, {}
        for _, side in ipairs(layout.sides) do
            layout.byKey[side.key] = side
            for _, name in ipairs(layout[side.key] or {}) do layout.byName[name] = side.key end
        end
    end
    return layout
end

-- An instance's sources grouped by side, in side order ({ { key, name, sources }, ... }), or nil for an instance
-- without sides. Sources keep their own order within a side.
function addon.GetSourceSides(collectionKey, sources)
    local layout = SideLayout(collectionKey)
    if not layout then return nil end
    local groups, byKey = {}, {}
    for _, side in ipairs(layout.sides) do
        byKey[side.key] = { key = side.key, name = side.name, sources = {} }
    end
    for _, source in ipairs(sources or {}) do
        table.insert(byKey[layout.byName[source.name] or "both"].sources, source)
    end
    for _, side in ipairs(layout.sides) do
        if #byKey[side.key].sources > 0 then groups[#groups + 1] = byKey[side.key] end
    end
    return groups
end

-- "Live side" for a Stratholme boss, nil elsewhere.
function addon.GetSourceSideName(collectionKey, sourceName)
    local layout = SideLayout(collectionKey)
    if not layout then return nil end
    return layout.byKey[layout.byName[sourceName] or "both"].name
end

function addon.ClearGearIndex()
    inventoryByID = {}
    scan = nil
end

local function AddEntries(entries)
    for _, entry in ipairs(entries) do
        local inventory = addon.GetInventoryInfo(entry.id)
        if inventory.slots then
            local gear = scan.byItem[entry.id]
            if not gear then
                gear = {
                    id = entry.id, collection = entry.collection, source = entry.source,
                    setClassMask = entry.setClassMask, referenceOnly = entry.referenceOnly, sources = {},
                    category = entry.category, catalogKey = entry.catalogKey, sourceIndex = entry.sourceIndex,
                    externalSource = entry.externalSource, isTrash = entry.isTrash,
                    questReward = entry.questReward,
                }
                scan.byItem[entry.id] = gear
                scan.allItems[#scan.allItems + 1] = gear
            end
            local key = entry.collection .. "\n" .. entry.source
            if not gear.sources[key] then
                gear.sources[key] = true
                if gear.referenceOnly and not entry.referenceOnly then
                    gear.collection, gear.source, gear.referenceOnly = entry.collection, entry.source, nil
                    gear.category, gear.catalogKey, gear.sourceIndex = entry.category, entry.catalogKey, entry.sourceIndex
                    gear.externalSource, gear.isTrash = entry.externalSource, entry.isTrash
                    gear.questReward = entry.questReward
                    table.insert(gear.sources, 1, entry)
                else
                    gear.sources[#gear.sources + 1] = entry
                end
            end
        end
    end
end

local function AddCollection(collection)
    local entries, _, issue = addon.GetCollectionItems(collection)
    if not entries then
        scan.failures = scan.failures + 1
        scan.firstIssue = scan.firstIssue or issue
        return
    end
    scan.catalogs = scan.catalogs + 1
    AddEntries(entries)
end

function addon.IndexGearStep()
    if not scan then
        scan = { category = 1, index = 1, catalogs = 0, failures = 0, byItem = {}, allItems = {} }
    end
    -- The indexing ticker can switch from the search index to this one after this one finished (search, then
    -- By Class & Spec): there's nothing left to do then.
    if scan.done then return end
    if not addon.api.GetItemInfoInstant then
        scan.done = true
        scan.firstIssue = "This client does not expose equipment slots."
        return
    end

    -- Spread the catalog work across frames. Item data is requested separately for the selected slot.
    for _ = 1, CATALOGS_PER_STEP do
        local category = gearCategories[scan.category]
        if not category then
            local supplemental = {}
            for _, item in ipairs(addon.GetSupplementalItems()) do
                if not scan.byItem[item.id] then supplemental[#supplemental + 1] = item end
            end
            AddEntries(supplemental)
            -- The lookup is only needed while scanning.
            scan.byItem, scan.done = nil, true
            return
        end
        if not scan.collections then
            local collections, issue = addon.GetCollections(category)
            scan.collections = collections or {}
            if not collections then
                scan.failures = scan.failures + 1
                scan.firstIssue = scan.firstIssue or issue
            end
        end
        local collection = scan.collections[scan.index]
        if collection then
            AddCollection(collection)
            scan.index = scan.index + 1
        else
            scan.category = scan.category + 1
            scan.index = 1
            scan.collections = nil
        end
    end
end

-- Every piece of gear in the loot tables, for By Class & Spec, and the scan's progress.
function addon.GetIndexedSpecGear()
    if not scan then return {}, scan end
    return scan.allItems, scan
end
