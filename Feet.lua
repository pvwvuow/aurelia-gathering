-- Aurelia Gathering: two guide lines at the feet of your character that lead to the nearest herb
-- or ore that the game has shown you up (its yellow dot on the minimap, the node itself), with
-- the item it gives next to the lines. Red (option): also spawn points not seen up. The lines get
-- shorter and thinner as you come closer, and a glow marks the spot when you stand on it.
-- Addons cannot draw in the 3D world: the lines sit where your character stands on the screen
-- (/agather feet <offset> moves them) and point the way relative to where your character faces.
local ADDON, ns = ...
local K = ns.K
local sin, rad, sqrt, min, max, floor = math.sin, math.rad, math.sqrt, math.min, math.max, math.floor
local cosf = math.cos

local UP_RANGE = 400 -- a node that is up wins over a nearer spawn point up to this distance
local ARRIVE = 3 -- yards: you stand on the node
local NEAR = 15 -- yards: the glow starts to show at the tip
local GREEN = { 0.3, 1, 0.35 }
local RED = { 1, 0.27, 0.22 }

local f, lineL, lineR, icon, label, glow, tipGlow
local target, targetUp, targetMap, lastPick, acc = nil, false, nil, -1, 0
local shown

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

-- the nearest node that is up (green); with the red option also the nearest spawn point
local function Pick(map, px, py)
  local up, dUp, any, dAny
  for _, p in ipairs(ns.Points(map)) do
    if ns.Visible(p) and ns.RouteUsable(p, false) then
      local st = ns.State(p)
      if st ~= "gathered" then
        local d = ns.Dist(map, px, py, p.x, p.y)
        if st == "active" then
          if not dUp or d < dUp then up, dUp = p, d end
        elseif not dAny or d < dAny then
          any, dAny = p, d
        end
      end
    end
  end
  if not ns.db.opt.feetRed then
    -- only nodes the game has shown you up (the yellow dot, the node itself): never a guess
    return up, up ~= nil
  end
  if up and (dUp <= UP_RANGE or not any) then return up, true end
  return any, false
end

function ns.FeetTarget() return target, targetUp end
function ns.FeetShown() return shown end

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
    HideAll()
    return
  end
  local now = GetTime()
  if force or not target or targetMap ~= map or now - lastPick > 0.25 then
    target, targetUp = Pick(map, px, py)
    targetMap, lastPick = map, now
  end
  local w, h = ns.MapSize(map)
  if not target or not w then
    HideAll()
    return
  end
  local c = targetUp and GREEN or RED
  local east, north = (target.x - px) * w, -(target.y - py) * h
  local dist = sqrt(east * east + north * north)
  local name = ns.NodeName(target.k)
  local pulse = 0.5 + 0.5 * sin(now * 6)
  if dist <= ARRIVE then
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
  f:SetScript("OnUpdate", function(_, el)
    acc = acc + (tonumber(el) or 0)
    if acc < 0.03 then return end
    acc = 0
    ns.UpdateFeet(false)
  end)
end
