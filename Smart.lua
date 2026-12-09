-- Aurelia Gathering: guide lines that help and never nag. They rest where nothing grows (cities,
-- inns, dungeons). Red lines (a spawn point, not a node seen up) follow the tracking you have on,
-- are fainter far away and fade while you stand still. The bags are watched: a word when 2 slots
-- are left for herbs or ore, one warning when they are full, never again until there is room.
local ADDON, ns = ...
local K = ns.K
local floor = math.floor

-- where the lines rest: a dungeon or raid, or a rest area (city, inn). Option quietTown.
function ns.QuietReason()
  local o = ns.db and ns.db.opt
  if not o or o.quietTown == false then return nil end
  local ok, inst, kind = pcall(function() return IsInInstance() end)
  if ok and inst == true and type(kind) == "string" and kind ~= "none" then return "in a dungeon" end
  local rest = rawget(_G, "IsResting")
  if type(rest) == "function" then
    local okR, r = pcall(rest)
    if okR and (r == true or r == 1) then return "in a city or an inn" end
  end
  return nil
end

-- the tracking that is on (Find Herbs or Find Minerals), read every 2 seconds at most
local tracked, trackedAt = nil, -100
function ns.TrackedKind()
  local now = GetTime()
  if now - trackedAt >= 2 then
    trackedAt = now
    local ok, k = pcall(function() return ns.CurrentTracking and ns.CurrentTracking() end)
    tracked = (ok and (k == "herb" or k == "ore")) and k or nil
  end
  return tracked
end

-- red lines lead only to the kind you track: its yellow dots are the ones you can check. With no
-- tracking read (or none on), both kinds.
function ns.RedKindOk(kind)
  local t = ns.TrackedKind()
  return t == nil or kind == nil or kind == t
end

-- standing still: no step of more than a yard for 8 seconds
local IDLE_AFTER = 8
local lmap, lx, ly, movedAt = nil, nil, nil, 0
function ns.Idle(map, x, y)
  if not map or not x or not y then return false end
  local now = GetTime()
  if map ~= lmap or not lx or ns.Dist(map, lx, ly, x, y) > 1 then
    lmap, lx, ly, movedAt = map, x, y, now
    return false
  end
  return now - movedAt >= IDLE_AFTER
end

-- bags ------------------------------------------------------------------------------------------
local function Fn(name)
  local CC = rawget(_G, "C_Container")
  local f = type(CC) == "table" and CC[name] or nil
  if type(f) == "function" then return f end
  f = rawget(_G, name)
  if type(f) == "function" then return f end
  return nil
end

-- the bags you carry (not the bank), and the reagent bag of Retail (it takes herbs and ore)
local function Bags()
  local last = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
  local list = {}
  for b = 0, last do list[#list + 1] = b end
  local E = rawget(_G, "Enum")
  local reagent = type(E) == "table" and type(E.BagIndex) == "table" and E.BagIndex.ReagentBag or nil
  if type(reagent) == "number" and reagent > last then
    list[#list + 1] = reagent
  else
    reagent = nil
  end
  return list, reagent
end

-- a normal bag takes anything; a herb bag (type flag 0x20) herbs, a mining bag (0x400) ore
local function Holds(kind, t, isReagent)
  if isReagent then return true end
  if t == 0 then return true end
  if kind == "herb" then return floor(t / 32) % 2 == 1 end
  if kind == "ore" then return floor(t / 1024) % 2 == 1 end
  return false
end

-- free slots that can take a new stack of herbs or ore; nil when the bags are not readable
function ns.FreeSlots(kind)
  local nf, nslots, info = Fn("GetContainerNumFreeSlots"), Fn("GetContainerNumSlots"), Fn("GetContainerItemInfo")
  local list, reagent = Bags()
  local total, seen = 0, false
  for _, b in ipairs(list) do
    local free, t
    if nf then
      local ok, f2, t2 = pcall(nf, b)
      if ok and type(f2) == "number" and not K.Secret(f2) then free, t = f2, t2 end
    end
    if free == nil and nslots and info then
      local ok, n = pcall(nslots, b)
      n = (ok and type(n) == "number" and not K.Secret(n)) and n or 0
      if n > 0 then
        free = 0
        for s = 1, n do
          local okI, v = pcall(info, b, s)
          if okI and v == nil then free = free + 1 end
        end
      end
      t = 0
    end
    if free then
      seen = true
      local tt = (type(t) == "number" and not K.Secret(t)) and t or 0
      if Holds(kind, tt, b == reagent) then total = total + free end
    end
  end
  return seen and total or nil
end

local KINDTXT = { herb = "herbs", ore = "ore" }
local warned = {}
local lastSound = -100

local function Warn(text)
  if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo and ChatTypeInfo.RAID_WARNING then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, "Aurelia: " .. text, ChatTypeInfo.RAID_WARNING)
  end
  local now = GetTime()
  if now - lastSound >= 20 and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
    lastSound = now
    pcall(PlaySound, SOUNDKIT.RAID_WARNING)
  end
  K.Print(text)
end

-- after every bag change: a word at 2 free slots, one warning at none. Said once; said again only
-- after there was room (4 slots or more). Not in combat (it waits for the next bag change).
function ns.CheckBags()
  local o = ns.db and ns.db.opt
  if not o or o.bagWarn == false then return end
  if InCombatLockdown and InCombatLockdown() then return end
  for _, kind in ipairs({ "herb", "ore" }) do
    if ns.Rank(kind) then
      local free = ns.FreeSlots(kind)
      local st = warned[kind]
      if type(free) == "number" then
        if free <= 0 then
          if st ~= "full" then
            warned[kind] = "full"
            Warn(format("bags full: no room for new %s (stacks you have still fill up).", KINDTXT[kind]))
          end
        elseif free <= 2 then
          if st == nil then
            warned[kind] = "low"
            K.Print(format("%d bag slot%s left for %s.", free, free == 1 and "" or "s", KINDTXT[kind]))
          end
        elseif free >= 4 then
          warned[kind] = nil
        end
      end
    end
  end
end

function ns.BagsFull(kind) return warned[kind] == "full" end

local ev = CreateFrame("Frame")
K.On(ev, "BAG_UPDATE_DELAYED")
ev:SetScript("OnEvent", function()
  if ns.db then ns.CheckBags() end
end)
