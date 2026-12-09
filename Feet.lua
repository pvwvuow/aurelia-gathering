-- Aurelia Gathering: two guide lines at the feet of your character that lead to the nearest herb
-- or ore that the game has shown you up (its yellow dot on the minimap, the node itself), with
-- the item it gives next to the lines. When several are up, the most valuable one (auction or
-- vendor price, then the skill it needs) gets the green lines and each other one a thin faint
-- gray line. Red (option): also spawn points not seen up. The lines get shorter and thinner as
-- you come closer, and a glow marks the spot when you stand on it.
-- Addons cannot draw in the 3D world: the lines sit where your character stands on the screen
-- (/agather feet <offset> moves them) and point the way relative to where your character faces.
-- The one exact place the game gives is the name plate of its interact target (the icon it puts
-- above a herb or vein in reach): then the lines end right there on the screen.
-- Smart.lua makes them calm: they rest in cities, inns and dungeons, red ones follow the
-- tracking and fade far away or while you stand still, and "(bags full)" is said on the node.
-- Brain.lua: red lines prefer spots where you were not attacked, a green node found gone counts
-- for the busy zone.
local ADDON, ns = ...
local K = ns.K
local sin, rad, sqrt, min, max, floor = math.sin, math.rad, math.sqrt, math.min, math.max, math.floor
local cosf = math.cos

local MAX_RANGE = 600 -- yards: nodes seen up farther away than this are not led to
local OTHERS = 4 -- thin gray lines to the other nodes that are up
local ARRIVE = 3 -- yards: you stand on the node
local NEAR = 15 -- yards: the glow starts to show at the tip
local RED_FAR = 120 -- yards: a red spawn point farther away gets fainter, thinner lines
local GREEN = { 0.3, 1, 0.35 }
local RED = { 1, 0.27, 0.22 }
local GRAY = { 0.75, 0.75, 0.75 }

local f, lineL, lineR, icon, label, glow, tipGlow, mark, markBack, aimLine
local aimMode, aimNote
local softName, softDef, softPlate, aimSrc
local lastLen
local SKILL = { herb = "Herbalism", ore = "Mining" }
local sec, others = {}, {}
local values = {}
local target, targetUp, targetMap, lastPick, acc = nil, false, nil, -1, 0
local shown
local arriveAt, arriveTarget
local GONE_AFTER = 4 -- seconds on the spot with nothing to gather: the node is not there
-- a red spawn point this close: the game picks a node by itself from about 16 yards, so when it
-- names nothing here for a while, the node is not up and the lines go to the next
local EMPTY_NEAR = 11
local EMPTY_AFTER = 3
local emptyTarget, emptyAt
-- the game's interact targeting is on (it names nodes near you by itself)
local function SoftOn()
  if not GetCVar then return false end
  local ok, v = pcall(GetCVar, "SoftTargetInteract")
  return ok and type(v) == "string" and v ~= "" and v ~= "0"
end
local aimNode = {}

local function SetBlend(t)
  pcall(function() t:SetBlendMode("ADD") end)
end

local function HideAll()
  if not f then return end
  lineL:Hide()
  lineR:Hide()
  icon:Hide()
  label:Hide()
  glow:Hide()
  tipGlow:Hide()
  mark:Hide()
  markBack:Hide()
  aimLine:Hide()
  for _, t in ipairs(sec) do t:Hide() end
  shown = nil
end

local function Line(t, ax, ay, bx, by, thick, c, a)
  local dx, dy = bx - ax, by - ay
  local len = sqrt(dx * dx + dy * dy)
  t:ClearAllPoints()
  t:SetSize(max(len, 1), thick)
  t:SetPoint("CENTER", f, "CENTER", (ax + bx) / 2, (ay + by) / 2)
  t:SetRotation(rad(K.Angle(dy, dx)))
  t:SetVertexColor(c[1], c[2], c[3], a)
  t:Show()
end

local function Busy()
  if InCombatLockdown and InCombatLockdown() then return true end
  local ok, v = pcall(function()
    return (UnitOnTaxi and UnitOnTaxi("player")) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
  end)
  return ok and v and true or false
end

local function Casting()
  local ok, a = pcall(function()
    return (UnitCastingInfo and UnitCastingInfo("player")) or (UnitChannelInfo and UnitChannelInfo("player"))
  end)
  return ok and a ~= nil
end

-- "(bags full)" after the name of a node that is up, when the bags cannot take a new stack
local function BagNote(kind)
  if kind and ns.BagsFull and ns.BagsFull(kind) then return "  |cffff5040(bags full)|r" end
  return ""
end

-- "(danger)" after a spawn point where you were attacked before
local function DangerNote(map, p)
  if p and ns.DangerAt and ns.DangerAt(map, p.x, p.y) > 0 then return "  |cffff9040(danger)|r" end
  return ""
end

-- how much a node is worth: the price of its item (TSM, Auctionator or vendor), then its skill
local function Value(p)
  local def = ns.BYKEY[p.k]
  if not def then return 0 end
  local now = GetTime()
  local v = values[p.k]
  if not v or now - v.t > 60 then
    local ok, price = pcall(ns.Price, def.item)
    v = { t = now, v = ((ok and type(price) == "number") and price or 0) * 1000 + def.skill }
    values[p.k] = v
  end
  return v.v
end
ns.NodeValue = Value

-- why a node that is up is not led to (nil: it is). A kind you turned off or hide, or one you
-- cannot gather yet. A node with no skill-up left is led to: it is up, and it is worth its item.
local function NotLed(p)
  local o = ns.db.opt
  if (p.kind == "herb" and not o.herb) or (p.kind == "ore" and not o.ore) or (o.hide and o.hide[p.k]) then
    return "a kind you hide"
  end
  if not ns.RouteUsable(p, false) then return "skill too low" end
  return nil
end

-- spawn points this server does not use: found empty MISS_SKIP times and never gathered there.
-- Kept in the saved variables, so the red lines stop going where nothing ever grows. A point
-- seen up or gathered once is a real spot again.
local MISS_SKIP = 3
local function PointId(p)
  return format("%s:%d:%d", tostring(p.k), floor(p.x * 10000 + 0.5), floor(p.y * 10000 + 0.5))
end
local function Proven(p) return (p.n or 0) > 0 or (p.node ~= nil and (p.node.n or 0) > 0) end
function ns.AddMiss(p)
  if not ns.db then return end
  ns.db.miss = ns.db.miss or {}
  local id = PointId(p)
  ns.db.miss[id] = (ns.db.miss[id] or 0) + 1
end
function ns.Misses(p)
  local m = ns.db and ns.db.miss
  return m and m[PointId(p)] or 0
end
function ns.Skipped(p)
  if Proven(p) then return false end
  return ns.Misses(p) >= MISS_SKIP
end
local function ClearMiss(p)
  local m = ns.db and ns.db.miss
  if m then m[PointId(p)] = nil end
end

-- the most valuable node that is up nearby (green) and the other ones (gray); with the red option
-- the nearest spawn point when nothing is up (of the kind you track, when you track one). A spot
-- where you were attacked counts as half again as far.
local function Pick(map, px, py)
  wipe(others)
  local ups, any, dAny = {}, nil, nil
  for _, p in ipairs(ns.Points(map)) do
    local st = ns.State(p)
    if st == "active" then
      if ns.db.miss then ClearMiss(p) end
      if not NotLed(p) then
        local d = ns.Dist(map, px, py, p.x, p.y)
        if d <= MAX_RANGE then ups[#ups + 1] = { p = p, d = d, v = Value(p) } end
      end
    elseif st ~= "gathered" and ns.Visible(p) and ns.RouteUsable(p, false) and not ns.Skipped(p)
      and (not ns.RedKindOk or ns.RedKindOk(p.kind)) then
      -- a spot you gathered at before is a sure one: it wins over a nearer one never seen
      local d = ns.Dist(map, px, py, p.x, p.y)
      if Proven(p) then d = d * 0.7 end
      if (not dAny or d < dAny) and ns.DangerAt and ns.DangerAt(map, p.x, p.y) > 0 then d = d * 1.5 end
      if not dAny or d < dAny then any, dAny = p, d end
    end
  end
  if #ups > 0 then
    table.sort(ups, function(a, b)
      if a.v ~= b.v then return a.v > b.v end
      return a.d < b.d
    end)
    for i = 2, min(#ups, OTHERS + 1) do others[#others + 1] = ups[i].p end
    return ups[1].p, true
  end
  if ns.db.opt.feetRed and any then return any, false end
  return nil, false
end

-- the herb or vein the game's interact targeting has picked, and where its name plate (the
-- icon above the node) is on the screen, from the feet
local plateWhy
local function PlatePos(plate)
  if plate.IsForbidden and plate:IsForbidden() then
    plateWhy = "the game locks it (forbidden)"
    return nil
  end
  -- the plate itself, else the frame on it (some clients lay out only the inner frame)
  local okU, inner = pcall(function() return plate.UnitFrame end)
  for _, fr in ipairs({ plate, okU and inner or nil }) do
    if type(fr) == "table" and fr.GetCenter then
      local okC, cx, cy = pcall(fr.GetCenter, fr)
      local okS, s = pcall(fr.GetEffectiveScale, fr)
      if okC and okS and type(cx) == "number" and type(cy) == "number" and type(s) == "number" then
        return cx, cy, s
      end
    end
  end
  plateWhy = "it has no place on the screen yet"
  return nil
end

-- where the feet are on the screen, in UIParent units
local function FeetXY()
  local fx, fy = f:GetCenter()
  if not fx then
    fx, fy = UIParent:GetCenter()
    if fy then fy = fy + (tonumber(ns.db.opt.feetY) or -40) end
  end
  return fx, fy
end

local function UIScale()
  local us = UIParent:GetEffectiveScale()
  if type(us) ~= "number" or K.Secret(us) or us <= 0 then us = 1 end
  return us
end

-- the mouse on a herb or vein in the world: the game shows its tooltip, and the cursor is right
-- on the node. That is its exact place on the screen, whichever way the camera looks.
local function CursorAim()
  if not (GameTooltip and GameTooltip:IsShown()) then return nil end
  -- the mouse must be on the world itself (a tooltip fading out while it is on a window is not)
  local wf = rawget(_G, "WorldFrame")
  if wf then
    local foci, focus = rawget(_G, "GetMouseFoci"), rawget(_G, "GetMouseFocus")
    local okF, fo
    if type(foci) == "function" then
      okF, fo = pcall(function() local t = foci() return type(t) == "table" and t[1] or nil end)
    elseif type(focus) == "function" then
      okF, fo = pcall(focus)
    end
    if okF and type(fo) == "table" and fo ~= wf then return nil end
  end
  local okO, owner = pcall(function() return GameTooltip:GetOwner() end)
  owner = okO and owner or nil
  if not (owner == nil or owner == UIParent or owner == _G.WorldFrame) then return nil end
  local okU, unit = pcall(function()
    local _, u = GameTooltip:GetUnit()
    return u
  end)
  if okU and unit then return nil end
  local okI, item = pcall(function() return GameTooltip:GetItem() end)
  if okI and item then return nil end
  local def = ns.DefByName(ns.TooltipNode())
  local gcp = rawget(_G, "GetCursorPosition")
  if not def or type(gcp) ~= "function" then return nil end
  local okC, cx, cy = pcall(gcp)
  if not okC or type(cx) ~= "number" or type(cy) ~= "number" or K.Secret(cx) or K.Secret(cy) then return nil end
  local fx, fy = FeetXY()
  if not fx or not fy then return nil end
  local us = UIScale()
  return def, cx / us - fx, cy / us - fy
end

local function SoftAim()
  softName, softDef, softPlate, aimSrc = nil, false, false, nil
  if not f then return nil end
  local def, name, what = ns.SoftNode()
  local plate = (name or what) and ns.SoftPlate() or nil
  if (name or what) and not def and plate then
    local pn = ns.PlateName(plate)
    def = pn and ns.DefByName(pn) or nil
    name = name or pn
  end
  if name or what then softName, softDef, softPlate = name or what, def ~= nil, plate ~= nil end
  plateWhy = nil
  if def and plate then
    local okC, x, y, s = pcall(PlatePos, plate)
    if not okC then plateWhy = "reading it failed" end
    if okC and type(x) == "number" and type(y) == "number" and type(s) == "number"
      and not (K.Secret(x) or K.Secret(y) or K.Secret(s)) then
      local fx, fy = FeetXY()
      if fx and fy then
        aimSrc = "name plate"
        return def, x * s / UIScale() - fx, y * s / UIScale() - fy
      end
    end
  end
  -- no name plate to aim at: the mouse on the node is as exact
  local cdef, cx, cy = CursorAim()
  if cdef and (not def or cdef.key == def.key) then
    if not softName then softName, softDef = cdef.name or ns.NodeName(cdef.key), true end
    aimSrc = "mouse"
    return cdef, cx, cy
  end
  return def
end

-- how the picked node is led to on the screen: "green"; "gray" with the reason (you cannot
-- gather it yet, or a more valuable node is up); or not at all, with the reason (a kind you
-- hide, or the node you just gathered: it lingers)
local function AimMode(def)
  local o = ns.db.opt
  if (def.kind == "herb" and not o.herb) or (def.kind == "ore" and not o.ore) or (o.hide and o.hide[def.key]) then
    return nil, "a kind you hide"
  end
  if ns.gatherKey == def.key and time() - (ns.gatherAt or 0) < 6 then return nil, "you just gathered it" end
  if ns.SkillGated() then
    local rank = ns.Rank(def.kind)
    if rank and rank < def.skill then
      return "gray", format("needs %s %d, you have %d", SKILL[def.kind] or "skill", def.skill, rank)
    end
  end
  aimNode.k, aimNode.kind = def.key, def.kind
  if target and targetUp and Value(aimNode) < Value(target) then return "gray", "a more valuable node is up" end
  return "green"
end

function ns.FeetTarget() return target, targetUp end
function ns.FeetShown() return shown end
function ns.FeetOthers() return #others end
function ns.FeetAim() return aimMode, aimNote end
function ns.FeetLength() return lastLen end

local function Others(map, px, py, w, h, face, also)
  local used = 0
  for i = (also and 0 or 1), #others do
    local p = i == 0 and also or others[i]
    used = used + 1
    local t = sec[used]
    if not t then
      t = f:CreateTexture(nil, "BORDER")
      t:SetColorTexture(1, 1, 1, 1)
      sec[used] = t
    end
    local east, north = (p.x - px) * w, -(p.y - py) * h
    local dist = sqrt(east * east + north * north)
    local rel = rad(K.Angle(north, east) - 90) - face
    local L = min(130, 30 + dist * 0.9)
    Line(t, 0, 0, -sin(rel) * L, cosf(rel) * L, 1, GRAY, 0.35)
  end
  for i = used + 1, #sec do sec[i]:Hide() end
end

-- the mark above the picked node: the item it gives in a square frame, so it is seen from afar
local function DrawMark(def, ax, ay, now, gray)
  aimNode.k, aimNode.kind = def.key, def.kind
  local c = gray and GRAY or GREEN
  local bob = 3 * sin(now * 4)
  markBack:ClearAllPoints()
  markBack:SetPoint("CENTER", f, "CENTER", ax, ay + 34 + bob)
  markBack:SetVertexColor(c[1], c[2], c[3], gray and 0.6 or 1)
  markBack:Show()
  mark:ClearAllPoints()
  mark:SetPoint("CENTER", f, "CENTER", ax, ay + 34 + bob)
  mark:SetTexture(ns.NodeIcon(aimNode))
  mark:SetDesaturated(gray and true or false)
  mark:Show()
end

-- the lines from the feet to the node on the screen, a pulse on it, its name under the feet
local function DrawAim(def, ax, ay, now, mode, note)
  glow:Hide()
  icon:Hide()
  aimLine:Hide()
  arriveTarget = nil
  local gray = mode ~= "green"
  local c = gray and GRAY or GREEN
  local tx, ty = ax, ay - 10
  local len = sqrt(tx * tx + ty * ty)
  local spread = min(16, max(4, len / 12))
  local pulse = 0.5 + 0.5 * sin(now * 6)
  Line(lineL, -spread, 0, tx, ty, gray and 1 or 2, c, gray and 0.5 or 0.9)
  Line(lineR, spread, 0, tx, ty, gray and 1 or 2, c, gray and 0.5 or 0.9)
  if gray then
    tipGlow:Hide()
  else
    local s = 24 + 10 * pulse
    tipGlow:SetSize(s, s)
    tipGlow:SetVertexColor(GREEN[1], GREEN[2], GREEN[3], 0.45 + 0.45 * pulse)
    tipGlow:ClearAllPoints()
    tipGlow:SetPoint("CENTER", f, "CENTER", tx, ty)
    tipGlow:Show()
  end
  DrawMark(def, ax, ay, now, gray)
  label:ClearAllPoints()
  label:SetPoint("CENTER", f, "CENTER", 0, -18)
  label:SetText(ns.NodeName(def.key) .. (note and (": " .. note) or "") .. (gray and "" or BagNote(def.kind)))
  label:SetTextColor(c[1], c[2], c[3], 1)
  label:Show()
  shown = "aim"
end

local function Update(force)
  local o = ns.db.opt
  if not ns.db.redLines then
    -- 0.12.3: red lines to the nearest spawn point are on again (as in the first versions);
    -- green when the game shows the node is up. Once for everyone, the option turns it off.
    o.feetRed = true
    ns.db.redLines = true
  end
  if not o.feet then
    HideAll()
    return
  end
  local map, px, py = ns.PlayerPos()
  local face = ns.FacingAny()
  if not map or not face or Busy() then
    arriveTarget = nil
    HideAll()
    return
  end
  -- cities, inns and dungeons: nothing grows there, the lines rest (option quietTown)
  if ns.QuietReason and ns.QuietReason() then
    arriveTarget = nil
    HideAll()
    return
  end
  local idle = ns.Idle and ns.Idle(map, px, py) or false
  local now = GetTime()
  if force or not target or targetMap ~= map or now - lastPick > 0.25 then
    target, targetUp = Pick(map, px, py)
    targetMap, lastPick = map, now
  end
  local w, h = ns.MapSize(map)
  local sdef, ax, ay = SoftAim()
  aimMode, aimNote = nil, nil
  if sdef then aimMode, aimNote = AimMode(sdef) end
  local up = target and targetUp and w
  local beside = false
  if sdef and ax and aimMode then
    if aimMode == "green" or not up then
      -- the picked node gets the lines; a node that is up elsewhere a thin gray one
      if up then
        Others(map, px, py, w, h, face, target)
      else
        for _, t in ipairs(sec) do t:Hide() end
      end
      DrawAim(sdef, ax, ay, now, aimMode, aimNote)
      return
    end
    beside = true
  end
  if beside then
    -- a better node is up: it keeps the lines, the picked one gets its mark and a thin gray line
    DrawMark(sdef, ax, ay, now, true)
    Line(aimLine, 0, 0, ax, ay - 10, 1, GRAY, 0.45)
  else
    mark:Hide()
    markBack:Hide()
    aimLine:Hide()
  end
  if not target or not w then
    HideAll()
    if sdef and aimMode == "green" then
      -- the game has picked a node but it is not on the screen (behind you) and no spawn point
      -- of it is known near by: all there is to say is that it is close
      label:ClearAllPoints()
      label:SetPoint("CENTER", f, "CENTER", 0, -18)
      label:SetText(ns.NodeName(sdef.key) .. ": close by, turn around")
      label:SetTextColor(GREEN[1], GREEN[2], GREEN[3], 1)
      label:Show()
      shown = "near"
    end
    return
  end
  Others(map, px, py, w, h, face)
  local c = targetUp and GREEN or RED
  local east, north = (target.x - px) * w, -(target.y - py) * h
  local dist = sqrt(east * east + north * north)
  if not targetUp and dist <= EMPTY_NEAR and not Casting() and SoftOn() then
    if sdef then
      emptyTarget = nil -- the game names a node here: not empty
    elseif emptyTarget ~= target then
      emptyTarget, emptyAt = target, time()
    elseif time() - emptyAt >= EMPTY_AFTER then
      ns.Diag(format("red spawn point of %s %d yd from you: the game names nothing there, not up",
        ns.NodeName(target.k), floor(dist + 0.5)))
      -- every point on the spot: a built-in one, your own one beside it, and the other kinds that
      -- spawn there (copper or tin): the game names nothing, so none of them is up
      for _, q in ipairs(ns.Points(map)) do
        if ns.State(q) ~= "active" and ns.Dist(map, q.x, q.y, target.x, target.y) <= 15 then
          ns.MarkGone(q)
          ns.AddMiss(q)
        end
      end
      ns.MarkGone(target)
      target, emptyTarget = nil, nil
      HideAll()
      ns.Changed()
      return
    end
  elseif emptyTarget == target then
    emptyTarget = nil
  end
  local name = ns.NodeName(target.k)
  local pulse = 0.5 + 0.5 * sin(now * 6)
  if dist <= ARRIVE then
    if arriveTarget ~= target then
      arriveTarget, arriveAt = target, time()
    elseif sdef and sdef.key == target.k then
      arriveAt = time() -- the game still names the node here
    elseif targetUp and time() - arriveAt >= GONE_AFTER and not Casting() then
      -- you stand on it and nothing could be gathered: gone (someone took it), lead to the next
      if ns.NoteTaken then ns.NoteTaken(target, map) end
      ns.MarkGone(target)
      target, arriveTarget = nil, nil
      HideAll()
      ns.Changed()
      return
    end
    lineL:Hide()
    lineR:Hide()
    tipGlow:Hide()
    local s = 70 + 14 * pulse
    glow:SetSize(s, s)
    glow:SetVertexColor(c[1], c[2], c[3], 0.55 + 0.45 * pulse)
    glow:Show()
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", f, "CENTER", 0, 44)
    icon:SetTexture(ns.NodeIcon(target))
    icon:SetDesaturated(not targetUp)
    icon:Show()
    label:ClearAllPoints()
    label:SetPoint("TOP", icon, "BOTTOM", 0, -2)
    label:SetText(targetUp and (name .. ": here" .. BagNote(target.kind)) or (name .. ": the spawn point is here, the node is not up"))
    label:SetTextColor(c[1], c[2], c[3], 1)
    label:Show()
    shown = "glow"
    return
  end
  glow:Hide()
  arriveTarget = nil
  -- direction on the screen: up is where the character faces
  local rel = rad(K.Angle(north, east) - 90) - face
  local dx, dy = -sin(rel), cosf(rel)
  -- never so short that they cannot be seen: the game picks a node by itself only from about
  -- 16 yd, so most of the time the node is close when it turns green
  local L = min(190, 44 + dist * 1.5)
  local thick = min(4, 2 + dist / 60)
  local spread = min(16, max(7, dist / 5))
  local tx, ty = dx * L, dy * L
  lastLen = L
  local a, la = targetUp and 0.9 or 0.75, 1
  if not targetUp then
    -- red is only a spawn point: quieter far away, and much quieter while you stand still
    -- (talking, trading, waiting). Green stays bright: that node is there.
    if dist > RED_FAR then a, thick = 0.45, min(thick, 2) end
    if idle then a, la = a * 0.35, 0.45 end
  end
  Line(lineL, -spread, 0, tx, ty, thick, c, a)
  Line(lineR, spread, 0, tx, ty, thick, c, a)
  if dist <= NEAR then
    local s = 26 + 10 * pulse
    tipGlow:SetSize(s, s)
    tipGlow:SetVertexColor(c[1], c[2], c[3], (1 - dist / NEAR) * (0.5 + 0.5 * pulse))
    tipGlow:ClearAllPoints()
    tipGlow:SetPoint("CENTER", f, "CENTER", tx, ty)
    tipGlow:Show()
  else
    tipGlow:Hide()
  end
  local ix, iy = dx * (L + 18), dy * (L + 18)
  if targetUp then
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", f, "CENTER", ix, iy)
    icon:SetTexture(ns.NodeIcon(target))
    icon:SetDesaturated(false)
    icon:Show()
  else
    icon:Hide()
  end
  label:ClearAllPoints()
  label:SetPoint("CENTER", f, "CENTER", ix, iy - (targetUp and 20 or 0))
  -- green on a guess (the game named the node, not its place): said so, the place may be off
  local _, _, src = ns.State(target)
  local guess = targetUp and (src == "soft" or src == "tip")
  label:SetText(format("%s  %s%d yd%s", name, guess and "~" or "", floor(dist + 0.5),
    targetUp and (guess and "  (guess: point the mouse at it)" or "") or "  (spawn point)")
    .. (targetUp and BagNote(target.kind) or DangerNote(map, target)))
  label:SetTextColor(c[1], c[2], c[3], la)
  label:Show()
  shown = "lines"
end

-- what the guide lines show goes into the report (/agwhy) every time it changes
local tr = {}
local function Trace()
  local tk = target and target.k or nil
  if tr.shown == shown and tr.tk == tk and tr.up == targetUp and tr.sn == softName and tr.sd == softDef
    and tr.sp == softPlate and tr.mode == aimMode and tr.note == aimNote and tr.src == aimSrc and tr.pw == plateWhy then
    return
  end
  tr.shown, tr.tk, tr.up, tr.sn, tr.sd, tr.sp, tr.mode, tr.note = shown, tk, targetUp, softName, softDef, softPlate, aimMode, aimNote
  tr.src, tr.pw = aimSrc, plateWhy
  local t = "guide lines: " .. (shown or "nothing shown")
  if (shown == "lines" or shown == "glow") and tk then
    t = t .. " to " .. ns.NodeName(tk) .. (targetUp and " (green)" or " (red, spawn point)")
  end
  if softName then
    t = t .. format('; interact target "%s"%s, %s%s', softName, softDef and "" or " (no herb or vein)",
      softPlate and (plateWhy and ("name plate found but not usable: " .. plateWhy) or "name plate found") or "NO name plate",
      aimNote and (", " .. aimNote) or "")
  end
  if aimSrc and shown == "aim" then
    t = t .. "; aimed at the " .. aimSrc
  end
  ns.Diag(t)
end

function ns.UpdateFeet(force)
  if not f then return end
  softName, softDef, softPlate, aimSrc = nil, false, false, nil
  aimMode, aimNote = nil, nil
  Update(force)
  Trace()
end

-- /agwhy: why the guide lines show what they show (or nothing), as a copyable report
local SRC = { mini = "minimap dot", soft = "soft target", tip = "world tooltip", fail = "failed cast", near = "near you" }
function ns.FeetWhy()
  local o = ns.db.opt
  local out = {}
  local okV, ver = pcall(function()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return get and get(ADDON, "Version")
  end)
  out[#out + 1] = "Aurelia Gathering " .. tostring(okV and ver or "?")
  out[#out + 1] = "guide lines: " .. (o.feet and "on" or "OFF (/agather lines turns them on)")
  out[#out + 1] = "red to spawn points: " .. (o.feetRed and "on" or "off (only green nodes are led to)")
  local map, px, py = ns.PlayerPos()
  out[#out + 1] = "position: " .. (map and format("map %d  %.1f %.1f", map, px * 100, py * 100) or "unknown here (instance?)")
  out[#out + 1] = "facing: " .. (ns.FacingAny() and "readable" or "NOT readable here: no lines")
  out[#out + 1] = "combat, taxi or dead: " .. (Busy() and "YES: lines hidden" or "no")
  local quiet = ns.QuietReason and ns.QuietReason()
  out[#out + 1] = "quiet place: " .. (quiet and (quiet .. ": lines rest (option in the Options tab)") or "no")
  local tk = ns.TrackedKind and ns.TrackedKind()
  out[#out + 1] = "tracking: " .. ((tk == "herb" and "Find Herbs (red lines: herbs only)")
    or (tk == "ore" and "Find Minerals (red lines: ore only)") or "none read (red lines: both kinds)")
  local fh = ns.FreeSlots and ns.FreeSlots("herb")
  local fo = ns.FreeSlots and ns.FreeSlots("ore")
  out[#out + 1] = format("free bag slots: herbs %s, ore %s", tostring(fh or "?"), tostring(fo or "?"))
  if map then
    local pts = ns.Points(map)
    local up, list = 0, {}
    for _, p in ipairs(pts) do
      local st, age, src = ns.State(p)
      if st == "active" then
        up = up + 1
        local d = ns.Dist(map, px, py, p.x, p.y)
        local why = NotLed(p) or (d > MAX_RANGE and "too far") or "ok"
        list[#list + 1] = { d = d, t = format("  %s  %d yd  %s  (%s, %d s ago%s)", ns.NodeName(p.k), floor(d + 0.5), why,
          SRC[src or ""] or "seen", age or 0, p.b and "" or ", own node") }
      end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    out[#out + 1] = format("points on this map: %d, green now: %d", #pts, up)
    local skipped = 0
    for _, p in ipairs(pts) do
      if ns.Skipped(p) then skipped = skipped + 1 end
    end
    out[#out + 1] = format("spawn points left out (found empty %d times, never gathered): %d", MISS_SKIP, skipped)
    for i = 1, min(#list, 8) do out[#out + 1] = list[i].t end
    if up == 0 then
      out[#out + 1] = "nothing is green: a node turns green when you point at its yellow dot on the minimap or"
      out[#out + 1] = "  at the node itself, or when the game picks it as you come near (about 16 yd, its limit)"
    end
  end
  out[#out + 1] = format("skills: Herbalism %s, Mining %s", tostring(ns.Rank("herb") or "none"), tostring(ns.Rank("ore") or "none"))
  local _, sname, what = ns.SoftNode()
  if not sname and not what then
    out[#out + 1] = "interact target: none right now"
  else
    local plate = ns.SoftPlate()
    local sdef, sx = SoftAim()
    out[#out + 1] = format('interact target: "%s" (%s): %s; name plate: %s', sname or "no name", what or "?",
      sdef and ns.NodeName(sdef.key) or "NOT a herb or vein I know",
      plate and (sx and "found" or "found, its place is not readable") or "none")
    if sdef then
      local mode, note = AimMode(sdef)
      out[#out + 1] = "  led to on the screen: " .. (mode or "no") .. (note and (", " .. note) or "")
    end
  end
  out[#out + 1] = "interact settings: " .. ns.SoftCVars()
  out[#out + 1] = "target: " .. (target and (ns.NodeName(target.k) .. (targetUp and " (green)" or " (red)")) or "none")
    .. ",  shown: " .. tostring(shown or "nothing")
  out[#out + 1] = "the last things the game told me (newest last):"
  local nowT = time()
  for _, d in ipairs(ns.diag) do
    out[#out + 1] = format("  %d s ago%s: %s", nowT - d.at, d.n > 1 and (" (x" .. d.n .. ")") or "", d.t)
  end
  if #ns.diag == 0 then out[#out + 1] = "  nothing yet" end
  K.CopyBox("Aurelia Gathering: guide lines", table.concat(out, "\n"))
  return out
end

function ns.PlaceFeet()
  if not f then return end
  f:ClearAllPoints()
  f:SetPoint("CENTER", UIParent, "CENTER", 0, tonumber(ns.db.opt.feetY) or -40)
end

function ns.BuildFeet()
  if f then return end
  local o = ns.db.opt
  if o.feet == nil then o.feet = true end
  if o.quietTown == nil then o.quietTown = true end
  if o.bagWarn == nil then o.bagWarn = true end
  f = CreateFrame("Frame", "AureliaGatherFeet", UIParent)
  f:SetSize(2, 2)
  f:SetFrameStrata("BACKGROUND")
  f:EnableMouse(false)
  ns.PlaceFeet()
  lineL = f:CreateTexture(nil, "ARTWORK")
  lineL:SetColorTexture(1, 1, 1, 1)
  lineR = f:CreateTexture(nil, "ARTWORK")
  lineR:SetColorTexture(1, 1, 1, 1)
  glow = f:CreateTexture(nil, "OVERLAY")
  glow:SetTexture("Interface\\Cooldown\\star4")
  glow:SetPoint("CENTER", f, "CENTER", 0, 0)
  SetBlend(glow)
  tipGlow = f:CreateTexture(nil, "OVERLAY")
  tipGlow:SetTexture("Interface\\Cooldown\\star4")
  SetBlend(tipGlow)
  icon = f:CreateTexture(nil, "OVERLAY")
  icon:SetSize(24, 24)
  aimLine = f:CreateTexture(nil, "BORDER")
  aimLine:SetColorTexture(1, 1, 1, 1)
  markBack = f:CreateTexture(nil, "ARTWORK")
  markBack:SetColorTexture(1, 1, 1, 1)
  markBack:SetSize(38, 38)
  mark = f:CreateTexture(nil, "OVERLAY")
  mark:SetSize(34, 34)
  label = K.Text(f, 12, K.C.text, "CENTER")
  HideAll()
  -- a name plate on the node the game picks: its exact place on the screen for the lines
  if o.softAuto ~= false and SetCVar and GetCVar then
    local ok, cur = pcall(GetCVar, "SoftTargetNameplateInteract")
    if ok and cur ~= nil and tostring(cur) ~= "1" then pcall(SetCVar, "SoftTargetNameplateInteract", "1") end
  end
  SLASH_AURELIAGATHERWHY1 = "/agwhy"
  SlashCmdList.AURELIAGATHERWHY = function() ns.FeetWhy() end
  -- the bags once after login (the skills are read by then); after that every bag change
  C_Timer.After(5, function()
    if ns.CheckBags then ns.CheckBags() end
  end)
  f:SetScript("OnUpdate", function(_, el)
    acc = acc + (tonumber(el) or 0)
    if acc < 0.03 then return end
    acc = 0
    ns.UpdateFeet(false)
  end)
end
