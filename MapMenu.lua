-- Aurelia Gathering: one small menu for what the maps show. A square button with the Aurelia
-- sigil in the top left corner of the world map opens it (right-click: every herb and ore on the
-- maps off or on), and so does a right-click on the Aurelia minimap button. Herbs, ore, the pins
-- on the world map and the minimap, frames or icons, nodes with no skill-up left, the pin size,
-- the routes, the guide lines, the session panel, and the way to the rest.
local ADDON, ns = ...
local K = ns.K
local C = K.C
local max, min = math.max, math.min

local menu, mapBtn
local ROWS = {
  { "herb", "Herbs" },
  { "ore", "Ore" },
  { "mapPins", "Nodes on the world map" },
  { "mmPins", "Nodes on the minimap" },
  { "mmFrames", "Minimap: open frames, not icons" },
  { "gray", "Nodes with no skill-up left" },
  { "routeMap", "Route on the world map" },
  { "routeMini", "Route on the minimap" },
  { "feet", "Guide lines at your feet" },
  { "feetRed", "Guide lines to spawn points (red)" },
  { "hud", "Session panel" },
}
local PIN_MIN, PIN_MAX = 8, 28

function ns.AnyPins()
  local o = ns.db.opt
  return ((o.mapPins or o.mmPins) and (o.herb or o.ore)) and true or false
end

function ns.RefreshMapButton()
  if mapBtn then mapBtn.icon:SetDesaturated(not ns.AnyPins()) end
end

function ns.RefreshMapMenu()
  ns.RefreshMapButton()
  if not menu then return end
  for _, cb in ipairs(menu.checks) do cb.Refresh() end
  menu.size:SetText(format("Pin size on the world map: %d", ns.db.opt.pin or 14))
  menu.all.label:SetText(ns.AnyPins() and "Hide all" or "Show all")
end

function ns.ToggleAllPins()
  local o = ns.db.opt
  if ns.AnyPins() then
    o.mapPins, o.mmPins = false, false
    K.Print("herbs and ore are off on the maps. The Aurelia button on the world map turns them on again.")
  else
    o.mapPins, o.mmPins = true, true
    if not o.herb and not o.ore then o.herb, o.ore = true, true end
  end
  ns.Changed()
  ns.RefreshMapMenu()
end

function ns.SetPinSize(v)
  v = max(PIN_MIN, min(PIN_MAX, math.floor(tonumber(v) or 14)))
  ns.db.opt.pin = v
  ns.Changed()
  ns.RefreshMapMenu()
  return v
end

local function Build()
  menu = CreateFrame("Frame", "AureliaGatherMapMenu", UIParent)
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetClampedToScreen(true)
  menu:EnableMouse(true)
  menu:SetSize(262, 100)
  K.Fill(menu, C.bg)
  K.Border(menu, C.line, true)
  local title = K.Text(menu, 13, C.gold)
  title:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, -9)
  title:SetText("Gathering on the maps")
  local close = K.Button(menu, "x", 18, 16, function() menu:Hide() end)
  close:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -6, -6)
  menu.checks = {}
  local y = -32
  for _, r in ipairs(ROWS) do
    local key = r[1]
    local cb = K.Check(menu, r[2], function() return ns.db.opt[key] end, function(v)
      local o = ns.db.opt
      o[key] = v and true or false
      if key == "hud" then
        if v then o.hudAuto = false end
        if ns.RefreshHUD then ns.RefreshHUD() end
      end
      ns.Changed()
      ns.RefreshMapMenu()
    end)
    cb:SetPoint("TOPLEFT", menu, "TOPLEFT", 12, y)
    menu.checks[#menu.checks + 1] = cb
    y = y - 22
  end
  local size = K.Text(menu, 12)
  size:SetPoint("TOPLEFT", menu, "TOPLEFT", 12, y - 3)
  menu.size = size
  local plus = K.Button(menu, "+", 22, 18, function() ns.SetPinSize((ns.db.opt.pin or 14) + 2) end)
  plus:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -10, y)
  local minus = K.Button(menu, "-", 22, 18, function() ns.SetPinSize((ns.db.opt.pin or 14) - 2) end)
  minus:SetPoint("RIGHT", plus, "LEFT", -4, 0)
  y = y - 28
  local all = K.Button(menu, "Hide all", 76, 20, function() ns.ToggleAllPins() end)
  all:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, y)
  menu.all = all
  local pick = K.Button(menu, "Pick nodes", 80, 20, function()
    menu:Hide()
    ns.ShowPage(2)
  end)
  pick:SetPoint("LEFT", all, "RIGHT", 4, 0)
  K.Tip(pick, "Pick nodes", "The Guide tab: click a node to show or hide it on the maps, right-click it to farm it.")
  local more = K.Button(menu, "Options", 76, 20, function()
    menu:Hide()
    ns.ShowPage(5)
  end)
  more:SetPoint("LEFT", pick, "RIGHT", 4, 0)
  y = y - 28
  menu:SetHeight(-y + 4)
  if UISpecialFrames then tinsert(UISpecialFrames, "AureliaGatherMapMenu") end
  menu:Hide()
end

-- anchor: the map button (the menu opens under it), or nothing (the middle of the screen)
function ns.ToggleMapMenu(anchor)
  if not ns.db then return end
  if not menu then Build() end
  if menu:IsShown() then
    menu:Hide()
    return
  end
  menu:ClearAllPoints()
  if anchor then
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
  else
    menu:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
  end
  menu.fromMap = anchor ~= nil
  ns.RefreshMapMenu()
  menu:Show()
end

-- the button on the world map (its map area, top left: free on every client)
function ns.BuildMapButton(f)
  if mapBtn or type(f) ~= "table" then return mapBtn end
  -- a plain field of the map frame (read raw: asking a frame for a field it lacks can fail)
  local sc = rawget(f, "ScrollContainer")
  local host = (type(sc) == "table" and type(sc.GetObjectType) == "function") and sc or f
  local b = CreateFrame("Button", "AureliaGatherMapButton", host)
  b:SetSize(26, 26)
  b:SetFrameLevel(2300)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  K.Fill(b, C.bg)
  K.Border(b, C.line)
  local ic = b:CreateTexture(nil, "ARTWORK")
  ic:SetTexture(K.ICON)
  ic:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
  ic:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
  b.icon = ic
  local hl = K.Tex(b, "HIGHLIGHT", C.hover)
  hl:SetAllPoints(b)
  b:SetPoint("TOPLEFT", host, "TOPLEFT", 8, -8)
  b:SetScript("OnClick", function(self, btn)
    GameTooltip:Hide()
    if btn == "RightButton" then
      ns.ToggleAllPins()
    else
      ns.ToggleMapMenu(self)
    end
  end)
  K.Tip(b, "Aurelia: Gathering", "Click: what the maps show (herbs, ore, pins, their size, routes).\nRight-click: every herb and ore on the maps off or on.")
  f:HookScript("OnHide", function()
    if menu and menu.fromMap then menu:Hide() end
  end)
  mapBtn = b
  ns.RefreshMapButton()
  return b
end
