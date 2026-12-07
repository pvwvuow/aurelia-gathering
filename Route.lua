-- Aurelia Gathering: gathering routes. Every usable spawn point of the zone is grouped into stops
-- (35 yards), the stops are put in a short closed loop (nearest neighbour, then 2-opt) without
-- freezing the game, and an arrow leads you from stop to stop.
local ADDON, ns = ...
local K = ns.K
local floor, sqrt, max, min = math.floor, math.sqrt, math.max, math.min

local CLUSTER = 35
local REACHED = 25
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

local function Stops(map, mode, onlySkill)
  local w, h = ns.MapSize(map)
  local cells, order = {}, {}
  for _, pt in ipairs(ns.Points(map)) do
    if (mode == "both" or pt.kind == mode) and Usable(pt, onlySkill) then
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

-- mode: "herb", "ore" or "both". Returns ok, message.
function ns.BuildRoute(mode, sync)
  if job then return false, "A route is being built already." end
  local map, px, py = ns.PlayerPos()
  if not map then return false, "Your position is unknown here (instance or loading screen)." end
  if not ns.MapSize(map) then return false, "This map has no size information." end
  local onlySkill = ns.db.opt.routeSkill and true or false
  local pts, w, h = Stops(map, mode, onlySkill)
  if #pts < 3 then
    return false, "Not enough usable nodes on this map for a route. Gather here a while, or allow nodes without skill-ups."
  end
  local function work()
    local tour = Solve(pts, px * w, py * h, (not sync) and 3000 or nil)
    local out, len = {}, 0
    for i, p in ipairs(tour) do
      out[i] = { floor(p.x / w * 10000 + 0.5) / 10000, floor(p.y / h * 10000 + 0.5) / 10000, p.c }
      len = len + D(p, tour[i % #tour + 1])
    end
    ns.db.routes[map] = { mode = mode, skill = onlySkill, pts = out, len = len, at = time() }
    ns.routeIdx, ns.routeProgress = nil, nil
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

-- where the next stop is: { idx, n, dist, east, north } (yards), or nothing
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
    ns.routeIdx, ns.routeMap = bi, map
  end
  local p = r.pts[ns.routeIdx]
  local dx, dy = (p[1] - px) * w, (p[2] - py) * h
  local dist = sqrt(dx * dx + dy * dy)
  if dist < REACHED then
    if ns.db.opt.routeReverse then
      ns.routeIdx = (ns.routeIdx - 2) % n + 1
    else
      ns.routeIdx = ns.routeIdx % n + 1
    end
    p = r.pts[ns.routeIdx]
    dx, dy = (p[1] - px) * w, (p[2] - py) * h
    dist = sqrt(dx * dx + dy * dy)
  end
  return { idx = ns.routeIdx, n = n, dist = dist, east = dx, north = -dy, map = map }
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
  local km = r.len * 0.9144 / 1000
  return format("%s: %s, %d stops, a %.1f km loop. About %d min on foot, %d min at 60%% speed, %d min at 100%%.%s",
    zone, what, #r.pts, km, floor(r.len / 7 / 60 + 0.5), floor(r.len / 11.2 / 60 + 0.5), floor(r.len / 14 / 60 + 0.5),
    ns.db.opt.routeReverse and "  (reversed)" or "")
end
