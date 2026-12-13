local _, addon = ...

-- Saved data -------------------------------------------------------------------------------------
-- Every saved table carries a schema version, so later changes to its shape migrate once, in order.
local SCHEMA_VERSION = 7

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

function addon.GetCharacterData()
    if type(LootiqueCharacterDB) ~= "table" then LootiqueCharacterDB = {} end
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
    local rosterVersion = tonumber(LootiqueRosterDB.version) or 0
    for _, profile in pairs(LootiqueRosterDB.characters) do
        if type(profile) == "table" then
            if rosterVersion < 4 then addon.RenameSavedCatalogs(profile.items) end
            if rosterVersion < 5 then profile.bisFocus = nil end
            if rosterVersion < 7 then addon.MigrateSpecChoice(profile, "specKey", "pveRole") end
        end
    end
    data.version = SCHEMA_VERSION
    LootiqueRosterDB.version = SCHEMA_VERSION
    if addon.MigrateCustomLists then addon.MigrateCustomLists() end
end
