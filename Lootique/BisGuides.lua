local _, addon = ...

-- Naxxramas best-in-slot picks for every spec, following Wowhead's Classic gear guides:
-- https://www.wowhead.com/classic/news/naxxramas-best-in-slot-gear-guides-for-each-specialization-classic-anniversary-378721
-- Each entry is itemID, rank, note. Ranks: 1 Best, 2 Great, 3 Good, 4 Okay or optional.
-- Within a rank the guide's own order is kept, best first. Notes are short and in Lootique's own words.

local RANK_TAGS = { "BiS", "Great", "Good", "Okay" }
local empty = {}

local guides = {}

-- Hand-set picks (1.4.0) stand over the guides, from the stage each item can be had in (1 pre-raid ... 5
-- Naxxramas). They lead their rank in this order. guides: the guide keys, or all of a class's guides (byClass, its
-- own item for each class, such as Atiesh). trinket: once one of a spec's picked trinkets can be had, every other
-- trinket ranks this at best (3 Good for physical damage dealers, 2 Great for healers).
local WARRIOR = { "warrior-dps" }
local ROGUE = { "rogue-dps" }
local OTHER_PHYSICAL = { "hunter-dps", "shaman-enhancement", "paladin-retribution", "druid-feral-combat" }
local PHYSICAL = { "warrior-dps", "rogue-dps", "hunter-dps", "shaman-enhancement", "paladin-retribution",
    "druid-feral-combat" }
local HEALERS = { "paladin-holy", "shaman-resto", "priest-healing", "druid-resto" }
local KISS, CREST, MARK, BADGE = 22954, 23041, 23206, 21670 -- Kiss of the Spider, Slayer's Crest, Mark of the Champion
local EARTHSTRIKE, JOM_GABBAR, DRAKE_FANG = 21180, 23570, 19406
local GUIDE_PICKS = {
    -- Atiesh leads the weapons of every spec of each class that can wield it.
    { item = { MAGE = 22589, WARLOCK = 22630, PRIEST = 22631, DRUID = 22632 }, stage = 5, rank = 1, byClass = true },
    -- Hammer of the Twisting Nether for the healers who can't wield Atiesh.
    { item = 23056, stage = 5, rank = 1, guides = { "paladin-holy", "shaman-resto" } },
    { item = 22807, stage = 5, rank = 1, guides = { "mage-dps", "warlock-dps" } }, -- Wraith Blade
    { item = 22988, stage = 5, rank = 1, guides = { "priest-shadow", "druid-balance", "shaman-elemental" } }, -- The End of Dreams
    -- Trinkets. Kiss of the Spider, Slayer's Crest and Mark of the Champion lead for every physical damage dealer.
    -- Warriors: then Badge of the Swarmguard (also BiS), Earthstrike, Jom Gabbar and Drake Fang Talisman (Great).
    -- Rogues: Badge and Drake Fang Talisman are Great. Hunters, Enhancement, Retribution and Feral DPS: Badge is BiS
    -- too, after the other three, then Jom Gabbar and Earthstrike Great. Hand of Justice and the like are Good at best.
    { item = KISS, stage = 5, rank = 1, guides = PHYSICAL, trinket = 3 },
    { item = CREST, stage = 5, rank = 1, guides = PHYSICAL, trinket = 3 },
    { item = MARK, stage = 5, rank = 1, guides = PHYSICAL, trinket = 3 },
    { item = BADGE, stage = 4, rank = 1, guides = WARRIOR, trinket = 3 },
    { item = BADGE, stage = 4, rank = 1, guides = OTHER_PHYSICAL, trinket = 3 },
    { item = BADGE, stage = 4, rank = 2, guides = ROGUE, trinket = 3 },
    { item = EARTHSTRIKE, stage = 4, rank = 2, guides = WARRIOR, trinket = 3 },
    { item = JOM_GABBAR, stage = 4, rank = 2, guides = WARRIOR, trinket = 3 },
    { item = DRAKE_FANG, stage = 3, rank = 2, guides = WARRIOR, trinket = 3 },
    { item = DRAKE_FANG, stage = 3, rank = 2, guides = ROGUE, trinket = 3 },
    { item = JOM_GABBAR, stage = 4, rank = 2, guides = OTHER_PHYSICAL, trinket = 3 },
    { item = EARTHSTRIKE, stage = 4, rank = 2, guides = OTHER_PHYSICAL, trinket = 3 },
    -- Healers: Eye of the Dead first, then Rejuvenating Gem; every other trinket is Great at best.
    { item = 23047, stage = 5, rank = 1, guides = HEALERS, trinket = 2 }, -- Eye of the Dead
    { item = 19395, stage = 3, rank = 1, guides = HEALERS, trinket = 2 }, -- Rejuvenating Gem
}
local picksByGuide = {}
for place, rule in ipairs(GUIDE_PICKS) do
    for _, key in ipairs(rule.guides or empty) do
        picksByGuide[key] = picksByGuide[key] or {}
        table.insert(picksByGuide[key], { rule = rule, place = place, item = rule.item })
    end
end

-- Puts the hand-set picks over a guide built for a stage. A picked item keeps the guide's note.
local function ApplyGuidePicks(guide, stageIndex)
    local picks = {}
    for _, pick in ipairs(picksByGuide[guide.key] or empty) do picks[#picks + 1] = pick end
    for place, rule in ipairs(GUIDE_PICKS) do
        if rule.byClass and rule.item[guide.classToken] then
            picks[#picks + 1] = { rule = rule, place = place, item = rule.item[guide.classToken] }
        end
    end
    table.sort(picks, function(a, b) return a.place < b.place end)
    local applied = false
    for _, pick in ipairs(picks) do
        if stageIndex >= pick.rule.stage then
            if not applied then
                -- Picked items come first in their rank; the guide's own order follows.
                for _, item in pairs(guide.items) do item.order = item.order + #GUIDE_PICKS end
                applied = true
            end
            local item = guide.items[pick.item]
            guide.items[pick.item] = { guide = guide, rank = pick.rule.rank, note = item and item.note,
                order = pick.place, pinned = true }
            if pick.rule.trinket then guide.capTrinkets = pick.rule.trinket end
        end
    end
end

local function BuildGuide(key, classToken, label, list, stageIndex)
    local guide = { key = key, classToken = classToken, label = label, items = {} }
    local order = 0
    for index = 1, #list, 3 do
        local itemID, rank, note = list[index], list[index + 1], list[index + 2]
        if note == "" then note = nil end
        local pick = guide.items[itemID]
        if not pick then
            -- A one-hand weapon can appear under both hands. The first and best listing counts.
            order = order + 1
            pick = { guide = guide, rank = rank, note = note, order = order }
            guide.items[itemID] = pick
        elseif rank < pick.rank then
            pick.rank, pick.note = rank, note or pick.note
        elseif not pick.note then
            pick.note = note
        end
    end
    ApplyGuidePicks(guide, stageIndex)
    return guide
end

local function G(key, classToken, label, list)
    guides[key] = BuildGuide(key, classToken, label, list, 5)
end

G("druid-balance", "DRUID", "Balance Druid DPS", {
-- head
19375,1,"", 23035,1,"", 22267,2,"", 19886,4,"",
-- shoulders
22983,1,"", 19370,3,"", 20686,4,"Of Sorcery version", 10263,4,"Of Nature's Wrath version",
-- back
23050,1,"", 22731,2,"", 19857,3,"", 19378,4,"", 23017,4,"",
-- chest
21838,1,"", 19682,1,"Tailoring; Bloodvine set bonus", 23220,1,"", 23085,2,"Undead Cleansing set bonus", 20635,3,"",
-- wrists
21186,1,"Cenarion Circle revered", 19374,2,"", 21611,4,"", 23021,4,"", 23091,4,"Undead Cleansing set bonus",
-- hands
21585,1,"", 23084,4,"Undead Cleansing set bonus", 21689,4,"", 19929,4,"", 13258,4,"Of Arcane Wrath version",
-- waist
22730,1,"", 19400,4,"", 19136,4,"", 22716,4,"", 19388,4,"",
-- legs
19683,1,"Tailoring; Bloodvine set bonus", 23070,1,"Contested with other casters", 21461,3,"", 19165,4,"Thorium Brotherhood revered",
-- feet
19684,1,"Tailoring; Bloodvine set bonus", 21600,2,"", 20634,2,"", 19131,2,"", 19897,3,"",
-- neck
23057,1,"", 21608,1,"", 18814,2,"", 22943,4,"", 19613,4,"",
-- rings
21709,1,"", 23031,1,"", 23025,2,"", 19403,3,"", 21836,3,"",
-- trinkets
23207,1,"Against Undead", 19379,1,"", 23046,1,"", 19950,4,"", 19812,4,"", 23001,4,"", 18820,4,"", 12930,4,"",
-- two-hand
22800,1,"", 22799,2,"", 21273,4,"", 19356,4,"",
-- main hand
22988,1,"", 19360,3,"", 22803,3,"", 19347,4,"",
-- off hand
23049,1,"", 21597,2,"", 19891,4,"", 22329,4,"", 21471,4,"",
})

G("druid-feral-combat", "DRUID", "Feral Druid DPS", {
-- head
8345,1,"Leatherworking; key for energy in cat form", 21455,4,"",
-- shoulders
21665,1,"", 21474,4,"",
-- back
21701,1,"", 23045,1,"", 21710,4,"Extra hit", 18541,4,"",
-- chest
21680,1,"", 23226,4,"",
-- wrists
21602,1,"", 19146,4,"",
-- hands
21672,1,"", 15063,1,"Leatherworking",
-- waist
21586,1,"", 20216,4,"",
-- legs
23071,1,"", 16450,4,"PvP rank 12", 16552,4,"PvP rank 12", 15062,4,"Leatherworking",
-- feet
21493,1,"", 19381,4,"Extra hit",
-- neck
19377,1,"", 23053,4,"", 21664,4,"", 18404,4,"",
-- rings
23038,1,"", 21205,1,"", 17063,1,"Extra hit", 18821,4,"", 21677,4,"", 19384,4,"", 19432,4,"",
-- trinkets
23041,1,"", 19406,1,"", 23206,1,"Against Undead", 22954,1,"", 21670,4,"", 21180,4,"",
-- two-hand
9449,1,"Use its charges for the attack speed boost", 22632,1,"Legendary",
-- relic
22397,1,"",
})

G("druid-feral-tank", "DRUID", "Feral Druid Tank", {
-- head
16451,1,"PvP rank 13", 16550,1,"PvP rank 13", 8345,1,"Leatherworking; more threat, less survival", 21455,4,"",
-- shoulders
21665,1,"", 21474,4,"",
-- back
21710,1,"", 21701,4,"Extra hit", 23045,4,"", 18541,4,"",
-- chest
23226,1,"", 21680,4,"",
-- wrists
21602,1,"", 19146,4,"",
-- hands
16448,1,"PvP rank 12", 16555,1,"PvP rank 12", 21672,4,"", 21605,4,"", 15063,4,"Leatherworking",
-- waist
21586,1,"", 20216,4,"",
-- legs
23071,1,"", 15062,4,"Leatherworking",
-- feet
21493,1,"", 19381,1,"",
-- neck
23053,1,"", 19377,1,"More threat, less survival", 21664,4,"", 18404,4,"",
-- rings
23038,1,"", 21205,1,"", 17063,1,"", 18821,4,"", 21677,4,"", 19384,4,"", 19432,4,"",
-- trinkets
22954,1,"", 23041,1,"", 19406,4,"", 21180,4,"",
-- two-hand
9449,1,"", 22632,1,"Legendary", 21268,4,"Leans toward survival", 20580,4,"Leans toward survival",
-- relic
23198,1,"",
})

G("druid-resto", "DRUID", "Druid Healer", {
-- head
16900,1,"Tier 2: wear all 8 pieces", 19132,1,"", 22490,1,"Tier 3: wear all 8 pieces", 20628,2,"", 21615,2,"", 21669,2,"", 22720,3,"", 13102,4,"", 18727,4,"",
-- shoulders
16902,1,"Tier 2: wear all 8 pieces", 18810,1,"With 4 pieces of Tier 3", 22491,1,"Tier 3: wear all 8 pieces", 21694,2,"", 19928,2,"", 15061,3,"Leatherworking", 22234,3,"", 22405,3,"",
-- back
22960,1,"", 21583,2,"", 18510,2,"Tribal Leatherworking", 19430,2,"", 18208,2,"", 19870,3,"", 13386,3,"Healing version", 18389,3,"", 19526,3,"Warsong Gulch honored", 19530,3,"Warsong Gulch honored", 22330,4,"Spell hit option",
-- chest
16897,1,"Tier 2: wear all 8 pieces", 22488,1,"Tier 3 (4 or 8 pieces)", 21663,2,"", 13346,2,"", 22272,4,"",
-- wrists
16904,1,"Tier 2: wear all 8 pieces", 22495,1,"Tier 3 (4 or 8 pieces)", 21604,2,"", 19840,3,"Zandalar friendly", 19595,3,"Warsong Gulch exalted", 18525,4,"", 13208,4,"", 18497,4,"",
-- hands
16899,1,"Tier 2: wear all 8 pieces", 22493,1,"Tier 3 (4 or 8 pieces)", 21617,2,"", 21462,3,"", 21619,3,"", 18309,3,"", 12554,3,"", 13253,3,"", 10787,3,"",
-- waist
16903,1,"Tier 2: wear all 8 pieces", 22494,1,"Tier 3 (4 or 8 pieces)", 19162,2,"Leatherworking", 21609,2,"", 21582,2,"", 18391,3,"", 19400,3,"", 18327,3,"", 19388,4,"Spell hit option", 11662,4,"Spell hit option",
-- legs
16901,1,"Tier 2: wear all 8 pieces", 19385,1,"With 4 pieces of Tier 3", 22489,1,"Tier 3: wear all 8 pieces", 18875,2,"", 18682,2,"", 18386,2,"", 11841,2,"", 19899,2,"",
-- feet
16898,1,"Tier 2: wear all 8 pieces", 19437,1,"With 4 pieces of Tier 3", 22492,1,"Tier 3: wear all 8 pieces", 13954,2,"", 21810,2,"", 19131,2,"", 19897,2,"", 18322,4,"", 22247,4,"", 18507,4,"",
-- neck
23036,1,"", 21712,1,"", 21507,2,"", 19885,2,"", 18723,3,"", 19371,4,"", 17109,4,"", 22327,4,"",
-- rings
22939,1,"", 19382,1,"", 21620,1,"", 19140,2,"", 19863,3,"", 19920,3,"", 13178,3,"", 22334,3,"", 16058,3,"", 19397,3,"", 22339,4,"Spell hit option",
-- trinkets
19955,1,"", 23047,1,"", 19395,1,"", 20636,1,"", 19950,2,"", 18470,2,"", 12930,2,"", 22268,2,"", 21625,2,"", 11819,4,"", 11832,4,"",
-- main hand
23056,1,"", 21839,2,"", 22942,2,"", 23464,2,"PvP rank 14", 23454,2,"PvP rank 14", 21523,2,"", 19360,3,"", 19347,3,"", 19890,3,"", 17105,4,"", 11923,4,"",
-- off hand
23048,1,"", 23029,2,"", 21666,2,"", 19312,2,"Alterac Valley exalted", 23453,4,"PvP rank 14", 22319,4,"", 10796,4,"Healing version", 18523,4,"", 22329,4,"Spell hit option",
-- two-hand
22632,1,"Legendary; raid healing aura", 22801,1,"", 21275,2,"", 20581,4,"", 19909,4,"", 22406,4,"", 11932,4,"", 22394,4,"",
-- relic
22399,1,"", 22398,1,"", 23004,4,"",
})

G("hunter-dps", "HUNTER", "Hunter DPS", {
-- head
22438,1,"Tier 3", 16465,1,"PvP rank 13", 16566,1,"PvP rank 13", 23306,2,"PvP set bonus", 23251,2,"PvP set bonus", 21366,2,"", 16846,2,"", 19875,2,"", 22013,2,"", 22718,3,"", 18421,4,"", 13359,4,"",
-- shoulders
22439,1,"Tier 3", 16468,2,"PvP rank 13", 16568,2,"PvP rank 13", 16937,2,"", 21665,2,"", 21474,3,"", 21699,3,"", 23307,3,"PvP set bonus", 23252,3,"PvP set bonus", 16848,3,"", 12927,3,"", 12082,4,"", 13358,4,"",
-- back
21710,1,"", 23045,1,"", 21403,3,"", 21701,3,"", 21187,3,"", 17102,3,"", 13340,3,"", 19436,3,"", 19907,3,"", 13122,4,"", 11626,4,"",
-- chest
22436,1,"Tier 3", 21370,3,"", 16942,4,"", 16466,4,"PvP rank 13", 16565,4,"PvP rank 13", 22874,4,"PvP",
-- wrists
22443,1,"Tier 3", 18812,2,"", 16935,2,"", 16850,3,"", 19687,4,"Leatherworking", 22011,4,"", 13211,4,"", 18375,4,"",
-- hands
16463,1,"PvP rank 12", 16571,1,"PvP rank 12", 22441,2,"Tier 3", 21599,2,"", 16940,3,"", 16852,3,"", 22715,3,"", 15063,3,"Leatherworking",
-- waist
22442,1,"Tier 3", 21463,2,"", 16936,3,"", 16851,3,"", 19832,3,"", 18393,3,"", 22232,3,"",
-- legs
23071,1,"", 22437,1,"Tier 3", 22748,2,"Warsong Gulch exalted", 22673,2,"Warsong Gulch exalted", 16467,2,"PvP rank 12", 16567,2,"PvP rank 12", 16938,3,"", 21368,3,"", 16847,3,"", 19887,3,"", 22017,3,"", 15062,4,"Leatherworking",
-- feet
22440,1,"Tier 3", 16462,2,"PvP rank 12", 16569,2,"PvP rank 12", 21365,2,"", 16941,3,"", 16849,3,"", 22061,3,"Also boosts your pet", 18506,4,"", 19919,4,"", 13967,4,"",
-- neck
19377,1,"", 23053,2,"", 18404,2,"", 21664,3,"", 15411,3,"", 11933,4,"", 17044,4,"",
-- rings
23038,1,"", 22961,1,"", 23067,1,"", 21205,2,"", 17063,2,"", 21596,2,"", 21677,3,"", 19325,3,"", 19384,3,"", 19925,3,"Set bonus with Seal of Jin", 19898,3,"Set bonus with Band of Jin", 18500,4,"", 17713,4,"", 13098,4,"",
-- trinkets
23206,1,"", 19953,1,"Needs a Zul'Gurub quest item", 19406,1,"", 22954,2,"", 23570,2,"", 13965,3,"", 13209,3,"",
-- two-hand
23039,1,"", 22815,2,"", 21635,2,"", 22691,2,"", 19962,3,"Strong against dragonkin", 22813,3,"",
-- main hand
22802,1,"Contested with melee", 23044,1,"", 23014,3,"", 21244,3,"", 22816,3,"",
-- off hand
23242,1,"", 22802,1,"Contested with melee", 22816,3,"", 23044,3,"", 23014,3,"", 21244,3,"",
-- ranged
22812,1,"", 19361,3,"", 22811,3,"", 23557,3,"", 18855,4,"PvP rank 14", 18860,4,"PvP rank 14", 18836,4,"PvP rank 14", 18837,4,"PvP rank 14",
})

G("mage-dps", "MAGE", "Mage DPS", {
-- head
22498,1,"Tier 3", 19375,2,"", 23035,3,"", 21347,3,"", 16441,4,"", 16533,4,"", 23318,4,"", 23263,4,"", 22267,4,"", 16795,4,"", 16914,4,"", 19886,4,"", 18727,4,"",
-- shoulders
22983,1,"", 22499,3,"Tier 3", 19370,3,"", 21686,3,"", 21345,4,"", 23319,4,"", 23264,4,"", 16444,4,"", 16536,4,"", 16917,4,"", 16797,4,"", 19845,4,"", 11624,4,"", 11782,4,"Frost build",
-- back
23050,1,"", 22731,3,"", 19378,3,"", 23017,3,"", 19857,4,"", 22711,4,"", 20697,4,"", 17078,4,"", 11623,4,"", 18350,4,"", 19086,4,"", 19085,4,"",
-- chest
22496,1,"Tier 3", 23220,2,"", 21343,3,"", 19682,3,"Bloodvine set bonus", 20034,4,"", 19145,4,"", 16443,4,"", 16535,4,"", 23305,4,"", 22886,4,"", 14152,4,"", 20635,4,"", 16916,4,"", 18385,4,"", 16798,4,"", 14340,4,"Frost build", 14136,4,"Frost build",
-- wrists
23021,1,"", 21611,2,"", 22503,2,"Tier 3", 21186,3,"", 20626,3,"", 19595,3,"", 19374,3,"", 16918,4,"", 19846,4,"", 16799,4,"", 18497,4,"",
-- hands
21585,1,"", 22501,2,"Tier 3", 18808,2,"", 18408,3,"Tailoring", 16913,3,"", 20618,3,"", 19929,4,"", 16440,4,"", 16540,4,"", 13253,4,"", 23290,4,"", 22870,4,"",
-- waist
22730,1,"", 19136,3,"", 19400,3,"", 22502,4,"Tier 3", 22716,4,"", 16818,4,"", 20047,4,"", 20163,4,"", 11662,4,"", 19094,4,"", 19090,4,"", 16802,4,"", 19388,4,"Spell hit",
-- legs
23070,1,"", 19683,1,"Bloodvine set bonus", 21676,2,"", 21461,2,"", 22497,3,"Tier 3", 21346,3,"", 16915,4,"", 23304,4,"", 22883,4,"", 16442,4,"", 16534,4,"", 16796,4,"", 13170,4,"", 19895,4,"", 22747,4,"", 22752,4,"",
-- feet
22500,1,"Tier 3", 21600,2,"", 19131,3,"", 19897,3,"", 21344,3,"", 16912,3,"", 19684,3,"Bloodvine set bonus", 23291,4,"PvP set bonus", 22860,4,"PvP set bonus", 16437,4,"PvP set bonus", 16539,4,"PvP set bonus", 16800,4,"", 11822,4,"",
-- neck
21608,1,"", 23057,1,"", 18814,2,"", 22943,2,"", 21504,3,"", 19426,4,"", 19923,4,"", 17109,4,"", 20037,4,"", 19876,4,"Spell hit", 12103,4,"Spell hit",
-- rings
23237,1,"", 23062,1,"Tier 3", 21709,1,"", 23031,2,"", 21836,2,"", 19403,2,"", 19147,3,"", 20632,3,"", 23025,3,"", 21210,3,"", 22339,3,"", 22433,3,"",
-- trinkets
19379,1,"", 23046,1,"", 23207,1,"Against Undead and Demons", 19339,1,"", 19950,2,"", 18820,2,"", 12930,4,"", 13968,4,"", 11832,4,"",
-- two-hand
22589,1,"Raid spell crit aura", 22799,2,"", 22800,3,"", 19356,4,"", 21273,4,"", 18873,4,"", 18874,4,"", 20069,4,"", 18842,4,"", 19355,4,"", 19884,4,"", 18534,4,"", 19909,4,"Mana regen",
-- main hand
22807,1,"", 22803,3,"", 23451,3,"", 23466,3,"", 21622,3,"", 19347,4,"", 17103,4,"", 17070,4,"", 20070,4,"", 20214,4,"", 19864,4,"", 19903,4,"", 18878,4,"", 19964,4,"", 13964,4,"",
-- off hand
23049,1,"", 19311,1,"", 21597,2,"", 21471,3,"", 19366,3,"", 19891,4,"", 20582,4,"", 23452,4,"", 23468,4,"", 11904,4,"",
-- wand
22821,1,"",
})

G("paladin-holy", "PALADIN", "Holy Paladin Healer", {
-- head
22428,1,"Tier 3", 19132,2,"", 21615,2,"", 20628,2,"", 21669,3,"", 22720,3,"", 18490,4,"", 12633,4,"Blacksmithing", 18727,4,"", 14979,4,"Healing version",
-- shoulders
18810,1,"", 22429,2,"Tier 3 set bonus", 21683,2,"", 21694,2,"", 19928,3,"", 15061,3,"Leatherworking", 14548,3,"", 22234,3,"", 22405,4,"", 18681,4,"",
-- back
22960,1,"", 21583,2,"", 18510,2,"Tribal Leatherworking", 19430,2,"", 18208,2,"", 19870,3,"", 13386,3,"Healing version", 18389,3,"", 19526,3,"Warsong Gulch honored", 19530,3,"Warsong Gulch honored",
-- chest
22425,1,"Tier 3 set bonus", 21663,2,"", 13346,2,"", 15047,2,"Leatherworking", 18373,4,"",
-- wrists
21604,1,"", 22424,2,"Tier 3", 18459,2,"", 13969,2,"", 19595,3,"Warsong Gulch exalted", 18525,3,"", 13208,4,"", 18497,4,"",
-- hands
20264,1,"", 22426,2,"Tier 3", 21617,2,"", 18527,2,"", 21462,2,"", 21619,2,"", 12554,2,"", 13253,3,"", 18309,4,"",
-- waist
19162,1,"Leatherworking", 22431,2,"Tier 3 set bonus", 21582,2,"", 21609,2,"", 18702,3,"", 18391,3,"", 19400,3,"", 21606,3,"", 18327,3,"",
-- legs
19385,1,"", 21667,1,"", 22427,2,"Tier 3", 18875,2,"", 18386,4,"", 20266,4,"", 18682,4,"", 11841,4,"", 19899,4,"", 10389,4,"Healing version",
-- feet
19437,1,"", 22430,1,"Tier 3", 21704,2,"", 21810,2,"", 19131,2,"", 19897,2,"", 13954,2,"", 20265,4,"", 18322,4,"", 22247,4,"",
-- neck
21712,1,"", 23036,2,"", 21507,2,"", 19885,2,"", 18723,3,"", 17109,4,"", 22327,4,"",
-- rings
19382,1,"", 22939,1,"", 21620,1,"", 19140,2,"", 23066,2,"Tier 3 set bonus", 19863,3,"", 19920,3,"", 13178,3,"", 22334,3,"", 16058,3,"", 19397,3,"",
-- trinkets
23047,1,"", 19395,1,"", 21625,2,"Strong on-use effect", 19343,2,"Strong on-use effect", 20636,2,"Strong on-use effect", 18637,2,"Engineering; strong on-use effect", 19950,2,"Strong on-use effect", 22268,4,"", 12930,4,"", 11819,4,"", 18472,4,"",
-- main hand
23056,1,"", 21839,2,"", 22942,2,"", 23464,2,"PvP rank 14", 23454,2,"PvP rank 14", 19360,3,"", 19890,3,"", 17103,4,"", 21466,4,"", 17105,4,"", 11923,4,"", 22713,4,"", 22315,4,"", 18321,4,"",
-- off hand
22819,1,"", 23048,2,"", 21666,2,"", 23029,2,"", 19312,2,"Alterac Valley exalted", 21610,3,"", 23075,3,"", 19348,3,"", 22319,4,"", 18523,4,"", 11928,4,"",
-- relic
23006,1,"", 23201,2,"", 22402,4,"",
})

G("paladin-protection", "PALADIN", "Protection Paladin Tank", {
-- head
21387,1,"", 16474,2,"PvP rank 13", 16955,2,"", 23019,3,"Frost resistance fights", 23276,3,"PvP rank 10", 12620,3,"Blacksmithing", 16727,3,"", 12952,4,"", 11746,4,"",
-- shoulders
21391,1,"", 23667,2,"", 16953,2,"", 16476,2,"PvP rank 13", 22940,3,"Frost resistance fights", 19878,2,"", 16436,3,"PvP rank 10", 14552,3,"", 18384,3,"", 13405,4,"", 13955,4,"", 16733,4,"",
-- back
22938,1,"", 21621,2,"", 21456,2,"", 21397,3,"Ruins of Ahn'Qiraj set", 22658,3,"Frost resistance fights", 19888,2,"", 18495,3,"", 11930,4,"",
-- chest
21389,1,"", 16473,1,"PvP rank 13", 16958,2,"", 23272,3,"PvP rank 10", 16726,3,"", 14624,3,"", 22669,3,"Frost resistance fights", 12618,3,"Blacksmithing", 15413,4,"", 21652,3,"Situational",
-- wrists
18812,1,"Extra hit", 16951,2,"", 22671,2,"Blacksmithing; frost resistance", 13951,3,"", 16735,3,"",
-- hands
21674,1,"", 21479,1,"", 16471,2,"PvP rank 12", 19894,2,"", 23274,3,"PvP rank 10", 14525,2,"", 14622,2,"", 13072,2,"", 13963,3,"", 21691,3,"Situational",
-- waist
21598,1,"", 16952,2,"", 21503,2,"", 18547,2,"Fire resistance fights", 13142,2,"Extra hit", 14620,3,"", 12115,4,"", 16723,4,"",
-- legs
21390,1,"", 16954,1,"", 19895,2,"", 16475,2,"PvP rank 12", 23273,3,"PvP rank 10", 22699,3,"Frost resistance fights", 12619,2,"Blacksmithing", 16728,2,"", 14623,2,"", 11927,4,"",
-- feet
21388,1,"", 19913,1,"", 21706,2,"", 18806,2,"", 16472,2,"PvP rank 12", 23275,3,"PvP rank 10", 14621,2,"", 16725,2,"", 11787,3,"", 14549,3,"",
-- neck
22981,1,"", 22732,1,"", 17065,1,"", 19383,2,"", 13091,2,"", 19871,2,"", 18381,2,"", 13177,3,"", 11755,3,"",
-- rings
21205,1,"Extra hit", 21695,1,"", 21601,1,"", 21396,3,"Ruins of Ahn'Qiraj set", 18879,2,"", 19873,2,"", 19912,2,"", 19325,2,"Alterac Valley exalted", 11669,3,"", 18674,4,"", 15855,4,"", 2246,4,"",
-- trinkets
19431,1,"", 21180,1,"More threat", 11815,1,"More threat", 18406,1,"", 23040,1,"", 11810,2,"", 18537,2,"", 4130,3,"", 17774,3,"",
-- main hand
19019,1,"", 22988,1,"", 871,1,"", 19360,2,"", 21395,3,"Ruins of Ahn'Qiraj set", 23456,3,"PvP rank 14", 18348,2,"", 19867,2,"", 18048,3,"", 11784,4,"",
-- shield
23043,1,"", 21269,2,"", 19349,2,"", 21485,2,"", 17066,2,"", 19862,2,"", 18168,2,"Engineering", 12602,3,"", 17106,3,"",
})

G("paladin-retribution", "PALADIN", "Retribution Paladin DPS", {
-- head (guide lists these in prose, in this order)
21387,1,"", 21460,2,"", 19372,3,"",
-- neck
23053,1,"", 19856,2,"", 18404,3,"",
-- shoulders
23667,1,"", 19394,1,"", 21391,2,"", 21665,2,"", 16476,3,"PvP rank 13", 23277,3,"PvP rank 10", 12927,3,"",
-- back
21710,1,"", 23045,2,"", 21701,3,"",
-- chest
23226,1,"", 23000,1,"", 21389,1,"", 21814,2,"", 11726,2,"", 16473,3,"PvP rank 13", 19904,2,"", 19405,2,"", 14637,2,"", 13944,2,"", 18530,2,"", 11926,4,"",
-- wrists
22936,1,"Contested with other melee", 21618,1,"", 21457,1,"", 19578,2,"", 19146,3,"", 18812,3,"Extra hit", 13400,3,"", 12936,4,"",
-- hands
21581,1,"", 21672,2,"", 22714,3,"", 19143,3,"", 21623,3,"",
-- waist
23219,1,"Contested with other melee", 19137,2,"", 21692,2,"", 19380,2,"", 19392,2,"", 13959,3,"", 13142,3,"",
-- legs
21390,1,"", 19402,2,"",
-- feet
21388,1,"", 21493,2,"", 19387,2,"Heavily contested", 21688,2,"", 21490,2,"", 16472,3,"PvP rank 13", 12555,3,"", 13967,3,"", 14616,3,"", 23275,3,"PvP rank 7",
-- rings
23038,1,"Heavily contested", 18821,1,"Heavily contested", 19432,1,"The realistic top pick", 21677,2,"", 19325,2,"Alterac Valley exalted", 19384,2,"", 21205,2,"", 17063,2,"", 17713,3,"", 13098,3,"", 12548,3,"",
-- two-hand
22798,1,"", 22691,2,"", 21679,2,"", 19169,2,"Blacksmithing; spell damage debuff helps casters", 17076,2,"", 18822,2,"Sword skill", 17182,3,"", 18876,3,"PvP rank 14", 19364,4,"", 19334,4,"",
-- relic
23203,1,"", 22401,4,"",
})

G("priest-healing", "PRIEST", "Priest Healer", {
-- head
16921,1,"Tier 2: wear all 8 pieces", 22514,1,"Tier 3; pick if not in full Tier 2", 19132,1,"Pick if not in full Tier 2", 21615,2,"", 22720,3,"", 21472,3,"", 17623,3,"PvP rank 13", 17602,3,"PvP rank 13", 13102,4,"", 23261,4,"PvP rank 10", 23316,4,"PvP rank 10", 22080,4,"", 18727,4,"",
-- shoulders
16924,1,"Tier 2: wear all 8 pieces", 22515,1,"Tier 3; pick if not in full Tier 2", 21694,2,"", 19841,2,"", 23262,2,"PvP rank 10", 23317,2,"PvP rank 10", 22234,2,"", 17622,2,"PvP rank 13", 17604,2,"PvP rank 13", 16816,3,"", 22405,3,"",
-- back
22960,1,"", 21583,2,"", 18510,2,"Tribal Leatherworking", 19430,2,"", 18208,2,"", 19870,3,"", 13386,3,"", 18389,3,"", 19526,3,"Warsong Gulch honored", 19530,3,"Warsong Gulch honored",
-- chest
16923,1,"Tier 2: wear all 8 pieces", 22512,1,"Tier 3; pick if not in full Tier 2", 21663,2,"", 14154,2,"Tailoring", 13346,2,"", 17624,4,"PvP rank 13", 17605,4,"PvP rank 13", 22083,4,"", 16815,4,"", 22885,4,"PvP rank 8", 23303,4,"PvP rank 8",
-- wrists
16926,1,"Tier 2: wear all 8 pieces", 21604,1,"Pick if not in full Tier 2", 22519,2,"Tier 3", 19843,2,"Zandalar friendly", 16819,3,"", 19595,3,"Warsong Gulch exalted", 22079,4,"", 18497,4,"",
-- hands
16920,1,"Tier 2: wear all 8 pieces", 22517,1,"Tier 3; pick if not in full Tier 2", 21462,2,"", 20717,2,"", 21619,2,"", 16812,2,"", 12554,2,"", 17620,3,"PvP rank 12", 17608,3,"PvP rank 12", 22081,3,"", 13253,3,"", 22869,3,"PvP rank 7", 23288,3,"PvP rank 7",
-- waist
16925,1,"Tier 2: wear all 8 pieces", 21582,1,"Pick if not in full Tier 2", 22518,1,"Tier 3; pick if not in full Tier 2", 19842,2,"Zandalar honored", 19400,2,"", 18327,2,"", 16817,3,"", 22078,4,"", 18740,4,"",
-- legs
16922,1,"Tier 2: wear all 8 pieces", 19385,1,"Pick if not in full Tier 2", 22513,1,"Tier 3; pick if not in full Tier 2", 16814,2,"", 18386,2,"", 19899,2,"", 17625,2,"PvP rank 12", 17603,2,"PvP rank 12", 11841,2,"", 22085,3,"", 22882,3,"PvP rank 8", 23302,3,"PvP rank 8",
-- feet
16919,1,"Tier 2: wear all 8 pieces", 19437,1,"Pick if not in full Tier 2", 22516,1,"Tier 3; pick if not in full Tier 2", 21810,2,"", 19131,2,"", 19897,2,"", 22084,4,"", 16811,4,"", 22247,4,"", 18507,4,"", 17618,4,"PvP rank 12", 17607,4,"PvP rank 12",
-- neck
23036,1,"", 21712,1,"", 21507,2,"", 19885,2,"", 18723,3,"", 19371,4,"", 17109,4,"", 22327,4,"",
-- rings
23061,1,"Tier 3", 22939,1,"", 19382,1,"", 21620,1,"", 19140,2,"", 19863,3,"", 19920,3,"", 21210,3,"Brood of Nozdormu exalted", 13178,3,"", 22334,3,"", 16058,3,"", 19397,3,"",
-- trinkets
19958,1,"", 23047,1,"", 19395,1,"", 21625,1,"", 20636,1,"", 23027,1,"", 19288,1,"", 19950,2,"", 18469,2,"", 22268,2,"", 19990,2,"", 12930,2,"", 17064,2,"", 18371,3,"", 11819,3,"", 11832,3,"",
-- main hand
23056,1,"", 21839,2,"", 22942,2,"", 23464,2,"PvP rank 14", 23454,2,"PvP rank 14", 21523,2,"", 21410,3,"", 19360,3,"", 19347,3,"", 19890,3,"", 22713,3,"", 19965,3,"", 11923,3,"", 17105,4,"",
-- off hand
23048,1,"", 23029,2,"", 21666,2,"", 19312,2,"Alterac Valley exalted", 23453,4,"PvP rank 14", 22319,4,"", 10796,4,"", 18523,4,"",
-- two-hand
22631,1,"Legendary; raid healing aura", 22801,1,"", 21275,2,"", 18608,2,"", 20581,4,"", 19909,4,"", 22406,4,"", 11932,4,"", 22394,4,"",
-- wand
23009,1,"", 15283,1,"", 15282,2,"", 21801,2,"", 22254,2,"", 13938,2,"", 19435,3,"", 18483,3,"",
})

G("priest-shadow", "PRIEST", "Shadow Priest DPS", {
-- head
23035,1,"", 21348,3,"", 19886,3,"", 19375,3,"", 17602,4,"PvP rank 13", 17623,4,"PvP rank 13", 22267,4,"",
-- shoulders
22983,1,"", 19370,3,"", 21350,3,"", 17604,4,"PvP rank 13", 17622,4,"PvP rank 13", 14112,4,"Tailoring",
-- back
22731,1,"", 23017,3,"", 23050,3,"", 19857,3,"", 19378,4,"", 13386,4,"Shadow Wrath version", 17078,4,"",
-- chest
23220,1,"", 21351,3,"", 20635,3,"", 23069,3,"", 21838,3,"", 21671,3,"", 21499,4,"", 19682,4,"Tailoring", 14136,4,"Tailoring", 17605,4,"PvP rank 13", 17624,4,"PvP rank 13", 19145,4,"",
-- wrists
21611,1,"", 21186,3,"Spell hit", 19374,3,"", 20626,3,"", 11766,4,"Shadow Wrath version", 13409,4,"Shadow Wrath version", 19595,4,"",
-- hands
21585,1,"Spell hit", 19407,3,"", 18407,4,"Tailoring", 17608,4,"PvP rank 12", 17620,4,"PvP rank 12",
-- waist
22730,1,"", 19400,3,"", 18809,4,"", 19136,4,"", 11662,4,"",
-- legs
19133,1,"", 23070,3,"", 19165,3,"", 19683,3,"Tailoring", 21352,3,"", 21461,3,"", 22342,4,"", 17603,4,"PvP rank 12", 17625,4,"PvP rank 12",
-- feet
21600,1,"Contested with other casters", 19131,3,"Contested with other casters", 19897,3,"", 18735,3,"", 21349,4,"", 19684,4,"Tailoring", 17607,4,"PvP rank 12", 17618,4,"PvP rank 12",
-- neck
18814,1,"", 22943,3,"", 21608,3,"", 21504,3,"", 19426,4,"", 22403,4,"", 18691,4,"", 23125,4,"",
-- rings
21709,1,"Contested with other casters", 23031,1,"Contested with other casters", 21210,3,"", 21190,3,"", 19434,3,"", 19403,3,"", 19147,4,"", 22339,4,"",
-- trinkets
19379,1,"", 23046,1,"", 23207,1,"Against Undead", 18820,3,"", 19950,3,"", 12930,4,"", 11832,4,"", 17064,4,"",
-- main hand
22988,1,"", 22803,3,"", 19360,3,"", 23451,3,"PvP rank 14", 23466,3,"PvP rank 14", 19347,4,"", 21466,4,"", 19903,4,"", 17070,4,"", 20070,4,"", 20214,4,"", 17105,4,"",
-- off hand
19309,1,"", 23049,3,"", 19366,3,"", 21597,3,"", 21471,3,"", 22937,4,"", 20582,4,"", 19891,4,"", 10796,4,"Shadow Wrath version",
-- two-hand
22799,1,"", 22800,3,"", 19356,3,"", 21273,3,"", 18873,3,"PvP rank 14", 18874,3,"PvP rank 14", 21452,3,"", 21128,3,"", 18609,4,"", 19355,4,"",
-- wand
21603,1,"", 22821,3,"", 22820,3,"", 19861,3,"", 13396,4,"", 13938,4,"", 22408,4,"", 20082,4,"",
})

G("rogue-dps", "ROGUE", "Rogue DPS", {
-- head
22478,1,"Tier 3", 21360,2,"", 22005,3,"", 16908,3,"", 16455,3,"PvP rank 13", 16561,3,"PvP rank 13",
-- shoulders
22479,1,"Tier 3", 21361,1,"", 22008,2,"", 16823,2,"", 21665,2,"",
-- back
21710,1,"Sword build", 23045,1,"Sword build", 21701,1,"Dagger build", 21406,2,"", 18541,2,"", 21187,2,"",
-- chest
21364,1,"", 22476,1,"Tier 3", 16905,2,"", 21680,3,"", 22009,3,"",
-- wrists
22483,1,"Tier 3, sword build", 21602,1,"Dagger build", 16911,1,"", 22004,2,"", 19587,3,"Warsong Gulch exalted", 19687,3,"Leatherworking",
-- hands
22481,1,"Tier 3", 21672,2,"", 18823,2,"", 22006,2,"", 16826,3,"", 16454,3,"PvP rank 12", 16560,3,"PvP rank 12",
-- waist
22482,1,"Tier 3, sword build", 21586,1,"Dagger build", 16910,2,"", 16827,3,"", 20216,3,"", 22002,4,"",
-- legs
22477,1,"Tier 3", 23071,2,"", 21362,2,"", 16456,2,"PvP rank 12", 16564,2,"PvP rank 12", 16909,3,"",
-- feet
22480,1,"Tier 3", 21359,2,"", 22003,3,"", 19381,3,"", 21493,3,"",
-- neck
19377,1,"", 18404,2,"", 21664,3,"", 19856,3,"", 21809,3,"",
-- rings
23060,1,"Tier 3", 23038,1,"", 17063,2,"", 22961,2,"", 21205,2,"", 19384,3,"", 19325,3,"Alterac Valley exalted",
-- trinkets
22954,1,"Contested with other melee", 23041,1,"", 23206,1,"Against Undead", 23570,2,"", 21180,2,"", 19406,2,"", 19954,3,"", 11815,3,"",
-- main hand
23054,1,"Sword build", 22802,1,"Dagger build", 12584,2,"PvP rank 14, sword build", 16345,2,"PvP rank 14, sword build", 21650,2,"Sword build", 19352,2,"Sword build", 21126,2,"Dagger build", 22804,2,"Dagger build", 23044,2,"Dagger build", 20577,3,"Sword build", 17075,3,"Sword build", 18832,3,"Sword build", 18838,3,"PvP rank 14, dagger build", 18840,3,"PvP rank 14, dagger build", 21244,3,"Dagger build",
-- off hand
23014,1,"", 23577,1,"Sword skill", 21126,1,"Dagger build", 19351,2,"", 19019,2,"", 23044,2,"Dagger build", 22804,2,"Dagger build", 21244,2,"Dagger build", 22806,3,"", 23456,3,"PvP rank 14", 23467,3,"PvP rank 14", 19352,3,"", 18838,3,"PvP rank 14, dagger build", 18840,3,"PvP rank 14, dagger build",
-- ranged
22812,1,"", 21616,1,"", 22811,1,"", 21459,1,"", 17069,1,"", 23557,1,"", 19368,2,"", 2100,2,"", 22347,3,"", 12651,4,"Extra hit", 18323,4,"Extra hit",
})

G("shaman-elemental", "SHAMAN", "Elemental Shaman DPS", {
-- head
19375,1,"", 23035,2,"", 22267,3,"", 21372,4,"Stormcaller set bonus", 22097,4,"", 18727,4,"", 16947,4,"Tier 2", 19886,4,"", 18807,4,"",
-- shoulders
23664,1,"", 22983,2,"Contested with other casters", 18829,3,"", 19370,4,"", 21684,4,"", 21376,4,"Stormcaller set bonus", 23260,4,"PvP rank 10", 18681,4,"", 13013,4,"", 18494,4,"",
-- back
23050,1,"Contested with other casters", 22731,3,"", 19857,3,"", 19378,4,"", 23017,4,"", 17078,4,"", 20697,4,"", 18350,4,"", 18496,4,"", 19121,4,"",
-- chest
21838,1,"", 19682,1,"Tailoring; Bloodvine set bonus", 23220,1,"", 20635,3,"", 19828,3,"", 21374,3,"Stormcaller set bonus", 19145,4,"", 16950,4,"Tier 2", 12624,4,"Blacksmithing", 18385,4,"", 18373,4,"", 23085,4,"Undead Cleansing set bonus",
-- wrists
21186,1,"Cenarion Circle revered", 19374,2,"Contested with other casters", 23021,3,"", 21611,3,"", 20626,4,"", 21464,4,"", 18497,4,"", 18458,4,"", 22095,4,"", 16840,4,"Tier 1", 23091,4,"Undead Cleansing set bonus",
-- hands
21585,1,"", 21689,4,"", 19929,4,"", 21624,4,"", 20618,4,"", 13253,4,"", 16948,4,"Tier 2", 16839,4,"Tier 1", 2564,4,"", 13344,4,"", 23084,4,"Undead Cleansing set bonus",
-- waist
22730,1,"", 19400,4,"", 19136,4,"", 23663,4,"", 19388,4,"", 18676,4,"", 11662,4,"", 18721,4,"", 19393,4,"",
-- legs
23070,1,"", 23665,3,"", 21461,3,"", 19683,3,"Tailoring; Bloodvine set bonus", 21668,4,"", 21375,4,"Stormcaller set bonus", 21698,4,"", 13170,4,"", 18378,4,"", 19401,4,"", 12965,4,"",
-- feet
21600,1,"", 20634,2,"", 19684,2,"Tailoring; Bloodvine set bonus", 19131,3,"", 19897,3,"", 21373,4,"Stormcaller set bonus", 11822,4,"", 22231,4,"", 13954,4,"",
-- neck
21608,1,"", 18814,2,"", 23057,2,"", 22943,3,"", 21504,3,"", 19426,4,"", 19923,4,"", 17109,4,"", 18289,4,"", 22403,4,"", 12103,4,"",
-- rings
21709,1,"Contested with other casters", 23031,1,"Contested with other casters", 23025,2,"", 19403,3,"", 21190,3,"", 21836,4,"", 22721,4,"", 19893,4,"", 22339,4,"", 22433,4,"",
-- trinkets
19344,1,"", 23207,1,"Against Undead", 23046,1,"", 19379,1,"", 18820,4,"", 19950,4,"", 12930,4,"", 18471,4,"", 13968,4,"", 22268,4,"", 20503,4,"",
-- two-hand
22800,1,"", 22799,2,"", 21273,4,"", 19356,4,"", 21452,4,"", 18534,4,"",
-- main hand
22988,1,"", 19360,2,"", 22803,2,"", 23466,3,"PvP rank 14", 19347,4,"", 17070,4,"", 17105,4,"", 20214,4,"", 13964,4,"", 18321,4,"",
-- off hand
23049,1,"Contested with other casters", 21597,3,"", 19891,4,"", 19315,4,"", 22329,4,"", 19142,4,"", 22336,4,"", 22253,4,"", 11904,4,"", 17718,4,"",
-- relic
23199,1,"", 22345,4,"", 22396,4,"", 22395,4,"",
})

G("shaman-enhancement", "SHAMAN", "Enhancement Shaman DPS", {
-- head
18817,1,"", 19945,2,"", 21455,2,"", 19875,4,"", 16578,4,"PvP rank 13", 20134,4,"", 13359,4,"", 12587,4,"", 18421,4,"",
-- shoulders
21665,1,"", 21699,2,"", 21474,2,"", 16580,4,"PvP rank 13", 15051,4,"Leatherworking; Black Dragonscale set bonus", 12927,4,"", 20203,4,"", 19373,4,"", 12082,4,"",
-- back
23045,1,"Contested with other melee", 21710,2,"", 19436,4,"", 21701,4,"", 18541,4,"", 19398,4,"", 22712,4,"", 13340,4,"", 22337,4,"", 11626,4,"",
-- chest
23226,1,"", 22191,2,"Blacksmithing", 11726,2,"", 21374,4,"", 21680,4,"", 19904,4,"", 15050,4,"Leatherworking; Black Dragonscale set bonus", 14637,4,"", 16577,4,"PvP rank 13",
-- wrists
21602,1,"", 18812,2,"", 19146,2,"", 20684,4,"Of Striking version", 18375,4,"", 12966,4,"", 13135,4,"", 13211,4,"",
-- hands
21672,1,"Contested with other melee", 21605,2,"", 21599,2,"", 19157,4,"Leatherworking", 16574,4,"PvP rank 12", 18544,4,"", 19869,4,"", 15063,4,"Leatherworking; Devilsaur set bonus", 20257,4,"", 13963,4,"",
-- waist
21586,1,"Contested with other melee", 19380,4,"", 21463,4,"", 20216,4,"", 13252,4,"", 14614,4,"", 18393,4,"",
-- legs
23071,1,"Contested with other melee", 21651,2,"", 20627,4,"", 20668,4,"Of Striking version", 15052,4,"Leatherworking; Black Dragonscale set bonus", 15062,4,"Leatherworking; Devilsaur set bonus", 16579,4,"PvP rank 12", 15065,4,"Leatherworking",
-- feet
19381,1,"", 21493,1,"", 16984,4,"Leatherworking; Black Dragonscale set bonus", 21645,4,"", 14616,4,"", 19144,4,"", 13967,4,"Extra hit",
-- neck
23053,1,"Contested with other melee", 21664,2,"", 19856,2,"", 18404,2,"", 21809,4,"", 21505,4,"", 19491,4,"", 15411,4,"", 11933,4,"", 17044,4,"",
-- rings
23038,1,"Contested with other melee", 21677,1,"", 18821,2,"", 19325,2,"Alterac Valley exalted", 19384,2,"", 21205,2,"", 17063,2,"", 19432,2,"", 19925,4,"Set bonus with Seal of Jin", 19898,4,"Set bonus with Band of Jin", 18500,4,"", 17713,4,"", 13098,4,"", 18522,4,"",
-- trinkets
23041,1,"Contested with other melee", 22954,1,"Contested with other melee", 19406,2,"", 11815,2,"", 21670,4,"", 21180,4,"", 23570,4,"", 13965,4,"", 19120,4,"",
-- two-hand
22798,1,"", 21134,1,"", 18831,2,"PvP rank 14", 22815,2,"", 17182,2,"", 19169,2,"Blacksmithing; spell damage debuff helps casters", 17104,4,"", 19357,4,"", 19353,4,"", 19323,4,"", 18538,4,"",
-- relic
22395,1,"", 22396,4,"", 22345,4,"",
})

G("shaman-resto", "SHAMAN", "Restoration Shaman Healer", {
-- head
22466,1,"Tier 3 build: 4 Tier 3 + 3 Tier 2", 21372,1,"AQ build: 5 Stormcaller + 3 Tier 2", 16842,1,"Tier 1 build: all 8 pieces", 19132,2,"", 21615,2,"", 20628,2,"", 21669,3,"", 22720,3,"", 18870,3,"", 16947,4,"Tier 2",
-- shoulders
22467,1,"Tier 3 build: 4 Tier 3 + 3 Tier 2", 21376,1,"AQ build: 5 Stormcaller + 3 Tier 2", 16844,1,"Tier 1 build: all 8 pieces", 18810,2,"", 21694,2,"", 23664,3,"", 15061,3,"Leatherworking", 22234,4,"", 14548,4,"",
-- back
21583,1,"", 22960,1,"", 19430,2,"", 18510,2,"Tribal Leatherworking", 18208,2,"", 19870,3,"", 13386,3,"Healing version", 18389,3,"", 19526,3,"Warsong Gulch honored",
-- chest
22464,1,"Tier 3 build: 4 Tier 3 + 3 Tier 2", 21374,1,"AQ build: 5 Stormcaller + 3 Tier 2", 16841,1,"Tier 1 build: all 8 pieces", 21663,2,"", 13346,2,"", 15047,2,"Leatherworking", 18373,4,"",
-- wrists
16943,1,"Tier 2; part of the Tier 3 and AQ builds", 16840,1,"Tier 1 build: all 8 pieces", 21604,2,"", 22471,3,"Tier 3", 13969,3,"", 19595,3,"Warsong Gulch exalted", 18525,3,"", 13208,4,"", 18497,4,"",
-- hands
16948,1,"Tier 2; part of the Tier 3 and AQ builds", 16839,1,"Tier 1 build: all 8 pieces", 22469,2,"Tier 3", 21617,2,"", 18527,2,"", 21462,2,"", 21619,2,"", 12554,2,"", 18309,4,"",
-- waist
21582,1,"Tier 3 build", 16944,1,"Tier 2; part of the AQ build", 16838,1,"Tier 1 build: all 8 pieces", 22470,2,"Tier 3", 19162,2,"Leatherworking", 21609,2,"", 19400,3,"", 18327,3,"", 18391,3,"",
-- legs
22465,1,"Tier 3 build: 4 Tier 3 + 3 Tier 2", 21375,1,"AQ build: 5 Stormcaller + 3 Tier 2", 16843,1,"Tier 1 build: all 8 pieces", 19385,2,"", 18875,2,"", 18386,3,"", 18682,3,"", 11841,3,"", 19899,3,"", 16946,4,"Tier 2",
-- feet
16949,1,"Tier 2; part of the Tier 3 build", 21373,1,"AQ build: 5 Stormcaller + 3 Tier 2", 16837,1,"Tier 1 build: all 8 pieces", 19437,2,"", 21810,3,"", 19131,3,"", 19897,3,"", 13954,3,"", 22468,4,"Tier 3", 22247,4,"",
-- neck
21712,1,"", 21507,2,"", 23036,2,"", 19885,2,"", 18723,3,"", 17109,4,"", 22327,4,"",
-- rings
21620,1,"", 23065,1,"Tier 3", 19382,1,"", 22939,1,"", 19140,2,"", 19863,3,"", 19920,3,"", 13178,3,"", 16058,3,"", 22334,3,"", 19397,3,"",
-- trinkets
23047,1,"", 19395,1,"", 20636,2,"", 19344,2,"", 19950,2,"", 21625,2,"", 18471,3,"", 12930,3,"", 22268,3,"", 11819,4,"", 11832,4,"", 20503,4,"",
-- main hand
23056,1,"", 21839,2,"", 22942,2,"", 23464,2,"PvP rank 14", 19360,3,"", 19347,3,"", 19890,3,"", 17105,4,"", 11923,4,"", 22315,4,"", 18321,4,"",
-- off hand
22819,1,"", 23048,2,"", 21666,2,"", 23029,2,"", 19312,2,"Alterac Valley exalted", 21610,3,"", 23075,3,"", 19348,3,"", 22319,4,"", 10796,4,"Healing version", 18523,4,"", 11928,4,"",
-- two-hand
22801,1,"", 21275,2,"", 20581,4,"", 22406,4,"", 11932,4,"", 19909,4,"", 22394,4,"",
-- relic
22396,1,"", 23200,2,"", 23005,4,"", 22345,4,"",
})

G("warlock-dps", "WARLOCK", "Warlock DPS", {
-- head
22506,1,"Tier 3", 21337,2,"", 19375,2,"", 23035,3,"", 22267,3,"", 19886,3,"", 19999,3,"Engineering", 17578,3,"", 17591,3,"", 22074,3,"", 23255,3,"", 23310,3,"",
-- neck
23057,1,"", 21608,1,"", 18814,2,"", 22943,3,"Spell penetration", 22403,3,"", 21504,3,"",
-- shoulders
22507,1,"Tier 3", 22983,2,"", 21335,2,"Spell penetration", 19370,2,"", 17580,2,"", 17590,2,"", 23311,3,"PvP set bonus", 23256,3,"PvP set bonus", 16932,4,"", 19849,4,"",
-- back
23050,1,"", 22731,2,"", 19857,2,"", 19378,3,"", 23017,3,"Spell penetration", 22711,4,"", 20697,4,"", 17078,4,"",
-- chest
22504,1,"Tier 3", 19682,2,"Tailoring", 23220,2,"", 21838,2,"", 21334,3,"Spell penetration", 19145,3,"", 21499,3,"", 20635,3,"", 16931,3,"", 14153,4,"", 17581,4,"", 17592,4,"", 20033,4,"",
-- wrists
19374,1,"", 21186,2,"", 23021,2,"", 21611,3,"", 22511,3,"Tier 3", 21464,3,"Spell penetration", 19848,3,"", 20690,4,"", 16934,4,"",
-- hands
21585,1,"", 22509,2,"Tier 3", 19407,2,"", 19929,3,"", 20618,3,"", 22077,3,"", 16928,3,"", 17584,3,"", 17588,3,"", 13253,4,"", 14146,4,"Tailoring", 16805,4,"",
-- waist
22730,1,"", 22510,2,"Tier 3", 19388,2,"", 19136,3,"", 19400,4,"", 16933,4,"", 22716,4,"", 11662,4,"", 20047,4,"", 20163,4,"",
-- legs
23070,1,"", 22505,2,"Spell penetration", 21461,2,"", 21336,2,"", 19683,3,"Tailoring", 19133,3,"", 17579,3,"", 17593,3,"",
-- feet
22508,1,"Tier 3", 19684,2,"Tailoring", 21600,3,"", 19131,3,"", 21338,3,"",
-- rings
21709,1,"", 23031,1,"", 23025,2,"", 19403,2,"", 21417,2,"", 20632,3,"", 19434,3,"", 21483,3,"", 19147,3,"", 22339,3,"", 19893,3,"Zanzil set bonus", 22721,3,"", 21563,4,"Spell penetration", 19905,4,"Zanzil set bonus",
-- trinkets
23207,1,"Against Undead and Demons", 23046,1,"", 19379,1,"", 18820,1,"", 21473,2,"", 19812,3,"Against Undead and Demons", 12930,4,"", 22268,3,"", 13968,3,"", 18467,4,"", 19957,4,"", 19931,4,"", 19337,4,"Buffs your demon before the pull",
-- main hand
22807,1,"Pair with Sapphiron's Left Eye", 22803,2,"", 23466,2,"", 21622,2,"", 17103,3,"", 17070,3,"", 19347,3,"", 19864,4,"",
-- off hand
23049,1,"", 21597,2,"Close to the Left Eye", 19891,4,"", 22329,4,"", 19366,4,"", 21471,4,"", 23452,4,"", 23468,4,"",
-- two-hand
22630,1,"Raid spell crit aura", 22800,2,"", 22799,2,"Spell penetration", 21273,2,"", 19356,3,"", 21452,3,"", 19355,4,"", 20069,4,"", 18842,4,"", 19884,4,"", 17113,4,"",
-- wand
22820,1,"Spell hit", 22821,2,"", 21603,2,"", 19861,2,"", 13396,3,"", 13938,4,"",
})

G("warrior-dps", "WARRIOR", "Warrior DPS", {
-- head
12640,1,"Blacksmithing", 19372,2,"", 21329,2,"", 21455,2,"", 18817,2,"", 16478,2,"PvP rank 13", 16542,2,"PvP rank 13", 19945,2,"", 23314,3,"PvP rank 10", 23244,3,"PvP rank 10",
-- neck
23053,1,"", 21664,2,"", 19856,2,"", 18404,2,"", 21809,3,"",
-- shoulders
21330,1,"", 21665,1,"", 16480,2,"PvP rank 13", 16544,2,"PvP rank 13", 19394,2,"", 23315,3,"PvP rank 10", 23243,3,"PvP rank 10",
-- back
23045,1,"", 21710,2,"", 19436,2,"", 21701,2,"", 21394,2,"", 18541,2,"",
-- chest
23000,1,"", 23226,1,"", 21814,2,"", 21331,2,"", 21680,2,"", 11726,3,"",
-- wrists
22936,1,"", 21618,1,"", 21602,2,"", 21457,2,"", 21184,3,"",
-- hands
21581,1,"", 14551,1,"Weapon skill", 21672,2,"", 22714,3,"",
-- waist
23219,1,"", 19137,1,"", 21586,2,"", 21692,2,"", 19823,3,"",
-- legs
23068,1,"", 23071,2,"", 21332,3,"", 22385,3,"Blacksmithing", 16479,3,"PvP rank 12", 16543,3,"PvP rank 12", 21651,3,"",
-- feet
19387,1,"", 21493,2,"Once you are hit capped", 21688,2,"", 16483,2,"PvP rank 12", 16545,2,"PvP rank 12", 21490,2,"",
-- rings
23038,1,"Standout pick", 18821,1,"", 21677,1,"", 19432,1,"", 19384,2,"", 19325,2,"Alterac Valley exalted", 21182,2,"", 21393,2,"", 21205,2,"Brood of Nozdormu exalted", 17063,4,"Extra hit",
-- trinkets
22954,1,"Standout pick", 23206,1,"Against Undead", 23041,1,"", 20130,2,"Fights longer than 40 seconds", 23570,2,"", 21180,3,"", 19406,3,"", 11815,3,"", 21670,4,"Situational", 21647,4,"Situational",
-- main hand
23054,1,"", 23577,1,"Sword skill", 22816,1,"", 22808,2,"", 17112,2,"", 23221,2,"", 23014,2,"", 18828,2,"PvP rank 14", 21242,2,"", 19363,2,"", 12584,3,"PvP rank 14", 19352,3,"", 21650,3,"", 17068,3,"",
-- off hand
23456,3,"PvP rank 14", 19351,3,"Sword skill", 21837,3,"Mace skill", 18832,3,"", 19362,3,"", 19921,3,"Axe skill; Tiger or Strength suffix", 21392,3,"",
-- ranged
22812,1,"", 22811,1,"", 23557,1,"", 21459,2,"", 17069,2,"", 19853,2,"", 19107,2,"", 17072,2,"", 22656,2,"",
})

G("warrior-protection", "WARRIOR", "Warrior Tank", {
-- head
21329,1,"", 22418,1,"Tier 3; top mitigation pick", 16478,2,"PvP rank 13", 16542,2,"PvP rank 13", 19372,2,"", 21460,3,"",
-- neck
23023,1,"", 23053,1,"Contested with DPS", 22732,1,"Top mitigation pick", 21700,2,"", 21506,2,"", 19491,2,"", 18404,4,"If below the hit cap",
-- shoulders
21330,1,"", 21639,1,"Top mitigation pick", 16480,2,"PvP rank 13", 16544,2,"PvP rank 13", 22419,2,"Tier 3", 19394,2,"",
-- back
21710,1,"", 19386,1,"Top mitigation pick", 22938,1,"Top mitigation pick", 21621,2,"Close behind the top pick", 23030,2,"", 21701,2,"", 21394,4,"If below the hit cap",
-- chest
21331,1,"", 22416,2,"Tier 3", 16477,2,"PvP rank 13", 16541,2,"PvP rank 13", 21814,2,"", 19822,3,"",
-- wrists
22423,1,"Tier 3", 21457,2,"", 16959,2,"", 21618,2,"", 19578,3,"Warsong Gulch exalted", 19824,3,"", 21602,4,"If below the hit cap",
-- hands
21581,1,"", 21674,1,"", 22421,1,"Tier 3; top mitigation pick", 14551,1,"Weapon skill", 18823,1,"Dagger skill", 16484,2,"PvP rank 12", 16548,2,"PvP rank 12",
-- waist
23219,1,"Contested with DPS", 21598,1,"Top mitigation pick", 22422,1,"Tier 3; top mitigation pick", 19137,2,"", 21692,2,"",
-- legs
21332,1,"", 22417,1,"Tier 3; top mitigation pick", 16479,2,"PvP rank 12", 16543,2,"PvP rank 12",
-- feet
22420,1,"Tier 3", 21333,2,"", 16483,2,"PvP rank 12", 16545,2,"PvP rank 12", 19387,2,"", 21688,4,"If below the hit cap",
-- rings
19384,1,"", 19432,1,"", 21596,1,"", 19376,1,"Top mitigation pick", 23059,3,"Mitigation", 23018,3,"Mitigation", 21601,3,"Mitigation", 21200,3,"Mitigation; Brood of Nozdormu exalted", 21205,4,"If below the hit cap; Brood of Nozdormu exalted", 17063,4,"If below the hit cap", 19325,4,"If below the hit cap",
-- trinkets
22954,1,"", 23206,1,"Against Undead", 21180,2,"", 19406,2,"", 23570,2,"", 20130,2,"", 11815,2,"", 19341,4,"Situational", 19947,4,"Situational",
-- main hand
23577,1,"", 19019,1,"", 22802,1,"Dagger build", 21126,1,"Dagger build", 23044,1,"Dagger build", 23014,2,"", 22806,2,"", 22804,2,"Dagger build", 21244,2,"Dagger build", 23456,3,"PvP rank 14", 23467,3,"PvP rank 14", 19865,3,"", 21520,3,"", 19351,3,"", 19168,3,"Blacksmithing", 21522,3,"Dagger build", 18838,3,"PvP rank 14", 18840,3,"PvP rank 14",
-- off hand
19352,3,"",
-- shield
23043,1,"", 18825,2,"PvP rank 14", 22818,2,"", 21269,3,"", 19349,3,"", 18168,4,"Engineering; situational",
-- ranged
21459,1,"", 22811,1,"", 22810,1,"", 19350,1,"", 19368,2,"", 20038,2,"", 20599,2,"", 17072,2,"", 17069,4,"If below the hit cap", 12651,4,"If below the hit cap", 18323,4,"If below the hit cap",
})

-- Auto spec follows the role Lootique already assumes for each class.
local defaultGuides = {
    DRUID = "druid-feral-combat", HUNTER = "hunter-dps", MAGE = "mage-dps", PALADIN = "paladin-holy",
    PRIEST = "priest-healing", ROGUE = "rogue-backstab", SHAMAN = "shaman-elemental", WARLOCK = "warlock-dps",
    WARRIOR = "warrior-dps",
}

-- Specs that follow another spec's guide. Rogues pick a build: Backstab (daggers) or Sinister Strike (swords, maces
-- and fist weapons). Picks the guide marks for the other build ("Dagger build", "Sword build") drop out, and the
-- build in a note goes (the view already says it). Arms follows the Fury guide; the Fury one-handers drop out
-- because Arms holds a two-hander (weapon setups are in SpecBrowser.lua).
-- skills: the one-handed weapon skills the spec fights with. Gear that only raises other weapon skills drops out.
local DERIVED_GUIDES = {
    ["warrior-arms"] = { base = "warrior-dps", skills = {} },
    ["rogue-backstab"] = { base = "rogue-dps", build = "dagger", other = "sword", skills = { dagger = true } },
    ["rogue-sinister-strike"] = { base = "rogue-dps", build = "sword", other = "dagger",
        skills = { sword = true, mace = true, fist = true } },
}

-- Armor that raises one-handed weapon skills (two-handed skills are separate in Classic), so it only helps a
-- spec fighting with those weapons: Edgemaster's does nothing for an Arms Warrior's two-hander, and the dagger
-- skill gloves and belt nothing for a Sinister Strike Rogue.
local WEAPON_SKILL_GEAR = {
    [14551] = { axe = true, dagger = true, sword = true }, -- Edgemaster's Handguards
    [18505] = { dagger = true }, -- Mugger's Belt
    [18823] = { dagger = true }, -- Aged Core Leather Gloves
}

local function HelpsSkills(itemID, rule)
    local skills = rule.skills and WEAPON_SKILL_GEAR[itemID]
    if not skills then return true end
    for skill in pairs(skills) do
        if rule.skills[skill] then return true end
    end
    return false
end

-- A note without its build part ("Tier 3, sword build" is "Tier 3" for swords), and false when the note is for
-- the other build. Guides write the build as "Sword build" or "Swords".
local function BuildNote(note, rule)
    if not note or not rule.build then return note, true end
    local separator = note:find(";", 1, true) and ";" or ","
    local parts = {}
    for part in (note .. separator):gmatch("([^" .. separator .. "]*)" .. separator) do
        local word = part:match("^%s*(.-)%s*$")
        local lower = word:lower()
        local build = lower:match("^(%a+) build$") or lower:match("^(%a+)s$")
        if build == rule.other then return nil, false end
        if build ~= rule.build and word ~= "" then parts[#parts + 1] = word end
    end
    if #parts == 0 then return nil, true end
    -- A part that was lower case after a separator starts the note now.
    parts[1] = parts[1]:gsub("^%l", string.upper)
    return table.concat(parts, separator .. " "), true
end

local function DeriveGuide(base, key)
    local rule = DERIVED_GUIDES[key]
    local guide = { key = key, classToken = base.classToken, label = base.label, items = {},
        capTrinkets = base.capTrinkets }
    for itemID, pick in pairs(base.items) do
        local note, keep = BuildNote(pick.note, rule)
        if keep and HelpsSkills(itemID, rule) then
            guide.items[itemID] = { guide = guide, rank = pick.rank, note = note, order = pick.order, pinned = pick.pinned }
        end
    end
    return guide
end

for key, rule in pairs(DERIVED_GUIDES) do guides[key] = DeriveGuide(guides[rule.base], key) end

-- Stages ------------------------------------------------------------------------------------------
-- The guides above are for Naxxramas. By Class & Spec can pick an earlier stage (BisStages.lua): badges, picks,
-- the tooltip rank line and the upgrade arrow then follow that stage's guide for the spec.
local STAGE_ORDER = { "pre", "mc", "bwl", "aq", "naxx" }
local STAGE_INDEX = { pre = 1, mc = 2, bwl = 3, aq = 4, naxx = 5 }
-- The stage each raid's gear belongs to. Other catalogs (dungeons, quests, crafting, PvP...) fit every stage.
local RAID_STAGES = {
    MoltenCore = 2, Onyxia = 2, WorldBosses = 2, BlackwingLair = 3, ["Zul'Gurub"] = 3,
    TheRuinsofAhnQiraj = 4, TheTempleofAhnQiraj = 4, Naxxramas = 5,
}
local stageGuides = {}

function addon.GetBisStage()
    local preferences = addon.GetPreferences and addon.GetPreferences()
    local stage = preferences and preferences.bisStage
    return STAGE_INDEX[stage] and stage or "naxx"
end

function addon.GetBisStageInfo(stageKey)
    for _, stage in ipairs(addon.bisStages or empty) do
        if stage.key == stageKey then return stage end
    end
end

-- Reads one stage guide the first time it is needed. False marks a spec the stage has no guide for.
local StageGuide
StageGuide = function(stage, guideKey)
    local cache = stageGuides[stage]
    if not cache then
        cache = {}
        stageGuides[stage] = cache
    end
    local guide = cache[guideKey]
    if guide == nil and DERIVED_GUIDES[guideKey] then
        local base = StageGuide(stage, DERIVED_GUIDES[guideKey].base)
        guide = base and DeriveGuide(base, guideKey) or false
        cache[guideKey] = guide
    elseif guide == nil then
        guide = false
        local naxx = guides[guideKey]
        local text, notes = nil, nil
        if addon.GetStageGuideText then text, notes = addon.GetStageGuideText(stage, guideKey) end
        if naxx and text then
            local list, rank = {}, 0
            for group in (text .. ";"):gmatch("([^;]*);") do
                rank = rank + 1
                for token in group:gmatch("[^,]+") do
                    local itemID, note = token:match("^(%d+)~?(%d*)$")
                    if itemID and rank <= #RANK_TAGS then
                        list[#list + 1] = tonumber(itemID)
                        list[#list + 1] = rank
                        list[#list + 1] = note ~= "" and notes[tonumber(note)] or ""
                    end
                end
            end
            guide = BuildGuide(guideKey, naxx.classToken, naxx.label, list, STAGE_INDEX[stage])
        end
        cache[guideKey] = guide
    end
    return guide or nil
end

-- Raid gear from a later stage than the picked one. Guide picks are never left out this way: the guide decides.
function addon.IsBeyondStage(item)
    local stage = STAGE_INDEX[addon.GetBisStage()]
    if stage == #STAGE_ORDER or not item or item.category ~= "Raids" then return false end
    local needed = RAID_STAGES[item.catalogKey]
    return needed ~= nil and needed > stage
end

-- stage: the picked stage when nil.
local function GuideFor(classToken, guideKey, stage)
    if not (guideKey and guides[guideKey] and guides[guideKey].classToken == classToken) then
        guideKey = defaultGuides[classToken]
    end
    local naxx = guideKey and guides[guideKey]
    if not naxx then return nil end
    -- A spec with no guide for the picked stage uses the next stage's guide (Protection Paladins have no
    -- pre-raid guide, so they get the Molten Core one).
    local index = STAGE_INDEX[stage or addon.GetBisStage()]
    for step = index, #STAGE_ORDER - 1 do
        local guide = StageGuide(STAGE_ORDER[step], guideKey)
        if guide then return guide end
    end
    return naxx
end

-- Ranked weapons ----------------------------------------------------------------------------------
-- Some specs rank weapons on a list instead of their guides. Arms Warriors, Retribution Paladins and Enhancement
-- Shamans rank two-handers the way two-hander lists online do: the weapon's damage per second times its top-end
-- hit counts most, its stats and effects less. Fury Warriors and Rogues rank one-handers for each hand apart: the
-- main hand wants slow weapons with a high top end (abilities hit with it), the off hand fast ones (it only
-- swings). Hunters swing a melee weapon only for its stats, so their melee weapons rank on stats alone,
-- two-handers and one-handers apart. Each stage ranks the weapons it has: the best one a class can hold is BiS,
-- and the others get Great, Good or Okay by how close they come to it.
-- Generated by tools/weapon_ranks.py from the weapons' Era stats (tools/era_stats.txt).
-- Two-handers: item, weapon type (item subclass), first stage it can be had in (1 pre-raid ... 5 Naxxramas),
-- score and note, best first.
-- BEGIN TWO-HANDERS (tools/weapon_ranks.py)
local TWO_HANDERS = {
    { 22798, 5, 5, 43.4, "" }, -- Might of Menethil
    { 22691, 8, 5, 36.7, "" }, -- Corrupted Ashbringer
    { 21134, 1, 4, 33.7, "" }, -- Dark Edge of Insanity
    { 23039, 6, 5, 33.3, "" }, -- The Eye of Nerub
    { 22815, 1, 5, 32.1, "" }, -- Severance
    { 17182, 5, 2, 31.5, "" }, -- Sulfuras, Hand of Ragnaros
    { 22813, 8, 5, 31.4, "" }, -- Claymore of Unholy Might
    { 19364, 8, 3, 30.3, "" }, -- Ashkandi, Greatsword of the Brotherhood
    { 18830, 1, 2, 29.1, "PvP rank 14" }, -- Grand Marshal's Sunderer
    { 18831, 1, 2, 29.1, "PvP rank 14" }, -- High Warlord's Battle Axe
    { 18867, 5, 2, 29.1, "PvP rank 14" }, -- Grand Marshal's Battle Hammer
    { 18868, 5, 2, 29.1, "PvP rank 14" }, -- High Warlord's Pulverizer
    { 18869, 6, 2, 29.1, "PvP rank 14" }, -- Grand Marshal's Glaive
    { 18871, 6, 2, 29.1, "PvP rank 14" }, -- High Warlord's Pig Sticker
    { 18876, 8, 2, 29.1, "PvP rank 14" }, -- Grand Marshal's Claymore
    { 18877, 8, 2, 29.1, "PvP rank 14" }, -- High Warlord's Greatsword
    { 21679, 8, 4, 28.0, "" }, -- Kalimdor's Revenge
    { 21635, 6, 4, 26.7, "" }, -- Barb of the Sand Reaver
    { 17076, 8, 2, 25.5, "" }, -- Bonereaver's Edge
    { 19353, 1, 3, 23.9, "" }, -- Drake Talon Cleaver
    { 17104, 1, 2, 23.6, "" }, -- Spinal Reaper
    { 19357, 5, 3, 23.6, "" }, -- Herald of Woe
    { 19334, 8, 3, 22.5, "" }, -- The Untamed Blade
    { 21856, 1, 4, 22.0, "" }, -- Neretzek, The Blood Drinker
    { 19358, 5, 3, 21.2, "" }, -- Draconic Maul
    { 19854, 8, 3, 20.9, "" }, -- Zin'rokh, Destroyer of Worlds
    { 18822, 8, 2, 20.7, "Sword skill" }, -- Obsidian Edged Blade
    { 19323, 5, 1, 19.9, "Alterac Valley exalted" }, -- The Unstoppable Force
    { 19169, 1, 1, 19.6, "Blacksmithing; debuff helps casters" }, -- Nightfall
    { 17193, 5, 2, 19.1, "Blacksmithing" }, -- Sulfuron Hammer
    { 21492, 8, 4, 19.0, "" }, -- Manslayer of the Qiraji
    { 19354, 1, 3, 18.9, "" }, -- Draconic Avenger
    { 19874, 6, 3, 18.0, "" }, -- Halberd of Smiting
    { 19944, 10, 3, 17.9, "" }, -- Nat Pagle's Fish Terminator
    { 17073, 5, 2, 17.0, "" }, -- Earthshaker
    { 22348, 5, 4, 16.2, "" }, -- Doomulus Prime
    { 18542, 8, 2, 15.7, "" }, -- Typhoon
    { 12784, 1, 1, 15.3, "Blacksmithing" }, -- Arcanite Reaper
    { 19918, 5, 3, 14.6, "" }, -- Jeklik's Crusher
    { 19946, 6, 3, 14.3, "" }, -- Tigule's Harpoon
    { 12796, 5, 1, 14.0, "" }, -- Hammer of the Titans
    { 13372, 10, 1, 13.8, "" }, -- Slavedriver's Cane
    { 13348, 8, 1, 13.7, "" }, -- Demonshear
    { 18538, 1, 1, 13.7, "" }, -- Treant's Bane
    { 19106, 6, 1, 13.7, "" }, -- Ice Barbed Spear
    { 17074, 6, 2, 13.6, "" }, -- Shadowstrike
    { 20660, 6, 1, 13.5, "" }, -- Stonecutting Glaive
    { 20669, 8, 1, 13.5, "" }, -- Darkstone Claymore
    { 12583, 6, 1, 13.3, "" }, -- Blackhand Doomsaw
    { 18520, 8, 1, 13.2, "" }, -- Barbarous Blade
    { 19900, 1, 3, 13.1, "" }, -- Zulian Stone Axe
    { 13393, 5, 1, 12.9, "" }, -- Malown's Slam
    { 12969, 5, 1, 12.8, "" }, -- Seeping Willow
    { 22314, 6, 1, 12.7, "" }, -- Huntsman's Harpoon
    { 11931, 1, 1, 12.6, "" }, -- Dreadforge Retaliator
    { 18420, 5, 1, 12.4, "" }, -- Bonecrusher
    { 13163, 8, 1, 12.3, "" }, -- Relentless Scythe
    { 13285, 1, 1, 12.3, "" }, -- The Blackrock Slicer
    { 18725, 6, 1, 12.3, "" }, -- Peacemaker
    { 19167, 6, 1, 12.1, "" }, -- Blackfury
    { 13167, 5, 1, 11.9, "" }, -- Fist of Omokk
    { 13983, 1, 1, 11.8, "" }, -- Gravestone War Axe
    { 12790, 8, 1, 11.4, "" }, -- Arcanite Champion
    { 18759, 1, 1, 11.1, "" }, -- Malicious Axe
    { 18324, 1, 1, 11.0, "" }, -- Waveslicer
    { 15418, 5, 1, 10.8, "" }, -- Shimmering Platinum Warhammer
    { 12782, 8, 1, 10.4, "" }, -- Corruption
    { 2801, 8, 1, 10.0, "" }, -- Blade of Hanna
    { 13148, 6, 1, 9.7, "" }, -- Chillpike
    { 18481, 5, 1, 9.7, "" }, -- Skullcracking Mace
    { 11803, 5, 1, 9.6, "" }, -- Force of Magma
    { 11921, 5, 1, 9.1, "" }, -- Impervious Giant
    { 11816, 1, 1, 8.6, "" }, -- Angerforge's Battle Axe
    { 12776, 5, 1, 8.0, "" }, -- Enchanted Battlehammer
    { 14541, 8, 1, 7.1, "" }, -- Barovian Family Sword
    { 12000, 1, 1, 6.3, "" }, -- Limb Cleaver
}
-- END TWO-HANDERS
-- One-handers: item, weapon type, first stage, Warrior main hand and off hand scores, Rogue main hand and off hand
-- scores (0 where the class or hand can't hold it) and note, by item.
-- BEGIN ONE-HANDERS (tools/weapon_ranks.py)
local ONE_HANDERS = {
    { 2244, 7, 1, 27.27, 36.46, 27.10, 36.21, "" }, -- Krol Blade
    { 10837, 0, 1, 22.97, 36.30, 0.00, 0.00, "" }, -- Tooth of Eranikus
    { 11120, 4, 1, 23.13, 27.57, 22.88, 27.21, "" }, -- Belgrom's Hammer
    { 11684, 4, 1, 24.94, 41.97, 24.94, 41.97, "" }, -- Ironfoe
    { 11702, 0, 1, 21.80, 34.35, 0.00, 0.00, "" }, -- Grizzle's Skinner
    { 11743, 13, 1, 13.13, 38.07, 12.88, 37.71, "" }, -- Rockfist
    { 11805, 4, 1, 18.50, 37.11, 18.38, 36.93, "" }, -- Rubidium Hammer
    { 11964, 4, 1, 15.22, 37.29, 15.22, 37.29, "" }, -- Swiftstrike Cudgel
    { 12061, 7, 1, 21.47, 33.62, 21.47, 33.62, "" }, -- Blade of Reckoning
    { 12062, 15, 1, 0.00, 41.64, 13.86, 41.64, "Dagger skill" }, -- Skilled Fighting Blade
    { 12584, 7, 2, 35.19, 54.80, 35.19, 54.80, "PvP rank 14" }, -- Grand Marshal's Longsword
    { 12590, 15, 1, 0.00, 48.55, 19.10, 48.55, "" }, -- Felstriker
    { 12773, 0, 1, 16.64, 34.10, 0.00, 0.00, "" }, -- Ornate Thorium Handaxe
    { 12774, 0, 1, 19.66, 36.75, 0.00, 0.00, "" }, -- Dawn's Edge
    { 12783, 15, 1, 0.00, 45.08, 18.22, 44.93, "" }, -- Heartseeker
    { 12940, 7, 1, 27.36, 0.00, 27.26, 0.00, "" }, -- Dal'Rend's Sacred Charge
    { 13182, 7, 1, 19.66, 37.37, 19.48, 37.12, "" }, -- Phase Blade
    { 13204, 4, 1, 18.05, 41.59, 17.82, 41.27, "" }, -- Bashguuder
    { 13368, 15, 1, 0.00, 46.29, 15.41, 46.29, "" }, -- Bonescraper
    { 15705, 7, 1, 22.05, 30.11, 21.85, 29.82, "" }, -- Tidecrest Blade
    { 15706, 15, 1, 0.00, 37.85, 13.98, 37.99, "" }, -- Hunt Tracker Blade
    { 15806, 7, 1, 17.83, 42.62, 17.72, 42.46, "" }, -- Mirah's Song
    { 16345, 7, 2, 35.19, 54.80, 35.19, 54.80, "PvP rank 14" }, -- High Warlord's Blade
    { 17016, 0, 2, 24.17, 40.42, 0.00, 0.00, "" }, -- Dark Iron Destroyer
    { 17068, 0, 2, 34.85, 50.70, 0.00, 0.00, "" }, -- Deathbringer
    { 17075, 7, 2, 31.04, 51.41, 31.04, 51.41, "" }, -- Vis'kag the Bloodletter
    { 17112, 4, 2, 30.34, 43.46, 30.34, 43.46, "" }, -- Empyrean Demolisher
    { 18044, 4, 1, 24.11, 32.61, 24.17, 32.70, "" }, -- Hurley's Tankard
    { 18202, 13, 2, 0.00, 51.96, 0.00, 52.04, "" }, -- Eskhandar's Left Claw
    { 18203, 13, 2, 17.68, 0.00, 17.73, 0.00, "" }, -- Eskhandar's Right Claw
    { 18310, 7, 1, 21.34, 36.02, 21.41, 36.11, "" }, -- Fiendish Machete
    { 18347, 0, 1, 17.75, 37.66, 0.00, 0.00, "" }, -- Well Balanced Axe
    { 18376, 4, 1, 21.59, 39.68, 21.42, 39.43, "" }, -- Timeworn Mace
    { 18392, 15, 1, 0.00, 47.80, 0.00, 47.80, "Dagger skill" }, -- Distracting Dagger
    { 18462, 13, 1, 16.21, 37.90, 16.01, 37.62, "" }, -- Jagged Bone Fist
    { 18463, 7, 1, 21.32, 33.40, 21.32, 33.40, "" }, -- Ogre Pocket Knife
    { 18484, 7, 1, 23.26, 38.00, 23.26, 38.00, "" }, -- Cho'Rush's Blade
    { 18498, 0, 1, 17.84, 40.58, 0.00, 0.00, "" }, -- Hedgecutter
    { 18671, 4, 1, 23.99, 34.70, 23.86, 34.52, "" }, -- Baron Charr's Sceptre
    { 18683, 4, 1, 23.81, 36.95, 23.63, 36.70, "" }, -- Hammer of the Vesper
    { 18737, 0, 1, 17.59, 43.53, 0.00, 0.00, "" }, -- Bone Slicing Hatchet
    { 18805, 15, 2, 0.00, 56.04, 20.62, 56.04, "" }, -- Core Hound Tooth
    { 18816, 15, 2, 0.00, 60.55, 24.01, 60.55, "" }, -- Perdition's Blade
    { 18827, 0, 2, 35.19, 54.80, 0.00, 0.00, "PvP rank 14" }, -- Grand Marshal's Handaxe
    { 18828, 0, 2, 35.19, 54.80, 0.00, 0.00, "PvP rank 14" }, -- High Warlord's Cleaver
    { 18832, 7, 2, 29.61, 50.05, 29.50, 49.89, "" }, -- Brutality Blade
    { 18838, 15, 2, 0.00, 61.57, 26.22, 61.57, "PvP rank 14" }, -- Grand Marshal's Dirk
    { 18840, 15, 2, 0.00, 61.57, 26.22, 61.57, "PvP rank 14" }, -- High Warlord's Razor
    { 18843, 13, 2, 35.19, 0.00, 35.19, 0.00, "PvP rank 14" }, -- Grand Marshal's Right Hand Blade
    { 18844, 13, 2, 35.19, 0.00, 35.19, 0.00, "PvP rank 14" }, -- High Warlord's Right Claw
    { 18847, 13, 2, 0.00, 54.80, 0.00, 54.80, "PvP rank 14" }, -- Grand Marshal's Left Hand Blade
    { 18848, 13, 2, 0.00, 54.80, 0.00, 54.80, "PvP rank 14" }, -- High Warlord's Left Claw
    { 18865, 4, 2, 35.19, 54.80, 35.19, 54.80, "PvP rank 14" }, -- Grand Marshal's Punisher
    { 18866, 4, 2, 35.19, 54.80, 35.19, 54.80, "PvP rank 14" }, -- High Warlord's Bludgeon
    { 19019, 7, 3, 21.71, 44.65, 21.78, 44.73, "" }, -- Thunderfury, Blessed Blade of the Windseeker
    { 19099, 15, 1, 0.00, 44.54, 19.04, 44.71, "" }, -- Glacial Blade
    { 19100, 15, 1, 0.00, 44.54, 19.04, 44.71, "" }, -- Electrified Dagger
    { 19103, 0, 1, 26.87, 38.41, 0.00, 0.00, "" }, -- Frostbite
    { 19104, 4, 1, 26.87, 38.41, 26.50, 37.88, "" }, -- Stormstrike Hammer
    { 19335, 4, 3, 30.63, 50.57, 30.41, 50.24, "" }, -- Spineshatter
    { 19346, 15, 3, 0.00, 57.63, 23.37, 57.92, "" }, -- Dragonfang Blade
    { 19351, 7, 3, 27.49, 56.29, 27.49, 56.29, "Sword skill" }, -- Maladath, Runed Blade of the Black Flight
    { 19352, 7, 3, 33.13, 55.71, 32.96, 55.46, "" }, -- Chromatically Tempered Sword
    { 19362, 0, 3, 27.14, 50.77, 0.00, 0.00, "" }, -- Doom's Edge
    { 19363, 0, 3, 31.30, 61.86, 0.00, 0.00, "" }, -- Crul'shorukh, Edge of Chaos
    { 19365, 13, 3, 32.44, 0.00, 32.11, 0.00, "" }, -- Claw of the Black Drake
    { 19542, 15, 1, 0.00, 44.42, 18.02, 44.65, "" }, -- Scout's Blade
    { 19546, 15, 1, 0.00, 44.42, 18.02, 44.65, "" }, -- Sentinel's Blade
    { 19550, 7, 1, 26.28, 37.16, 25.96, 36.70, "" }, -- Legionnaire's Sword
    { 19554, 7, 1, 26.28, 37.16, 25.96, 36.70, "" }, -- Protector's Sword
    { 19859, 15, 3, 0.00, 52.56, 23.16, 52.56, "" }, -- Fang of the Faceless
    { 19865, 7, 3, 21.28, 0.00, 21.28, 0.00, "" }, -- Warblade of the Hakkari
    { 19866, 7, 3, 0.00, 51.62, 0.00, 51.62, "" }, -- Warblade of the Hakkari
    { 19896, 13, 3, 24.30, 0.00, 24.30, 0.00, "" }, -- Thekal's Grasp
    { 19901, 7, 3, 25.63, 41.48, 25.63, 41.48, "" }, -- Zulian Slicer
    { 19908, 4, 3, 25.59, 38.91, 25.59, 38.91, "Mace skill" }, -- Sceptre of Smiting
    { 19921, 0, 3, 23.92, 40.42, 0.00, 0.00, "Axe skill; Tiger or Strength suffix" }, -- Zulian Hacker
    { 19968, 7, 3, 19.57, 46.72, 19.40, 46.47, "" }, -- Fiery Retributer
    { 20577, 7, 2, 31.22, 48.49, 31.22, 48.49, "" }, -- Nightmare Blade
    { 20578, 15, 2, 0.00, 54.64, 22.24, 54.86, "" }, -- Emerald Dragonfang
    { 20580, 4, 2, 23.27, 54.05, 22.94, 53.58, "" }, -- Hammer of Bestial Fury
    { 20657, 15, 1, 0.00, 41.08, 18.99, 41.08, "" }, -- Crystal Tipped Stiletto
    { 20675, 0, 1, 24.41, 38.05, 0.00, 0.00, "" }, -- Soulrender
    { 20723, 0, 1, 24.23, 32.57, 0.00, 0.00, "" }, -- Brann's Trusty Pick
    { 21126, 15, 4, 0.00, 70.32, 26.18, 70.32, "Dagger skill" }, -- Death's Sting
    { 21242, 0, 4, 33.87, 57.65, 0.00, 0.00, "" }, -- Blessed Qiraji War Axe
    { 21244, 15, 4, 0.00, 66.34, 25.55, 66.34, "" }, -- Blessed Qiraji Pugio
    { 21268, 4, 4, 27.96, 60.68, 27.71, 60.32, "" }, -- Blessed Qiraji War Hammer
    { 21392, 0, 4, 25.19, 52.07, 0.00, 0.00, "" }, -- Sickle of Unyielding Strength
    { 21404, 15, 4, 0.00, 56.26, 23.55, 56.27, "" }, -- Dagger of Veiled Shadows
    { 21498, 15, 4, 0.00, 49.62, 21.68, 49.62, "" }, -- Qiraji Sacrificial Dagger
    { 21520, 7, 4, 27.28, 58.04, 27.07, 57.74, "" }, -- Ravencrest's Legacy
    { 21522, 15, 4, 0.00, 60.94, 23.02, 60.85, "" }, -- Shadowsong's Sorrow
    { 21650, 7, 4, 35.22, 54.18, 35.22, 54.18, "" }, -- Ancient Qiraji Ripper
    { 21673, 13, 4, 22.67, 0.00, 22.67, 0.00, "" }, -- Silithid Claw
    { 21715, 4, 4, 31.06, 50.75, 31.06, 50.75, "" }, -- Sand Polished Hammer
    { 21837, 4, 4, 22.94, 56.57, 22.94, 56.57, "Mace skill" }, -- Anubisath Warhammer
    { 22317, 13, 1, 15.99, 44.75, 16.01, 44.79, "" }, -- Lefty's Brass Knuckle
    { 22322, 4, 1, 16.95, 44.38, 16.95, 44.38, "" }, -- The Jaw Breaker
    { 22377, 15, 1, 0.00, 44.70, 19.19, 44.93, "" }, -- The Thunderwood Poker
    { 22378, 7, 1, 27.66, 37.61, 27.66, 37.61, "" }, -- Ravenholdt Slicer
    { 22384, 4, 1, 29.47, 43.35, 29.47, 43.35, "" }, -- Persuader
    { 22404, 13, 1, 24.49, 0.00, 24.49, 0.00, "" }, -- Willey's Back Scratcher
    { 22802, 15, 5, 0.00, 78.27, 29.59, 78.56, "" }, -- Kingsfall
    { 22804, 15, 5, 0.00, 69.85, 26.62, 69.85, "" }, -- Maexxna's Fang
    { 22806, 7, 5, 23.95, 67.60, 23.95, 67.60, "" }, -- Widow's Remorse
    { 22808, 4, 5, 37.16, 64.31, 37.16, 64.31, "" }, -- The Castigator
    { 22816, 0, 5, 36.41, 63.24, 0.00, 0.00, "" }, -- Hatchet of Sundered Bone
    { 23014, 7, 5, 25.35, 69.60, 25.35, 69.60, "" }, -- Iblis, Blade of the Fallen Seraph
    { 23044, 15, 5, 0.00, 71.60, 24.80, 71.74, "" }, -- Harbinger of Doom
    { 23054, 7, 5, 40.27, 69.33, 40.27, 69.33, "" }, -- Gressil, Dawn of Ruin
    { 23221, 4, 5, 37.65, 60.25, 37.65, 60.25, "" }, -- Misplaced Servo Arm
    { 23242, 13, 5, 0.00, 79.06, 0.00, 79.06, "" }, -- Claw of the Frost Wyrm
    { 23456, 7, 2, 24.25, 63.02, 24.25, 63.02, "PvP rank 14" }, -- Grand Marshal's Swiftblade
    { 23467, 7, 2, 24.25, 63.02, 24.25, 63.02, "PvP rank 14" }, -- High Warlord's Quickblade
    { 23577, 7, 5, 25.05, 78.54, 25.05, 78.54, "Sword skill" }, -- The Hungering Cold
}
-- END ONE-HANDERS
-- Hunter weapons: item, weapon type, first stage, score, note and hands, best first.
-- BEGIN HUNTER-WEAPONS (tools/weapon_ranks.py)
local HUNTER_WEAPONS = {
    { 23039, 6, 5, 114.7, "Ranged weapon skill", 2 }, -- The Eye of Nerub
    { 21635, 6, 4, 105.6, "", 2 }, -- Barb of the Sand Reaver
    { 22813, 8, 5, 100.0, "", 2 }, -- Claymore of Unholy Might
    { 18520, 8, 1, 90.0, "", 2 }, -- Barbarous Blade
    { 22802, 15, 5, 90.0, "", 1 }, -- Kingsfall
    { 19364, 8, 3, 89.3, "", 2 }, -- Ashkandi, Greatsword of the Brotherhood
    { 22314, 6, 1, 87.5, "", 2 }, -- Huntsman's Harpoon
    { 18725, 6, 1, 86.0, "", 2 }, -- Peacemaker
    { 19900, 1, 3, 80.6, "", 2 }, -- Zulian Stone Axe
    { 22691, 8, 5, 77.5, "", 2 }, -- Corrupted Ashbringer
    { 23014, 7, 5, 76.0, "", 1 }, -- Iblis, Blade of the Fallen Seraph
    { 19854, 8, 3, 74.8, "", 2 }, -- Zin'rokh, Destroyer of Worlds
    { 23242, 13, 5, 72.8, "", 1 }, -- Claw of the Frost Wyrm
    { 23044, 15, 5, 70.8, "", 1 }, -- Harbinger of Doom
    { 21244, 15, 4, 68.7, "", 1 }, -- Blessed Qiraji Pugio
    { 18715, 10, 2, 67.1, "", 2 }, -- Lok'delar, Stave of the Ancient Keepers
    { 22816, 0, 5, 66.0, "", 1 }, -- Hatchet of Sundered Bone
    { 12784, 1, 1, 63.3, "Blacksmithing", 2 }, -- Arcanite Reaper
    { 22815, 1, 5, 61.8, "", 2 }, -- Severance
    { 18538, 1, 1, 61.5, "", 2 }, -- Treant's Bane
    { 11931, 1, 1, 60.0, "", 2 }, -- Dreadforge Retaliator
    { 21673, 13, 4, 60.0, "", 1 }, -- Silithid Claw
    { 12584, 7, 2, 58.7, "PvP rank 14", 1 }, -- Grand Marshal's Longsword
    { 16345, 7, 2, 58.7, "PvP rank 14", 1 }, -- High Warlord's Blade
    { 18827, 0, 2, 58.7, "PvP rank 14", 1 }, -- Grand Marshal's Handaxe
    { 18828, 0, 2, 58.7, "PvP rank 14", 1 }, -- High Warlord's Cleaver
    { 18838, 15, 2, 58.7, "PvP rank 14", 1 }, -- Grand Marshal's Dirk
    { 18840, 15, 2, 58.7, "PvP rank 14", 1 }, -- High Warlord's Razor
    { 18843, 13, 2, 58.7, "PvP rank 14", 1 }, -- Grand Marshal's Right Hand Blade
    { 18844, 13, 2, 58.7, "PvP rank 14", 1 }, -- High Warlord's Right Claw
    { 18847, 13, 2, 58.7, "PvP rank 14", 1 }, -- Grand Marshal's Left Hand Blade
    { 18848, 13, 2, 58.7, "PvP rank 14", 1 }, -- High Warlord's Left Claw
    { 23456, 7, 2, 58.7, "PvP rank 14", 1 }, -- Grand Marshal's Swiftblade
    { 23467, 7, 2, 58.7, "PvP rank 14", 1 }, -- High Warlord's Quickblade
    { 19859, 15, 3, 58.0, "", 1 }, -- Fang of the Faceless
    { 19865, 7, 3, 58.0, "", 1 }, -- Warblade of the Hakkari
    { 21404, 15, 4, 57.5, "", 1 }, -- Dagger of Veiled Shadows
    { 22804, 15, 5, 56.8, "", 1 }, -- Maexxna's Fang
    { 19334, 8, 3, 56.6, "", 2 }, -- The Untamed Blade
    { 20669, 8, 1, 55.7, "", 2 }, -- Darkstone Claymore
    { 19106, 6, 1, 54.5, "", 2 }, -- Ice Barbed Spear
    { 18832, 7, 2, 52.5, "", 1 }, -- Brutality Blade
    { 21650, 7, 4, 51.1, "", 1 }, -- Ancient Qiraji Ripper
    { 18542, 8, 2, 51.0, "", 2 }, -- Typhoon
    { 18805, 15, 2, 50.9, "", 1 }, -- Core Hound Tooth
    { 21134, 1, 4, 50.0, "", 2 }, -- Dark Edge of Insanity
    { 21242, 0, 4, 47.9, "", 1 }, -- Blessed Qiraji War Axe
    { 19946, 6, 3, 42.0, "", 2 }, -- Tigule's Harpoon
    { 23054, 7, 5, 41.5, "", 1 }, -- Gressil, Dawn of Ruin
    { 19346, 15, 3, 41.3, "", 1 }, -- Dragonfang Blade
    { 19362, 0, 3, 40.7, "", 1 }, -- Doom's Edge
    { 19866, 7, 3, 40.0, "", 1 }, -- Warblade of the Hakkari
    { 21492, 8, 4, 39.5, "", 2 }, -- Manslayer of the Qiraji
    { 21126, 15, 4, 39.0, "Dagger skill", 1 }, -- Death's Sting
    { 19363, 0, 3, 37.3, "", 1 }, -- Crul'shorukh, Edge of Chaos
    { 19352, 7, 3, 35.7, "", 1 }, -- Chromatically Tempered Sword
    { 18830, 1, 2, 34.1, "PvP rank 14", 2 }, -- Grand Marshal's Sunderer
    { 18831, 1, 2, 34.1, "PvP rank 14", 2 }, -- High Warlord's Battle Axe
    { 18869, 6, 2, 34.1, "PvP rank 14", 2 }, -- Grand Marshal's Glaive
    { 18871, 6, 2, 34.1, "PvP rank 14", 2 }, -- High Warlord's Pig Sticker
    { 18876, 8, 2, 34.1, "PvP rank 14", 2 }, -- Grand Marshal's Claymore
    { 18877, 8, 2, 34.1, "PvP rank 14", 2 }, -- High Warlord's Greatsword
    { 17104, 1, 2, 34.0, "", 2 }, -- Spinal Reaper
    { 21522, 15, 4, 33.9, "", 1 }, -- Shadowsong's Sorrow
    { 22377, 15, 1, 33.1, "", 1 }, -- The Thunderwood Poker
    { 18737, 0, 1, 33.0, "", 1 }, -- Bone Slicing Hatchet
    { 19542, 15, 1, 33.0, "", 1 }, -- Scout's Blade
    { 19546, 15, 1, 33.0, "", 1 }, -- Sentinel's Blade
    { 20577, 7, 2, 32.9, "", 1 }, -- Nightmare Blade
    { 2801, 8, 1, 31.9, "", 2 }, -- Blade of Hanna
    { 17076, 8, 2, 31.6, "", 2 }, -- Bonereaver's Edge
    { 19167, 6, 1, 31.5, "", 2 }, -- Blackfury
    { 19896, 13, 3, 31.3, "", 1 }, -- Thekal's Grasp
    { 19365, 13, 3, 30.7, "", 1 }, -- Claw of the Black Drake
    { 2244, 7, 1, 30.5, "", 1 }, -- Krol Blade
    { 12774, 0, 1, 30.0, "", 1 }, -- Dawn's Edge
    { 12783, 15, 1, 30.0, "", 1 }, -- Heartseeker
    { 12940, 7, 1, 30.0, "", 1 }, -- Dal'Rend's Sacred Charge
    { 13368, 15, 1, 30.0, "", 1 }, -- Bonescraper
    { 18324, 1, 1, 30.0, "", 2 }, -- Waveslicer
    { 20578, 15, 2, 30.0, "", 1 }, -- Emerald Dragonfang
    { 20660, 6, 1, 30.0, "", 2 }, -- Stonecutting Glaive
    { 22317, 13, 1, 30.0, "", 1 }, -- Lefty's Brass Knuckle
    { 18759, 1, 1, 29.0, "", 2 }, -- Malicious Axe
    { 18484, 7, 1, 28.0, "", 1 }, -- Cho'Rush's Blade
    { 20675, 0, 1, 28.0, "", 1 }, -- Soulrender
    { 18347, 0, 1, 27.5, "", 1 }, -- Well Balanced Axe
    { 22378, 7, 1, 26.6, "", 1 }, -- Ravenholdt Slicer
    { 19099, 15, 1, 25.0, "", 1 }, -- Glacial Blade
    { 19100, 15, 1, 25.0, "", 1 }, -- Electrified Dagger
    { 20657, 15, 1, 24.5, "", 1 }, -- Crystal Tipped Stiletto
    { 21520, 7, 4, 23.9, "", 1 }, -- Ravencrest's Legacy
    { 15806, 7, 1, 22.5, "", 1 }, -- Mirah's Song
    { 12061, 7, 1, 22.0, "", 1 }, -- Blade of Reckoning
    { 22806, 7, 5, 21.7, "", 1 }, -- Widow's Remorse
    { 21498, 15, 4, 21.5, "", 1 }, -- Qiraji Sacrificial Dagger
    { 13163, 8, 1, 20.8, "", 2 }, -- Relentless Scythe
    { 10837, 0, 1, 20.0, "", 1 }, -- Tooth of Eranikus
    { 15706, 15, 1, 20.0, "", 1 }, -- Hunt Tracker Blade
    { 18463, 7, 1, 16.7, "", 1 }, -- Ogre Pocket Knife
    { 21392, 0, 4, 15.9, "", 1 }, -- Sickle of Unyielding Strength
    { 11702, 0, 1, 15.5, "", 1 }, -- Grizzle's Skinner
    { 19019, 7, 3, 13.3, "", 1 }, -- Thunderfury, Blessed Blade of the Windseeker
    { 18310, 7, 1, 12.5, "", 1 }, -- Fiendish Machete
    { 19901, 7, 3, 12.0, "", 1 }, -- Zulian Slicer
    { 22404, 13, 1, 11.2, "", 1 }, -- Willey's Back Scratcher
    { 18202, 13, 2, 10.0, "", 1 }, -- Eskhandar's Left Claw
    { 18203, 13, 2, 10.0, "", 1 }, -- Eskhandar's Right Claw
}
-- END HUNTER-WEAPONS
-- Best for PvP: per spec, the gear with the most Stamina plus the stats the spec uses, slot by slot
-- (tools/pvp_bis.py, with a few hand picks). PvE comes first: these never change a PvE rank or the order of
-- By Class & Spec. They only add the BiS-PvP stamp to gear the guide doesn't rank, or a note to gear it does.
-- BEGIN PVP-BIS (tools/pvp_bis.py)
local PVP_BIS = {
    ["druid-balance"] = "16830,19134,21353,21354,21355,21357,21689,21698,21709,22799,22988,23025,23049,23057",
    ["druid-feral-combat"] = "16451,16550,19381,19384,21205,21586,21602,21605,21665,22798,22808,23053,23071,23226",
    ["druid-resto"] = "21620,21712,22488,22489,22490,22491,22492,22493,22494,22495,22632,22939,23048,23056",
    ["hunter-dps"] = "19364,19384,21205,22436,22437,22438,22439,22440,22441,22442,22443,22812,23044,23053,23242",
    ["mage-dps"] = "21344,21585,22496,22498,22502,22503,22589,22807,22820,22983,23025,23049,23050,23057,23062,23070",
    ["paladin-holy"] = "21620,21712,22424,22425,22426,22427,22428,22429,22430,22431,22819,23056,23066",
    ["paladin-retribution"] = "17076,19372,19384,19387,20057,21581,21677,22798,22936,23000,23053,23068,23219",
    ["priest-healing"] = "21582,21583,21604,21620,21712,22512,22513,22514,22515,22516,22517,22801,22939,23009,23048,23056",
    ["priest-shadow"] = "19375,21351,21585,21600,21709,22730,22799,22820,22983,22988,23021,23025,23049,23050,23057,23070",
    ["rogue-backstab"] = "19384,21586,22476,22477,22478,22479,22480,22481,22483,22802,22810,23044,23053,23060",
    ["rogue-sinister-strike"] = "19384,21586,22476,22477,22478,22479,22480,22481,22483,22810,23053,23054,23060,23242",
    ["shaman-elemental"] = "16840,21372,21373,21374,21624,21709,22799,22988,23025,23049,23057,23663,23664,23665",
    ["shaman-enhancement"] = "16577,16578,18812,19144,19380,19384,19904,21599,21651,21677,21699,22798,23053",
    ["shaman-resto"] = "21620,21712,22464,22465,22466,22467,22468,22469,22470,22471,22801,22819,23056,23065",
    ["warlock-dps"] = "21585,22504,22505,22506,22507,22508,22510,22511,22630,22807,22820,23025,23049,23050,23057,23063",
    ["warrior-arms"] = "16478,16479,16480,16542,16543,16544,17076,19384,19387,21581,21677,22798,22810,22936,23000,23053,23219",
    ["warrior-dps"] = "16478,16479,16480,16542,16543,16544,19384,19387,21581,21677,22810,22936,23000,23053,23054,23219,23242",
}
-- END PVP-BIS
local TWO_HAND = "INVTYPE_2HWEAPON"
local ONE_HANDED = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true }
local MELEE_WEAPONS = { [TWO_HAND] = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true,
    INVTYPE_WEAPONOFFHAND = true }
-- shares: the part of the stage's best score each stamp needs (BiS, Great, Good, Okay). One-handers have shares
-- per hand: main hand weapons within 1% of the best are BiS too. Off hand scores are mostly damage per second, so
-- they sit closer together and the off hand's bands are narrower.
local WEAPON_LISTS = {
    twoHand = { entries = TWO_HANDERS, shares = { 1, 0.73, 0.58, 0.45 }, locations = { [TWO_HAND] = true } },
    oneHand = { entries = ONE_HANDERS, hands = { main = { 0.99, 0.85, 0.78, 0.70 }, off = { 0.95, 0.88, 0.80, 0.72 } },
        locations = ONE_HANDED },
    hunter = { entries = HUNTER_WEAPONS, shares = { 1, 0.70, 0.55, 0.40 }, locations = MELEE_WEAPONS },
}
local WEAPON_LIST_SPECS = { ["warrior-arms"] = "twoHand", ["paladin-retribution"] = "twoHand",
    ["shaman-enhancement"] = "twoHand", ["hunter-dps"] = "hunter", ["warrior-dps"] = "oneHand",
    ["rogue-backstab"] = "oneHand", ["rogue-sinister-strike"] = "oneHand" }
-- Where each class's main hand score sits in a one-hander entry (its off hand score follows).
local HAND_COLUMNS = { WARRIOR = 4, ROGUE = 6 }
local HANDS = { "main", "off" }

-- Hand-picked weapons (1.4.0): they lead their list in this order, whatever the scores say. BiS picks are
-- the only BiS in their list once one of them can be had at the stage; everything else stops at Great. Great picks
-- are at least Great and come first among the Great ones. A pick only counts from the stage it can be had in.
local GREATSWORDS = { 18830, 18831, 18867, 18868, 18869, 18871, 18876, 18877 } -- rank 14 two-handers
local TWO_HAND_PICKS = {
    BiS = { 22798 }, -- Might of Menethil
    -- Dark Edge of Insanity, the rank 14 two-handers, Severance, Corrupted Ashbringer.
    Great = { 21134, GREATSWORDS, 22815, 22691 },
}
-- One-handers, per guide and hand. Gressil, Kingsfall; Iblis, The Hungering Cold, Thunderfury, Kingsfall (Warriors)
-- and Death's Sting (Warriors and Backstab). Then Ancient Qiraji Ripper, Chromatically Tempered Sword, Misplaced Servo Arm,
-- Hatchet of Sundered Bone and Empyrean Demolisher; Claw of the Frost Wyrm, Widow's Remorse and Blessed Qiraji Pugio.
local HAND_PICKS = {
    ["warrior-dps"] = {
        main = { BiS = { 23054 }, Great = { 21650, 19352, 23221, 22816, 17112 } },
        -- The Hungering Cold is the top off hand for Warriors; daggers are fine (Kingsfall, Death's Sting).
        off = { BiS = { 23577, 23014, 19019, 22802, 21126 }, Great = { 23242, 22806, 21244 } },
    },
    ["rogue-sinister-strike"] = {
        main = { BiS = { 23054 }, Great = { 21650, 19352, 23221, 17112 } },
        -- As for Warriors, The Hungering Cold leads the off hand, then Iblis.
        off = { BiS = { 23577, 23014, 19019 }, Great = { 23242, 22806 } },
    },
    -- Death's Sting is the best off hand and the second best main hand; Kingsfall and the Pugio lead the off hand rest.
    ["rogue-backstab"] = {
        main = { BiS = { 22802, 21126 } },
        off = { BiS = { 21126 }, Great = { 22802, 21244 } },
    },
}
local RANK_OF_PICK = { BiS = 1, Great = 2 }

-- { [item] = { place, rank } } for a pick list, the first place 1. A nested list shares one place.
local pickPlaces = {}
local function PickPlaces(picks)
    if not picks then return empty end
    local places = pickPlaces[picks]
    if places then return places end
    places = {}
    local place = 0
    for _, tag in ipairs(RANK_TAGS) do
        for _, entry in ipairs(picks[tag] or empty) do
            place = place + 1
            for _, itemID in ipairs(type(entry) == "table" and entry or { entry }) do
                places[itemID] = { place = place, rank = RANK_OF_PICK[tag] }
            end
        end
    end
    pickPlaces[picks] = places
    return places
end

-- Ranks a list's weapons against the best score among them. picks = { id = item, share = 0-1, note }; returns them
-- in list order with rank (nil below the last band) and order set. Hand-picked ones come first within their rank.
local function RankPicks(picks, shares, places)
    local bisPicked = false
    for _, pick in ipairs(picks) do
        pick.pinned = places[pick.id]
        if pick.pinned and pick.pinned.rank == 1 then bisPicked = true end
    end
    for _, pick in ipairs(picks) do
        local rank
        for index, share in ipairs(shares) do
            if pick.share >= share then
                rank = index
                break
            end
        end
        if pick.pinned then
            rank = pick.pinned.rank == 1 and 1 or math.min(rank or 2, 2)
        end
        if rank == 1 and bisPicked and not (pick.pinned and pick.pinned.rank == 1) then rank = 2 end
        pick.rank = rank
    end
    table.sort(picks, function(a, b)
        local rankA, rankB = a.rank or #RANK_TAGS + 1, b.rank or #RANK_TAGS + 1
        if rankA ~= rankB then return rankA < rankB end
        local placeA, placeB = a.pinned and a.pinned.place or math.huge, b.pinned and b.pinned.place or math.huge
        if placeA ~= placeB then return placeA < placeB end
        if a.share ~= b.share then return a.share > b.share end
        return a.id < b.id
    end)
    for order, pick in ipairs(picks) do pick.order = order end
    return picks
end

local weaponRanks = {}

local function WeaponRanks(listKey, stage, classToken)
    local cacheKey = listKey .. ":" .. stage .. ":" .. classToken
    local ranks = weaponRanks[cacheKey]
    if ranks then return ranks end
    ranks = {}
    local list, index, best, pool = WEAPON_LISTS[listKey], STAGE_INDEX[stage], {}, {}
    for _, entry in ipairs(list.entries) do
        local itemID, subclass, first, score, note, hands = unpack(entry)
        if first <= index and addon.ClassUsesWeapon(subclass, classToken) then
            hands = hands or 2
            best[hands] = math.max(best[hands] or 0, score)
            pool[#pool + 1] = { id = itemID, score = score, hands = hands, note = note ~= "" and note or nil }
        end
    end
    -- Hunters rank their two-handers and one-handers apart; the hand-picked places are for the two-hander list.
    local places = listKey == "twoHand" and PickPlaces(TWO_HAND_PICKS) or empty
    for hands in pairs(best) do
        local picks = {}
        for _, pick in ipairs(pool) do
            if pick.hands == hands then
                pick.share = best[hands] > 0 and pick.score / best[hands] or 0
                picks[#picks + 1] = pick
            end
        end
        for _, pick in ipairs(RankPicks(picks, list.shares, places)) do
            if pick.rank then ranks[pick.id] = { rank = pick.rank, order = pick.order, note = pick.note } end
        end
    end
    weaponRanks[cacheKey] = ranks
    return ranks
end

-- One-hander ranks for a spec at a stage: each hand ranks against its own best, so a weapon can rank in both hands.
-- It is stamped for the hand where it ranks higher (then the hand-picked one, then the closer share; the main hand
-- on a tie), and names the other hand it also ranks in. ranks[item] holds the chosen hand, its rank and order, the
-- note, each hand's own pick (rank, order) and that other hand (also).
local function HandRanks(list, stage, classToken, guideKey)
    local cacheKey = "hands:" .. stage .. ":" .. guideKey
    local ranks = weaponRanks[cacheKey]
    if ranks then return ranks end
    ranks = {}
    weaponRanks[cacheKey] = ranks
    local column, spec = HAND_COLUMNS[classToken], addon.GetGuideSpec(guideKey)
    if not (column and spec) then return ranks end
    local index, pool, best = STAGE_INDEX[stage], {}, { 0, 0 }
    for _, entry in ipairs(list.entries) do
        if entry[3] <= index and addon.SpecHoldsWeaponType(spec, entry[2]) then
            pool[#pool + 1] = entry
            best[1] = math.max(best[1], entry[column])
            best[2] = math.max(best[2], entry[column + 1])
        end
    end
    local handPicks = HAND_PICKS[guideKey] or empty
    for hand, handKey in ipairs(HANDS) do
        local picks, places = {}, PickPlaces(handPicks[handKey])
        for _, entry in ipairs(pool) do
            local score = entry[column + hand - 1]
            if score > 0 or places[entry[1]] then
                picks[#picks + 1] = { id = entry[1], share = best[hand] > 0 and score / best[hand] or 0, note = entry[8] }
            end
        end
        for _, pick in ipairs(RankPicks(picks, list.hands[handKey], places)) do
            if pick.rank then
                local item = ranks[pick.id]
                if not item then
                    item = { note = pick.note ~= "" and pick.note or nil }
                    ranks[pick.id] = item
                end
                item[handKey] = pick
            end
        end
    end
    for _, item in pairs(ranks) do
        local main, off = item.main, item.off
        local hand = "main"
        if not main then
            hand = "off"
        elseif off then
            local mainPlace = main.pinned and main.pinned.place or math.huge
            local offPlace = off.pinned and off.pinned.place or math.huge
            if off.rank ~= main.rank then
                hand = off.rank < main.rank and "off" or "main"
            elseif offPlace ~= mainPlace then
                hand = offPlace < mainPlace and "off" or "main"
            elseif off.share > main.share then
                hand = "off"
            end
        end
        item.hand = hand
        item.also = item[hand == "off" and "main" or "off"] and (hand == "off" and "main" or "off") or nil
        item.rank, item.order = item[hand].rank, item[hand].order
    end
    return ranks
end

-- The other hand a one-hander also ranks in for the guide (Death's Sting: "main" for Backstab Rogues), or nil.
function addon.GetAlsoHand(itemID, classToken, guideKey)
    local guide = classToken and GuideFor(classToken, guideKey)
    local listKey = guide and WEAPON_LIST_SPECS[guide.key]
    local list = listKey and WEAPON_LISTS[listKey]
    if not (list and list.hands) then return nil end
    local item = HandRanks(list, addon.GetBisStage(), classToken, guide.key)[itemID]
    return item and item.also
end

-- For the upgrade arrow: how a weapon stands in the spec's own weapon list with every weapon available. The hand-set
-- picks come first, in their order, then the list's own score for that hand. nil when the spec has no such list
-- (Hunters rank melee weapons on stats alone) or the list doesn't know the weapon. Values compare within one spec
-- and hand only.
local PINNED_VALUE = 1000000
local entryIndex = {}
function addon.GetWeaponListValue(itemID, classToken, guideKey, hand)
    local guide = classToken and GuideFor(classToken, guideKey, "naxx")
    local listKey = guide and WEAPON_LIST_SPECS[guide.key]
    if listKey ~= "twoHand" and listKey ~= "oneHand" then return nil end
    local list = WEAPON_LISTS[listKey]
    if not list.locations[addon.GetInventoryInfo(itemID).equipLoc] then return nil end
    local index = entryIndex[listKey]
    if not index then
        index = {}
        for _, entry in ipairs(list.entries) do index[entry[1]] = entry end
        entryIndex[listKey] = index
    end
    local entry = index[itemID]
    if not entry then return nil end
    if list.hands then
        local column = HAND_COLUMNS[classToken]
        if not column then return nil end
        local handKey = hand == "off" and "off" or "main"
        local place = PickPlaces((HAND_PICKS[guide.key] or empty)[handKey])[itemID]
        if place then return PINNED_VALUE - place.place end
        return entry[column + (handKey == "off" and 1 or 0)]
    end
    if not addon.ClassUsesWeapon(entry[2], classToken) then return nil end
    local place = PickPlaces(TWO_HAND_PICKS)[itemID]
    if place then return PINNED_VALUE - place.place end
    return entry[4]
end

-- How notes and tooltips name the hand a one-hander is ranked for: "BiS off hand".
addon.handWords = { main = "main hand", off = "off hand" }

-- Whether a spec ranks its one-handers for each hand apart (Fury Warriors and Rogues): By Class & Spec then lists
-- them under Main hand and Off hand.
function addon.RanksWeaponHands(guideKey)
    local listKey = guideKey and WEAPON_LIST_SPECS[guideKey]
    return listKey ~= nil and WEAPON_LISTS[listKey].hands ~= nil
end

-- The spec whose guide a class follows for a guide key (its own class's default when the key doesn't fit).
function addon.GetGuideSpecFor(classToken, guideKey)
    local guide = classToken and GuideFor(classToken, guideKey)
    return guide and addon.GetGuideSpec(guide.key)
end

-- Returns the badge, the note, the rank (1 best), the guide order and, for one-handers ranked per hand, the hand
-- ("main" or "off"), or nothing when the guide skips the item. hand asks for the rank in that hand instead of the
-- hand the item is ranked for. stage asks for another stage than the one picked (the upgrade arrow uses "naxx",
-- where every item can be had).
function addon.GetCuratedPveTag(itemID, classToken, guideKey, hand, stage)
    if not classToken then return end
    stage = stage or addon.GetBisStage()
    local guide = GuideFor(classToken, guideKey, stage)
    local listKey = guide and WEAPON_LIST_SPECS[guide.key]
    local list = listKey and WEAPON_LISTS[listKey]
    local inventory = addon.GetInventoryInfo(itemID)
    if list and list.locations[inventory.equipLoc] then
        -- The list knows each weapon's type, but the client has the last word (a dagger never ranks for swords).
        if not addon.FitsSpecWeapons(inventory, addon.GetGuideSpec(guide.key)) then return end
        if list.hands then
            local item = HandRanks(list, stage, classToken, guide.key)[itemID]
            hand = hand or (item and item.hand)
            local pick = item and item[hand]
            if pick and pick.rank then return RANK_TAGS[pick.rank], item.note, pick.rank, pick.order, hand end
            return
        end
        local pick = WeaponRanks(listKey, stage, classToken)[itemID]
        if pick then return RANK_TAGS[pick.rank], pick.note, pick.rank, pick.order end
        return
    end
    local pick = guide and guide.items[itemID]
    -- A weapon the spec doesn't hold (a one-hander for Arms, a sword for a Backstab Rogue) isn't its pick.
    if pick and not addon.FitsSpecWeapons(inventory, addon.GetGuideSpec(guide.key)) then return end
    if pick then
        local rank = pick.rank
        -- Once a spec's picked trinkets can be had, other trinkets rank lower (Good at best for physical damage
        -- dealers, Great for healers).
        if guide.capTrinkets and not pick.pinned and inventory.equipLoc == "INVTYPE_TRINKET" then
            rank = math.max(rank, guide.capTrinkets)
        end
        return RANK_TAGS[rank], pick.note, rank, pick.order
    end
end

-- PvP picks --------------------------------------------------------------------------------------
local PVP_TAG = "BiS-PvP"
addon.pvpStampTag = PVP_TAG
local pvpPicks = {}

local function IsPvpPick(itemID, guideKey)
    local picks = pvpPicks[guideKey]
    if picks == nil then
        picks = false
        if PVP_BIS[guideKey] then
            picks = {}
            for id in PVP_BIS[guideKey]:gmatch("%d+") do picks[tonumber(id)] = true end
        end
        pvpPicks[guideKey] = picks
    end
    return picks and picks[itemID] == true
end

-- Whether the item is one of the spec's best for PvP, in a hand the spec holds it in.
function addon.IsPvpPick(itemID, spec)
    return spec ~= nil and IsPvpPick(itemID, spec.bisRole)
        and addon.FitsSpecWeapons(addon.GetInventoryInfo(itemID), spec) or false
end

-- The stamp on a row: PvE first, always. The guide's own stamp and note stand; a PvP pick the guide ranks below
-- BiS also says "BiS for PvP" (the third value is true), one it ranks BiS stays plain BiS, and one it doesn't
-- rank at all gets the BiS-PvP stamp. Settings can turn the PvP part off. The fourth value is the hand a
-- one-hander's PvE stamp is for ("main" or "off"), for specs that rank each hand apart; hand asks for that hand's.
function addon.GetGearStamp(itemID, classToken, guideKey, hand)
    local tag, note, _, _, hand = addon.GetCuratedPveTag(itemID, classToken, guideKey, hand)
    local preferences = addon.GetPreferences and addon.GetPreferences()
    if not classToken or (preferences and preferences.pvpStamps == false) then return tag, note, false, hand end
    local guide = GuideFor(classToken, guideKey)
    if not (guide and addon.IsPvpPick(itemID, addon.GetGuideSpec(guide.key))) then return tag, note, false, hand end
    if tag then return tag, note, tag ~= "BiS", hand end
    return PVP_TAG, nil, false
end

-- Guide picks that the shipped loot tables don't list: quest and reputation rewards, world drops and crafts.
local OTHER, REWARD, WORLD, BOE = "Other sources", "Quest, vendor or world drop", "World drops", "Bind on Equip"
local guideOnlyItems = {
    { 2564, WORLD, BOE }, { 10263, WORLD, BOE }, { 10389, WORLD, BOE }, { 13013, WORLD, BOE }, { 13072, WORLD, BOE },
    { 13091, WORLD, BOE }, { 13102, WORLD, BOE }, { 13122, WORLD, BOE }, { 13135, WORLD, BOE }, { 14979, WORLD, BOE },
    { 15282, WORLD, BOE }, { 15283, WORLD, BOE }, { 15413, WORLD, BOE }, { 15855, WORLD, BOE },
    { 4130, "Stranglethorn Vale", "Quest reward" }, { 11904, "Tanaris", "Quest reward" },
    { 12082, "Burning Steppes", "Quest reward" }, { 12548, "Blackrock Depths", "Quest reward" },
    { 13959, "Lower Blackrock Spire", "Quest reward" }, { 13963, "Lower Blackrock Spire", "Quest reward" },
    { 13965, "Upper Blackrock Spire", "General Drakkisath's Command" },
    { 13968, "Upper Blackrock Spire", "General Drakkisath's Command" },
    { 15411, "Western Plaguelands", "Quest reward" }, { 16058, "Western Plaguelands", "Quest reward" },
    { 13209, "Argent Dawn", "Quest reward" }, { 19812, "Argent Dawn", "Quest reward" },
    { 18348, "Onyxia's Lair", "Foror's Compendium of Dragon Slaying" },
    { 18467, "Dire Maul", "Shen'dralar class quest" }, { 18469, "Dire Maul", "Shen'dralar class quest" },
    { 18471, "Dire Maul", "Shen'dralar class quest" }, { 18472, "Dire Maul", "Shen'dralar class quest" },
    { 18608, "Molten Core", "Priest quest: Eye of Divinity" }, { 18609, "Molten Core", "Priest quest: Eye of Divinity" },
    { 19120, "Alterac Valley", "Reputation reward" }, { 19288, "Darkmoon Faire", "Beasts Deck" },
    { 22699, "Crafted", "Blacksmithing" }, { 16436, "PvP", "Honor reward" },
    { 12115, OTHER, REWARD }, { 17044, OTHER, REWARD }, { 17774, OTHER, REWARD }, { 18421, OTHER, REWARD },
    { 18807, OTHER, REWARD }, { 19107, OTHER, REWARD }, { 19121, OTHER, REWARD }, { 19990, OTHER, REWARD },
    { 20037, OTHER, REWARD }, { 20082, OTHER, REWARD }, { 20130, OTHER, REWARD }, { 20134, OTHER, REWARD },
    { 20216, OTHER, REWARD }, { 20503, OTHER, REWARD }, { 20697, OTHER, REWARD }, { 20717, OTHER, REWARD },
    { 22272, OTHER, REWARD }, { 22347, OTHER, REWARD }, { 22656, OTHER, REWARD }, { 23199, OTHER, REWARD },
    { 23203, OTHER, REWARD },
}

-- Open-world gear no catalog lists (once PvP picks, kept so search still finds them).
local worldItems = {
    { id = 1404, collection = "Arathi Highlands", source = "Prince Nazjak", externalSource = true },
    { id = 2820, collection = "Badlands", source = "This Is Going to Be Hard", externalSource = true },
    { id = 4984, collection = "Badlands", source = "Forbidden Knowledge", externalSource = true },
    { id = 19024, collection = "Stranglethorn Vale", source = "Arena Grandmaster (Gurubashi Arena)", externalSource = true },
}

local supplementalItems
-- Items the search and gear indexes add after the shipped catalogs: open-world gear, then guide-only picks.
function addon.GetSupplementalItems()
    if supplementalItems then return supplementalItems end
    supplementalItems = {}
    local seen = {}
    for _, item in ipairs(worldItems) do
        supplementalItems[#supplementalItems + 1] = item
        seen[item.id] = true
    end
    -- The stage guides' own picks that no catalog lists come last (BisStages.lua).
    for _, list in ipairs({ guideOnlyItems, addon.stageOnlyItems or empty }) do
        for _, entry in ipairs(list) do
            if not seen[entry[1]] then
                seen[entry[1]] = true
                supplementalItems[#supplementalItems + 1] = {
                    id = entry[1], collection = entry[2], source = entry[3], externalSource = true,
                }
            end
        end
    end
    return supplementalItems
end
