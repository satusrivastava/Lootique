local _, addon = ...

-- Saved data -------------------------------------------------------------------------------------
-- Every saved table carries a schema version, so later changes to its shape migrate once, in order.
local SCHEMA_VERSION = 11

-- 0.10.28 gave a few catalogs plain names. Saved items carry the name of the catalog (and page) they came
-- from, so the old names are swapped on every list: this character's, the alts' copies and the custom lists.
local RENAMED_CATALOGS = {
    ["|cffffffffROGUE|r"] = "Poisons", ["Childrens Week"] = "Children's Week", ["Legendarys"] = "Legendaries",
    ["Tabard"] = "Tabards", ["Misc Sets"] = "Other sets", ["Silithus Abyssal"] = "Abyssal Council",
}
local RENAMED_SOURCES = { ["Childrens Week"] = "Children's Week", ["Legendarys"] = "Legendaries" }

function addon.RenameSavedCatalogs(items)
    if type(items) ~= "table" then return end
    for _, entry in pairs(items) do
        if type(entry) == "table" then
            local catalog = type(entry.collection) == "string" and RENAMED_CATALOGS[entry.collection]
            if catalog then
                entry.collection = catalog
                if type(entry.source) == "string" and RENAMED_SOURCES[entry.source] then
                    entry.source = RENAMED_SOURCES[entry.source]
                end
            end
        end
    end
end

-- 1.4.3 gave the Collections catalogs and their sections consistent names. Saved items carry the catalog key, so
-- the key says which catalog an old name belongs to (items saved before keys were stored match by the old name).
local RENAMED_COLLECTIONS = {
    AQSets = { "Ahn'Qiraj Sets", "Ahn'Qiraj sets" }, DungeonSets = { "Dungeon Sets", "Dungeon sets" },
    TierSets = { "Tier Sets", "Tier sets" }, ZGSets = { "Zul'Gurub Sets", "Zul'Gurub sets" },
    WorldEpics = { "World Epics", "World drops" },
}
local RENAMED_SECTIONS = {
    AQSets = { ["Ahn'Qiraj 20 Sets"] = "Ahn'Qiraj 20 sets", ["Ahn'Qiraj 40 Sets"] = "Ahn'Qiraj 40 sets" },
    DungeonSets = { ["Dungeon Set 1"] = "Dungeon set 1", ["Dungeon Set 2"] = "Dungeon set 2" },
    TierSets = { ["Tier 1 Sets"] = "Tier 1 sets", ["Tier 2 Sets"] = "Tier 2 sets", ["Tier 2.5 Sets"] = "Tier 2.5 sets",
        ["Tier 3 Sets"] = "Tier 3 sets" },
    ZGSets = { ["Zul'Gurub Sets"] = "Class sets", ["Misc Sets"] = "Other sets" },
    MiscSets = { ["Misc Sets"] = "Weapons and trinkets" },
    Darkmoon = { ["Darkmoon Faire"] = "Ticket prizes", ["Classic"] = "Card decks" },
    Halloween = { ["Hallow's End - Misc"] = "Other", ["Hallow's End - Wands"] = "Wands", ["Hallow's End - Masks"] = "Masks" },
    WinterVeil = { ["Misc"] = "Other" },
    ScourgeInvasion = { ["Scourge Invasion"] = "Argent Dawn rewards", ["Stratholme - Balzaphon"] = "Balzaphon (Stratholme)",
        ["Scholomance - Lord Blackwood"] = "Lord Blackwood (Scholomance)", ["Dire Maul - Revanchion"] = "Revanchion (Dire Maul)",
        ["Scarlet Monastery - Graveyard - Scorn"] = "Scorn (SM: Graveyard)", ["Shadowfang Keep - Sever"] = "Sever (Shadowfang Keep)",
        ["Razorfen Downs - Lady Falther'ess"] = "Lady Falther'ess (Razorfen Downs)" },
    Legendarys = { ["Quest Item"] = "Quest items" },
    Mounts = { ["Faction Mounts"] = "Faction mounts" },
    Tabards = { ["Tabard"] = "Drops" },
    WorldEpics = { ["One-Handed Weapons"] = "Epic one-hand weapons", ["Two-Handed Weapons"] = "Epic two-hand weapons",
        ["Ranged Weapons & Shield"] = "Epic ranged and shields", ["Trinket & Finger & Neck"] = "Epic rings, necks, trinkets",
        ["Equip"] = "Epic armor" },
}
-- The catalog names these sections sit in, for items saved without a key (names as they were before 1.4.3).
local SECTION_CATALOG_NAMES = {
    MiscSets = "Other sets", Darkmoon = "Darkmoon Faire", Halloween = "Hallow's End", WinterVeil = "Feast of Winter Veil",
    ScourgeInvasion = "Scourge Invasion", Legendarys = "Legendaries", Mounts = "Mounts", Tabards = "Tabards",
}

function addon.RenameSavedCollections(items)
    if type(items) ~= "table" then return end
    for _, entry in pairs(items) do
        if type(entry) == "table" and type(entry.collection) == "string" then
            local key = type(entry.catalogKey) == "string" and entry.catalogKey or nil
            if not key then
                for catalogKey, names in pairs(RENAMED_COLLECTIONS) do
                    if entry.collection == names[1] then key = catalogKey end
                end
                for catalogKey, name in pairs(SECTION_CATALOG_NAMES) do
                    if entry.collection == name then key = catalogKey end
                end
            end
            local names = key and RENAMED_COLLECTIONS[key]
            if names and entry.collection == names[1] then entry.collection = names[2] end
            local sections = key and RENAMED_SECTIONS[key]
            if sections and type(entry.source) == "string" and sections[entry.source] then
                entry.source = sections[entry.source]
            end
        end
    end
end

-- 0.10.30 merged and renamed some specs, and 1.1.0 renamed the Rogue builds (SpecBrowser.lua addon.renamedSpecs).
-- A saved spec choice moves to its new view, and the guide it follows moves with it; a guide saved without a spec
-- moves too. A Rogue saved before 0.10.30 with a guide but no spec gets Backstab, the first build in the list.
function addon.MigrateSpecChoice(holder, specField, guideField)
    if type(holder) ~= "table" then return end
    local specKey = holder[specField]
    if type(specKey) == "string" and addon.renamedSpecs[specKey] then specKey = addon.renamedSpecs[specKey] end
    local spec = type(specKey) == "string" and addon.GetSpecByKey(specKey)
    local guide = holder[guideField]
    if spec then
        holder[specField], holder[guideField] = spec.key, spec.bisRole
    elseif guide == "rogue-dps" then
        holder[guideField] = "rogue-backstab"
    elseif type(guide) == "string" and addon.renamedSpecs[guide] then
        local renamed = addon.GetSpecByKey(addon.renamedSpecs[guide])
        if renamed then holder[guideField] = renamed.bisRole end
    end
end

local function CopyTable(source)
    local copy = {}
    for key, value in pairs(source) do copy[key] = type(value) == "table" and CopyTable(value) or value end
    return copy
end

-- 1.2.0 made 1.1.0's 80% window scale the new 100%. A scale picked in Settings keeps exactly its look: 90% becomes
-- 112.5%, 110% becomes 137.5%, 120% becomes 150%. The old default (100%, saved as nothing) takes the new, smaller
-- default, which is the point of the change.
local OLD_BASE_SCALE = 0.8
function addon.MigrateWindowScale(settings)
    local old = tonumber(settings.windowScale)
    local scale = old and old / OLD_BASE_SCALE
    settings.windowScale = scale and math.abs(scale - 1) > 0.001 and scale or nil
end

-- True from the first login on a character that has no saved Lootique data. Other login handlers may read (and so
-- create) the data before MigrateSavedData runs, so this is noted here, where it's made.
local newCharacter = false

function addon.GetCharacterData()
    if type(LootiqueCharacterDB) ~= "table" then LootiqueCharacterDB, newCharacter = {}, true end
    return LootiqueCharacterDB
end

function addon.GetRoster()
    if type(LootiqueRosterDB) ~= "table" then LootiqueRosterDB = {} end
    if type(LootiqueRosterDB.characters) ~= "table" then LootiqueRosterDB.characters = {} end
    return LootiqueRosterDB.characters
end

-- Runs at login, before anything reads the saved data.
function addon.MigrateSavedData()
    local data = addon.GetCharacterData()
    addon.GetRoster()

    local version = tonumber(data.version) or 0
    if version < 1 and type(data.settings) == "table" then
        -- The BiS picker for any class went away with By Slot in 0.10.3. A spec saved from another class
        -- (or "All classes / specs") must not keep steering notes and new custom lists.
        local settings = data.settings
        local specKey = settings.slotSpecKey
        local spec = type(specKey) == "string" and addon.GetSpecByKey(addon.renamedSpecs[specKey] or specKey)
        local _, classToken = UnitClass("player")
        if not spec or spec.classToken ~= classToken then settings.slotSpecKey = nil end
        if type(settings.browserPage) == "table" and settings.browserPage.view == "slots" then
            settings.browserPage = { view = "spec" }
        end
    end
    if version < 2 and type(data.settings) == "table" then
        -- 0.10.25: the tooltip line always leaves out items you already have, so the option that kept them
        -- ("Include items you already have") is gone along with its saved choice.
        data.settings.tooltipAcquired = nil
    end
    if version < 3 and type(data.settings) == "table" then
        -- 0.10.26: one "Magic resistance" stat became one per element. Excluding any resistance is the same as
        -- excluding each element; requiring "any resistance" has no single match any more, so it is dropped.
        for _, field in ipairs({ "browserFilters", "listBrowserFilters" }) do
            local filters = data.settings[field]
            if type(filters) == "table" then
                if type(filters.requireStats) == "table" then filters.requireStats.resistance = nil end
                if type(filters.excludeStats) == "table" and filters.excludeStats.resistance then
                    filters.excludeStats.resistance = nil
                    for _, key in ipairs({ "fireRes", "frostRes", "natureRes", "shadowRes", "arcaneRes" }) do
                        filters.excludeStats[key] = true
                    end
                end
            end
        end
    end
    if version < 4 then addon.RenameSavedCatalogs(data.items) end
    if version < 5 and type(data.settings) == "table" then
        -- 0.10.29: By Class & Spec is PvE only (PvP became item notes), so the PvE / PvP choice is gone.
        data.settings.bisFocus = nil
    end
    if version < 7 and type(data.settings) == "table" then
        -- 0.10.30: one DPS view for Hunters, Mages and Warlocks, Holy / Disc for Priests, weapon builds for Rogues.
        -- 1.1.0: the Rogue builds Dagger and Sword became Backstab and Sinister Strike.
        addon.MigrateSpecChoice(data.settings, "slotSpecKey", "pveRole")
        local page = data.settings.browserPage
        if type(page) == "table" and type(page.spec) == "string" then
            page.spec = addon.renamedSpecs[page.spec] or page.spec
        end
    end
    if version < 8 and type(data.settings) == "table" then
        addon.MigrateWindowScale(data.settings)
        -- 1.2.0: By Class & Spec keeps its own filters instead of sharing the Browse tabs'. Both start from the
        -- selections they shared, so nothing picked before is lost.
        local filters = data.settings.browserFilters
        if type(filters) == "table" and data.settings.specBrowserFilters == nil then
            data.settings.specBrowserFilters = CopyTable(filters)
        end
    end
    if version < 9 and type(data.settings) == "table" then
        -- 1.4.2: the green upgrade arrow is gone, and so is its setting.
        data.settings.upgradeArrows = nil
    end
    if version < 10 then addon.RenameSavedCollections(data.items) end
    if version < 11 and not newCharacter then
        -- 1.5.1: Midnight Ledger became the default theme. Ledger, the old default, was saved as nothing, so a
        -- character that already used Lootique without another theme keeps Ledger.
        if type(data.settings) ~= "table" then data.settings = {} end
        if data.settings.theme == nil then data.settings.theme = "ledger" end
    end
    local rosterVersion = tonumber(LootiqueRosterDB.version) or 0
    for _, profile in pairs(LootiqueRosterDB.characters) do
        if type(profile) == "table" then
            if rosterVersion < 4 then addon.RenameSavedCatalogs(profile.items) end
            if rosterVersion < 5 then profile.bisFocus = nil end
            if rosterVersion < 7 then addon.MigrateSpecChoice(profile, "specKey", "pveRole") end
            if rosterVersion < 10 then addon.RenameSavedCollections(profile.items) end
        end
    end
    data.version = SCHEMA_VERSION
    LootiqueRosterDB.version = SCHEMA_VERSION
    if addon.MigrateCustomLists then addon.MigrateCustomLists() end
end
