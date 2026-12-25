--[[ UI/MainFrame.lua — la ventana de El Tártaro.
  Diseño: barra superior (nombre, óbolos, sincronía, hermandad clásica) · navegación por "círculos" del abismo a la
  izquierda · cabecera con la pantalla de carga de una banda del juego · subpestañas en cápsula · contenido.
  Los módulos registran pestañas: TT.UI:RegisterTab{ key, label, build(panel), refresh(panel), badge(), officer }
  TT.UI:Open(clave) acepta una pestaña ("botin") o un círculo ("jueces").
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Theme = TT.Theme

local UI = TT.UI
UI.tabs, UI.built = UI.tabs or {}, UI.built or {}
local W = UI.W
LibStub("AceEvent-3.0"):Embed(UI)

local LS = "Interface\\Glues\\LoadingScreens\\"
local IC = "Interface\\Icons\\"
UI.AREAS = {
  { key = "umbral", label = "El Umbral", icon = IC .. "Spell_Shadow_DemonicEmpathy", hero = LS .. "LoadScreenIcecrownCitadel", heroY = 0.42,
    desc = "La entrada al Tártaro: lo que te espera esta semana, tus óbolos, tus avisos y las almas de la hermandad.",
    tabs = { "inicio", "almas" } },
  { key = "cadenas", label = "Las Cadenas", icon = IC .. "INV_Misc_Horn_01", hero = LS .. "LoadScreenArgentRaid", heroY = 0.45,
    desc = "Encadénate a una banda con tu rol. Quien rompe su cadena pierde fiabilidad. Composición de cada banda.",
    tabs = { "convocatorias", "raidcomp" } },
  { key = "jueces", label = "Los Tres Jueces", icon = IC .. "Spell_Holy_RighteousFury", hero = LS .. "LoadScreenRubySanctum", heroY = 0.45,
    desc = "Minos, Éaco y Radamantis juzgan el botín: consejo, subasta de óbolos, SoftReserve o tirada libre.",
    tabs = { "botin", "reservas", "historial" } },
  { key = "obolo", label = "El Óbolo", icon = IC .. "INV_Misc_Coin_17", hero = LS .. "LoadScreenChampionsHall", heroY = 0.45,
    desc = "La moneda de Caronte: se gana asistiendo, llegando a tiempo y derribando jefes; se gasta en el botín.",
    tabs = { "saldos", "movimientos" } },
  { key = "abismo", label = "El Abismo", icon = IC .. "Achievement_Dungeon_Icecrown_IcecrownEntrance", hero = LS .. "LoadScreenUlduarRaid", heroY = 0.42,
    desc = "Cerbero guarda la puerta, los Titanes esperan encadenados y la Estigia recuerda a cada caído.",
    tabs = { "cerbero", "titanes", "estigia" } },
  { key = "eliseos", label = "Campos Elíseos", icon = IC .. "INV_Axe_113", hero = LS .. "LoadScreenHallofLegends", heroY = 0.40,
    desc = "Los legendarios de la hermandad y el salón de la fama: primeras muertes, gestas y héroes del mes.",
    tabs = { "legends", "fama" } },
  { key = "palacio", label = "Palacio de Hades", icon = IC .. "Trade_BlackSmithing", hero = LS .. "LoadScreenNaxxramas", heroY = 0.45,
    desc = "El Purgatorio de los aspirantes, la Forja de Hefesto con cada artesano y el Erario del banco.",
    tabs = { "purgatorio", "forja", "erario" } },
  { key = "suplicios", label = "Los Suplicios", icon = IC .. "INV_Misc_Dice_01", hero = LS .. "LoadScreenChampionsHall", heroY = 0.60,
    desc = "Para pasarlo bien: la Roca de Sísifo, el Banquete de Tántalo y los juramentos de cada noche.",
    tabs = { "sisifo", "tantalo", "juramentos" } },
  { key = "trono", label = "El Trono", icon = IC .. "INV_Misc_Gear_01", hero = LS .. "LoadScreenNaxxramas", heroY = 0.70,
    desc = "Las leyes del Tártaro: opciones de la hermandad y el libro firmado con cada cambio.",
    tabs = { "opciones", "registro" } },
}

local AREA_OF = {}
for _, a in ipairs(UI.AREAS) do for _, k in ipairs(a.tabs) do AREA_OF[k] = a.key end end

function UI:RegisterTab(def)
  -- las pestañas portadas pueden traer su propia etiqueta en inglés: manda la del Tártaro
  local names = { legends = "Legendarios", raidcomp = "Composición" }
  if names[def.key] then def.label = L[names[def.key]] end
  self.tabs[#self.tabs + 1] = def
  if self.frame then self:RefreshNav() end
end

function UI:TabDef(key) for _, def in ipairs(self.tabs) do if def.key == key then return def end end end
function UI:AreaOf(tabKey) return AREA_OF[tabKey] or "umbral" end
function UI:AreaDef(key) for _, a in ipairs(self.AREAS) do if a.key == key then return a end end end

local function visible(def) return def and (not def.officer or ns.Permissions.IsOfficer()) end

function UI:AreaTabs(areaKey)
  local area, out, seen = self:AreaDef(areaKey), {}, {}
  for _, k in ipairs(area and area.tabs or {}) do
    local def = self:TabDef(k)
    if visible(def) then out[#out + 1] = def; seen[k] = true end
  end
  for _, def in ipairs(self.tabs) do
    if not seen[def.key] and self:AreaOf(def.key) == areaKey and not AREA_OF[def.key] and visible(def) then out[#out + 1] = def end
  end
  return out
end

------------------------------------------------------------------------ piezas
local function framedIcon(parent, size, layer)
  local f = CreateFrame("Frame", nil, parent)
  f:SetWidth(size); f:SetHeight(size)
  Theme:ApplyPanel(f, "bg", 1, "borderHi")
  f.tex = f:CreateTexture(nil, layer or "ARTWORK")
  f.tex:SetPoint("TOPLEFT", 2, -2); f.tex:SetPoint("BOTTOMRIGHT", -2, 2)
  f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  function f:SetTexture(t) self.tex:SetTexture(t) end
  return f
end
UI.FramedIcon = framedIcon

local function navButton(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(46)
  b.bg = Theme:Gradient(b, "HORIZONTAL", "soul", 0.22, "soul", 0, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:Hide()
  b.hover = Theme:Solid(b, "panelHi", 1, "BORDER"); b.hover:SetAllPoints(); b.hover:Hide()
  b.bar = Theme:Solid(b, "soul", 1, "ARTWORK"); b.bar:SetPoint("TOPLEFT", 0, -6); b.bar:SetPoint("BOTTOMLEFT", 0, 6); b.bar:SetWidth(3); b.bar:Hide()
  b.frame = framedIcon(b, 32); b.frame:SetPoint("LEFT", 14, 0)
  b.icon = b.frame.tex
  b.text = Theme:Text(b, "body", "textDim"); b.text:SetPoint("LEFT", b.frame, "RIGHT", 11, 0); b.text:SetPoint("RIGHT", -34, 0)
  b.badge = W.Badge(b, "", "soul"); b.badge:SetPoint("RIGHT", -10, 0); b.badge:Hide()
  b:SetScript("OnEnter", function(self)
    if not self.active then self.hover:Show() end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(self.label, 1, 1, 1)
    GameTooltip:AddLine(self.desc, 0.62, 0.56, 0.5, true); GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self) self.hover:Hide(); GameTooltip:Hide() end)
  return b
end

local function pill(parent, colorKey)
  local f = CreateFrame("Button", nil, parent)
  f:SetHeight(28)
  Theme:ApplyPanel(f, "panelHi", 1, "border")
  f.dot = Theme:Solid(f, colorKey or "harvest", 1, "ARTWORK"); f.dot:SetWidth(8); f.dot:SetHeight(8); f.dot:SetPoint("LEFT", 10, 0)
  f.fs = Theme:Text(f, "small", "text"); f.fs:SetPoint("LEFT", f.dot, "RIGHT", 7, 0)
  function f:Set(text, key)
    self.fs:SetText(text or "")
    self.dot:SetTexture(Theme.WHITE); self.dot:SetVertexColor(Theme:Color(key or "harvest"))
    self:SetWidth(self.fs:GetStringWidth() + 32)
  end
  f:SetScript("OnEnter", function(self)
    self:SetBackdropBorderColor(Theme:Color("soul"))
    if self.tip then GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT"); self.tip(GameTooltip); GameTooltip:Show() end
  end)
  f:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(Theme:Color("border")); GameTooltip:Hide() end)
  return f
end

------------------------------------------------------------------------ construcción
function UI:Build()
  local db = TT.db.profile.mainFrame
  local f = CreateFrame("Frame", "ElTartaroMainFrame", UIParent)
  f:SetWidth(db.w); f:SetHeight(db.h)
  f:SetPoint(db.point, UIParent, db.relPoint or db.point, db.x, db.y)
  f:SetScale(db.scale or 1)
  f:SetFrameStrata("HIGH"); f:SetToplevel(true)
  f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
  f:SetResizable(true); f:SetMinResize(1100, 700); f:SetMaxResize(1700, 1050)
  Theme:ApplyPanel(f, "bg", 0.98, "borderHi")
  Theme:Shadow(f, 10)
  tinsert(UISpecialFrames, "ElTartaroMainFrame")

  -- barra superior
  local top = CreateFrame("Frame", nil, f)
  top:SetPoint("TOPLEFT", 1, -1); top:SetPoint("TOPRIGHT", -1, -1); top:SetHeight(58)
  Theme:ApplyPanel(top, "panel", 1, "panel")
  top.grad = Theme:Gradient(top, "HORIZONTAL", "soul", 0.14, "panel", 0, "BORDER"); top.grad:SetAllPoints()
  top.line = Theme:AccentLine(top, "soul", 1); top.line:SetPoint("BOTTOMLEFT"); top.line:SetPoint("BOTTOMRIGHT")
  top:EnableMouse(true); top:RegisterForDrag("LeftButton")
  top:SetScript("OnDragStart", function() f:StartMoving() end)
  top:SetScript("OnDragStop", function()
    f:StopMovingOrSizing()
    local point, _, relPoint, x, y = f:GetPoint()
    db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
  end)
  -- emblema: hasta que llegue el logo de la hermandad, un icono del juego
  self.crest = framedIcon(top, 42); self.crest:SetPoint("LEFT", 14, 0)
  self.crest:SetTexture(IC .. "Spell_Shadow_DemonicEmpathy"); self.crest:SetBackdropBorderColor(Theme:Color("gold"))
  local title = Theme:Text(top, "big", "text"); title:SetPoint("TOPLEFT", self.crest, "TOPRIGHT", 12, 2)
  title:SetText("|cffc9a15aEl|r Tártaro")
  local subtitle = Theme:Text(top, "tiny", "soul"); subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 1, 0)
  subtitle:SetText(L["SUITE DE HERMANDAD"])
  self.guildLine = Theme:Text(top, "small", "textDim"); self.guildLine:SetPoint("LEFT", subtitle, "RIGHT", 8, 0)

  local close = W.Button(top, "X", "subtle", 30, 30, function() f:Hide() end)
  close:SetPoint("RIGHT", -12, 0)
  self.syncPill = pill(top, "harvest"); self.syncPill:SetPoint("RIGHT", close, "LEFT", -10, 0)
  self.syncPill:SetScript("OnClick", function() if TT.Sync then TT.Sync:SyncNow(true) end end)
  self.syncPill.tip = function(tt) UI:SyncTooltip(tt) end
  self.obPill = pill(top, "gold"); self.obPill:SetPoint("RIGHT", self.syncPill, "LEFT", -8, 0)
  self.obPill:SetScript("OnClick", function() UI:Open("saldos") end)
  local classic = W.Button(top, L["Hermandad clásica"], "ghost", 160, 30, function() UI:OpenClassicGuild() end)
  classic:SetIcon(IC .. "INV_Misc_Tournaments_banner_Orc")
  classic:SetPoint("RIGHT", self.obPill, "LEFT", -12, 0)
  classic.tooltip = L["Abre la ventana de hermandad de Blizzard (lista, rangos e información). La de El Tártaro se cierra."]
  self.liveBtn = W.Button(top, L["Botín en vivo"], "primary", 140, 30, function() UI:Open("botin") end)
  self.liveBtn:SetIcon(IC .. "INV_Misc_Bag_10_Red")
  self.liveBtn:SetPoint("RIGHT", classic, "LEFT", -8, 0); self.liveBtn:Hide()

  -- navegación
  local nav = CreateFrame("Frame", nil, f)
  nav:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 0); nav:SetPoint("BOTTOMLEFT", 1, 25); nav:SetWidth(222)
  Theme:ApplyPanel(nav, "panel", 1, "panel")
  nav.glow = Theme:Gradient(nav, "VERTICAL", "soul", 0.07, "panel", 0, "BORDER"); nav.glow:SetAllPoints()
  nav.edge = Theme:Solid(nav, "border", 1, "ARTWORK"); nav.edge:SetWidth(1); nav.edge:SetPoint("TOPRIGHT"); nav.edge:SetPoint("BOTTOMRIGHT")
  local navCap = Theme:Text(nav, "tiny", "textDim"); navCap:SetPoint("TOPLEFT", 18, -14); navCap:SetText(L["LOS CÍRCULOS"])
  self.nav = nav

  local me = CreateFrame("Frame", nil, nav)
  me:SetPoint("BOTTOMLEFT", 8, 8); me:SetPoint("BOTTOMRIGHT", -8, 8); me:SetHeight(54)
  Theme:Card(me, "gold")
  me.frame = framedIcon(me, 32); me.frame:SetPoint("LEFT", 10, 0)
  me.icon = me.frame.tex
  me.name = Theme:Text(me, "body", "text"); me.name:SetPoint("TOPLEFT", me.frame, "TOPRIGHT", 10, -1)
  me.rank = Theme:Text(me, "small", "textDim"); me.rank:SetPoint("TOPLEFT", me.name, "BOTTOMLEFT", 0, -4)
  self.meCard = me

  -- barra de estado
  local status = CreateFrame("Frame", nil, f)
  status:SetPoint("BOTTOMLEFT", 1, 1); status:SetPoint("BOTTOMRIGHT", -1, 1); status:SetHeight(24)
  Theme:ApplyPanel(status, "panel", 1, "panel")
  status.line = Theme:Solid(status, "border", 1, "ARTWORK"); status.line:SetHeight(1); status.line:SetPoint("TOPLEFT"); status.line:SetPoint("TOPRIGHT")
  self.statusText = Theme:Text(status, "small", "textDim"); self.statusText:SetPoint("LEFT", 12, 0)

  local grip = CreateFrame("Button", nil, f)
  grip:SetWidth(16); grip:SetHeight(16); grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    db.w, db.h = math.floor(f:GetWidth()), math.floor(f:GetHeight())
  end)

  -- cabecera del círculo: pantalla de carga recortada, oscurecida a la izquierda y abajo
  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT", nav, "TOPRIGHT", 0, 0); head:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, 0); head:SetHeight(128)
  self.areaHero = head:CreateTexture(nil, "BACKGROUND"); self.areaHero:SetAllPoints()
  head.dim = Theme:Solid(head, "bg", 0.35, "BORDER"); head.dim:SetAllPoints()
  head.left = Theme:Gradient(head, "HORIZONTAL", "bg", 0.95, "bg", 0, "BORDER")
  head.left:SetPoint("TOPLEFT"); head.left:SetPoint("BOTTOMLEFT"); head.left:SetWidth(560)
  head.fade = Theme:Gradient(head, "VERTICAL", "bg", 1, "bg", 0, "BORDER")
  head.fade:SetPoint("BOTTOMLEFT"); head.fade:SetPoint("BOTTOMRIGHT"); head.fade:SetHeight(70)
  head.ember = Theme:Gradient(head, "VERTICAL", "soul", 0.10, "soul", 0, "BORDER")
  head.ember:SetPoint("BOTTOMLEFT"); head.ember:SetPoint("BOTTOMRIGHT"); head.ember:SetHeight(40)
  head.line = Theme:AccentLine(head, "soul", 1); head.line:SetPoint("BOTTOMLEFT"); head.line:SetPoint("BOTTOMRIGHT")
  self.areaFrame = framedIcon(head, 56, "OVERLAY"); self.areaFrame:SetPoint("TOPLEFT", 22, -14)
  self.areaFrame:SetBackdropBorderColor(Theme:Color("soul"))
  self.areaIcon = self.areaFrame.tex
  self.areaKicker = Theme:Text(head, "tiny", "soul"); self.areaKicker:SetPoint("TOPLEFT", self.areaFrame, "TOPRIGHT", 16, -2)
  self.areaTitle = Theme:Text(head, "huge", "text"); self.areaTitle:SetPoint("TOPLEFT", self.areaKicker, "BOTTOMLEFT", -1, -1)
  self.areaTitle:SetShadowColor(0, 0, 0, 1); self.areaTitle:SetShadowOffset(2, -2)
  self.areaDesc = Theme:Text(head, "small", "text"); self.areaDesc:SetPoint("TOPLEFT", self.areaTitle, "BOTTOMLEFT", 1, -2)
  self.areaDesc:SetPoint("RIGHT", head, "RIGHT", -24, 0)
  self.areaDesc:SetShadowColor(0, 0, 0, 1)
  head:SetScript("OnSizeChanged", function() UI:FitHero() end)
  self.subRow = CreateFrame("Frame", nil, head)
  self.subRow:SetPoint("BOTTOMLEFT", 20, 8); self.subRow:SetPoint("BOTTOMRIGHT", -20, 8); self.subRow:SetHeight(32)
  self.head = head

  local content = CreateFrame("Frame", nil, f)
  content:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 20, -14)
  content:SetPoint("BOTTOMRIGHT", status, "TOPRIGHT", -20, 14)
  self.content = content

  self.frame = f
  self.subTabs = {}
  self:RefreshNav()
  f:SetScript("OnShow", function()
    UI:RefreshHeader()
    Theme:PlaySound("igCharacterInfoOpen")
    UI.statusTimer = TT:ScheduleRepeatingTimer(function() UI:RefreshHeader() end, 5)
  end)
  f:SetScript("OnHide", function()
    if UI.statusTimer then TT:CancelTimer(UI.statusTimer, true); UI.statusTimer = nil end
    if UI.CloseDialogs then UI:CloseDialogs() end
    Theme:PlaySound("igCharacterInfoClose")
  end)
  f:Hide()

  self:RegisterMessage("TT_LEDGER_APPLIED", "QueueRefresh")
  self:RegisterMessage("TT_LEDGER_REBUILT", "QueueRefresh")
  self:RegisterMessage("TT_ROSTER_UPDATED", "QueueRefresh")
  self:RegisterMessage("TT_LOOT_CHANGED", "QueueRefresh")
  self:RegisterMessage("TT_SYNC_STATE", function() UI:RefreshHeader() end)
end

------------------------------------------------------------------------ navegación
function UI:RefreshNav()
  if not self.nav then return end
  self.navButtons = self.navButtons or {}
  for _, b in ipairs(self.navButtons) do b:Hide() end
  local y, i = -32, 0
  for n, area in ipairs(self.AREAS) do
    local tabs = self:AreaTabs(area.key)
    if #tabs > 0 then
      i = i + 1
      local b = self.navButtons[i] or navButton(self.nav)
      self.navButtons[i] = b
      b.area, b.label, b.desc = area.key, L[area.label], L[area.desc]
      b.icon:SetTexture(area.icon)
      b.text:SetText(format("|cff54403a%s|r  %s", tostring(n), L[area.label]))
      local badge
      for _, def in ipairs(tabs) do
        local v = def.badge and def.badge()
        if v and v ~= "" and v ~= 0 then badge = v; break end
      end
      if badge then b.badge:SetLabel(tostring(badge)); b.badge:Show() else b.badge:Hide() end
      b:SetScript("OnClick", function() UI:SelectArea(area.key) end)
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, y); b:SetPoint("TOPRIGHT", -1, y); b:Show()
      y = y - 47
    end
  end
  self:PaintNav()
end

function UI:PaintNav()
  for _, b in ipairs(self.navButtons or {}) do
    local active = b.area == self.currentArea
    b.active = active
    if active then b.bar:Show(); b.bg:Show() else b.bar:Hide(); b.bg:Hide() end
    b.text:SetTextColor(Theme:Color(active and "text" or "textDim"))
    b.frame:SetBackdropBorderColor(Theme:Color(active and "soul" or "borderHi"))
    b.icon:SetDesaturated(not active); b.icon:SetAlpha(active and 1 or 0.75)
  end
end

function UI:BuildSubTabs(areaKey)
  if self.subTabs[areaKey] then return self.subTabs[areaKey] end
  local defs = {}
  for _, def in ipairs(self:AreaTabs(areaKey)) do
    local label = def.label or def.key
    defs[#defs + 1] = { key = def.key, label = label, width = math.max(118, (#label * 8) + 36) }
  end
  local row = W.Segments(self.subRow, defs, function(key) UI:Select(key) end)
  row:SetPoint("BOTTOMLEFT", 0, 0)
  self.subTabs[areaKey] = row
  return row
end

function UI:FitHero()
  local tex, head = self.areaHero, self.head
  if not (tex and head) then return end
  local w, h = head:GetWidth(), head:GetHeight()
  local area = self:AreaDef(self.currentArea or "umbral")
  local cy = area and area.heroY or 0.45
  if not w or w <= 0 or not h or h <= 0 then tex:SetTexCoord(0, 1, cy - 0.1, cy + 0.1); return end
  local band = math.min(1, (4 / 3) / (w / h))
  local topY = math.max(0, math.min(1 - band, cy - band / 2))
  tex:SetTexCoord(0, 1, topY, topY + band)
end

function UI:ShowAreaHeader(area, index)
  self.areaIcon:SetTexture(area.icon)
  self.areaHero:SetTexture(area.hero)
  self:FitHero()
  self.areaKicker:SetText(format(L["CÍRCULO %d"], index or 1))
  self.areaTitle:SetText(L[area.label])
  self.areaDesc:SetText(L[area.desc])
end

local function areaIndex(key) for i, a in ipairs(UI.AREAS) do if a.key == key then return i end end end

function UI:SelectArea(areaKey, tabKey)
  local area = self:AreaDef(areaKey)
  if not area then return end
  self.currentArea = areaKey
  self:ShowAreaHeader(area, areaIndex(areaKey))
  for k, row in pairs(self.subTabs) do if k ~= areaKey then row:Hide() end end
  local row = self:BuildSubTabs(areaKey)
  row:Show()
  self:PaintNav()
  local tabs = self:AreaTabs(areaKey)
  self.lastTab = self.lastTab or {}
  local key = tabKey or self.lastTab[areaKey] or (tabs[1] and tabs[1].key)
  if key then row:Select(key) end
end

function UI:Select(key)
  local areaKey = self:AreaOf(key)
  if areaKey ~= self.currentArea then
    self.currentArea = areaKey
    self:ShowAreaHeader(self:AreaDef(areaKey), areaIndex(areaKey))
    for k, r in pairs(self.subTabs) do if k ~= areaKey then r:Hide() end end
    self:BuildSubTabs(areaKey):Show()
    self:PaintNav()
  end
  local row = self.subTabs[areaKey]
  if row and row.current ~= key then
    for _, b in ipairs(row.buttons) do b:SetActive(b.key == key) end
    row.current = key
  end
  self.lastTab = self.lastTab or {}
  self.lastTab[areaKey] = key
  for k, panel in pairs(self.built) do if k ~= key then panel:Hide() end end
  local def = self:TabDef(key)
  if def and not self.built[key] then
    local panel = CreateFrame("Frame", nil, self.content)
    panel:SetAllPoints()
    local ok, err = pcall(def.build, panel)
    if not ok then
      local msg = Theme:Text(panel, "body", "blood"); msg:SetPoint("TOPLEFT"); msg:SetText(tostring(err))
      geterrorhandler()(err)
    end
    self.built[key] = panel
  end
  local panel = self.built[key]
  if panel then
    panel:Show()
    if def and def.refresh then
      local ok, err = pcall(def.refresh, panel)
      if not ok then geterrorhandler()(err) end
    end
  end
  self.current = key
end

------------------------------------------------------------------------ refresco
function UI:QueueRefresh()
  if not (self.frame and self.frame:IsShown()) or self.refreshPending then return end
  self.refreshPending = true
  TT:ScheduleTimer(function() UI.refreshPending = false; UI:RefreshCurrent() end, 0.5)
end

function UI:RefreshCurrent()
  local def = self.current and self:TabDef(self.current)
  local panel = self.current and self.built[self.current]
  if def and panel and def.refresh and panel:IsVisible() then
    local ok, err = pcall(def.refresh, panel)
    if not ok then TT:Debug("refresh error", self.current, err) end
  end
  self:RefreshHeader()
  self:RefreshNav()
end

function UI:SyncTooltip(tt)
  local S = TT.Sync
  tt:SetText(L["Sincronización"], 1, 1, 1)
  if not S then return end
  tt:AddLine(format(L["%d almas con el addon"], S:PeerCount()), 0.9, 0.9, 0.9)
  if S.lastSync then tt:AddLine(format(L["Últimos datos recibidos hace %s"], ns.Util.Duration(time() - S.lastSync)), 0.6, 0.55, 0.5) end
  if TT.ledger then tt:AddLine(format(L["%d entradas en el libro"], TT.ledger:Count()), 0.6, 0.55, 0.5) end
  tt:AddLine(L["Clic para sincronizar ahora."], 0.89, 0.4, 0.18)
end

function UI:RefreshHeader()
  if not self.frame then return end
  local Ob = TT.Obolos
  self.obPill:Set(Theme:Ob(Ob and TT.ledger and Ob:Balance(TT:Me()).net or 0), "gold")
  local S = TT.Sync
  if S then local state, key = S:StateText(); self.syncPill:Set(state, key) end
  local guild = GetGuildInfo("player")
  self.guildLine:SetText(guild and ("<" .. guild .. ">") or "")
  local _, classFile = UnitClass("player")
  Theme:SetClassIcon(self.meCard.icon, classFile)
  self.meCard.name:SetText(Theme:ClassHex(classFile, TT:Me() or "?"))
  local _, rankName = GetGuildInfo("player")
  local lvl = ns.Permissions.MyLevel()
  local LV = ns.Permissions.LEVEL
  self.meCard.rank:SetText((lvl >= LV.LEADER and L["Señor del Tártaro"]) or (lvl >= LV.OFFICER and L["Juez"])
    or (lvl >= LV.COUNCIL and L["Consejo"]) or rankName or L["Alma"])
  local live = TT.Jueces and TT.Jueces:HasLive()
  if live then self.liveBtn:Show() else self.liveBtn:Hide() end
  local parts = { "v" .. TT.VERSION }
  if S then parts[#parts + 1] = format(L["%d almas con el addon"], S:PeerCount()) end
  if TT.ledger then parts[#parts + 1] = format(L["%d entradas en el libro"], TT.ledger:Count()) end
  if not IsInGuild() then parts[#parts + 1] = Theme:Hex("blood", L["Únete a una hermandad para usar los sistemas compartidos."]) end
  self.statusText:SetText(table.concat(parts, "   |cff54403a|||r   "))
end

------------------------------------------------------------------------ abrir
function UI:Open(key)
  if not self.frame then self:Build() end
  self.frame:Show()
  if key and self:AreaDef(key) then return self:SelectArea(key) end
  key = key or self.current
  if key and self:TabDef(key) then return self:Select(key) end
  self:SelectArea(self.currentArea or self.AREAS[1].key)
end

function UI:Toggle()
  if not self.frame then self:Build() end
  if self.frame:IsShown() then self.frame:Hide() else self:Open() end
end

function UI:QuickMenu(anchor)
  W.Menu(anchor, {
    { label = L["El Umbral"], func = function() UI:Open("inicio") end },
    { label = L["Convocatorias"], func = function() UI:Open("convocatorias") end },
    { label = L["Botín"], func = function() UI:Open("botin") end },
    { label = L["Cerbero"], func = function() if TT.Cerbero then TT.Cerbero:Start() end end },
    { label = L["Óbolos"], func = function() UI:Open("saldos") end },
    { label = L["Hermandad clásica"], func = function() UI:OpenClassicGuild() end },
  })
end

--- Ventana de hermandad de Blizzard
function UI:OpenClassicGuild()
  if InCombatLockdown() then return end
  if self.frame then self.frame:Hide() end
  ToggleFriendsFrame(3)
end

-- Botón para volver desde la ventana de Blizzard
local back = CreateFrame("Frame")
back:RegisterEvent("PLAYER_LOGIN")
back:SetScript("OnEvent", function()
  if not GuildFrame or UI.backButton then return end
  local b = W.Button(GuildFrame, "El Tártaro", "primary", 110, 22, function() HideUIPanel(FriendsFrame); UI:Open() end)
  b:SetPoint("TOPRIGHT", GuildFrame, "TOPRIGHT", -40, -14)
  UI.backButton = b
end)
