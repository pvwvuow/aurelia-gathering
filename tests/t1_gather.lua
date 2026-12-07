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
W.items[765] = { name = "Silverleaf", q = 1, class = 7 }
W.items[99001] = { name = "Frilled Lichen", q = 1, class = 7 }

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
-- the node lingers while you loot it and still names itself: the spot stays gray
W.eq(ns.MarkSeen(1429, 0.42, 0.61, "peacebloom", 5, true, "soft"), nil, "a spot just gathered cannot turn green at once")
W.eq(ns.State(pb), "gathered", "it stays gray")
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
W.tick(40)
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
GameTooltip:Hide()

-- minimap pins near 0.42/0.61
pos[1], pos[2] = 0.42, 0.61
ns.RebuildCandidates()
ns.UpdateMinimap()
-- the built-in peacebloom at 0.5/0.5 is 326 yd away: in the view only when that is wide enough
local third = (not W.retail and ns.ViewRadius() > 362) and 1 or 0
W.eq(ns.MinimapPinsShown(), 2 + third, "the nearby points are on the minimap")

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
-- red lines are turned on once for everyone (0.12.3)
db.redLines, db.opt.feetRed = nil, nil
ns.UpdateFeet(true)
W.eq(db.opt.feetRed, true, "the red lines are turned on once for everyone")
db.opt.feetRed = false
ns.UpdateFeet(true)
W.eq(db.opt.feetRed, false, "and they stay off when turned off")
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
  -- at the red spawn point the game names nothing for a while: not up, the lines go on
  local oldCV = _G.GetCVar
  _G.GetCVar = function(k)
    if k == "SoftTargetInteract" then return "3" end
    if oldCV then return oldCV(k) end
  end
  -- the green nodes near that spot would take the lines: out of the way for this check
  local keep = {}
  for _, q in ipairs(ns.Points(1429)) do
    if ns.State(q) == "active" then keep[q] = ns.live[q] end
  end
  for q in pairs(keep) do ns.live[q] = nil end
  local spot = {}
  for _, q in ipairs(ns.Points(1429)) do
    if ns.Dist(1429, q.x, q.y, ft.x, ft.y) <= 15 then
      local c = false
      if ns.live[q] then
        c = {}
        for k2, v2 in pairs(ns.live[q]) do c[k2] = v2 end
      end
      spot[q] = c
    end
  end
  pos[1], pos[2] = ft.x, ft.y
  ns.UpdateFeet(true)
  local rp, rup = ns.FeetTarget()
  W.ok(rp and not rup and ns.Dist(1429, ft.x, ft.y, rp.x, rp.y) < 3, "standing at the red spawn point: still led there at first")
  W.tick(4)
  ns.UpdateFeet(true)
  local nx = ns.FeetTarget()
  W.ok(not nx or ns.Dist(1429, nx.x, nx.y, ft.x, ft.y) > 15, "nothing named there for 3 s: the red spot is passed over")
  W.eq(ns.State(rp), "gathered", "and grayed out as not up")
  W.ok(ns.Misses(rp) >= 1, "the empty spot is remembered")
  local proven = (rp.n or 0) > 0 or (rp.node and (rp.node.n or 0) > 0)
  ns.AddMiss(rp)
  ns.AddMiss(rp)
  W.eq(ns.Skipped(rp), not proven, "found empty three times and never gathered: left out of the red lines")
  for q, v in pairs(spot) do ns.live[q] = v or nil end
  for q, v in pairs(keep) do ns.live[q] = v end
  ns.live[rp] = nil
  ns.MarkPoint(rp, true, "mini")
  ns.UpdateFeet(true)
  W.eq(ns.Misses(rp), 0, "seen up once: a real spot again")
  ns.live[rp] = nil
  for q, v in pairs(spot) do ns.live[q] = v or nil end
  db.miss = nil
  _G.GetCVar = oldCV
  pos[1], pos[2] = 0.2, 0.9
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
-- a dot beside a built-in spawn point (the data does not know that spot): its own green frame
-- right on the dot, and the spawn point beside it stays as it is
if not W.retail then
  local tolY = math.max(10, ns.ViewRadius() * 0.07)
  local offx, offy = sl.x - 0.42, sl.y - 0.61
  local bsl = ns.Nearest(1429, 1300 / 3000, 0.4, "silverleaf", 3)
  W.ok(bsl and bsl.b, "the built-in silverleaf point")
  local cx, cy = bsl.x + (tolY + 9) / 3000, bsl.y
  pos[1], pos[2] = cx - offx, cy - offy
  GameTooltip:ClearLines()
  GameTooltip:AddLine("Silverleaf")
  ns.PollMinimapTip()
  local dot
  for _, p in ipairs(ns.Points(1429)) do
    if p.k == "silverleaf" and not p.b and ns.State(p) == "active" and ns.Dist(1429, p.x, p.y, cx, cy) < 3 then dot = p end
  end
  W.ok(dot, "a dot beside a spawn point gets its own green frame on the dot")
  W.ok(ns.State(bsl) ~= "active", "and the spawn point beside it does not turn green")
  -- gathering it: the dot (a few yards off) is this node, at the place you stand
  gather("Silverleaf", 2366, { { 765, 1 } }, cx + 6 / 3000, cy)
  local got = ns.Nearest(1429, cx + 6 / 3000, cy, "silverleaf", 1)
  W.ok(got and got.n == 1, "the dot you gathered moves to where you stood")
  W.eq(ns.State(got), "gathered", "and it is gray")
  local greens = 0
  for _, p in ipairs(ns.Points(1429)) do
    if p.k == "silverleaf" and ns.State(p) == "active" and ns.Dist(1429, p.x, p.y, cx, cy) < 60 then greens = greens + 1 end
  end
  W.eq(greens, 0, "nothing of that kind stays green around a gathered node")
  ns.cur.session.nodes = ns.cur.session.nodes - 1
  ns.cur.session.herb = ns.cur.session.herb - 1
  ns.cur.session.items[765] = nil
  pos[1], pos[2] = 0.42, 0.61
end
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
GameTooltip:Hide()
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

-- a second click while the loot of the first is on its way: the gather still counts, and the
-- second cast (it fails) does not turn the spot green again
pos[1], pos[2] = 0.30, 0.80
loot = { { 2447, 1 } }
W.fire("UNIT_SPELLCAST_SENT", "player", "Peacebloom", "Cast-A", 2366)
W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-A", 2366)
W.fire("UNIT_SPELLCAST_SENT", "player", "Peacebloom", "Cast-B", 2366)
W.fire("UNIT_SPELLCAST_FAILED", "player", "Cast-B", 2366)
W.fire("LOOT_READY", false)
loot = {}
W.flush()
W.eq(ns.cur.session.nodes, 1, "a second click during the loot does not lose the gather")
local sp = ns.Nearest(1429, 0.30, 0.80, "peacebloom", 5)
W.eq(sp and ns.State(sp), "gathered", "and the spot is gray")
W.fire("UNIT_SPELLCAST_SENT", "player", "Peacebloom", "Cast-C", 2366)
W.fire("UNIT_SPELLCAST_FAILED", "player", "Cast-C", 2366)
W.eq(ns.State(sp), "gathered", "a click on the node you just gathered does not turn it green")

-- interact targeting: the game names a node within its reach
local oldUnitName, soft = _G.UnitName, nil
_G.UnitName = function(u, ...)
  if u == "softinteract" then return soft end
  if oldUnitName then return oldUnitName(u, ...) end
end
W.tick(500)
if not W.retail then
  -- pointing at a node in the world from afar: the only spawn point of that kind around is it
  local far = ns.Nearest(1429, 0.5, 0.5, "peacebloom", 3)
  W.ok(far and ns.State(far) ~= "active", "a spawn point 80 yd away that is not up")
  pos[1], pos[2] = 0.5 + 80 / 3000, 0.5
  GameTooltip:Hide()
  GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
  GameTooltip:ClearLines()
  GameTooltip:AddLine("Peacebloom")
  GameTooltip:Show()
  W.eq(ns.State(far), "active", "pointing at a node in the world 80 yd away turns its spawn point green")
  GameTooltip:Hide()
  -- 16 yd from a green node (where the game picks nodes by itself): lines long enough to see
  pos[1], pos[2] = 0.5 + 16 / 3000, 0.5
  ns.UpdateFeet(true)
  W.eq(ns.FeetShown(), "lines", "a green node 16 yd away gets the guide lines")
  W.ok(ns.FeetLength() >= 60, "and they are long enough to be seen")
  W.tick(300)
  ns.UpdateFeet(true)
end
-- something in the world that is no node: the report tells what it was
GameTooltip:Hide()
GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
GameTooltip:ClearLines()
GameTooltip:AddLine("Old Barrel")
GameTooltip:Show()
GameTooltip:Hide()
local barrel = false
for _, d in ipairs(ns.diag) do
  if d.t:find("Old Barrel", 1, true) then barrel = true end
end
W.ok(barrel, "a world tooltip that is no node is in the report")
-- a herb the data does not know (a server's own): once gathered, its name is a node
W.eq(ns.DefByName("Frilled Lichen"), nil, "a herb the data does not know")
gather("Frilled Lichen", 2366, { { 99001, 1 } }, 0.8, 0.8)
local fdef = ns.DefByName("Frilled Lichen")
W.ok(fdef and fdef.kind == "herb" and fdef.key == "n:frilled lichen", "once gathered, its name is a herb node")
local fl = ns.Nearest(1429, 0.8, 0.8, "n:frilled lichen", 5)
W.eq(fl and ns.State(fl), "gathered", "its spot is gray after the gather")
W.tick(40)
pos[1], pos[2] = 0.8 + 10 / 3000, 0.8
soft = "Frilled Lichen"
ns.OnSoftTarget()
W.eq(ns.State(fl), "active", "and the game picking it again turns the spot green")
ns.UpdateFeet(true)
W.eq(ns.FeetShown(), "lines", "and it is led to")
soft = nil
W.tick(300)
ns.UpdateFeet(true)
if not W.retail then
  local sp2 = ns.Nearest(1429, 0.5, 0.5, "peacebloom", 3)
  W.ok(sp2 and ns.State(sp2) ~= "active", "a spawn point that is not up")
  pos[1], pos[2] = 0.5 + 25 / 3000, 0.5
  soft = "Peacebloom"
  ns.OnSoftTarget()
  W.eq(ns.State(sp2), "active", "the spawn point in reach of the soft target turns green")
  -- the node was not there but 40 yd from it: gathering it takes the guess along
  gather("Peacebloom", 2366, { { 2447, 1 } }, 0.5 + 40 / 3000, 0.5)
  W.eq(ns.State(sp2), "gathered", "a guessed point does not stay green when the node is gathered beside it")
  ns.OnSoftTarget()
  W.eq(ns.State(sp2), "gathered", "and the node fading away does not turn it green again")
end
-- the name plate of the soft target is the exact place on the screen: the lines end there
local plate = W.New("Frame", nil, UIParent)
rawset(plate, "GetCenter", function() return 700, 500 end)
rawset(plate, "GetEffectiveScale", function() return 1 end)
rawset(plate, "IsForbidden", function() return false end)
local oldPlates = _G.C_NamePlate
_G.C_NamePlate = { GetNamePlateForUnit = function() return plate end }
pos[1], pos[2] = 0.9, 0.1
soft = "Silverleaf"
ns.UpdateFeet(true)
W.eq(ns.FeetShown(), "aim", "the node the game has picked is led to on the screen")
W.eq(ns.FeetAim(), "green", "with the green lines when you can gather it")
local traced = false
for _, d in ipairs(ns.diag) do
  if d.t:find("guide lines: aim", 1, true) and d.t:find("name plate found", 1, true) then traced = true end
end
W.ok(traced, "what the guide lines show is in the report")
W.ok(#ns.FeetWhy() >= 6, "the report with a soft target")
AureliaGatherCopyBox:Hide()
-- the name plate is found in the list of name plates when the game does not hand it out directly
rawset(plate, "namePlateUnitToken", "nameplate1")
local oldIsUnit = _G.UnitIsUnit
_G.UnitIsUnit = function(a, b) return a == "nameplate1" and b == "softinteract" end
_G.C_NamePlate = { GetNamePlateForUnit = function() return nil end, GetNamePlates = function() return { plate } end }
ns.UpdateFeet(true)
W.eq(ns.FeetShown(), "aim", "the name plate is found in the list of name plates too")
if not W.retail then
  -- a node you cannot gather yet is shown too, thin and gray, with the reason
  soft = "Black Lotus"
  ns.UpdateFeet(true)
  W.eq(ns.FeetShown(), "aim", "a node you cannot gather yet is still shown")
  local mode, note = ns.FeetAim()
  W.eq(mode, "gray", "with thin gray lines")
  W.ok(note and note:find("needs Herbalism 300", 1, true), "and the skill it needs")
end
-- no name plate, but the mouse on the node in the world: the lines end at the cursor
_G.C_NamePlate = { GetNamePlateForUnit = function() return nil end }
local oldCursor = rawget(_G, "GetCursorPosition")
rawset(_G, "GetCursorPosition", function() return 300, 600 end)
local oldFoci, oldFocus = rawget(_G, "GetMouseFoci"), rawget(_G, "GetMouseFocus")
rawset(_G, "GetMouseFoci", function() return {} end)
rawset(_G, "GetMouseFocus", function() return nil end)
soft = nil
GameTooltip:Hide()
GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
GameTooltip:ClearLines()
GameTooltip:AddLine("Silverleaf")
GameTooltip:Show()
ns.UpdateFeet(true)
W.eq(ns.FeetShown(), "aim", "the node under the mouse is led to on the screen")
local mouse = false
for _, d in ipairs(ns.diag) do
  if d.t:find("aimed at the mouse", 1, true) then mouse = true end
end
W.ok(mouse, "and the report says the lines follow the mouse")
GameTooltip:Hide()
rawset(_G, "GetCursorPosition", oldCursor)
rawset(_G, "GetMouseFoci", oldFoci)
rawset(_G, "GetMouseFocus", oldFocus)
_G.C_NamePlate = { GetNamePlateForUnit = function() return plate end }
-- something that is no herb or vein: no lines, and /agwhy tells what the game picked
soft = "Mailbox"
ns.OnSoftTarget()
ns.UpdateFeet(true)
W.eq(ns.FeetShown(), nil, "something that is no node is not led to")
local told = false
for _, d in ipairs(ns.diag) do
  if d.t:find("Mailbox", 1, true) then told = true end
end
W.ok(told, "and the report tells what the game picked")
local rep = table.concat(ns.FeetWhy(), "\n")
AureliaGatherCopyBox:Hide()
W.ok(rep:find("NOT a herb or vein", 1, true) and rep:find("Mailbox", 1, true), "the report names the interact target")
-- a picked node with no name plate (behind you) and no spawn point of it near: it is named
_G.C_NamePlate = { GetNamePlateForUnit = function() return nil end }
soft = "Silverleaf"
ns.OnSoftTarget()
ns.UpdateFeet(true)
W.eq(ns.FeetShown(), "near", "a picked node that is not on the screen is named")
soft = nil
ns.UpdateFeet(true)
W.eq(ns.FeetShown(), nil, "no soft target and nothing up: no lines")
_G.C_NamePlate = oldPlates
_G.UnitName = oldUnitName
_G.UnitIsUnit = oldIsUnit
ns.DeleteMap(1429)

C_Map.GetPlayerMapPosition, C_Map.GetWorldPosFromMapPos = oldPos, oldWorld
GetProfessions, GetProfessionInfo = oldProfs, oldInfo
for _, n in ipairs(added) do _G[n] = nil end
WorldMapFrame = nil
