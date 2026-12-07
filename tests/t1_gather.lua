-- Aurelia Gathering: detection, spawn points, live state, session, skill colors, tooltips,
-- minimap and world map pins, routes, the arrow, the guide lines and the window.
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
-- the test zone (map 1429 on continent 0) is 3000 x 2000 yards: world x 0..2000, y -1500..1500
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

-- built-in spawn points for the test zone (world yards): 3 peacebloom, 1 silverleaf.
-- 780,240 is map 0.42/0.61, 1000,0 is 0.5/0.5, 600,-300 is 0.6/0.7, 1200,200 is 0.433/0.4
ns.SPAWNS = { [0] = { [0] = { peacebloom = "780,240;1000,0;600,-300", silverleaf = "1200,200" } } }
ns.ResetSpawns()
local builtin = W.retail and 0 or 4
W.eq(#ns.Builtin(1429), builtin, "built-in spawn points of the zone (Classic data only on Classic clients)")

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
W.ok(list and #list == 1, "the first herb is remembered")
W.eq(list[1].k, "peacebloom", "node key")
W.eq(list[1].n, 1, "gathered once")
W.eq(ns.cur.session.items[2447], 3, "3 peacebloom in the session")
gather("Peacebloom", 2366, { { 2447, 2 } }, 0.4202, 0.6101)
W.eq(#db.nodes[1429], 1, "the same spawn point is merged")
W.eq(db.nodes[1429][1].n, 2, "gathered twice")
gather("Kingsblood", 2366, { { 3356, 1 } }, 0.55, 0.30)
gather("Copper Vein", 2575, { { 2770, 2 }, { 2835, 1 } }, 0.43, 0.62)
W.eq(#db.nodes[1429], 3, "a copper vein")
W.eq(db.nodes[1429][3].kind, "ore", "the vein is ore")
gather("Sangreal", 2366, { { 3356, 1 } }, 0.70, 0.70)
W.eq(db.alias["sangreal"], "kingsblood", "a foreign node name is learned from the loot")
W.eq(ns.cur.session.nodes, 5, "five gathers")

-- the gathered peacebloom is the built-in point at 0.42/0.61: one pin, gray for now
local pts = ns.Points(1429)
W.eq(#pts, builtin + (W.retail and 4 or 3), "built-in points plus the own nodes that are no built-in point")
local pb = ns.Nearest(1429, 0.42, 0.61, "peacebloom", 5)
W.ok(pb, "the peacebloom point")
W.eq(ns.State(pb), "gathered", "a gathered node is gray")
for _, p in ipairs(ns.Points(1429)) do
  W.ok(ns.State(p) ~= "active", "no point is green from gathering alone: " .. p.k)
end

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

-- some time later, pointing at a node in the world: tooltip line, and the node is up (green)
W.tick(5)
pos[1], pos[2] = 0.55, 0.30
GameTooltip:Hide()
GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
GameTooltip:ClearLines()
GameTooltip:AddLine("Kingsblood")
GameTooltip:Show()
local want = W.retail and "known in this zone" or "orange"
local found = false
for _, l in ipairs(GameTooltip._lines) do
  if l:find(want, 1, true) then found = true end
end
W.ok(found, "the world tooltip of a node gets the Aurelia line")
local kb = ns.Nearest(1429, 0.55, 0.30, "kingsblood", 5)
W.eq(ns.State(kb), "active", "a node you point at is up (green)")

-- minimap pins near 0.42/0.61
pos[1], pos[2] = 0.42, 0.61
ns.RebuildCandidates()
ns.UpdateMinimap()
W.eq(ns.MinimapPinsShown(), W.retail and 2 or 3, "the nearby points are on the minimap")

-- world map pins
local map = W.New("Frame", "WorldMapFrame", UIParent)
local canvas = W.New("Frame", nil, map)
canvas._w, canvas._h = 1000, 667
rawset(map, "GetCanvas", function() return canvas end)
rawset(map, "GetMapID", function() return 1429 end)
ns.HookMap()
map:Hide()
map:Show()
W.eq(ns.MapPinsShown(), #ns.Points(1429), "the world map shows every point of the zone")

-- a route through the herbs
db.opt.routeSkill = false
local ok, msg = ns.BuildRoute("herb", true)
W.ok(ok, "a herb route is built: " .. tostring(msg))
local route = db.routes[1429]
W.eq(#route.pts, W.retail and 4 or 6, "one stop per usable herb point")
W.ok(route.len > 0, "the loop has a length")
W.ok(ns.RouteInfo():find("stops", 1, true), "the route text")
local nav = ns.RouteNav()
W.ok(nav and nav.n == #route.pts, "the arrow knows the next stop")
ns.UpdateArrow()
W.ok(AureliaGatherArrow:IsShown(), "the route arrow is shown")
ns.RefreshMap()
W.ok(ns.MapDotsShown() > 0, "the route is drawn on the world map")
local bad = ns.BuildRoute("ore", true)
W.ok(not bad, "no route with fewer than three ore points")

-- guide lines at the feet: only to nodes that are up; the most valuable one green, the others gray
give("GetPlayerFacing", function() return 0 end)
db.opt.feet = true
db.opt.feetRed = false
pos[1], pos[2] = 0.5, 0.4
local pb2 = ns.Nearest(1429, 0.5, 0.4, "peacebloom", 600)
W.ok(pb2, "a peacebloom near")
ns.live[pb2] = { seen = time() }
ns.UpdateFeet(true)
local ft, fup = ns.FeetTarget()
W.ok(ft and fup, "the guide lines lead to a node that is up")
W.eq(ft and ft.k, "kingsblood", "the more valuable node gets the green lines")
W.eq(ns.FeetOthers(), 1, "the other node that is up gets a gray line")
W.eq(ns.FeetShown(), "lines", "the guide lines are shown")
pos[1], pos[2] = 0.2, 0.9
ns.UpdateFeet(true)
W.eq(ns.FeetTarget(), nil, "nothing up nearby: no guessing")
W.eq(ns.FeetShown(), nil, "and no lines")
if not W.retail then
  db.opt.feetRed = true
  ns.UpdateFeet(true)
  ft, fup = ns.FeetTarget()
  W.ok(ft and not fup, "with the red option a spawn point is red")
  db.opt.feetRed = false
end
pos[1], pos[2] = kb.x, kb.y
ns.UpdateFeet(true)
W.eq(ns.FeetShown(), "glow", "standing on the node: it glows")
W.tick(5)
ns.UpdateFeet(true)
W.ok(ns.FeetTarget() ~= kb, "standing on a green node with nothing to gather: it is gone, lead on")
W.eq(ns.State(kb), "gathered", "and it is gray")
pos[1], pos[2] = 0.42, 0.61
db.opt.feet = false
ns.UpdateFeet(true)
W.eq(ns.FeetShown(), nil, "the guide lines can be turned off")
db.opt.feet = true

-- pointing at a tracking dot on the minimap (the cursor is 400 yd east, 133 yd north of you)
GameTooltip:Hide()
GameTooltip:SetOwner(Minimap, "ANCHOR_LEFT")
GameTooltip:ClearLines()
GameTooltip:AddLine("Silverleaf")
GameTooltip:Show()
local sl
for _, n in ipairs(db.nodes[1429]) do
  if n.k == "silverleaf" then sl = n end
end
W.ok(sl, "a dot pointed at on the minimap becomes a node")
W.eq(ns.State(sl), "active", "and it is up (green)")
-- the mouse moves on to another dot and the game only changes the text of the shown tooltip
GameTooltip:ClearLines()
GameTooltip:AddLine("Earthroot")
ns.PollMinimapTip()
local er
for _, n in ipairs(db.nodes[1429]) do
  if n.k == "earthroot" then er = n end
end
W.ok(er and ns.State(er) == "active", "a changed minimap tooltip is read again")
GameTooltip:Hide()

-- a rare node up nearby: warning and sound
local warnings = #W.warnings
pos[1], pos[2] = 0.2, 0.2
GameTooltip:Hide()
GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
GameTooltip:ClearLines()
GameTooltip:AddLine("Black Lotus")
GameTooltip:Show()
W.ok(#W.warnings > warnings, "a rare node raises a warning")
pos[1], pos[2] = 0.42, 0.61

-- the window
W.slash("/agather")
W.ok(AureliaGatherWindow:IsShown(), "the window opens")
W.ok(W.findText("Peacebloom"), "the session lists the items")
ns.ShowPage(2)
W.ok(#ns.GuideRows("herb") > 0, "the guide has rows")
if not W.retail then
  W.ok(W.findText("Skill-up every time: "), "the guide gives advice")
end
ns.ShowPage(3)
W.ok(W.findText("stops"), "the route page")
ns.ShowPage(4)
W.eq(#ns.ZoneRows(), 1, "one zone with own nodes")
ns.ShowPage(5)
W.ok(AureliaGatherHUD:IsShown(), "the session panel is shown once you gather")
W.ok(ns.Report():find("5 nodes", 1, true), "the report")
W.slash("/agather feet -60")
W.eq(db.opt.feetY, -60, "the guide lines can be moved")

ns.ClearRoute()
W.eq(db.routes[1429], nil, "the route can be cleared")
ns.NewSession()
W.eq(ns.cur.session.nodes, 0, "a new session starts empty")
W.eq(ns.cur.history[1].nodes, 5, "the old session is in the history")
ns.DeleteMap(1429)
W.eq(db.nodes[1429], nil, "a zone can be forgotten")
W.eq(#ns.Points(1429), builtin, "the built-in points stay")

C_Map.GetPlayerMapPosition, C_Map.GetWorldPosFromMapPos = oldPos, oldWorld
GetProfessions, GetProfessionInfo = oldProfs, oldInfo
for _, n in ipairs(added) do _G[n] = nil end
WorldMapFrame = nil
