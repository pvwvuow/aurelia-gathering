-- Aurelia Gathering: the session panel and the main window (Session, Guide, Zones, Options).
local ADDON, ns = ...
local K = ns.K
local C = K.C
local floor, min = math.floor, math.min

local KIND = { herb = "Herbalism", ore = "Mining" }
function ns.KindName(kind)
  local s = ns.cur and ns.cur.skills and ns.cur.skills[kind]
  return (s and s.name) or KIND[kind] or tostring(kind)
end

local function ItemName(id)
  local ok, name = pcall(K.ItemInfo, id)
  if ok and type(name) == "string" and not K.Secret(name) then return name end
  return "Item " .. tostring(id)
end

local function ItemIcon(id)
  local ok, _, _, _, _, icon = pcall(K.ItemInstant, id)
  if ok and icon and not K.Secret(icon) then return icon end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function SkillText(kind)
  local s = ns.cur.skills[kind]
  if not s then return nil end
  local t = format("%s %d/%d", ns.KindName(kind), s.rank, s.max)
  local ss = ns.cur.session.skill[kind]
  if ss and ss.from and s.rank > ss.from then t = t .. format("  |cff80d080+%d|r", s.rank - ss.from) end
  if ns.SkillGated() and s.max > 0 and s.rank >= s.max then t = t .. "  |cffe6c77a(cap: trainer)|r" end
  return t
end

function ns.TipText()
  local s = ns.cur.session
  local st = ns.SessionStats(s)
  local t = {}
  for _, kind in ipairs({ "herb", "ore" }) do
    local x = SkillText(kind)
    if x then t[#t + 1] = x end
  end
  if s.nodes > 0 then t[#t + 1] = format("%d nodes in %s, %s", s.nodes, K.Duration(st.active), K.Money(st.value)) end
  t[#t + 1] = "Click: window.  Right-click: session panel."
  return table.concat(t, "\n")
end

function ns.Report()
  local s = ns.cur.session
  local st = ns.SessionStats(s)
  local out = { format("Aurelia Gathering: %s of gathering, %d nodes (%d herbs, %d ore), value %s",
    K.Duration(st.active), s.nodes, s.herb or 0, s.ore or 0, K.Plain(K.Money(st.value))) }
  for _, kind in ipairs({ "herb", "ore" }) do
    local x = SkillText(kind)
    if x then out[#out + 1] = K.Plain(x) end
  end
  out[#out + 1] = ""
  for _, it in ipairs(st.items) do out[#out + 1] = format("%s x%d", ItemName(it.id), it.n) end
  if #ns.cur.history > 0 then
    out[#out + 1] = ""
    out[#out + 1] = "Earlier sessions:"
    for _, h in ipairs(ns.cur.history) do
      out[#out + 1] = format("%s  %s, %d nodes, %s", date("%Y-%m-%d %H:%M", h.start or 0), K.Duration(h.active or 0), h.nodes or 0, K.Plain(K.Money(h.value or 0)))
    end
  end
  return table.concat(out, "\n")
end

-- session panel ---------------------------------------------------------------------------------
local hud
local HUD_LINES = 9

local function BuildHUD()
  hud = CreateFrame("Frame", "AureliaGatherHUD", UIParent)
  hud:SetSize(250, 120)
  hud:SetFrameStrata("MEDIUM")
  hud:SetClampedToScreen(true)
  hud:EnableMouse(true)
  hud:SetMovable(true)
  hud:RegisterForDrag("LeftButton")
  hud:SetScript("OnDragStart", function(self) self:StartMoving() end)
  hud:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint(1)
    local pos = ns.db.hudPos
    pos.p, pos.rp, pos.x, pos.y = p, rp, x, y
  end)
  local pos = ns.db.hudPos
  hud:ClearAllPoints()
  if pos.p then
    hud:SetPoint(pos.p, UIParent, pos.rp or pos.p, pos.x or 0, pos.y or 0)
  else
    hud:SetPoint("RIGHT", UIParent, "RIGHT", -230, 120)
  end
  K.Fill(hud, C.bg)
  K.Border(hud, C.line, true)
  hud.title = K.Text(hud, 13, C.gold)
  hud.title:SetPoint("TOPLEFT", hud, "TOPLEFT", 10, -8)
  hud.title:SetText("Gathering")
  hud.time = K.Text(hud, 11, C.dim, "RIGHT")
  hud.time:SetPoint("TOPRIGHT", hud, "TOPRIGHT", -30, -9)
  hud.close = K.Button(hud, "x", 18, 16, function()
    ns.db.opt.hud = false
    ns.RefreshHUD()
    K.Print("session panel hidden. /agather hud shows it again.")
  end)
  hud.close:SetPoint("TOPRIGHT", hud, "TOPRIGHT", -6, -6)
  hud.lines = {}
  for i = 1, HUD_LINES do
    local ic = hud:CreateTexture(nil, "ARTWORK")
    ic:SetSize(13, 13)
    ic:SetPoint("TOPLEFT", hud, "TOPLEFT", 10, -29 - (i - 1) * 15)
    ic:Hide()
    local fs = K.Text(hud, 12)
    hud.lines[i] = { icon = ic, fs = fs }
  end
  hud.track = K.Button(hud, "Track: -", 128, 20, function() ns.ToggleTracking() end)
  hud.track:SetPoint("BOTTOMLEFT", hud, "BOTTOMLEFT", 8, 8)
  K.Tip(hud.track, "Find Herbs / Find Minerals", "Click to switch the minimap tracking. You can also put /click AureliaGatherTrack... no: use this button or the tracking menu of the minimap.")
  hud.open = K.Button(hud, "Window", 58, 20, function() ns.ToggleWindow() end)
  hud.open:SetPoint("LEFT", hud.track, "RIGHT", 4, 0)
  hud.new = K.Button(hud, "New", 40, 20, function()
    K.Confirm("Start a new gathering session?", function() ns.NewSession() end)
  end)
  hud.new:SetPoint("LEFT", hud.open, "RIGHT", 4, 0)
  hud:Hide()
end

function ns.RefreshTrack()
  if not hud then return end
  local h, o = ns.CanTrack("herb"), ns.CanTrack("ore")
  if not h and not o then
    hud.track.label:SetText("Track: -")
    K.Enable(hud.track, false)
    return
  end
  K.Enable(hud.track, true)
  local cur = ns.CurrentTracking()
  local name = (cur == "herb" and "Herbs") or (cur == "ore" and "Ore") or "none"
  hud.track.label:SetText("Track: " .. name .. ((h and o) and "  <>" or ""))
end

function ns.RefreshHUD()
  if not hud then return end
  local o, s = ns.db.opt, ns.cur.session
  if not (o.hud and (not o.hudAuto or s.nodes > 0)) then
    hud:Hide()
    return
  end
  local st = ns.SessionStats(s)
  hud.time:SetText(K.Duration(st.active))
  local rows = {}
  for _, kind in ipairs({ "herb", "ore" }) do
    local t = SkillText(kind)
    if t then rows[#rows + 1] = { text = t } end
  end
  rows[#rows + 1] = { text = format("Nodes %d  |cff9a968f(%d per hour)|r", s.nodes, floor(st.nodesPerHour + 0.5)) }
  if st.value > 0 then
    rows[#rows + 1] = { text = "Value " .. K.Money(st.value) .. "  |cff9a968f(" .. K.Plain(K.Money(st.valuePerHour)) .. " /h)|r" }
  end
  for _, it in ipairs(st.items) do
    if #rows >= HUD_LINES then break end
    rows[#rows + 1] = { icon = ItemIcon(it.id), text = format("%s  |cffe6c77ax%d|r", ItemName(it.id), it.n) }
  end
  if s.nodes == 0 then rows[#rows + 1] = { text = "|cff9a968fGather a herb or an ore vein to start.|r" } end
  for i, l in ipairs(hud.lines) do
    local r = rows[i]
    if r then
      l.fs:ClearAllPoints()
      l.fs:SetPoint("TOPLEFT", hud, "TOPLEFT", r.icon and 27 or 10, -29 - (i - 1) * 15)
      l.fs:SetPoint("RIGHT", hud, "RIGHT", -10, 0)
      l.fs:SetText(r.text)
      l.fs:Show()
      if r.icon then
        l.icon:SetTexture(r.icon)
        l.icon:Show()
      else
        l.icon:Hide()
      end
    else
      l.fs:Hide()
      l.icon:Hide()
    end
  end
  hud:SetHeight(29 + min(#rows, HUD_LINES) * 15 + 36)
  ns.RefreshTrack()
  hud:Show()
end

-- main window -----------------------------------------------------------------------------------
local win, tabs
local pages, page = {}, {}
local guideKind = "herb"

local function NewPage(i)
  local p = CreateFrame("Frame", nil, win)
  p:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -72)
  p:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -14, 12)
  p:Hide()
  pages[i] = p
  return p
end

local function BuildSession(p)
  local a = K.Text(p, 14, C.gold)
  a:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  local b = K.Text(p, 12)
  b:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -22)
  local c = K.Text(p, 12)
  c:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -40)
  local d = K.Text(p, 12)
  d:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -58)
  local h1 = K.Text(p, 11, C.dim)
  h1:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -86)
  h1:SetText("Item")
  local h2 = K.Text(p, 11, C.dim, "RIGHT")
  h2:SetPoint("TOPRIGHT", p, "TOPRIGHT", -150, -86)
  h2:SetText("Count")
  local h3 = K.Text(p, 11, C.dim, "RIGHT")
  h3:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -86)
  h3:SetText("Value")
  local list = K.List(p, 20, function(L)
    local r = K.Row(L)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", r, "LEFT", 2, 0)
    r.name = K.Text(r, 12)
    r.name:SetPoint("LEFT", r, "LEFT", 24, 0)
    r.count = K.Text(r, 12, C.text, "RIGHT")
    r.count:SetPoint("RIGHT", r, "RIGHT", -138, 0)
    r.value = K.Text(r, 12, C.text, "RIGHT")
    r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    return r
  end, function(r, it)
    r.icon:SetTexture(ItemIcon(it.id))
    r.name:SetText(ItemName(it.id))
    r.count:SetText(tostring(it.n))
    r.value:SetText(it.value > 0 and K.Money(it.value) or "-")
  end)
  list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -104)
  list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 30)
  local empty = K.Text(p, 12, C.dim, "CENTER")
  empty:SetPoint("CENTER", p, "CENTER", 0, -30)
  local new = K.Button(p, "New session", 110, 22, function()
    K.Confirm("Start a new gathering session?", function() ns.NewSession() end)
  end)
  new:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
  local rep = K.Button(p, "Report", 80, 22, function() K.CopyBox("Gathering session", ns.Report()) end)
  rep:SetPoint("LEFT", new, "RIGHT", 8, 0)
  page[1] = function()
    local s = ns.cur.session
    local st = ns.SessionStats(s)
    a:SetText(s.nodes > 0 and ("Session: " .. K.Duration(st.active) .. " of gathering") or "No gathering yet in this session")
    b:SetText(format("%d nodes  (%d herbs, %d ore)  -  %d per hour", s.nodes, s.herb or 0, s.ore or 0, floor(st.nodesPerHour + 0.5)))
    c:SetText("Value " .. K.Money(st.value) .. "  -  " .. K.Money(st.valuePerHour) .. " per hour"
      .. (st.src and ("  |cff9a968f(prices: " .. st.src .. ")|r") or ""))
    local sk = {}
    for _, kind in ipairs({ "herb", "ore" }) do
      local t = SkillText(kind)
      if t then sk[#sk + 1] = t end
    end
    d:SetText(#sk > 0 and table.concat(sk, "      ") or "|cff9a968fNo Herbalism or Mining on this character.|r")
    list.SetData(st.items)
    empty:SetText(#st.items == 0 and "Gather a herb or an ore vein: items, value and skill-ups show up here." or "")
  end
end

local function BuildGuide(p)
  local bh, bm
  bh = K.Button(p, "Herbalism", 100, 22, function()
    guideKind = "herb"
    page[2]()
  end)
  bh:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  bm = K.Button(p, "Mining", 100, 22, function()
    guideKind = "ore"
    page[2]()
  end)
  bm:SetPoint("LEFT", bh, "RIGHT", 6, 0)
  local head = K.Text(p, 14, C.gold)
  head:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -32)
  local adv = K.Text(p, 12)
  adv:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -52)
  adv:SetPoint("RIGHT", p, "RIGHT", 0, 0)
  adv:SetWordWrap(true)
  adv:SetJustifyV("TOP")
  adv:SetHeight(58)
  local list = K.List(p, 20, function(L)
    local r = K.Row(L)
    r.mark = K.Tex(r, "ARTWORK", C.dim)
    r.mark:SetSize(8, 8)
    r.mark:SetPoint("LEFT", r, "LEFT", 4, 0)
    r.name = K.Text(r, 12)
    r.name:SetPoint("LEFT", r, "LEFT", 18, 0)
    r.req = K.Text(r, 12, C.text, "RIGHT")
    r.req:SetPoint("RIGHT", r, "LEFT", 240, 0)
    r.state = K.Text(r, 12, C.dim)
    r.state:SetPoint("LEFT", r, "LEFT", 256, 0)
    r.where = K.Text(r, 12, C.dim, "RIGHT")
    r.where:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    return r
  end, function(r, row)
    local def = row.def
    r.name:SetText(ns.NodeName(row.key))
    local col = def and ns.SkillGated() and ns.SkillColor(def.skill, ns.Rank(guideKind)) or nil
    local c = (col and ns.COLOR[col]) or C.dim
    r.mark:SetColorTexture(c[1], c[2], c[3], 1)
    r.name:SetTextColor(c[1], c[2], c[3], 1)
    r.req:SetText((def and ns.SkillGated()) and tostring(def.skill) or "")
    r.state:SetText(col and ns.COLORTEXT[col] or ((row.where and (row.where.count .. " found")) or ""))
    local w = row.where
    if w then
      r.where:SetText(w.top .. ((w.maps > 1) and format(" +%d", w.maps - 1) or "") .. format("  (%d)", w.count))
    else
      r.where:SetText("|cff6f6b66not found yet|r")
    end
  end)
  list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -114)
  list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  page[2] = function()
    local g, dmc = C.gold, C.dim
    bh.label:SetTextColor((guideKind == "herb" and g or dmc)[1], (guideKind == "herb" and g or dmc)[2], (guideKind == "herb" and g or dmc)[3], 1)
    bm.label:SetTextColor((guideKind == "ore" and g or dmc)[1], (guideKind == "ore" and g or dmc)[2], (guideKind == "ore" and g or dmc)[3], 1)
    local h, t = ns.Advice(guideKind)
    head:SetText(h)
    adv:SetText(t or "")
    list.SetData(ns.GuideRows(guideKind))
  end
end

local function BuildZones(p)
  local hint = K.Text(p, 12, C.dim)
  hint:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  hint:SetText("Every node you gathered or saw, per zone. Right-click a pin on the map to forget one node.")
  local list = K.List(p, 24, function(L)
    local r = K.Row(L)
    r.name = K.Text(r, 12)
    r.name:SetPoint("LEFT", r, "LEFT", 4, 0)
    r.cnt = K.Text(r, 12, C.dim)
    r.cnt:SetPoint("LEFT", r, "LEFT", 260, 0)
    r.del = K.Button(r, "Forget", 64, 18, function(self)
      local m = self:GetParent().map
      if m then
        K.Confirm("Forget every node in " .. ns.MapName(m) .. "?", function() ns.DeleteMap(m) end)
      end
    end)
    r.del:SetPoint("RIGHT", r, "RIGHT", -2, 0)
    return r
  end, function(r, z)
    r.map = z.map
    r.name:SetText(z.name)
    r.cnt:SetText(format("%d herbs  -  %d ore", z.herb, z.ore))
  end)
  list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -24)
  list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  local empty = K.Text(p, 12, C.dim, "CENTER")
  empty:SetPoint("CENTER", p, "CENTER", 0, 0)
  page[3] = function()
    local rows = ns.ZoneRows()
    list.SetData(rows)
    empty:SetText(#rows == 0 and "No nodes yet. Gather herbs and ore: every node goes on your map." or "")
  end
end

local OPTIONS = {
  { "mmPins", "Nodes on the minimap" },
  { "mapPins", "Nodes on the world map" },
  { "worldTip", "Skill line on herb and ore tooltips in the world" },
  { "herb", "Show herbs" },
  { "ore", "Show ore" },
  { "gray", "Show nodes that give no skill-up any more" },
  { "hud", "Session panel" },
  { "hudAuto", "Session panel only once you gather" },
}

local function BuildOptions(p)
  local checks = {}
  for i, o in ipairs(OPTIONS) do
    local key = o[1]
    local cb = K.Check(p, o[2], function() return ns.db.opt[key] end, function(v)
      ns.db.opt[key] = v and true or false
      ns.Changed()
    end)
    cb:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -2 - (i - 1) * 24)
    checks[#checks + 1] = cb
  end
  local mm = K.Check(p, "Aurelia minimap button", function() return ns.mm and ns.mm:IsShown() end, function(v)
    if ns.mm then ns.mm:SetShown(v) end
  end)
  mm:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -2 - #OPTIONS * 24)
  checks[#checks + 1] = mm
  local wipeAll = K.Button(p, "Forget all nodes", 140, 22, function()
    K.Confirm("Forget every node on every map? This cannot be undone.", function() ns.DeleteAll() end)
  end)
  wipeAll:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
  local note = K.Text(p, 11, C.dim)
  note:SetPoint("BOTTOMLEFT", wipeAll, "TOPLEFT", 0, 10)
  note:SetText("Prices come from TSM or Auctionator when installed, otherwise the vendor price.")
  page[4] = function()
    for _, cb in ipairs(checks) do cb.Refresh() end
  end
end

function ns.ShowPage(i)
  if not win then return end
  if not win:IsShown() then win:Show() end
  tabs.Select(i)
end

function ns.ToggleWindow()
  if not win then return end
  if win:IsShown() then win:Hide() else win:Show() end
end

function ns.RefreshWindow()
  if win and win:IsShown() and tabs.current and page[tabs.current] then page[tabs.current]() end
end

local function Slash(msg)
  local cmd = strtrim(tostring(msg or "")):lower()
  if cmd == "" then
    ns.ToggleWindow()
  elseif cmd == "hud" then
    local o = ns.db.opt
    o.hud = not o.hud
    if o.hud then o.hudAuto = false end
    ns.RefreshHUD()
  elseif cmd == "new" or cmd == "reset" then
    ns.NewSession()
    K.Print("new session started.")
  elseif cmd == "guide" then
    ns.ShowPage(2)
  elseif cmd == "zones" then
    ns.ShowPage(3)
  elseif cmd == "options" then
    ns.ShowPage(4)
  elseif cmd == "track" then
    ns.ToggleTracking()
  else
    K.Print("/agather  window   |  /agather hud  session panel on/off")
    K.Print("/agather guide | zones | options | new (new session) | track (herbs <> ore)")
  end
end

function ns.BuildUI()
  BuildHUD()
  win = K.Window("AureliaGatherWindow", "Aurelia  |cff9a968fGathering|r", 640, 470, ns.db.winPos)
  BuildSession(NewPage(1))
  BuildGuide(NewPage(2))
  BuildZones(NewPage(3))
  BuildOptions(NewPage(4))
  tabs = K.Tabs(win, { "Session", "Guide", "Zones", "Options" }, function(i)
    for j, p in ipairs(pages) do p:SetShown(j == i) end
    if page[i] then page[i]() end
  end)
  win:SetScript("OnShow", function() tabs.Select(tabs.current or 1) end)
  ns.mm = K.MinimapButton(K.ICON, ns.db.opt.minimap, function(btn)
    if btn == "RightButton" then
      local o = ns.db.opt
      o.hud = not o.hud
      if o.hud then o.hudAuto = false end
      ns.RefreshHUD()
    else
      ns.ToggleWindow()
    end
  end, ns.title, function() return ns.TipText() end)
  SLASH_AURELIAGATHER1 = "/agather"
  SLASH_AURELIAGATHER2 = "/gathering"
  SlashCmdList.AURELIAGATHER = Slash
  C_Timer.NewTicker(5, function()
    ns.RefreshHUD()
    if win:IsShown() and tabs.current == 1 then page[1]() end
  end)
  ns.RefreshHUD()
end

function AureliaGather_OnAddonCompartmentClick()
  ns.ToggleWindow()
end
