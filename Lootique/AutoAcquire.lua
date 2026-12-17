local _, addon = ...

local api = addon.api

-- Ticks off items on this character's own wish list once they are in your bags, your bank or your gear.
-- It only ever ticks items off: selling or disenchanting an item later leaves it acquired. An item you
-- untick by hand stays needed until it has left your bags and come back. Custom lists are plans that may be
-- for another character, so they are left alone. Bag changes are gathered for a second before one scan of
-- the needed items (a few dozen GetItemCount calls), so looting a stack of items costs a single pass.
local SCAN_DELAY = 1
local LOGIN_DELAY = 3
local scanPending = false
local loggedIn = false

local function Enabled()
    return addon.GetPreferences().autoAcquired ~= false
end

local function Owned(itemID)
    local ok, count = pcall(api.GetItemCount, itemID, true)
    if ok and type(count) == "number" and count > 0 then return true end
    local equippedOK, equipped = pcall(api.IsEquippedItem, itemID)
    return equippedOK and equipped == true
end

-- Browse's "Hide acquired": items this character has in bags, bank or gear, or has ticked off on its own
-- list. Answers are kept until the bags, bank or gear change, so a page rebuild asks the game once per item.
local ownedCache = {}

function addon.HasItem(itemID)
    local entry = addon.GetCharacterList()[itemID]
    if type(entry) == "table" and entry.acquired == true then return true end
    local known = ownedCache[itemID]
    if known == nil then
        known = Owned(itemID)
        ownedCache[itemID] = known
    end
    return known
end

local function ItemText(itemID)
    local _, link = api.GetItemInfo(itemID)
    return link or ("item " .. itemID)
end

-- quiet: the login scan reports one summary line instead of a line per item.
function addon.ScanAcquired(quiet)
    if not loggedIn or not Enabled() then return end
    local list = addon.GetCharacterList()
    local ticked = {}
    for itemID, entry in pairs(list) do
        if type(entry) == "table" and entry.acquired ~= true then
            local owned = Owned(itemID)
            if entry.keepNeeded then
                if not owned then entry.keepNeeded = nil end
            elseif owned then
                entry.acquired = true
                ticked[#ticked + 1] = itemID
            end
        end
    end
    if #ticked == 0 then return end
    local prefix = "|cffffd100Lootique:|r "
    if quiet or #ticked > 3 then
        DEFAULT_CHAT_FRAME:AddMessage(prefix .. ("ticked off %d %s on your wish list that you already have."):format(
            #ticked, #ticked == 1 and "item" or "items"))
    else
        for _, itemID in ipairs(ticked) do
            DEFAULT_CHAT_FRAME:AddMessage(prefix .. ItemText(itemID) .. " ticked off on your wish list.")
        end
    end
    addon.RefreshList()
end

local function ScheduleScan()
    if scanPending or not loggedIn then return end
    scanPending = true
    C_Timer.After(SCAN_DELAY, function()
        scanPending = false
        addon.ScanAcquired(false)
        -- Hide acquired follows the bags once per batch of changes.
        if addon.RefreshHideAcquired then addon.RefreshHideAcquired() end
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        -- Bags are filled in shortly after login; the first scan waits for them.
        C_Timer.After(LOGIN_DELAY, function()
            loggedIn = true
            ownedCache = {}
            addon.ScanAcquired(true)
            for _, name in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "BANKFRAME_OPENED",
                "PLAYERBANKSLOTS_CHANGED" }) do
                pcall(self.RegisterEvent, self, name)
            end
        end)
        return
    end
    ownedCache = {}
    ScheduleScan()
end)
