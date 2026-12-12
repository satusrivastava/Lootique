local _, addon = ...

-- Permanent equipment unlocked by Classic Era raid drops. A token can offer a choice of rewards.
local eyeOfCThun = { token = "Eye of C'Thun", quest = "The Savior of Kalimdor", items = { 21709, 21710, 21712 } }
local onyxiaRewards = { 18403, 18404, 18406 }
local headOfNefarian = { token = "Head of Nefarian", quest = "The Lord of Blackrock", items = { 19366, 19383, 19384 } }
local rewardsByDrop = {
    [21221] = eyeOfCThun,
    [18422] = { token = "Head of Onyxia", quest = "For All To See", items = onyxiaRewards },
    [18423] = { token = "Head of Onyxia", quest = "Celebrating Good Times", items = onyxiaRewards },
    [19002] = headOfNefarian, [19003] = headOfNefarian,
    [19802] = { token = "Heart of Hakkar", quest = "The Heart of Hakkar", items = { 19948, 19949, 19950 } },
    [21220] = { token = "Head of Ossirian the Unscarred", quest = "The Fall of Ossirian", items = { 21504, 21505, 21506, 21507 } },
    [21232] = { token = "Imperial Qiraji Armaments", quest = "Imperial Qiraji Armaments", items = { 21242, 21244, 21269, 21272 } },
    [21237] = { token = "Imperial Qiraji Regalia", quest = "Imperial Qiraji Regalia", items = { 21268, 21273, 21275 } },
    [22520] = { token = "The Phylactery of Kel'Thuzad", quest = "The Fall of Kel'Thuzad", items = { 23206, 23207 } },
}

function addon.GetRaidQuestRewards(itemID)
    return rewardsByDrop[itemID]
end

function addon.GetAllRaidQuestRewards()
    return rewardsByDrop
end
