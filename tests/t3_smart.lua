-- Aurelia Gathering: the calm side (0.14.0). Quiet places, red lines that follow the tracking,
-- standing still, free bag slots and the bag watch, and what /agwhy says about them.
local ns = W.ns
local db = AureliaGatherDB
W.ok(type(db) == "table", "saved variables exist")
W.eq(db.opt.quietTown, true, "quiet places are on by default")
W.eq(db.opt.bagWarn, true, "the bag watch is on by default")

-- quiet places: dungeons, cities and inns
W.eq(ns.QuietReason(), nil, "out in the world the guide lines show")
local oldInst = IsInInstance
IsInInstance = function() return true, "party" end
W.ok(ns.QuietReason() ~= nil, "in a dungeon they rest")
IsInInstance = function() return true, "none" end
W.eq(ns.QuietReason(), nil, "an odd answer of the game is no dungeon")
IsInInstance = oldInst
rawset(_G, "IsResting", function() return true end)
W.ok(ns.QuietReason() ~= nil, "in a city or an inn they rest")
db.opt.quietTown = false
W.eq(ns.QuietReason(), nil, "the option turns that off")
db.opt.quietTown = true
rawset(_G, "IsResting", nil)
W.eq(ns.QuietReason(), nil, "out of the city again")

-- red lines follow the tracking
local oldCT = ns.CurrentTracking
ns.CurrentTracking = function() return "herb" end
W.tick(3)
W.ok(ns.RedKindOk("herb"), "Find Herbs on: red lines to herbs")
W.ok(not ns.RedKindOk("ore"), "and not to ore")
ns.CurrentTracking = function() return nil end
W.tick(3)
W.ok(ns.RedKindOk("ore") and ns.RedKindOk("herb"), "no tracking read: both kinds")
ns.CurrentTracking = oldCT

-- standing still
W.eq(ns.Idle(1429, 0.5, 0.5), false, "just arrived: not idle")
W.tick(9)
W.eq(ns.Idle(1429, 0.5, 0.5), true, "standing still for 8 seconds: idle")
W.eq(ns.Idle(1429, 0.6, 0.5), false, "moving again: not idle")

-- free bag slots: a 16 and a 12 slot bag with 3 items in them
W.eq(ns.FreeSlots("herb"), 25, "free bag slots are counted")
W.eq(ns.FreeSlots("ore"), 25, "for ore too")

-- the bag watch (a herbalist, no Mining)
local oldFree, oldRank = ns.FreeSlots, ns.Rank
local n = 10
ns.FreeSlots = function() return n end
ns.Rank = function(kind)
  if kind == "herb" then return 100 end
end
local w0 = #W.warnings
ns.CheckBags()
W.eq(#W.warnings, w0, "room in the bags: nothing said")
n = 2
ns.CheckBags()
W.ok(W.chatHas("2 bag slots left for herbs"), "a word when 2 slots are left")
local c0 = #W.chat
ns.CheckBags()
W.eq(#W.chat, c0, "said once")
n = 0
ns.CheckBags()
W.eq(#W.warnings, w0 + 1, "one warning when the bags are full")
W.ok(ns.BagsFull("herb") and not ns.BagsFull("ore"), "bags full for herbs (no Mining here)")
ns.CheckBags()
n = 1
ns.CheckBags()
W.eq(#W.warnings, w0 + 1, "not repeated")
n = 10
ns.CheckBags()
W.ok(not ns.BagsFull("herb"), "room again")
n = 0
ns.CheckBags()
W.eq(#W.warnings, w0 + 2, "full again later: warned again")
n = 10
ns.CheckBags()
db.opt.bagWarn = false
n = 0
ns.CheckBags()
W.eq(#W.warnings, w0 + 2, "the option turns the bag watch off")
db.opt.bagWarn = true
ns.FreeSlots, ns.Rank = oldFree, oldRank

-- /agwhy tells about all of it
local rep = table.concat(ns.FeetWhy(), "\n")
AureliaGatherCopyBox:Hide()
W.ok(rep:find("quiet place: no", 1, true), "/agwhy tells the quiet place")
W.ok(rep:find("free bag slots: herbs 25, ore 25", 1, true), "and the free bag slots")
W.ok(rep:find("tracking: ", 1, true), "and the tracking the red lines follow")
