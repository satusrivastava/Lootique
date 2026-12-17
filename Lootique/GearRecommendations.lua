local _, addon = ...

-- These items expire as equipment. Permanent rewards from seasonal or legacy content can still qualify.
local temporaryGear = {
    [8708] = true,  -- Hammer of Expertise
    [22736] = true, -- Andonisus, Reaper of Souls
}
local unobtainableGear = {
    [17782] = true, -- Talisman of Binding Shard (no longer listed since 1.4.3; kept in case another source lists it)
}

function addon.IsPermanentGear(itemID, stats)
    return not temporaryGear[itemID] and not (stats and stats.temporary)
end

local defaultRoles = {
    DRUID = "feral", HUNTER = "hunter", MAGE = "caster", PALADIN = "healer", PRIEST = "healer",
    ROGUE = "melee", SHAMAN = "caster", WARLOCK = "caster", WARRIOR = "melee",
}
local roleWeights = {
    melee = { hit = 7, crit = 6, attackPower = 5, strength = 4, agility = 5, weaponSkill = 8, stamina = 1 },
    hunter = { hit = 7, crit = 6, attackPower = 5, agility = 7, intellect = 2, stamina = 1 },
    caster = { spellPower = 7, spellHit = 7, spellCrit = 6, spellPen = 4, intellect = 3, mp5 = 3, spirit = 1, stamina = 1 },
    healer = { healing = 7, mp5 = 6, intellect = 5, spirit = 3, spellCrit = 3, stamina = 1 },
    tank = { defense = 7, stamina = 6, dodge = 6, parry = 5, block = 4, blockValue = 4, armor = 4, hit = 3, strength = 2 },
    paladinTank = {
        defense = 6, stamina = 6, dodge = 4, parry = 4, block = 5, blockValue = 4, armor = 4, spellPower = 6, intellect = 3,
    },
    feral = { agility = 7, attackPower = 7, hit = 5, crit = 5, strength = 5, armor = 3, stamina = 3, dodge = 3 },
}

-- Scale raw stats by their typical equipment increments so a point of armor is not a point of hit.
local statAmounts = {
    hit = { 1, "HIT_MELEE_RATING", "HIT_RANGED_RATING", "HIT_RATING", "HIT_PCT" },
    crit = { 1, "CRIT_MELEE_RATING", "CRIT_RANGED_RATING", "CRIT_RATING", "CRIT_PCT" },
    attackPower = { 12, "ATTACK_POWER", "RANGED_ATTACK_POWER", "FERAL_ATTACK_POWER" },
    strength = { 7, "STRENGTH" },
    agility = { 7, "AGILITY" },
    weaponSkill = { 2, "WEAPON_SKILL_RATING", "WEAPON_SKILL" },
    stamina = { 8, "STAMINA" },
    intellect = { 8, "INTELLECT" },
    spirit = { 8, "SPIRIT" },
    spellPower = { 9, "SPELL_POWER", "SPELL_DAMAGE", "SPELL_DAMAGE_DONE" },
    healing = { 14, "SPELL_POWER", "SPELL_HEALING", "SPELL_HEALING_DONE", "HEALING_POWER" },
    spellHit = { 1, "HIT_SPELL_RATING", "SPELL_HIT_RATING", "SPELL_HIT_PCT" },
    spellCrit = { 1, "CRIT_SPELL_RATING", "SPELL_CRIT_RATING", "SPELL_CRIT_PCT" },
    spellPen = { 6, "SPELL_PENETRATION" },
    mp5 = { 3, "MANA_REGENERATION", "MANA_REGEN" },
    defense = { 4, "DEFENSE_SKILL_RATING", "DEFENSE_RATING", "DEFENSE_SKILL" },
    dodge = { 1, "DODGE_RATING", "DODGE_PCT" },
    parry = { 1, "PARRY_RATING", "PARRY_PCT" },
    block = { 1, "BLOCK_RATING", "BLOCK_CHANCE", "BLOCK_PCT" },
    blockValue = { 8, "BLOCK_VALUE", "SHIELD_BLOCK_VALUE" },
    armor = { 130, "ARMOR", "RESISTANCE0_NAME" },
}

local weaponClass = Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2
local wandSubclass = Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Wand or 19
local excludedSlots = { bag = true, shirt = true, tabard = true, ammo = true }

function addon.IsRecommendationSlot(slotKey)
    return slotKey ~= nil and not excludedSlots[slotKey]
end

local function StatMagnitude(stats, stat, stamina)
    local amount = statAmounts[stat]
    local magnitude = stat == "stamina" and stamina or 0
    if stats.values then
        for index = 2, #amount do
            magnitude = math.max(magnitude, stats.values[amount[index]] or 0)
        end
    end
    if magnitude <= 0 then return 1 end
    return math.min(6, magnitude / amount[1])
end

local function ScoreStats(stats, weights, stamina)
    local total = 0
    for stat, weight in pairs(weights) do
        if stats[stat] then total = total + weight * StatMagnitude(stats, stat, stamina) end
    end
    return total
end

local function ScoreWeapon(inventory, slot, stats, role)
    if inventory.classID ~= weaponClass or not stats.weaponDps then return 0 end
    local damage = math.min(stats.weaponDps, 100)
    if role == "melee" or role == "tank" or (role == "hunter" and slot == "ranged") then return damage * 0.6 end
    if inventory.subclassID == wandSubclass and (role == "caster" or role == "healer") then return damage * 0.25 end
    return 0
end

-- PvE only: PvP shows up as item notes instead (ItemStats.lua addon.GetPvpNote). hand asks for a one-hander's score
-- in that hand instead of the hand the guide ranks it for.
function addon.GetGearRecommendation(item, inventory, stats, details, classToken, spec, hand)
    local slot = inventory.slot and inventory.slot.key
    if not addon.IsRecommendationSlot(slot) or unobtainableGear[item.id] or not addon.IsPermanentGear(item.id, stats) then
        return nil
    end
    if not classToken then return nil end
    if not addon.CanClassUseGear(item, inventory, classToken) then return nil end

    local role = spec and spec.role or defaultRoles[classToken]
    if not role then return nil end
    local setup = spec or { classToken = classToken, role = role }
    stats = stats or {}
    local stamina = math.max(tonumber(stats.staminaValue) or 0, 0)
    local quality = math.min(details and details.quality or 0, 5)
    local base = ScoreStats(stats, roleWeights[role], stamina) + quality + ScoreWeapon(inventory, slot, stats, role)

    -- Guide picks outrank everything else, by the guide's rank and then its own order. One-handers ranked per hand
    -- also say which hand ("main" or "off").
    local guide, _, rank, order
    guide, _, rank, order, hand = addon.GetCuratedPveTag(item.id, classToken, spec and spec.bisRole, hand)
    if guide then return 6000 - rank * 1000 - math.min(order, 999) + base * 0.001, "curated", hand end

    if not addon.CanUseSpecItem(item, inventory, setup) then return nil end
    if stats.specializedResistance then return math.max(base, 6), "role" end
    if not addon.MatchesSpecItem(item, inventory, stats, setup) then
        return nil
    end
    -- Role-matched weapons and curated utility effects may have few passive or listed stats.
    if base < 6 and inventory.classID ~= weaponClass and slot ~= "trinket" and inventory.equipLoc ~= "INVTYPE_RELIC" then
        return nil
    end
    return base, "role"
end
