-- Aurelia Gathering: gathering routes. Every usable spawn point of the zone is grouped into stops
-- (35 yards), the stops are put in a short closed loop (nearest neighbour, then 2-opt) without
-- freezing the game, and an arrow leads you from stop to stop. The route is live: a stop whose
-- nodes were all just gathered (by you, your group, or found gone) is skipped. A gold route
-- leaves out the cheapest kinds of the zone, a goal route goes through your farm goal only.
local ADDON, ns = ...
local K = ns.K
local floor, sqrt, max, min = math.floor, math.sqrt, math.max, math.min

local CLUSTER = 35
local REACHED = 25
local SPENT_R = 30
local job

local function D(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return sqrt(dx * dx + dy * dy)
end

local function Usable(pt, onlySkill)
  if ns.db.opt.hide[pt.k] then return false end
  local def = ns.BYKEY[pt.k]
  if not ns.SkillGated() or not def then return true end
  local col = ns.SkillColor(def.skill, ns.Rank(pt.kind))
  if col == nil then return true end
  if col == "red" then return false end
  if onlySkill and col == "gray" then return false end
  return true
end
ns.RouteUsable = Usable

local function Stops(map, mode, onlySkill, keep)
  local w, h = ns.MapSize(map)
  local cells, order = {}, {}
  for _, pt in ipairs(ns.Points(map)) do
    if (mode == "both" or pt.kind == mode) and Usable(pt, onlySkill) and (not keep or keep(pt)) then
      local X, Y = pt.x * w, pt.y * h
      local key = floor(X / CLUSTER) .. ":" .. floor(Y / CLUSTER)
      local c = cells[key]
      if not c then
        c = { x = 0, y = 0, c = 0 }
        cells[key] = c
        order[#order + 1] = c
      end
      c.x, c.y, c.c = c.x + X, c.y + Y, c.c + 1
    end
  end
  for _, c in ipairs(order) do c.x, c.y = c.x / c.c, c.y / c.c end
  return order, w, h
end

-- the gold route: the kinds of this zone by price, the cheapest third is left out (nothing is
-- left out when the prices are all the same, or with fewer than 3 kinds)
local function GoldFilter(map, mode)
  local vals, list = {}, {}
  for _, pt in ipairs(ns.Points(map)) do
    if (mode == "both" or pt.kind == mode) and vals[pt.k] == nil and Usable(pt, false) then
      local def = ns.BYKEY[pt.k]
      local v = 0
      if def and def.item then
        local ok, pr = pcall(ns.Price, def.item)
        if ok and type(pr) == "number" then v = pr end
      end
      vals[pt.k] = v
      list[#list + 1] = v
    end
  end
  if #list < 3 then return nil end
  table.sort(list)
  local cut = list[floor(#list / 3) + 1]
  if cut <= list[1] then return nil end
  return function(pt) return (vals[pt.k] or 0) >= cut end
end

local function Solve(pts, sx, sy, yieldEvery)
  local n = #pts
  local used, tour = {}, {}
  local cur, bd = 1, nil
  for i, p in ipairs(pts) do
    local dx, dy = p.x - sx, p.y - sy
    local d = dx * dx + dy * dy
    if not bd or d < bd then cur, bd = i, d end
  end
  local steps = 0
  for k = 1, n do
    tour[k] = cur
    used[cur] = true
    local a, nxt, nd = pts[cur], nil, nil
    for i = 1, n do
      if not used[i] then
        local d = D(a, pts[i])
        if not nd or d < nd then nxt, nd = i, d end
      end
    end
    steps = steps + n
    if yieldEvery and steps > yieldEvery then
      steps = 0
      coroutine.yield(0.3 * k / n)
    end
    if not nxt then break end
    cur = nxt
  end
  local improved, pass = true, 0
  while improved and pass < 30 and n > 3 do
    improved, pass = false, pass + 1
    for i = 1, n - 2 do
      local a, b = pts[tour[i]], pts[tour[i + 1]]
      local last = (i == 1) and (n - 1) or n
      for j = i + 2, last do
        local c, d = pts[tour[j]], pts[tour[j % n + 1]]
        if D(a, c) + D(b, d) < D(a, b) + D(c, d) - 0.01 then
          local lo, hi = i + 1, j
          while lo < hi do
            tour[lo], tour[hi] = tour[hi], tour[lo]
            lo, hi = lo + 1, hi - 1
          end
          b = pts[tour[i + 1]]
          improved = true
        end
        steps = steps + 1
        if yieldEvery and steps > yieldEvery then
          steps = 0
          coroutine.yield(0.3 + 0.7 * min(1, pass / 8))
        end
      end
    end
  end
  local out = {}
  for k = 1, #tour do out[k] = pts[tour[k]] end
  return out
end

local runner = CreateFrame("Frame", nil, UIParent)
runner:Hide()
runner:SetScript("OnUpdate", function(self)
  if not job then
    self:Hide()
    return
  end
  local t0 = debugprofilestop and debugprofilestop() or 0
  repeat
    local ok, v = coroutine.resume(job)
    if not ok then
      K.Print("the route could not be built: " .. tostring(v))
      job, ns.routeProgress = nil, nil
      break
    end
    if coroutine.status(job) == "dead" then
      job = nil
      break
    end
    ns.routeProgress = tonumber(v) or ns.routeProgress
  until not debugprofilestop or debugprofilestop() - t0 > 8
  if not job then self:Hide() end
  if ns.RefreshWindow then ns.RefreshWindow() end
end)

-- mode: "herb", "ore" or "both". opts: { gold = true } or { key = <node key> }. Returns ok, message.
function ns.BuildRoute(mode, sync, opts)
  opts = type(opts) == "table" and opts or {}
  if job then return false, "A route is being built already." end
  local map, px, py = ns.PlayerPos()
  if not map then return false, "Your position is unknown here (instance or loading screen)." end
  if not ns.MapSize(map) then return false, "This map has no size information." end
  local onlySkill = ns.db.opt.routeSkill and true or false
  local keep, how
  if opts.key then
    local key = opts.key
    keep, how, onlySkill = function(pt) return pt.k == key end, "goal", false
  elseif opts.gold then
    keep, onlySkill = GoldFilter(map, mode), false
    how = keep and "gold" or "gold-all"
  end
  local pts, w, h = Stops(map, mode, onlySkill, keep)
  if #pts < 3 then
    if opts.key then
      return false, "Fewer than 3 spots of " .. ns.NodeName(opts.key) .. " in this zone: farm it in another zone."
    end
    return false, "Not enough usable nodes on this map for a route. Gather here a while, or allow nodes without skill-ups."
  end
  local function work()
    local tour = Solve(pts, px * w, py * h, (not sync) and 3000 or nil)
    local out, len = {}, 0
    for i, p in ipairs(tour) do
      out[i] = { floor(p.x / w * 10000 + 0.5) / 10000, floor(p.y / h * 10000 + 0.5) / 10000, p.c }
      len = len + D(p, tour[i % #tour + 1])
    end
    ns.db.routes[map] = { mode = mode, skill = onlySkill, pts = out, len = len, at = time(), how = how, key = opts.key }
    ns.routeIdx, ns.routeProgress, ns.routeSkipped = nil, nil, nil
    ns.Changed()
  end
  if sync then
    work()
    return true
  end
  job = coroutine.create(work)
  ns.routeProgress = 0
  runner:Show()
  return true
end

function ns.ClearRoute()
  local map = ns.PlayerPos()
  if map then ns.db.routes[map] = nil end
  ns.routeIdx = nil
  ns.Changed()
end

function ns.ReverseRoute()
  ns.db.opt.routeReverse = not ns.db.opt.routeReverse
  ns.Changed()
end

function ns.CurrentRoute()
  local map = ns.PlayerPos()
  return map and ns.db.routes[map], map
end

-- the points of the route's kind that were just gathered (or found gone, or never grow here),
-- and the ones that are up now, in yards
local function GoneList(map, r, w, h)
  local gone, up = {}, {}
  for _, p in ipairs(ns.Points(map)) do
    if (r.mode == "both" or p.kind == r.mode) and (not r.key or p.k == r.key) then
      local st = ns.State(p)
      if st == "active" then
        up[#up + 1] = { p.x * w, p.y * h }
      elseif st == "gathered" or (ns.Skipped and ns.Skipped(p)) then
        gone[#gone + 1] = { p.x * w, p.y * h }
      end
    end
  end
  return gone, up
end

local function Near(list, X, Y)
  local c, r2 = 0, SPENT_R * SPENT_R
  for _, q in ipairs(list) do
    local dx, dy = q[1] - X, q[2] - Y
    if dx * dx + dy * dy <= r2 then c = c + 1 end
  end
  return c
end

-- a stop with nothing left: as many of its points gone as it has, and none of them up
local function Spent(stop, w, h, gone, up)
  local X, Y = stop[1] * w, stop[2] * h
  if Near(up, X, Y) > 0 then return false end
  return Near(gone, X, Y) >= (tonumber(stop[3]) or 1)
end

local function Step(i, n)
  if ns.db.opt.routeReverse then return (i - 2) % n + 1 end
  return i % n + 1
end

-- where the next stop is: { idx, n, dist, east, north, skipped } (yards), or nothing
function ns.RouteNav()
  local map, px, py = ns.PlayerPos()
  local r = map and ns.db.routes[map]
  if not r or #r.pts < 2 then return nil end
  local w, h = ns.MapSize(map)
  if not w then return nil end
  local n = #r.pts
  if not ns.routeIdx or ns.routeMap ~= map or ns.routeIdx > n then
    local bi, bd = 1, nil
    for i, p in ipairs(r.pts) do
      local dx, dy = (p[1] - px) * w, (p[2] - py) * h
      local d = dx * dx + dy * dy
      if not bd or d < bd then bi, bd = i, d end
    end
    ns.routeIdx, ns.routeMap, ns.routeSkipped = bi, map, nil
  end
  local p = r.pts[ns.routeIdx]
  local dx, dy = (p[1] - px) * w, (p[2] - py) * h
  local dist = sqrt(dx * dx + dy * dy)
  if dist < REACHED then
    ns.routeIdx = Step(ns.routeIdx, n)
    local skipped = 0
    local gone, up = GoneList(map, r, w, h)
    if #gone > 0 then
      while skipped < n - 1 and Spent(r.pts[ns.routeIdx], w, h, gone, up) do
        ns.routeIdx = Step(ns.routeIdx, n)
        skipped = skipped + 1
      end
    end
    ns.routeSkipped = skipped
    p = r.pts[ns.routeIdx]
    dx, dy = (p[1] - px) * w, (p[2] - py) * h
    dist = sqrt(dx * dx + dy * dy)
  end
  return { idx = ns.routeIdx, n = n, dist = dist, east = dx, north = -dy, map = map, skipped = ns.routeSkipped or 0 }
end

function ns.RouteInfo()
  if ns.routeProgress then return format("Building the route...  %d%%", floor(ns.routeProgress * 100 + 0.5)) end
  local r, map = ns.CurrentRoute()
  if not map then return "Your position is unknown here." end
  local zone = ns.MapName(map)
  local src = ns.HasBuiltin() and "every known spawn point of the zone" or "the nodes you have found here yourself"
  if not r then
    return format("No route for %s yet. Choose what to gather: the route is built from %s.", zone, src)
  end
  local what = (r.mode == "herb" and "herbs") or (r.mode == "ore" and "ore") or "herbs and ore"
  if r.how == "goal" and r.key then
    what = ns.NodeName(r.key) .. " only (farm goal)"
  elseif r.how == "gold" then
    what = what .. " (gold: the cheapest kinds left out)"
  elseif r.how == "gold-all" then
    what = what .. " (gold: the prices are all alike here, nothing left out)"
  end
  local km = r.len * 0.9144 / 1000
  return format("%s: %s, %d stops, a %.1f km loop. About %d min on foot, %d min at 60%% speed, %d min at 100%%.%s",
    zone, what, #r.pts, km, floor(r.len / 7 / 60 + 0.5), floor(r.len / 11.2 / 60 + 0.5), floor(r.len / 14 / 60 + 0.5),
    ns.db.opt.routeReverse and "  (reversed)" or "")
end
