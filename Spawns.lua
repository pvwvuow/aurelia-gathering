-- Aurelia Gathering: the built-in spawn points (Nodes*.lua, from the CMaNGOS world databases)
-- and the live state of every point. The game gives addons no list of the yellow tracking dots,
-- so a point turns green (up now) when the game itself names the node: its tooltip when you point
-- at the yellow dot on the minimap or at the node in the world, the soft target when you walk up
-- to it, or the cast when you gather it. It turns gray when it has been gathered.
local ADDON, ns = ...
local K = ns.K
local cos, sin, abs = math.cos, math.sin, math.abs

ns.SPAWNS = ns.SPAWNS or {}
ns.RARE = { blacklotus = true, frostlotus = true, goldenlotus = true, manathistle = true, khoriumvein = true, titaniumvein = true }
local SEEN_FOR = 420 -- seconds a node seen up stays green (someone else may take it)
local GATHERED_FOR = 900

local bounds, conts, builtin, merged = {}, {}, {}, {}
local live = setmetatable({}, { __mode = "k" })
ns.live = live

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
      if p.k == n.k and not p.node and ns.Dist(map, p.x, p.y, n.x, n.y) <= 20 then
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
function ns.State(p)
  local s = live[p]
  if not s then return nil end
  local now = time()
  if s.gathered and now - s.gathered < GATHERED_FOR and (not s.seen or s.seen <= s.gathered) then
    return "gathered", now - s.gathered
  end
  if s.seen and now - s.seen < SEEN_FOR then return "active", now - s.seen end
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

-- returns the point and whether it was green already
function ns.MarkSeen(map, x, y, key, maxY, quiet)
  local p = ns.Nearest(map, x, y, key, maxY or 30)
  if not p then return nil end
  local was = ns.State(p) == "active"
  local s = live[p] or {}
  s.seen = time()
  live[p] = s
  if not quiet and ns.RARE[p.k] and ns.db.opt.alerts then Alert(p) end
  return p, was
end

-- the node you gathered: every point of that kind around you is gray now (the built-in point and
-- your own node of the same spot), so no green ghost stays behind
function ns.MarkGathered(map, x, y, key)
  local now, any = time(), nil
  for _, p in ipairs(ns.Points(map)) do
    if p.k == key and ns.Dist(map, x, y, p.x, p.y) <= 15 then
      local s = live[p] or {}
      s.gathered = now
      live[p] = s
      any = any or p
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

-- the tooltip of Blizzard's tracking dots on the minimap: the cursor is on the dot. A dot with no
-- spawn point near it becomes a new node of your own (only when the tooltip text is new, so a
-- tooltip that lingers while the mouse moves on adds nothing).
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
  local radius = ns.ViewRadius and ns.ViewRadius() or 466
  local e, n = (cx / s - mx) / half * radius, (cy / s - my) / half * radius
  local f = ns.Facing and ns.Facing()
  if f then
    local c, sn = cos(f), sin(f)
    e, n = e * c - n * sn, e * sn + n * c
  end
  local x, y = px + e / w, py - n / h
  -- the cursor is a few pixels off the dot at most: that is the tolerance, not more, so the
  -- frame that turns green is the one around that dot and not a neighbour
  local tol = math.max(12, 3 * radius / half)
  local changed = false
  for _, line in ipairs(lines or Lines(tt)) do
    local def = ns.DefByName(line)
    if def then
      local p, was = ns.MarkSeen(map, x, y, def.key, tol)
      if not p and mayRecord then
        ns.Record(map, x, y, def.key, def.kind, false)
        p, was = ns.MarkSeen(map, x, y, def.key, tol)
      end
      if p and not was then changed = true end
    end
  end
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
  if not def then return end
  local map, px, py = ns.PlayerPos()
  local count = 0
  if map then
    -- the node under the mouse can be anywhere in sight: only when one point of that kind is
    -- near you is it surely that one
    local near, only = 0, nil
    for _, q in ipairs(ns.Points(map)) do
      if q.k == def.key then
        count = count + 1
        if ns.Dist(map, px, py, q.x, q.y) <= 45 then
          near = near + 1
          only = q
        end
      end
    end
    if near == 1 then
      local p, was = ns.MarkSeen(map, only.x, only.y, def.key, 1)
      if p and not was then ns.Changed() end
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

-- soft target (clients with interact targeting): the node you walk up to names itself
local function OnSoftTarget()
  if not ns.db then return end
  local ok, name = pcall(UnitName, "softinteract")
  name = ok and ns.Str(name)
  local def = name and ns.DefByName(name)
  if not def then return end
  local map, px, py = ns.PlayerPos()
  if not map then return end
  local p, was = ns.MarkSeen(map, px, py, def.key, 15)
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
  set("SoftTargetInteractRange", "30")
  set("SoftTargetIconGameObject", "1")
end
