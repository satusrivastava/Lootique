local _, addon = ...

-- Client functions Lootique relies on, each with a fallback to the older global, so a renamed or missing
-- API on a future Classic Era client fails gracefully instead of breaking the window.
local C_Item = C_Item or {}
local C_AddOns = C_AddOns or {}
local C_Spell = C_Spell or {}

local api = {}
addon.api = api

api.GetItemInfo = C_Item.GetItemInfo or GetItemInfo
api.GetItemInfoInstant = C_Item.GetItemInfoInstant or GetItemInfoInstant
api.GetItemStats = C_Item.GetItemStats or GetItemStats

api.IsItemDataCachedByID = C_Item.IsItemDataCachedByID or function(itemID)
    return api.GetItemInfo ~= nil and api.GetItemInfo(itemID) ~= nil
end

-- Older clients load item data as a side effect of asking for it.
api.RequestLoadItemDataByID = C_Item.RequestLoadItemDataByID or function(itemID)
    if api.GetItemInfo then api.GetItemInfo(itemID) end
end

api.LoadAddOn = C_AddOns.LoadAddOn or LoadAddOn
api.IsAddOnLoaded = C_AddOns.IsAddOnLoaded or IsAddOnLoaded or function() return false end
api.GetAddOnMetadata = C_AddOns.GetAddOnMetadata or GetAddOnMetadata

-- Counts bags, and the bank once it has been opened this session, when includeBank is true.
api.GetItemCount = C_Item.GetItemCount or GetItemCount or function() return 0 end
api.IsEquippedItem = C_Item.IsEquippedItem or IsEquippedItem or function() return false end

-- A spell's name and icon (the crafting codex names crafts and professions in the client's own language).
function api.GetSpellInfo(spellID)
    if C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellID)
        if type(info) == "table" then return info.name, info.iconID end
        return nil
    end
    if GetSpellInfo then
        local name, _, icon = GetSpellInfo(spellID)
        return name, icon
    end
end
