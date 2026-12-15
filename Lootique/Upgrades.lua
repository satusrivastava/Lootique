local _, addon = ...
local api = addon.api

-- Upgrade arrow -------------------------------------------------------------------------------------------------
-- The green arrow on an item's icon says it is an upgrade over what you wear, for your own spec. Performance
-- decides: each item scores the stats that make your spec hit harder, heal more or tank better, each weighted by what
-- it is worth to that spec (a point of Strength, 1% hit, a point of weapon damage per second). Stamina, armor and
-- resistances count for tanks only. Two kinds of items go by something else:
-- - Weapons on a spec's own weapon list (Fury Warriors, Rogues, Arms, Retribution, Enhancement) compare by that list:
--   the hand-set picks first, then the list's own score for the hand.
-- - What stats can't measure (Use, chance-on-hit and other equip effects, set bonuses, bonuses against Undead) goes
--   by the spec's guide with every item available: a higher rank is an upgrade, the same or a lower one isn't. When
--   the guide ranks neither item, the stats decide, and an effect you wear is given the benefit of the doubt.
-- The arrow compares two real items, so it doesn't follow the stage picker.

-- Weights per point (per 1% for hit and crit, per point of damage per second for weapons). Physical specs count
-- attack power as 1, casters spell damage, healers healing, tanks Stamina. school: spell damage for one school only.
local WARRIOR = { strength = 2.2, agility = 1.4, attackPower = 1, crit = 26, hit = 24, weaponSkill = 16, dps = 14 }
local ROGUE = { strength = 1, agility = 2, attackPower = 1, crit = 26, hit = 26, weaponSkill = 16, dps = 14 }
local HUNTER = { agility = 2.5, attackPower = 1, rangedAttackPower = 1, crit = 25, hit = 24, weaponSkill = 8,
    intellect = 0.2, mp5 = 1, rangedDps = 17, rangedSkill = true }
local ENHANCEMENT = { strength = 2, agility = 1.2, attackPower = 1, crit = 22, hit = 18, weaponSkill = 6, dps = 14,
    spellPower = 0.3, intellect = 0.2, mp5 = 1 }
local RETRIBUTION = { strength = 2.2, agility = 1.1, attackPower = 1, crit = 20, hit = 18, weaponSkill = 6, dps = 14,
    spellPower = 0.4, intellect = 0.2, mp5 = 1 }
local FERAL = { strength = 2.4, agility = 2.2, attackPower = 1, feralAttackPower = 1, crit = 26, hit = 26 }
local FERAL_TANK = { stamina = 1.3, armor = 0.08, agility = 1.1, strength = 0.8, defense = 1.5, dodge = 18, hit = 12,
    crit = 6, attackPower = 0.4, feralAttackPower = 0.4 }
local WARRIOR_TANK = { stamina = 1, armor = 0.04, defense = 1.2, dodge = 15, parry = 12, block = 4, blockValue = 0.3,
    agility = 1.3, strength = 1.1, hit = 16, crit = 10, attackPower = 0.55, weaponSkill = 4, dps = 4 }
local PALADIN_TANK = { stamina = 1, armor = 0.04, defense = 1.2, dodge = 15, parry = 12, block = 5, blockValue = 0.3,
    agility = 1, strength = 0.9, hit = 14, crit = 8, attackPower = 0.4, spellPower = 0.7, intellect = 0.3, mp5 = 1.5,
    dps = 4 }
local function Caster(crit, intellect, spirit, mp5, school)
    return { spellPower = 1, spellCrit = crit, spellHit = 12, intellect = intellect, spirit = spirit, mp5 = mp5,
        spellPen = 0.3, school = school, rangedDps = 1 }
end
local function Healer(mp5, intellect, spirit, crit)
    return { healing = 1, mp5 = mp5, intellect = intellect, spirit = spirit, spellCrit = crit }
end
local WEIGHTS = {
    ["warrior-arms"] = WARRIOR, ["warrior-dps"] = WARRIOR, ["warrior-protection"] = WARRIOR_TANK,
    ["rogue-backstab"] = ROGUE, ["rogue-sinister-strike"] = ROGUE, ["hunter-dps"] = HUNTER,
    ["shaman-enhancement"] = ENHANCEMENT, ["paladin-retribution"] = RETRIBUTION, ["paladin-protection"] = PALADIN_TANK,
    ["druid-feral-combat"] = FERAL, ["druid-feral-tank"] = FERAL_TANK,
    ["mage-dps"] = Caster(11, 0.35, 0.05, 1, { fire = 0.85, frost = 0.85, arcane = 0.3 }),
    ["warlock-dps"] = Caster(9, 0.2, 0, 0.5, { shadow = 0.95, fire = 0.4 }),
    ["priest-shadow"] = Caster(1, 0.25, 0.1, 1, { shadow = 1 }),
    ["druid-balance"] = Caster(9, 0.35, 0.1, 1.5, { arcane = 0.75, nature = 0.6 }),
    ["shaman-elemental"] = Caster(10, 0.35, 0, 1.5, { nature = 0.9, fire = 0.5, frost = 0.3 }),
    ["paladin-holy"] = Healer(2.5, 0.8, 0.05, 12), ["shaman-resto"] = Healer(2.5, 0.6, 0.05, 8),
    ["priest-healing"] = Healer(2, 0.5, 0.6, 5), ["druid-resto"] = Healer(2, 0.45, 0.5, 3),
}
local ROLE_WEIGHTS = {
    melee = WARRIOR, hunter = HUNTER, feral = FERAL, tank = WARRIOR_TANK, paladinTank = PALADIN_TANK,
    caster = Caster(9, 0.3, 0.05, 1, {}), healer = Healer(2, 0.5, 0.3, 5),
}
local STATS = { "strength", "agility", "stamina", "intellect", "spirit", "attackPower", "rangedAttackPower",
    "feralAttackPower", "crit", "hit", "weaponSkill", "healing", "spellCrit", "spellHit", "mp5", "spellPen", "defense",
    "dodge", "parry", "block", "blockValue" }
-- The five attributes are also in the client's own item stats, in any language.
local NATIVE = { strength = "STRENGTH", agility = "AGILITY", stamina = "STAMINA", intellect = "INTELLECT",
    spirit = "SPIRIT" }
local RANGED = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
-- An off hand weapon deals about half its damage.
local OFF_HAND_DAMAGE = 0.55
-- At least this much better (2%, and a point), so a near tie isn't called an upgrade.
local MARGIN = 0.02
-- An equipped effect the guide doesn't rank: a candidate needs this much more from its stats to beat it.
local EFFECT_MARGIN = 0.25

local function SpellDamage(flags, weights)
    local amount = flags.amounts and flags.amounts.spellPower or 0
    if amount <= 0 or not weights.spellPower then return 0 end
    if flags.anySchool or flags.spellSchool == nil then return amount * weights.spellPower end
    -- One school (flags.spellSchool is its name) or a few (false).
    local school = flags.spellSchool and weights.school and weights.school[flags.spellSchool]
    return amount * (school or (flags.spellSchool == false and 0.5 or 0.2)) * weights.spellPower
end

-- Weapon skill helps the weapons it names: bows, guns and crossbows for Hunters, melee weapons for everyone else.
local function SkillCounts(flags, weights)
    local text = (flags.weaponSkillText or ""):lower()
    local ranged = text:find("bow", 1, true) or text:find("gun", 1, true) or text:find("ranged", 1, true)
    return (ranged and true or false) == (weights.rangedSkill == true)
end

local function PerformanceScore(itemID, flags, weights, hand)
    local amounts, values = flags.amounts or {}, flags.values or {}
    local score = 0
    for _, key in ipairs(STATS) do
        local weight = weights[key]
        if key == "weaponSkill" and weight and not SkillCounts(flags, weights) then weight = nil end
        if weight then
            local amount = amounts[key] or 0
            if NATIVE[key] then amount = math.max(amount, values[NATIVE[key]] or 0) end
            score = score + weight * amount
        end
    end
    score = score + SpellDamage(flags, weights)
    if weights.armor then
        score = score + weights.armor * math.max(values.RESISTANCE0_NAME or 0, values.ARMOR or 0)
    end
    if flags.weaponDps then
        if RANGED[addon.GetInventoryInfo(itemID).equipLoc] then
            score = score + (weights.rangedDps or 0) * flags.weaponDps
        else
            score = score + (weights.dps or 0) * flags.weaponDps * (hand == "off" and OFF_HAND_DAMAGE or 1)
        end
    end
    return score
end

-- Effects (Wolfshead Helm's energy, a Use or a chance on hit) and set bonuses: worth something the stats don't show.
local function Unmeasured(itemID, flags)
    if flags.procEffect or flags.useEffect or flags.equipEffect or flags.versusUndead then return true end
    local setID = select(16, api.GetItemInfo(itemID))
    return type(setID) == "number" and setID > 0
end

-- What the arrow knows about an item for a spec and hand, kept with the item's stats (read again, they start over).
local infoCache = setmetatable({}, { __mode = "k" })
local function Info(itemID, context, hand)
    if not api.IsItemDataCachedByID(itemID) then return nil end
    local flags = addon.GetItemStatFlags(itemID, true)
    -- Not read in full yet: no verdict until it is (the row is drawn again when the item loads).
    if not flags or flags.retryAt then return nil end
    local key = context.guideKey .. ":" .. (hand or "")
    local byKey = infoCache[flags]
    if not byKey then
        byKey = {}
        infoCache[flags] = byKey
    end
    local info = byKey[key]
    if not info then
        local _, _, rank = addon.GetCuratedPveTag(itemID, context.classToken, context.guideKey, hand, "naxx")
        info = { score = PerformanceScore(itemID, flags, context.weights, hand), unmeasured = Unmeasured(itemID, flags),
            rank = rank }
        byKey[key] = info
    end
    return info
end

-- Whether the candidate beats what it would replace: one item, or a main and off hand pair (a two-hander). nil while
-- an item isn't loaded yet.
local function Beats(candidateID, replaced, context, hand)
    if #replaced == 1 then
        local listed = addon.GetWeaponListValue(candidateID, context.classToken, context.guideKey, hand)
        local worn = listed and addon.GetWeaponListValue(replaced[1], context.classToken, context.guideKey, hand)
        if listed and worn then return listed > worn end
    end
    local candidate = Info(candidateID, context, hand)
    if not candidate then return nil end
    if #replaced == 0 then return candidate.score > 0 or candidate.rank ~= nil end
    local score, unmeasured, rank = 0, false, nil
    for index, wornID in ipairs(replaced) do
        local worn = Info(wornID, context, index == 2 and "off" or hand)
        if not worn then return nil end
        score, unmeasured = score + worn.score, unmeasured or worn.unmeasured
        if #replaced == 1 then rank = worn.rank end
    end
    if candidate.unmeasured or unmeasured then
        if candidate.rank and rank then return candidate.rank < rank end
        if candidate.rank and #replaced == 1 then return true end
        if rank then return false end
        if unmeasured then return candidate.score > score * (1 + EFFECT_MARGIN) + 1 end
    end
    return candidate.score > score + math.max(1, score * MARGIN)
end

local function Worn(slotID)
    local ok, itemID = pcall(GetInventoryItemID, "player", slotID)
    return ok and itemID or nil
end

local MAIN_HAND, OFF_HAND = 16, 17
local TWO_HAND = "INVTYPE_2HWEAPON"

-- Returns the equipped item it beats (0 for an empty slot), or nil when it isn't an upgrade. Weapons compare hand by
-- hand: a fast off hand pick beats what you hold in your off hand, not your main hand weapon. A two-hander is
-- weighed against both hands together; while you hold one, an off-hand item alone is no upgrade, and a one-hander
-- only when it beats the two-hander by itself.
function addon.GetUpgradeOver(itemID)
    if not GetInventoryItemID then return nil end
    local inventory = addon.GetInventoryInfo(itemID)
    if not inventory.slots or not inventory.usable then return nil end
    local _, classToken = UnitClass("player")
    local spec = addon.GetGuideSpecFor(classToken, addon.GetPreferences().pveRole)
    if not spec or not addon.FitsSpecWeapons(inventory, spec) then return nil end
    local context = { classToken = classToken, guideKey = spec.bisRole,
        weights = WEIGHTS[spec.bisRole] or ROLE_WEIGHTS[spec.role] or WARRIOR }
    local main, off = Worn(MAIN_HAND), Worn(OFF_HAND)
    local holdsTwoHander = main and addon.GetInventoryInfo(main).equipLoc == TWO_HAND
    if inventory.equipLoc == TWO_HAND then
        if main == itemID then return nil end
        local replaced = {}
        if main then replaced[1] = main end
        if off then replaced[#replaced + 1] = off end
        return Beats(itemID, replaced, context, "main") and (main or 0) or nil
    end
    local slotIDs = addon.equippedSlots
    local beaten
    for _, slotKey in ipairs(inventory.slots) do
        local hand = slotKey == "mainhand" and "main" or slotKey == "offhand" and "off" or nil
        local holds = not hand or addon.SpecHoldsInHand(spec, inventory.equipLoc, hand)
        -- A one-hander goes in the off hand only for classes that can dual wield.
        if hand == "off" and inventory.equipLoc == "INVTYPE_WEAPON" and not inventory.dualWield then holds = false end
        if holds and not (hand == "off" and holdsTwoHander) then
            for _, slotID in ipairs(slotIDs[slotKey] or {}) do
                local worn = Worn(slotID)
                if worn == itemID then return nil end
                local replaced = {}
                if worn then replaced[1] = worn end
                if hand == "main" and holdsTwoHander then replaced = { main } end
                if Beats(itemID, replaced, context, hand) then
                    -- Two rings or trinkets: name the weaker one it beats (an empty slot first).
                    if not worn then
                        beaten = 0
                    elseif beaten ~= 0 and not beaten then
                        beaten = worn
                    elseif beaten ~= 0 and Beats(beaten, { worn }, context, hand) then
                        beaten = worn
                    end
                end
            end
        end
    end
    return beaten
end

-- Gear you put on or take off changes which items are upgrades: the visible rows are drawn again, once for a burst
-- of changes (swapping a set fires one event per slot).
local REDRAW_DELAY = 0.3
local redrawPending = false
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:SetScript("OnEvent", function()
    if redrawPending then return end
    redrawPending = true
    C_Timer.After(REDRAW_DELAY, function()
        redrawPending = false
        if addon.RedrawRows then addon.RedrawRows() end
    end)
end)
