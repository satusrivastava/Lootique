local _, addon = ...

local api = addon.api

-- Wish list views ---------------------------------------------------------------------------------
-- List is the flat list. By source groups items by instance (or catalog), with a sub-heading per boss.
-- By slot groups gear by slot and shows what you wear there now. Group headers fold away with a click,
-- and stay folded per character. Items keep the list's sort order inside each group.
local VIEWS = {
    { key = "list", label = "List" },
    { key = "source", label = "By source" },
    { key = "slot", label = "By slot" },
}
local DEFAULT_VIEW = "source"
-- Equipment slot numbers (INVSLOT_*) for each Lootique slot key.
local EQUIPPED_SLOTS = {
    head = { 1 }, neck = { 2 }, shoulder = { 3 }, shirt = { 4 }, chest = { 5 }, waist = { 6 }, legs = { 7 },
    feet = { 8 }, wrist = { 9 }, hand = { 10 }, finger = { 11, 12 }, trinket = { 13, 14 }, back = { 15 },
    mainhand = { 16 }, offhand = { 17 }, ranged = { 18 }, tabard = { 19 },
}

addon.wishListViews = VIEWS

function addon.GetListView()
    local view = addon.GetPreferences().listView
    for _, option in ipairs(VIEWS) do
        if option.key == view then return view end
    end
    return DEFAULT_VIEW
end

function addon.SetListView(view)
    addon.GetPreferences().listView = view
end

local function Collapsed()
    local preferences = addon.GetPreferences()
    if type(preferences.listCollapsed) ~= "table" then preferences.listCollapsed = {} end
    return preferences.listCollapsed
end

function addon.ToggleListGroup(key)
    local collapsed = Collapsed()
    collapsed[key] = not collapsed[key] or nil
end

-- With acquired items hidden, "0 of 3 acquired" would be wrong, so the header counts what is still needed.
local acquiredHidden = false
local function CountText(group)
    if acquiredHidden then return ("%d needed"):format(#group) end
    local acquired = 0
    for _, item in ipairs(group) do
        if item.acquired == true then acquired = acquired + 1 end
    end
    return ("%d of %d acquired"):format(acquired, #group)
end

-- A header, then the group's items unless the group is folded.
local function AppendGroup(out, key, title, subtitle, group, collapsed, addItems)
    local folded = collapsed[key] == true
    out[#out + 1] = { isHeader = true, groupKey = key, collapsed = folded, title = title, subtitle = subtitle,
        countText = CountText(group) }
    if not folded then addItems(out, group) end
end

local function AppendItems(out, group)
    for _, item in ipairs(group) do out[#out + 1] = item end
end

local categoryOrder = {}
for index, category in ipairs(addon.categories) do categoryOrder[category.name] = index end

local function SourceName(item)
    if type(item.collection) == "string" and item.collection ~= "" then return item.collection end
    if type(item.raid) == "string" and item.raid ~= "" then return item.raid end
    return "Other sources"
end

local function GroupBySource(items, collapsed)
    local groups, order = {}, {}
    for _, item in ipairs(items) do
        local name = SourceName(item)
        local group = groups[name]
        if not group then
            group = { name = name, category = item.category, rank = categoryOrder[item.category] or 99 }
            groups[name] = group
            order[#order + 1] = group
        end
        group[#group + 1] = item
    end
    table.sort(order, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.name < b.name
    end)
    local out = {}
    for _, group in ipairs(order) do
        AppendGroup(out, "source:" .. group.name, group.name, group.category and addon.CategoryLabel(group.category), group,
            collapsed, function(list, members)
            -- Bosses in the instance's own order, each under a quiet sub-heading when there's more than one.
            local bosses, bossOrder = {}, {}
            for _, item in ipairs(members) do
                local boss = type(item.source) == "string" and item.source or ""
                if not bosses[boss] then
                    bosses[boss] = { name = boss, index = tonumber(item.sourceIndex) or 999 }
                    bossOrder[#bossOrder + 1] = bosses[boss]
                end
                table.insert(bosses[boss], item)
            end
            if #bossOrder == 1 then return AppendItems(list, members) end
            table.sort(bossOrder, function(a, b)
                if a.index ~= b.index then return a.index < b.index end
                return a.name < b.name
            end)
            for _, boss in ipairs(bossOrder) do
                list[#list + 1] = { isHeader = true, isSubHeader = true, title = boss.name ~= "" and boss.name or "Other",
                    count = #boss }
                AppendItems(list, boss)
            end
        end)
    end
    return out
end

-- What you wear in a slot now, as plain names: "Wearing: Lionheart Helm" or "Nothing equipped".
local function EquippedText(slotKey)
    local slots = EQUIPPED_SLOTS[slotKey]
    if not slots or not GetInventoryItemID then return nil end
    local names = {}
    for _, slotID in ipairs(slots) do
        local ok, itemID = pcall(GetInventoryItemID, "player", slotID)
        if ok and itemID then
            local name = api.GetItemInfo(itemID)
            names[#names + 1] = name or ("item " .. itemID)
        end
    end
    if #names == 0 then return "Nothing equipped" end
    return "Wearing: " .. table.concat(names, ", ")
end

-- Upgrade hint ------------------------------------------------------------------------------------
-- An item is an upgrade when your own spec's guide ranks it above what you wear in its slot (or the slot is
-- empty). Items the guide doesn't rank never count, so there's no guessing from stats.
-- hand: the rank in that hand, for specs that rank one-handers per hand (Fury Warriors and Rogues).
local function GuideScore(itemID, classToken, role, hand)
    local _, _, rank, order = addon.GetCuratedPveTag(itemID, classToken, role, hand)
    if not rank then return -1 end
    return (5 - rank) * 1000 - (order or 0)
end

local HAND_OF_SLOT = { mainhand = "main", offhand = "off" }

-- Returns the equipped item it beats (0 for an empty slot), or nil when it isn't an upgrade. Weapons compare hand by
-- hand: a fast off hand pick beats what you hold in your off hand, not your main hand weapon.
function addon.GetUpgradeOver(itemID)
    if not GetInventoryItemID then return nil end
    local inventory = addon.GetInventoryInfo(itemID)
    if not inventory.slots or not inventory.usable then return nil end
    local _, classToken = UnitClass("player")
    local role = addon.GetPreferences().pveRole
    local lowestScore, beatenID
    for index, slotKey in ipairs(inventory.slots) do
        -- A one-hand weapon counts for the off hand only for classes that can dual wield.
        if index == 1 or inventory.dualWield then
            local hand = HAND_OF_SLOT[slotKey]
            local score = GuideScore(itemID, classToken, role, hand)
            for _, slotID in ipairs(EQUIPPED_SLOTS[slotKey] or {}) do
                local ok, equipped = pcall(GetInventoryItemID, "player", slotID)
                equipped = ok and equipped or nil
                if equipped == itemID then return nil end
                local equippedScore = equipped and GuideScore(equipped, classToken, role, hand) or -2
                if score >= 0 and score > equippedScore and (not lowestScore or equippedScore < lowestScore) then
                    lowestScore, beatenID = equippedScore, equipped or 0
                end
            end
        end
    end
    return beatenID
end

local function GroupBySlot(items, collapsed, showEquipped)
    local groups, other = {}, {}
    for _, item in ipairs(items) do
        local slot = addon.GetInventoryInfo(item.id).slot
        if slot then
            groups[slot.key] = groups[slot.key] or { slot = slot }
            table.insert(groups[slot.key], item)
        else
            other[#other + 1] = item
        end
    end
    local out = {}
    for _, slot in ipairs(addon.gearSlots) do
        local group = groups[slot.key]
        if group then
            AppendGroup(out, "slot:" .. slot.key, slot.name, showEquipped and EquippedText(slot.key) or nil, group,
                collapsed, AppendItems)
        end
    end
    if #other > 0 then AppendGroup(out, "slot:other", "Other items", nil, other, collapsed, AppendItems) end
    return out
end

-- options.showEquipped: the list is this character's own, so "Wearing" means something.
-- options.acquiredHidden: Needed is picked, so groups count needed items only.
function addon.GroupWishList(items, view, options)
    local collapsed = Collapsed()
    acquiredHidden = options and options.acquiredHidden == true
    if view == "source" then return GroupBySource(items, collapsed) end
    if view == "slot" then return GroupBySlot(items, collapsed, options and options.showEquipped) end
    return items
end

-- Moving and copying ------------------------------------------------------------------------------
-- Copies a saved entry for another list. Progress stays behind: the copy starts as needed.
function addon.CopyListEntry(entry)
    local copy = {}
    for key, value in pairs(entry) do copy[key] = value end
    copy.acquired, copy.keepNeeded = nil, nil
    return copy
end

-- Who wants an item -------------------------------------------------------------------------------
-- The names of the lists that still need an item, for the tooltip line and the drop alert. Items already
-- ticked off as acquired never count. options:
--   alts      also look at your other characters' lists
--   tradable  alts' items count only when they can be mailed (bind on equip)
local function IsBoE(entry, itemID)
    if entry.isBoE then return true end
    local bindType = select(14, api.GetItemInfo(itemID))
    -- 1 is bind on pickup; an item the client has not loaded yet counts as tradable rather than be missed.
    return bindType ~= 1
end

local function Wanted(entry)
    return type(entry) == "table" and entry.acquired ~= true
end

function addon.GetWantingLists(itemID, options)
    options = options or {}
    local names = {}
    local own = addon.GetCharacterList and addon.GetCharacterList()
    local ownEntry = own and own[itemID]
    if Wanted(ownEntry) then
        local name = UnitName("player")
        names[#names + 1] = name and (name .. "'s list") or "Your list"
    end
    for _, list in ipairs(addon.GetCustomLists and addon.GetCustomLists() or {}) do
        local entry = type(list.items) == "table" and list.items[itemID]
        if Wanted(entry) then names[#names + 1] = list.name end
    end
    if not options.alts then return names end
    local playerGUID = UnitGUID("player")
    for key, profile in pairs(addon.GetRoster()) do
        local entry = key ~= playerGUID and type(profile) == "table" and type(profile.items) == "table"
            and profile.items[itemID]
        if Wanted(entry) and type(profile.name) == "string"
            and (not options.tradable or IsBoE(entry, itemID)) then
            names[#names + 1] = profile.name .. "'s list"
        end
    end
    return names
end

-- "A, B, C and 2 more"
function addon.JoinListNames(names, limit)
    limit = limit or 3
    local shown = {}
    for index = 1, math.min(#names, limit) do shown[index] = names[index] end
    local text = table.concat(shown, ", ")
    if #names > limit then text = text .. (" and %d more"):format(#names - limit) end
    return text
end

-- Tooltip line ------------------------------------------------------------------------------------
-- Adds "Lootique: <list names>" to item tooltips anywhere in the game for items on your lists.
local function ForgetTooltipItem(tooltip) tooltip.lootiqueItem = nil end

-- Your spec's guide rank for an item, as "BiS for Fury Warrior" (or "BiS for DPS" when Arms picks it too), or nil
-- when the guide doesn't rank it and it isn't one of the spec's best for PvP.
local function GuideRankText(itemID, preferences)
    local _, classToken = UnitClass("player")
    if not classToken or not addon.GetInventoryInfo(itemID).slots then return nil end
    local tag, _, pvpPick, hand = addon.GetGearStamp(itemID, classToken, preferences.pveRole)
    if not tag then return nil end
    local spec = preferences.slotSpecKey and addon.GetSpecByKey(preferences.slotSpecKey)
    if not (spec and spec.classToken == classToken) then spec = addon.GetGuideSpecFor(classToken, preferences.pveRole) end
    local specName = addon.GetStampAudience({ id = itemID }, spec, tag) or "your spec"
    -- Gear for one school of spells says so: "BiS for Fire Mage".
    local school = specName ~= "your spec" and preferences.schoolNotes ~= false and addon.GetSpellSchool(itemID, classToken)
    if school then specName = school .. " " .. spec.title end
    -- PvP picks follow no stage: "BiS-PvP for Arms Warrior", or "; BiS for PvP" after a PvE rank.
    if tag == addon.pvpStampTag then return tag .. " for " .. specName end
    local stage = addon.GetBisStageInfo and addon.GetBisStageInfo(addon.GetBisStage())
    -- A one-hander ranked for one hand says which: "BiS off hand for Fury Warrior (Naxx)".
    local handWords = hand and addon.handWords[hand]
    return tag .. (handWords and (" " .. handWords) or "") .. " for " .. specName
        .. (stage and (" (" .. stage.name .. ")") or "") .. (pvpPick and "; BiS for PvP" or "")
end

local function AddTooltipLine(tooltip, itemID)
    -- Lootique's own hidden stat reader is skipped: it must never show or gain lines.
    if not itemID or not tooltip or tooltip.lootiqueSkip then return end
    local preferences = addon.GetPreferences()
    local showLists, showRank = preferences.tooltipLine ~= false, preferences.tooltipRank ~= false
    if (not showLists and not showRank) or tooltip.lootiqueItem == itemID then return end
    -- The "already added" mark is cleared whenever the tooltip is. Comparison tooltips and other addons'
    -- tooltips are hooked the first time they show a listed item, or the line would show only once on them.
    if not tooltip.lootiqueHooked and tooltip.HookScript then
        tooltip.lootiqueHooked = true
        pcall(tooltip.HookScript, tooltip, "OnTooltipCleared", ForgetTooltipItem)
        pcall(tooltip.HookScript, tooltip, "OnHide", ForgetTooltipItem)
    end
    local names = showLists and addon.GetWantingLists(itemID, { alts = preferences.tooltipAlts ~= false }) or {}
    local rank = showRank and GuideRankText(itemID, preferences)
    if #names == 0 and not rank then return end
    tooltip.lootiqueItem = itemID
    if rank then tooltip:AddLine("|cffffd100Lootique:|r " .. rank, 1, 1, 1, true) end
    if #names > 0 then tooltip:AddLine("|cffffd100Lootique:|r " .. addon.JoinListNames(names), 1, 1, 1, true) end
    tooltip:Show()
end

local function ItemIDFromTooltip(tooltip)
    if not tooltip.GetItem then return end
    local ok, _, link = pcall(tooltip.GetItem, tooltip)
    if not ok or type(link) ~= "string" then return end
    return tonumber(link:match("item:(%d+)"))
end

local function HookTooltip(tooltip)
    if not tooltip or not tooltip.HookScript then return end
    pcall(tooltip.HookScript, tooltip, "OnTooltipSetItem", function(self)
        AddTooltipLine(self, ItemIDFromTooltip(self))
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    -- Newer clients add tooltip lines through TooltipDataProcessor; Classic Era 1.15 uses OnTooltipSetItem.
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
        and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            AddTooltipLine(tooltip, data and data.id)
        end)
    else
        HookTooltip(GameTooltip)
        HookTooltip(ItemRefTooltip)
    end
end)
