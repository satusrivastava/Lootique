local _, addon = ...

-- Each spec: key, name in the sidebar, role (which stats it wants), guide (BisGuides.lua; defaults to the spec's own key),
-- weapon setup (how it holds its weapons, below) and title (the name in sentences, such as "BiS for Resto Shaman":
-- always with the class, since Restoration or Protection alone could be either of two classes).
-- weaponTypes: the only one-handed weapon types the spec fights with (Backstab needs a dagger).
-- audience: what stamps say instead of the title, for the classes with one DPS view ("BiS for DPS" in the Mage
-- view, not "BiS for Mage").
-- group joins specs that often rank the same gear (see addon.GetStampAudience below).
-- Pure damage classes have one DPS view: their specs want the same gear, and the few items only one spec
-- wants say so in their notes. Rogues pick the attack they build around, which decides their weapons: Backstab
-- needs daggers, Sinister Strike hits hardest with swords, maces and fist weapons.
local classTrees = {
    { "DRUID", "Druid", {
        { key = "balance", name = "Balance", title = "Balance Druid", role = "caster", weapons = "staffOrOffHand" },
        { key = "feral-combat", name = "Feral DPS", role = "feral", weapons = "staffOrOffHand" },
        { key = "feral-tank", name = "Feral Tank", role = "feral", weapons = "staffOrOffHand", group = "tanks" },
        { key = "restoration", name = "Restoration", title = "Resto Druid", role = "healer", guide = "druid-resto",
            weapons = "staffOrOffHand", group = "healers" },
    } },
    { "HUNTER", "Hunter", {
        { key = "dps", name = "DPS", title = "Hunter", audience = "DPS", role = "hunter", weapons = "twoHandOrDual" },
    } },
    { "MAGE", "Mage", {
        { key = "dps", name = "DPS", title = "Mage", audience = "DPS", role = "caster", weapons = "staffOrOffHand" },
    } },
    { "PALADIN", "Paladin", {
        { key = "holy", name = "Holy", title = "Holy Paladin", role = "healer", weapons = "oneHandAndOffHand",
            group = "healers" },
        { key = "protection", name = "Protection", title = "Prot Paladin", role = "paladinTank", weapons = "shield",
            group = "tanks" },
        { key = "retribution", name = "Retribution", title = "Ret Paladin", role = "melee", weapons = "twoHand" },
    } },
    { "PRIEST", "Priest", {
        { key = "healing", name = "Holy / Disc", title = "Holy / Disc Priest", role = "healer", weapons = "staffOrOffHand",
            group = "healers" },
        { key = "shadow", name = "Shadow", title = "Shadow Priest", role = "caster", weapons = "staffOrOffHand" },
    } },
    { "ROGUE", "Rogue", {
        { key = "backstab", name = "Backstab", title = "Backstab Rogue", role = "melee", weapons = "dualWield",
            weaponTypes = { "dagger" }, group = "rogue" },
        { key = "sinister-strike", name = "Sinister Strike", title = "Sinister Strike Rogue", role = "melee",
            weapons = "dualWield", weaponTypes = { "sword", "mace", "fist" }, group = "rogue" },
    } },
    { "SHAMAN", "Shaman", {
        { key = "elemental", name = "Elemental", title = "Ele Shaman", role = "caster", weapons = "staffOrOffHand" },
        { key = "enhancement", name = "Enhancement", title = "Enh Shaman", role = "melee", weapons = "twoHand" },
        { key = "restoration", name = "Restoration", title = "Resto Shaman", role = "healer", guide = "shaman-resto",
            weapons = "staffOrOffHand", group = "healers" },
    } },
    { "WARLOCK", "Warlock", {
        { key = "dps", name = "DPS", title = "Warlock", audience = "DPS", role = "caster", weapons = "staffOrOffHand" },
    } },
    { "WARRIOR", "Warrior", {
        { key = "arms", name = "Arms", title = "Arms Warrior", role = "melee", weapons = "twoHand", group = "warrior" },
        { key = "fury", name = "Fury", title = "Fury Warrior", role = "melee", guide = "warrior-dps", weapons = "dualWield",
            weaponTypes = { "axe", "mace", "sword", "fist", "dagger" }, group = "warrior" },
        { key = "protection", name = "Protection", title = "Prot Warrior", role = "tank", weapons = "shield", group = "tanks" },
    } },
}

-- Old spec keys, for saved choices: in 0.10.30 the DPS views took over the talent specs of Hunters, Mages and
-- Warlocks, Holy / Disc took over both Priest healing specs, and Rogues went from talent specs to weapon builds
-- (Combat is usually played with swords, Assassination and Subtlety with daggers). In 1.1.0 the Dagger and Sword
-- builds became Backstab and Sinister Strike.
addon.renamedSpecs = {
    ["hunter-beast-mastery"] = "hunter-dps", ["hunter-marksmanship"] = "hunter-dps", ["hunter-survival"] = "hunter-dps",
    ["mage-arcane"] = "mage-dps", ["mage-fire"] = "mage-dps", ["mage-frost"] = "mage-dps",
    ["warlock-affliction"] = "warlock-dps", ["warlock-demonology"] = "warlock-dps",
    ["warlock-destruction"] = "warlock-dps", ["priest-discipline"] = "priest-healing", ["priest-holy"] = "priest-healing",
    ["rogue-assassination"] = "rogue-backstab", ["rogue-subtlety"] = "rogue-backstab",
    ["rogue-combat"] = "rogue-sinister-strike", ["rogue-dagger"] = "rogue-backstab", ["rogue-sword"] = "rogue-sinister-strike",
}

-- What a stamp says when every spec of a group that can use an item ranks it the same: "Great for DPS" for Arms
-- and Fury alike, "Great for Tanks" or "Great for Healers" across classes.
local groupNames = { warrior = "DPS", rogue = "DPS", tanks = "Tanks", healers = "Healers" }
local weaponClass = Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2
local subclassEnum = Enum and Enum.ItemWeaponSubclass or {}
local weaponSubclasses = {
    axe = subclassEnum.Axe1H or 0, mace = subclassEnum.Mace1H or 4, sword = subclassEnum.Sword1H or 7,
    fist = subclassEnum.Unarmed or 13, dagger = subclassEnum.Dagger or 15,
}
local function WeaponTypeSet(names)
    if not names then return nil end
    local set = {}
    for _, name in ipairs(names) do set[weaponSubclasses[name]] = true end
    return set
end

local classes, classesByToken, specsByKey, specsByGuide, specsByGroup = {}, {}, {}, {}, {}
for _, classData in ipairs(classTrees) do
    local token, name, trees = unpack(classData)
    local displayName = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token] or name
    local class = { token = token, name = displayName, specs = {} }
    classes[#classes + 1] = class
    classesByToken[token] = class
    for _, tree in ipairs(trees) do
        local specKey = token:lower() .. "-" .. tree.key
        local spec = { key = specKey, name = tree.name, title = tree.title or tree.name, classToken = token,
            role = tree.role, bisRole = tree.guide or specKey, weapons = tree.weapons,
            weaponTypes = WeaponTypeSet(tree.weaponTypes), group = tree.group, audience = tree.audience }
        class.specs[#class.specs + 1] = spec
        specsByKey[specKey] = spec
        specsByGuide[spec.bisRole] = spec
        if spec.group then
            specsByGroup[spec.group] = specsByGroup[spec.group] or {}
            table.insert(specsByGroup[spec.group], spec)
        end
    end
end

function addon.GetSpecClasses()
    return classes
end

function addon.GetSpecClass(classToken)
    return classesByToken[classToken]
end

function addon.GetSpecByKey(specKey)
    return specsByKey[specKey]
end

-- The spec a guide is for. Every guide belongs to one spec.
function addon.GetGuideSpec(guideKey)
    return guideKey and specsByGuide[guideKey]
end

-- Talents ------------------------------------------------------------------------------------------
-- The talent trees of each class in the client's order, and the views each tree points to. A tree that covers
-- more than one view keeps the one already picked, else takes the first (Feral talents fit a cat or a bear,
-- Combat Rogues may fight with daggers). Hunters, Mages and Warlocks have one view, so their talents don't matter.
local talentTrees = {
    DRUID = { { "balance" }, { "feral-combat", "feral-tank" }, { "restoration" } },
    PALADIN = { { "holy" }, { "protection" }, { "retribution" } },
    PRIEST = { { "healing" }, { "healing" }, { "shadow" } },
    ROGUE = { { "backstab", "sinister-strike" }, { "sinister-strike", "backstab" }, { "backstab", "sinister-strike" } },
    SHAMAN = { { "elemental" }, { "enhancement" }, { "restoration" } },
    WARRIOR = { { "arms" }, { "fury" }, { "protection" } },
}

-- A talent tree holds at most 51 points at level 60; anything else (such as an icon's file ID) isn't points.
local MAX_TREE_POINTS = 61
local function Points(value)
    if type(value) == "number" and value >= 0 and value <= MAX_TREE_POINTS then return value end
end

-- Ways to read the points spent in one talent tree. Each returns a number, or nil when it can't say. Client
-- versions differ in which of these exist and what they return, so each is guarded and tried in turn.
local talentReaders = {
    -- GetTalentTabInfo. Its returns moved between clients: name, icon, points, background (1.13); id, name, icon,
    -- points, background, previewPoints, isUnlocked (Classic Era 1.15.9, seen in game); id, name, description,
    -- icon, points, background, ... (Cataclysm Classic). In every one the points come just before the tree's
    -- background, the last text returned.
    { name = "GetTalentTabInfo", read = function(tree)
        if not GetTalentTabInfo then return nil end
        local values = { pcall(GetTalentTabInfo, tree) }
        if not values[1] then return nil end
        for index = table.maxn(values), 3, -1 do
            if type(values[index]) == "string" then return Points(values[index - 1]) end
        end
    end },
    -- Each talent's rank (5th return of GetTalentInfo(tree, talent)), added up.
    { name = "GetTalentInfo", read = function(tree)
        if not (GetNumTalents and GetTalentInfo) then return nil end
        local ok, count = pcall(GetNumTalents, tree)
        if not ok or type(count) ~= "number" or count <= 0 then return nil end
        local total = 0
        for index = 1, count do
            local read, _, _, _, _, rank, maxRank = pcall(GetTalentInfo, tree, index)
            if read and Points(rank) and Points(maxRank) and rank <= maxRank then total = total + rank end
        end
        return Points(total)
    end },
    -- C_SpecializationInfo (Classic Era 1.15.8 on): pointsSpent is the 7th return.
    { name = "C_SpecializationInfo", read = function(tree)
        local info = C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo
        if not info then return nil end
        local ok, _, _, _, _, _, _, points = pcall(info, tree)
        return ok and Points(points) or nil
    end },
}

-- For /lootique spec: what each reader sees in each tree ("-" where it can't say).
function addon.DescribeTalentReaders(count)
    local lines = {}
    for _, reader in ipairs(talentReaders) do
        local seen = {}
        for tree = 1, count do seen[tree] = tostring(reader.read(tree) or "-") end
        lines[#lines + 1] = reader.name .. ": " .. table.concat(seen, " / ")
    end
    return lines
end

-- Points in each tree, from the first reader that sees any points at all. A reader that sees none could be
-- reading the wrong thing (or the client hasn't sent talents yet), so the next one gets a look too.
local function TreePoints(count)
    for _, reader in ipairs(talentReaders) do
        local points, any = {}, false
        for tree = 1, count do
            points[tree] = reader.read(tree)
            if points[tree] == nil then break end
            if points[tree] > 0 then any = true end
        end
        if any and #points == count then return points end
    end
end

-- The view your talents point to: the tree with the most points, or nil while no tree leads (no points yet,
-- talents not loaded, or two trees tied). Also returns the tree's index, so a change of trees can be told from a
-- change of view.
function addon.GetTalentSpec(classToken, currentKey)
    local trees = classToken and talentTrees[classToken]
    if not trees then return nil end
    local points = TreePoints(#trees)
    if not points then return nil end
    local best, bestPoints, tied = nil, 0, false
    for tree = 1, #trees do
        if points[tree] > bestPoints then
            best, bestPoints, tied = tree, points[tree], false
        elseif points[tree] == bestPoints and bestPoints > 0 then
            tied = true
        end
    end
    if not best or tied then return nil end
    local prefix = classToken:lower() .. "-"
    for _, key in ipairs(trees[best]) do
        if prefix .. key == currentKey then return specsByKey[currentKey], best end
    end
    return specsByKey[prefix .. trees[best][1]], best
end

local slotExcluded = { bag = true, shirt = true, tabard = true }
local meleeRoles = { melee = true, feral = true, hunter = true }
local tankRoles = { tank = true, paladinTank = true, feral = true }
local wandSubclass = subclassEnum.Wand or 19

-- Weapon setups: what each spec may hold in its main hand and its off hand. A spec without an off hand list
-- (a two-hander) gets no Off Hand slot in By Class & Spec.
local TWO_HAND, ONE_HAND, MAIN_HAND = "INVTYPE_2HWEAPON", "INVTYPE_WEAPON", "INVTYPE_WEAPONMAINHAND"
local OFF_HAND, SHIELD, HELD = "INVTYPE_WEAPONOFFHAND", "INVTYPE_SHIELD", "INVTYPE_HOLDABLE"
local handLocations = { [TWO_HAND] = true, [ONE_HAND] = true, [MAIN_HAND] = true, [OFF_HAND] = true, [SHIELD] = true,
    [HELD] = true }
local function Set(...)
    local set = {}
    for index = 1, select("#", ...) do set[select(index, ...)] = true end
    return set
end
local weaponSetups = {
    -- Arms, Retribution, Enhancement: one two-handed weapon.
    twoHand = { main = Set(TWO_HAND) },
    -- Fury and Rogues: a one-hander in each hand.
    dualWield = { main = Set(ONE_HAND, MAIN_HAND), off = Set(ONE_HAND, OFF_HAND) },
    -- Hunters: a two-handed stat stick or two one-handers.
    twoHandOrDual = { main = Set(TWO_HAND, ONE_HAND, MAIN_HAND), off = Set(ONE_HAND, OFF_HAND) },
    -- Tanks: a one-hander and a shield.
    shield = { main = Set(ONE_HAND, MAIN_HAND), off = Set(SHIELD) },
    -- Casters, healers and Ferals: a staff (or other two-hander), or a one-hander with an off-hand item.
    staffOrOffHand = { main = Set(TWO_HAND, ONE_HAND, MAIN_HAND), off = Set(HELD, SHIELD) },
    -- Holy Paladins: a one-hander with an off-hand item or a shield.
    oneHandAndOffHand = { main = Set(ONE_HAND, MAIN_HAND), off = Set(HELD, SHIELD) },
}

-- Whether a spec holds this kind of weapon or off-hand item. Anything that isn't held in the hands fits.
function addon.FitsSpecWeapons(inventory, spec)
    local location = inventory.equipLoc
    local setup = spec and weaponSetups[spec.weapons]
    if not handLocations[location] or not setup then return true end
    if not (setup.main[location] or (setup.off and setup.off[location])) then return false end
    if spec.weaponTypes and inventory.classID == weaponClass and not spec.weaponTypes[inventory.subclassID] then
        return false
    end
    return true
end

-- Whether the spec holds this kind of item in a hand ("main" or "off"): a Fury Warrior's one-hander goes in either,
-- a tank's only in the main hand. Specs without a weapon setup hold anything their class can.
function addon.SpecHoldsInHand(spec, equipLoc, hand)
    local setup = spec and weaponSetups[spec.weapons]
    if not setup then return true end
    local locations = setup[hand]
    return locations ~= nil and locations[equipLoc] == true
end

-- Whether the spec fights with a weapon type (an item subclass). Specs without a list take any their class can use.
function addon.SpecHoldsWeaponType(spec, subclass)
    if not spec then return false end
    if spec.weaponTypes then return spec.weaponTypes[subclass] == true end
    return addon.ClassUsesWeapon(subclass, spec.classToken)
end

-- Whether the spec uses a slot at all: two-handers have no off hand and only Hunters use ammo.
function addon.SpecUsesSlot(spec, slotKey)
    if not spec then return true end
    if slotKey == "ammo" then return spec.role == "hunter" end
    if slotKey == "offhand" then
        local setup = weaponSetups[spec.weapons]
        return not setup or setup.off ~= nil
    end
    return true
end

-- Whether By Class & Spec lists the spec's two-handers and one-handers apart (Hunters, who hold either).
function addon.SpecSplitsWeapons(spec)
    return spec ~= nil and spec.weapons == "twoHandOrDual"
end

-- Weapon sections in By Class & Spec: Hunters' two-handers and one-handers, and the main hand and off hand picks
-- of Fury Warriors and Rogues (each weapon in the hand its rank is for).
local weaponSections = {
    split = {
        { title = "Two-handers", subtitle = "One weapon in both hands" },
        { title = "One-handers", subtitle = "A weapon in each hand" },
    },
    hands = {
        { title = "Main hand", subtitle = "Slow weapons with big hits first" },
        { title = "Off hand", subtitle = "Fast weapons first" },
    },
}

-- The spec view's rows with the melee weapons moved under two headings, each in its own order. sectionOf gives a
-- row's section (1 or 2) or nil for other slots, which keep their places above them. Rows without both sections
-- stay as they are.
function addon.SplitWeaponSections(items, kind, sectionOf)
    if not sectionOf then
        sectionOf = function(item)
            local location = addon.GetInventoryInfo(item.id).equipLoc
            if location == TWO_HAND then return 1 end
            if location == ONE_HAND or location == MAIN_HAND or location == OFF_HAND then return 2 end
        end
    end
    local others, sections = {}, { {}, {} }
    for _, item in ipairs(items) do
        local section = sections[sectionOf(item) or 0]
        if section then section[#section + 1] = item else others[#others + 1] = item end
    end
    if #sections[1] == 0 or #sections[2] == 0 then return items end
    local elements = others
    for index, heading in ipairs(weaponSections[kind or "split"]) do
        elements[#elements + 1] = { isHeader = true, title = heading.title, subtitle = heading.subtitle,
            count = #sections[index] }
        for _, item in ipairs(sections[index]) do elements[#elements + 1] = item end
    end
    return elements
end

-- Whether a one-hander can go in the spec's off hand.
function addon.SpecDualWields(spec)
    local setup = spec and weaponSetups[spec.weapons]
    if not setup then return addon.CanDualWield(spec and spec.classToken) end
    return setup.off ~= nil and setup.off[ONE_HAND] == true and addon.CanDualWield(spec.classToken)
end

function addon.CanUseSpecItem(item, inventory, spec)
    local slot = inventory.slot and inventory.slot.key
    if not slot or slotExcluded[slot] or not addon.SpecUsesSlot(spec, slot) then return false end
    if inventory.equipLoc == "INVTYPE_SHIELD" and meleeRoles[spec.role] then return false end
    if not addon.FitsSpecWeapons(inventory, spec) then return false end
    return addon.CanClassUseGear(item, inventory, spec.classToken)
end

-- Who a stamp is for, in words. The stamp is always your spec's own rank; the words say whose gear it is. A pick
-- that another spec of the group also makes names the group ("Great for Healers" on a necklace every healer's
-- guide lists, even where one ranks it BiS and another Great). A pick no other spec of the group makes names
-- the spec in full ("Great for Fury Warrior" on a one-hander Arms can't hold, "Great for Backstab Rogue" on
-- dagger skill gloves).
function addon.GetStampAudience(item, spec, tag)
    if not spec then return nil end
    local peers = spec.group and specsByGroup[spec.group]
    if not (peers and tag and item) then return spec.audience or spec.title end
    local inventory = addon.GetInventoryInfo(item.id)
    -- A BiS-PvP stamp asks the other specs' PvP picks, any other stamp their guides.
    local pvp = tag == addon.pvpStampTag
    for _, peer in ipairs(peers) do
        if peer ~= spec and addon.CanUseSpecItem(item, inventory, peer) and (pvp and addon.IsPvpPick(item.id, peer)
            or not pvp and addon.GetCuratedPveTag(item.id, peer.classToken, peer.bisRole)) then
            return groupNames[spec.group]
        end
    end
    return spec.audience or spec.title
end

-- A small set of distinctive equip and use effects need a role hint when an item has no passive stats.
local effectRoles = {
    [9449] = { feral = true, melee = true }, -- Manual Crowd Pummeler
    [11815] = { melee = true, feral = true, tank = true }, -- Hand of Justice
    [18820] = { caster = true }, -- Talisman of Ephemeral Power
    [19339] = { caster = true }, -- Mind Quickening Gem
}

function addon.MatchesSpecItem(item, inventory, flags, spec)
    local role, slot = spec.role, inventory.slot.key
    if role == "hunter" and (slot == "ranged" or slot == "ammo") then return true end
    if inventory.equipLoc == "INVTYPE_RELIC" then return true end
    if (role == "caster" or role == "healer") and slot == "ranged"
        and inventory.classID == weaponClass and inventory.subclassID == wandSubclass then
        return true
    end

    local effect = effectRoles[item.id]
    if effect and effect[role] then return true end
    if addon.GetCuratedPveTag(item.id, spec.classToken, spec.bisRole) then return true end
    if not flags then return false end

    local spellDamage = flags.spellPower or flags.spellCrit or flags.spellHit or flags.spellPen
    local physicalDamage = flags.hit or flags.crit or flags.attackPower or flags.agility or flags.weaponSkill
    local defense = flags.defense or flags.dodge or flags.parry or flags.block or flags.blockValue
    local spellItem = spellDamage or flags.healing or flags.mp5
    local manaAttributes = (flags.intellect or flags.spirit) and not (physicalDamage or flags.strength or defense)
    local physicalWeapon = inventory.classID == weaponClass and (slot == "mainhand" or slot == "offhand")
        and not spellItem

    if role == "caster" then
        return spellDamage or (not flags.healing and (flags.mp5 or manaAttributes)) or false
    elseif role == "healer" then
        return flags.healing or flags.mp5 or (not flags.spellHit and (flags.spellCrit or manaAttributes)) or false
    elseif role == "hunter" then
        return physicalDamage or (not spellItem and not defense and flags.intellect) or false
    elseif role == "melee" then
        return physicalDamage or flags.strength or physicalWeapon or false
    end

    if tankRoles[role] then
        if defense or flags.specializedResistance then return true end
        if role == "paladinTank" and (flags.spellPower or (flags.stamina and flags.intellect)) then return true end
        if role == "feral" then return physicalDamage or flags.strength or (flags.stamina and flags.armor) or false end
        return (flags.stamina and not spellItem) or physicalWeapon or false
    end
    return false
end
