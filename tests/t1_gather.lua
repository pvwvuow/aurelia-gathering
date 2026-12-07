-- Aurelia Gathering: detection, merging spawn points, session, skill colors, world tooltip,
-- minimap and world map pins, the window and the guide.
local ns = W.ns
local db = AureliaGatherDB
W.ok(type(db) == "table", "saved variables exist")

-- the fake client has no gathering APIs: give it the ones a real client has, and take them
-- away again at the end (the leak check runs after this file)
local added = {}
local function give(name, v)
  if _G[name] == nil then
    _G[name] = v
    added[#added + 1] = name
  end
end
for _, e in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED",
  "UNIT_SPELLCAST_INTERRUPTED", "LOOT_READY", "LOOT_OPENED", "CHAT_MSG_SKILL", "MINIMAP_UPDATE_TRACKING" }) do
  W.EVENTS[e] = true
end
local pos = { 0.42, 0.61 }
local function vec(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
give("CreateVector2D", vec)
local oldPos, oldWorld = C_Map.GetPlayerMapPosition, C_Map.GetWorldPosFromMapPos
C_Map.GetPlayerMapPosition = function(map, unit) return vec(pos[1], pos[2]) end
-- the test zone is 3000 x 2000 yards
C_Map.GetWorldPosFromMapPos = function(map, v) return 0, vec(2000 - v.y * 2000, 1500 - v.x * 3000) end
local spells = { [2366] = "Herb Gathering", [2575] = "Mining", [2383] = "Find Herbs", [2580] = "Find Minerals" }
if W.retail then
  give("C_Spell", { GetSpellName = function(id) return spells[id] end })
else
  give("GetSpellInfo", function(id) return spells[id], nil, 134400 end)
end
give("IsPlayerSpell", function(id) return spells[id] ~= nil end)
local loot = {}
give("GetNumLootItems", function() return #loot end)
give("GetLootSlotInfo", function(i)
  local l = loot[i]
  if l then return 134400, "x", l[2] end
end)
give("GetLootSlotLink", function(i)
  local l = loot[i]
  return l and W.link(l[1])
end)
give("GetLootSourceInfo", function(i)
  if loot[i] then return "GameObject-0-1-0-1-1617-0000000001", loot[i][2] end
end)
W.items[2447] = { name = "Peacebloom", q = 1, class = 7 }
W.items[3356] = { name = "Kingsblood", q = 1, class = 7 }
W.items[2835] = { name = "Rough Stone", q = 1, class = 7 }

local oldProfs, oldInfo = GetProfessions, GetProfessionInfo
if W.retail then
  GetProfessions = function() return 1, 2 end
  GetProfessionInfo = function(i)
    if i == 1 then return "Herbalism", 1, 142, 150, 0, 0, 182 end
    if i == 2 then return "Mining", 1, 80, 150, 0, 0, 186 end
  end
else
  table.insert(W.skills, { "Herbalism", false, 142, 150 })
  table.insert(W.skills, { "Mining", false, 80, 150 })
end
ns.RegisterEvents()
ns.ReadSkills()
W.eq(ns.cur.skills.herb and ns.cur.skills.herb.rank, 142, "herbalism skill read")
W.eq(ns.cur.skills.ore and ns.cur.skills.ore.rank, 80, "mining skill read")

local function gather(name, spell, items, x, y)
  pos[1], pos[2] = x, y
  loot = items
  W.fire("UNIT_SPELLCAST_SENT", "player", name, "Cast-" .. name, spell)
  W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. name, spell)
  W.fire("LOOT_READY", false)
  W.fire("LOOT_OPENED", false)
  loot = {}
  W.flush()
end

gather("Peacebloom", 2366, { { 2447, 3 } }, 0.42, 0.61)
local list = db.nodes[1429]
W.ok(list and #list == 1, "the first herb is on the map")
W.eq(list[1].k, "peacebloom", "node key")
W.eq(list[1].n, 1, "gathered once")
W.eq(ns.cur.session.items[2447], 3, "3 peacebloom in the session")
gather("Peacebloom", 2366, { { 2447, 2 } }, 0.4202, 0.6101)
W.eq(#db.nodes[1429], 1, "the same spawn point is merged")
W.eq(db.nodes[1429][1].n, 2, "gathered twice")
W.eq(ns.cur.session.items[2447], 5, "5 peacebloom in the session")
gather("Kingsblood", 2366, { { 3356, 1 } }, 0.55, 0.30)
W.eq(#db.nodes[1429], 2, "another herb")
gather("Copper Vein", 2575, { { 2770, 2 }, { 2835, 1 } }, 0.43, 0.62)
W.eq(#db.nodes[1429], 3, "a copper vein")
W.eq(db.nodes[1429][3].kind, "ore", "the vein is ore")
W.eq(ns.cur.session.nodes, 4, "four gathers")
W.eq(ns.cur.session.ore, 1, "one of them ore")

-- a name the addon does not know (another game language): the loot tells which node it is
gather("Sangreal", 2366, { { 3356, 1 } }, 0.70, 0.70)
W.eq(db.alias["sangreal"], "kingsblood", "a foreign node name is learned from the loot")
W.eq(#db.nodes[1429], 4, "the foreign node is on the map")

-- a node you cannot gather yet is still remembered
pos[1], pos[2] = 0.2, 0.2
W.fire("UNIT_SPELLCAST_SENT", "player", "Black Lotus", "Cast-BL", 2366)
W.fire("UNIT_SPELLCAST_FAILED", "player", "Cast-BL", 2366)
local seen
for _, n in ipairs(db.nodes[1429]) do
  if n.k == "blacklotus" then seen = n end
end
W.ok(seen and seen.n == 0, "a node you could not gather is still on the map")
W.eq(ns.cur.session.nodes, 5, "a failed cast is no gather")

-- skill colors (Classic rules)
W.eq(ns.SkillColor(125, 142), "orange", "orange")
W.eq(ns.SkillColor(100, 142), "yellow", "yellow")
W.eq(ns.SkillColor(85, 142), "green", "green")
W.eq(ns.SkillColor(1, 142), "gray", "gray")
W.eq(ns.SkillColor(150, 142), "red", "red")

-- the tooltip of a node in the world
GameTooltip:Hide()
GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
GameTooltip:ClearLines()
GameTooltip:AddLine("Kingsblood")
pos[1], pos[2] = 0.42, 0.61
GameTooltip:Show()
local want = W.retail and "known in this zone" or "orange"
local found = false
for _, l in ipairs(GameTooltip._lines) do
  if l:find(want, 1, true) then found = true end
end
W.ok(found, "the world tooltip of a node gets the Aurelia line")

-- minimap pins: the peacebloom and the copper vein are near, the rest is far away
ns.RebuildCandidates()
ns.UpdateMinimap()
W.eq(ns.MinimapPinsShown(), 2, "the two nearby nodes are on the minimap")

-- world map pins
local map = W.New("Frame", "WorldMapFrame", UIParent)
local canvas = W.New("Frame", nil, map)
canvas._w, canvas._h = 1000, 667
rawset(map, "GetCanvas", function() return canvas end)
rawset(map, "GetMapID", function() return 1429 end)
ns.HookMap()
map:Hide()
map:Show()
W.eq(ns.MapPinsShown(), 5, "the world map shows every node of the zone")

-- the window
W.slash("/agather")
W.ok(AureliaGatherWindow:IsShown(), "the window opens")
W.ok(W.findText("Peacebloom"), "the session lists the items")
ns.ShowPage(2)
local rows = ns.GuideRows("herb")
W.ok(#rows > 0, "the guide has rows")
if not W.retail then
  W.ok(W.findText("Skill-up every time: "), "the guide gives advice")
end
ns.ShowPage(3)
W.eq(#ns.ZoneRows(), 1, "one zone with nodes")
W.ok(AureliaGatherHUD:IsShown(), "the session panel is shown once you gather")
W.ok(ns.Report():find("5 nodes", 1, true), "the report")

ns.NewSession()
W.eq(ns.cur.session.nodes, 0, "a new session starts empty")
W.eq(ns.cur.history[1].nodes, 5, "the old session is in the history")
ns.DeleteMap(1429)
W.eq(db.nodes[1429], nil, "a zone can be forgotten")

C_Map.GetPlayerMapPosition, C_Map.GetWorldPosFromMapPos = oldPos, oldWorld
GetProfessions, GetProfessionInfo = oldProfs, oldInfo
for _, n in ipairs(added) do _G[n] = nil end
WorldMapFrame = nil
