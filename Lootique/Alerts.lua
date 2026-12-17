local _, addon = ...

local api = addon.api

-- Drop alerts and instance reminders. Both only print to chat (and play a sound if asked): Lootique never
-- loots, rolls or clicks anything for you. Events are registered only while an option is on.
local PREFIX = "|cffffd100Lootique:|r "
local ALERT_REPEAT_SECONDS = 60
local SOUND_GAP_SECONDS = 2
local REMIND_DELAY_SECONDS = 3
local REMIND_AGAIN_SECONDS = 3600

-- Sounds to choose from. Each has a numeric fallback in case the client renames its sound constants.
local SOUNDKIT = SOUNDKIT or {}
addon.alertSounds = {
    { key = "raidwarning", label = "Raid warning", id = SOUNDKIT.RAID_WARNING or 8959 },
    { key = "readycheck", label = "Ready check", id = SOUNDKIT.READY_CHECK or 8960 },
    { key = "coins", label = "Coins", id = SOUNDKIT.LOOT_WINDOW_COIN_SOUND or 120 },
    { key = "quest", label = "Quest done", id = SOUNDKIT.IG_QUEST_LIST_COMPLETE or 618 },
}
local DEFAULT_SOUND = "raidwarning"

function addon.GetAlertSound()
    local key = addon.GetPreferences().alertSoundKey
    for _, sound in ipairs(addon.alertSounds) do
        if sound.key == key then return sound end
    end
    for _, sound in ipairs(addon.alertSounds) do
        if sound.key == DEFAULT_SOUND then return sound end
    end
end

function addon.PlayAlertSound()
    local sound = addon.GetAlertSound()
    if sound and PlaySound then pcall(PlaySound, sound.id, "Master") end
end

-- Only ever printed in your own chat window. Lootique never sends chat messages to other players.
local function Say(text)
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. text)
end

-- Drop alert --------------------------------------------------------------------------------------
local recentAlerts = {}
local lastSound = 0

local function DropAlertOn()
    return addon.GetPreferences().dropAlert ~= false
end

-- Your lists, plus alts' items that can be mailed to them. Items already ticked off do not count.
local function WantingLists(itemID)
    return addon.GetWantingLists(itemID, { alts = true, tradable = true })
end

local function AlertItem(link, what)
    local itemID = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if not itemID then return false end
    local now = GetTime()
    if recentAlerts[itemID] and now - recentAlerts[itemID] < ALERT_REPEAT_SECONDS then return false end
    local ok, names = pcall(WantingLists, itemID)
    if not ok or #names == 0 then return false end
    recentAlerts[itemID] = now
    Say(("%s %s It's on %s."):format(link, what, addon.JoinListNames(names)))
    return true
end

local function MaybePlaySound()
    if addon.GetPreferences().alertSound ~= true then return end
    local now = GetTime()
    if now - lastSound < SOUND_GAP_SECONDS then return end
    lastSound = now
    addon.PlayAlertSound()
end

local function ScanLootWindow()
    local found = false
    for slot = 1, (GetNumLootItems and GetNumLootItems() or 0) do
        local ok, link = pcall(GetLootSlotLink, slot)
        if ok and AlertItem(link, "dropped.") then found = true end
    end
    if found then MaybePlaySound() end
end

local function ScanRoll(rollID)
    local ok, link = pcall(GetLootRollItemLink, rollID)
    if ok and AlertItem(link, "is up for a roll.") then MaybePlaySound() end
end

-- Instance reminder -------------------------------------------------------------------------------
-- Instance IDs (from GetInstanceInfo) for each catalog, with the catalog names as a fallback for items
-- saved before catalogs had keys. Wings that share one instance ID are listed together.
local INSTANCES = {
    [389] = { "Ragefire" }, [36] = { "TheDeadmines" }, [43] = { "WailingCaverns" },
    [33] = { "ShadowfangKeep" }, [48] = { "BlackfathomDeeps" }, [34] = { "TheStockade" },
    [90] = { "Gnomeregan" },
    [189] = { "ScarletMonasteryGraveyard", "ScarletMonasteryLibrary", "ScarletMonasteryArmory",
        "ScarletMonasteryCathedral" },
    [47] = { "RazorfenKraul" }, [349] = { "Maraudon" }, [70] = { "Uldaman" },
    [429] = { "DireMaulEast", "DireMaulWest", "DireMaulNorth" },
    [129] = { "RazorfenDowns" }, [329] = { "Stratholme" }, [209] = { "Zul'Farrak" },
    [230] = { "BlackrockDepths" }, [289] = { "Scholomance" }, [109] = { "TheTempleOfAtal'Hakkar" },
    [229] = { "LowerBlackrockSpire", "UpperBlackrockSpire" },
    [409] = { "MoltenCore" }, [249] = { "Onyxia" }, [469] = { "BlackwingLair" }, [309] = { "Zul'Gurub" },
    [509] = { "TheRuinsofAhnQiraj" }, [531] = { "TheTempleofAhnQiraj" }, [533] = { "Naxxramas" },
}
local CATALOG_NAMES = {
    Ragefire = "Ragefire Chasm", TheDeadmines = "The Deadmines", WailingCaverns = "Wailing Caverns",
    ShadowfangKeep = "Shadowfang Keep", BlackfathomDeeps = "Blackfathom Deeps", TheStockade = "The Stockade",
    Gnomeregan = "Gnomeregan", ScarletMonasteryGraveyard = "Scarlet Monastery - Graveyard",
    ScarletMonasteryLibrary = "Scarlet Monastery - Library", ScarletMonasteryArmory = "Scarlet Monastery - Armory",
    ScarletMonasteryCathedral = "Scarlet Monastery - Cathedral", RazorfenKraul = "Razorfen Kraul",
    Maraudon = "Maraudon", Uldaman = "Uldaman", DireMaulEast = "Dire Maul East", DireMaulWest = "Dire Maul West",
    DireMaulNorth = "Dire Maul North", RazorfenDowns = "Razorfen Downs", Stratholme = "Stratholme",
    ["Zul'Farrak"] = "Zul'Farrak", BlackrockDepths = "Blackrock Depths", Scholomance = "Scholomance",
    ["TheTempleOfAtal'Hakkar"] = "The Temple of Atal'Hakkar", LowerBlackrockSpire = "Lower Blackrock Spire",
    UpperBlackrockSpire = "Upper Blackrock Spire", MoltenCore = "Molten Core", Onyxia = "Onyxia's Lair",
    BlackwingLair = "Blackwing Lair", ["Zul'Gurub"] = "Zul'Gurub", TheRuinsofAhnQiraj = "Ruins of Ahn'Qiraj",
    TheTempleofAhnQiraj = "Ahn'Qiraj", Naxxramas = "Naxxramas",
}

-- The catalogs for the dungeon or raid you are in, or nil outside one.
local function CurrentCatalogs()
    if not GetInstanceInfo then return end
    local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    if instanceType ~= "party" and instanceType ~= "raid" then return end
    local keys = INSTANCES[instanceID]
    if not keys and type(name) == "string" then
        -- An instance ID this table does not know: match the catalog by its name instead.
        for key, catalogName in pairs(CATALOG_NAMES) do
            if catalogName == name then keys = { key } break end
        end
    end
    return keys, name
end

-- Wings that share an instance ID, told apart by the map you are on (C_Map.GetBestMapForUnit). The tunnel
-- into Dire Maul (map 234) belongs to no wing.
local WING_MAPS = {
    [302] = "ScarletMonasteryGraveyard", [303] = "ScarletMonasteryLibrary", [304] = "ScarletMonasteryArmory",
    [305] = "ScarletMonasteryCathedral",
    [235] = "DireMaulNorth", [236] = "DireMaulWest", [237] = "DireMaulWest", [238] = "DireMaulWest",
    [239] = "DireMaulEast", [240] = "DireMaulEast",
}

local function InRaidGroup()
    if IsInRaid then
        local ok, inRaid = pcall(IsInRaid)
        if ok then return inRaid == true end
    end
    return GetNumRaidMembers ~= nil and (GetNumRaidMembers() or 0) > 0
end

-- The wing you are standing in, when the game can tell: the map for Scarlet Monastery and Dire Maul, the
-- group for Blackrock Spire (Upper needs a raid group; Lower and Upper share their maps). Nil otherwise.
local function WingHere(keys)
    local wing
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        wing = ok and WING_MAPS[mapID]
    end
    if not wing and keys[1] == "LowerBlackrockSpire" then
        wing = InRaidGroup() and "UpperBlackrockSpire" or "LowerBlackrockSpire"
    end
    for _, key in ipairs(keys) do
        if key == wing then return wing end
    end
end

local function DropsHere(entry, keys)
    if type(entry) ~= "table" or entry.acquired == true then return nil end
    for _, key in ipairs(keys) do
        if entry.catalogKey == key or (not entry.catalogKey and entry.collection == CATALOG_NAMES[key]) then
            return key
        end
    end
end

-- Counts per list for this place, in the same order as the tooltip line: own list, your lists, alts
-- (mailable items only). byKey counts every list together, to pick the wing to open.
local function CountHere(keys)
    local counts, byKey = {}, {}
    local function CountList(label, items, tradableOnly)
        local count = 0
        for itemID, entry in pairs(items or {}) do
            local key = DropsHere(entry, keys)
            if key and (not tradableOnly or entry.isBoE or select(14, api.GetItemInfo(itemID)) ~= 1) then
                count = count + 1
                byKey[key] = (byKey[key] or 0) + 1
            end
        end
        if count > 0 then counts[#counts + 1] = { label = label, count = count } end
    end
    local name = UnitName("player")
    CountList(name and (name .. "'s list") or "your list", addon.GetCharacterList())
    for _, list in ipairs(addon.GetCustomLists()) do CountList(list.name, list.items) end
    local playerGUID = UnitGUID("player")
    for guid, profile in pairs(addon.GetRoster()) do
        if guid ~= playerGUID and type(profile) == "table" and type(profile.name) == "string" then
            CountList(profile.name .. "'s list", profile.items, true)
        end
    end
    return counts, byKey
end

local function Plural(count)
    return count == 1 and "1 item" or (count .. " items")
end

local lastReminded, lastRemindedAt = nil, 0

local function Remind()
    if addon.GetPreferences().instanceReminder == false then return end
    local keys, name = CurrentCatalogs()
    if not keys then return end
    local now = GetTime()
    -- Running back in after a wipe does not repeat it.
    if lastReminded == name and now - lastRemindedAt < REMIND_AGAIN_SECONDS then return end
    lastReminded, lastRemindedAt = name, now
    local ok, counts = pcall(CountHere, keys)
    if not ok or #counts == 0 then return end
    local parts = {}
    for index = 1, math.min(#counts, 3) do
        local entry = counts[index]
        parts[index] = (index == 1 and Plural(entry.count) or entry.count) .. " on " .. entry.label
    end
    local text = table.concat(parts, ", ")
    if #counts > 3 then text = text .. (" and more on %d other lists"):format(#counts - 3) end
    Say(("%s drop%s in %s. Type /lq here to see them."):format(text, (#counts == 1 and counts[1].count == 1)
        and "s" or "", name))
end

-- The catalog for where you are: the wing you stand in, else the wing with the most wanted items.
local function CatalogHere()
    local keys = CurrentCatalogs()
    if not keys then return end
    if #keys == 1 then return keys[1] end
    local wing = WingHere(keys)
    if wing then return wing end
    local best = keys[1]
    local ok, _, byKey = pcall(CountHere, keys)
    if ok then
        for _, key in ipairs(keys) do
            if (byKey[key] or 0) > (byKey[best] or 0) then best = key end
        end
    end
    return best
end

-- Opening the window inside a dungeon or raid starts on its page, once per place: after that the window
-- keeps the pages you pick. A loading screen (a new instance, or leaving one) or another wing starts afresh.
local openedHere

function addon.CatalogToOpenHere()
    if addon.GetPreferences().openInstance == false then return end
    local ok, key = pcall(CatalogHere)
    if not ok or not key or key == openedHere then return end
    openedHere = key
    return key
end

-- /lq here: the Browser on the dungeon or raid you are in.
function addon.OpenCurrentInstance()
    local best = CatalogHere()
    if not best then
        Say("You're not in a dungeon or raid. Type /lq to open the window.")
        return
    end
    openedHere = best
    if not addon.OpenCatalog(best) then
        Say("This place is not in the loot tables. Type /lq to open the window.")
    end
end

-- Events ------------------------------------------------------------------------------------------
local events = CreateFrame("Frame")
local ready = false

function addon.UpdateAlertEvents()
    if not ready then return end
    local drops = DropAlertOn()
    for _, name in ipairs({ "LOOT_OPENED", "START_LOOT_ROLL" }) do
        if drops then pcall(events.RegisterEvent, events, name) else events:UnregisterEvent(name) end
    end
    -- Also starts a new place for opening on the dungeon you are in, so it stays on with the reminder off.
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
end

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        ready = true
        -- PLAYER_ENTERING_WORLD follows login, so logging in inside a dungeon still reminds you.
        addon.UpdateAlertEvents()
    elseif event == "LOOT_OPENED" then
        ScanLootWindow()
    elseif event == "START_LOOT_ROLL" then
        ScanRoll(...)
    elseif event == "PLAYER_ENTERING_WORLD" then
        openedHere = nil
        -- Chat is busy during the loading screen; the reminder waits a moment so it is seen.
        if addon.GetPreferences().instanceReminder ~= false then C_Timer.After(REMIND_DELAY_SECONDS, Remind) end
    end
end)
