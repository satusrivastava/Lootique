local _, addon = ...

-- One vocabulary for every stat, used by the Stats filter, the Tags column, the tag tooltip and tag: / stat:
-- searches. Each stat: key, full name, short name (community shorthand), item stat aliases, whether a zero
-- value counts, and the tag code (armor has none: it only tags items with nothing else).
addon.statGroups = {
    { title = "Attributes", stats = {
        { "strength", "Strength", "Str", { "STRENGTH" }, nil, "STR" },
        { "agility", "Agility", "Agi", { "AGILITY" }, nil, "AGI" },
        { "stamina", "Stamina", "Stam", { "STAMINA" }, nil, "STA" },
        { "intellect", "Intellect", "Int", { "INTELLECT" }, nil, "INT" },
        { "spirit", "Spirit", "Spi", { "SPIRIT" }, nil, "SPI" },
    } },
    { title = "Physical", stats = {
        { "hit", "Physical hit chance", "Hit", { "HIT_MELEE_RATING", "HIT_RANGED_RATING", "HIT_PCT" }, true, "HIT" },
        { "crit", "Physical crit chance", "Crit", { "CRIT_MELEE_RATING", "CRIT_RANGED_RATING", "CRIT_PCT" }, true, "CRIT" },
        { "attackPower", "Attack power", "AP", { "ATTACK_POWER", "RANGED_ATTACK_POWER", "FERAL_ATTACK_POWER" }, true, "ATP" },
        { "weaponSkill", "Weapon skill", "Skill", { "WEAPON_SKILL_RATING", "WEAPON_SKILL" }, true, "WPS" },
    } },
    { title = "Spell & healing", stats = {
        { "spellHit", "Spell hit chance", "Sp.Hit", { "HIT_SPELL_RATING", "SPELL_HIT_RATING", "SPELL_HIT_PCT" }, true, "SPH" },
        { "spellCrit", "Spell crit chance", "Sp.Crit", { "CRIT_SPELL_RATING", "SPELL_CRIT_RATING", "SPELL_CRIT_PCT" }, true, "SPC" },
        { "spellPower", "Spell damage", "Sp.Dmg", { "SPELL_POWER", "SPELL_DAMAGE", "SPELL_DAMAGE_DONE" }, true, "SPW" },
        { "healing", "Healing", "Heal", { "SPELL_POWER", "SPELL_HEALING", "SPELL_HEALING_DONE", "HEALING_POWER" }, true, "HEA" },
        { "mp5", "Mana per 5 seconds", "MP5", { "MANA_REGENERATION", "MANA_REGEN" }, true, "MP5" },
        { "spellPen", "Spell penetration", "Sp.Pen", { "SPELL_PENETRATION" }, true, "PEN" },
    } },
    { title = "Defense", stats = {
        { "defense", "Defense", "Def", { "DEFENSE_SKILL_RATING", "DEFENSE_RATING", "DEFENSE_SKILL" }, true, "DEF" },
        { "dodge", "Dodge chance", "Dodge", { "DODGE_RATING", "DODGE_PCT" }, true, "DDG" },
        { "parry", "Parry chance", "Parry", { "PARRY_RATING", "PARRY_PCT" }, true, "PRY" },
        { "block", "Block chance", "Block", { "BLOCK_RATING", "BLOCK_CHANCE", "BLOCK_PCT" }, true, "BLK" },
        { "blockValue", "Block value", "Blk Val", { "BLOCK_VALUE", "SHIELD_BLOCK_VALUE" }, true, "BKV" },
        { "armor", "Armor", "Armor", { "ARMOR", "RESISTANCE0_NAME" } },
    } },
    -- One tag per element. The client numbers the schools 2 Fire, 3 Nature, 4 Frost, 5 Shadow, 6 Arcane.
    -- An item with every element shows a single All Res tag (it still matches each element's filter).
    { title = "Resistance", stats = {
        -- Short names are the community's own: FR gear, NR set.
        { "fireRes", "Fire resistance", "FR", { "RESISTANCE2_NAME", "FIRE_RESISTANCE" }, nil, "FIR" },
        { "frostRes", "Frost resistance", "FrR", { "RESISTANCE4_NAME", "FROST_RESISTANCE" }, nil, "FRO" },
        { "natureRes", "Nature resistance", "NR", { "RESISTANCE3_NAME", "NATURE_RESISTANCE" }, nil, "NAT" },
        { "shadowRes", "Shadow resistance", "SR", { "RESISTANCE5_NAME", "SHADOW_RESISTANCE" }, nil, "SHA" },
        { "arcaneRes", "Arcane resistance", "AR", { "RESISTANCE6_NAME", "ARCANE_RESISTANCE" }, nil, "ARC" },
        { "allRes", "All resistances", "All Res", { "ALL_RESISTANCE" }, nil, "ALL" },
    } },
}

-- How a stat reads in the Stats filter menu: its full name, with the short tag in brackets when they differ.
function addon.GetStatMenuLabel(stat)
    if stat[3] and stat[3]:lower() ~= stat[2]:lower() then return stat[2] .. " (" .. stat[3] .. ")" end
    return stat[2]
end

local api = addon.api
local GetItemStats = api.GetItemStats
local cachedStats = {}
local equipmentTooltip

local function ReadNativeStats(itemLink)
    if not GetItemStats then return end
    local ok, raw = pcall(GetItemStats, itemLink)
    if ok and type(raw) == "table" then return raw end
end

local function CollectNativeStats(itemLink, flags)
    local values = {}
    for key, value in pairs(ReadNativeStats(itemLink) or {}) do
        if type(key) == "string" and type(value) == "number" then
            values[key:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", "")] = value
        end
    end
    for _, group in ipairs(addon.statGroups) do
        for _, stat in ipairs(group.stats) do
            for _, alias in ipairs(stat[4]) do
                local value = values[alias]
                -- Some Classic equip auras expose their base points, where zero is the first positive rank.
                if value and (value > 0 or (value == 0 and stat[5])) then flags[stat[1]] = true end
            end
        end
    end
    return values
end

local tooltipAttributes = { strength = true, agility = true, stamina = true, intellect = true, spirit = true }
local resistanceByElement = { fire = "fireRes", frost = "frostRes", nature = "natureRes", shadow = "shadowRes",
    arcane = "arcaneRes" }
local resistanceKeys = { "fireRes", "frostRes", "natureRes", "shadowRes", "arcaneRes" }
-- Weapon skill lines read "Equip: Increased Swords +6." Every weapon type counts; Defense and gathering skills
-- such as Fishing use the same wording but are not weapon skills.
local weaponSkillNames = {
    swords = true, axes = true, maces = true, daggers = true, ["fist weapons"] = true, polearms = true,
    staves = true, bows = true, guns = true, crossbows = true, thrown = true, unarmed = true,
    ["two-handed swords"] = true, ["two-handed axes"] = true, ["two-handed maces"] = true,
    ["one-handed swords"] = true, ["one-handed axes"] = true, ["one-handed maces"] = true,
}
-- An equip line with no stat is a proc when something sets it off: a chance on hit, a chance when struck, or
-- every melee hit or spell cast (Hand of Justice, Blazefury). Anything else is a plain equip effect, such as
-- run speed, health regeneration or a class bonus.
local procWords = {
    "proc chance", "chance on ", "^chance to ", "chance when", "when struck.-chance", "chance.-when struck",
    "sometimes", "successful", "to your melee attacks", "to your weapon attack", "spells have a %d+%% chance",
}
local function IsProc(text)
    for _, pattern in ipairs(procWords) do
        if text:find(pattern) then return true end
    end
    return false
end

-- All Res and the five elements agree: an all-resist item counts as each element (for filters), and an item
-- with all five reads as All Res. flags.resistance says whether there is any.
local function FinishResistances(flags)
    local count = 0
    for _, key in ipairs(resistanceKeys) do
        if flags.allRes then flags[key] = true end
        if flags[key] then count = count + 1 end
    end
    if count == #resistanceKeys then flags.allRes = true end
    flags.resistance = count > 0 or nil
end

local function AddEffect(flags, key, text)
    flags[key] = flags[key] and (flags[key] .. "\n" .. text) or text
end

-- How many stats the tooltip reader has recorded, so a line can tell whether it gave one.
local recordedStats = 0
-- Some lines only count some of the time. Their stat still shows as a tag, but its amount is kept apart: "undead"
-- (against Undead and Demons only, flags.versusUndead), "ranged" (ranged attack power) and "feral" (attack power
-- in Cat and Bear form).
local lineCondition
local function RecordTooltipStat(flags, stat, amount)
    recordedStats = recordedStats + 1
    flags[stat] = true
    local key = stat
    if lineCondition == "undead" then
        flags.versusUndead = true
        return
    elseif lineCondition and stat == "attackPower" then
        key = lineCondition .. "AttackPower"
    end
    flags.amounts = flags.amounts or {}
    flags.amounts[key] = math.max(flags.amounts[key] or 0, amount or 0)
end

local function CollectTooltipLine(text, flags)
    if type(text) ~= "string" then return end
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local line = plain:lower()
    -- Use effects and chance-on-hit effects become a "Use" or "Proc" tag; the hover shows their text.
    if line:match("^%s*use:") then
        AddEffect(flags, "useEffect", plain:gsub("^%s*[Uu]se:%s*", ""))
        return
    end
    if line:match("^%s*chance on hit:") then
        AddEffect(flags, "procEffect", plain:gsub("^%s*[Cc]hance on hit:%s*", ""))
        return
    end
    if line:match("^%s*conjured item%s*$") or line:match("^%s*duration%s*:") then
        flags.temporary = true
        return
    end
    local weaponDps = tonumber(line:match("^%s*%(([%d.]+) damage per second%)"))
    if weaponDps then flags.weaponDps = weaponDps end
    local equip = line:match("^%s*equip:%s*(.+)")
    if not equip and not line:match("^%s*%+%s*%d") then return end
    line = equip or line
    local effect = equip and plain:gsub("^%s*[Ee]quip:%s*", "")
    if not line:find("%d") then
        if equip then AddEffect(flags, IsProc(line) and "procEffect" or "equipEffect", effect) end
        return
    end
    local amount = tonumber(line:match("[%d.]+"))
    local before = recordedStats
    lineCondition = (line:find("undead", 1, true) or line:find("demons", 1, true)) and "undead"
        or line:find("ranged attack power", 1, true) and "ranged"
        or (line:find("cat", 1, true) and line:find("bear", 1, true)) and "feral" or nil
    local attribute = line:match("^%s*%+%s*%d+%s+(%a+)")
    if tooltipAttributes[attribute] then RecordTooltipStat(flags, attribute, amount) end
    local stamina = tonumber(line:match("^%s*%+%s*(%d+)%s+stamina"))
    if stamina then
        flags.stamina = true
        flags.staminaValue = stamina
    end

    local spell = line:find("spell", 1, true)
    if line:find("critical strike", 1, true) or line:find("crit chance", 1, true) then
        RecordTooltipStat(flags, spell and "spellCrit" or "crit", amount)
    elseif line:find("chance to hit", 1, true) or line:find("hit rating", 1, true) then
        RecordTooltipStat(flags, spell and "spellHit" or "hit", amount)
    end
    if line:find("defense", 1, true) then RecordTooltipStat(flags, "defense", amount) end
    if line:find("dodge", 1, true) then RecordTooltipStat(flags, "dodge", amount) end
    if line:find("parry", 1, true) then RecordTooltipStat(flags, "parry", amount) end
    if line:find("block value", 1, true) or line:find("block your shield", 1, true)
        or line:find("blocked by your shield", 1, true) then
        RecordTooltipStat(flags, "blockValue", amount)
    elseif line:find("chance to block", 1, true) or line:find("block rating", 1, true) then
        RecordTooltipStat(flags, "block", amount)
    end
    if line:find("attack power", 1, true) then RecordTooltipStat(flags, "attackPower", amount) end
    local skill = line:match("^%s*increased%s+(.-)%s*%+%s*%d")
    if weaponSkillNames[skill] or line:match("increased%s+skill%s+in") or line:match("increases%s+.-%s+weapon%s+skill") then
        RecordTooltipStat(flags, "weaponSkill", amount)
        AddEffect(flags, "weaponSkillText", effect or plain)
    end
    if line:match("^%s*%+%s*%d+%s+armor%.?%s*$") then
        flags.armor = true
        recordedStats = recordedStats + 1
    end
    -- "Damage and healing done by magical spells" counts for both; an item that gives healing and a smaller amount
    -- of damage names the damage after the healing ("healing done by up to 44 and damage done by up to 15").
    if line:find("spell damage", 1, true) or line:find("spell power", 1, true)
        or (spell and (line:find("damage done", 1, true) or line:find("damage and healing", 1, true))) then
        RecordTooltipStat(flags, "spellPower", tonumber(line:match("and damage done by up to (%d+)")) or amount)
        -- "Damage done by Fire spells" helps one school only (spellSchool false: more than one school).
        local school = line:match("damage done by (%a+) spells")
        if school and school ~= "magical" then
            flags.spellSchool = (flags.spellSchool == nil or flags.spellSchool == school) and school or false
        else
            flags.anySchool = true
        end
    elseif spell and line:find("magical spells", 1, true) then
        flags.anySchool = true
    end
    if line:find("healing done", 1, true) or line:find("damage and healing", 1, true)
        or line:find("healing and damage", 1, true) or line:match("^%+%s*%d+%s+healing") then
        RecordTooltipStat(flags, "healing", amount)
    end
    if line:match("mana%s+per%s+5%s+sec") then RecordTooltipStat(flags, "mp5", amount) end
    if line:find("spell penetration", 1, true) or line:find("magical resistances of your spell targets", 1, true) then
        RecordTooltipStat(flags, "spellPen", amount)
    end
    if line:find("resistance", 1, true) and not line:find("decreas") then
        if line:find("all resistance", 1, true) then
            RecordTooltipStat(flags, "allRes", amount)
        else
            for element, key in pairs(resistanceByElement) do
                if line:find(element .. " resistance", 1, true) then RecordTooltipStat(flags, key, amount) end
            end
        end
    end
    -- An equip line that gave no stat is an effect: a proc such as Hand of Justice's extra attacks, or a plain
    -- equip effect such as run speed.
    if equip and recordedStats == before and not stamina then
        AddEffect(flags, IsProc(line) and "procEffect" or "equipEffect", effect)
    end
end

-- Returns how many tooltip lines it read, or nil when it can't read tooltips (other client languages).
local function CollectTooltipStats(itemLink, flags)
    local locale = GetLocale and GetLocale() or "enUS"
    if locale ~= "enUS" and locale ~= "enGB" then return end
    local getter = C_TooltipInfo and C_TooltipInfo.GetHyperlink
    if getter then
        local ok, tooltip = pcall(getter, itemLink)
        if ok and tooltip and tooltip.lines then
            for _, line in ipairs(tooltip.lines) do CollectTooltipLine(line.leftText, flags) end
            return #tooltip.lines
        end
    end

    if not equipmentTooltip then
        equipmentTooltip = CreateFrame("GameTooltip", "LootiqueEquipmentScanner", nil, "GameTooltipTemplate")
        equipmentTooltip.lootiqueSkip = true
    end
    equipmentTooltip:SetOwner(UIParent, "ANCHOR_NONE")
    equipmentTooltip:ClearLines()
    equipmentTooltip:SetHyperlink(itemLink)
    for index = 1, equipmentTooltip:NumLines() do
        local label = _G["LootiqueEquipmentScannerTextLeft" .. index]
        if label then CollectTooltipLine(label:GetText(), flags) end
    end
    local lines = equipmentTooltip:NumLines()
    equipmentTooltip:Hide()
    return lines
end

-- Equipment whose stats came back empty is read again later: the client can report an item as cached before
-- its stats and tooltip are ready, and an empty read must not stick for the session.
local emptyReads = {}
-- Retries come quickly at first, then further apart: 0.3, 0.6, 1.2 and 2.4 seconds after each empty read.
-- Most items are complete on the first or second look, so tags appear about as soon as the name does.
local FIRST_RETRY_SECONDS, MAX_EMPTY_READS = 0.3, 5
local function HasAnyStat(flags)
    for _, group in ipairs(addon.statGroups) do
        for _, stat in ipairs(group.stats) do if flags[stat[1]] then return true end end
    end
    return flags.weaponDps or flags.procEffect or flags.useEffect or flags.equipEffect
end

function addon.ForgetItemStats(itemID)
    cachedStats[itemID], emptyReads[itemID] = nil, nil
end

function addon.GetItemStatFlags(itemID, readNow)
    local cached = cachedStats[itemID]
    if cached and cached.retryAt and readNow and GetTime() >= cached.retryAt then cached = nil end
    if cached or not readNow then return cached end
    local flags = {}
    local inventory = addon.GetInventoryInfo(itemID)
    if inventory.slots then
        -- A full item link reads more reliably than a bare "item:ID" string.
        local link = select(2, api.GetItemInfo(itemID)) or ("item:" .. itemID)
        local values = CollectNativeStats(link, flags)
        flags.values = values
        flags.staminaValue = values.STAMINA
        local tooltipLines = CollectTooltipStats(link, flags)
        FinishResistances(flags)
        if values.CRIT_RATING and values.CRIT_RATING >= 0 and not flags.spellCrit then flags.crit = true end
        if values.HIT_RATING and values.HIT_RATING >= 0 and not flags.spellHit then flags.hit = true end
        local resistance = 0
        for key, value in pairs(values) do
            if key:match("^RESISTANCE[1-6]_NAME$") or key:match("_RESISTANCE$") then
                resistance = math.max(resistance, value)
            end
        end
        flags.specializedResistance = resistance >= 20 and not (flags.hit or flags.crit or flags.spellCrit
            or flags.spellHit or flags.spellPower or flags.healing or flags.attackPower or flags.defense)
        -- A one-line tooltip ("Retrieving item information") is still being built by the client: read it again, or the
        -- tags it carries (hit, crit, spell power, effects) would be missing for the session.
        local halfBuilt = tooltipLines == 1
        if halfBuilt or not HasAnyStat(flags) then
            local reads = (emptyReads[itemID] or 0) + 1
            emptyReads[itemID] = reads
            if reads < MAX_EMPTY_READS then flags.retryAt = GetTime() + FIRST_RETRY_SECONDS * 2 ^ (reads - 1) end
        else
            emptyReads[itemID] = nil
        end
    end
    cachedStats[itemID] = flags
    return flags
end

-- Built-in tags ----------------------------------------------------------------------------------
-- Lootique Data carries each gear item's tags, worked out when the data is built (tools/bake_tags.lua runs
-- this file's own tooltip reader over every item). They show at once, before the game has loaded the item;
-- the live read below takes over as soon as the item is in the client's cache. One letter per tag code.
addon.tagLetters = {
    S = "STR", A = "AGI", T = "STA", I = "INT", P = "SPI", H = "HIT", C = "CRIT", K = "ATP", W = "WPS",
    h = "SPH", c = "SPC", s = "SPW", e = "HEA", m = "MP5", n = "PEN", D = "DEF", d = "DDG", p = "PRY",
    B = "BLK", v = "BKV", a = "ARM", x = "PROC", u = "USE", w = "DPS", E = "EQP",
    F = "FIR", O = "FRO", N = "NAT", Z = "SHA", Q = "ARC", L = "ALL",
}
local bakedLetters, bakedFlags = nil, {}
local flagByCode = { ARM = "armor", PROC = "procEffect", USE = "useEffect", DPS = "weaponDps", EQP = "equipEffect" }

-- The item's built-in flags, or nil. The data string is split into a table on first use and given back with
-- the other caches when the window has been closed for a while.
local function BakedFlags(itemID)
    if not bakedLetters then
        local data = LootiqueData
        if type(data) ~= "table" or type(data.statTags) ~= "string" then return end
        bakedLetters = {}
        for id, letters in data.statTags:gmatch("(%d+):(%a+)") do bakedLetters[tonumber(id)] = letters end
    end
    local flags = bakedFlags[itemID]
    if flags then return flags end
    local letters = bakedLetters[itemID]
    if not letters then return end
    flags = { baked = true }
    for letter in letters:gmatch(".") do
        local code = addon.tagLetters[letter]
        local key = code and (flagByCode[code] or addon.GetStatKeyByCode(code))
        if key then flags[key] = true end
    end
    FinishResistances(flags)
    bakedFlags[itemID] = flags
    return flags
end

local highStamina

function addon.ClearItemStatCache()
    cachedStats = {}
    bakedLetters, bakedFlags = nil, {}
    highStamina = nil
end

-- Tag codes by stat key, and each code's short and full name, all read from addon.statGroups above. Codes stay
-- internal, so search shortcuts such as "tag:crit" keep working whatever the names say.
local statCodes, tagNames = {}, {
    DPS = { "DPS", "Weapon damage per second" }, ARM = { "Armor", "Armor" },
    PROC = { "Proc", "Effect on hit or when struck" }, USE = { "Use", "Use effect" }, EQP = { "Equip", "Equip effect" },
}
local statKeyByCode = {}
for _, group in ipairs(addon.statGroups) do
    for _, stat in ipairs(group.stats) do
        if stat[6] then
            statCodes[stat[1]] = stat[6]
            statKeyByCode[stat[6]] = stat[1]
            tagNames[stat[6]] = { stat[3], stat[2] }
        end
    end
end
function addon.GetStatKeyByCode(code) return statKeyByCode[code] end
local aliasesByKey = {}
for _, group in ipairs(addon.statGroups) do
    for _, stat in ipairs(group.stats) do aliasesByKey[stat[1]] = stat[4] end
end
function addon.GetStatAliases(key) return aliasesByKey[key] or {} end
-- "tag:" and "stat:" searches accept a code, a short name or a full name: "dodge", "ddg", "spelldmg".
local codeByName = {
    CRT = "CRIT", SPELLDMG = "SPW", SPELLDAMAGE = "SPW", SPELLPOWER = "SPW", SPELLCRIT = "SPC", SPELLHIT = "SPH",
    SPELLPEN = "PEN", HEALING = "HEA", MANA5 = "MP5", DEFENSE = "DEF", BLOCKVALUE = "BKV",
    CRITICAL = "CRIT", WEAPONDPS = "DPS", WPNSKILL = "WPS", WEAPONSKILLS = "WPS",
    -- "tag:fire", "tag:fr" or "tag:fire res" find FR; "tag:res" or "tag:resistance" finds any resistance.
    FIRE = "FIR", FROST = "FRO", NATURE = "NAT", SHADOW = "SHA", ARCANE = "ARC", ALLRES = "ALL",
    FIRERES = "FIR", FROSTRES = "FRO", NATURERES = "NAT", SHADOWRES = "SHA", ARCANERES = "ARC",
    RES = "RES", RESIST = "RES", RESISTANCE = "RES", RESISTANCES = "RES",
}
for code, names in pairs(tagNames) do
    for _, name in ipairs({ code, names[1], names[2] }) do codeByName[name:upper():gsub("%W", "")] = code end
end
function addon.GetTagCode(text)
    local key = text and text:upper():gsub("%W", "")
    return key and key ~= "" and codeByName[key] or nil
end

-- Whether a shown tag answers a tag: or stat: search code. RES stands for every resistance tag.
local resistanceCodes = { FIR = true, FRO = true, NAT = true, SHA = true, ARC = true, ALL = true }
function addon.TagMatchesCode(tag, code)
    return tag ~= nil and (tag == code or (code == "RES" and resistanceCodes[tag] == true))
end

function addon.GetTagName(code)
    local names = tagNames[code]
    if names then return names[1], names[2] end
    return code, code
end

function addon.GetTopStatTag(itemID)
    if not api.IsItemDataCachedByID(itemID) or not addon.GetInventoryInfo(itemID).slots then return end
    local flags = addon.GetItemStatFlags(itemID, true)
    if flags.topStatTag == nil then
        local highest, tag = 0, nil
        for _, group in ipairs(addon.statGroups) do
            for _, stat in ipairs(group.stats) do
                local key, aliases = stat[1], stat[4]
                -- An all-resist item's elements are one stat, All Res.
                local element = flags.allRes and resistanceByElement[key:gsub("Res$", "")] ~= nil
                if statCodes[key] and flags[key] and not element then
                    local amount = flags.amounts and flags.amounts[key] or 0
                    for _, alias in ipairs(aliases) do amount = math.max(amount, flags.values[alias] or 0) end
                    if key == "allRes" then
                        for _, other in ipairs(resistanceKeys) do
                            for _, alias in ipairs(addon.GetStatAliases(other)) do
                                amount = math.max(amount, flags.values[alias] or 0)
                            end
                        end
                    end
                    if key == "crit" then amount = math.max(amount, flags.values.CRIT_RATING or 0) end
                    if key == "hit" then amount = math.max(amount, flags.values.HIT_RATING or 0) end
                    amount = math.max(amount, 1)
                    if amount > highest then highest, tag = amount, statCodes[key] end
                end
            end
        end
        flags.topStatTag = tag or (flags.weaponDps and "DPS") or (flags.armor and "ARM") or false
    end
    return flags.topStatTag or nil
end

-- Class and role order after the largest bonus. BiS rankings use their own evidence.
local generalPriority = {
    "defense", "spellCrit", "crit", "spellHit", "hit", "spellPower", "healing", "mp5", "attackPower",
    "blockValue", "block", "dodge", "parry", "weaponSkill", "spellPen", "resistance",
    "strength", "agility", "stamina", "intellect", "spirit", "armor",
}
local meleePriority = {
    "hit", "crit", "attackPower", "strength", "agility", "weaponSkill", "stamina", "resistance", "armor",
}
local casterPriority = {
    "spellHit", "spellCrit", "spellPower", "intellect", "spellPen", "mp5", "stamina", "spirit", "resistance",
}
local healerPriority = { "healing", "mp5", "intellect", "spirit", "spellCrit", "stamina", "resistance" }
local classPriorities = {
    WARRIOR = {
        "hit", "crit", "defense", "attackPower", "strength", "agility", "block", "blockValue",
        "dodge", "parry", "weaponSkill", "stamina", "armor", "resistance",
    },
    PALADIN = {
        "healing", "spellCrit", "defense", "hit", "crit", "spellPower", "strength", "mp5", "intellect",
        "attackPower", "weaponSkill", "block", "blockValue", "stamina", "armor", "resistance",
    },
    HUNTER = { "hit", "agility", "crit", "attackPower", "intellect", "stamina", "mp5", "resistance" },
    ROGUE = { "hit", "agility", "crit", "attackPower", "strength", "weaponSkill", "stamina", "dodge", "resistance" },
    PRIEST = { "healing", "spellHit", "spellPower", "mp5", "spirit", "intellect", "spellCrit", "spellPen", "stamina", "resistance" },
    SHAMAN = {
        "healing", "spellHit", "spellPower", "hit", "mp5", "spellCrit", "crit", "intellect",
        "strength", "attackPower", "spellPen", "weaponSkill", "stamina", "resistance",
    },
    MAGE = casterPriority,
    WARLOCK = casterPriority,
    DRUID = {
        "healing", "spellHit", "spellPower", "hit", "agility", "attackPower", "crit", "spellCrit",
        "mp5", "intellect", "strength", "stamina", "defense", "dodge", "armor", "spirit", "spellPen", "resistance",
    },
}
local rolePriorities = {
    ["warrior-dps"] = meleePriority,
    ["paladin-holy"] = { "healing", "spellCrit", "intellect", "mp5", "stamina", "armor", "resistance" },
    ["priest-healing"] = healerPriority,
    ["druid-resto"] = healerPriority,
    ["shaman-resto"] = { "healing", "mp5", "intellect", "spellCrit", "stamina", "spirit", "resistance" },
}
local specPriorities = {
    melee = meleePriority,
    caster = casterPriority,
    healer = healerPriority,
    hunter = classPriorities.HUNTER,
    tank = { "defense", "block", "blockValue", "dodge", "parry", "stamina", "armor", "hit", "strength", "resistance" },
    paladinTank = { "defense", "stamina", "block", "spellPower", "blockValue", "intellect", "armor", "resistance" },
    feral = { "hit", "agility", "attackPower", "crit", "strength", "armor", "stamina", "dodge", "resistance" },
}
local noTags = {}

-- The live read once the item is loaded and read in full; the built-in tags until then.
local function TagFlags(itemID)
    local flags = api.IsItemDataCachedByID(itemID) and addon.GetItemStatFlags(itemID, true) or nil
    if not flags or flags.retryAt or not HasAnyStat(flags) then flags = BakedFlags(itemID) or flags end
    return flags
end

-- An item's stats without reading its tooltip: the live read if there is one, else the built-in tags.
function addon.GetKnownStatFlags(itemID)
    local flags = cachedStats[itemID]
    if flags and not flags.retryAt and HasAnyStat(flags) then return flags end
    return BakedFlags(itemID) or flags
end

function addon.GetStatTags(itemID, classToken, role, gearRole)
    if not addon.GetInventoryInfo(itemID).slots then return noTags end
    local flags = TagFlags(itemID)
    if not flags then return noTags end
    local priority = rolePriorities[role] or specPriorities[gearRole]
        or classPriorities[classToken] or generalPriority
    flags.tagsByPriority = flags.tagsByPriority or {}
    if flags.tagsByPriority[priority] then return flags.tagsByPriority[priority] end

    -- Spell damage already raises healing in Classic, so HEA shows only on healing-only items.
    local tags, seen = {}, { HEA = flags.spellPower and true or nil }
    local function AddTag(code)
        if code and not seen[code] then
            tags[#tags + 1] = code
            seen[code] = true
        end
    end
    -- One fixed order per view (the spec's stat priority, then the rest), so the same stats always line up
    -- the same way from row to row. Effects come last.
    -- "resistance" in a priority list stands for the element tags, in a fixed order, or All Res.
    local function AddStat(stat)
        if stat ~= "resistance" then
            if flags[stat] then AddTag(statCodes[stat]) end
        elseif flags.allRes then
            AddTag("ALL")
        else
            for _, key in ipairs(resistanceKeys) do
                if flags[key] then AddTag(statCodes[key]) end
            end
        end
    end
    for _, stat in ipairs(priority) do AddStat(stat) end
    for _, stat in ipairs(generalPriority) do AddStat(stat) end
    if flags.procEffect then AddTag("PROC") end
    if flags.useEffect then AddTag("USE") end
    if flags.equipEffect then AddTag("EQP") end
    if #tags == 0 then AddTag((flags.weaponDps and "DPS") or (flags.armor and "ARM") or nil) end
    flags.tagsByPriority[priority] = tags
    return tags
end

-- PvP notes ----------------------------------------------------------------------------------------
-- By Class & Spec is PvE only. PvP shows up instead as a note on gear with a lot of Stamina: Lootique Data
-- lists gear whose Stamina is high for its slot and at least 40% of its stats, with no tank stats and no big
-- resistance (tools/pvp_stamina.py). Such an item gets the note for a spec when it also has damage stats that
-- spec uses (healing for a healer), the spec can use it, and it is the armor type the class wears at 60.
local PVP_NOTE = "Good for PvP: high Stamina"
local physicalStats = { "strength", "agility", "attackPower", "crit", "hit", "weaponSkill" }
local pvpStatsByRole = {
    melee = physicalStats, feral = physicalStats, tank = physicalStats,
    hunter = { "agility", "attackPower", "crit", "hit" },
    caster = { "spellPower", "spellCrit", "spellHit", "spellPen" },
    healer = { "healing", "spellPower" },
    paladinTank = { "strength", "agility", "attackPower", "crit", "hit", "weaponSkill", "spellPower" },
}

local function HasPvpStats(flags, role)
    for _, stat in ipairs(pvpStatsByRole[role] or noTags) do
        if flags[stat] then return true end
    end
    return false
end

-- Spell damage for one school only, for the classes whose DPS view covers specs of different schools: "Fire"
-- for a Mage's Fire-only ring. Read from the item's own tooltip once the item has loaded.
local schoolClasses = { MAGE = true, WARLOCK = true }
function addon.GetSpellSchool(itemID, classToken)
    if not schoolClasses[classToken] or not api.IsItemDataCachedByID(itemID) then return end
    local flags = addon.GetItemStatFlags(itemID, true)
    if flags and flags.spellSchool and not flags.anySchool then
        return (flags.spellSchool:gsub("^%l", string.upper))
    end
end

-- The note for an item and a class, or nil. With no spec (the Browse tabs before you pick one), any of the
-- class's specs will do.
function addon.GetPvpNote(item, classToken, spec)
    if not highStamina then
        local data = LootiqueData
        if type(data) ~= "table" or type(data.highStamina) ~= "string" then return end
        highStamina = {}
        for id in data.highStamina:gmatch("%d+") do highStamina[tonumber(id)] = true end
    end
    if not item or not classToken or not highStamina[item.id] then return end
    local inventory = addon.GetInventoryInfo(item.id)
    if not inventory.slot or not addon.IsClassArmorType(inventory, classToken) then return end
    local flags = TagFlags(item.id)
    if not flags then return end
    local class = addon.GetSpecClass(classToken)
    local specs = spec and { spec } or (class and class.specs) or noTags
    for _, candidate in ipairs(specs) do
        if candidate.classToken == classToken and HasPvpStats(flags, candidate.role)
            and addon.CanUseSpecItem(item, inventory, candidate) then
            return PVP_NOTE
        end
    end
end
