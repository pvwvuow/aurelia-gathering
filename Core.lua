-- Aurelia Gathering: the data side. Notices every herb and ore you gather (any client, any game
-- language), remembers where the node was, counts the session (items, value, skill-ups) and reads
-- your Herbalism and Mining skill. Spawns.lua knows the built-in spawn points and the live state,
-- Route.lua the routes, Pins.lua draws, UI.lua is the panel and the window, Brain.lua learns from
-- every gather (ns.OnGathered).
local ADDON, ns = ...
local K = ns.K
ns.title = "Aurelia: Gathering"

local floor, max, abs, sqrt = math.floor, math.max, math.abs, math.sqrt

local db, cur
local MERGE = 15 -- yards: two gathers this close are the same spawn point
local IDLE = 300 -- a pause longer than this does not count as gathering time
local NEW_AFTER = 1800 -- a gather after a break this long starts a new session

local function NewSession()
  return { start = time(), last = 0, active = 0, nodes = 0, herb = 0, ore = 0, items = {}, skill = {} }
end

local DEFAULTS = {
  v = 1,
  opt = {
    minimap = { angle = 200, hide = false, stamp = 0 },
    mmPins = true, mapPins = true, worldTip = true, hud = true, hudAuto = true,
    herb = true, ore = true, gray = true, pin = 14, builtin = true, alerts = true,
    arrow = true, routeMini = true, routeMap = true, routeSkill = true, routeReverse = false,
    partyShare = true,
    hide = {},
  },
  nodes = {}, alias = {}, names = {}, chars = {}, routes = {}, hudPos = {}, winPos = {}, arrowPos = {},
}

local function Str(v)
  if type(v) == "string" and v ~= "" and not K.Secret(v) then return v end
end
ns.Str = Str

-- spells --------------------------------------------------------------------------------------
local function SpellName(id)
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, id)
    if ok and Str(n) then return n end
  end
  if GetSpellInfo then
    local ok, n = pcall(GetSpellInfo, id)
    if ok and Str(n) then return n end
  end
end
ns.SpellName = SpellName

local GATHER = {}
for kind, ids in pairs(ns.GATHER) do
  for _, id in ipairs(ids) do GATHER[id] = kind end
end

local spellNames
local function KindByName(name)
  if not spellNames then
    local h, o = SpellName(2366), SpellName(2575)
    if not h and not o then return nil end
    spellNames = {}
    if h then spellNames[h] = "herb" end
    if o then spellNames[o] = "ore" end
  end
  return spellNames[name]
end

local function KindOf(v)
  if v == nil or K.Secret(v) then return nil end
  if type(v) == "number" then
    local k = GATHER[v]
    if k then return k end
    local n = SpellName(v)
    return n and KindByName(n) or nil
  elseif type(v) == "string" then
    return KindByName(v)
  end
end

-- position --------------------------------------------------------------------------------------
local function XY(v)
  if type(v) ~= "table" or not K.Readable(v) then return nil end
  local ok, x, y = pcall(function()
    if v.GetXY then return v:GetXY() end
    return v.x, v.y
  end)
  if ok and type(x) == "number" and type(y) == "number" and not K.Secret(x) and not K.Secret(y) then return x, y end
end
ns.XY = XY

-- map, x, y (0..1) of the player, or nothing (instances, loading screens)
function ns.PlayerPos()
  if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
  local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
  if not ok or type(map) ~= "number" or K.Secret(map) then return nil end
  local okP, p = pcall(C_Map.GetPlayerMapPosition, map, "player")
  if not okP then return nil end
  local x, y = XY(p)
  if not x or x <= 0 or y <= 0 or x >= 1 or y >= 1 then return nil end
  return map, x, y
end

-- width and height of a map in yards (the same way HereBeDragons measures it)
local sizes = {}
function ns.MapSize(map)
  if not map then return nil end
  local s = sizes[map]
  if s ~= nil then
    if s then return s[1], s[2] end
    return nil
  end
  local w, h
  if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
    local ok1, _, a = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(0, 0))
    local ok2, _, b = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(1, 1))
    if ok1 and ok2 then
      local ax, ay = XY(a)
      local bx, by = XY(b)
      if ax and bx then w, h = abs(ay - by), abs(ax - bx) end
    end
  end
  if (not w or w < 1) and C_Map and C_Map.GetMapWorldSize then
    local ok, x, y = pcall(C_Map.GetMapWorldSize, map)
    if ok and type(x) == "number" and type(y) == "number" and not K.Secret(x) then w, h = x, y end
  end
  if w and h and w >= 1 and h >= 1 then
    sizes[map] = { w, h }
    return w, h
  end
  sizes[map] = false
end

function ns.Dist(map, x1, y1, x2, y2)
  local w, h = ns.MapSize(map)
  if not w then w, h = 2500, 2500 end
  local dx, dy = (x1 - x2) * w, (y1 - y2) * h
  return sqrt(dx * dx + dy * dy)
end

local mapNames = {}
function ns.MapName(map)
  if not map then return "?" end
  local n = mapNames[map]
  if n then return n end
  if C_Map and C_Map.GetMapInfo then
    local ok, info = pcall(C_Map.GetMapInfo, map)
    if ok and K.Readable(info) and Str(info.name) then n = info.name end
  end
  n = n or ("Map " .. tostring(map))
  mapNames[map] = n
  return n
end

-- client, skill ----------------------------------------------------------------------------------
local exp
function ns.ClientExp()
  if exp then return exp end
  local ok, v = pcall(function() return GetExpansionLevel and GetExpansionLevel() end)
  if ok and type(v) == "number" and not K.Secret(v) then
    exp = v
  else
    local okB, _, _, _, iface = pcall(GetBuildInfo)
    iface = okB and tonumber(iface) or 0
    exp = (iface >= 100000) and 99 or (floor(iface / 10000) - 1)
  end
  if exp >= 10 then exp = 99 end
  if exp < 0 then exp = 0 end
  return exp
end

-- Classic-style clients (up to Mists) gate nodes by skill; Retail does not.
function ns.SkillGated() return ns.ClientExp() <= 4 end

ns.COLOR = {
  red = { 1, 0.3, 0.25 }, orange = { 1, 0.5, 0.15 }, yellow = { 1, 0.9, 0.2 },
  green = { 0.35, 0.85, 0.35 }, gray = { 0.58, 0.58, 0.58 },
}
ns.COLORTEXT = {
  red = "needs more skill", orange = "skill-up every time", yellow = "skill-up likely",
  green = "skill-up now and then", gray = "no skill-up",
}

function ns.SkillColor(req, rank)
  if type(req) ~= "number" or type(rank) ~= "number" then return nil end
  if rank < req then return "red" end
  if rank < req + 25 then return "orange" end
  if rank < req + 50 then return "yellow" end
  if rank < req + 100 then return "green" end
  return "gray"
end

function ns.Rank(kind)
  local s = cur and cur.skills and cur.skills[kind]
  return s and s.rank or nil
end

function ns.ReadSkills()
  if not cur then return end
  local got = {}
  if GetProfessions and GetProfessionInfo then
    local ok, a, b, c, d, e = pcall(GetProfessions)
    if ok then
      for _, ix in pairs({ a, b, c, d, e }) do
        local okI, name, _, rank, maxRank, _, _, line = pcall(GetProfessionInfo, ix)
        if okI and not K.Secret(line) and not K.Secret(rank) then
          local kind = (line == 182 and "herb") or (line == 186 and "ore") or (Str(name) and ns.SKILLNAME[name]) or nil
          if kind and type(rank) == "number" then
            got[kind] = { rank = rank, max = tonumber(maxRank) or 0, name = Str(name) }
          end
        end
      end
    end
  end
  if (not got.herb or not got.ore) and GetNumSkillLines and GetSkillLineInfo then
    local okN, n = pcall(GetNumSkillLines)
    for i = 1, (okN and tonumber(n) or 0) do
      local okL, name, header, _, rank, _, _, maxRank = pcall(GetSkillLineInfo, i)
      if okL and not header and Str(name) and type(rank) == "number" and not K.Secret(rank) then
        local kind = ns.SKILLNAME[name]
        if kind and not got[kind] then got[kind] = { rank = rank, max = tonumber(maxRank) or 0, name = name } end
      end
    end
  end
  -- a collapsed skill list hides the lines: keep what was read before
  for kind, v in pairs(cur.skills or {}) do
    if not got[kind] then got[kind] = v end
  end
  cur.skills = got
  local ss = cur.session.skill
  for kind, v in pairs(got) do
    if not ss[kind] then ss[kind] = { from = v.rank } end
    ss[kind].now = v.rank
  end
end

-- names -----------------------------------------------------------------------------------------
function ns.NodeName(key)
  local n = db and db.names[key]
  if n then return n end
  local d = ns.BYKEY[key]
  if d then return d.name end
  return (tostring(key):gsub("^[ni]:", ""))
end

local english = { enUS = true, enGB = true }
local function Learn(name, def)
  if not name or not def then return end
  local l = name:lower()
  if l == def.name:lower() or ns.BYNAME[l] then return end
  db.alias[l] = def.key
  local okL, loc = pcall(GetLocale)
  if not (okL and english[loc]) then db.names[def.key] = name end
end

-- the node definition for a node name and/or the items it gave
function ns.DefFor(name, items, kind)
  if Str(name) then
    local l = name:lower()
    local key = db and db.alias[l]
    if key and ns.BYKEY[key] then return ns.BYKEY[key] end
    local d = ns.BYNAME[l]
    if d then return d end
  end
  for _, it in ipairs(items or {}) do
    local best
    for _, d in ipairs(ns.BYITEM[it[1]] or {}) do
      if (not kind or d.kind == kind) and (not best or d.skill < best.skill) then best = d end
    end
    if best then return best end
  end
end

function ns.DefByName(name)
  if not Str(name) then return nil end
  return ns.DefFor(K.Plain(name), nil, nil)
end

function ns.SkillLine(key, kind)
  local def = ns.BYKEY[key]
  if not def or not ns.SkillGated() then return nil end
  local prof = ns.KindName and ns.KindName(def.kind) or def.kind
  local rank = ns.Rank(def.kind)
  if not rank then return format("Requires %s %d", prof, def.skill), K.C.dim end
  local col = ns.SkillColor(def.skill, rank)
  return format("%s %d  -  you %d  -  %s: %s", prof, def.skill, rank, col, ns.COLORTEXT[col]), ns.COLOR[col]
end

-- prices ----------------------------------------------------------------------------------------
function ns.Price(id)
  if TSM_API and TSM_API.GetCustomPriceValue then
    local ok, v = pcall(TSM_API.GetCustomPriceValue, "DBMarket", "i:" .. id)
    if ok and type(v) == "number" and v > 0 then return v, "TSM" end
  end
  local A = Auctionator and Auctionator.API and Auctionator.API.v1
  if A and A.GetAuctionPriceByItemID then
    local ok, v = pcall(A.GetAuctionPriceByItemID, "Aurelia Gathering", id)
    if ok and type(v) == "number" and v > 0 then return v, "Auctionator" end
  end
  local ok, _, _, _, _, _, _, _, _, _, _, sell = pcall(K.ItemInfo, id)
  if ok and type(sell) == "number" and sell > 0 and not K.Secret(sell) then return sell, "vendor" end
  return 0, nil
end

-- nodes you found yourself ----------------------------------------------------------------------
local function Record(map, x, y, key, kind, gathered)
  local list = db.nodes[map]
  if not list then
    list = {}
    db.nodes[map] = list
  end
  local best, bestD
  for _, n in ipairs(list) do
    if n.k == key then
      local d = ns.Dist(map, x, y, n.x, n.y)
      if d <= MERGE and (not bestD or d < bestD) then best, bestD = n, d end
    end
  end
  local now = time()
  if best then
    if gathered then best.n = (best.n or 0) + 1 end
    best.s = (best.s or 0) + 1
    best.t = now
    return best
  end
  local n = { x = floor(x * 10000 + 0.5) / 10000, y = floor(y * 10000 + 0.5) / 10000, k = key, kind = kind,
    n = gathered and 1 or 0, s = 1, t = now }
  list[#list + 1] = n
  if #list > 3000 then table.remove(list, 1) end
  if ns.InvalidatePoints then ns.InvalidatePoints(map) end
  return n
end
ns.Record = Record

function ns.DeleteMap(map)
  if map then db.nodes[map] = nil end
  if ns.InvalidatePoints then ns.InvalidatePoints(map) end
  ns.Changed()
end

function ns.DeleteNode(map, node)
  local list = map and db.nodes[map]
  if not list then return end
  for i = #list, 1, -1 do
    if list[i] == node then table.remove(list, i) end
  end
  if ns.InvalidatePoints then ns.InvalidatePoints(map) end
  ns.Changed()
end

function ns.DeleteAll()
  wipe(db.nodes)
  if ns.InvalidatePoints then ns.InvalidatePoints() end
  ns.Changed()
end

-- key -> { kind, count, maps, map, top } over every map
function ns.WhereIndex()
  local idx = {}
  for map, list in pairs(db.nodes) do
    local per = {}
    for _, n in ipairs(list) do
      per[n.k] = (per[n.k] or 0) + 1
      if not idx[n.k] then idx[n.k] = { kind = n.kind, count = 0, maps = 0, best = 0 } end
    end
    for k, c in pairs(per) do
      local w = idx[k]
      w.count, w.maps = w.count + c, w.maps + 1
      if c > w.best then w.best, w.map = c, map end
    end
  end
  for _, w in pairs(idx) do w.top = ns.MapName(w.map) end
  return idx
end

function ns.ZoneRows()
  local out = {}
  for map, list in pairs(db.nodes) do
    local h, o = 0, 0
    for _, n in ipairs(list) do
      if n.kind == "ore" then o = o + 1 else h = h + 1 end
    end
    if h + o > 0 then out[#out + 1] = { map = map, name = ns.MapName(map), herb = h, ore = o } end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

function ns.GuideRows(kind)
  local rows, where = {}, ns.WhereIndex()
  if ns.SkillGated() then
    local e = ns.ClientExp()
    for _, d in ipairs(ns.NODES) do
      if d.kind == kind and d.exp <= e then rows[#rows + 1] = { key = d.key, def = d, where = where[d.key] } end
    end
  else
    for key, w in pairs(where) do
      if w.kind == kind then rows[#rows + 1] = { key = key, def = ns.BYKEY[key], where = w } end
    end
    table.sort(rows, function(a, b) return ns.NodeName(a.key) < ns.NodeName(b.key) end)
  end
  return rows
end

-- advice per profession: what to gather now, when to see the trainer
function ns.Advice(kind)
  local prof = ns.KindName and ns.KindName(kind) or kind
  local s = cur.skills[kind]
  if not s then
    return prof, "This character has no " .. prof .. " (or the skill list was collapsed: open it once)."
  end
  local head = format("%s %d / %d", prof, s.rank, s.max)
  if not ns.SkillGated() then
    return head, "Nodes on this client need no skill level. The list shows what you have gathered and where."
  end
  local e, orange, yellow, nextRed = ns.ClientExp(), {}, {}, nil
  for _, d in ipairs(ns.NODES) do
    if d.kind == kind and d.exp <= e then
      local c = ns.SkillColor(d.skill, s.rank)
      if c == "orange" then
        orange[#orange + 1] = ns.NodeName(d.key)
      elseif c == "yellow" then
        yellow[#yellow + 1] = ns.NodeName(d.key)
      elseif c == "red" and not nextRed then
        nextRed = d
      end
    end
  end
  local t = {}
  if #orange > 0 then t[#t + 1] = "Skill-up every time: " .. table.concat(orange, ", ") .. "." end
  if #yellow > 0 then t[#t + 1] = "Skill-up likely: " .. table.concat(yellow, ", ") .. "." end
  if #orange == 0 and #yellow == 0 then t[#t + 1] = "Nothing you can gather gives a sure skill-up: look for the next node below." end
  if nextRed then t[#t + 1] = format("Next new node: %s at %d.", ns.NodeName(nextRed.key), nextRed.skill) end
  if s.max > 0 and s.rank >= s.max then t[#t + 1] = "|cffe6c77aYour skill is at its cap. Visit a trainer for the next rank.|r" end
  return head, table.concat(t, "\n")
end

-- session ---------------------------------------------------------------------------------------
function ns.SessionStats(s)
  s = s or cur.session
  local now = time()
  local act = s.active or 0
  if (s.last or 0) > 0 and now - s.last <= IDLE then act = act + (now - s.last) end
  local value, src, items = 0, nil, {}
  for id, n in pairs(s.items or {}) do
    local p, ps = ns.Price(id)
    value = value + p * n
    src = src or ps
    items[#items + 1] = { id = id, n = n, value = p * n }
  end
  table.sort(items, function(a, b)
    if a.value ~= b.value then return a.value > b.value end
    if a.n ~= b.n then return a.n > b.n end
    return a.id < b.id
  end)
  local hours = max(act, 60) / 3600
  return { active = act, value = value, src = src, items = items,
    nodesPerHour = (s.nodes or 0) / hours, valuePerHour = value / hours }
end

local function Archive(s)
  if s and (s.nodes or 0) > 0 then
    local st = ns.SessionStats(s)
    table.insert(cur.history, 1, { start = s.start, active = st.active, nodes = s.nodes, herb = s.herb, ore = s.ore, value = st.value })
    while #cur.history > 10 do table.remove(cur.history) end
  end
end

function ns.NewSession()
  Archive(cur.session)
  cur.session = NewSession()
  ns.ReadSkills()
  ns.Changed()
end

local function AddToSession(kind, items)
  local now = time()
  if (cur.session.last or 0) > 0 and now - cur.session.last > NEW_AFTER then ns.NewSession() end
  local s = cur.session
  if s.last > 0 and now - s.last <= IDLE then s.active = s.active + (now - s.last) end
  if s.nodes == 0 then s.start = now end
  s.last = now
  s.nodes = s.nodes + 1
  s[kind] = (s[kind] or 0) + 1
  for _, it in ipairs(items or {}) do
    s.items[it[1]] = (s.items[it[1]] or 0) + it[2]
  end
end

-- detection -------------------------------------------------------------------------------------
-- The cast names the node (UNIT_SPELLCAST_SENT target, or the tooltip under the mouse), the
-- position is taken when the cast starts, the loot window gives the items and proves it was a
-- world object. A failed cast (skill too low, interrupted) still marks the node on the map.
-- Starting a cast does not mark any point green: the point nearest to you may be another one,
-- and a green ghost would stay behind when the gathered node turns gray.
local pending
local hookFailed = false

function ns.TooltipNode()
  local fs = _G.GameTooltipTextLeft1
  if not fs or not GameTooltip:IsShown() then return nil end
  local ok, t = pcall(fs.GetText, fs)
  if ok then return Str(t) end
end

local function Finish(p, items, isNode)
  if pending == p then pending = nil end
  local def = ns.DefFor(p.name, items, p.kind)
  local key
  if def then
    key = def.key
    if p.name then Learn(p.name, def) end
  elseif p.name then
    key = "n:" .. p.name:lower()
    db.names[key] = p.name
  elseif items and items[1] then
    key = "i:" .. items[1][1]
  end
  if isNode and key and p.map and p.x then
    Record(p.map, p.x, p.y, key, p.kind, true)
    if ns.MarkGathered then ns.MarkGathered(p.map, p.x, p.y, key) end
  end
  AddToSession(p.kind, items)
  -- what the addon learns from the gather (zone rates, farm goal, group): never in the way of it
  if ns.OnGathered then
    local ok, err = pcall(ns.OnGathered, p, items, isNode, key)
    if not ok then
      ns.Diag("after the gather: " .. tostring(err))
      if not hookFailed then
        hookFailed = true
        K.Print("a helper step after the gather failed (the gather counts). /agwhy shows it: please send it.")
      end
    end
  end
  C_Timer.After(1, function()
    ns.ReadSkills()
    ns.Changed()
  end)
  ns.Changed()
end

local function OnSent(unit, a, b, c)
  if unit ~= "player" then return end
  local kind, name, guid
  if type(c) == "number" then -- unit, target, castGUID, spellID
    kind, name, guid = KindOf(c), Str(a), Str(b)
  else -- older clients: unit, spell, rank, target
    kind, name = KindOf(a), Str(c)
  end
  if not kind then return end
  -- a second click while the loot of the node you just gathered is on its way must not take its
  -- place: that gather would be lost, and the second cast (it fails) would name the spot up again
  if pending and pending.done and not pending.looted and GetTime() - (pending.doneAt or 0) < 3 then return end
  name = name or ns.TooltipNode()
  local map, x, y = ns.PlayerPos()
  pending = { kind = kind, name = name, guid = guid, map = map, x = x, y = y, at = GetTime() }
end

local function Matches(p, ...)
  local guid, kind
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if v ~= nil and not K.Secret(v) then
      if type(v) == "string" and v:find("^Cast%-") then guid = v end
      kind = kind or KindOf(v)
    end
  end
  if kind ~= p.kind then return false end
  if guid and p.guid and guid ~= p.guid then return false end
  return true
end

local function OnSucceeded(unit, ...)
  local p = pending
  if unit ~= "player" or not p or not Matches(p, ...) then return end
  p.done = true
  p.doneAt = GetTime()
  -- no loot window at all (a full bag, an addon that hides it): still count the node
  C_Timer.After(2, function()
    if pending == p and not p.looted then Finish(p, nil, true) end
  end)
end

local function OnFailed(unit, ...)
  local p = pending
  if unit ~= "player" or not p or p.done or not Matches(p, ...) then return end
  pending = nil
  local def = ns.DefFor(p.name, nil, p.kind)
  if def and p.map and p.x then
    Record(p.map, p.x, p.y, def.key, p.kind, false)
    -- the node is right there (you could not gather it): up, but no warning for your own cast
    if ns.MarkSeen then ns.MarkSeen(p.map, p.x, p.y, def.key, 20, true, "fail") end
    ns.Changed()
  end
end

local function ReadLoot()
  local out, source = {}, nil
  local okN, n = pcall(function() return GetNumLootItems and GetNumLootItems() or 0 end)
  for i = 1, (okN and tonumber(n) or 0) do
    local okL, link = pcall(GetLootSlotLink, i)
    local id = okL and not K.Secret(link) and K.IDFromLink(link) or nil
    if id then
      local okI, _, _, qty = pcall(GetLootSlotInfo, i)
      qty = (okI and not K.Secret(qty) and tonumber(qty)) or 1
      out[#out + 1] = { id, qty }
      if not source and GetLootSourceInfo then
        local okS, guid = pcall(GetLootSourceInfo, i)
        if okS then source = Str(guid) end
      end
    end
  end
  return out, source
end

local function OnLoot()
  local p = pending
  if not p or p.looted then return end
  if GetTime() - p.at > 15 then
    pending = nil
    return
  end
  local items, source = ReadLoot()
  if #items == 0 then return end
  p.looted = true
  -- herbs on creatures (Retail) count for the session but are no node on the map
  local isNode = (source == nil) or (source:find("^GameObject") ~= nil)
  Finish(p, items, isNode)
end

-- tracking: Find Herbs / Find Minerals ------------------------------------------------------------
function ns.Trackings()
  local out = {}
  local num, info, M = nil, nil, C_Minimap
  if M and M.GetNumTrackingTypes and M.GetTrackingInfo then
    num, info = M.GetNumTrackingTypes, M.GetTrackingInfo
  elseif GetNumTrackingTypes and GetTrackingInfo then
    num, info = GetNumTrackingTypes, GetTrackingInfo
  end
  if not num then return out end
  local ok, n = pcall(num)
  for i = 1, (ok and tonumber(n) or 0) do
    local okI, a, _, c, _, _, f = pcall(info, i)
    if okI then
      if type(a) == "table" and K.Readable(a) then
        out[#out + 1] = { i = i, name = Str(a.name), active = a.active and true or false, spell = a.spellID }
      elseif type(a) == "string" then
        out[#out + 1] = { i = i, name = Str(a), active = c and true or false, spell = f }
      end
    end
  end
  return out
end

local function IsTrack(t, kind)
  local id = ns.TRACK[kind]
  if t.spell == id then return true end
  local n = SpellName(id)
  return n ~= nil and t.name == n
end

function ns.CurrentTracking()
  for _, t in ipairs(ns.Trackings()) do
    if t.active then
      if IsTrack(t, "herb") then return "herb" end
      if IsTrack(t, "ore") then return "ore" end
    end
  end
end

function ns.CanTrack(kind)
  local id = ns.TRACK[kind]
  if IsPlayerSpell then
    local ok, yes = pcall(IsPlayerSpell, id)
    if ok and yes then return true end
  end
  for _, t in ipairs(ns.Trackings()) do
    if IsTrack(t, kind) then return true end
  end
  return false
end

function ns.SetTracking(kind)
  for _, t in ipairs(ns.Trackings()) do
    if IsTrack(t, kind) then
      local ok
      if C_Minimap and C_Minimap.SetTracking then
        ok = pcall(C_Minimap.SetTracking, t.i, true)
      elseif SetTracking then
        ok = pcall(SetTracking, t.i, true)
      end
      return ok and true or false
    end
  end
  return false
end

function ns.ToggleTracking()
  if InCombatLockdown() then
    K.Print("tracking cannot be switched in combat.")
    return
  end
  local h, o = ns.CanTrack("herb"), ns.CanTrack("ore")
  local want
  if h and o then
    want = (ns.CurrentTracking() == "herb") and "ore" or "herb"
  elseif h then
    want = "herb"
  elseif o then
    want = "ore"
  end
  if not want then
    K.Print("this character has neither Find Herbs nor Find Minerals.")
    return
  end
  if not ns.SetTracking(want) then
    K.Print("this client does not let addons switch tracking: use the tracking menu of the minimap.")
    return
  end
  C_Timer.After(0.7, function()
    if ns.CurrentTracking() ~= want then
      K.Print("the game did not switch tracking (it refuses during a cast or the global cooldown). Click again.")
    end
    if ns.RefreshHUD then ns.RefreshHUD() end
  end)
end

-- events ----------------------------------------------------------------------------------------
function ns.Changed()
  ns.mapDirty = true
  if ns.MapChanged then ns.MapChanged() end
  if ns.RefreshHUD then ns.RefreshHUD() end
  if ns.RefreshWindow then ns.RefreshWindow() end
end

local evf = CreateFrame("Frame")
ns.evFrame = evf
-- UNIT_SPELLCAST_SENT is registered for every unit: not every client filters it by unit
local UNIT_EVENTS = { "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }
local EVENTS = { "UNIT_SPELLCAST_SENT", "LOOT_READY", "LOOT_OPENED", "SKILL_LINES_CHANGED", "CHAT_MSG_SKILL",
  "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_ENTERING_WORLD", "MINIMAP_UPDATE_TRACKING",
  "ADDON_LOADED" }

function ns.RegisterEvents()
  for i = #ns.badEvents, 1, -1 do ns.badEvents[i] = nil end
  for _, e in ipairs(UNIT_EVENTS) do
    local ok = evf.RegisterUnitEvent and pcall(evf.RegisterUnitEvent, evf, e, "player")
    if not ok then K.On(evf, e) end
  end
  K.On(evf, unpack(EVENTS))
end

local skillQueued = false
local function QueueSkills()
  if skillQueued then return end
  skillQueued = true
  C_Timer.After(0.5, function()
    skillQueued = false
    ns.ReadSkills()
    ns.Changed()
  end)
end

local function Login()
  AureliaGatherDB = K.Defaults(AureliaGatherDB, DEFAULTS)
  db = AureliaGatherDB
  ns.db = db
  local key = K.CharKey()
  db.chars[key] = K.Defaults(db.chars[key], { session = NewSession(), history = {}, skills = {} })
  cur = db.chars[key]
  ns.cur = cur
  if (cur.session.last or 0) > 0 and time() - cur.session.last > NEW_AFTER then
    Archive(cur.session)
    cur.session = NewSession()
  end
  ns.RegisterEvents()
  ns.ReadSkills()
  if ns.BuildPins then ns.BuildPins() end
  if ns.BuildUI then ns.BuildUI() end
  if ns.HookTooltip then ns.HookTooltip() end
  C_Timer.After(3, function()
    ns.ReadSkills()
    ns.Changed()
  end)
end

evf:SetScript("OnEvent", function(_, ev, ...)
  if ev == "PLAYER_LOGIN" then
    Login()
  elseif not db then
    return
  elseif ev == "UNIT_SPELLCAST_SENT" then
    OnSent(...)
  elseif ev == "UNIT_SPELLCAST_SUCCEEDED" then
    OnSucceeded(...)
  elseif ev == "UNIT_SPELLCAST_FAILED" or ev == "UNIT_SPELLCAST_INTERRUPTED" then
    OnFailed(...)
  elseif ev == "LOOT_READY" or ev == "LOOT_OPENED" then
    OnLoot()
  elseif ev == "SKILL_LINES_CHANGED" or ev == "CHAT_MSG_SKILL" then
    QueueSkills()
  elseif ev == "ADDON_LOADED" then
    if ... == "Blizzard_WorldMap" and ns.HookMap then ns.HookMap() end
  elseif ev == "MINIMAP_UPDATE_TRACKING" then
    if ns.RefreshHUD then ns.RefreshHUD() end
  else
    ns.routeIdx = nil
    if ns.MapChanged then ns.MapChanged() end
  end
end)
K.On(evf, "PLAYER_LOGIN")
