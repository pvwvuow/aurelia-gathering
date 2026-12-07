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
local ADDON, ns = ...
local K = ns.K
local sin, rad, sqrt, min, max, floor = math.sin, math.rad, math.sqrt, math.min, math.max, math.floor
local cosf = math.cos

local MAX_RANGE = 600 -- yards: nodes seen up farther away than this are not led to
local OTHERS = 4 -- thin gray lines to the other nodes that are up
local ARRIVE = 3 -- yards: you stand on the node
local NEAR = 15 -- yards: the glow starts to show at the tip
local GREEN = { 0.3, 1, 0.35 }
local RED = { 1, 0.27, 0.22 }
local GRAY = { 0.75, 0.75, 0.75 }

local f, lineL, lineR, icon, label, glow, tipGlow
local sec, others = {}, {}
local values = {}
local target, targetUp, targetMap, lastPick, acc = nil, false, nil, -1, 0
local shown
local arriveAt, arriveTarget
local GONE_AFTER = 4 -- seconds on the spot with nothing to gather: the node is not there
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

-- the most valuable node that is up nearby (green) and the other ones (gray); with the red option
-- the nearest spawn point when nothing is up
local function Pick(map, px, py)
  wipe(others)
  local ups, any, dAny = {}, nil, nil
  for _, p in ipairs(ns.Points(map)) do
    if ns.Visible(p) and ns.RouteUsable(p, false) then
      local st = ns.State(p)
      if st ~= "gathered" then
        local d = ns.Dist(map, px, py, p.x, p.y)
        if st == "active" then
          if d <= MAX_RANGE then ups[#ups + 1] = { p = p, d = d, v = Value(p) } end
        elseif not dAny or d < dAny then
          any, dAny = p, d
        end
      end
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
local function PlatePos(plate)
  if plate.IsForbidden and plate:IsForbidden() then return nil end
  local cx, cy = plate:GetCenter()
  return cx, cy, plate:GetEffectiveScale()
end

local function SoftAim()
  local un = _G.UnitName
  if not f or not un then return nil end
  local ok, name = pcall(un, "softinteract")
  local def = ok and ns.DefByName(name) or nil
  if not def then return nil end
  local NP = _G.C_NamePlate
  if not (NP and NP.GetNamePlateForUnit) then return def end
  local okP, plate = pcall(NP.GetNamePlateForUnit, "softinteract")
  if not okP or type(plate) ~= "table" then return def end
  local okC, x, y, s = pcall(PlatePos, plate)
  if not okC or type(x) ~= "number" or type(y) ~= "number" or type(s) ~= "number" then return def end
  if K.Secret(x) or K.Secret(y) or K.Secret(s) then return def end
  local us = UIParent:GetEffectiveScale()
  if type(us) ~= "number" or us <= 0 then us = 1 end
  local fx, fy = f:GetCenter()
  if not fx then
    fx, fy = UIParent:GetCenter()
    if fy then fy = fy + (tonumber(ns.db.opt.feetY) or -40) end
  end
  if not fx or not fy then return def end
  return def, x * s / us - fx, y * s / us - fy
end

-- lead to the picked node on the screen? Not to a kind you hide or cannot gather yet, not to the
-- node you just gathered (it lingers), and not when a more valuable node is up
local function AimWanted(def)
  aimNode.k, aimNode.kind = def.key, def.kind
  if not ns.Visible(aimNode) then return false end
  if ns.SkillGated() then
    local rank = ns.Rank(def.kind)
    if rank and rank < def.skill then return false end
  end
  if ns.gatherKey == def.key and time() - (ns.gatherAt or 0) < 6 then return false end
  if not target then return true end
  return Value(aimNode) >= Value(target)
end

function ns.FeetTarget() return target, targetUp end
function ns.FeetShown() return shown end
function ns.FeetOthers() return #others end

local function Others(map, px, py, w, h, face)
  local used = 0
  for _, p in ipairs(others) do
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
    local L = min(130, max(14, dist * 0.9))
    Line(t, 0, 0, -sin(rel) * L, cosf(rel) * L, 1, GRAY, 0.35)
  end
  for i = used + 1, #sec do sec[i]:Hide() end
end

-- the lines from the feet to the node on the screen, a pulse on it, its name under the feet
local function DrawAim(def, ax, ay, now)
  glow:Hide()
  icon:Hide()
  arriveTarget = nil
  local tx, ty = ax, ay - 10
  local len = sqrt(tx * tx + ty * ty)
  local spread = min(16, max(4, len / 12))
  local pulse = 0.5 + 0.5 * sin(now * 6)
  Line(lineL, -spread, 0, tx, ty, 2, GREEN, 0.9)
  Line(lineR, spread, 0, tx, ty, 2, GREEN, 0.9)
  local s = 24 + 10 * pulse
  tipGlow:SetSize(s, s)
  tipGlow:SetVertexColor(GREEN[1], GREEN[2], GREEN[3], 0.45 + 0.45 * pulse)
  tipGlow:ClearAllPoints()
  tipGlow:SetPoint("CENTER", f, "CENTER", tx, ty)
  tipGlow:Show()
  label:ClearAllPoints()
  label:SetPoint("CENTER", f, "CENTER", 0, -18)
  label:SetText(ns.NodeName(def.key))
  label:SetTextColor(GREEN[1], GREEN[2], GREEN[3], 1)
  label:Show()
  shown = "aim"
end

function ns.UpdateFeet(force)
  if not f then return end
  local o = ns.db.opt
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
  local now = GetTime()
  if force or not target or targetMap ~= map or now - lastPick > 0.25 then
    target, targetUp = Pick(map, px, py)
    targetMap, lastPick = map, now
  end
  local w, h = ns.MapSize(map)
  local sdef, ax, ay = SoftAim()
  if sdef and ax and AimWanted(sdef) then
    if target and w then
      Others(map, px, py, w, h, face)
    else
      for _, t in ipairs(sec) do t:Hide() end
    end
    DrawAim(sdef, ax, ay, now)
    return
  end
  if not target or not w then
    HideAll()
    return
  end
  Others(map, px, py, w, h, face)
  local c = targetUp and GREEN or RED
  local east, north = (target.x - px) * w, -(target.y - py) * h
  local dist = sqrt(east * east + north * north)
  local name = ns.NodeName(target.k)
  local pulse = 0.5 + 0.5 * sin(now * 6)
  if dist <= ARRIVE then
    if arriveTarget ~= target then
      arriveTarget, arriveAt = target, time()
    elseif sdef and sdef.key == target.k then
      arriveAt = time() -- the game still names the node here
    elseif targetUp and time() - arriveAt >= GONE_AFTER and not Casting() then
      -- you stand on it and nothing could be gathered: gone (someone took it), lead to the next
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
    label:SetText(targetUp and (name .. ": here") or (name .. ": the spawn point is here, the node is not up"))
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
  local L = min(170, max(16, dist * 1.1))
  local thick = min(4, 1.4 + dist / 60)
  local spread = min(16, max(5, dist / 5))
  local tx, ty = dx * L, dy * L
  local a = targetUp and 0.9 or 0.75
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
  label:SetText(format("%s  %d yd%s", name, floor(dist + 0.5), targetUp and "" or "  (spawn point)"))
  label:SetTextColor(c[1], c[2], c[3], 1)
  label:Show()
  shown = "lines"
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
  if map then
    local pts = ns.Points(map)
    local up, list = 0, {}
    for _, p in ipairs(pts) do
      local st, age, src = ns.State(p)
      if st == "active" then
        up = up + 1
        local d = ns.Dist(map, px, py, p.x, p.y)
        local why = (not ns.Visible(p) and "hidden kind") or (not ns.RouteUsable(p, false) and "skill too low")
          or (d > MAX_RANGE and "too far") or "ok"
        list[#list + 1] = { d = d, t = format("  %s  %d yd  %s  (%s, %d s ago%s)", ns.NodeName(p.k), floor(d + 0.5), why,
          SRC[src or ""] or "seen", age or 0, p.b and "" or ", own node") }
      end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    out[#out + 1] = format("points on this map: %d, green now: %d", #pts, up)
    for i = 1, min(#list, 8) do out[#out + 1] = list[i].t end
    if up == 0 then
      out[#out + 1] = "nothing is green: point at a yellow dot on the minimap (Find Herbs / Find Minerals on)"
    end
  end
  local sdef, sx = SoftAim()
  out[#out + 1] = "soft target: " .. (sdef and (ns.NodeName(sdef.key) .. (sx and ", its place on the screen is known" or ", no name plate"))
    or "no herb or vein")
  out[#out + 1] = "target: " .. (target and (ns.NodeName(target.k) .. (targetUp and " (green)" or " (red)")) or "none")
    .. ",  shown: " .. tostring(shown or "nothing")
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
  label = K.Text(f, 12, K.C.text, "CENTER")
  HideAll()
  SLASH_AURELIAGATHERWHY1 = "/agwhy"
  SlashCmdList.AURELIAGATHERWHY = function() ns.FeetWhy() end
  f:SetScript("OnUpdate", function(_, el)
    acc = acc + (tonumber(el) or 0)
    if acc < 0.03 then return end
    acc = 0
    ns.UpdateFeet(false)
  end)
end
