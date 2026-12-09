-- Aurelia Gathering: pins and route lines on the minimap and the world map. No libraries: map
-- sizes come from C_Map and the minimap view radius from the zoom level (the HereBeDragons math).
-- On the minimap a spawn point is a small open frame, so the game's own yellow tracking dot stays
-- visible inside it, and the pins let the mouse through: pointing at a yellow dot shows the
-- game's tooltip, Aurelia reads it and the frame around that dot turns green.
local ADDON, ns = ...
local K = ns.K
local abs, cos, sin, sqrt, floor, max = math.abs, math.cos, math.sin, math.sqrt, math.floor, math.max

local INDOOR = { [0] = 300, 240, 180, 120, 80, 50 }
local OUTDOOR = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 6, 200, 133 + 1 / 3 }
local FALLBACK = { herb = "Interface\\Icons\\INV_Misc_Flower_02", ore = "Interface\\Icons\\INV_Ore_Copper_01" }
local GREEN = { 0.3, 1, 0.35, 1 }
local SPAWN = { 0.95, 0.85, 0.55 }
local GRAYC = { 0.55, 0.55, 0.55 }
local ROUTE = { 1, 0.8, 0.3, 0.9 }
local icons = {}

function ns.NodeIcon(n)
  local ic = icons[n.k]
  if ic then return ic end
  local def = ns.BYKEY[n.k]
  local id = def and def.item or tonumber(tostring(n.k):match("^i:(%d+)$"))
  if id then
    local ok, _, _, _, _, icon = pcall(K.ItemInstant, id)
    if ok and icon and not K.Secret(icon) then ic = icon end
  end
  ic = ic or FALLBACK[n.kind] or FALLBACK.herb
  icons[n.k] = ic
  return ic
end

function ns.Visible(n)
  local o = ns.db.opt
  if n.kind == "herb" and not o.herb then return false end
  if n.kind == "ore" and not o.ore then return false end
  if o.hide[n.k] then return false end
  if not o.gray and ns.SkillGated() then
    local def = ns.BYKEY[n.k]
    if def and ns.SkillColor(def.skill, ns.Rank(n.kind)) == "gray" then return false end
  end
  return true
end

function ns.FacingAny()
  if not GetPlayerFacing then return nil end
  local ok, v = pcall(GetPlayerFacing)
  if ok and type(v) == "number" and not K.Secret(v) then return v end
end

-- the facing only matters for the minimap when it rotates
function ns.Facing()
  if not (GetCVar and GetCVar("rotateMinimap") == "1") then return nil end
  return ns.FacingAny()
end

function ns.ViewRadius()
  if C_Minimap and C_Minimap.GetViewRadius then
    local ok, r = pcall(C_Minimap.GetViewRadius)
    if ok and type(r) == "number" and not K.Secret(r) and r > 0 then return r end
  end
  local ok, z = pcall(function() return Minimap:GetZoom() end)
  z = ok and tonumber(z) or 0
  local okI, indoor = pcall(function() return IsIndoors and IsIndoors() end)
  local t = (okI and indoor) and INDOOR or OUTDOOR
  -- the tables hold the width of the view: the radius is half of it
  return (t[z] or t[0]) / 2
end

-- pins ------------------------------------------------------------------------------------------
local dim = K.C.dim
local function PinEnter(self)
  local n = self.node
  if not n then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(ns.NodeName(n.k), K.C.gold[1], K.C.gold[2], K.C.gold[3])
  local line, c = ns.SkillLine(n.k, n.kind)
  if line then GameTooltip:AddLine(line, c[1], c[2], c[3]) end
  local st, age = ns.State(n)
  if st == "active" then
    GameTooltip:AddLine("Up now (seen " .. K.Duration(age) .. " ago)", GREEN[1], GREEN[2], GREEN[3])
  elseif st == "gathered" then
    GameTooltip:AddLine("Gathered " .. K.Duration(age) .. " ago", dim[1], dim[2], dim[3])
    local back = ns.RespawnText and ns.RespawnText(n)
    if back then GameTooltip:AddLine(back, dim[1], dim[2], dim[3]) end
  else
    local avg, cnt = nil, nil
    if ns.RespawnOf then avg, cnt = ns.RespawnOf(n.k) end
    if avg then
      GameTooltip:AddLine(format("Comes back after about %s (learned from %d)", K.Duration(avg), cnt), dim[1], dim[2], dim[3])
    end
  end
  local dz = (ns.DangerAt and self.map) and ns.DangerAt(self.map, n.x, n.y) or 0
  if dz > 0 then GameTooltip:AddLine(format("Danger: you were attacked here (%d)", dz), 1, 0.55, 0.3) end
  local own = n.b and n.node or (not n.b and n) or nil
  if own and (own.n or 0) > 0 then
    GameTooltip:AddLine(format("You gathered here %d times", own.n), dim[1], dim[2], dim[3])
  elseif n.b then
    GameTooltip:AddLine("Spawn point: the node can be here", dim[1], dim[2], dim[3])
  end
  GameTooltip:AddLine(n.b and "Right-click: hide all of this kind" or "Right-click: forget this node", dim[1], dim[2], dim[3])
  GameTooltip:Show()
end

local function PinUp(self, btn)
  if btn ~= "RightButton" or not self.node then return end
  local n, map = self.node, self.map
  if n.b then
    ns.db.opt.hide[n.k] = true
    K.Print(ns.NodeName(n.k) .. " hidden. The Guide tab shows it again.")
    ns.Changed()
  else
    K.Confirm("Forget this " .. ns.NodeName(n.k) .. "?", function() ns.DeleteNode(map, n) end)
  end
end

local function NewPin(parent, mouse)
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(12, 12)
  p.ring = CreateFrame("Frame", nil, p)
  p.ring:SetPoint("TOPLEFT", p, "TOPLEFT", -2, 2)
  p.ring:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 2, -2)
  K.Border(p.ring, GREEN)
  p.ring:Hide()
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.icon:SetAllPoints(p)
  -- the open frame of the minimap: four edges, the middle stays empty
  p.edges = {}
  for i = 1, 4 do
    local t = p:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(1, 1, 1, 1)
    t:Hide()
    p.edges[i] = t
  end
  p.edges[1]:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  p.edges[1]:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
  p.edges[2]:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
  p.edges[2]:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  p.edges[3]:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  p.edges[3]:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
  p.edges[4]:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
  p.edges[4]:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  if mouse then
    p:EnableMouse(true)
    p:SetScript("OnEnter", PinEnter)
    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p:SetScript("OnMouseUp", PinUp)
  else
    p:EnableMouse(false)
  end
  return p
end

local function Edges(p, c, a, th)
  for i, t in ipairs(p.edges) do
    if i <= 2 then t:SetHeight(th) else t:SetWidth(th) end
    t:SetVertexColor(c[1], c[2], c[3], a)
    t:Show()
  end
end

local function NoEdges(p)
  for _, t in ipairs(p.edges) do t:Hide() end
end

local function Dress(p, n, map, size, mini)
  p.node, p.map = n, map
  local def = ns.BYKEY[n.k]
  local col = def and ns.SkillGated() and ns.SkillColor(def.skill, ns.Rank(n.kind)) or nil
  local st = ns.State(n)
  if mini and ns.db.opt.mmFrames then
    -- the minimap: an open frame around the spot, green when the node is up there now
    p.icon:Hide()
    p.ring:Hide()
    if st == "active" then
      Edges(p, GREEN, 1, 2)
      p:SetSize(14, 14)
    elseif st == "gathered" then
      Edges(p, GRAYC, 0.35, 1)
      p:SetSize(8, 8)
    else
      local c = (col == "red" and ns.COLOR.red) or (col == "gray" and GRAYC) or SPAWN
      Edges(p, c, 0.6, 1)
      p:SetSize(9, 9)
    end
    return
  end
  NoEdges(p)
  p.icon:Show()
  p.icon:SetTexture(ns.NodeIcon(n))
  if st == "active" then
    p.icon:SetDesaturated(false)
    p.icon:SetVertexColor(0.55, 1, 0.55, 1)
    p.ring:Show()
    size = size * 1.35
  elseif st == "gathered" then
    p.icon:SetDesaturated(true)
    p.icon:SetVertexColor(1, 1, 1, 0.35)
    p.ring:Hide()
  else
    p.ring:Hide()
    p.icon:SetDesaturated(col == "gray" or col == "red")
    if col == "red" then
      p.icon:SetVertexColor(1, 0.55, 0.55, 0.85)
    else
      p.icon:SetVertexColor(1, 1, 1, (n.b and not n.node) and 0.85 or 1)
    end
  end
  p:SetSize(size, size)
end

-- minimap ---------------------------------------------------------------------------------------
local mmPins, mmCand, mmMap = {}, {}, nil
local mmDots, mmRoute = {}, {}

function ns.RebuildCandidates()
  wipe(mmCand)
  wipe(mmRoute)
  mmMap = nil
  if not ns.db then return end
  local map, px, py = ns.PlayerPos()
  if not map then return end
  local w, h = ns.MapSize(map)
  if not w then return end
  mmMap = map
  local r = ns.ViewRadius() * 1.6
  local r2 = r * r
  if ns.db.opt.mmPins then
    for _, n in ipairs(ns.Points(map)) do
      if ns.Visible(n) then
        local dx, dy = (n.x - px) * w, (n.y - py) * h
        if dx * dx + dy * dy <= r2 then
          mmCand[#mmCand + 1] = n
          if #mmCand >= 120 then break end
        end
      end
    end
  end
  local route = ns.db.opt.routeMini and ns.db.routes[map]
  if route and #route.pts > 1 then
    local pts, n = route.pts, #route.pts
    for i = 1, n do
      local a, b = pts[i], pts[i % n + 1]
      local ax, ay, bx, by = (a[1] - px) * w, (a[2] - py) * h, (b[1] - px) * w, (b[2] - py) * h
      local near = (ax * ax + ay * ay <= r2) or (bx * bx + by * by <= r2)
      if not near then
        -- the segment may pass by without either end being near
        local sx, sy = bx - ax, by - ay
        local l2 = sx * sx + sy * sy
        if l2 > 0 then
          local t = max(0, math.min(1, -(ax * sx + ay * sy) / l2))
          local cx, cy = ax + sx * t, ay + sy * t
          near = cx * cx + cy * cy <= r2
        end
      end
      if near then
        local len = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
        local k = max(1, floor(len / 12))
        for s = 0, k - 1 do
          if #mmRoute >= 600 then break end
          local f = s / k
          mmRoute[#mmRoute + 1] = a[1] + (b[1] - a[1]) * f
          mmRoute[#mmRoute + 1] = a[2] + (b[2] - a[2]) * f
        end
      end
    end
  end
end

local function Project(px, py, w, h, x, y, radius, cs, sn, f)
  local e, no = (x - px) * w, -(y - py) * h
  if f then e, no = e * cs + no * sn, -e * sn + no * cs end
  return e / radius, no / radius
end

local function Inside(ux, uy, square)
  if square then return abs(ux) <= 0.95 and abs(uy) <= 0.95 end
  return ux * ux + uy * uy <= 0.81
end

function ns.UpdateMinimap()
  local used, dotsUsed = 0, 0
  if (#mmCand > 0 or #mmRoute > 0) and Minimap:IsVisible() then
    local map, px, py = ns.PlayerPos()
    if map and map == mmMap then
      local w, h = ns.MapSize(map)
      local radius = ns.ViewRadius()
      local half = (Minimap:GetWidth() or 140) / 2
      local f = ns.Facing()
      local cs, sn = 1, 0
      if f then cs, sn = cos(f), sin(f) end
      local okS, shape = pcall(function() return GetMinimapShape and GetMinimapShape() end)
      local square = okS and shape == "SQUARE"
      for i = 1, #mmRoute, 2 do
        local ux, uy = Project(px, py, w, h, mmRoute[i], mmRoute[i + 1], radius, cs, sn, f)
        if Inside(ux, uy, square) then
          dotsUsed = dotsUsed + 1
          local t = mmDots[dotsUsed]
          if not t then
            t = Minimap:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(ROUTE[1], ROUTE[2], ROUTE[3], ROUTE[4])
            t:SetSize(2, 2)
            mmDots[dotsUsed] = t
          end
          t:ClearAllPoints()
          t:SetPoint("CENTER", Minimap, "CENTER", ux * half, uy * half)
          t:Show()
        end
      end
      for _, n in ipairs(mmCand) do
        local ux, uy = Project(px, py, w, h, n.x, n.y, radius, cs, sn, f)
        if Inside(ux, uy, square) then
          used = used + 1
          local p = mmPins[used]
          if not p then
            p = NewPin(Minimap, false)
            p:SetFrameStrata("MEDIUM")
            p:SetFrameLevel(6)
            mmPins[used] = p
          end
          Dress(p, n, map, 12, true)
          p:ClearAllPoints()
          p:SetPoint("CENTER", Minimap, "CENTER", ux * half, uy * half)
          p:Show()
        end
      end
    end
  end
  for i = used + 1, #mmPins do mmPins[i]:Hide() end
  for i = dotsUsed + 1, #mmDots do mmDots[i]:Hide() end
end

function ns.MinimapPinsShown()
  local c = 0
  for _, p in ipairs(mmPins) do
    if p:IsShown() then c = c + 1 end
  end
  return c
end

function ns.MinimapPinsGreen()
  local c = 0
  for _, p in ipairs(mmPins) do
    if p:IsShown() and p.node and ns.State(p.node) == "active" then c = c + 1 end
  end
  return c
end

-- world map -------------------------------------------------------------------------------------
local wmPins, wmDots, dotFrame = {}, {}, nil

local function Canvas(f)
  local ok, c = pcall(function() return f:GetCanvas() end)
  if ok and type(c) == "table" then return c end
  local sc = f.ScrollContainer
  return sc and sc.Child or nil
end

local function MapState(f)
  local okM, map = pcall(function() return f:GetMapID() end)
  if not okM or type(map) ~= "number" then map = nil end
  local okS, scale = pcall(function() return f.ScrollContainer:GetCanvasScale() end)
  if not okS or type(scale) ~= "number" or scale <= 0 then scale = 1 end
  return map, scale
end

local function RouteDots(canvas, map, scale)
  local used = 0
  local r = ns.db.opt.routeMap and map and ns.db.routes[map]
  if r and #r.pts > 1 then
    if not dotFrame then
      dotFrame = CreateFrame("Frame", nil, canvas)
      dotFrame:SetAllPoints(canvas)
      dotFrame:SetFrameLevel(2100)
    end
    local cw, ch = canvas:GetWidth(), canvas:GetHeight()
    local step, size = 10 / scale, 3 / scale
    local n = #r.pts
    for i = 1, n do
      local a, b = r.pts[i], r.pts[i % n + 1]
      local ax, ay, bx, by = a[1] * cw, a[2] * ch, b[1] * cw, b[2] * ch
      local len = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
      local k = max(1, floor(len / step))
      for s = 0, k - 1 do
        if used >= 4000 then break end
        used = used + 1
        local t = wmDots[used]
        if not t then
          t = dotFrame:CreateTexture(nil, "OVERLAY")
          t:SetColorTexture(ROUTE[1], ROUTE[2], ROUTE[3], ROUTE[4])
          wmDots[used] = t
        end
        local f = s / k
        local sz = (s == 0) and size * 2 or size
        t:SetSize(sz, sz)
        t:ClearAllPoints()
        t:SetPoint("CENTER", canvas, "TOPLEFT", ax + (bx - ax) * f, -(ay + (by - ay) * f))
        t:Show()
      end
    end
  end
  for i = used + 1, #wmDots do wmDots[i]:Hide() end
  return used
end

function ns.RefreshMap()
  local f = _G.WorldMapFrame
  local used, dots = 0, 0
  if f and ns.db and f:IsShown() then
    local canvas = Canvas(f)
    local map, scale = MapState(f)
    if canvas and map then
      dots = RouteDots(canvas, map, scale)
      if ns.db.opt.mapPins then
        local cw, ch = canvas:GetWidth(), canvas:GetHeight()
        local size = (ns.db.opt.pin or 14) / scale
        for _, n in ipairs(ns.Points(map)) do
          if used >= 2500 then break end
          if ns.Visible(n) then
            used = used + 1
            local p = wmPins[used]
            if not p then
              p = NewPin(canvas, true)
              p:SetFrameLevel(2200)
              wmPins[used] = p
            end
            Dress(p, n, map, size, false)
            p:ClearAllPoints()
            p:SetPoint("CENTER", canvas, "TOPLEFT", n.x * cw, -n.y * ch)
            p:Show()
          end
        end
      end
    end
  end
  for i = used + 1, #wmPins do wmPins[i]:Hide() end
  if dots == 0 then
    for i = 1, #wmDots do wmDots[i]:Hide() end
  end
end

function ns.MapPinsShown()
  local c = 0
  for _, p in ipairs(wmPins) do
    if p:IsShown() then c = c + 1 end
  end
  return c
end

function ns.MapDotsShown()
  local c = 0
  for _, t in ipairs(wmDots) do
    if t:IsShown() then c = c + 1 end
  end
  return c
end

local hooked = false
function ns.HookMap()
  local f = _G.WorldMapFrame
  if hooked or type(f) ~= "table" or not f.HookScript then return end
  hooked = true
  f:HookScript("OnShow", function() ns.RefreshMap() end)
  -- the Aurelia button on the map: what the maps show, at one click
  if ns.BuildMapButton then pcall(ns.BuildMapButton, f) end
  local watch = CreateFrame("Frame", nil, f)
  local acc, lastMap, lastScale, lastW = 0, nil, nil, nil
  watch:SetScript("OnUpdate", function(_, el)
    acc = acc + (tonumber(el) or 0)
    if acc < 0.2 then return end
    acc = 0
    local map, scale = MapState(f)
    local c = Canvas(f)
    local w = c and c:GetWidth() or 0
    if map ~= lastMap or scale ~= lastScale or w ~= lastW or ns.mapDirty then
      lastMap, lastScale, lastW, ns.mapDirty = map, scale, w, false
      ns.RefreshMap()
    end
  end)
end

function ns.MapChanged()
  ns.RebuildCandidates()
  ns.UpdateMinimap()
  local f = _G.WorldMapFrame
  if f and f.IsShown and f:IsShown() then ns.RefreshMap() end
end

local sched
function ns.BuildPins()
  if sched then return end
  if ns.db.opt.mmFrames == nil then ns.db.opt.mmFrames = true end
  sched = CreateFrame("Frame", nil, UIParent)
  local acc, accC, accT = 0, 0, 0
  sched:SetScript("OnUpdate", function(_, el)
    el = tonumber(el) or 0
    acc, accC, accT = acc + el, accC + el, accT + el
    if accC >= 1 then
      accC = 0
      ns.RebuildCandidates()
    end
    if accT >= 0.1 then
      accT = 0
      if ns.PollMinimapTip then ns.PollMinimapTip() end
    end
    if acc >= 0.05 then
      acc = 0
      if #mmCand > 0 or #mmRoute > 0 or mmPins[1] or mmDots[1] then ns.UpdateMinimap() end
      if ns.UpdateArrow then ns.UpdateArrow() end
    end
  end)
  ns.HookMap()
end
