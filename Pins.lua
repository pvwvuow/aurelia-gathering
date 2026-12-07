-- Aurelia Gathering: node pins on the minimap and on the world map. No libraries: the map size in
-- yards comes from C_Map and the minimap view radius from the zoom level, the same math as
-- HereBeDragons. The minimap pins only follow the nodes near you, so the cost stays tiny.
local ADDON, ns = ...
local K = ns.K
local abs, cos, sin = math.abs, math.cos, math.sin

local INDOOR = { [0] = 300, 240, 180, 120, 80, 50 }
local OUTDOOR = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 6, 200, 133 + 1 / 3 }
local FALLBACK = { herb = "Interface\\Icons\\INV_Misc_Flower_02", ore = "Interface\\Icons\\INV_Ore_Copper_01" }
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
  if not o.gray and ns.SkillGated() then
    local def = ns.BYKEY[n.k]
    if def and ns.SkillColor(def.skill, ns.Rank(n.kind)) == "gray" then return false end
  end
  return true
end

local dim = K.C.dim
local function PinEnter(self)
  local n = self.node
  if not n then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(ns.NodeName(n.k), K.C.gold[1], K.C.gold[2], K.C.gold[3])
  local line, c = ns.SkillLine(n.k, n.kind)
  if line then GameTooltip:AddLine(line, c[1], c[2], c[3]) end
  if (n.n or 0) > 0 then
    GameTooltip:AddLine(format("Gathered here %d times, last %s ago", n.n, K.Duration(time() - (n.t or time()))), dim[1], dim[2], dim[3])
  else
    GameTooltip:AddLine("Seen here, not gathered yet", dim[1], dim[2], dim[3])
  end
  GameTooltip:AddLine("Right-click: forget this node", dim[1], dim[2], dim[3])
  GameTooltip:Show()
end

local function PinUp(self, btn)
  if btn ~= "RightButton" or not self.node then return end
  local n, map = self.node, self.map
  K.Confirm("Forget this " .. ns.NodeName(n.k) .. "?", function() ns.DeleteNode(map, n) end)
end

local function NewPin(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(12, 12)
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.icon:SetAllPoints(p)
  p:EnableMouse(true)
  p:SetScript("OnEnter", PinEnter)
  p:SetScript("OnLeave", function() GameTooltip:Hide() end)
  p:SetScript("OnMouseUp", PinUp)
  return p
end

local function Dress(p, n, map)
  p.node, p.map = n, map
  p.icon:SetTexture(ns.NodeIcon(n))
  local def = ns.BYKEY[n.k]
  local col = def and ns.SkillGated() and ns.SkillColor(def.skill, ns.Rank(n.kind)) or nil
  p.icon:SetDesaturated(col == "gray" or col == "red")
  if col == "red" then
    p.icon:SetVertexColor(1, 0.55, 0.55, 1)
  else
    p.icon:SetVertexColor(1, 1, 1, ((n.n or 0) > 0) and 1 or 0.65)
  end
end

-- minimap ---------------------------------------------------------------------------------------
local mmPins, mmCand, mmMap = {}, {}, nil

local function ViewRadius()
  if C_Minimap and C_Minimap.GetViewRadius then
    local ok, r = pcall(C_Minimap.GetViewRadius)
    if ok and type(r) == "number" and not K.Secret(r) and r > 0 then return r end
  end
  local ok, z = pcall(function() return Minimap:GetZoom() end)
  z = ok and tonumber(z) or 0
  local okI, indoor = pcall(function() return IsIndoors and IsIndoors() end)
  local t = (okI and indoor) and INDOOR or OUTDOOR
  return t[z] or t[0]
end

function ns.RebuildCandidates()
  wipe(mmCand)
  mmMap = nil
  if not ns.db or not ns.db.opt.mmPins then return end
  local map, px, py = ns.PlayerPos()
  if not map then return end
  local w, h = ns.MapSize(map)
  local list = ns.db.nodes[map]
  if not w or not list then return end
  mmMap = map
  local r = ViewRadius() * 1.6
  local r2 = r * r
  for _, n in ipairs(list) do
    if ns.Visible(n) then
      local dx, dy = (n.x - px) * w, (n.y - py) * h
      if dx * dx + dy * dy <= r2 then
        mmCand[#mmCand + 1] = n
        if #mmCand >= 60 then break end
      end
    end
  end
end

function ns.UpdateMinimap()
  local used = 0
  if #mmCand > 0 and Minimap:IsVisible() then
    local map, px, py = ns.PlayerPos()
    if map and map == mmMap then
      local w, h = ns.MapSize(map)
      local radius = ViewRadius()
      local half = (Minimap:GetWidth() or 140) / 2
      local f
      if GetCVar and GetCVar("rotateMinimap") == "1" and GetPlayerFacing then
        local ok, v = pcall(GetPlayerFacing)
        if ok and type(v) == "number" and not K.Secret(v) then f = v end
      end
      local cs, sn = 1, 0
      if f then cs, sn = cos(f), sin(f) end
      local okS, shape = pcall(function() return GetMinimapShape and GetMinimapShape() end)
      local square = okS and shape == "SQUARE"
      for _, n in ipairs(mmCand) do
        local e, no = (n.x - px) * w, -(n.y - py) * h
        if f then e, no = e * cs + no * sn, -e * sn + no * cs end
        local ux, uy = e / radius, no / radius
        local inside
        if square then
          inside = abs(ux) <= 0.95 and abs(uy) <= 0.95
        else
          inside = ux * ux + uy * uy <= 0.81
        end
        if inside then
          used = used + 1
          local p = mmPins[used]
          if not p then
            p = NewPin(Minimap)
            p:SetFrameStrata("MEDIUM")
            p:SetFrameLevel(6)
            mmPins[used] = p
          end
          Dress(p, n, map)
          p:ClearAllPoints()
          p:SetPoint("CENTER", Minimap, "CENTER", ux * half, uy * half)
          p:Show()
        end
      end
    end
  end
  for i = used + 1, #mmPins do mmPins[i]:Hide() end
end

function ns.MinimapPinsShown()
  local c = 0
  for _, p in ipairs(mmPins) do
    if p:IsShown() then c = c + 1 end
  end
  return c
end

-- world map -------------------------------------------------------------------------------------
local wmPins = {}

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

function ns.RefreshMap()
  local f = _G.WorldMapFrame
  local used = 0
  if f and ns.db and ns.db.opt.mapPins and f:IsShown() then
    local canvas = Canvas(f)
    local map, scale = MapState(f)
    local list = map and ns.db.nodes[map]
    if canvas and list then
      local cw, ch = canvas:GetWidth(), canvas:GetHeight()
      local size = (ns.db.opt.pin or 14) / scale
      for _, n in ipairs(list) do
        if used >= 1500 then break end
        if ns.Visible(n) then
          used = used + 1
          local p = wmPins[used]
          if not p then
            p = NewPin(canvas)
            p:SetFrameLevel(2200)
            wmPins[used] = p
          end
          Dress(p, n, map)
          p:SetSize(size, size)
          p:ClearAllPoints()
          p:SetPoint("CENTER", canvas, "TOPLEFT", n.x * cw, -n.y * ch)
          p:Show()
        end
      end
    end
  end
  for i = used + 1, #wmPins do wmPins[i]:Hide() end
end

function ns.MapPinsShown()
  local c = 0
  for _, p in ipairs(wmPins) do
    if p:IsShown() then c = c + 1 end
  end
  return c
end

local hooked = false
function ns.HookMap()
  local f = _G.WorldMapFrame
  if hooked or type(f) ~= "table" or not f.HookScript then return end
  hooked = true
  f:HookScript("OnShow", function() ns.RefreshMap() end)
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
  sched = CreateFrame("Frame", nil, UIParent)
  local acc, accC = 0, 0
  sched:SetScript("OnUpdate", function(_, el)
    el = tonumber(el) or 0
    acc, accC = acc + el, accC + el
    if accC >= 1 then
      accC = 0
      ns.RebuildCandidates()
    end
    if acc >= 0.05 then
      acc = 0
      if #mmCand > 0 or mmPins[1] then ns.UpdateMinimap() end
    end
  end)
  ns.HookMap()
end
