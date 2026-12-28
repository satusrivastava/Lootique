local _, addon = ...

-- The crafting codex: every Classic Era craft with its recipe, what it makes, its materials and where the recipe
-- comes from, and the gathering pages (Mining, Herbalism, Skinning, Fishing): every find with the skill it needs and
-- where in the world it is (Fishing: how often each zone gives it, under a box on where to fish). Lootique Data carries both as compact strings (tools/codex). A profession is read the first time
-- it is opened, a recipe's sources the first time they are shown, and all of it is let go with the other indexes a
-- few minutes after the window closes. Recipes that drop on other Browse pages and crafts found by Search everywhere
-- use the same rows (addon.AppendGearThenOther, codex.AppendSearchResults).
local codex = {}
addon.codex = codex
local theme = addon.theme
local colors = theme.colors
local api = addon.api

local SEPARATOR = " \194\183 "
local DASH = "\226\128\147"
local ELLIPSIS = "\226\128\166"
local BULLET = "\226\128\162 "
local ROW_HEIGHT = 44
local ICON_SIZE = 30
local MATERIAL_ICON = 16
local MATERIAL_CELL = 36
local MATERIALS_WIDTH = 4 * MATERIAL_CELL
local CAPTION_HEIGHT = 22
local ACTION_SIZE = 30
local GAP = 10
local TOGGLE_SIZE = 14
local DETAIL_PADDING = 8
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

-- Skill colours, darkened to read on parchment: orange, yellow, green and grey.
-- Recipe difficulty, in the theme's tones (orange, yellow, green, grey).
local SKILL_COLORS = { colors.skillOrange, colors.skillYellow, colors.skillGreen, colors.skillGrey }
local SKILL_NAMES = { "Orange", "Yellow", "Green", "Grey" }
local SKILL_MEANING = { "always a skill-up", "usually a skill-up", "sometimes a skill-up", "no more skill-ups" }

local RANKS = { [3] = "Neutral", [4] = "Friendly", [5] = "Honored", [6] = "Revered", [7] = "Exalted" }
local FACTIONS = { A = "Alliance", H = "Horde" }
local SPECS = {
    [9787] = "Weaponsmith", [9788] = "Armorsmith", [17039] = "Master Swordsmith", [17040] = "Master Hammersmith",
    [17041] = "Master Axesmith", [20219] = "Gnomish Engineer", [20222] = "Goblin Engineer",
    [10656] = "Dragonscale Leatherworker", [10658] = "Elemental Leatherworker", [10660] = "Tribal Leatherworker",
}
-- Objects a craft must be made beside.
local FOCUS = {
    [1] = "an anvil", [3] = "a forge", [4] = "a cooking fire", [543] = "The Black Forge (Blackrock Depths)",
    [623] = "The Black Anvil (Blackrock Depths)", [663] = "an Alchemy Lab (Scholomance or Blackwing Lair)",
    [883] = "a moonwell", [1362] = "the Icebellow Anvil (Naxxramas)",
}
-- The spell that names each profession in the client's own language, for reading your skills.
local PROFESSION_SPELLS = {
    Alchemy = 2259, Blacksmithing = 2018, Cooking = 2550, Enchanting = 7411, Engineering = 4036, FirstAid = 3273,
    Leatherworking = 2108, Mining = 2575, Tailoring = 3908, RoguePoisons = 2842, Fishing = 7620, Herbalism = 2366,
    Skinning = 8613,
}
-- What a gathering page's "All" entry and status line call its finds.
local GATHER_NOUNS = { Herbalism = { "herb", "herbs" }, Fishing = { "catch", "catches" } }
local TRAINER_NAMES = { RoguePoisons = "Rogue" }

-- Crafting-only filters. "Learned from" groups the ways a recipe is found.
local FILTER_KEYS = { "tiers", "learn", "binds", "makes", "materials" }
local GATHER_FILTER_KEYS = { "tiers", "zones" }
local TIERS = {
    { key = "apprentice", name = "Apprentice (1" .. DASH .. "75)", max = 75 },
    { key = "journeyman", name = "Journeyman (76" .. DASH .. "150)", max = 150 },
    { key = "expert", name = "Expert (151" .. DASH .. "225)", max = 225 },
    { key = "artisan", name = "Artisan (226" .. DASH .. "300)", max = 1000 },
}
local LEARN = {
    { key = "trainer", name = "Trainer" }, { key = "vendor", name = "Vendor" },
    { key = "reputation", name = "Reputation vendor" }, { key = "quest", name = "Quest" },
    { key = "instance", name = "Dungeon or raid drop" }, { key = "mob", name = "Mob drop" },
    { key = "world", name = "World drop" }, { key = "chest", name = "Chest, box or fishing" },
    { key = "start", name = "Starts known" }, { key = "other", name = "Other" },
}
local LEARN_BY_SOURCE = {
    vendor = "vendor", text = "vendor", rep = "reputation", quest = "quest", boss = "instance", instance = "instance",
    drop = "mob", pickpocket = "mob", world = "world", object = "chest", container = "chest", fishing = "chest",
    crafted = "other",
}
local BINDS = {
    { key = "tradeable", name = "Tradeable recipe" }, { key = "bop", name = "Bind on Pickup recipe" },
}
local MAKES = {
    { key = "gear", name = "Gear" }, { key = "bags", name = "Bags & quivers" }, { key = "consumable", name = "Consumables" },
    { key = "enchant", name = "Enchants" }, { key = "material", name = "Materials" }, { key = "other", name = "Other" },
}
-- The Source column shows the easiest way to get a recipe: a vendor before a quest, a quest before a drop.
local SOURCE_ORDER = {
    vendor = 1, text = 2, rep = 3, quest = 4, boss = 5, instance = 6, zone = 7, drop = 8, pickpocket = 9, world = 10,
    object = 11, container = 12, fishing = 13, crafted = 14,
}

local ui -- Lootique.lua's row helpers (codex.Attach)
local data
local expanded = { codex = {}, drops = {}, list = {}, search = {} }
local sort = { key = "skill", ascending = true }
local columns = {}
local layoutVersion = 0
local focusShown
local pendingNames = false
local entryMap, entryMapFor
local measure

function codex.Attach(helpers)
    ui = helpers
end

-- Data -------------------------------------------------------------------------------------------

local function Data()
    if data then return data end
    local raw = type(LootiqueData) == "table" and LootiqueData.codex
    if type(raw) ~= "table" or type(raw.professions) ~= "table" or type(raw.recipes) ~= "table" then return nil end
    data = { raw = raw, sections = {}, makes = {}, professions = {}, byKey = {}, recipes = {} }
    for name in tostring(raw.sections or ""):gmatch("[^;]+") do data.sections[#data.sections + 1] = name end
    for group in tostring(raw.makes or ""):gmatch("[^;]+") do data.makes[#data.makes + 1] = group end
    for index, stored in ipairs(raw.professions) do
        if type(stored) == "table" and type(stored.key) == "string" and type(stored.crafts) == "string" then
            local profession = { key = stored.key, name = stored.name or stored.key, index = index, stored = stored }
            data.professions[#data.professions + 1] = profession
            data.byKey[stored.key] = profession
        end
    end
    return data
end

-- Creature, zone, quest and object names are stored once and referred to by number.
local function Name(index)
    index = tonumber(index)
    if not index or index == 0 then return nil end
    if not data.names then
        local names = {}
        for name in tostring(data.raw.names or ""):gmatch("[^;]+") do names[#names + 1] = name end
        data.names = names
    end
    return data.names[index]
end

-- "spell,product,count,learn,yellow,grey,section,reagent*n/...,recipe/...,how,cost,specialization,tools"
local function ReadCrafts(profession)
    if profession.crafts then return profession.crafts end
    local crafts, byRecipe, byProduct = {}, {}, {}
    for record in profession.stored.crafts:gmatch("[^;]+") do
        local spell, product, count, learn, yellow, grey, section, reagents, recipes, how, cost, spec, tools = record:match(
            "^(%d+),(%d+),([^,]*),(%d+),(%d+),(%d+),(%d+),([^,]*),([^,]*),(%a*),(%d*),(%d*),([^,]*)$")
        if spell then
            -- Only the fields every craft has go in the constructor (Lua sizes a table for every field named there,
            -- nil or not); the rarer ones are added when present. A profession has up to 240 of these.
            local craft = {
                spell = tonumber(spell), learn = tonumber(learn), yellow = tonumber(yellow), grey = tonumber(grey),
                section = tonumber(section), how = how, profession = profession, reagents = {}, recipes = {},
            }
            if product ~= "0" then craft.product = tonumber(product) end
            if count ~= "" then craft.count = count end
            if cost ~= "" then craft.cost = tonumber(cost) end
            if spec ~= "" then craft.spec = SPECS[tonumber(spec)] end
            if tools ~= "" then craft.tools = tools end
            -- Reagents as id, count, id, count...
            for id, amount in reagents:gmatch("(%d+)%*(%d+)") do
                craft.reagents[#craft.reagents + 1] = tonumber(id)
                craft.reagents[#craft.reagents + 1] = tonumber(amount)
            end
            for id in recipes:gmatch("%d+") do
                local recipeID = tonumber(id)
                craft.recipes[#craft.recipes + 1] = recipeID
                byRecipe[recipeID] = craft
            end
            if craft.product then byProduct[craft.product] = byProduct[craft.product] or craft end
            crafts[#crafts + 1] = craft
        end
    end
    profession.crafts, profession.byRecipe, profession.byProduct = crafts, byRecipe, byProduct
    return crafts
end

local function Split(text, separator)
    local parts = {}
    for part in (text .. separator):gmatch("(.-)" .. separator) do parts[#parts + 1] = part end
    return parts
end

local function NameList(text)
    local names = {}
    for index in (text or ""):gmatch("%d+") do names[#names + 1] = Name(index) end
    return names
end

local function Levels(text)
    local low, high = (text or ""):match("^(%d+)%.(%d+)$")
    low, high = tonumber(low), tonumber(high)
    if low and high and low > 0 then return low, high end
end

-- One way to get a recipe, from its compact form (tools/codex/emit_codex.py).
local function DecodeSource(code)
    local parts = Split(code, ":")
    local kind = parts[1]
    if kind == "v" or kind == "p" then
        local vendors = {}
        for entry in (parts[2] or ""):gmatch("[^/]+") do
            local name, zone, faction, limited = entry:match("^(%d+)%.(%d+)%.(%a)%.(%d)$")
            if name then
                vendors[#vendors + 1] = { name = Name(name) or "A vendor", zone = Name(zone), faction = FACTIONS[faction],
                    limited = limited == "1" }
            end
        end
        return { kind = kind == "v" and "vendor" or "rep", vendors = vendors, more = tonumber(parts[3]) or 0 }
    elseif kind == "q" then
        local quests = {}
        for entry in (parts[2] or ""):gmatch("[^/]+") do
            local title, zone, faction = entry:match("^(%d+)%.(%d+)%.(%a)$")
            if title then quests[#quests + 1] = { title = Name(title) or "A quest", zone = Name(zone), faction = FACTIONS[faction] } end
        end
        return { kind = "quest", quests = quests, more = tonumber(parts[3]) or 0 }
    elseif kind == "b" or kind == "i" or kind == "d" or kind == "k" then
        local mobs = {}
        for entry in (parts[2] or ""):gmatch("[^/]+") do
            local name, zone = entry:match("^(%d+)%.(%d+)$")
            if name then mobs[#mobs + 1] = { name = Name(name) or "A creature", zone = Name(zone) } end
        end
        local kinds = { b = "boss", i = "instance", d = "drop", k = "pickpocket" }
        return { kind = kinds[kind], mobs = mobs, more = tonumber(parts[3]) or 0, zones = NameList(parts[4]) }
    elseif kind == "z" then
        local low, high = Levels(parts[4])
        return { kind = "zone", zone = Name(parts[2]), count = tonumber(parts[3]) or 0, low = low, high = high,
            instance = parts[5] == "1", bosses = tonumber(parts[6]) or 0, top = NameList(parts[7]) }
    elseif kind == "w" then
        local low, high = Levels(parts[3])
        return { kind = "world", count = tonumber(parts[2]) or 0, low = low, high = high, zones = NameList(parts[4]) }
    elseif kind == "o" then
        return { kind = "object", objects = NameList(parts[2]), moreObjects = tonumber(parts[3]) or 0,
            zones = NameList(parts[4]), moreZones = tonumber(parts[5]) or 0 }
    elseif kind == "c" then
        local items = {}
        for id in (parts[2] or ""):gmatch("%d+") do items[#items + 1] = tonumber(id) end
        return { kind = "container", items = items, more = tonumber(parts[3]) or 0 }
    elseif kind == "f" then
        return { kind = "fishing", zones = NameList(parts[2]), more = tonumber(parts[3]) or 0 }
    elseif kind == "t" then
        local text = Name(parts[2]) or ""
        -- "Engineers make it" and the like are crafted, the rest (Darkmoon Faire tickets) are bought.
        return { kind = text:find("make") and "crafted" or "text", text = text }
    end
end

-- "bind.skill.reputation.rank.specialization;source;source..."
local function ReadRecipe(itemID)
    local cached = data.recipes[itemID]
    if cached ~= nil then return cached or nil end
    local text = data.raw.recipes[itemID]
    if type(text) ~= "string" then
        data.recipes[itemID] = false
        return nil
    end
    local head, rest = text:match("^([^;]*)(.*)$")
    local bind, skill, rep, rank, spec = (head or ""):match("^(%d+)%.(%d+)%.(%d+)%.(%d+)%.(%d+)$")
    local recipe = { id = itemID, bind = tonumber(bind) or 0, skill = tonumber(skill) or 0, rep = Name(rep),
        rank = RANKS[tonumber(rank) or 0], spec = SPECS[tonumber(spec) or 0], sources = {} }
    for code in (rest or ""):gmatch("[^;]+") do
        local source = DecodeSource(code)
        if source then recipe.sources[#recipe.sources + 1] = source end
    end
    data.recipes[itemID] = recipe
    return recipe
end

local function Notes(craft)
    local text = type(data.raw.notes) == "table" and data.raw.notes[craft.spell]
    return text and NameList(text) or {}
end

-- Lets everything parsed go; the window's index release calls this.
function codex.Release()
    data, entryMap, entryMapFor, focusShown, codex.current, codex.currentGather = nil, nil, nil, nil, nil, nil
    expanded = { codex = {}, drops = {}, list = {}, search = {} }
end

function codex.IsProfession(key)
    local loaded = Data()
    return loaded ~= nil and key ~= nil and loaded.byKey[key] ~= nil
end

function codex.SectionName(index)
    local loaded = Data()
    return loaded and loaded.sections[index]
end

-- The sections a profession has, in order, with how many crafts each holds.
function codex.Sections(key)
    local loaded = Data()
    local profession = loaded and loaded.byKey[key]
    if not profession then return {} end
    if not profession.sectionList then
        local counts = {}
        for _, craft in ipairs(ReadCrafts(profession)) do counts[craft.section] = (counts[craft.section] or 0) + 1 end
        local list = {}
        for index, name in ipairs(loaded.sections) do
            if counts[index] then list[#list + 1] = { index = index, name = name, count = counts[index] } end
        end
        profession.sectionList = list
    end
    return profession.sectionList
end

-- The section a crafted item or recipe is listed in, for an item opened from a wish list.
function codex.SectionOf(key, itemID)
    local loaded = Data()
    local profession = loaded and loaded.byKey[key]
    if not profession or not itemID then return nil end
    ReadCrafts(profession)
    local craft = profession.byProduct[itemID] or profession.byRecipe[itemID]
    return craft and craft.section
end

-- The craft a recipe item teaches, or nil for anything else.
function codex.CraftForRecipe(itemID)
    local loaded = Data()
    if not loaded or not itemID then return nil end
    if not loaded.recipeProfession then
        -- Only the recipe field of each craft is read here; a profession is parsed once one of its recipes shows.
        local map = {}
        for _, profession in ipairs(loaded.professions) do
            for record in profession.stored.crafts:gmatch("[^;]+") do
                local list = record:match("^%d+,%d+,[^,]*,%d+,%d+,%d+,%d+,[^,]*,([^,]*),")
                for id in (list or ""):gmatch("%d+") do map[tonumber(id)] = profession end
            end
        end
        loaded.recipeProfession = map
    end
    local profession = loaded.recipeProfession[itemID]
    if not profession then return nil end
    ReadCrafts(profession)
    return profession.byRecipe[itemID]
end

-- Gathering --------------------------------------------------------------------------------------

-- Gathering sections are numbered from 101 on the Crafting catalog's pages, so they never meet a codex section.
local GATHER_BASE = 100

local function GatherData()
    local loaded = Data()
    if not loaded then return nil end
    if loaded.gather == nil then
        local raw = type(LootiqueData) == "table" and LootiqueData.gather
        loaded.gather = type(raw) == "table" and { raw = raw, professions = {} } or false
    end
    return loaded.gather or nil
end

-- Whether a Crafting page (Mining, Herbalism, Skinning) has gathering notes.
function codex.IsGathering(key)
    local gather = GatherData()
    return gather ~= nil and key ~= nil and key ~= "zones" and type(gather.raw[key]) == "table"
end

function codex.IsGatherSection(index)
    return type(index) == "number" and index > GATHER_BASE
end

function codex.GatherZone(index)
    local gather = GatherData()
    if not gather then return "" end
    if not gather.zones then
        local zones = {}
        for name in tostring(gather.raw.zones or ""):gmatch("[^;]+") do zones[#zones + 1] = name end
        gather.zones = zones
    end
    return gather.zones[index] or ""
end

-- "id^section^skill^skillHigh^noSkill^zone.zone...^shown^how^note", one per find, in the page's order. A Fishing zone
-- may carry how often it gives the catch, in tenths of a percent ("12:243").
local function ReadFinds(key)
    local gather = GatherData()
    if not gather or not codex.IsGathering(key) then return nil end
    local profession = gather.professions[key]
    if profession then return profession end
    local stored = gather.raw[key]
    profession = { key = key, sections = {}, finds = {}, byID = {} }
    for name in tostring(stored.sections or ""):gmatch("[^;]+") do profession.sections[#profession.sections + 1] = name end
    for _, record in ipairs(type(stored.finds) == "table" and stored.finds or {}) do
        local fields = {}
        for field in (tostring(record) .. "^"):gmatch("([^^]*)%^") do fields[#fields + 1] = field end
        local id = tonumber(fields[1])
        if id then
            local find = { id = id, section = GATHER_BASE + (tonumber(fields[2]) or 1), skill = tonumber(fields[3]) or 1,
                profession = key, zones = {}, shown = tonumber(fields[7]) or 1, how = fields[8] or "" }
            if fields[4] and fields[4] ~= "" then find.skillHigh = tonumber(fields[4]) end
            if fields[5] == "1" then find.noSkill = true end
            for token in (fields[6] or ""):gmatch("[^.]+") do
                local zone, chance = token:match("^(%d+):?(%d*)$")
                if zone then
                    find.zones[#find.zones + 1] = tonumber(zone)
                    if chance ~= "" then
                        find.chances = find.chances or {}
                        find.chances[#find.zones] = tonumber(chance) / 10
                    end
                end
            end
            if fields[9] and fields[9] ~= "" then find.note = fields[9] end
            profession.finds[#profession.finds + 1] = find
            profession.byID[id] = profession.byID[id] or find
        end
    end
    gather.professions[key] = profession
    return profession
end

-- A gathering page's sections, in order, with how many finds each holds.
function codex.GatherSections(key)
    local profession = ReadFinds(key)
    if not profession then return {} end
    if not profession.sectionList then
        local counts = {}
        for _, find in ipairs(profession.finds) do counts[find.section] = (counts[find.section] or 0) + 1 end
        local list = {}
        for index, name in ipairs(profession.sections) do
            if counts[GATHER_BASE + index] then
                list[#list + 1] = { index = GATHER_BASE + index, name = name, count = counts[GATHER_BASE + index] }
            end
        end
        profession.sectionList = list
    end
    return profession.sectionList
end

function codex.GatherSectionName(key, index)
    local profession = ReadFinds(key)
    return profession and profession.sections[(index or 0) - GATHER_BASE]
end

-- The section a find is listed in, for an item opened from a wish list.
function codex.GatherSectionOf(key, itemID)
    local profession = ReadFinds(key)
    local find = profession and itemID and profession.byID[itemID]
    return find and find.section
end

-- "herbs" on Herbalism, "finds" elsewhere.
function codex.GatherNoun(key, count)
    local nouns = GATHER_NOUNS[key] or { "find", "finds" }
    if count == nil then return nouns[2] end
    return count .. " " .. (count == 1 and nouns[1] or nouns[2])
end

-- "Mining 245", "Skinning 250-300", or nil for a find that needs no skill.
function codex.GatherSkillText(find)
    if find.noSkill then return "" end
    return find.profession .. " " .. find.skill .. (find.skillHigh and (DASH .. find.skillHigh) or "")
end

-- "24%", "3.8%" or "<1%": how often a zone gives a catch.
local function ChanceText(chance)
    if chance >= 10 then return math.floor(chance + 0.5) .. "%" end
    if chance >= 1 then return (("%.1f"):format(chance):gsub("%.0$", "")) .. "%" end
    return "<1%"
end

-- The Fishing skill each zone needs before anything bites, by zone index; and the guide's tiers.
local function FishingData()
    local gather = GatherData()
    local stored = gather and type(gather.raw.Fishing) == "table" and gather.raw.Fishing
    if not stored then return nil end
    if not gather.fishing then
        local fishing = { skills = {}, tiers = {} }
        for zone, skill in tostring(stored.skills or ""):gmatch("(%d+):(%d+)") do
            fishing.skills[tonumber(zone)] = tonumber(skill)
        end
        for _, record in ipairs(type(stored.tiers) == "table" and stored.tiers or {}) do
            local skill, sure, zones = tostring(record):match("^(%d+)%^(%d+)%^(.*)$")
            if skill then fishing.tiers[#fishing.tiers + 1] = { skill = tonumber(skill), sure = tonumber(sure), zones = zones } end
        end
        gather.fishing = fishing
    end
    return gather.fishing
end

-- "Wetlands 24%" (and its skill in the tooltip: "Wetlands 24% (55)").
local function ZoneText(find, index, withSkill)
    local zone = find.zones[index]
    local text = codex.GatherZone(zone)
    local chance = find.chances and find.chances[index]
    if chance then text = text .. " " .. ChanceText(chance) end
    local fishing = withSkill and find.profession == "Fishing" and FishingData()
    local skill = fishing and fishing.skills[zone]
    if skill then text = text .. " (" .. skill .. ")" end
    return text
end

-- Your character ---------------------------------------------------------------------------------

local function SpellInfo(spellID)
    if api.GetSpellInfo then return api.GetSpellInfo(spellID) end
end

local function CraftName(craft)
    if not craft.name then craft.name = SpellInfo(craft.spell) or ("Craft " .. craft.spell) end
    return craft.name
end

local function ProfessionSkillName(key)
    return SpellInfo(PROFESSION_SPELLS[key] or 0) or (data and data.byKey[key] and data.byKey[key].name) or key
end

-- Your skill in a profession, its cap and what gear adds (a fishing pole or lure), from the client's skill list. Nil
-- if you don't have it.
function codex.PlayerSkill(key)
    if not GetNumSkillLines or not GetSkillLineInfo then return nil end
    local wanted = ProfessionSkillName(key)
    for index = 1, GetNumSkillLines() or 0 do
        local name, isHeader, _, rank, _, modifier, maxRank = GetSkillLineInfo(index)
        if not isHeader and name == wanted then return rank, maxRank, tonumber(modifier) or 0 end
    end
end

-- Recipes you know, read (never changed) from your profession windows when you open them. Kept per character by
-- spell and by name: a client without recipe links still matches by name.
local function KnownCrafts()
    local saved = addon.GetCharacterData()
    if type(saved.knownCrafts) ~= "table" then saved.knownCrafts = {} end
    return saved.knownCrafts
end

local function IsKnown(craft, known)
    if known[craft.spell] or known[CraftName(craft)] then return true end
    return craft.how:find("a") ~= nil and (codex.PlayerSkill(craft.profession.key) or 0) > 0
end

function codex.HasKnownData()
    return next(KnownCrafts()) ~= nil
end

local scanner = CreateFrame("Frame")
local scanPending = false
local function Scan()
    scanPending = false
    local known = KnownCrafts()
    local function Remember(name, link)
        if type(name) ~= "string" or name == "" then return end
        known[name] = true
        local spell = type(link) == "string" and tonumber(link:match("enchant:(%d+)"))
        if spell then known[spell] = true end
    end
    if GetNumTradeSkills and GetTradeSkillInfo then
        for index = 1, GetNumTradeSkills() or 0 do
            local name, kind = GetTradeSkillInfo(index)
            if kind ~= "header" then Remember(name, GetTradeSkillRecipeLink and GetTradeSkillRecipeLink(index)) end
        end
    end
    -- The craft window is shared with a Hunter's Beast Training: only Enchanting is read.
    local craftLine = GetCraftDisplaySkillLine and GetCraftDisplaySkillLine()
    if GetNumCrafts and GetCraftInfo and craftLine and craftLine == SpellInfo(PROFESSION_SPELLS.Enchanting) then
        for index = 1, GetNumCrafts() or 0 do
            local name, _, kind = GetCraftInfo(index)
            if kind ~= "header" then
                local link = GetCraftRecipeLink and GetCraftRecipeLink(index) or (GetCraftItemLink and GetCraftItemLink(index))
                Remember(name, link)
            end
        end
    end
end
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "CRAFT_SHOW", "CRAFT_UPDATE" }) do
    pcall(scanner.RegisterEvent, scanner, event)
end
scanner:SetScript("OnEvent", function()
    -- Updates come in bursts while the window fills: one read shortly after.
    if scanPending then return end
    scanPending = true
    C_Timer.After(0.5, Scan)
end)

-- Filters ----------------------------------------------------------------------------------------

function codex.GetFilters()
    local settings = addon.GetPreferences()
    local filters = settings.codexFilters
    if type(filters) ~= "table" then
        filters = {}
        settings.codexFilters = filters
    end
    for _, key in ipairs(FILTER_KEYS) do
        if type(filters[key]) ~= "table" then filters[key] = {} end
    end
    -- 1.4.3 and earlier: "No recipe item" said the same as Learned from Trainer, Quest or Starts known.
    filters.binds.none = nil
    if type(filters.zones) ~= "table" then filters.zones = {} end
    if filters.known ~= "known" and filters.known ~= "unknown" then filters.known = nil end
    return filters
end

-- Whether any filter of the view ("codex" or "gather") is set.
function codex.HasFilters(view)
    local filters = codex.GetFilters()
    for _, key in ipairs(view == "gather" and GATHER_FILTER_KEYS or FILTER_KEYS) do
        if next(filters[key]) then return true end
    end
    return view ~= "gather" and filters.known ~= nil
end

local function ClearFilters(view)
    local filters = codex.GetFilters()
    for _, key in ipairs(view == "gather" and GATHER_FILTER_KEYS or FILTER_KEYS) do
        for selected in pairs(filters[key]) do filters[key][selected] = nil end
    end
    if view ~= "gather" then filters.known = nil end
end

local function LearnKinds(craft)
    if craft.learnKinds then return craft.learnKinds end
    local kinds = {}
    if craft.how:find("t") then kinds.trainer = true end
    if craft.how:find("a") then kinds.start = true end
    if craft.how:find("[qn]") then kinds.quest = true end
    if craft.how:find("x") then kinds.other = true end
    for _, id in ipairs(craft.recipes) do
        local recipe = ReadRecipe(id)
        for _, source in ipairs(recipe and recipe.sources or {}) do
            local kind = LEARN_BY_SOURCE[source.kind]
            if source.kind == "zone" then kind = source.instance and "instance" or "mob" end
            if kind then kinds[kind] = true end
        end
    end
    craft.learnKinds = kinds
    return kinds
end

local function BindKind(craft)
    if #craft.recipes == 0 then return "none" end
    for _, id in ipairs(craft.recipes) do
        local recipe = ReadRecipe(id)
        if not recipe or recipe.bind ~= 1 then return "tradeable" end
    end
    return "bop"
end

local function TierOf(skill)
    for _, tier in ipairs(TIERS) do
        if skill <= tier.max then return tier.key end
    end
end

local function PassesFilters(craft, filters, known)
    if next(filters.tiers) and not filters.tiers[TierOf(craft.learn)] then return false end
    if next(filters.makes) and not filters.makes[data.makes[craft.section] or "other"] then return false end
    if next(filters.binds) and not filters.binds[BindKind(craft)] then return false end
    if next(filters.learn) then
        local any = false
        for kind in pairs(LearnKinds(craft)) do any = any or filters.learn[kind] == true end
        if not any then return false end
    end
    if next(filters.materials) then
        local any = false
        for index = 1, #craft.reagents, 2 do any = any or filters.materials[craft.reagents[index]] == true end
        if not any then return false end
    end
    if filters.known then
        if IsKnown(craft, known) ~= (filters.known == "known") then return false end
    end
    return true
end

-- Text -------------------------------------------------------------------------------------------

-- Orange, yellow, green and grey: green is halfway between yellow and grey.
local function SkillLevels(craft)
    return { craft.learn, craft.yellow, math.floor((craft.yellow + craft.grey) / 2), craft.grey }
end

local function ItemName(itemID)
    local details = ui and ui.ReadItemDetails(itemID)
    if details then return details.name, details.quality, details.icon end
    if ui then ui.RequestItem(itemID) end
    pendingNames = true
end

local function ItemIcon(itemID)
    local details = ui and ui.ReadItemDetails(itemID)
    if details and details.icon then return details.icon end
    local icon = api.GetItemInfoInstant and select(5, api.GetItemInfoInstant(itemID))
    return icon or UNKNOWN_ICON
end

local function Money(copper)
    if not copper or copper <= 0 then return nil end
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if rest > 0 then parts[#parts + 1] = rest .. "c" end
    return table.concat(parts, " ")
end

local function LevelText(low, high)
    if not low then return nil end
    return low == high and ("level " .. low) or ("level " .. low .. DASH .. high)
end

local function Join(list, more, noun)
    local text = table.concat(list, ", ")
    if more and more > 0 then text = text .. " (+" .. more .. " more" .. (noun and (" " .. noun) or "") .. ")" end
    return text
end

local function PlayerFaction()
    return UnitFactionGroup("player") == "Horde" and "Horde" or "Alliance"
end

-- A vendor of your own faction (or a neutral one) first.
local function BestVendor(source)
    local own = PlayerFaction()
    for _, vendor in ipairs(source.vendors) do
        if not vendor.faction or vendor.faction == own then return vendor, true end
    end
    return source.vendors[1], false
end

local function Place(zone, faction)
    if zone and faction then return zone .. SEPARATOR .. faction end
    return zone or faction or ""
end

-- Two short lines for the Source column, and a rank: lower is easier to get.
local function SourceLines(source)
    local kind = source.kind
    if kind == "vendor" or kind == "rep" then
        local vendor, own = BestVendor(source)
        if not vendor then return "Vendor", "", 50 end
        local others = #source.vendors - 1 + source.more
        local first = kind == "rep" and "Vendor: " .. vendor.name or ("Vendor: " .. vendor.name)
        local second = Place(vendor.zone, vendor.faction)
        if vendor.limited then second = second .. SEPARATOR .. "limited stock" end
        if others > 0 then first = first .. "  +" .. others end
        return first, second, SOURCE_ORDER[kind] + (own and 0 or 30)
    elseif kind == "quest" then
        local quest = source.quests[1]
        local own = not quest.faction or quest.faction == PlayerFaction()
        return "Quest: " .. quest.title, Place(quest.zone, quest.faction), SOURCE_ORDER.quest + (own and 0 or 30)
    elseif kind == "boss" or kind == "instance" or kind == "drop" or kind == "pickpocket" then
        local mob = source.mobs[1]
        if not mob then return "Drop", "", 50 end
        local others = #source.mobs - 1 + source.more
        local verb = kind == "pickpocket" and "Pickpocket: " or "Drop: "
        local first = verb .. mob.name .. (others > 0 and ("  +" .. others) or "")
        local where = mob.zone or source.zones[1] or ""
        if #source.zones > 1 then where = table.concat(source.zones, ", ") end
        return first, where, SOURCE_ORDER[kind]
    elseif kind == "zone" then
        local levels = LevelText(source.low, source.high)
        if source.instance then
            return "Drop: " .. (source.zone or "dungeon") .. " mobs",
                source.count .. " kinds" .. (source.top[1] and (", e.g. " .. source.top[1]) or ""), SOURCE_ORDER.zone
        end
        return "Drop: mobs in " .. (source.zone or "one zone"),
            source.count .. " kinds" .. (levels and (SEPARATOR .. levels) or ""), SOURCE_ORDER.zone
    elseif kind == "world" then
        local levels = LevelText(source.low, source.high)
        return "World drop" .. (levels and (SEPARATOR .. "mobs " .. levels) or ""),
            #source.zones > 0 and ("Most in " .. table.concat(source.zones, ", ")) or "", SOURCE_ORDER.world
    elseif kind == "object" then
        return "Chest: " .. (source.objects[1] or "a chest") .. (#source.objects + source.moreObjects > 1
            and ("  +" .. (#source.objects - 1 + source.moreObjects)) or ""), table.concat(source.zones, ", "),
            SOURCE_ORDER.object
    elseif kind == "container" then
        local name = ItemName(source.items[1]) or ELLIPSIS
        local others = #source.items - 1 + source.more
        return "Inside: " .. name .. (others > 0 and ("  +" .. others) or ""), "Opened from a container", SOURCE_ORDER.container
    elseif kind == "fishing" then
        return "Fishing: " .. (source.zones[1] or "rare catch"), "A rare catch", SOURCE_ORDER.fishing
    end
    return source.text or "", "", SOURCE_ORDER[kind] or 20
end

local function TrainerPlace(craft)
    for _, note in ipairs(Notes(craft)) do
        local trainer = note:match("^Trainer: (.+)$")
        if trainer then return trainer end
    end
    if craft.spec then return craft.spec .. " trainer" end
    return "Any " .. (TRAINER_NAMES[craft.profession.key] or craft.profession.name) .. " trainer"
end

-- A note "Quest: Title (Zone)" or "Taught by Name (Place)" as two lines.
local function NoteLines(note)
    local title, zone = note:match("^Quest: (.-) %((.+)%)$")
    if title then return "Quest: " .. title, zone end
    if note:match("^Quest: ") then return note, "" end
    local who, where = note:match("^Taught by (.-) %((.+)%)$")
    if who then return who, where end
    who, where = note:match("^No player can learn it: (.-) %((.-)%)")
    if who then return who, where .. SEPARATOR .. "makes it for you" end
    return note, ""
end

-- The best source of a craft's recipe, as Source column lines plus a sort rank. Cached on the craft.
local function CraftSource(craft)
    local summary = craft.summary
    if summary then return summary[1], summary[2], summary[3] end
    local first, second, rank
    if craft.how:find("t") then
        first, second, rank = TrainerPlace(craft), Money(craft.cost) and ("Costs " .. Money(craft.cost)) or "", 0
    elseif craft.how:find("a") then
        first, second, rank = "Learned with " .. craft.profession.name, "Known from the start", 0
    elseif craft.how:find("[qnx]") then
        first, second = NoteLines(Notes(craft)[1] or "")
        rank = SOURCE_ORDER.quest
    end
    if not first then
        for _, id in ipairs(craft.recipes) do
            local recipe = ReadRecipe(id)
            for _, source in ipairs(recipe and recipe.sources or {}) do
                local a, b, r = SourceLines(source)
                if not rank or r < rank then first, second, rank = a, b, r end
            end
        end
    end
    first, second, rank = first or "Not known", second or "", rank or 99
    -- Container names arrive later; only a finished summary is kept.
    if not first:find(ELLIPSIS, 1, true) then craft.summary = { first, second, rank } end
    return first, second, rank
end

local function Colored(color, text)
    return theme.ColorCode(color) .. text .. "|r"
end

-- The recipe item a row stands for: on a boss page or a list of many places it is the dropped item (entry), which
-- may be one of several recipes for the craft; elsewhere the craft's first recipe. Nil for a craft with none.
local function RowRecipe(craft, mode, entry)
    if (mode == "drops" or mode == "list") and entry then return entry.id end
    return craft.recipes[1]
end

-- On a boss page the second column is the recipe that drops there, with its binding.
local function RecipeLines(craft, entry)
    local recipeID = RowRecipe(craft, "drops", entry)
    local recipe = recipeID and ReadRecipe(recipeID)
    local name, quality, icon = ItemName(recipeID)
    local second = recipe and recipe.bind == 1 and "Bind on Pickup" or "Tradeable"
    -- Loot that depends on something (which emperor) says so, as its old heading did.
    local part = entry and addon.GetDropGroup and addon.GetDropGroup(entry)
    if part and part.heading then second = part.heading .. SEPARATOR .. second end
    return name or "Loading" .. ELLIPSIS, second, quality, icon or ItemIcon(recipeID), recipeID
end

-- The Notes column: the recipe item (unless the row already shows it), the skill it is learned at, and what else
-- decides who can learn it. Returns two lines, the first line's item quality, and the recipe item shown.
local function NotesLines(craft, mode, entry)
    local recipeID = mode ~= "drops" and RowRecipe(craft, mode, entry) or nil
    local recipe = recipeID and ReadRecipe(recipeID)
    local facts = {}
    if craft.how:find("x") then
        facts[1] = "No player can learn it"
    else
        facts[1] = craft.profession.name .. " " .. craft.learn
    end
    if recipe then facts[#facts + 1] = recipe.bind == 1 and "BoP" or "Tradeable" end
    local spec = recipe and recipe.spec or craft.spec
    if spec then facts[#facts + 1] = spec .. " only" end
    if recipe and recipe.rep then facts[#facts + 1] = addon.reputation.RecipeText(recipe.rep, recipe.rank) end
    if IsKnown(craft, KnownCrafts()) then facts[#facts + 1] = Colored(SKILL_COLORS[3], "Known") end
    if recipeID then
        local name, quality = ItemName(recipeID)
        return name or "Loading" .. ELLIPSIS, table.concat(facts, SEPARATOR), quality, recipeID
    end
    local first = table.remove(facts, 1)
    return first, table.concat(facts, SEPARATOR)
end

local function SectionTarget(craft)
    local name = data.sections[craft.section] or ""
    return (name:gsub(" enchants$", ""))
end

local function MakesLines(craft)
    if craft.product then
        local name, quality, icon = ItemName(craft.product)
        local inventory = addon.GetInventoryInfo(craft.product)
        local second = inventory.label
        local details = ui and ui.ReadItemDetails(craft.product)
        if not second and details and details.itemType then
            second = details.itemType
            if details.subType and details.subType ~= "" and details.subType ~= details.itemType then
                second = second .. SEPARATOR .. details.subType
            end
        elseif second and details and details.subType and inventory.classID ~= 15 then
            second = second .. SEPARATOR .. details.subType
        end
        return name or "Loading" .. ELLIPSIS, second or "", quality, icon or ItemIcon(craft.product)
    end
    local name, icon = SpellInfo(craft.spell)
    return name or CraftName(craft), "Enchant" .. SEPARATOR .. SectionTarget(craft), nil, icon or UNKNOWN_ICON
end

local function MaterialSource(itemID)
    if not data.materials then
        local map = {}
        for id, index in tostring(data.raw.materials or ""):gmatch("(%d+):(%d+)") do map[tonumber(id)] = tonumber(index) end
        data.materials = map
    end
    return Name(data.materials[itemID])
end

-- A material's own name when the client hasn't loaded the item yet, so a menu never lists item numbers.
local function MaterialName(itemID)
    local name = ItemName(itemID)
    if name then return name end
    if not data.materialNames then
        local names = {}
        for id, stored in tostring(data.raw.materialNames or ""):gmatch("(%d+):([^;]+)") do names[tonumber(id)] = stored end
        data.materialNames = names
    end
    return data.materialNames[itemID] or "Item " .. itemID
end

-- Searching -------------------------------------------------------------------------------------

local function Includes(text, search)
    return text ~= nil and text:lower():find(search, 1, true) ~= nil
end

local function MatchesSearch(craft, search, searchID)
    if search == "" then return true end
    if searchID then
        if craft.product == searchID then return true end
        for _, id in ipairs(craft.recipes) do if id == searchID then return true end end
        for index = 1, #craft.reagents, 2 do if craft.reagents[index] == searchID then return true end end
        return false
    end
    if Includes(CraftName(craft), search) then return true end
    if craft.product and Includes(ItemName(craft.product), search) then return true end
    for _, id in ipairs(craft.recipes) do
        if Includes(ItemName(id), search) then return true end
    end
    for index = 1, #craft.reagents, 2 do
        if Includes(ItemName(craft.reagents[index]), search) then return true end
    end
    local first, second = CraftSource(craft)
    return Includes(first, search) or Includes(second, search)
end

-- Details ---------------------------------------------------------------------------------------

local function RecipeSourceDetails(source, out)
    local kind = source.kind
    if kind == "vendor" or kind == "rep" then
        for _, vendor in ipairs(source.vendors) do
            local place = Place(vendor.zone, vendor.faction)
            out[#out + 1] = BULLET .. "Vendor: " .. vendor.name .. (place ~= "" and (", " .. place) or "")
                .. (vendor.limited and " (limited stock)" or "")
        end
        if source.more > 0 then out[#out + 1] = BULLET .. "And " .. source.more .. " more vendors" end
    elseif kind == "quest" then
        for _, quest in ipairs(source.quests) do
            local place = Place(quest.zone, quest.faction)
            out[#out + 1] = BULLET .. "Quest: " .. quest.title .. (place ~= "" and (", " .. place) or "")
        end
        if source.more > 0 then out[#out + 1] = BULLET .. "And " .. source.more .. " more quests" end
    elseif kind == "boss" or kind == "instance" or kind == "drop" or kind == "pickpocket" then
        local verb = kind == "pickpocket" and "Pickpocketed from " or "Drops from "
        for _, mob in ipairs(source.mobs) do
            out[#out + 1] = BULLET .. verb .. mob.name .. (mob.zone and (", " .. mob.zone) or "")
        end
        if source.more > 0 then
            out[#out + 1] = BULLET .. "And " .. source.more .. " more"
                .. (#source.zones > 0 and (", mostly in " .. table.concat(source.zones, ", ")) or "")
        end
    elseif kind == "zone" then
        local levels = LevelText(source.low, source.high)
        out[#out + 1] = BULLET .. "Drops from " .. source.count .. " kinds of mob in " .. (source.zone or "one zone")
            .. (levels and (", " .. levels) or "") .. (source.bosses > 0 and " (bosses too)" or "")
        if #source.top > 0 then out[#out + 1] = "    Most often: " .. table.concat(source.top, ", ") end
    elseif kind == "world" then
        local levels = LevelText(source.low, source.high)
        out[#out + 1] = BULLET .. "World drop: any of " .. source.count .. " kinds of mob" .. (levels and (", " .. levels) or "")
        if #source.zones > 0 then out[#out + 1] = "    Most often in " .. table.concat(source.zones, ", ") end
    elseif kind == "object" then
        out[#out + 1] = BULLET .. "Found in " .. Join(source.objects, source.moreObjects)
        if #source.zones > 0 then out[#out + 1] = "    In " .. Join(source.zones, source.moreZones, "zones") end
    elseif kind == "container" then
        local names = {}
        for _, id in ipairs(source.items) do names[#names + 1] = ItemName(id) or ELLIPSIS end
        out[#out + 1] = BULLET .. "Found inside " .. Join(names, source.more)
    elseif kind == "fishing" then
        out[#out + 1] = BULLET .. "A rare catch when fishing in " .. Join(source.zones, source.more, "zones")
    elseif source.text then
        out[#out + 1] = BULLET .. source.text
    end
end

local function DetailTexts(craft, known)
    local left, middle, right = {}, {}, {}
    local profession = craft.profession
    -- Where to get it.
    if craft.how:find("t") then
        local cost = Money(craft.cost)
        left[#left + 1] = BULLET .. TrainerPlace(craft) .. (cost and (", for " .. cost) or "")
    end
    if craft.how:find("a") then left[#left + 1] = BULLET .. "Known as soon as you learn " .. profession.name end
    for _, note in ipairs(Notes(craft)) do
        if not note:match("^Trainer: ") then left[#left + 1] = BULLET .. note end
    end
    for _, id in ipairs(craft.recipes) do
        local recipe = ReadRecipe(id)
        local name, quality = ItemName(id)
        local r, g, b = theme.QualityTextColor(quality)
        local heading = ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255),
            name or ("Recipe " .. id))
        local facts = { recipe and recipe.bind == 1 and "Bind on Pickup" or "Tradeable" }
        if recipe and recipe.skill > 0 then facts[#facts + 1] = "needs " .. profession.name .. " " .. recipe.skill end
        if #left > 0 then left[#left + 1] = " " end
        left[#left + 1] = heading .. Colored(colors.rowSecondary, SEPARATOR .. table.concat(facts, ", "))
        if recipe and recipe.spec then left[#left + 1] = BULLET .. "Only a " .. recipe.spec .. " can learn it" end
        if recipe and recipe.rep then
            left[#left + 1] = BULLET .. "Needs " .. recipe.rep .. (recipe.rank and (" " .. recipe.rank) or "")
        end
        for _, source in ipairs(recipe and recipe.sources or {}) do RecipeSourceDetails(source, left) end
    end
    if craft.spec and #craft.recipes == 0 then left[#left + 1] = BULLET .. "Only a " .. craft.spec .. " can learn it" end
    if #left == 0 then left[1] = "Where to learn it isn't known." end

    -- Materials, each with where it comes from.
    for index = 1, #craft.reagents, 2 do
        local id, amount = craft.reagents[index], craft.reagents[index + 1]
        local name, quality = ItemName(id)
        local r, g, b = theme.QualityTextColor(quality)
        middle[#middle + 1] = ("|T%s:14:14|t %d %s |cff%02x%02x%02x%s|r"):format(ItemIcon(id), amount, "\195\151",
            math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), name or ELLIPSIS)
        local source = MaterialSource(id)
        if source then middle[#middle + 1] = "      " .. Colored(colors.rowSecondary, source) end
    end
    if craft.tools then
        local tools, places = {}, {}
        for kind, id in craft.tools:gmatch("(%a)(%d+)") do
            if kind == "i" then
                tools[#tools + 1] = ItemName(tonumber(id)) or ELLIPSIS
            elseif FOCUS[tonumber(id)] then
                places[#places + 1] = FOCUS[tonumber(id)]
            end
        end
        if #tools > 0 then middle[#middle + 1] = "Tools: " .. table.concat(tools, ", ") end
        if #places > 0 then middle[#middle + 1] = "Made near " .. table.concat(places, " or ") end
    end
    if #middle == 0 then middle[1] = "No materials." end

    -- Skill and what you know.
    if craft.how:find("x") then
        right[1] = "No player can learn it."
    else
        local values = SkillLevels(craft)
        for index = 1, 4 do
            right[#right + 1] = Colored(SKILL_COLORS[index], SKILL_NAMES[index] .. " from " .. values[index])
                .. ": " .. SKILL_MEANING[index]
        end
    end
    if craft.count then right[#right + 1] = "Makes " .. craft.count .. " each time" end
    local skill = codex.PlayerSkill(profession.key)
    if skill then right[#right + 1] = "Your " .. profession.name .. ": " .. skill end
    if IsKnown(craft, known) then
        right[#right + 1] = Colored(SKILL_COLORS[3], "You know this recipe")
    elseif skill and codex.HasKnownData() then
        right[#right + 1] = "You don't know it yet"
    end
    return table.concat(left, "\n"), table.concat(middle, "\n"), table.concat(right, "\n")
end

-- Layout ----------------------------------------------------------------------------------------

-- Every crafting table has the same columns: the crafted item, where to get its recipe (on a boss page, the recipe
-- that drops there), the materials, and notes (the recipe item, the skill it is learned at, whether you know it),
-- then the + button at the right edge. The crafted item is the widest, where to get it the next.
-- Gathering pages have two: the find, and wide notes on where in the world it is.
function codex.LayoutColumns(width)
    width = math.max(width or 0, 420)
    local left = 6 + TOGGLE_SIZE + 6
    local right = width - 6 - ACTION_SIZE - 12
    local function Set(key, x, w)
        columns[key] = { left = x, right = x + w }
        return x + w + GAP
    end
    local room = right - left - MATERIALS_WIDTH - 3 * GAP
    local x = Set("makes", left, math.floor(room * 0.40))
    x = Set("source", x, math.floor(room * 0.33))
    x = Set("materials", x, MATERIALS_WIDTH)
    Set("notes", x, right - x)
    columns.rules = { columns.source.left - 5, columns.materials.left - 5, columns.notes.left - 5, right + 5 }
    left = 8
    x = Set("find", left, math.max(230, math.floor((right - left) * 0.30)))
    Set("where", x, right - x)
    columns.gatherRules = { columns.where.left - 5, right + 5 }
    columns.width = width
    layoutVersion = layoutVersion + 1
end

-- The height a block of detail text takes at a width. The measuring string stays shown but invisible: a hidden
-- one may not lay its text out. At least one line per line break, should the client measure nothing.
local function Measure(width, text, font)
    font = font or theme.fonts.Small
    if not measure then
        measure = UIParent:CreateFontString(nil, "BACKGROUND")
        measure:SetAlpha(0)
        measure:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 100, -100)
        measure:SetWordWrap(true)
        measure:SetJustifyH("LEFT")
    end
    measure:SetFontObject(font)
    measure:SetWidth(width)
    measure:SetText(text)
    local _, size = font:GetFont()
    local _, breaks = text:gsub("\n", "")
    local measured = math.ceil(measure:GetStringHeight() or 0)
    measure:SetText("")
    return math.max(measured, (breaks + 1) * math.ceil((size or 11) + 2))
end
codex.Measure = Measure

local function DetailWidths()
    local width = columns.width or 800
    local left, right = 6 + TOGGLE_SIZE + 6, width - 12
    local room = right - left - 2 * 16
    local first = math.floor(room * 0.42)
    local second = math.floor(room * 0.33)
    return left, { first, second, room - first - second }
end

local function TitleHeight()
    local _, size = theme.fonts.Small:GetFont()
    return math.ceil((size or 11) + 6)
end

-- The detail row's height for its text at the current width.
local function DetailExtent(detail, known)
    local texts = { DetailTexts(detail.craft, known) }
    detail.texts = texts
    local _, widths = DetailWidths()
    local tallest = 0
    for index = 1, 3 do tallest = math.max(tallest, Measure(widths[index], texts[index])) end
    return DETAIL_PADDING * 2 + TitleHeight() + tallest + 4
end

-- Elements ---------------------------------------------------------------------------------------

local function EntryMap(entries)
    if entryMapFor ~= entries then
        entryMap = {}
        for _, entry in ipairs(entries or {}) do entryMap[entry.id] = entryMap[entry.id] or entry end
        entryMapFor = entries
    end
    return entryMap
end

-- What "+" saves: the crafted item, or for an enchant the formula.
local function SaveTarget(craft, byID)
    if craft.product and byID[craft.product] then return byID[craft.product] end
    for _, id in ipairs(craft.recipes) do
        if byID[id] then return byID[id] end
    end
end

local function SortValue(craft)
    local key = sort.key
    if key == "makes" then
        return (craft.product and ItemName(craft.product) or CraftName(craft)):lower()
    elseif key == "source" then
        local first, _, rank = CraftSource(craft)
        return ("%03d %s"):format(rank, first:lower())
    elseif key == "materials" then
        return #craft.reagents / 2
    end
    return craft.learn * 10000 + craft.yellow
end

function codex.SetSort(key)
    if not key then
        sort.key, sort.ascending = "skill", true
    elseif sort.key == key then
        sort.ascending = not sort.ascending
    else
        sort.key, sort.ascending = key, true
    end
    -- Saved per character; the default (by skill, low to high) saves nothing.
    local default = sort.key == "skill" and sort.ascending
    addon.GetPreferences().codexSort = not default and { key = sort.key, ascending = sort.ascending } or nil
end

-- The saved sort, when the window opens. Unknown keys (a column that was renamed) fall back to the default.
local SORT_KEYS = { skill = true, makes = true, source = true, materials = true }
function codex.RestoreSort()
    local saved = addon.GetPreferences().codexSort
    if type(saved) == "table" and type(saved.key) == "string" and SORT_KEYS[saved.key] then
        sort.key, sort.ascending = saved.key, saved.ascending == true
    else
        sort.key, sort.ascending = "skill", true
    end
end

local function DetailFor(holder, craft, mode, known)
    local detail = holder.codexDetail
    if not detail then
        detail = { isCraftDetail = true, craft = craft, mode = mode }
        holder.codexDetail = detail
    end
    detail.extent = DetailExtent(detail, known)
    return detail
end

-- The rows for one profession (and section), filtered, sorted and grouped by section. Returns the elements, the
-- number of crafts, and the element to scroll to for an item opened from a wish list.
function codex.BuildElements(view)
    local loaded = Data()
    local profession = loaded and loaded.byKey[view.profession]
    if not profession then return {}, 0 end
    pendingNames = false
    local crafts = ReadCrafts(profession)
    local filters = codex.GetFilters()
    local known = KnownCrafts()
    local byID = EntryMap(view.entries)
    local search = view.search or ""
    local searchID = search:match("^%d+$") and tonumber(search)
    local list, focus, saveTargets = {}, nil, {}
    for _, craft in ipairs(crafts) do
        if not view.section or craft.section == view.section then
            local entry = SaveTarget(craft, byID)
            local focused = view.focusedItem ~= nil and entry ~= nil and (craft.product == view.focusedItem
                or (byID[view.focusedItem] and craft == profession.byRecipe[view.focusedItem]))
            if focused or (PassesFilters(craft, filters, known) and MatchesSearch(craft, search, searchID)
                and not (view.hideSaved and entry and view.destination[entry.id])) then
                saveTargets[craft] = entry or false
                list[#list + 1] = craft
                if focused then focus = craft end
            end
        end
    end
    -- An item opened from a wish list shows its details once.
    if focus and focusShown ~= view.focusedItem then
        expanded.codex[focus.spell] = true
        focusShown = view.focusedItem
    elseif not view.focusedItem then
        focusShown = nil
    end
    local values = {}
    for _, craft in ipairs(list) do values[craft] = SortValue(craft) end
    table.sort(list, function(a, b)
        local x, y = values[a], values[b]
        if x ~= y then
            if sort.ascending then return x < y end
            return x > y
        end
        if a.learn ~= b.learn then return a.learn < b.learn end
        return a.spell < b.spell
    end)
    local bySection = {}
    for _, craft in ipairs(list) do
        bySection[craft.section] = bySection[craft.section] or {}
        table.insert(bySection[craft.section], craft)
    end
    local elements, focusElement = {}, nil
    for index, name in ipairs(loaded.sections) do
        local group = bySection[index]
        if group then
            elements[#elements + 1] = { isHeader = true, title = name, subtitle = profession.name,
                countText = #group == 1 and "1 recipe" or (#group .. " recipes") }
            for _, craft in ipairs(group) do
                local element = craft.element
                if not element then
                    element = { isCraft = true, craft = craft, mode = "codex" }
                    craft.element = element
                end
                element.entry = saveTargets[craft] or nil
                elements[#elements + 1] = element
                if craft == focus then focusElement = element end
                if expanded.codex[craft.spell] then elements[#elements + 1] = DetailFor(craft, craft, "codex", known) end
            end
        end
    end
    codex.current = profession
    return elements, #list, focusElement
end

-- A recipe on another Browse page (a boss, a reputation, a quest): its codex row, and its details when open.
-- False if the item isn't a recipe the codex knows.
function codex.AppendRecipe(out, item, mode)
    mode = mode == "list" and "list" or "drops"
    local craft = codex.CraftForRecipe(item.id)
    if not craft then return false end
    local element = item.codexElement
    if not element or element.craft ~= craft or element.mode ~= mode then
        element = { isCraft = true, craft = craft, mode = mode, entry = item }
        item.codexElement = element
        item.codexDetail = nil
    end
    out[#out + 1] = element
    if expanded[mode][craft.spell] then out[#out + 1] = DetailFor(item, craft, mode, KnownCrafts()) end
    return true
end

-- Search everywhere -------------------------------------------------------------------------------

-- The craft an item is made by or a recipe teaches, and whether the item is the recipe.
local function CraftFor(itemID)
    local craft = codex.CraftForRecipe(itemID)
    if craft then return craft, true end
    local loaded = Data()
    if not loaded or not itemID then return nil end
    if not loaded.productProfession then
        -- Only the product field of each craft is read here; a profession is parsed once one of its crafts shows.
        local map = {}
        for _, profession in ipairs(loaded.professions) do
            for record in profession.stored.crafts:gmatch("[^;]+") do
                local product = tonumber(record:match("^%d+,(%d+),"))
                if product and product > 0 then map[product] = map[product] or profession end
            end
        end
        loaded.productProfession = map
    end
    local profession = loaded.productProfession[itemID]
    if not profession then return nil end
    ReadCrafts(profession)
    return profession.byProduct[itemID], false
end

-- Crafts with no item of their own (enchants) are found by their name.
local function NamedCrafts(search, found)
    local loaded = Data()
    if not loaded.unnamedCrafts then
        local list = {}
        for _, profession in ipairs(loaded.professions) do
            for record in profession.stored.crafts:gmatch("[^;]+") do
                local spell = tonumber(record:match("^(%d+),0,"))
                if spell then list[#list + 1] = { spell = spell, profession = profession } end
            end
        end
        loaded.unnamedCrafts = list
    end
    for _, unnamed in ipairs(loaded.unnamedCrafts) do
        if not unnamed.name then
            local name = SpellInfo(unnamed.spell)
            unnamed.name = name and name:lower()
        end
        if unnamed.name and unnamed.name:find(search, 1, true) then
            ReadCrafts(unnamed.profession)
            for _, craft in ipairs(unnamed.profession.crafts) do
                if craft.spell == unnamed.spell then found[#found + 1] = craft end
            end
        end
    end
end

local function OnlyCrafted(item)
    for _, source in ipairs(item.sources or { item }) do
        if source.category ~= "Crafting" then return false end
    end
    return true
end

-- Search everywhere: a crafted item and its recipe are one craft, shown once with the crafting columns under their
-- own heading, after the item results. An item you can also get another way (a drop, a vendor, a quest) keeps its
-- item row too. Returns the elements, the number of crafts and the number of item rows.
function codex.AppendSearchResults(out, items, entries, search)
    if not Data() then
        for _, item in ipairs(items) do out[#out + 1] = item end
        return out, 0, #items
    end
    local crafts, seen, plain = {}, {}, {}
    for _, item in ipairs(items) do
        local craft, isRecipe = CraftFor(item.id)
        if craft and not seen[craft] then
            seen[craft] = true
            crafts[#crafts + 1] = craft
        end
        if not craft or (not isRecipe and not OnlyCrafted(item)) then plain[#plain + 1] = item end
    end
    search = (search or ""):lower()
    if #search >= 3 and not search:match("^%d+$") then
        local named = {}
        NamedCrafts(search, named)
        for _, craft in ipairs(named) do
            if not seen[craft] then
                seen[craft] = true
                crafts[#crafts + 1] = craft
            end
        end
    end
    for _, item in ipairs(plain) do out[#out + 1] = item end
    if #crafts == 0 then return out, 0, #plain end
    local values = {}
    for _, craft in ipairs(crafts) do values[craft] = SortValue(craft) end
    table.sort(crafts, function(a, b)
        local x, y = values[a], values[b]
        if x ~= y then
            if sort.ascending then return x < y end
            return x > y
        end
        if a.profession ~= b.profession then return a.profession.index < b.profession.index end
        return a.spell < b.spell
    end)
    -- With items above, the crafts get a heading and column names; on their own, the window's header names them.
    if #plain > 0 then
        out[#out + 1] = { isHeader = true, title = "Professions", subtitle = "Crafted items and the recipes that teach them",
            countText = #crafts == 1 and "1 craft" or (#crafts .. " crafts") }
        out[#out + 1] = { isCraftCaptions = true, mode = "search", extent = CAPTION_HEIGHT }
    end
    local byID = EntryMap(entries)
    local known = KnownCrafts()
    for _, craft in ipairs(crafts) do
        local element = craft.searchElement
        if not element then
            element = { isCraft = true, craft = craft, mode = "search" }
            craft.searchElement = element
        end
        element.entry = SaveTarget(craft, byID)
        out[#out + 1] = element
        if expanded.search[craft.spell] then out[#out + 1] = DetailFor(craft, craft, "search", known) end
    end
    return out, #crafts, #plain
end

-- Gathering pages -----------------------------------------------------------------------------------

local function FindText(find)
    local lines = {}
    if find.how ~= "" then lines[1] = find.how end
    local zones, shown = find.zones, {}
    for index = 1, math.min(find.shown, #zones) do shown[index] = ZoneText(find, index) end
    -- Gear has no zones; a catch from pools alone names the pools' zones in its note.
    if #shown > 0 then
        local text = (#zones > 1 and "Most in " or "In ") .. table.concat(shown, ", ")
        local more = #zones - #shown
        if more > 0 then text = text .. " (+" .. more .. (more == 1 and " more zone)" or " more zones)") end
        lines[#lines + 1] = text
    end
    if find.note then lines[#lines + 1] = Colored(colors.rowSecondary, find.note) end
    return table.concat(lines, "\n")
end

local function MatchesFind(find, search)
    if search == "" then return true end
    if Includes(ItemName(find.id), search) or Includes(find.how, search) or Includes(find.note, search) then return true end
    for _, zone in ipairs(find.zones) do
        if Includes(codex.GatherZone(zone), search) then return true end
    end
    return false
end

local function PassesGather(find, filters)
    if next(filters.tiers) and not filters.tiers[TierOf(find.skill)] then return false end
    if next(filters.zones) then
        for _, zone in ipairs(find.zones) do
            if filters.zones[codex.GatherZone(zone)] then return true end
        end
        return false
    end
    return true
end

-- The rows of a gathering page (and section), grouped by section. Returns the elements, the number of finds, and
-- the element to scroll to for an item opened from a wish list.
function codex.BuildGatherElements(view)
    local profession = ReadFinds(view.profession)
    if not profession then return {}, 0 end
    codex.currentGather = profession
    local filters = codex.GetFilters()
    local byID = EntryMap(view.entries)
    local search = (view.search or ""):lower()
    if not columns.where then codex.LayoutColumns(800) end
    local width = columns.where.right - columns.where.left
    local elements, count, focusElement, section = {}, 0, nil, nil
    local groups = {}
    for _, find in ipairs(profession.finds) do
        if not view.section or find.section == view.section then
            local entry = byID[find.id]
            local focused = view.focusedItem == find.id
            if focused or (PassesGather(find, filters) and MatchesFind(find, search)
                and not (view.hideSaved and entry and view.destination[find.id])) then
                if find.section ~= section then
                    section = find.section
                    groups[#groups + 1] = { isHeader = true, title = profession.sections[section - GATHER_BASE] or "",
                        subtitle = profession.key, count = 0 }
                    elements[#elements + 1] = groups[#groups]
                end
                local group = groups[#groups]
                group.count = group.count + 1
                local element = find.element
                if not element then
                    element = { isGather = true, find = find }
                    find.element = element
                end
                element.entry = entry
                -- The notes wrap to the column; the row grows to fit them.
                if element.layoutVersion ~= layoutVersion then
                    element.layoutVersion = layoutVersion
                    element.text = FindText(find)
                    element.extent = math.max(ROW_HEIGHT, Measure(width, element.text, theme.fonts.Body) + 16)
                end
                elements[#elements + 1] = element
                count = count + 1
                if focused then focusElement = element end
            end
        end
    end
    for _, group in ipairs(groups) do
        group.countText = codex.GatherNoun(profession.key, group.count)
        group.count = nil
    end
    return elements, count, focusElement
end

-- Whether shown details still wait for item names, so the list is rebuilt (and resized) when they arrive.
function codex.HasExpanded()
    return next(expanded.codex) ~= nil or next(expanded.drops) ~= nil or next(expanded.list) ~= nil
end

function codex.NeedsRebuild()
    return pendingNames and codex.HasExpanded()
end

-- Sorting by crafted item name needs names, so arriving item data re-sorts the list.
function codex.SortNeedsNames()
    return sort.key == "makes"
end

local function Toggle(element)
    -- A guide box (how to earn reputation, where to fish) folds and opens; gathering finds have no details to open.
    if element.isGuide then
        element.toggle()
        if ui then
            ui.HideTooltip()
            ui.Refresh(true)
        end
        return
    end
    if not element.craft then return end
    local open = expanded[element.mode]
    local spell = element.craft.spell
    open[spell] = not open[spell] or nil
    if ui then
        ui.HideTooltip()
        ui.Refresh(true)
    end
end
codex.Toggle = Toggle

-- Rows ------------------------------------------------------------------------------------------

local function OwnTooltip(owner)
    if ui then ui.OwnTooltip(owner) end
end

local function LeaveTooltip()
    if ui then ui.HideTooltip() end
end

local function ItemCell(parent)
    local cell = CreateFrame("Button", nil, parent)
    cell:SetHeight(ROW_HEIGHT)
    cell.iconFrame = CreateFrame("Frame", nil, cell)
    cell.iconFrame:SetSize(ICON_SIZE, ICON_SIZE)
    cell.iconFrame:SetPoint("LEFT", 0, 0)
    cell.border = cell.iconFrame:CreateTexture(nil, "BACKGROUND")
    cell.border:SetAllPoints()
    cell.icon = cell.iconFrame:CreateTexture(nil, "ARTWORK")
    cell.icon:SetPoint("TOPLEFT", 2, -2)
    cell.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    cell.count = theme.Label(cell.iconFrame, "Small", colors.text)
    cell.count:SetPoint("BOTTOMRIGHT", -1, 1)
    cell.name = theme.RowLabel(cell, "Item")
    cell.name:SetPoint("TOPLEFT", ICON_SIZE + 8, -7)
    cell.name:SetPoint("RIGHT", 0, 0)
    cell.name:SetJustifyH("LEFT")
    cell.name:SetWordWrap(false)
    cell.sub = theme.RowLabel(cell, "Small", colors.rowSecondary)
    cell.sub:SetPoint("TOPLEFT", ICON_SIZE + 8, -24)
    cell.sub:SetPoint("RIGHT", 0, 0)
    cell.sub:SetJustifyH("LEFT")
    cell.sub:SetWordWrap(false)
    cell:SetScript("OnLeave", LeaveTooltip)
    return cell
end

local function SetItemCell(cell, name, sub, quality, icon)
    cell.name:SetText(name)
    if quality then cell.name:SetTextColor(theme.QualityTextColor(quality)) else theme.SetTextColor(cell.name, colors.rowText) end
    cell.sub:SetText(sub or "")
    cell.icon:SetTexture(icon or UNKNOWN_ICON)
    cell.border:SetColorTexture(theme.QualityBorderColor(quality))
end

-- Two lines of text in a column: a first line and a quieter second one.
local function TextCell(parent)
    local cell = CreateFrame("Button", nil, parent)
    cell:SetHeight(ROW_HEIGHT)
    cell.first = theme.RowLabel(cell, "Body")
    cell.first:SetPoint("TOPLEFT", 0, -8)
    cell.first:SetPoint("RIGHT")
    cell.first:SetJustifyH("LEFT")
    cell.first:SetWordWrap(false)
    cell.second = theme.RowLabel(cell, "Small", colors.rowSecondary)
    cell.second:SetPoint("TOPLEFT", 0, -24)
    cell.second:SetPoint("RIGHT")
    cell.second:SetJustifyH("LEFT")
    cell.second:SetWordWrap(false)
    cell:SetScript("OnLeave", LeaveTooltip)
    return cell
end

-- The same + button as item rows (see Lootique.lua's SetActionState). entryOf(row) is what it saves.
local function ActionButton(row, frame, entryOf, describe)
    local action = CreateFrame("Button", nil, frame)
    action:SetSize(ACTION_SIZE, ACTION_SIZE)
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
    action.remove:Hide()
    local highlight = action:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    theme.SetColor(highlight, colors.glow)
    action:SetScript("OnClick", function()
        local entry = entryOf(row)
        if not entry or not ui then return end
        if ui.HandleItemModifiers(entry) then return end
        ui.ToggleSave(entry)
    end)
    action:SetScript("OnEnter", function(self)
        local entry = entryOf(row)
        if not entry or not ui then return end
        OwnTooltip(self)
        local state, listName = ui.SaveState(entry)
        if state == "saved" then
            GameTooltip:SetText("Saved to " .. listName)
            GameTooltip:AddLine("Click to remove it from the list.", 1, 1, 1, true)
        elseif state == "blocked" then
            GameTooltip:SetText("Another class's gear")
            GameTooltip:AddLine("Your class can't use this. To save it for someone else, pick a custom list under Add to, bottom right.", 1, 1, 1, true)
        else
            GameTooltip:SetText("Add to " .. listName)
            if describe then GameTooltip:AddLine(describe(row, entry), 1, 1, 1, true) end
        end
        GameTooltip:Show()
    end)
    action:SetScript("OnLeave", LeaveTooltip)
    return action
end

local function Rule(frame)
    local rule = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    rule:SetWidth(1)
    theme.SetColor(rule, colors.rowRule)
    return rule
end

local function PlaceRules(frame, rules)
    for index, rule in ipairs(frame.rules) do
        local x = rules[index]
        rule:SetShown(x ~= nil)
        if x then
            rule:ClearAllPoints()
            rule:SetPoint("TOP", frame, "TOPLEFT", x, 0)
            rule:SetPoint("BOTTOM", frame, "BOTTOMLEFT", x, 0)
        end
    end
end

local function BuildCells(row)
    local frame = CreateFrame("Frame", nil, row)
    frame:SetAllPoints()
    row.codex = frame
    frame.rules = {}
    for index = 1, 4 do frame.rules[index] = Rule(frame) end
    frame.toggle = frame:CreateTexture(nil, "ARTWORK")
    frame.toggle:SetSize(TOGGLE_SIZE, TOGGLE_SIZE)
    frame.toggle:SetPoint("LEFT", 6, 0)

    local function Clicked(self)
        local element = row.codexElement
        if not element then return end
        if self.itemID and ui and ui.HandleItemModifiers({ id = self.itemID }) then return end
        Toggle(element)
    end
    local function Hint()
        GameTooltip:AddLine("Click to see where to get it and what you need.", 0.25, 1, 0.25, true)
        GameTooltip:Show()
    end

    -- Crafted Item.
    frame.makes = ItemCell(frame)
    frame.makes:SetScript("OnClick", Clicked)
    frame.makes:SetScript("OnEnter", function(self)
        local element = row.codexElement
        if not element then return end
        OwnTooltip(self)
        local craft = element.craft
        if craft.product then
            GameTooltip:SetHyperlink("item:" .. craft.product)
        else
            -- An enchant: the craft spell's own tooltip, where the client has it.
            local shown = GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, craft.spell)
            if not shown then GameTooltip:SetText(CraftName(craft)) end
        end
        Hint()
    end)

    -- Source: where to get the recipe. On a boss page, the recipe that drops there.
    frame.recipe = ItemCell(frame)
    frame.recipe:SetScript("OnClick", Clicked)
    frame.recipe:SetScript("OnEnter", function(self)
        if not row.codexElement or not self.itemID then return end
        OwnTooltip(self)
        GameTooltip:SetHyperlink("item:" .. self.itemID)
        Hint()
    end)
    frame.source = TextCell(frame)
    frame.source:SetScript("OnClick", Clicked)
    frame.source:SetScript("OnEnter", function(self)
        local element = row.codexElement
        if not element then return end
        OwnTooltip(self)
        if element.mode == "list" then
            local first, second = self.first:GetText(), self.second:GetText()
            GameTooltip:SetText(first or "")
            if second and second ~= "" then GameTooltip:AddLine(second, 1, 1, 1, true) end
            GameTooltip:AddLine("Click to see where else you can get it.", 0.25, 1, 0.25, true)
            GameTooltip:Show()
            return
        end
        GameTooltip:SetText("Where to get the recipe")
        local lines = {}
        local craft = element.craft
        if craft.how:find("t") then lines[#lines + 1] = TrainerPlace(craft) end
        for _, id in ipairs(craft.recipes) do
            local recipe = ReadRecipe(id)
            for _, source in ipairs(recipe and recipe.sources or {}) do RecipeSourceDetails(source, lines) end
        end
        if #lines == 0 then lines[1] = (CraftSource(craft)) end
        for index = 1, math.min(#lines, 8) do GameTooltip:AddLine(lines[index], 1, 1, 1, true) end
        if #lines > 8 then GameTooltip:AddLine("+" .. (#lines - 8) .. " more lines", 0.73, 0.73, 0.73) end
        GameTooltip:AddLine("Click to see it all.", 0.25, 1, 0.25)
        GameTooltip:Show()
    end)

    -- Materials: up to eight icons with counts.
    frame.materials = {}
    for index = 1, 8 do
        local button = CreateFrame("Button", nil, frame)
        button:SetSize(MATERIAL_CELL, MATERIAL_ICON + 2)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(MATERIAL_ICON, MATERIAL_ICON)
        button.icon:SetPoint("LEFT", 0, 0)
        button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        button.count = theme.RowLabel(button, "Small", colors.rowText)
        button.count:SetPoint("LEFT", button.icon, "RIGHT", 2, 0)
        button:SetScript("OnClick", function(self)
            if self.itemID and ui and ui.HandleItemModifiers({ id = self.itemID }) then return end
            if row.codexElement then Toggle(row.codexElement) end
        end)
        button:SetScript("OnEnter", function(self)
            if not self.itemID then return end
            OwnTooltip(self)
            GameTooltip:SetHyperlink("item:" .. self.itemID)
            local source = MaterialSource(self.itemID)
            GameTooltip:AddLine("Needs " .. self.amount .. (source and (SEPARATOR .. source) or ""), 0.25, 1, 0.25, true)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", LeaveTooltip)
        frame.materials[index] = button
    end

    -- Notes: the recipe item, the skill it is learned at and what else limits it.
    frame.notes = TextCell(frame)
    frame.notes:SetScript("OnClick", Clicked)
    frame.notes:SetScript("OnEnter", function(self)
        local element = row.codexElement
        if not element then return end
        local craft = element.craft
        OwnTooltip(self)
        if self.itemID then
            GameTooltip:SetHyperlink("item:" .. self.itemID)
        else
            GameTooltip:SetText(self.first:GetText() or "")
        end
        if craft.how:find("x") then
            GameTooltip:AddLine("No player can learn it.", 1, 1, 1, true)
        else
            GameTooltip:AddLine("Learned at " .. craft.profession.name .. " " .. craft.learn .. ".", 1, 1, 1, true)
            local values = SkillLevels(craft)
            for index = 1, 4 do
                GameTooltip:AddDoubleLine(SKILL_NAMES[index] .. " from " .. values[index], SKILL_MEANING[index],
                    SKILL_COLORS[index][1] + 0.2, SKILL_COLORS[index][2] + 0.2, SKILL_COLORS[index][3] + 0.2, 1, 1, 1)
            end
        end
        local skill = codex.PlayerSkill(craft.profession.key)
        if skill then GameTooltip:AddLine("Your " .. craft.profession.name .. ": " .. skill, 0.25, 1, 0.25) end
        Hint()
    end)

    frame.action = ActionButton(row, frame, function(owner)
        return owner.codexElement and owner.codexElement.entry
    end, function(owner, entry)
        return owner.codexElement.craft.product == entry.id and "Saves the crafted item." or "Saves the recipe."
    end)
    return frame
end

local function LayoutCells(frame, mode)
    local key = mode .. ":" .. layoutVersion
    if frame.layoutKey == key then return end
    frame.layoutKey = key
    local function Place(region, column)
        region:ClearAllPoints()
        region:SetPoint("LEFT", frame, "LEFT", column.left, 0)
        region:SetWidth(column.right - column.left)
    end
    Place(frame.makes, columns.makes)
    -- A boss page shows the recipe item that drops there; everywhere else, where to get it.
    local drops = mode == "drops"
    frame.recipe:SetShown(drops)
    frame.source:SetShown(not drops)
    Place(drops and frame.recipe or frame.source, columns.source)
    Place(frame.notes, columns.notes)
    frame.materialLines = nil
    PlaceRules(frame, columns.rules)
end

local function FillCells(row, element)
    local frame = row.codex
    local craft, mode = element.craft, element.mode
    LayoutCells(frame, mode)
    frame.toggle:SetTexture(expanded[mode][craft.spell] and "Interface\\Buttons\\UI-MinusButton-Up"
        or "Interface\\Buttons\\UI-PlusButton-Up")
    local name, sub, quality, icon = MakesLines(craft)
    SetItemCell(frame.makes, name, sub, quality, icon)
    frame.makes.itemID = craft.product
    frame.makes.count:SetText(craft.count or "")
    if mode == "drops" then
        local recipeID
        name, sub, quality, icon, recipeID = RecipeLines(craft, element.entry)
        SetItemCell(frame.recipe, name, sub, quality, icon)
        frame.recipe.itemID = recipeID
        frame.recipe.count:SetText("")
    else
        local first, second = "", ""
        if mode == "list" then
            if ui and ui.ItemSource and element.entry then first, second = ui.ItemSource(element.entry) end
        else
            first, second = CraftSource(craft)
        end
        frame.source.first:SetText(first or "")
        frame.source.second:SetText(second or "")
    end
    -- Up to four materials sit on one line in the middle of the row; five to eight take two lines.
    local lines = #craft.reagents > 8 and 2 or 1
    if frame.materialLines ~= lines then
        frame.materialLines = lines
        local left = columns.materials.left
        for index, button in ipairs(frame.materials) do
            local column, line = (index - 1) % 4, math.floor((index - 1) / 4)
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", frame, "LEFT", left + column * MATERIAL_CELL, (lines == 1 and 9 or 19) - line * 20)
        end
    end
    for index, button in ipairs(frame.materials) do
        local id = craft.reagents[index * 2 - 1]
        button:SetShown(id ~= nil)
        if id then
            button.itemID, button.amount = id, craft.reagents[index * 2]
            button.icon:SetTexture(ItemIcon(id))
            button.count:SetText(button.amount)
        end
    end
    local first, second, noteQuality, recipeID = NotesLines(craft, mode, element.entry)
    frame.notes.first:SetText(first)
    if recipeID then
        frame.notes.first:SetTextColor(theme.QualityTextColor(noteQuality))
    else
        theme.SetTextColor(frame.notes.first, colors.rowText)
    end
    frame.notes.second:SetText(second)
    frame.notes.itemID = recipeID
    local entry = element.entry
    frame.action:SetShown(entry ~= nil and ui ~= nil)
    if entry and ui then ui.SetActionState(frame.action, (ui.SaveState(entry))) end
end

-- Column names above a page's crafting rows (a boss's Recipes, the crafting part of Search everywhere), styled like
-- the window's own column header: the rows below are a table of their own.
local function FillCaptions(row, element)
    local bar = row.codexCaptions
    if not bar then
        bar = CreateFrame("Frame", nil, row)
        bar:SetAllPoints()
        theme.Surface(bar, "columnHeader")
        bar.labels, bar.rules = {}, {}
        for index = 1, 4 do
            bar.labels[index] = theme.Label(bar, "Small", colors.columnText)
            bar.labels[index]:SetJustifyH("LEFT")
            local rule = bar:CreateTexture(nil, "ARTWORK")
            rule:SetWidth(1)
            theme.SetColor(rule, colors.columnDivider)
            bar.rules[index] = rule
        end
        row.codexCaptions = bar
    end
    local names = { "Crafted Item", element.mode == "drops" and "Recipe" or "Source", "Materials", "Notes" }
    for index, key in ipairs({ "makes", "source", "materials", "notes" }) do
        local label = bar.labels[index]
        label:ClearAllPoints()
        label:SetPoint("LEFT", bar, "LEFT", columns[key].left, 0)
        label:SetText(names[index])
        local rule = bar.rules[index]
        local x = columns.rules[index]
        rule:ClearAllPoints()
        rule:SetPoint("TOP", bar, "TOPLEFT", x, -4)
        rule:SetPoint("BOTTOM", bar, "BOTTOMLEFT", x, 4)
    end
    bar:Show()
end

local function BuildDetail(row)
    local frame = CreateFrame("Frame", nil, row)
    frame:SetAllPoints()
    row.codexDetail = frame
    frame.fill = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    frame.fill:SetAllPoints()
    theme.SetColor(frame.fill, colors.rowStripe, 0.65)
    frame.bar = frame:CreateTexture(nil, "ARTWORK")
    frame.bar:SetWidth(2)
    frame.bar:SetPoint("TOPLEFT", 6 + TOGGLE_SIZE / 2, 0)
    frame.bar:SetPoint("BOTTOMLEFT", 6 + TOGGLE_SIZE / 2, 0)
    theme.SetColor(frame.bar, colors.branch)
    frame.titles, frame.texts = {}, {}
    for index, title in ipairs({ "WHERE TO GET THE RECIPE", "MATERIALS", "SKILL" }) do
        local label = theme.RowLabel(frame, "Small", colors.ink)
        label:SetText(title)
        label:SetJustifyH("LEFT")
        frame.titles[index] = label
        local text = theme.RowLabel(frame, "Small", colors.rowText)
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        text:SetWordWrap(true)
        frame.texts[index] = text
    end
    return frame
end

local function FillDetail(row, element)
    local frame = row.codexDetail
    local left, widths = DetailWidths()
    local x = left
    for index = 1, 3 do
        frame.titles[index]:ClearAllPoints()
        frame.titles[index]:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -DETAIL_PADDING)
        frame.texts[index]:ClearAllPoints()
        frame.texts[index]:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -(DETAIL_PADDING + TitleHeight()))
        frame.texts[index]:SetWidth(widths[index])
        frame.texts[index]:SetText(element.texts and element.texts[index] or "")
        x = x + widths[index] + 16
    end
end

-- A gathering row: the find, and its notes on where in the world it is.
local function BuildGather(row)
    local frame = CreateFrame("Frame", nil, row)
    frame:SetAllPoints()
    row.codexGather = frame
    frame.rules = { Rule(frame), Rule(frame) }
    frame.item = ItemCell(frame)
    frame.item:SetScript("OnClick", function(self)
        if self.itemID and ui then ui.HandleItemModifiers({ id = self.itemID }) end
    end)
    frame.item:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        OwnTooltip(self)
        GameTooltip:SetHyperlink("item:" .. self.itemID)
        GameTooltip:Show()
    end)
    frame.notes = CreateFrame("Button", nil, frame)
    frame.notes.text = theme.RowLabel(frame.notes, "Body")
    frame.notes.text:SetPoint("LEFT")
    frame.notes.text:SetJustifyH("LEFT")
    frame.notes.text:SetJustifyV("MIDDLE")
    frame.notes.text:SetWordWrap(true)
    frame.notes:SetScript("OnEnter", function(self)
        local element = row.codexElement
        if not element or not element.find then return end
        local find = element.find
        OwnTooltip(self)
        GameTooltip:SetText(ItemName(find.id) or "Where to find it")
        if find.how ~= "" then GameTooltip:AddLine(find.how, 1, 1, 1, true) end
        local zones = {}
        for index in ipairs(find.zones) do zones[index] = ZoneText(find, index, true) end
        if #zones > 0 then GameTooltip:AddLine("Found in " .. table.concat(zones, ", "), 1, 1, 1, true) end
        if find.chances and find.profession == "Fishing" then
            GameTooltip:AddLine("The percentage is your chance to get it. The number in brackets is the skill you need there.", 0.7, 0.7, 0.7, true)
        end
        if find.note then GameTooltip:AddLine(find.note, 0.25, 1, 0.25, true) end
        GameTooltip:Show()
    end)
    frame.notes:SetScript("OnLeave", LeaveTooltip)
    frame.action = ActionButton(row, frame, function(owner)
        return owner.codexElement and owner.codexElement.entry
    end)
    return frame
end

local function FillGather(row, element)
    local frame = row.codexGather
    local find = element.find
    if frame.layoutVersion ~= layoutVersion then
        frame.layoutVersion = layoutVersion
        frame.item:ClearAllPoints()
        frame.item:SetPoint("LEFT", frame, "LEFT", columns.find.left, 0)
        frame.item:SetWidth(columns.find.right - columns.find.left)
        frame.notes:ClearAllPoints()
        frame.notes:SetPoint("TOPLEFT", frame, "TOPLEFT", columns.where.left, 0)
        frame.notes:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", columns.where.right, 0)
        frame.notes.text:SetWidth(columns.where.right - columns.where.left)
        PlaceRules(frame, columns.gatherRules)
    end
    local name, quality, icon = ItemName(find.id)
    SetItemCell(frame.item, name or ("Loading" .. ELLIPSIS), codex.GatherSkillText(find), quality, icon or ItemIcon(find.id))
    frame.item.itemID = find.id
    frame.item.count:SetText("")
    frame.notes.text:SetText(element.text)
    local entry = element.entry
    frame.action:SetShown(entry ~= nil and ui ~= nil)
    if entry and ui then ui.SetActionState(frame.action, (ui.SaveState(entry))) end
end

-- Guide boxes ----------------------------------------------------------------------------------

-- A box above a page's list: how to earn a faction's reputation, or where to fish. Click anywhere on it to fold it
-- to its first line or open it again; toggle keeps the choice.
local GUIDE_PADDING = 10
local GUIDE_TEXT_LEFT = GUIDE_PADDING + TOGGLE_SIZE + 6

function codex.GuideElement(key, text, collapsed, width, toggle)
    local height = Measure(math.max(200, (width or 800) - GUIDE_TEXT_LEFT - GUIDE_PADDING), text, theme.fonts.Body)
    return { isGuide = true, key = key, text = text, collapsed = collapsed, toggle = toggle,
        extent = height + 2 * GUIDE_PADDING }
end

local function BuildGuide(row)
    local frame = CreateFrame("Frame", nil, row)
    frame:SetAllPoints()
    row.guide = frame
    -- Plus or minus, as on the wish list's foldable groups.
    frame.toggle = frame:CreateTexture(nil, "ARTWORK")
    frame.toggle:SetSize(TOGGLE_SIZE, TOGGLE_SIZE)
    frame.toggle:SetPoint("TOPLEFT", GUIDE_PADDING, -GUIDE_PADDING)
    frame.text = theme.RowLabel(frame, "Body")
    frame.text:SetPoint("TOPLEFT", GUIDE_TEXT_LEFT, -GUIDE_PADDING)
    frame.text:SetPoint("BOTTOMRIGHT", -GUIDE_PADDING, GUIDE_PADDING)
    frame.text:SetJustifyH("LEFT")
    frame.text:SetJustifyV("TOP")
    frame.text:SetWordWrap(true)
    if frame.text.SetSpacing then frame.text:SetSpacing(0) end
    return frame
end

local function FillGuide(row, element)
    row.guide.toggle:SetTexture(element.collapsed and "Interface\\Buttons\\UI-PlusButton-Up"
        or "Interface\\Buttons\\UI-MinusButton-Up")
    row.guide.text:SetText(element.text)
    theme.SetTextColor(row.guide.text, colors.rowSecondary)
end

-- Where to fish: each zone's skill, your own Fishing, and the few ways up. Folded, only the first line stays.
function codex.IsFishingGuideCollapsed()
    return addon.GetPreferences().fishGuideCollapsed == true
end

function codex.ToggleFishingGuide()
    local preferences = addon.GetPreferences()
    preferences.fishGuideCollapsed = not codex.IsFishingGuideCollapsed() or nil
end

function codex.FishingGuideElement(width)
    local fishing = FishingData()
    if not fishing then return nil end
    local collapsed = codex.IsFishingGuideCollapsed()
    local rank, _, bonus = codex.PlayerSkill("Fishing")
    local skill = rank and (rank + (bonus or 0))
    local first = theme.ColorCode(colors.inkHeading) .. "Where to fish|r   "
    if rank then
        first = first .. "Your Fishing: " .. rank .. ((bonus or 0) > 0 and (" +" .. bonus .. " from gear and lures") or "")
            .. "."
    else
        first = first .. "Learn Fishing from a fishing trainer in any capital city."
    end
    local lines = { first }
    if not collapsed then
        lines[2] = "Every zone needs some Fishing before anything bites, and fish get away until the second number. "
            .. "Poles and lures add skill."
        for _, tier in ipairs(fishing.tiers) do
            local range = tier.skill .. DASH .. tier.sure
            -- Green where nothing gets away, yellow where some fish do, red where nothing bites yet.
            if skill then
                local color = skill >= tier.sure and SKILL_COLORS[3] or skill >= tier.skill and SKILL_COLORS[2]
                    or colors.ink
                range = Colored(color, range)
            end
            lines[#lines + 1] = BULLET .. range .. ": " .. tier.zones
        end
        lines[#lines + 1] = "Pools (schools of fish, floating wreckage) give their own catch most of the time: cast right into them. "
            .. "Expert Fishing is a book from Old Man Heming in Booty Bay; Artisan is Nat Pagle's quest in Dustwallow Marsh. "
            .. "The Stranglethorn Fishing Extravaganza runs on Sundays, 2 to 4 PM realm time."
    end
    return codex.GuideElement("Fishing", table.concat(lines, "\n"), collapsed, width, codex.ToggleFishingGuide)
end

local ROW_PARTS = { "codex", "codexDetail", "codexCaptions", "codexGather", "guide" }

-- Lootique.lua's InitRow hands codex and gathering elements here. The row's item widgets are already hidden.
function codex.InitRow(row, element)
    row.codexElement = element
    local part, build, fill
    if element.isCraftDetail then
        part, build, fill = "codexDetail", BuildDetail, FillDetail
    elseif element.isCraftCaptions then
        part, fill = "codexCaptions", FillCaptions
    elseif element.isGather then
        part, build, fill = "codexGather", BuildGather, FillGather
    elseif element.isGuide then
        part, build, fill = "guide", BuildGuide, FillGuide
    else
        part, build, fill = "codex", BuildCells, FillCells
    end
    for _, other in ipairs(ROW_PARTS) do
        if other ~= part and row[other] then row[other]:Hide() end
    end
    if build and not row[part] then build(row) end
    if row[part] then row[part]:Show() end
    fill(row, element)
end

-- Item data arrived, or the window was resized: refill the row in place.
function codex.UpdateRow(row)
    local element = row.codexElement
    if not element then return end
    if element.isCraftDetail then
        if row.codexDetail then FillDetail(row, element) end
    elseif element.isCraftCaptions then
        FillCaptions(row, element)
    elseif element.isGather then
        if row.codexGather then FillGather(row, element) end
    elseif element.isGuide then
        if row.guide then FillGuide(row, element) end
    elseif row.codex then
        FillCells(row, element)
    end
end

function codex.HideRow(row)
    row.codexElement = nil
    for _, part in ipairs(ROW_PARTS) do
        if row[part] then row[part]:Hide() end
    end
end

-- Column header ---------------------------------------------------------------------------------

local HEADER_COLUMNS = {
    { key = "makes", label = "Crafted Item", sorts = true }, { key = "source", label = "Source", sorts = true },
    { key = "materials", label = "Materials", sorts = true }, { key = "notes", label = "Notes" },
    { key = "find", label = "Item", gather = true }, { key = "where", label = "Notes", gather = true },
}

-- The codex's own column header, laid over the item header on crafting and gathering pages (and Search everywhere
-- when it finds only crafts). Crafting columns sort; Reset goes back to sorting by skill.
function codex.CreateHeader(parent)
    local header = CreateFrame("Frame", nil, parent)
    header:SetHeight(24)
    theme.Surface(header, "columnHeader")
    theme.DoubleRule(header, colors.columnRule)
    header.rules = {}
    for index = 1, 4 do
        local rule = header:CreateTexture(nil, "ARTWORK")
        rule:SetWidth(1)
        theme.SetColor(rule, colors.columnDivider)
        header.rules[index] = rule
    end
    header.buttons = {}
    for _, column in ipairs(HEADER_COLUMNS) do
        local button = CreateFrame("Button", nil, header)
        local label = theme.Label(button, "Small", colors.columnText)
        label:SetAllPoints()
        label:SetJustifyH("LEFT")
        button:SetFontString(label)
        button:SetText(column.label)
        if column.sorts then
            local highlight = button:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints()
            theme.SetColor(highlight, colors.highlight)
            button:SetScript("OnClick", function()
                codex.SetSort(column.key)
                if header.onSort then header.onSort() end
            end)
        end
        local arrow = button:CreateTexture(nil, "OVERLAY")
        arrow:SetSize(9, 8)
        arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
        arrow:Hide()
        button.arrow, button.label, button.column = arrow, label, column
        header.buttons[column.key] = button
    end
    local reset = CreateFrame("Button", nil, header)
    reset:SetSize(48, 24)
    reset:SetPoint("RIGHT", 0, 0)
    local resetLabel = theme.Label(reset, "Small", colors.columnAccent)
    resetLabel:SetAllPoints()
    reset:SetFontString(resetLabel)
    reset:SetText("Reset")
    reset:SetScript("OnClick", function()
        codex.SetSort(nil)
        if header.onSort then header.onSort() end
    end)
    theme.SetTip(reset, "Reset sort", "Put the list back in order by skill, lowest first.")
    header.reset = reset

    -- mode is "crafting", "gather", or nil to hide the header.
    function header:Layout(width, mode)
        self:SetShown(mode ~= nil)
        self.mode = mode
        if not mode then return end
        self:SetWidth(width)
        local gather = mode == "gather"
        local rules = gather and columns.gatherRules or columns.rules
        for index, rule in ipairs(self.rules) do
            local x = rules[index]
            rule:SetShown(x ~= nil)
            if x then
                rule:ClearAllPoints()
                rule:SetPoint("TOP", self, "TOPLEFT", x, -4)
                rule:SetPoint("BOTTOM", self, "BOTTOMLEFT", x, 4)
            end
        end
        for key, button in pairs(self.buttons) do
            local shown = (button.column.gather == true) == gather
            button:SetShown(shown)
            if shown then
                local column = columns[key]
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", self, "TOPLEFT", column.left, 0)
                button:SetSize(column.right - column.left, 24)
            end
        end
        self:UpdateArrows()
    end

    function header:UpdateArrows()
        for key, button in pairs(self.buttons) do
            local active = self.mode ~= "gather" and sort.key == key
            button.arrow:SetShown(active)
            if active then
                if sort.ascending then button.arrow:SetTexCoord(0, 0.5625, 1, 0) else button.arrow:SetTexCoord(0, 0.5625, 0, 1) end
                button.arrow:ClearAllPoints()
                button.arrow:SetPoint("LEFT", button, "LEFT", (button.label:GetStringWidth() or 0) + 3, 0)
            end
        end
        self.reset:SetShown(self.mode ~= "gather" and (sort.key ~= "skill" or not sort.ascending))
    end
    header:Hide()
    return header
end

-- Filters ---------------------------------------------------------------------------------------

local function CountSelected(selection)
    local count = 0
    for _ in pairs(selection) do count = count + 1 end
    return count
end

-- The materials the open profession uses, by name.
local function ProfessionMaterials()
    local profession = codex.current
    local ids, seen = {}, {}
    for _, craft in ipairs(profession and ReadCrafts(profession) or {}) do
        for index = 1, #craft.reagents, 2 do
            local id = craft.reagents[index]
            if not seen[id] then
                seen[id] = true
                ids[#ids + 1] = id
            end
        end
    end
    for id in pairs(codex.GetFilters().materials) do
        if not seen[id] then ids[#ids + 1] = id end
    end
    local names = {}
    for _, id in ipairs(ids) do names[id] = MaterialName(id) end
    table.sort(ids, function(a, b)
        if names[a] ~= names[b] then return names[a] < names[b] end
        return a < b
    end)
    return ids, names
end

-- The skill tiers, sources, bindings and kinds of product the open profession has.
local function ProfessionOptions()
    local options = { tiers = {}, learn = {}, binds = {}, makes = {} }
    for _, craft in ipairs(codex.current and ReadCrafts(codex.current) or {}) do
        options.tiers[TierOf(craft.learn)] = true
        options.binds[BindKind(craft)] = true
        options.makes[data.makes[craft.section] or "other"] = true
        for kind in pairs(LearnKinds(craft)) do options.learn[kind] = true end
    end
    return options
end

local function GatherTiers()
    local tiers = {}
    for _, find in ipairs(codex.currentGather and codex.currentGather.finds or {}) do tiers[TierOf(find.skill)] = true end
    return tiers
end

-- The zones the open gathering page's finds are in, by name.
local function GatherZones()
    local names, seen = {}, {}
    for _, find in ipairs(codex.currentGather and codex.currentGather.finds or {}) do
        for _, zone in ipairs(find.zones) do
            local name = codex.GatherZone(zone)
            if not seen[name] then
                seen[name] = true
                names[#names + 1] = name
            end
        end
    end
    for name in pairs(codex.GetFilters().zones) do
        if not seen[name] then names[#names + 1] = name end
    end
    table.sort(names)
    return names
end

-- The crafting filters (view "codex") and the gathering ones (view "gather") share one bar; Layout shows a view's.
function codex.CreateFilterBar(parent, onChange)
    local bar = { menus = {} }
    local function Changed()
        bar:UpdateLabels()
        onChange()
    end
    -- `present` holds the options the open profession has; one that is still ticked from another stays in the menu.
    local function AddOptions(root, selection, options, present)
        for _, option in ipairs(options) do
            if not present or present[option.key] or selection[option.key] then
                root:CreateCheckbox(option.name, function() return selection[option.key] == true end, function()
                    selection[option.key] = not selection[option.key] or nil
                    Changed()
                end)
            end
        end
    end
    local definitions = {
        { key = "tiers", label = "Skill tier", width = 100, tip = "The skill you need to learn it.",
            build = function(root, filters) AddOptions(root, filters.tiers, TIERS, ProfessionOptions().tiers) end },
        { key = "tiers", label = "Skill tier", width = 100, gather = true, tip = "The skill you need to gather it.",
            build = function(root, filters) AddOptions(root, filters.tiers, TIERS, GatherTiers()) end },
        { key = "zones", label = "Found in", width = 110, gather = true, tip = "Tick the zones you want to gather in.",
            build = function(root, filters)
                for _, name in ipairs(GatherZones()) do
                    root:CreateCheckbox(name, function() return filters.zones[name] == true end, function()
                        filters.zones[name] = not filters.zones[name] or nil
                        Changed()
                    end)
                end
            end },
        { key = "learn", label = "Learned from", width = 112, tip = "Trainer, vendor, drop, quest and so on.",
            build = function(root, filters) AddOptions(root, filters.learn, LEARN, ProfessionOptions().learn) end },
        { key = "binds", label = "Binding", width = 84,
            tip = "See recipes you can buy or trade, or ones that bind to you.",
            build = function(root, filters) AddOptions(root, filters.binds, BINDS, ProfessionOptions().binds) end },
        { key = "makes", label = "Makes", width = 84, tip = "Tick what you want to make.",
            build = function(root, filters) AddOptions(root, filters.makes, MAKES, ProfessionOptions().makes) end },
        { key = "materials", label = "Uses material", width = 120, tip = "Got materials to use up? Tick them to see what uses them.",
            build = function(root, filters)
                local ids, names = ProfessionMaterials()
                for _, id in ipairs(ids) do
                    root:CreateCheckbox(("|T%s:14:14|t %s"):format(ItemIcon(id), names[id]),
                        function() return filters.materials[id] == true end, function()
                            filters.materials[id] = not filters.materials[id] or nil
                            Changed()
                        end)
                end
            end },
        { key = "known", label = "Known", width = 84,
            tip = "See what you know, or what you're missing. Open your profession window once first.",
            build = function(root, filters)
                local function Pick(value)
                    return function() return filters.known == value end, function()
                        filters.known = value
                        Changed()
                    end
                end
                root:CreateRadio("Any", Pick(nil))
                root:CreateRadio("Recipes I know", Pick("known"))
                root:CreateRadio("Recipes I don't know yet", Pick("unknown"))
                if not codex.HasKnownData() then root:CreateTitle("Open your profession window once first") end
            end },
    }
    for _, definition in ipairs(definitions) do
        local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
        dropdown:SetSize(definition.width, 24)
        -- Above the filter row's parchment (see CreateBrowserFilterBar).
        dropdown:SetFrameLevel(parent:GetFrameLevel() + 3)
        dropdown:SetDefaultText(definition.label)
        dropdown:SetupMenu(function(_, root)
            root:CreateTitle(definition.label)
            definition.build(root, codex.GetFilters())
            root:SetScrollMode((definition.key == "materials" or definition.key == "zones") and 400 or 320)
        end)
        dropdown:HookScript("OnEnter", function(self)
            OwnTooltip(self)
            GameTooltip:SetText(definition.label)
            GameTooltip:AddLine(definition.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        dropdown:HookScript("OnLeave", LeaveTooltip)
        dropdown:Hide()
        dropdown.definition = definition
        bar.menus[#bar.menus + 1] = dropdown
    end
    local clear = theme.CreateButton(parent, "Clear filters", 96, 24)
    clear:SetFrameLevel(parent:GetFrameLevel() + 3)
    clear:SetScript("OnClick", function()
        ClearFilters(bar.view)
        Changed()
    end)
    clear:Hide()
    bar.clear = clear

    function bar:UpdateLabels()
        local filters = codex.GetFilters()
        for _, dropdown in ipairs(self.menus) do
            local key = dropdown.definition.key
            local count = key == "known" and (filters.known and 1 or 0) or CountSelected(filters[key])
            local label = dropdown.definition.label
            if key == "known" and filters.known then
                label = filters.known == "known" and "Known" or "Not known"
            elseif count > 0 then
                label = label .. " (" .. count .. ")"
            end
            dropdown:OverrideText(label)
        end
        clear:SetEnabled(codex.HasFilters(self.view))
    end

    -- view is "codex", "gather", or nil to hide the bar.
    function bar:Layout(view, left, y, rightInset)
        self.view = view
        for _, dropdown in ipairs(self.menus) do
            dropdown:SetShown(view ~= nil and (dropdown.definition.gather == true) == (view == "gather"))
        end
        clear:SetShown(view ~= nil)
        if not view then return end
        local x = left
        for _, dropdown in ipairs(self.menus) do
            if dropdown:IsShown() then
                dropdown:ClearAllPoints()
                dropdown:SetPoint("TOPLEFT", x, y)
                x = x + dropdown.definition.width + 6
            end
        end
        clear:ClearAllPoints()
        clear:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -rightInset, y)
        self:UpdateLabels()
    end
    return bar
end
