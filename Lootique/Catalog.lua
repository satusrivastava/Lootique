local _, addon = ...

-- Lootique's item catalog. Loot tables ship in the load-on-demand Lootique_Data addon, built by
-- tools/build.lua. Item names, icons, stats and quality still come from the game client.
addon.categories = {
    { name = "Dungeons", kind = "dungeons", allLabel = "All dungeons" },
    { name = "Raids", kind = "raids", default = "MoltenCore", allLabel = "All raids" },
    -- Quest reward gear, one catalog per level range and one page per quest. Opens near your level, like dungeons.
    { name = "Quests", byLevel = true, sourceTitle = "Quests", otherLabel = "Other levels" },
    -- Collections are listed under headers (1.4.3). A catalog missing from every group goes under "Other" at the end.
    { name = "Collections", groups = {
        { label = "Gear sets", keys = { "DungeonSets", "TierSets", "ZGSets", "AQSets", "MiscSets" } },
        { label = "Special gear", keys = { "Legendarys", "WorldEpics", "ClassQuests" } },
        { label = "Collectibles", keys = { "Mounts", "Companions", "Tabards" } },
        { label = "Useful items", keys = { "Keys", "Librams", "Bags" } },
        { label = "Holidays", keys = { "LunarFestival", "Valentineday", "Noblegarden", "ChildrensWeek",
            "MidsummerFestival", "HarvestFestival", "Halloween", "WinterVeil" } },
        { label = "World activities", keys = { "Darkmoon", "GurubashiArena", "FishingExtravaganza", "SilithusAbyssal",
            "ElementalInvasions", "ScourgeInvasion", "AQOpening" } },
    } },
    -- Shown as "Professions" (1.3.1); the name stays "Crafting" because Lootique Data, saved pages and wish list
    -- entries use it.
    { name = "Crafting", label = "Professions" },
    { name = "Reputation" },
    { name = "PvP" },
}

-- The name a catalog tab shows: its label, or its name. Search asks for it on every item, so it's a lookup.
local categoryLabels = {}
for _, category in ipairs(addon.categories) do categoryLabels[category.name] = category.label or category.name end
function addon.CategoryLabel(name)
    return categoryLabels[name] or name
end

local CLASS_BITS = {
    WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16,
    SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024,
}
addon.classBits = CLASS_BITS

local DATA_ADDON = "Lootique_Data"
local loadIssue
local setMasks, classMasks
local globalSearchScan

local function ParseMasks(text)
    local masks = {}
    for id, mask in (text or ""):gmatch("(%d+):(%d+)") do masks[tonumber(id)] = tonumber(mask) end
    return masks
end

-- Load the data addon the first time anything needs it.
local function GetData()
    if LootiqueData then return LootiqueData end
    if loadIssue then return nil, loadIssue end
    local loaded, reason = addon.api.LoadAddOn(DATA_ADDON)
    if not loaded or type(LootiqueData) ~= "table" then
        local why = reason and _G["ADDON_" .. reason] or reason or "missing"
        loadIssue = "Enable Lootique Data in the AddOns list to browse items (" .. tostring(why) .. ")."
        return nil, loadIssue
    end
    return LootiqueData
end

local function GetMasks()
    if not setMasks then
        local data = GetData()
        if not data then return {}, {} end
        setMasks, classMasks = ParseMasks(data.setMasks), ParseMasks(data.classMasks)
    end
    return setMasks, classMasks
end

-- Tokens and what they turn into: tier tokens, raid heads, class books, librams. Lootique Data lists them as
-- "token:reward,reward;..."; the raid quest rewards in QuestRewards.lua are merged in as well.
local tokenRewards, rewardTokens
local function GetTokens()
    if not tokenRewards then
        local data = GetData()
        if not data then return {}, {} end
        tokenRewards, rewardTokens = {}, {}
        local function Add(tokenID, rewardID)
            if tokenID == rewardID then return end
            local rewards = tokenRewards[tokenID]
            if not rewards then
                rewards = {}
                tokenRewards[tokenID] = rewards
            end
            for _, known in ipairs(rewards) do
                if known == rewardID then return end
            end
            rewards[#rewards + 1] = rewardID
            local tokens = rewardTokens[rewardID]
            if not tokens then
                tokens = {}
                rewardTokens[rewardID] = tokens
            end
            tokens[#tokens + 1] = tokenID
        end
        if type(data.tokens) == "string" then
            for token, list in data.tokens:gmatch("(%d+):([%d,]+)") do
                for reward in list:gmatch("%d+") do Add(tonumber(token), tonumber(reward)) end
            end
        end
        for tokenID, reward in pairs(addon.GetAllRaidQuestRewards and addon.GetAllRaidQuestRewards() or {}) do
            for _, rewardID in ipairs(reward.items) do Add(tokenID, rewardID) end
        end
    end
    return tokenRewards, rewardTokens
end

-- The items a token turns into, or nil for anything that isn't a token.
function addon.GetTokenRewards(itemID)
    return (GetTokens())[itemID]
end

-- The tokens that turn into this item, or nil.
function addon.GetRewardTokens(itemID)
    return (select(2, GetTokens()))[itemID]
end

-- Split loot -------------------------------------------------------------------------------------
-- Some pages hold loot that depends on something: which of the Bug Trio dies last, which Twin Emperor,
-- which chest in the Blackrock Depths vault. Lootique Data gives those pages groups of
-- { heading, source text, "item,item,..." } (tools/loot_groups.py). A token's rewards share its group.
local dropGroups

function addon.GetDropGroup(entry)
    if not entry or not entry.catalogKey or not entry.sourceIndex then return end
    if not dropGroups then
        local data = LootiqueData
        if type(data) ~= "table" or type(data.categories) ~= "table" then return end
        dropGroups = {}
        for _, category in ipairs(data.categories) do
            for _, collection in ipairs(category.collections or {}) do
                for _, source in ipairs(collection.sources or {}) do
                    if type(source.groups) == "table" then
                        local byItem = {}
                        dropGroups[collection.key .. "#" .. source.index] = byItem
                        for order, raw in ipairs(source.groups) do
                            local group = { heading = raw[1], sourceText = raw[2] ~= "" and raw[2] or nil, order = order }
                            for id in tostring(raw[3]):gmatch("%d+") do
                                local itemID = tonumber(id)
                                byItem[itemID] = group
                                for _, rewardID in ipairs(addon.GetTokenRewards(itemID) or {}) do
                                    byItem[rewardID] = byItem[rewardID] or group
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    local byItem = dropGroups[entry.catalogKey .. "#" .. entry.sourceIndex]
    return byItem and (byItem[entry.id] or (entry.fromToken and byItem[entry.fromToken]))
end

-- Classes able to use an item, as a class bit mask, when the item lists a class requirement.
function addon.GetClassRestriction(itemID)
    local _, restrictions = GetMasks()
    return restrictions[itemID]
end

function addon.ClearCatalogCache()
    globalSearchScan = nil
    tokenRewards, rewardTokens = nil, nil
    for _, category in ipairs(addon.categories) do
        for _, collection in ipairs(category.collections or {}) do
            collection.items, collection.sources = nil, nil
            collection.allClassItems, collection.allClassSources = nil, nil
            collection.playerClass = nil
        end
        category.collections = nil
        category.allItems = nil
        category.allClassInstanceItems = nil
    end
end

function addon.IsSetVisible(entry, classToken)
    local mask = entry.setClassMask
    if mask == nil then
        mask = GetMasks()[entry.id] or 0
        entry.setClassMask = mask
    end
    local classBit = CLASS_BITS[classToken or select(2, UnitClass("player"))]
    return type(mask) ~= "number" or mask == 0 or not classBit or bit.band(mask, classBit) ~= 0
end

function addon.GetCollections(category)
    if category.collections then return category.collections end
    local data, issue = GetData()
    if not data then return nil, issue end
    for _, stored in ipairs(data.categories) do
        if stored.name == category.name then
            local collections = {}
            for _, raw in ipairs(stored.collections) do
                collections[#collections + 1] = {
                    key = raw.key, name = raw.name, category = category.name, raw = raw,
                    minLevel = raw.minLevel, startLevel = raw.startLevel, maxLevel = raw.maxLevel,
                }
            end
            if category.kind == "dungeons" or category.byLevel then
                -- By the level range shown beside each dungeon: start level, then top level, then name.
                local order = {}
                for index, collection in ipairs(collections) do order[collection] = index end
                local function Start(c) return c.startLevel or c.minLevel or 0 end
                table.sort(collections, function(a, b)
                    if Start(a) ~= Start(b) then return Start(a) < Start(b) end
                    if (a.maxLevel or 0) ~= (b.maxLevel or 0) then return (a.maxLevel or 0) < (b.maxLevel or 0) end
                    if a.name ~= b.name then return a.name < b.name end
                    return order[a] < order[b]
                end)
            end
            category.collections = collections
            return collections
        end
    end
    return nil, "Lootique Data has no catalog for " .. category.name .. "."
end

-- Turn a collection's compact item strings into rows. Items marked a or h belong to one faction.
local function ReadAllClassItems(collection)
    if collection.allClassItems then return collection.allClassItems, collection.allClassSources end
    local masks = GetMasks()
    local skip = UnitFactionGroup("player") == "Horde" and "a" or "h"
    local items, sources = {}, {}
    for _, raw in ipairs(collection.raw.sources) do
        -- The battleground pages come from the loot data without names; they are its reputation tiers,
        -- highest first.
        if raw.name == "Unknown" and collection.category == "PvP" then
            raw.name = ({ "Exalted", "Revered", "Honored", "Friendly" })[raw.index] or raw.name
        end
        local seen = {}
        local referenceOnly = raw.ref or nil
        local function AddRow(itemID, questReward)
            if seen[itemID] then
                if questReward then seen[itemID].questReward = questReward end
                return
            end
            local item = {
                id = itemID, collection = collection.name, source = raw.name, sourceIndex = raw.index,
                setClassMask = masks[itemID] or 0, referenceOnly = referenceOnly, isTrash = raw.trash,
                legacyName = raw.legacyName, category = collection.category, catalogKey = collection.key,
                questReward = questReward,
            }
            seen[itemID] = item
            items[#items + 1] = item
        end
        for faction, id in raw.items:gmatch("(%a?)(%d+)") do
            if faction ~= skip then
                local itemID = tonumber(id)
                AddRow(itemID)
                if collection.category == "Raids" and not referenceOnly then
                    local reward = addon.GetRaidQuestRewards(itemID)
                    if reward then
                        for _, rewardID in ipairs(reward.items) do AddRow(rewardID, reward) end
                    end
                end
            end
        end
        if next(seen) then
            sources[#sources + 1] = { index = raw.index, name = raw.name, legacyName = raw.legacyName, isTrash = raw.trash,
                classToken = raw.class }
        end
    end
    collection.allClassItems, collection.allClassSources = items, sources
    return items, sources
end

local function ReadCollectionItems(collection, allClasses, focusedItemID)
    local items, sources = ReadAllClassItems(collection)
    if allClasses then return items, sources end

    local _, playerClass = UnitClass("player")
    if not focusedItemID and collection.items and collection.playerClass == playerClass then
        return collection.items, collection.sources
    end

    local visibleItems, visibleSources, visibleSourceIndices = {}, {}, {}
    for _, item in ipairs(items) do
        if item.id == focusedItemID or item.isTrash or addon.IsSetVisible(item, playerClass) then
            visibleItems[#visibleItems + 1] = item
            visibleSourceIndices[item.sourceIndex] = true
        end
    end
    for _, source in ipairs(sources) do
        if visibleSourceIndices[source.index] then visibleSources[#visibleSources + 1] = source end
    end

    if not focusedItemID then
        collection.items, collection.sources, collection.playerClass = visibleItems, visibleSources, playerClass
    end
    return visibleItems, visibleSources
end

local function GetCollectionItems(collection, allClasses, focusedItemID)
    local ok, items, sources = pcall(ReadCollectionItems, collection, allClasses, focusedItemID)
    if ok then return items, sources end
    return nil, nil, "The items for " .. collection.name .. " could not be read."
end

function addon.GetCollectionItems(collection, allClasses)
    return GetCollectionItems(collection, allClasses)
end

function addon.GetFocusedCollectionItems(collection, itemID)
    return GetCollectionItems(collection, false, itemID)
end

function addon.GetAllInstanceItems(category, collections, allClasses)
    local cacheKey = allClasses and "allClassInstanceItems" or "allItems"
    if category[cacheKey] then return category[cacheKey] end

    -- One row per item: an item that drops in two places, or is also listed with its set, shows its real drop
    -- with "+1" beside it, and hovering lists every source (the same as search rows).
    local items, firstIssue, byItem = {}, nil, {}
    for _, collection in ipairs(collections) do
        local entries, _, issue = addon.GetCollectionItems(collection, allClasses)
        firstIssue = firstIssue or issue
        for _, entry in ipairs(entries or {}) do
            local seen = byItem[entry.id]
            if not seen then
                byItem[entry.id] = { position = #items + 1, entry }
                items[#items + 1] = entry
            else
                seen[#seen + 1] = entry
            end
        end
    end
    for _, seen in pairs(byItem) do
        if #seen > 1 then
            -- The first real drop leads; set listings ("Tier 2 Sets (listed)") follow it.
            local primary = 1
            for index, entry in ipairs(seen) do
                if not entry.referenceOnly then
                    primary = index
                    break
                end
            end
            local sources = { seen[primary] }
            for index, entry in ipairs(seen) do
                if index ~= primary then sources[#sources + 1] = entry end
            end
            -- A copy, so the instance's own page keeps its entries as they are.
            local row = {}
            for key, value in pairs(seen[primary]) do row[key] = value end
            row.sources = sources
            for _, entry in ipairs(seen) do
                if entry.isTrash then row.hasTrashSource = true end
                if (not row.setClassMask or row.setClassMask == 0) and entry.setClassMask then
                    row.setClassMask = entry.setClassMask
                end
            end
            items[seen.position] = row
        end
    end
    if not firstIssue then category[cacheKey] = items end
    return items, firstIssue
end

local function SetSearchSource(item, source)
    item.collection, item.source, item.legacyName = source.collection, source.source, source.legacyName
    item.category, item.catalogKey, item.sourceIndex = source.category, source.catalogKey, source.sourceIndex
    item.referenceOnly, item.isTrash, item.externalSource = source.referenceOnly, source.isTrash, source.externalSource
    item.questReward = source.questReward
end

local function AddSearchSource(scan, entry)
    local item = scan.byItem[entry.id]
    if not item then
        item = { id = entry.id, setClassMask = entry.setClassMask, sources = { entry } }
        SetSearchSource(item, entry)
        scan.byItem[entry.id] = item
        scan.items[#scan.items + 1] = item
    elseif item.referenceOnly and not entry.referenceOnly then
        SetSearchSource(item, entry)
        table.insert(item.sources, 1, entry)
    else
        item.sources[#item.sources + 1] = entry
    end
    if not item.setClassMask or item.setClassMask == 0 then item.setClassMask = entry.setClassMask end
    if entry.isTrash then item.hasTrashSource = true end
end

function addon.GetGlobalSearchItems()
    return globalSearchScan and globalSearchScan.items or {}, globalSearchScan
end

-- Shipped tables parse quickly, so each step reads several catalogs.
local CATALOGS_PER_STEP = 12

function addon.IndexGlobalSearchStep()
    if not globalSearchScan then
        globalSearchScan = { category = 1, index = 1, catalogs = 0, failures = 0, items = {}, byItem = {} }
    end
    local scan = globalSearchScan
    if scan.done then return end

    for _ = 1, CATALOGS_PER_STEP do
        local category = addon.categories[scan.category]
        if not category then
            for _, entry in ipairs(addon.GetSupplementalItems()) do
                if not scan.byItem[entry.id] then AddSearchSource(scan, entry) end
            end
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
            local entries, _, issue = addon.GetCollectionItems(collection, true)
            if entries then
                scan.catalogs = scan.catalogs + 1
                for _, entry in ipairs(entries) do AddSearchSource(scan, entry) end
            else
                scan.failures = scan.failures + 1
                scan.firstIssue = scan.firstIssue or issue
            end
            scan.index = scan.index + 1
        else
            scan.category = scan.category + 1
            scan.index = 1
            scan.collections = nil
        end
    end
end
