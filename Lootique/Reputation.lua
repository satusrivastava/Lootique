local _, addon = ...

-- Reputation pages: how to earn each faction's reputation (shown above its rewards), your own standing (sidebar and
-- "Needs Revered" notes), standings listed from lowest to highest, and short notes for rewards whose name doesn't
-- say enough. Standings are only read from the game, never changed. Notes are our own words, checked against
-- Classic Era (kill caps from the VMaNGOS world database, quests and turn-ins against Wowhead Classic and guides).
local reputation = {}
addon.reputation = reputation
local theme = addon.theme
local colors = theme.colors

local BULLET = "\226\128\162 "
local STANDINGS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local STANDING_INDEX = {}
for index, name in ipairs(STANDINGS) do STANDING_INDEX[name] = index end
-- Standing names, Hated to Exalted, in the game's own bar colours, toned to read on the theme's rows.
local STANDING_COLORS = {
    colors.standingRed, colors.standingRed, colors.standingOrange, colors.standingYellow,
    colors.standingGreen, colors.standingGreen, colors.standingGreen, colors.standingGreen,
}
local REFRESH_DELAY = 1

-- Faction pages by catalog key. `earn` lines read "how: where it stops". `side` limits a faction to one side.
local FACTIONS = {
    ArgentDawn = { name = "Argent Dawn", id = 529, start = "Neutral", earn = {
        "Undead in the Plaguelands: stops at Honored",
        "Scholomance and Stratholme: mobs stop at Revered, bosses go to Exalted",
        "Scourgestones: wear the Argent Dawn Commission to find them, hand them in at any standing",
        "Scourge cauldron quests in Western Plaguelands: any standing",
        "Naxxramas: bosses and tier set quests go to Exalted",
    }, where = "Sold by the Argent Dawn quartermasters in the Plaguelands." },
    BloodsailBuccaneers = { name = "Bloodsail Buccaneers", id = 87, start = "Hated", earn = {
        "Booty Bay Bruisers and other Steamwheedle goblins: stops at Revered (tick At War for Booty Bay first)",
        "Every kill costs Booty Bay, Gadgetzan, Ratchet and Everlook reputation: their quests, banks, auction houses and some flight paths are closed to you",
        "Killing Bloodsail pirates lowers it",
    }, where = "Fleet Master Firallon's quests: Dressing the Part at Neutral, Avast Ye, Admiral! at Friendly." },
    BroodOfNozdormu = { name = "Brood of Nozdormu", id = 910, start = "Hated", earn = {
        "Silithid Carapace Fragments (Hand of the Righteous): stops at Neutral",
        "Ahn'Qiraj temple trash and the Twin Emperors: stop at Friendly",
        "Ruins of Ahn'Qiraj bosses and C'Thun: go to Exalted",
        "Ancient Qiraji Artifacts and Qiraji Lord's Insignias from the temple: repeatable hand-ins",
        "Scepter of the Shifting Sands quests: once each",
    }, where = "Anachronos in the Caverns of Time, Tanaris, upgrades your ring at each new standing." },
    CenarionCircle = { name = "Cenarion Circle", id = 609, start = "Neutral", earn = {
        "Twilight's Hammer cultists in Silithus: most stop at Honored",
        "Ruins of Ahn'Qiraj: trash and bosses go to Exalted",
        "Wind stone summons in Silithus: Templars stop at Revered, Dukes and Lords go to Exalted",
        "Encrypted Twilight Texts, Abyssal Crests and Signets, Field Duty papers: repeatable hand-ins",
        "Silithus quests: once each",
    }, where = "Sold at Cenarion Hold, Silithus." },
    HydraxianWaterlords = { name = "Hydraxian Waterlords", id = 749, start = "Neutral", earn = {
        "Molten Core bosses: go to Exalted",
        "Molten Core trash: stops at Revered",
        "Lord Incendius (Blackrock Depths) and Pyroguard Emberseer (Upper Blackrock Spire): stop at Revered",
        "Elementals in Silithus and Burning Steppes: stop at Honored",
    }, where = "Duke Hydraxis in Azshara. You need Honored to douse the Molten Core runes that call Majordomo Executus." },
    Shendralar = { name = "Shen'dralar", id = 809, start = "Neutral", earn = {
        "Librams from Dire Maul: hand one in with its materials to Lorekeeper Lydros, any standing (needs Elven Legends done)",
        "Class books from Dire Maul: once each",
        "Dire Maul and Feralas quests: once each",
    }, where = "Lorekeeper Lydros and the Shen'dralar Provisioner in Dire Maul West." },
    ThoriumBrotherhood = { name = "Thorium Brotherhood", id = 59, start = "Neutral", earn = {
        "Fiery Flux supply hand-ins at Thorium Point, Searing Gorge: stop at Friendly",
        "Dark Iron Residue from Blackrock Depths: Friendly to Honored",
        "Dark Iron Ore, Fiery Cores, Lava Cores, Core Leather and Blood of the Mountain: go to Exalted",
        "Searing Gorge and Blackrock Depths quests: once each",
    }, where = "Sold by Lokhtos Darkbargainer in the Grim Guzzler, Blackrock Depths." },
    Timbermaw = { name = "Timbermaw Hold", id = 576, start = "Hostile", earn = {
        "Deadwood furbolgs (Felwood) and Winterfall furbolgs (Winterspring): stop at Revered",
        "Deadwood Headdress Feathers and Winterfall Spirit Beads, 5 at a time: go to Exalted",
        "Felwood and Winterspring quests: once each",
    }, where = "Sold in Timbermaw Hold, between Felwood and Winterspring." },
    WintersaberTrainers = { name = "Wintersaber Trainers", id = 589, start = "Neutral", side = "Alliance", earn = {
        "Rivern Frostwind's quests on Frostsaber Rock, Winterspring (level 58): repeat to Exalted",
        "Frostsaber Provisions first. Winterfall Intrusion, then Rampaging Giants, open as your standing rises",
    }, where = "Exalted lets you buy the Winterspring Frostsaber. Alliance only." },
    ZandalarTribe = { name = "Zandalar Tribe", id = 270, start = "Neutral", earn = {
        "Zul'Gurub trash: stops at Revered",
        "Zul'Gurub bosses: go to Exalted",
        "Coin sets and Hakkari Bijous on Yojamba Isle: repeatable hand-ins, each with a Zandalar Honor Token to use for more",
    }, where = "Sold by Rin'wosho the Trader on Yojamba Isle, Stranglethorn Vale." },
}

-- Rewards whose name doesn't say enough. `standing` corrects where a reward really opens.
local ITEMS = {
    [17333] = { note = "From Duke Hydraxis at Honored. One use: douses one Molten Core rune" },
    [22754] = { note = "From Duke Hydraxis at Revered. Never runs out" },
    [12185] = { note = "Avast Ye, Admiral! (also needs Hated with Booty Bay)" },
    [22742] = { note = "In the Buccaneer's Uniform, from Dressing the Part", standing = "Neutral" },
    [22743] = { note = "In the Buccaneer's Uniform, from Dressing the Part", standing = "Neutral" },
    [22745] = { note = "In the Buccaneer's Uniform, from Dressing the Part", standing = "Neutral" },
}
-- The Brood of Nozdormu rings share one name: three paths of five rings, Neutral to Exalted.
for offset = 0, 4 do
    ITEMS[21196 + offset] = { note = "Protector ring: Strength and Defense, for tanks" }
    ITEMS[21201 + offset] = { note = "Conqueror ring: Agility and hit, for physical damage" }
    ITEMS[21206 + offset] = { note = "Invoker ring: Intellect and spell power, for casters and healers" }
end

function reputation.IsFaction(collectionKey)
    return collectionKey ~= nil and FACTIONS[collectionKey] ~= nil
end

-- Standings from lowest to highest; sources that aren't standings (Shen'dralar's books) keep their order after.
function reputation.SortSources(collectionKey, sources)
    if not reputation.IsFaction(collectionKey) or not sources then return sources end
    local sorted, position = {}, {}
    for index, source in ipairs(sources) do
        sorted[index] = source
        position[source] = index
    end
    table.sort(sorted, function(a, b)
        local aRank, bRank = STANDING_INDEX[a.name] or 99, STANDING_INDEX[b.name] or 99
        if aRank ~= bRank then return aRank < bRank end
        return position[a] < position[b]
    end)
    return sorted
end

-- Your standing ----------------------------------------------------------------------------------------------

local cache = {}

-- Points into the current standing and its size, or nil when the game leaves a number out.
local function Progress(low, high, value)
    if type(low) ~= "number" or type(high) ~= "number" or type(value) ~= "number" then return nil, nil end
    return value - low, high - low
end

-- The other side's faction (Wintersaber for Horde). Unknown before login, so nothing is ruled out then.
local function OtherSide(faction)
    if not faction.side or type(UnitFactionGroup) ~= "function" then return false end
    local side = UnitFactionGroup("player")
    return side ~= nil and side ~= faction.side
end

local function ReadFaction(factionID)
    if type(GetFactionInfoByID) == "function" then
        local ok, name, _, standingID, barMin, barMax, barValue = pcall(GetFactionInfoByID, factionID)
        if ok and name and standingID then return standingID, Progress(barMin, barMax, barValue) end
    end
    -- Newer clients replaced it with C_Reputation.GetFactionDataByID; Classic Era may follow.
    local getData = C_Reputation and C_Reputation.GetFactionDataByID
    if type(getData) == "function" then
        local ok, info = pcall(getData, factionID)
        if ok and type(info) == "table" and info.reaction and info.currentStanding then
            return info.reaction, Progress(info.currentReactionThreshold, info.nextReactionThreshold, info.currentStanding)
        end
    end
    -- Fallback: the reputation panel's own list (only factions you have met, under open headers).
    if type(GetNumFactions) ~= "function" or type(GetFactionInfo) ~= "function" then return nil end
    for index = 1, GetNumFactions() or 0 do
        -- name, description, standingID, barMin, barMax, barValue, atWarWith, canToggleAtWar, isHeader,
        -- isCollapsed, hasRep, isWatched, isChild, factionID
        local ok, _, _, standingID, barMin, barMax, barValue, _, _, isHeader, _, _, _, _, id = pcall(GetFactionInfo, index)
        if ok and not isHeader and id == factionID and standingID then
            return standingID, Progress(barMin, barMax, barValue)
        end
    end
    return nil
end

-- { index, name, value, max } for a faction page, or nil while the game hasn't said (or for the other side).
function reputation.GetStanding(collectionKey)
    local faction = FACTIONS[collectionKey]
    if not faction or OtherSide(faction) then return nil end
    local known = cache[collectionKey]
    if known == nil then
        local index, value, max = ReadFaction(faction.id)
        known = index and STANDINGS[index] and { index = index, name = STANDINGS[index], value = value, max = max }
            or false
        cache[collectionKey] = known
    end
    return known or nil
end

-- Themes with dark side panels beside light rows can have lighter names for the sidebar.
local SIDE_COLORS = { "sideRed", "sideRed", "sideOrange", "sideYellow", "sideGreen", "sideGreen", "sideGreen", "sideGreen" }

local function Colored(index, text, onPanel)
    local color = onPanel and colors[SIDE_COLORS[index] or ""] or STANDING_COLORS[index] or colors.rowSecondary
    return theme.ColorCode(color) .. text .. "|r"
end

local function Number(value)
    local text = tostring(math.floor(value or 0))
    local formatted
    repeat
        text, formatted = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
    until formatted == 0
    return text
end

-- Sidebar: "Revered" in its colour, "Alliance only" for the other side; tooltip has the numbers.
function reputation.SidebarText(collectionKey)
    local faction = FACTIONS[collectionKey]
    if not faction then return nil end
    if OtherSide(faction) then
        return faction.side .. " only", "Only " .. faction.side .. " characters can earn this reputation."
    end
    local standing = reputation.GetStanding(collectionKey)
    if not standing then return nil end
    local tooltip = "Your standing: " .. standing.name
    if standing.max and standing.max > 0 and standing.index < #STANDINGS then
        tooltip = tooltip .. " (" .. Number(standing.value) .. " / " .. Number(standing.max) .. ")"
    end
    return Colored(standing.index, standing.name, true), tooltip
end

-- Notes ------------------------------------------------------------------------------------------------------

local byName
-- A recipe's reputation fact for the crafting Notes column: "Zandalar Tribe Friendly", or in red ink
-- "Needs Zandalar Tribe Friendly" while you're below it.
function reputation.RecipeText(factionName, rank)
    local text = factionName .. (rank and (" " .. rank) or "")
    if not byName then
        byName = {}
        for key, faction in pairs(FACTIONS) do byName[faction.name] = key end
    end
    local key = byName[factionName]
    local standing = key and rank and STANDING_INDEX[rank] and reputation.GetStanding(key)
    if standing and standing.index < STANDING_INDEX[rank] then
        return theme.ColorCode(colors.ink) .. "Needs " .. text .. "|r"
    end
    return text
end

-- "Needs Revered" (red ink) when a faction reward is above your standing, then the reward's own note.
function reputation.ItemNote(item)
    if not item or item.category ~= "Reputation" then return nil end
    local key = item.catalogKey
    if not reputation.IsFaction(key) then return nil end
    local info = ITEMS[item.id]
    local parts = {}
    local needed = info and info.standing or item.source
    local neededIndex = STANDING_INDEX[needed]
    local standing = reputation.GetStanding(key)
    if neededIndex and standing and standing.index < neededIndex then
        parts[#parts + 1] = theme.ColorCode(colors.ink) .. "Needs " .. needed .. "|r"
    end
    if info and info.note then parts[#parts + 1] = info.note end
    if #parts == 0 then return nil end
    return table.concat(parts, " \194\183 ")
end

-- The "How to earn" box ----------------------------------------------------------------------------------------

-- Folded, the box keeps only its first line (your standing); the choice holds on every faction page.
function reputation.IsGuideCollapsed()
    return addon.GetPreferences().repGuideCollapsed == true
end

function reputation.ToggleGuide()
    local preferences = addon.GetPreferences()
    preferences.repGuideCollapsed = not reputation.IsGuideCollapsed() or nil
end

local function GuideText(collectionKey, collapsed)
    local faction = FACTIONS[collectionKey]
    local lines = {}
    local heading = theme.ColorCode(colors.inkHeading) .. "How to earn reputation|r"
    local standing = reputation.GetStanding(collectionKey)
    local start = "You start at " .. faction.start .. "."
    if standing then
        start = start .. " You are " .. Colored(standing.index, standing.name)
        if standing.max and standing.max > 0 and standing.index < #STANDINGS then
            start = start .. " (" .. Number(standing.value) .. " / " .. Number(standing.max) .. ")"
        end
        start = start .. "."
    end
    lines[1] = heading .. "   " .. start
    if collapsed then return lines[1] end
    for _, line in ipairs(faction.earn) do lines[#lines + 1] = BULLET .. line end
    if faction.where then lines[#lines + 1] = faction.where end
    return table.concat(lines, "\n")
end

-- The box above a faction's rewards (a codex guide row); its height fits the text at this width.
function reputation.GuideElement(collectionKey, width)
    if not reputation.IsFaction(collectionKey) then return nil end
    local collapsed = reputation.IsGuideCollapsed()
    return addon.codex.GuideElement(collectionKey, GuideText(collectionKey, collapsed), collapsed, width,
        reputation.ToggleGuide)
end

-- Standings change as you play: re-read them, at most once a second, and redraw an open faction page.
local events = CreateFrame("Frame")
local pending = false
events:RegisterEvent("UPDATE_FACTION")
events:SetScript("OnEvent", function()
    if pending then return end
    pending = true
    C_Timer.After(REFRESH_DELAY, function()
        pending = false
        for key in pairs(cache) do cache[key] = nil end
        if addon.RefreshReputation then addon.RefreshReputation() end
    end)
end)
