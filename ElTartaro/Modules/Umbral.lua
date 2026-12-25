--[[ Modules/Umbral.lua — El Umbral: la entrada del Tártaro.
  · Inicio: próxima convocatoria (encadenarse desde aquí), tus óbolos y fiabilidad, cifras de la hermandad,
    las Erinias (recordatorios de lo que te toca) y la actividad reciente del libro.
  · Almas: la lista de la hermandad con óbolos, fiabilidad y última conexión.
  Las Erinias también avisan por el chat al entrar.
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme, Perm = ns.Util, TT.Theme, ns.Permissions
local UI = TT.UI
local W, Kit = UI.W, UI.Kit
local CA = TT.Cadenas

local U = {}
TT.Umbral = U
LibStub("AceEvent-3.0"):Embed(U)
LibStub("AceTimer-3.0"):Embed(U)

------------------------------------------------------------------------ las Erinias
--- Recordatorios: { { text, tab, color, icon } }
function U:Reminders()
  -- se pide a menudo (insignias de la navegación): se recalcula como mucho cada 3 s
  if self.remCache and GetTime() - self.remAt < 3 then return self.remCache end
  local out = {}
  self.remCache, self.remAt = out, GetTime()
  local function add(text, tab, color, icon) out[#out + 1] = { text = text, tab = tab, color = color or "soul", icon = icon } end
  local me = TT:Me()
  local ev = CA:Next()
  if ev and not CA:MySignup(ev.id) then
    add(format(L["No te has encadenado a %s (%s)."], ev.title or "?", date("%a %d %H:%M", ev.at)), "convocatorias", "soul", CA.RaidIcon(ev.raid))
  end
  local gear = TT.Cerbero.ScanSelf()
  if gear.ench > 0 or gear.gems > 0 then
    add(format(L["Cerbero ve %d piezas sin encantar y %d huecos sin gema en tu equipo."], gear.ench, gear.gems), "cerbero", "warn",
      "Interface\\Icons\\Ability_Hunter_Pet_Wolf")
  end
  if gear.dur < 40 then add(format(L["Tu equipo está al %d %% de durabilidad: repara."], gear.dur), "cerbero", "blood", "Interface\\Icons\\Trade_BlackSmithing") end
  local orders = TT.Forja:MyOpenOrders()
  if orders > 0 then add(format(L["Tienes %d pedidos esperando en la Forja."], orders), "forja", "gold", "Interface\\Icons\\Trade_BlackSmithing") end
  local votes = TT.Purgatorio:Pending()
  if votes > 0 then add(format(L["%d aspirantes del Purgatorio esperan tu voto."], votes), "purgatorio", "sky", "Interface\\Icons\\Spell_Holy_Resurrection") end
  local list = TT.Jueces:CurrentList()
  if list and #TT.Jueces:MyReserves(list.id) == 0 then
    add(format(L["Hay reservas abiertas (%s) y no has reservado nada."], list.title or ""), "reservas", "harvest", "Interface\\Icons\\INV_Misc_Note_01")
  end
  for _, b in pairs(TT:View("su").bets or {}) do
    if not b.result and not b.wagers[me] then add(format(L["Juramento abierto: %s"], b.title or ""), "juramentos", "violet", "Interface\\Icons\\INV_Misc_Dice_01") break end
  end
  if Perm.IsOfficer() then
    local reqs = #TT.Erario:PendingReqs()
    if reqs > 0 then add(format(L["%d peticiones del banco sin responder."], reqs), "erario", "gold", "Interface\\Icons\\INV_Misc_Bag_10_Blue") end
    local LG = TT:GetModule("Legends", true)
    local apps = LG and #LG:PendingRequests() or 0
    if apps > 0 then add(format(L["%d postulaciones a legendario esperan al consejo."], apps), "legends", "gold", "Interface\\Icons\\INV_Axe_113") end
    if TT.Jueces.lastLoot and #TT.Jueces.lastLoot > 0 and not TT.Jueces.session then
      add(format(L["Hay %d objetos épicos en el último botín sin juzgar."], #TT.Jueces.lastLoot), "botin", "soul", "Interface\\Icons\\INV_Misc_Bag_10_Red")
    end
  end
  return out
end

U:RegisterMessage("TT_ROSTER_READY", function()
  U:ScheduleTimer(function()
    local r = U:Reminders()
    if #r > 0 then
      TT:Print(format(L["Las Erinias te recuerdan %d cosas:"], #r))
      for i = 1, math.min(4, #r) do TT:Print("  · " .. r[i].text) end
    end
  end, 20)
end)

------------------------------------------------------------------------ actividad
local DESCRIBE = {
  ["ob.award"] = function(e) return format(L["%s repartió %d óbolos a %d almas (%s)"], e.a, e.p.amount or 0, #(e.p.names or {}), e.p.reason or "") end,
  ["ob.charge"] = function(e) return format(L["%s cobró %d óbolos a %s (%s)"], e.a, e.p.amount or 0, e.p.name or "?", e.p.reason or "") end,
  ["ca.event"] = function(e) return e.p.cancel and format(L["%s canceló una convocatoria"], e.a) or format(L["%s convoca: %s"], e.a, e.p.title or "") end,
  ["ca.signup"] = function(e) return format(L["%s se encadena (%s)"], e.p.forName or e.a, L[CA.STATUS_LABEL[e.p.status] or "?"]) end,
  ["ca.roll"] = function(e) return format(L["%s pasó lista: %d presentes"], e.a, #(e.p.present or {})) end,
  ["lt.award"] = function(e) return format(L["Los Jueces entregan %s a %s"], e.p.link or "?", e.p.name or "?") end,
  ["ti.attempt"] = function(e) return e.p.kill and format(L["La hermandad derriba a un Titán (%s)"], e.p.boss or "?")
    or format(L["Intento contra %s: %.1f %%"], e.p.boss or "?", e.p.hp or 100) end,
  ["pg.add"] = function(e) return format(L["%s entra al Purgatorio"], e.p.name or "?") end,
  ["pg.decide"] = function(e) return format(L["Veredicto del Purgatorio: %s"], L[TT.Purgatorio.STATE[e.p.state] or e.p.state or "?"]) end,
  ["fg.order"] = function(e) return format(L["%s pide a la Forja: %s"], e.a, e.p.item or "") end,
  ["fm.add"] = function(e) return format(L["Nueva gloria en los Campos Elíseos: %s"], e.p.title or "") end,
  ["su.challenge"] = function(e) return e.p.remove and nil or format(L["Nuevo reto de Sísifo: %s"], e.p.title or "") end,
  ["su.bet"] = function(e) return format(L["Nuevo juramento: %s"], e.p.title or "") end,
  ["gd.legend"] = function(e) return e.p.status == "DONE" and format(L["¡%s forja un legendario!"], e.p.player or "?") or nil end,
  ["es.night"] = function(e) return format(L["%s publicó una noche en la Estigia (%d muertes)"], e.a, e.p.total or 0) end,
}
function U:Activity(limit)
  if not TT.ledger then return {} end
  local out = {}
  for _, e in ipairs(TT.ledger:Recent(120)) do
    local f = DESCRIBE[e.k]
    local text = f and not TT.ledger:IsReverted(e.id) and f(e)
    if text then out[#out + 1] = { t = e.t, text = text, k = e.k } end
    if #out >= (limit or 40) then break end
  end
  return out
end

------------------------------------------------------------------------ Inicio
local Home = {}

function Home:Build(panel)
  self.panel = panel
  -- próxima convocatoria (tarjeta grande)
  local nx = W.Card(panel, L["Próxima convocatoria"], "gold", "Interface\\Icons\\INV_Misc_Horn_01")
  nx:SetPoint("TOPLEFT"); nx:SetPoint("RIGHT", panel, "CENTER", 90, 0); nx:SetHeight(200)
  self.next = nx
  local b = nx.body
  nx.raidIcon = b:CreateTexture(nil, "ARTWORK"); nx.raidIcon:SetWidth(64); nx.raidIcon:SetHeight(64); nx.raidIcon:SetPoint("TOPLEFT")
  nx.title = Theme:Text(b, "big", "text"); nx.title:SetPoint("TOPLEFT", nx.raidIcon, "TOPRIGHT", 14, 0); nx.title:SetPoint("RIGHT", b, "RIGHT", -150, 0)
  nx.when = Theme:Text(b, "small", "textDim"); nx.when:SetPoint("TOPLEFT", nx.title, "BOTTOMLEFT", 0, -3)
  nx.count = Theme:Text(b, "kpi", "soul"); nx.count:SetPoint("TOPRIGHT", 0, -2); nx.count:SetJustifyH("RIGHT")
  nx.countCap = Theme:Text(b, "tiny", "textDim"); nx.countCap:SetPoint("TOPRIGHT", nx.count, "BOTTOMRIGHT", 0, -2); nx.countCap:SetText(L["PARA EL PULL"])
  nx.bars = {}
  for i, role in ipairs({ "TANK", "HEALER", "DPS" }) do
    local ic = CA.RoleIcon(b, role, 20)
    ic:SetPoint("TOPLEFT", (i - 1) * 190, -82)
    local bar = W.ProgressBar(b, role == "TANK" and "sky" or (role == "HEALER" and "harvest" or "soul"), 16)
    bar:SetPoint("LEFT", ic, "RIGHT", 6, 0); bar:SetWidth(150)
    nx.bars[role] = bar
  end
  nx.yes = W.Button(b, L["Me encadeno"], "primary", 130, 28, function() local ev = CA:Next(); if ev then CA:SignUp(ev, "yes") end end)
  nx.yes:SetPoint("BOTTOMLEFT")
  nx.maybe = W.Button(b, L["Quizá"], "ghost", 80, 28, function() local ev = CA:Next(); if ev then CA:SignUp(ev, "maybe") end end)
  nx.maybe:SetPoint("LEFT", nx.yes, "RIGHT", 6, 0)
  nx.no = W.Button(b, L["No voy"], "danger", 80, 28, function() local ev = CA:Next(); if ev then CA:SignUp(ev, "no") end end)
  nx.no:SetPoint("LEFT", nx.maybe, "RIGHT", 6, 0)
  nx.all = W.Button(b, L["Ver todas"], "subtle", 100, 28, function() UI:Open("convocatorias") end)
  nx.all:SetPoint("BOTTOMRIGHT")
  nx.none = Kit.Empty(nx, L["No hay convocatorias. Los oficiales las crean en Las Cadenas."])

  -- tu alma
  local me = W.Card(panel, L["Tu alma"], "soul", "Interface\\Icons\\Spell_Shadow_DemonicEmpathy")
  me:SetPoint("TOPLEFT", nx, "TOPRIGHT", 12, 0); me:SetPoint("TOPRIGHT"); me:SetHeight(200)
  self.me = me
  me.ob = Theme:Text(me.body, "huge", "gold"); me.ob:SetPoint("TOPLEFT")
  me.obCap = Theme:Text(me.body, "small", "textDim"); me.obCap:SetPoint("TOPLEFT", me.ob, "BOTTOMLEFT", 0, -2)
  me.rel = W.ProgressBar(me.body, "harvest", 18); me.rel:SetPoint("TOPLEFT", me.obCap, "BOTTOMLEFT", 0, -16); me.rel:SetPoint("RIGHT", me.body, "RIGHT")
  me.relCap = Theme:Text(me.body, "small", "textDim"); me.relCap:SetPoint("TOPLEFT", me.rel, "BOTTOMLEFT", 0, -4); me.relCap:SetPoint("RIGHT", me.body, "RIGHT")
  me.loot = Theme:Text(me.body, "small", "text"); me.loot:SetPoint("BOTTOMLEFT"); me.loot:SetPoint("RIGHT", me.body, "RIGHT")

  self.stats = Kit.Stats(panel, {
    { L["Titanes caídos"], "harvest", "Interface\\Icons\\Achievement_Boss_LichKing" },
    { L["Almas conectadas"], "sky", "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend" },
    { L["Botín de la semana"], "gold", "Interface\\Icons\\INV_Misc_Bag_10_Red" },
    { L["Tributo de sangre"], "blood", "Interface\\Icons\\Spell_Shadow_DeathScream" },
  }, 78)
  self.stats:SetPoint("TOPLEFT", nx, "BOTTOMLEFT", 0, -12); self.stats:SetPoint("RIGHT", panel, "RIGHT")

  -- Erinias
  local er = W.Card(panel, L["Las Erinias"], "blood", "Interface\\Icons\\Spell_Shadow_Possession")
  er:SetPoint("TOPLEFT", self.stats, "BOTTOMLEFT", 0, -12); er:SetPoint("BOTTOMRIGHT", panel, "BOTTOM", -6, 0)
  self.er = er
  er.rows = {}
  er.none = Theme:Text(er.body, "body", "harvest"); er.none:SetPoint("TOPLEFT"); er.none:SetText(L["Las Erinias duermen: no tienes nada pendiente."])

  local act = W.Card(panel, L["Lo último en el Tártaro"], "soul", "Interface\\Icons\\INV_Misc_Book_09")
  act:SetPoint("TOPLEFT", er, "TOPRIGHT", 12, 0); act:SetPoint("BOTTOMRIGHT")
  self.act = W.ListView(act.body, {
    { key = "t", label = L["Cuándo"], width = 80, get = function(r) return (Kit.Ago(r.t):gsub("^" .. L["hace "], "")) end },
    { key = "text", label = L["Qué pasó"], weight = 1 },
  }, 20)
  self.act:SetAllPoints()
  U:ScheduleRepeatingTimer(function() if Home.panel and Home.panel:IsVisible() then Home:RefreshNext() end end, 1)
end

local function reminderRow(parent)
  local r = CreateFrame("Button", nil, parent)
  r:SetHeight(30)
  r.bg = Theme:Solid(r, "panelHi", 1, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetAlpha(0.5)
  r.bar = Theme:Solid(r, "soul", 1, "ARTWORK"); r.bar:SetWidth(3); r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT")
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetWidth(22); r.icon:SetHeight(22); r.icon:SetPoint("LEFT", 10, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.text = Theme:Text(r, "small", "text"); r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0); r.text:SetPoint("RIGHT", -8, 0)
  r:SetScript("OnEnter", function(self) self.bg:SetAlpha(1) end)
  r:SetScript("OnLeave", function(self) self.bg:SetAlpha(0.5) end)
  r:SetScript("OnClick", function(self) if self.tab then UI:Open(self.tab) end end)
  return r
end

function Home:RefreshNext()
  local nx, ev = self.next, CA:Next()
  if not ev then
    nx.body:Hide(); nx.none:Show(); return
  end
  nx.body:Show(); nx.none:Hide()
  local left = (ev.at or 0) - time()
  nx.count:SetText(left > 0 and Util.Duration(left) or L["¡Ya!"])
end

function Home:Refresh()
  if not self.panel then return end
  local ev = CA:Next()
  local nx = self.next
  if ev then
    nx.raidIcon:SetTexture(CA.RaidIcon(ev.raid))
    nx.title:SetText(ev.title or "")
    nx.when:SetText(format("%s  ·  %s %s%s", date("%A %d/%m  %H:%M", ev.at), CA.RaidName(ev.raid), ev.size or "", ev.heroic and " H" or ""))
    local c = ns.RoleCount(CA:Signups(ev.id))
    for role, bar in pairs(nx.bars) do
      local need = ev.need and ev.need[role] or 0
      bar:SetProgress(c[role], need > 0 and need or math.max(1, c[role]), format("%d / %d", c[role], need))
    end
    local mine = CA:MySignup(ev.id)
    nx.yes:SetActive(mine and mine.status == "yes"); nx.maybe:SetActive(mine and mine.status == "maybe"); nx.no:SetActive(mine and mine.status == "no")
  end
  self:RefreshNext()

  local me = TT:Me()
  local bal = TT.Obolos:Balance(me)
  local rank, total = TT.Obolos:Rank(me)
  self.me.ob:SetText(Theme:Ob(bal.net))
  self.me.obCap:SetText(rank and format(L["Puesto %d de %d · %d ganados · %d gastados"], rank, total, bal.earned, bal.spent) or L["Aún no tienes óbolos."])
  local r = (CA:View().rel or {})[me]
  local rel = ns.Reliability(r)
  self.me.rel:SetProgress(rel or 0, 100, rel and format(L["Fiabilidad %d %%"], rel) or L["Fiabilidad: sin bandas todavía"])
  self.me.relCap:SetText(r and format(L["%d cadenas cumplidas, %d rotas, %d tarde"], r.kept, r.broken, r.late) or "")
  local myLoot, weekLoot, weekAgo = 0, 0, time() - 7 * 86400
  for _, a in ipairs(TT:View("lt").awards or {}) do
    if a.name == me then myLoot = myLoot + 1 end
    if a.t >= weekAgo then weekLoot = weekLoot + 1 end
  end
  self.me.loot:SetText(format(L["Los Jueces te han entregado %d objetos."], myLoot))

  local down, bosses = 0, 0
  for _, t in pairs(TT:View("ti").titans or {}) do bosses = bosses + 1; if t.killed then down = down + 1 end end
  local s = self.stats.stats
  s[1]:Set(tostring(down), format(L["de %d Titanes intentados"], bosses))
  s[2]:Set(tostring(TT.RosterCache.online or 0), format(L["%d con el addon"], TT.Sync and TT.Sync:PeerCount() or 1))
  s[3]:Set(tostring(weekLoot), L["objetos entregados en 7 días"])
  local trib = TT.Estigia:Tribute()
  s[4]:Set(tostring(trib.total), format(L["muertes en %d noches"], trib.nights))

  local rem = U:Reminders()
  for i = #rem + 1, #self.er.rows do self.er.rows[i]:Hide() end
  for i, rm in ipairs(rem) do
    local row = self.er.rows[i] or reminderRow(self.er.body)
    self.er.rows[i] = row
    row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -(i - 1) * 34); row:SetPoint("RIGHT", self.er.body, "RIGHT")
    row.icon:SetTexture(rm.icon or "Interface\\Icons\\Spell_Shadow_Possession")
    row.text:SetText(rm.text); row.tab = rm.tab
    row.bar:SetTexture(Theme.WHITE); row.bar:SetVertexColor(Theme:Color(rm.color))
    row:Show()
  end
  if #rem == 0 then self.er.none:Show() else self.er.none:Hide() end
  self.act:SetData(U:Activity(40))
end

UI:RegisterTab({ key = "inicio", label = L["Inicio"], badge = function() local n = #U:Reminders(); return n > 0 and n or nil end,
  build = function(p) Home:Build(p) end, refresh = function() Home:Refresh() end })

------------------------------------------------------------------------ Almas
local Souls = {}

function Souls:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["Las almas"], L["La hermandad entera: rango, óbolos, fiabilidad y cuándo se conectó por última vez."])
  self.head = h
  local classic = h:Add(L["Hermandad clásica"], "gold", 170, function() UI:OpenClassicGuild() end, "Interface\\Icons\\INV_Misc_Tournaments_banner_Orc")
  classic.tooltip = L["Abre la ventana de hermandad de Blizzard (lista, rangos e información). La de El Tártaro se cierra."]
  self.search = W.EditBox(h, 220, L["Buscar alma"]); self.search:SetHeight(26); self.search:SetPoint("RIGHT", classic, "LEFT", -10, 0)
  self.search.onChange = function() Souls:Refresh() end
  self.online = W.Check(h, L["Solo conectadas"], function() Souls:Refresh() end)
  self.online:SetPoint("RIGHT", self.search, "LEFT", -130, 0)
  self.list = W.ListView(panel, {
    { key = "name", label = L["Alma"], weight = 1.4, get = function(r) return Theme:ClassHex(r.classFile, r.name) end, sort = function(r) return r.name end },
    { key = "level", label = L["Nv."], width = 40, align = "RIGHT" },
    { key = "rank", label = L["Rango"], weight = 1, sort = function(r) return r.rankIndex end },
    { key = "zone", label = L["Dónde"], weight = 1.3, get = function(r)
        if r.online then return Theme:Hex("harvest", r.zone or "") end
        return Theme:Hex("textDim", r.lastSeen and L["desconectada"] or "") end },
    { key = "ob", label = L["Óbolos"], width = 80, align = "RIGHT", get = function(r) return Theme:Hex("gold", r.ob) end, sort = function(r) return r.ob end },
    { key = "rel", label = L["Fiabilidad"], width = 90, align = "RIGHT", get = function(r) return r.rel and (r.rel .. " %") or "-" end,
      sort = function(r) return r.rel or -1 end },
    { key = "addon", label = L["Addon"], width = 64, align = "CENTER", get = function(r) return r.addon and Theme:Hex("harvest", L["sí"]) or "" end },
  }, 22)
  self.list:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMRIGHT")
  self.list.sortCol, self.list.sortAsc = 3, true
  self.list.onRowClick = function(r, _, frame)
    W.Menu(frame, {
      { label = L["Susurrar"], func = function() ChatFrame_OpenChat("/w " .. r.name .. " ") end },
      { label = L["Invitar al grupo"], func = function() InviteUnit(r.name) end },
      Perm.IsOfficer() and { label = L["Dar óbolos"], func = function() TT.UI:Open("saldos") end } or nil,
    })
  end
end

function Souls:Refresh()
  if not self.panel then return end
  local q = (self.search:GetText() or ""):lower()
  local onlyOn = self.online:GetValue()
  local rel = CA:View().rel or {}
  local peers = TT.Sync and TT.Sync:Peers() or {}
  local rows = {}
  for _, m in ipairs(TT.RosterCache:List()) do
    if (q == "" or m.name:lower():find(q, 1, true)) and (not onlyOn or m.online) then
      rows[#rows + 1] = { name = m.name, classFile = m.classFile, level = m.level, rank = m.rank, rankIndex = m.rankIndex, zone = m.zone,
        online = m.online, lastSeen = m.lastSeen, ob = TT.Obolos:Balance(m.name).net, rel = ns.Reliability(rel[m.name]), addon = peers[m.name] ~= nil }
    end
  end
  self.list:SetData(rows)
  self.head:SetSub(format(L["%d almas · %d conectadas · %d con el addon"], TT.RosterCache.count or 0, TT.RosterCache.online or 0, Util.Count(peers)))
end

UI:RegisterTab({ key = "almas", label = L["Almas"], build = function(p) Souls:Build(p) end, refresh = function() Souls:Refresh() end })
