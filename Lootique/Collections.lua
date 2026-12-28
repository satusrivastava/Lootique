local _, addon = ...

-- Where Collections items come from. Lootique Data gives each one an origin (tools/origins.py): the boss, vendor, quest
-- giver or profession, the place, a short note, and the Lootique pages it's really found on. Gear pages (sets,
-- legendaries, class quests...) show it in a Source column; pages where tags and item levels say nothing (mounts,
-- companions, bags, most holidays) drop those columns and put the whole origin in a wider Notes column.
local collections = {}
addon.collections = collections

local CATEGORY = "Collections"
local SEPARATOR = " \194\183 "
-- Collections pages without gear worth comparing. Anything not listed here counts as a gear page.
local PLAIN_PAGES = {
    Mounts = true, Companions = true, Tabards = true, Keys = true, Librams = true, Bags = true, ChildrensWeek = true,
    WinterVeil = true, Halloween = true, HarvestFestival = true, Valentineday = true, LunarFestival = true,
    MidsummerFestival = true, Noblegarden = true,
}

-- Item ID -> origin. Lines are read once; an origin's text is split the first time it's shown.
local originByItem, playerFaction

local function ReadOrigins()
    originByItem = {}
    playerFaction = UnitFactionGroup("player")
    local data = LootiqueData
    if type(data) ~= "table" or type(data.origins) ~= "table" then return end
    for _, line in ipairs(data.origins) do
        local text, ids = tostring(line):match("^(.*)%^([%d,]+)$")
        if text then
            local origin = { text = text }
            for id in ids:gmatch("%d+") do originByItem[tonumber(id)] = origin end
        end
    end
end

-- "{Ironforge~Orgrimmar}" names your own side's place.
local function OwnSide(text)
    return (text:gsub("{([^~}]*)~([^}]*)}", playerFaction == "Horde" and "%2" or "%1"))
end

-- { source, place, note, pages } for an entry listed on a Collections page, or nil. Place and note may be "".
function collections.Origin(entry)
    if not entry or entry.category ~= CATEGORY then return nil end
    if not originByItem then
        if type(LootiqueData) ~= "table" then return nil end
        ReadOrigins()
    end
    local origin = originByItem[entry.id]
    if origin and origin.text then
        local source, place, note, pages = origin.text:match("^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)$")
        origin.text = nil
        origin.source, origin.place, origin.note = OwnSide(source or ""), OwnSide(place or ""), OwnSide(note or "")
        origin.pages = pages or ""
    end
    return origin
end

-- "gear" or "plain" for a Collections page, nil for any other.
function collections.PageKind(category, collection)
    if not category or category.name ~= CATEGORY or not collection then return nil end
    return PLAIN_PAGES[collection.key] and "plain" or "gear"
end

function collections.IsPlain(entry)
    return entry ~= nil and entry.category == CATEGORY and PLAIN_PAGES[entry.catalogKey] == true
end

-- The Notes text: the note alone where a Source column is showing, else the source and place too.
function collections.NoteText(entry, sourceShown)
    local origin = collections.Origin(entry)
    if not origin then return nil end
    if sourceShown then return origin.note ~= "" and origin.note or nil end
    local parts = {}
    for _, text in ipairs({ origin.source, origin.place, origin.note }) do
        if text ~= "" then parts[#parts + 1] = text end
    end
    return table.concat(parts, SEPARATOR)
end

-- Whether search text (in lower case) names an entry's source, place or note.
function collections.Matches(entry, search)
    local origin = collections.Origin(entry)
    if not origin then return false end
    origin.search = origin.search or (origin.source .. "\n" .. origin.place .. "\n" .. origin.note):lower()
    return origin.search:find(search, 1, true) ~= nil
end

function collections.HasPages(entry)
    local origin = collections.Origin(entry)
    return origin ~= nil and origin.pages ~= ""
end

-- The pages an origin points at, as entries JumpToSource can open: { category, catalogKey, sourceIndex, source,
-- collection }. Pages are only looked up when someone hovers or clicks.
function collections.Pages(entry)
    local origin = collections.Origin(entry)
    if not origin then return {} end
    if origin.targets then return origin.targets end
    local targets = {}
    for key, index in origin.pages:gmatch("([^;#]+)#(%d+)") do
        index = tonumber(index)
        for _, category in ipairs(addon.categories) do
            for _, collection in ipairs(category.name ~= CATEGORY and addon.GetCollections(category) or {}) do
                if collection.key == key then
                    local _, sources = addon.GetCollectionItems(collection, true)
                    for _, source in ipairs(sources or {}) do
                        if source.index == index then
                            targets[#targets + 1] = { id = entry.id, category = category.name, catalogKey = key,
                                sourceIndex = index, source = source.name, collection = collection.name }
                        end
                    end
                end
            end
        end
    end
    origin.targets = targets
    return targets
end

function collections.ClearCache()
    originByItem = nil
end
