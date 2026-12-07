-- Aurelia Gathering: the built-in spawn points (Nodes*.lua, from the CMaNGOS world databases)
-- and the live state of every point. The game gives addons no list of the yellow tracking dots,
-- so a point turns green (up now) when the game itself names the node: its tooltip when you point
-- at the yellow dot on the minimap or at the node in the world, the soft target when you walk up
-- to it, or the cast when you gather it. It turns gray when it has been gathered.
-- Only the minimap dot tells where the node is (the cursor is on it). The soft target and the
-- world tooltip only say that a node of that kind is near: the point they turn green is a guess,
-- it lasts shorter and it goes gray with any gather of that kind near by.
local ADDON, ns = ...
local K = ns.K
local cos, sin, abs = math.cos, math.sin, math.abs

ns.SPAWNS = ns.SPAWNS or {}
ns.RARE = { blacklotus = true, frostlotus = true, goldenlotus = true, manathistle = true, khoriumvein = true, titaniumvein = true }
local SEEN_FOR = 420 -- seconds a node seen up on the minimap stays green (someone else may take it)
local GUESS_FOR = 240 -- the same for a node whose place is a guess (soft target, world tooltip)
local GATHERED_FOR = 900
-- seconds after a gather in which that spot cannot turn green again: the node lingers while you
-- loot it, its tooltip stays, a second click fails. All of that used to name it "up" again.
local LOCK = 30
local LOCK_MINI = 8 -- the same for the minimap dot (it is gone the moment the node is)
local TWIN = 10 -- yards: an own node this close to a built-in point is that point

local bounds, conts, builtin, merged = {}, {}, {}, {}
local live = setmetatable({}, { __mode = "k" })
ns.live = live

-- the last things the game told about nodes (the newest last), for /agwhy
local diag = {}
ns.diag = diag
function ns.Diag(text)
  local last = diag[#diag]
  if last and last.t == text then
    last.at, last.n = time(), last.n + 1
    return
  end
  diag[#diag + 1] = { at = time(), t = text, n = 1 }
  if #diag > 40 then table.remove(diag, 1) end
end

-- herbs and veins the data does not know (a server's own): once you gathered one, its name is a
-- node of that kind, so its dot, its tooltip and the interact target turn it green like any other
local custom, miss, misses = {}, {}, 0
local function CustomDef(name)
  if not ns.Str(name) or not ns.db then return nil end
  local key = "n:" .. K.Plain(name):lower()
  local c = custom[key]
  if c then return c end
  if miss[key] then return nil end
  for _, list in pairs(ns.db.nodes) do
    for _, n in ipairs(list) do
      if n.k == key and (n.n or 0) > 0 and (n.kind == "herb" or n.kind == "ore") then
        c = { key = key, name = ns.db.names[key] or name, kind = n.kind, skill = 0, custom = true }
        custom[key] = c
        return c
      end
    end
  end
  if misses > 500 then
    wipe(miss)
    misses = 0
  end
  miss[key] = true
  misses = misses + 1
  return nil
end
local baseDefFor = ns.DefFor
function ns.DefFor(name, items, kind)
  local d = baseDefFor(name, items, kind)
  if d then return d end
  return CustomDef(name)
end

function ns.ResetSpawns()
  wipe(bounds)
  wipe(conts)
  wipe(builtin)
  wipe(merged)
end

-- world position of a map: continent and the box in world yards (HereBeDragons' way)
function ns.MapBounds(map)
  if not map then return nil end
  local b = bounds[map]
  if b ~= nil then return b or nil end
  b = false
  if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
    local ok1, c1, v1 = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(0, 0))
    local ok2, c2, v2 = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(1, 1))
    if ok1 and ok2 and type(c1) == "number" and c1 == c2 and not K.Secret(c1) then
      local top, left = ns.XY(v1)
      local bottom, right = ns.XY(v2)
      if top and bottom and left ~= right and top ~= bottom then
        b = { cont = c1, left = left, top = top, w = left - right, h = top - bottom }
      end
    end
  end
  bounds[map] = b
  return b or nil
end

local function ZoneLike(map)
  if not (C_Map and C_Map.GetMapInfo) then return true end
  local ok, info = pcall(C_Map.GetMapInfo, map)
  if not ok or not K.Readable(info) then return true end
  local t = info.mapType
  return type(t) ~= "number" or t >= 3
end

-- all built-in points of a continent as flat world coordinate arrays, parsed once
local function Continent(cont)
  local c = conts[cont]
  if c then return c end
  c = {}
  local e = ns.ClientExp()
  if e <= 2 then
    for x = 0, e do
      local t = ns.SPAWNS[x] and ns.SPAWNS[x][cont]
      for key, str in pairs(t or {}) do
        if ns.BYKEY[key] and type(str) == "string" then
          local arr = c[key] or {}
          for xs, ys in str:gmatch("(%-?%d+),(%-?%d+)") do
            arr[#arr + 1] = tonumber(xs)
            arr[#arr + 1] = tonumber(ys)
          end
          c[key] = arr
        end
      end
    end
  end
  conts[cont] = c
  return c
end

function ns.HasBuiltin()
  if ns.ClientExp() > 2 then return false end
  for x = 0, ns.ClientExp() do
    for _, t in pairs(ns.SPAWNS[x] or {}) do
      if next(t) then return true end
    end
  end
  return false
end

-- the built-in spawn points of one map
function ns.Builtin(map)
  local list = builtin[map]
  if list then return list end
  list = {}
  local b = ns.MapBounds(map)
  if b and ns.db and ns.db.opt.builtin and ZoneLike(map) then
    for key, arr in pairs(Continent(b.cont)) do
      local kind = ns.BYKEY[key].kind
      for j = 1, #arr, 2 do
        local x = (b.left - arr[j + 1]) / b.w
        local y = (b.top - arr[j]) / b.h
        if x > 0 and x < 1 and y > 0 and y < 1 then
          list[#list + 1] = { k = key, kind = kind, x = x, y = y, b = true }
        end
      end
    end
  end
  builtin[map] = list
  return list
end

-- every point of a map: the built-in ones plus the nodes you found that are not one of them
function ns.Points(map)
  local m = merged[map]
  if m then return m end
  m = {}
  local bl = ns.Builtin(map)
  for i = 1, #bl do
    bl[i].node = nil
    m[i] = bl[i]
  end
  for _, n in ipairs(ns.db and ns.db.nodes[map] or {}) do
    local twin
    for i = 1, #bl do
      local p = bl[i]
      if p.k == n.k and not p.node and ns.Dist(map, p.x, p.y, n.x, n.y) <= TWIN then
        twin = p
        break
      end
    end
    if twin then twin.node = n else m[#m + 1] = n end
  end
  merged[map] = m
  return m
end

function ns.InvalidatePoints(map)
  if map then merged[map] = nil else wipe(merged) end
  wipe(miss)
  misses = 0
end

-- the point (built-in or own) that stands for one of your own nodes
function ns.PointOf(map, n)
  for _, p in ipairs(ns.Points(map)) do
    if p == n or p.node == n then return p end
  end
end

function ns.Nearest(map, x, y, key, maxY)
  local best, bd
  for _, p in ipairs(ns.Points(map)) do
    if not key or p.k == key then
      local d = ns.Dist(map, x, y, p.x, p.y)
      if d <= maxY and (not bd or d < bd) then best, bd = p, d end
    end
  end
  return best, bd
end

-- live state ------------------------------------------------------------------------------------
-- seen: when the game named the node up. src: how (mini = its dot on the minimap, the place is
-- known; soft, tip, fail = a node of that kind was near you, the place is a guess).
-- gathered: when you took it (or found it gone).
function ns.State(p)
  local s = live[p]
  if not s then return nil end
  local now = time()
  if s.gathered and now - s.gathered < GATHERED_FOR and (not s.seen or s.seen <= s.gathered) then
    return "gathered", now - s.gathered
  end
  local guess = s.src ~= nil and s.src ~= "mini"
  if s.seen and now - s.seen < (guess and GUESS_FOR or SEEN_FOR) then return "active", now - s.seen, s.src end
  return nil
end

local alerted = setmetatable({}, { __mode = "k" })
local function Alert(p)
  local now = GetTime()
  if alerted[p] and now - alerted[p] < 120 then return end
  alerted[p] = now
  local msg = ns.NodeName(p.k) .. " is up nearby!"
  if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo and ChatTypeInfo.RAID_WARNING then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, "Aurelia: " .. msg, ChatTypeInfo.RAID_WARNING)
  end
  if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
  K.Print(msg)
end

-- returns the point, whether it was green already, and true when the spot is locked (you
-- gathered it a moment ago: whatever still names it is the node fading away)
function ns.MarkPoint(p, quiet, src)
  local now = time()
  local s = live[p] or {}
  if s.gathered and now - s.gathered < (src == "mini" and LOCK_MINI or LOCK) then return nil, false, true end
  local was = ns.State(p) == "active"
  -- a place known from the minimap is not turned into a guess by a later look
  if not (was and s.src == "mini") then s.src = src or "near" end
  s.seen = now
  live[p] = s
  if not quiet and ns.RARE[p.k] and ns.db.opt.alerts then Alert(p) end
  return p, was
end

function ns.MarkSeen(map, x, y, key, maxY, quiet, src)
  local p = ns.Nearest(map, x, y, key, maxY or 30)
  if not p then return nil end
  return ns.MarkPoint(p, quiet, src)
end

-- the node you gathered. Every point of that kind at the spot is gray now (the built-in point
-- and your own node). So is a point of that kind near by that was green: on a guess (the soft
-- target or a tooltip named the node, not its place) up to 60 yd, from the minimap up to 25 yd
-- (the cursor is never exactly on the dot). It was this node, and no green ghost stays behind.
-- Dots you pointed at and never gathered are a few yards off: the ones of this spot are dropped,
-- and a dot gathered for the first time moves to where you stand.
function ns.MarkGathered(map, x, y, key)
  local now, any = time(), nil
  ns.gatherKey, ns.gatherAt = key, now
  local list = ns.db and ns.db.nodes[map]
  if list then
    local moved = false
    for i = #list, 1, -1 do
      local n = list[i]
      if n.k == key then
        local d = ns.Dist(map, x, y, n.x, n.y)
        if (n.n or 0) == 0 and d <= 25 then
          table.remove(list, i)
          moved = true
        elseif n.n == 1 and (n.s or 0) > 1 and d <= 15 then
          n.x, n.y = math.floor(x * 10000 + 0.5) / 10000, math.floor(y * 10000 + 0.5) / 10000
          moved = true
        end
      end
    end
    if moved then ns.InvalidatePoints(map) end
  end
  for _, p in ipairs(ns.Points(map)) do
    if p.k == key then
      local reach = 15
      local st, _, src = ns.State(p)
      if st == "active" then reach = (src ~= nil and src ~= "mini") and 60 or 25 end
      if ns.Dist(map, x, y, p.x, p.y) <= reach then
        local s = live[p] or {}
        s.gathered = now
        live[p] = s
        any = any or p
      end
    end
  end
  return any
end

-- the node is not there (you stood on it and nothing was up): gray like a gathered one
function ns.MarkGone(p)
  local s = live[p] or {}
  s.gathered = time()
  live[p] = s
end

-- best zones for skill-ups (built-in data, the continent you are on) ------------------------------
local zoneCache = {}
function ns.BestZones(kind, limit)
  local rank = ns.Rank(kind)
  local map = ns.PlayerPos()
  if not rank or not map or not ns.SkillGated() or not ns.HasBuiltin() then return {} end
  local cont, m, guard = nil, map, 0
  while m and guard < 8 do
    local ok, info = pcall(C_Map.GetMapInfo, m)
    if not ok or not K.Readable(info) then break end
    if info.mapType == 2 then
      cont = m
      break
    end
    m = info.parentMapID
    guard = guard + 1
  end
  if not cont or not C_Map.GetMapChildrenInfo then return {} end
  local ck = cont .. ":" .. kind .. ":" .. rank
  if zoneCache[ck] then return zoneCache[ck] end
  local okC, kids = pcall(C_Map.GetMapChildrenInfo, cont, 3)
  local out = {}
  if okC and K.Readable(kids) then
    for _, z in ipairs(kids) do
      if K.Readable(z) and type(z.mapID) == "number" then
        local c, per = 0, {}
        for _, pt in ipairs(ns.Builtin(z.mapID)) do
          if pt.kind == kind then
            local col = ns.SkillColor(ns.BYKEY[pt.k].skill, rank)
            if col == "orange" or col == "yellow" then
              c = c + 1
              per[pt.k] = (per[pt.k] or 0) + 1
            end
          end
        end
        if c > 0 then
          local top, tn = nil, 0
          for k, n in pairs(per) do
            if n > tn then top, tn = k, n end
          end
          out[#out + 1] = { map = z.mapID, name = ns.Str(z.name) or ns.MapName(z.mapID), count = c, top = top }
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.count > b.count end)
  while #out > (limit or 5) do table.remove(out) end
  zoneCache[ck] = out
  return out
end

-- tooltips --------------------------------------------------------------------------------------
local function Lines(tt)
  local out = {}
  local okN, name = pcall(function() return tt:GetName() end)
  local okL, n = pcall(function() return tt:NumLines() end)
  if not okN or not name or not okL then return out end
  for i = 1, (tonumber(n) or 0) do
    local fs = _G[name .. "TextLeft" .. i]
    if fs then
      local ok, t = pcall(fs.GetText, fs)
      t = ok and ns.Str(t)
      if t then
        for part in t:gmatch("[^\n]+") do out[#out + 1] = K.Plain(part) end
      end
    end
  end
  return out
end

-- the tooltip of Blizzard's tracking dots on the minimap: the cursor is on the dot, so the place
-- is known to a few pixels. The spawn point under the dot turns green. A dot with no spawn point
-- under it (the built-in data does not know every spot) becomes a node of your own right there,
-- with its own green frame around the dot: never the neighbour spawn point. Only when the tooltip
-- text is new, so a tooltip that lingers while the mouse moves on adds nothing.
local function OwnGuess(map, x, y, key, maxY)
  local best, bd
  for _, p in ipairs(ns.Points(map)) do
    if p.k == key and not p.b and (p.n or 0) == 0 then
      local d = ns.Dist(map, x, y, p.x, p.y)
      if d <= maxY and (not bd or d < bd) then best, bd = p, d end
    end
  end
  return best
end

local function OnMinimapTip(tt, lines, mayRecord)
  local map, px, py = ns.PlayerPos()
  if not map then return end
  local w, h = ns.MapSize(map)
  if not w then return end
  local okC, cx, cy = pcall(GetCursorPosition)
  if not okC or type(cx) ~= "number" then return end
  local s = Minimap:GetEffectiveScale() or 1
  local mx, my = Minimap:GetCenter()
  if not mx or not s or s <= 0 then return end
  local half = (Minimap:GetWidth() or 140) / 2
  local radius = ns.ViewRadius and ns.ViewRadius() or 233
  local e, n = (cx / s - mx) / half * radius, (cy / s - my) / half * radius
  local f = ns.Facing and ns.Facing()
  if f then
    local c, sn = cos(f), sin(f)
    e, n = e * c - n * sn, e * sn + n * c
  end
  local x, y = px + e / w, py - n / h
  -- the dot is about a tenth of the view radius wide and the cursor is somewhere on it: that is
  -- the tolerance, not more, so the frame that turns green is the one of that dot
  local tol = math.max(10, radius * 0.07)
  local changed, known = false, false
  lines = lines or Lines(tt)
  for _, line in ipairs(lines) do
    local def = ns.DefByName(line)
    if def then
      known = true
      local p, was, locked = ns.MarkSeen(map, x, y, def.key, tol, false, "mini")
      if not p and not locked then
        -- a dot you pointed at before sits where the cursor was then: a few pixels off
        local q = OwnGuess(map, x, y, def.key, tol * 1.6)
        if not q and mayRecord then
          local node = ns.Record(map, x, y, def.key, def.kind, false)
          q = node and ns.PointOf(map, node)
        end
        if q then p, was = ns.MarkPoint(q, false, "mini") end
      end
      if p and not was then changed = true end
      ns.Diag(format('minimap dot "%s": %s', line,
        p and "green" or (locked and "the spot you just gathered, ignored" or "no place for it")))
    end
  end
  if not known and lines[1] then ns.Diag(format('minimap tooltip "%s": not a herb or vein I know', lines[1])) end
  if changed then ns.Changed() end
end

-- the game changes the text of a shown tooltip when the mouse moves to another dot: look again
local lastTip
function ns.PollMinimapTip()
  if not ns.db or not GameTooltip:IsShown() then
    lastTip = nil
    return
  end
  local okO, owner = pcall(function() return GameTooltip:GetOwner() end)
  if not okO or owner ~= Minimap then
    lastTip = nil
    return
  end
  local lines = Lines(GameTooltip)
  local key = table.concat(lines, "\n")
  if key == lastTip then return end
  lastTip = key
  OnMinimapTip(GameTooltip, lines, true)
end

local tipBusy = false
local function OnTooltipShow(tt)
  if tipBusy or not ns.db then return end
  local okO, owner = pcall(function() return tt:GetOwner() end)
  owner = okO and owner or nil
  if type(owner) == "table" and owner.node then return end
  if owner ~= nil and owner == Minimap then
    local lines = Lines(tt)
    lastTip = table.concat(lines, "\n")
    OnMinimapTip(tt, lines, true)
    return
  end
  local okU, unit = pcall(function()
    local _, u = tt:GetUnit()
    return u
  end)
  if okU and unit then return end
  local okI, item = pcall(function() return tt:GetItem() end)
  if okI and item then return end
  local name = ns.TooltipNode()
  local def = ns.DefByName(name)
  local world = owner == nil or owner == UIParent or owner == _G.WorldFrame
  if not def then
    if world and name and #name <= 48 then
      ns.Diag(format('world tooltip "%s": not a herb or vein I know', K.Plain(name)))
    end
    return
  end
  local map, px, py = ns.PlayerPos()
  local count = 0
  if map then
    -- the node under the mouse can be anywhere in sight. It is surely the one spawn point of
    -- that kind near you; else the only one within 120 yd that is not gathered, or the nearest
    -- of them when it is clearly nearer than the next. Otherwise nobody can tell which.
    local near, only, cands = 0, nil, {}
    for _, q in ipairs(ns.Points(map)) do
      if q.k == def.key then
        count = count + 1
        local d = ns.Dist(map, px, py, q.x, q.y)
        if d <= 45 then
          near = near + 1
          only = q
        end
        if d <= 120 and ns.State(q) ~= "gathered" then cands[#cands + 1] = { q = q, d = d } end
      end
    end
    table.sort(cands, function(a, b) return a.d < b.d end)
    local pick
    if near == 1 then
      pick = only
    elseif #cands == 1 or (#cands > 1 and cands[1].d <= 0.6 * cands[2].d) then
      pick = cands[1].q
    end
    -- (the tooltip of the world itself, not the one of another addon's pin)
    if world then
      local told
      if pick then
        local p, was, locked = ns.MarkPoint(pick, false, "tip")
        if p and not was then ns.Changed() end
        told = locked and "the spot you just gathered, ignored"
          or format("its spawn point %d yd from you is green", math.floor(ns.Dist(map, px, py, pick.x, pick.y) + 0.5))
      elseif #cands == 0 then
        told = "no spawn point of it within 120 yd"
      else
        told = format("%d spawn points of it near, cannot tell which (its yellow dot on the minimap tells)", #cands)
      end
      ns.Diag(format('world tooltip "%s": %s', def.name, told))
    end
  end
  if not ns.db.opt.worldTip then return end
  local line, c = ns.SkillLine(def.key, def.kind)
  if not line and count == 0 then return end
  tipBusy = true
  if line then tt:AddLine(line, c[1], c[2], c[3]) end
  if count > 0 then tt:AddLine(format("Aurelia: %d known in this zone", count), K.C.dim[1], K.C.dim[2], K.C.dim[3]) end
  tt:Show()
  tipBusy = false
end

-- soft target (clients with interact targeting): the game picks a herb or vein within its reach
-- by itself and puts an icon above it (on a name plate). It names the node, not where it is.
local function Call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, v = pcall(fn, ...)
  if ok and v ~= nil and not K.Secret(v) then return v end
  return nil
end

-- what the interact target is: the node (nil when it is no herb or vein), its name and what
-- kind of thing it is ("GameObject 1621"). Name and kind are both nil when there is no target.
function ns.SoftNode()
  local name = ns.Str(Call(_G.UnitName, "softinteract"))
  local guid = ns.Str(Call(_G.UnitGUID, "softinteract"))
  if not name and not guid then return nil end
  local what
  if guid then
    local id = guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    what = (guid:match("^(%a+)") or "?") .. (id and (" " .. id) or "")
  end
  return (name and ns.DefByName(name) or nil), name, what
end

-- the name plate of the interact target (asked for directly, else found in the list of plates)
function ns.SoftPlate()
  local NP = _G.C_NamePlate
  if type(NP) ~= "table" then return nil end
  local plate = Call(NP.GetNamePlateForUnit, "softinteract")
  if type(plate) == "table" then return plate end
  local list = Call(NP.GetNamePlates)
  local same = _G.UnitIsUnit
  if type(list) ~= "table" or type(same) ~= "function" then return nil end
  local ok, found = pcall(function()
    for _, pl in pairs(list) do
      local tok = pl.namePlateUnitToken
      if type(tok) == "string" and same(tok, "softinteract") then return pl end
    end
  end)
  if ok and type(found) == "table" then return found end
  return nil
end

function ns.PlateName(plate)
  local ok, t = pcall(function()
    local fs = plate.UnitFrame and plate.UnitFrame.name
    return fs and fs:GetText()
  end)
  return ok and ns.Str(t) or nil
end

local SOFT_CVARS = { "SoftTargetInteract", "SoftTargetInteractArc", "SoftTargetInteractRange", "SoftTargetIconInteract",
  "SoftTargetIconGameObject" }
function ns.SoftCVars()
  local out = {}
  for _, k in ipairs(SOFT_CVARS) do
    out[#out + 1] = k:sub(11) .. " " .. tostring(Call(_G.GetCVar, k))
  end
  return table.concat(out, ", ")
end

local function SoftReach()
  local ok, v = pcall(GetCVar, "SoftTargetInteractRange")
  v = ok and tonumber(v) or nil
  if not v or v < 5 then v = 30 end
  return v + 10
end

-- A point of that kind in reach that is green already is that node; else the nearest spawn
-- point of that kind in reach turns green, as a guess. When the nearest one is the spot you just
-- gathered, it is the node fading away and nothing turns green. With no spawn point of that kind
-- in reach the node is still led to on the screen (Feet.lua), by its name plate.
local function OnSoftTarget()
  if not ns.db then return end
  local def, name, what = ns.SoftNode()
  if not name and not what then return end
  if not def then
    local plate = ns.SoftPlate()
    local pn = plate and ns.PlateName(plate) or nil
    def = pn and ns.DefByName(pn) or nil
    name = name or pn
  end
  local tag = format('interact target "%s" (%s)', name or "no name", what or "?")
  if not def then
    ns.Diag(tag .. ": not a herb or vein I know")
    return
  end
  local map, px, py = ns.PlayerPos()
  if not map then
    ns.Diag(tag .. ": your position is not readable here")
    return
  end
  local reach = SoftReach()
  local best, bd, green, gd
  for _, q in ipairs(ns.Points(map)) do
    if q.k == def.key then
      local d = ns.Dist(map, px, py, q.x, q.y)
      if d <= reach then
        if not bd or d < bd then best, bd = q, d end
        if ns.State(q) == "active" and (not gd or d < gd) then green, gd = q, d end
      end
    end
  end
  local pick = green or best
  if not pick then
    ns.Diag(format("%s: no spawn point of it within %d yd, led to on the screen only", tag, reach))
    return
  end
  local p, was, locked = ns.MarkPoint(pick, false, "soft")
  ns.Diag(tag .. (locked and ": the spot you just gathered, ignored"
    or format(": its spawn point %d yd from you is green", math.floor((green and gd or bd) + 0.5))))
  if p and not was then ns.Changed() end
end
ns.OnSoftTarget = OnSoftTarget

local hookedTip = false
function ns.HookTooltip()
  if hookedTip then return end
  hookedTip = true
  GameTooltip:HookScript("OnShow", OnTooltipShow)
  local soft = CreateFrame("Frame")
  K.On(soft, "PLAYER_SOFT_INTERACT_CHANGED")
  soft:SetScript("OnEvent", OnSoftTarget)
  ns.SoftTargeting()
end

-- clients with interact targeting: let the game pick up herbs and veins around you (all around,
-- as far as it allows) so they turn green by themselves as you pass. Option softAuto.
function ns.SoftTargeting()
  if ns.db.opt.softAuto == false or not (SetCVar and GetCVar) then return end
  local function set(k, v)
    local ok, cur = pcall(GetCVar, k)
    if ok and cur ~= nil and tostring(cur) ~= v then pcall(SetCVar, k, v) end
  end
  local ok, cur = pcall(GetCVar, "SoftTargetInteract")
  if not ok or cur == nil then return end
  set("SoftTargetInteract", "3")
  set("SoftTargetInteractArc", "2")
  set("SoftTargetInteractRange", "45")
  set("SoftTargetIconInteract", "1")
  set("SoftTargetIconGameObject", "1")
end
