-- Aurelia Gathering: every herb and ore node with the skill it needs, the item it gives and the
-- expansion it belongs to; the gathering spells; the profession names in every game language.
local ADDON, ns = ...

-- kind, node name (English), skill, item it gives, expansion (0 Classic, 1 TBC, 2 Wrath, 4 Mists)
local RAW = {
  { "herb", "Peacebloom", 1, 2447, 0 },
  { "herb", "Silverleaf", 1, 765, 0 },
  { "herb", "Earthroot", 15, 2449, 0 },
  { "herb", "Mageroyal", 50, 785, 0 },
  { "herb", "Briarthorn", 70, 2450, 0 },
  { "herb", "Stranglekelp", 85, 3820, 0 },
  { "herb", "Bruiseweed", 100, 2453, 0 },
  { "herb", "Wild Steelbloom", 115, 3355, 0 },
  { "herb", "Grave Moss", 120, 3369, 0 },
  { "herb", "Kingsblood", 125, 3356, 0 },
  { "herb", "Liferoot", 150, 3357, 0 },
  { "herb", "Fadeleaf", 160, 3818, 0 },
  { "herb", "Goldthorn", 170, 3821, 0 },
  { "herb", "Khadgar's Whisker", 185, 3358, 0 },
  { "herb", "Wintersbite", 195, 3819, 0 },
  { "herb", "Firebloom", 205, 4625, 0 },
  { "herb", "Purple Lotus", 210, 8831, 0 },
  { "herb", "Arthas' Tears", 220, 8836, 0 },
  { "herb", "Sungrass", 230, 8838, 0 },
  { "herb", "Blindweed", 235, 8839, 0 },
  { "herb", "Ghost Mushroom", 245, 8845, 0 },
  { "herb", "Gromsblood", 250, 8846, 0 },
  { "herb", "Golden Sansam", 260, 13464, 0 },
  { "herb", "Dreamfoil", 270, 13463, 0 },
  { "herb", "Mountain Silversage", 280, 13465, 0 },
  { "herb", "Plaguebloom", 285, 13466, 0 },
  { "herb", "Icecap", 290, 13467, 0 },
  { "herb", "Black Lotus", 300, 13468, 0 },
  { "herb", "Bloodthistle", 1, 22710, 1 },
  { "herb", "Felweed", 300, 22785, 1 },
  { "herb", "Dreaming Glory", 315, 22786, 1 },
  { "herb", "Ragveil", 325, 22787, 1 },
  { "herb", "Terocone", 325, 22789, 1 },
  { "herb", "Flame Cap", 335, 22788, 1 },
  { "herb", "Ancient Lichen", 340, 22790, 1 },
  { "herb", "Netherbloom", 350, 22791, 1 },
  { "herb", "Netherdust Bush", 350, 32468, 1 },
  { "herb", "Nightmare Vine", 365, 22792, 1 },
  { "herb", "Mana Thistle", 375, 22793, 1 },
  { "herb", "Goldclover", 350, 36901, 2 },
  { "herb", "Firethorn", 360, 39970, 2 },
  { "herb", "Tiger Lily", 375, 36904, 2 },
  { "herb", "Talandra's Rose", 385, 36907, 2 },
  { "herb", "Adder's Tongue", 400, 36903, 2 },
  { "herb", "Frozen Herb", 400, 36901, 2 },
  { "herb", "Lichbloom", 425, 36905, 2 },
  { "herb", "Icethorn", 435, 36906, 2 },
  { "herb", "Frost Lotus", 450, 36908, 2 },
  { "herb", "Green Tea Leaf", 500, 72234, 4 },
  { "herb", "Rain Poppy", 525, 72237, 4 },
  { "herb", "Silkweed", 545, 72235, 4 },
  { "herb", "Golden Lotus", 550, 72238, 4 },
  { "herb", "Snow Lily", 575, 79010, 4 },
  { "herb", "Fool's Cap", 600, 79011, 4 },
  { "ore", "Copper Vein", 1, 2770, 0 },
  { "ore", "Tin Vein", 65, 2771, 0 },
  { "ore", "Incendicite Mineral Vein", 65, 3340, 0 },
  { "ore", "Silver Vein", 75, 2775, 0 },
  { "ore", "Lesser Bloodstone Deposit", 75, 4278, 0 },
  { "ore", "Iron Deposit", 125, 2772, 0 },
  { "ore", "Indurium Mineral Vein", 150, 5833, 0 },
  { "ore", "Gold Vein", 155, 2776, 0 },
  { "ore", "Mithril Deposit", 175, 3858, 0 },
  { "ore", "Truesilver Deposit", 230, 7911, 0 },
  { "ore", "Dark Iron Deposit", 230, 11370, 0 },
  { "ore", "Small Thorium Vein", 245, 10620, 0 },
  { "ore", "Rich Thorium Vein", 275, 10620, 0 },
  { "ore", "Nethercite Deposit", 275, 32464, 1 },
  { "ore", "Fel Iron Deposit", 300, 23424, 1 },
  { "ore", "Adamantite Deposit", 325, 23425, 1 },
  { "ore", "Rich Adamantite Deposit", 350, 23425, 1 },
  { "ore", "Khorium Vein", 375, 23426, 1 },
  { "ore", "Cobalt Deposit", 350, 36909, 2 },
  { "ore", "Rich Cobalt Deposit", 375, 36909, 2 },
  { "ore", "Saronite Deposit", 400, 36912, 2 },
  { "ore", "Rich Saronite Deposit", 425, 36912, 2 },
  { "ore", "Titanium Vein", 450, 36910, 2 },
  { "ore", "Ghost Iron Deposit", 500, 72092, 4 },
  { "ore", "Rich Ghost Iron Deposit", 550, 72092, 4 },
  { "ore", "Kyparite Deposit", 550, 72093, 4 },
  { "ore", "Rich Kyparite Deposit", 575, 72093, 4 },
  { "ore", "Trillium Vein", 600, 72094, 4 },
}

-- other English names of the same nodes
local ALIAS = {
  ["ooze covered silver vein"] = "silvervein",
  ["ooze covered gold vein"] = "goldvein",
  ["ooze covered truesilver deposit"] = "truesilverdeposit",
  ["ooze covered mithril deposit"] = "mithrildeposit",
  ["ooze covered thorium vein"] = "smallthoriumvein",
  ["ooze covered rich thorium vein"] = "richthoriumvein",
  ["hakkari thorium vein"] = "smallthoriumvein",
  ["fire leaf"] = "firethorn",
}

ns.NODES, ns.BYKEY, ns.BYNAME, ns.BYITEM = {}, {}, {}, {}
for i, r in ipairs(RAW) do
  local key = (r[2]:lower():gsub("[^%a]", ""))
  local d = { kind = r[1], name = r[2], skill = r[3], item = r[4], exp = r[5], key = key, order = i }
  ns.NODES[#ns.NODES + 1] = d
  ns.BYKEY[key] = d
  ns.BYNAME[r[2]:lower()] = d
  local list = ns.BYITEM[r[4]] or {}
  list[#list + 1] = d
  ns.BYITEM[r[4]] = list
end
for name, key in pairs(ALIAS) do
  if ns.BYKEY[key] then ns.BYNAME[name] = ns.BYKEY[key] end
end

-- gathering spells: Classic ranks, later ranks and the per-expansion Retail spells. A spell with
-- the same name as Herb Gathering or Mining also counts (Data.lua cannot know every id).
ns.GATHER = {
  herb = { 2366, 2368, 3570, 11993, 28695, 50300, 74519, 110413, 158745, 195114, 309780, 366252, 441327 },
  ore = { 2575, 2576, 3564, 10248, 29354, 50310, 74517, 102161, 158754, 195122, 309835, 366260, 423341, 471013 },
}
for id = 265819, 265835 do table.insert(ns.GATHER.herb, id) end
for id = 265837, 265853 do table.insert(ns.GATHER.ore, id) end

-- Find Herbs and Find Minerals
ns.TRACK = { herb = 2383, ore = 2580 }

-- the skill line names of Classic clients (Retail uses the language-free skill line ids 182 and 186)
ns.SKILLNAME = {}
for _, n in ipairs({ "Herbalism", "Kräuterkunde", "Herboristerie", "Herboristería", "Травничество", "Herborismo",
  "Erbalismo", "약초 채집", "약초채집", "草药学", "草藥學" }) do
  ns.SKILLNAME[n] = "herb"
end
for _, n in ipairs({ "Mining", "Bergbau", "Minage", "Minería", "Горное дело", "Mineração", "Estrazione", "채광",
  "采矿", "採礦" }) do
  ns.SKILLNAME[n] = "ore"
end
