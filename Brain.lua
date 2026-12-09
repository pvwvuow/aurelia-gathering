-- Aurelia Gathering: the addon thinks along. It learns how long each kind of node takes to come
-- back, notices when others take the nodes of your zone, keeps nodes and gold per hour for every
-- zone you gathered in, remembers where you were attacked, counts a farm goal, tells how many
-- nodes are left to your skill cap, shares gathers and nodes seen up with your group (other
-- Aurelia users), and gives the Find Herbs / Find Minerals switch a key.
local ADDON, ns = ...
local K = ns.K
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil

local function DB(name)
  local db = ns.db
  if not db then return nil end
  if type(db[name]) ~= "table" then db[name] = {} end
  return db[name]
end

local lastSound = -100
local function Say(text, loud)
  if loud then
    if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo and ChatTypeInfo.RAID_WARNING then
      pcall(RaidNotice_AddMessage, RaidWarningFrame, "Aurelia: " .. text, ChatTypeInfo.RAID_WARNING)
    end
    local now = GetTime()
    if now - lastSound >= 20 and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
      lastSound = now
      pcall(PlaySound, SOUNDKIT.RAID_WARNING)
    end
  end
  K.Print(text)
end

-- respawn times ---------------------------------------------------------------------------------
-- A point you (or your group) gathered that is seen up again: the time between is one sample of
-- how long that kind of node takes to come back. The first sight can be late, so it is "about".
local RESPAWN_MIN, RESPAWN_MAX = 60, 3 * 3600
local mine = setmetatable({}, { __mode = "k" }) -- point -> when it was gathered

local function Learn(key, d)
  local r = DB("respawn")
  if not r then return end
  local e = r[key]
  if type(e) ~= "table" then
    e = { n = 0, avg = d }
    r[key] = e
  end
  e.n = min((e.n or 0) + 1, 50)
  e.avg = e.avg + (d - e.avg) / min(e.n, 8)
end

function ns.RespawnOf(key)
  local r = ns.db and ns.db.respawn
  local e = r and r[key]
  if type(e) == "table" and (e.n or 0) >= 1 and type(e.avg) == "number" then return e.avg, e.n end
  return nil
end

-- seconds until a gathered point should be up again (nil when not known)
function ns.RespawnEta(p)
  local g = mine[p]
  local avg = ns.RespawnOf(p.k)
  if not g or not avg then return nil end
  return avg - (time() - g)
end

function ns.RespawnText(p)
  local eta = ns.RespawnEta(p)
  if not eta then return nil end
  local _, n = ns.RespawnOf(p.k)
  if eta <= 0 then return format("Should be back by now (learned from %d)", n) end
  return format("Back in about %s (learned from %d)", K.Duration(eta), n)
end

local baseGathered = ns.MarkGathered
function ns.MarkGathered(map, x, y, key)
  local any = baseGathered(map, x, y, key)
  local now = time()
  if any then mine[any] = now end
  for _, p in ipairs(ns.Points(map)) do
    if p.k == key then
      local s = ns.live[p]
      if s and s.gathered == now then mine[p] = now end
    end
  end
  return any
end

local relaying = false
local baseMarkPoint = ns.MarkPoint
function ns.MarkPoint(p, quiet, src)
  local g = mine[p]
  local wasUp = ns.State(p) == "active"
  local r1, was, locked = baseMarkPoint(p, quiet, src)
  if r1 and not was and not wasUp then
    if g then
      local d = time() - g
      if d >= RESPAWN_MIN and d <= RESPAWN_MAX then Learn(p.k, d) end
      mine[p] = nil
    end
    if src == "mini" and not relaying and ns.ShareSeen then ns.ShareSeen(p) end
  end
  return r1, was, locked
end

-- busy zones ------------------------------------------------------------------------------------
-- A green node you came to and found gone was taken by someone else. When that is 40% of the
-- last nodes of the zone (3 at least, last 20 minutes), the zone is busy: the panel says so and
-- the chat names your best other zone, once.
local CROWD_WINDOW = 1200
local events, tipped = {}, {}

local function Prune(now)
  while events[1] and now - events[1].at > CROWD_WINDOW do table.remove(events, 1) end
end

function ns.Crowd(map)
  Prune(time())
  local t, n = 0, 0
  for _, e in ipairs(events) do
    if e.map == map then
      n = n + 1
      if e.taken then t = t + 1 end
    end
  end
  return t, n
end

function ns.CrowdText(map, short)
  local t, n = ns.Crowd(map)
  if t < 3 or t / n < 0.4 then return nil end
  if short then return format("Busy: %d of %d nodes taken by others", t, n) end
  return format("busy zone: %d of the last %d nodes here were taken by others before you came", t, n)
end

function ns.CrowdCheck(map)
  local txt = map and ns.CrowdText(map)
  if not txt then return end
  local now = time()
  if tipped[map] and now - tipped[map] < CROWD_WINDOW then return end
  tipped[map] = now
  local alt = ns.BestOwnZones(3, map)
  local tail = ""
  if alt[1] then tail = format(" Your best other zone: %s (%d nodes per hour).", alt[1].name, floor(alt[1].nph + 0.5)) end
  K.Print(txt .. "." .. tail)
end

function ns.NoteTaken(p, map)
  if not map then return end
  events[#events + 1] = { at = time(), map = map, taken = true }
  ns.CrowdCheck(map)
end

-- your zones ------------------------------------------------------------------------------------
-- nodes and value per zone, and the time between gathers there (pauses over 5 minutes not)
local lastMap, lastAt

function ns.ZoneRate(map)
  local s = ns.db and ns.db.zstats and ns.db.zstats[map]
  if type(s) ~= "table" or (s.t or 0) < 600 or (s.n or 0) < 5 then return nil end
  local h = s.t / 3600
  return s.n / h, (s.v or 0) / h, s
end

function ns.BestOwnZones(limit, except)
  local out = {}
  for map in pairs(ns.db and ns.db.zstats or {}) do
    if map ~= except then
      local nph, vph = ns.ZoneRate(map)
      if nph then out[#out + 1] = { map = map, name = ns.MapName(map), nph = nph, vph = vph } end
    end
  end
  table.sort(out, function(a, b)
    if a.vph ~= b.vph then return a.vph > b.vph end
    return a.nph > b.nph
  end)
  while #out > (limit or 3) do table.remove(out) end
  return out
end

-- danger ----------------------------------------------------------------------------------------
-- A fight that starts (or a death) while you are out gathering marks the spot. Fights count 1,
-- deaths 2; from 3 on the spot is dangerous: red lines prefer other spots, the label and the
-- map tooltip say so. Kept for 7 days.
local DANGER_R = 30
local DANGER_KEEP = 7 * 86400

function ns.NoteDanger(died)
  local map, x, y = ns.PlayerPos()
  if not map then return nil end
  local s = ns.cur and ns.cur.session
  if not s or time() - (s.last or 0) > 600 then return nil end
  local okI, inst = pcall(function() return IsInInstance() end)
  if okI and inst == true then return nil end
  local all = DB("danger")
  if not all then return nil end
  local list = all[map]
  if type(list) ~= "table" then
    list = {}
    all[map] = list
  end
  local now = time()
  for i = #list, 1, -1 do
    if now - (list[i].t or 0) > DANGER_KEEP then table.remove(list, i) end
  end
  for _, e in ipairs(list) do
    if ns.Dist(map, x, y, e.x, e.y) <= DANGER_R then
      e.n = (e.n or 0) + 1
      if died then e.d = (e.d or 0) + 1 end
      e.t = now
      return e
    end
  end
  local e = { x = floor(x * 10000 + 0.5) / 10000, y = floor(y * 10000 + 0.5) / 10000, n = 1, d = died and 1 or 0, t = now }
  list[#list + 1] = e
  if #list > 200 then table.remove(list, 1) end
  return e
end

-- how dangerous the spot is (0: not)
function ns.DangerAt(map, x, y)
  local d = ns.db and ns.db.danger and ns.db.danger[map]
  if type(d) ~= "table" or not x or not y then return 0 end
  local now, best = time(), 0
  for _, e in ipairs(d) do
    if now - (e.t or 0) <= DANGER_KEEP and ns.Dist(map, x, y, e.x, e.y) <= DANGER_R then
      local v = (e.n or 0) + 2 * (e.d or 0)
      if v > best then best = v end
    end
  end
  return best >= 3 and best or 0
end

-- farm goal -------------------------------------------------------------------------------------
local function ItemName(id)
  local ok, n = pcall(K.ItemInfo, id)
  if ok and type(n) == "string" and not K.Secret(n) then return n end
  return nil
end

function ns.SetGoal(key, count)
  local def = ns.BYKEY[key]
  if not ns.db or not def or not def.item then return false end
  count = max(1, min(1000, floor(tonumber(count) or 20)))
  ns.db.goal = { key = key, item = def.item, count = count, got = 0, at = time() }
  K.Print(format("farm goal: %d %s. The Goal button of the Route tab builds a route through it only.", count,
    ItemName(def.item) or ns.NodeName(key)))
  ns.Changed()
  return true
end

function ns.GoalByName(name, count)
  name = strtrim(tostring(name or ""))
  local l = name:lower()
  if l == "" then
    K.Print("name the herb or ore: /agather goal 20 peacebloom")
    return false
  end
  local def = ns.DefByName(name)
  if not def then
    for _, d in ipairs(ns.NODES or {}) do
      local iname = d.item and ItemName(d.item)
      if (iname and iname:lower() == l) or (type(d.name) == "string" and d.name:lower():find(l, 1, true)) then
        def = d
        break
      end
    end
  end
  if not def then
    K.Print('no herb or ore called "' .. name .. '".')
    return false
  end
  return ns.SetGoal(def.key, count)
end

function ns.ClearGoal()
  if ns.db then ns.db.goal = nil end
  ns.Changed()
end

function ns.GoalText()
  local g = ns.db and ns.db.goal
  if type(g) ~= "table" or not g.key then return nil end
  local name = (g.item and ItemName(g.item)) or ns.NodeName(g.key)
  return format("Goal: %s %d/%d%s", name, min(g.got or 0, g.count or 0), g.count or 0, g.done and "  (done)" or "")
end

local function CountGoal(items)
  local g = ns.db and ns.db.goal
  if type(g) ~= "table" or g.done then return end
  for _, it in ipairs(items or {}) do
    if it[1] == g.item then g.got = (g.got or 0) + (tonumber(it[2]) or 1) end
  end
  if (g.got or 0) >= (g.count or 0) then
    g.done = true
    Say(format("farm goal reached: %d %s.", g.count, ItemName(g.item) or ns.NodeName(g.key)), true)
  end
end

-- skill -----------------------------------------------------------------------------------------
local GAIN = { orange = 1, yellow = 0.75, green = 0.25 }

-- about how many nodes to the skill cap: from this session's skill-ups per node (8 nodes or
-- more), else from the best skill-up color you can gather. Classic-style clients only.
function ns.SkillEta(kind)
  local cur = ns.cur
  local s = cur and cur.skills and cur.skills[kind]
  if not s or not ns.SkillGated() or (s.max or 0) <= 0 or (s.rank or 0) >= s.max then return nil end
  local need = s.max - s.rank
  local rate
  local ss = cur.session and cur.session.skill and cur.session.skill[kind]
  local nodes = cur.session and cur.session[kind] or 0
  if ss and ss.from and nodes >= 8 and s.rank > ss.from then rate = (s.rank - ss.from) / nodes end
  if not rate then
    local e = ns.ClientExp()
    for _, d in ipairs(ns.NODES or {}) do
      if d.kind == kind and d.exp <= e then
        local g = GAIN[ns.SkillColor(d.skill, s.rank) or ""]
        if g and (not rate or g > rate) then rate = g end
      end
    end
  end
  if not rate or rate <= 0 then return nil end
  return ceil(need / rate), s.max
end

local function TrainerNote()
  local cur = ns.cur
  if not cur or not ns.SkillGated() then return end
  if type(cur.trainNote) ~= "table" then cur.trainNote = {} end
  local cap = 300 + 75 * ns.ClientExp()
  for _, kind in ipairs({ "herb", "ore" }) do
    local s = cur.skills and cur.skills[kind]
    if s and (s.max or 0) > 0 and s.max < cap and (s.rank or 0) >= s.max - 5 and cur.trainNote[kind] ~= s.max then
      cur.trainNote[kind] = s.max
      K.Print(format("%s %d/%d: see a trainer soon, the next rank lifts the cap.",
        ns.KindName and ns.KindName(kind) or kind, s.rank, s.max))
    end
  end
end

function ns.GoldMode()
  local h, o = ns.Rank("herb"), ns.Rank("ore")
  if h and not o then return "herb" end
  if o and not h then return "ore" end
  return "both"
end

-- group sharing ---------------------------------------------------------------------------------
-- Other Aurelia users in your party or raid (not in dungeons) get your gathers (that spot is gray
-- for them) and the nodes you see up on the minimap (green for them). Option partyShare.
local PREFIX = "AureliaGath"
local registered = false

local function Register()
  if registered then return true end
  local CI = rawget(_G, "C_ChatInfo")
  local reg = (type(CI) == "table" and CI.RegisterAddonMessagePrefix) or rawget(_G, "RegisterAddonMessagePrefix")
  if type(reg) ~= "function" then return false end
  registered = pcall(reg, PREFIX) and true or false
  return registered
end

local function Yes(name)
  local f = rawget(_G, name)
  if type(f) ~= "function" then return false end
  local ok, v = pcall(f)
  return ok and v and true or false
end

local function Channel()
  if not ns.db or ns.db.opt.partyShare == false then return nil end
  local okI, inst = pcall(function() return IsInInstance() end)
  if okI and inst == true then return nil end
  if Yes("IsInRaid") then return "RAID" end
  if Yes("IsInGroup") then return "PARTY" end
  return nil
end

local function Send(msg)
  local ch = Channel()
  if not ch or not Register() then return false end
  local CI = rawget(_G, "C_ChatInfo")
  local send = (type(CI) == "table" and CI.SendAddonMessage) or rawget(_G, "SendAddonMessage")
  if type(send) ~= "function" then return false end
  return pcall(send, PREFIX, msg, ch) and true or false
end

function ns.ShareGather(map, x, y, key)
  return Send(format("G\t%d\t%d\t%d\t%s", map, floor(x * 10000 + 0.5), floor(y * 10000 + 0.5), tostring(key)))
end

local lastSeen = -100
function ns.ShareSeen(p)
  local now = GetTime()
  if now - lastSeen < 2 then return false end
  local map = ns.PlayerPos()
  if not map or not p.x then return false end
  lastSeen = now
  return Send(format("S\t%d\t%d\t%d\t%s", map, floor(p.x * 10000 + 0.5), floor(p.y * 10000 + 0.5), tostring(p.k)))
end

local function FromMe(sender)
  if type(sender) ~= "string" or K.Secret(sender) then return true end
  local okN, me = pcall(UnitName, "player")
  local short = sender:match("^([^%-]+)")
  return okN and short == me
end

function ns.OnAddonMessage(prefix, msg, channel, sender)
  if prefix ~= PREFIX or type(msg) ~= "string" or K.Secret(msg) or not ns.db then return end
  if ns.db.opt.partyShare == false or FromMe(sender) then return end
  local parts = {}
  for s in (msg .. "\t"):gmatch("([^\t]*)\t") do parts[#parts + 1] = s end
  local t, map, xs, ys, key = parts[1], tonumber(parts[2]), tonumber(parts[3]), tonumber(parts[4]), parts[5]
  if (t ~= "G" and t ~= "S") or not map or not xs or not ys or not key or key == "" then return end
  if not ns.BYKEY[key] and not key:find("^n:") then return end
  local x, y = xs / 10000, ys / 10000
  if x <= 0 or x >= 1 or y <= 0 or y >= 1 then return end
  relaying = true
  local ok, err = pcall(function()
    if t == "G" then
      -- their gather is no gather of yours: what "you just gathered" stays as it was
      local gk, ga = ns.gatherKey, ns.gatherAt
      ns.MarkGathered(map, x, y, key)
      ns.gatherKey, ns.gatherAt = gk, ga
    else
      ns.MarkSeen(map, x, y, key, 15, false, "mini")
    end
  end)
  relaying = false
  if ok then
    ns.Diag(format("group: %s %s from %s", t == "G" and "gathered" or "seen up", ns.NodeName(key), tostring(sender)))
    ns.Changed()
  else
    ns.Diag("group message failed: " .. tostring(err))
  end
end

-- after every gather (Core.lua) ------------------------------------------------------------------
function ns.OnGathered(p, items, isNode, key)
  local map, now = p.map, time()
  if map then
    local z = DB("zstats")
    local s = z[map]
    if type(s) ~= "table" then
      s = { t = 0, n = 0, v = 0 }
      z[map] = s
    end
    if lastMap == map and lastAt and now - lastAt <= 300 then s.t = (s.t or 0) + (now - lastAt) end
    s.n = (s.n or 0) + 1
    local v = 0
    for _, it in ipairs(items or {}) do
      local okP, pr = pcall(ns.Price, it[1])
      if okP and type(pr) == "number" then v = v + pr * (tonumber(it[2]) or 1) end
    end
    s.v = (s.v or 0) + v
    lastMap, lastAt = map, now
    events[#events + 1] = { at = now, map = map }
  end
  CountGoal(items)
  if isNode and key and map and p.x then ns.ShareGather(map, p.x, p.y, key) end
  C_Timer.After(1.5, TrainerNote)
end

-- the tracking key ------------------------------------------------------------------------------
-- /agather bind <key>: that key clicks this button, the button switches the tracking
local trackBtn = CreateFrame("Button", "AureliaGatherTrackButton", UIParent)
trackBtn:SetSize(1, 1)
trackBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
trackBtn:SetScript("OnClick", function()
  if ns.db then ns.ToggleTracking() end
end)

local TRACK_CMD = "CLICK AureliaGatherTrackButton:LeftButton"
function ns.BindTracking(key)
  if InCombatLockdown() then
    K.Print("key bindings cannot be changed in combat.")
    return false
  end
  local setClick, setB = rawget(_G, "SetBindingClick"), rawget(_G, "SetBinding")
  if type(setClick) ~= "function" or type(setB) ~= "function" then
    K.Print("this client does not let addons set key bindings.")
    return false
  end
  local getKey = rawget(_G, "GetBindingKey")
  if type(getKey) == "function" then
    for _ = 1, 4 do
      local okK, old = pcall(getKey, TRACK_CMD)
      if not okK or type(old) ~= "string" then break end
      pcall(setB, old)
    end
  end
  local ok = true
  if key then ok = pcall(setClick, key:upper(), "AureliaGatherTrackButton", "LeftButton") end
  local save, cur = rawget(_G, "SaveBindings"), rawget(_G, "GetCurrentBindingSet")
  if type(save) == "function" then
    local okC, set = pcall(function() return type(cur) == "function" and cur() or 1 end)
    pcall(save, okC and set or 1)
  end
  if not ok then
    K.Print('the game did not take "' .. tostring(key) .. '" as a key (try ctrl-t or shift-f).')
    return false
  end
  K.Print(key and (key:upper() .. " now switches Find Herbs / Find Minerals.") or "tracking key removed.")
  return true
end

-- events ----------------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
K.On(ev, "PLAYER_REGEN_DISABLED", "PLAYER_DEAD", "CHAT_MSG_ADDON", "PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(_, e, ...)
  if not ns.db then return end
  if e == "PLAYER_REGEN_DISABLED" then
    ns.NoteDanger(false)
  elseif e == "PLAYER_DEAD" then
    ns.NoteDanger(true)
  elseif e == "CHAT_MSG_ADDON" then
    ns.OnAddonMessage(...)
  elseif e == "PLAYER_ENTERING_WORLD" then
    Register()
  end
end)
