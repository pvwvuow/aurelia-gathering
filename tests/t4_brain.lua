-- Aurelia Gathering: the thinking side (0.15.0). Respawn times, busy zones, your zones, the farm
-- goal, danger, skill ETA, group sharing, the live route, the tracking key and the map menu.
local ns = W.ns
local db = AureliaGatherDB
local map = 1429
local herb
for _, d in ipairs(ns.NODES) do
  if d.kind == "herb" and d.item then
    herb = d
    break
  end
end
W.ok(herb ~= nil, "a herb in the data")

-- a small zone of 1000 x 1000 yards with three spawn points of that herb
local pts = {
  { k = herb.key, kind = "herb", x = 0.1, y = 0.5, b = true },
  { k = herb.key, kind = "herb", x = 0.5, y = 0.5, b = true },
  { k = herb.key, kind = "herb", x = 0.9, y = 0.5, b = true },
}
local oPos, oSize, oPoints = ns.PlayerPos, ns.MapSize, ns.Points
local px, py = 0.1, 0.5
ns.PlayerPos = function() return map, px, py end
ns.MapSize = function() return 1000, 1000 end
ns.Points = function() return pts end

-- respawn times: gathered, seen up again 10 minutes later
ns.MarkGathered(map, 0.5, 0.5, herb.key)
W.eq(ns.State(pts[2]), "gathered", "gathered")
W.now = W.now + 600
ns.MarkPoint(pts[2], true, "mini")
W.eq(ns.State(pts[2]), "active", "seen up again")
local avg, cnt = ns.RespawnOf(herb.key)
W.eq(avg and math.floor(avg), 600, "the respawn time is learned")
W.eq(cnt, 1, "from one gather")
ns.MarkGathered(map, 0.5, 0.5, herb.key)
W.now = W.now + 100
local back = ns.RespawnText(pts[2])
W.ok(back and back:find("Back in about", 1, true), "the map tooltip tells when it comes back")

-- busy zone: three green nodes found gone
local c0 = #W.chat
for _ = 1, 3 do ns.NoteTaken(pts[1], map) end
W.ok(ns.CrowdText(map) ~= nil, "three nodes taken by others: a busy zone")
W.ok(W.chatHas("taken by others"), "the chat says so")
local c1 = #W.chat
ns.CrowdCheck(map)
W.eq(#W.chat, c1, "said once")
W.ok(c1 > c0, "said at all")

-- your zones and the farm goal: 6 gathers, 2 minutes apart, 3 herbs each
W.ok(ns.SetGoal(herb.key, 10), "a farm goal is set")
local w0 = #W.warnings
for i = 1, 6 do
  if i > 1 then W.now = W.now + 120 end
  ns.OnGathered({ kind = "herb", map = map, x = 0.5, y = 0.5 }, { { herb.item, 3 } }, true, herb.key)
end
local nph = ns.ZoneRate(map)
W.eq(nph and math.floor(nph + 0.5), 36, "6 nodes in 10 minutes: 36 per hour")
W.ok(#ns.BestOwnZones(3) >= 1, "the zone is one of your best")
W.eq(ns.CrowdText(map), nil, "your own gathers count too: no longer busy")
W.eq(db.goal.done, true, "the goal is reached")
W.eq(#W.warnings, w0 + 1, "one warning for it")
W.ok(ns.GoalText():find("10/10", 1, true), "the panel shows 10/10")
W.ok(ns.GoalByName(herb.name, 5) and db.goal.count == 5, "a goal by name")
W.ok(not ns.GoalByName("no such weed at all", 5), "an unknown name is said so")
ns.ClearGoal()
W.eq(db.goal, nil, "the goal is cleared")

-- danger: two fights and a death at the first spot
ns.cur.session.last = time()
ns.NoteDanger(false)
ns.NoteDanger(false)
ns.NoteDanger(true)
W.eq(ns.DangerAt(map, 0.1, 0.5), 5, "the spot is dangerous")
W.eq(ns.DangerAt(map, 0.9, 0.5), 0, "far away it is not")

-- nodes to the skill cap
ns.cur.skills.herb = { rank = 50, max = 75 }
local eta, to = ns.SkillEta("herb")
if W.retail then
  W.eq(eta, nil, "Retail: no skill colors, no estimate")
else
  W.ok(eta and eta >= 25 and eta <= 100 and to == 75, "Classic: about 25 to 100 nodes to 75")
end
ns.cur.skills.herb = nil

-- the group: a gather and a node seen up from someone else
ns.gatherKey = "keep"
ns.OnAddonMessage("AureliaGath", format("G\t%d\t%d\t%d\t%s", map, 9000, 5000, herb.key), "PARTY", "Friend-Testrealm")
W.eq(ns.State(pts[3]), "gathered", "their gather grays the spot")
W.eq(ns.gatherKey, "keep", "it is no gather of yours")
ns.OnAddonMessage("AureliaGath", format("S\t%d\t%d\t%d\t%s", map, 1000, 5000, herb.key), "PARTY", "Testchar-Testrealm")
W.ok(ns.State(pts[1]) ~= "active", "your own message is ignored")
ns.OnAddonMessage("AureliaGath", format("S\t%d\t%d\t%d\t%s", map, 1000, 5000, herb.key), "PARTY", "Friend")
W.eq(ns.State(pts[1]), "active", "their node seen up is green")
ns.OnAddonMessage("AureliaGath", "G\tbad", "PARTY", "Friend")
ns.OnAddonMessage("AureliaGath", "X\t1\t2\t3\tkey", "PARTY", "Friend")
ns.OnAddonMessage("Other", "G\t1429\t5000\t5000\t" .. herb.key, "PARTY", "Friend")
W.ok(true, "bad messages are ignored")

-- the live route: an empty stop is skipped
local pts2 = {
  { k = herb.key, kind = "herb", x = 0.1, y = 0.5, b = true },
  { k = herb.key, kind = "herb", x = 0.5, y = 0.5, b = true },
  { k = herb.key, kind = "herb", x = 0.9, y = 0.5, b = true },
}
ns.Points = function() return pts2 end
local ok, msg = ns.BuildRoute("herb", true)
W.ok(ok, "a route is built: " .. tostring(msg))
ns.routeIdx = nil
local nav = ns.RouteNav()
W.eq(nav.idx, 2, "at the first stop: on to the second")
W.eq(nav.skipped, 0, "nothing skipped")
ns.MarkGone(pts2[2])
ns.routeIdx = nil
nav = ns.RouteNav()
W.eq(nav.idx, 3, "the second stop is empty: on to the third")
W.eq(nav.skipped, 1, "one stop skipped")
W.ok(ns.RouteInfo():find("stops", 1, true), "the route info")
local okG = ns.BuildRoute("herb", true, { gold = true })
W.ok(okG and ns.RouteInfo():find("gold", 1, true), "a gold route")
local okK = ns.BuildRoute("herb", true, { key = herb.key })
W.ok(okK and ns.RouteInfo():find("farm goal", 1, true), "a goal route")
db.routes[map] = nil
ns.routeIdx = nil

-- the tracking key
W.ok(AureliaGatherTrackButton ~= nil, "the tracking button exists")
AureliaGatherTrackButton:Click()
ns.BindTracking("ctrl-t")
W.ok(W.chatHas("key bindings"), "a client without key bindings is said so")

-- the map menu and the map button
ns.ToggleMapMenu()
W.ok(AureliaGatherMapMenu:IsShown(), "the map menu opens")
local o = db.opt
W.ok(ns.AnyPins(), "herbs and ore are on the maps")
ns.ToggleAllPins()
W.ok(not o.mapPins and not o.mmPins and not ns.AnyPins(), "hide all")
ns.ToggleAllPins()
W.ok(o.mapPins and o.mmPins, "show all")
W.eq(ns.SetPinSize(40), 28, "the pin size has a top")
W.eq(ns.SetPinSize(2), 8, "and a bottom")
ns.SetPinSize(14)
local host = CreateFrame("Frame", nil, UIParent)
local btn = ns.BuildMapButton(host)
W.ok(btn ~= nil and AureliaGatherMapButton ~= nil, "the button on the world map")
btn:Click("RightButton")
W.ok(not o.mapPins, "right-click: every herb and ore off")
btn:Click("RightButton")
W.ok(o.mapPins, "and on again")
btn:Click("LeftButton")
W.ok(not AureliaGatherMapMenu:IsShown(), "click: the menu closes (it was open)")
btn:Click("LeftButton")
W.ok(AureliaGatherMapMenu:IsShown(), "click: the menu opens")
host:Hide()
W.ok(not AureliaGatherMapMenu:IsShown(), "the map closes: the menu with it")
W.slash("/agather menu")
W.ok(AureliaGatherMapMenu:IsShown(), "/agather menu")
AureliaGatherMapMenu:Hide()
W.slash("/agather goal")
W.slash("/agather goal off")
W.slash("/agather bind")

ns.PlayerPos, ns.MapSize, ns.Points = oPos, oSize, oPoints
ns.Changed()
