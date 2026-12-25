--[[ Modules/Cadenas.lua — Las Cadenas: convocatorias de banda.
  · Cada alma se "encadena" a una banda con su rol (Voy / Quizá / No voy). Ledger: ca.event, ca.signup.
  · Un oficial pasa lista al empezar (ca.roll): quien prometió y no vino rompe su cadena y baja su fiabilidad; quien
    llegó a tiempo recibe los óbolos de puntualidad (y opcionalmente se cobra la cadena rota).
  · Publicación en el calendario de hermandad del juego, con la banda correcta: se escribe sola mientras el oficial juega.
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme, Perm = ns.Util, TT.Theme, ns.Permissions
local UI = TT.UI
local W, Kit = UI.W, UI.Kit

local CA = {}
TT.Cadenas = CA
LibStub("AceEvent-3.0"):Embed(CA)
LibStub("AceTimer-3.0"):Embed(CA)

CA.ROLE_TC = { TANK = { 0, 0.2617, 0.2617, 0.5234 }, HEALER = { 0.2617, 0.5234, 0, 0.2617 }, DPS = { 0.2617, 0.5234, 0.2617, 0.5234 } }
CA.ROLE_TEX = "Interface\\LFGFrame\\UI-LFG-ICON-ROLES"
CA.ROLE_LABEL = { TANK = "Tanque", HEALER = "Sanador", DPS = "Daño" }
CA.STATUS_LABEL = { yes = "Voy", maybe = "Quizá", no = "No voy" }
local RAID_ICON = { ICC = "LFGIcon-IcecrownCitadel", RS = "LFGIcon-RubySanctum", TOC = "LFGIcon-ArgentRaid", ULD = "LFGIcon-Ulduar",
  NAXX = "LFGIcon-Naxxramas", OS = "LFGIcon-ObsidianSanctum", EOE = "LFGIcon-EyeOfEternity", VOA = "LFGIcon-VaultOfArchavon",
  ONY = "LFGIcon-OnyxiaEncounter" }
function CA.RaidIcon(key) return "Interface\\LFGFrame\\" .. (RAID_ICON[key or ""] or "LFGIcon-Raid") end
function CA.RaidName(key) local r = ns.Data.RaidByKey[key or ""]; return r and (r.nameES or r.name) or (key or L["Otra"]) end

function CA:View() return TT:View("ca") end

--- Convocatorias por fecha. upcoming = solo las que no han empezado hace más de 6 h
function CA:Events(upcoming)
  local out, now = {}, time()
  for _, ev in pairs(self:View().events or {}) do
    if not upcoming or (not ev.cancelled and (ev.at or 0) > now - 6 * 3600) then out[#out + 1] = ev end
  end
  table.sort(out, function(a, b) return (a.at or 0) < (b.at or 0) end)
  return out
end
function CA:Next() return self:Events(true)[1] end
function CA:Signups(eid) return self:View().signups[eid] or {} end
function CA:MySignup(eid) return self:Signups(eid)[TT:Me()] end

function CA:MyRole()
  local p = TT.db.char.profile
  return p.role or "DPS"
end

function CA:SignUp(ev, status, role)
  role = role or (self:MySignup(ev.id) and self:MySignup(ev.id).role) or self:MyRole()
  TT.db.char.profile.role = role
  return TT:Append("ca.signup", { eid = ev.id, status = status, role = role })
end

function CA:Save(def)
  if not Perm.IsOfficer() then return end
  return TT:Append("ca.event", def)
end

function CA:Cancel(ev) if Perm.IsOfficer() then return TT:Append("ca.event", { eid = ev.id, cancel = true }) end end

--- Pasa lista con la banda actual. late = { nombres }. Reparte óbolos de puntualidad y cobra las cadenas rotas si se pide.
function CA:Roll(ev, late, chargeBroken)
  if not Perm.IsOfficer() then return end
  local present = Kit.GroupNames()
  local lateSet = {}
  for _, n in ipairs(late or {}) do lateSet[n] = true end
  local entry = TT:Append("ca.roll", { eid = ev.id, present = present, late = late })
  if not entry then return end
  local cfg = TT:Config().ob
  local onTime = {}
  for _, n in ipairs(present) do if not lateSet[n] then onTime[#onTime + 1] = n end end
  if cfg.onTime > 0 and #onTime > 0 then TT.Obolos:Award(onTime, cfg.onTime, format(L["A tiempo: %s"], ev.title or "")) end
  local inRaid = {}
  for _, n in ipairs(present) do inRaid[n] = true end
  local broken = {}
  for n, s in pairs(self:Signups(ev.id)) do if s.status == "yes" and not inRaid[n] then broken[#broken + 1] = n end end
  if chargeBroken and cfg.brokenChain > 0 then
    for _, n in ipairs(broken) do TT.Obolos:Charge(n, cfg.brokenChain, format(L["Cadena rota: %s"], ev.title or "")) end
  end
  table.sort(broken)
  Kit.Say(format(L["Lista pasada: %d presentes, %d cadenas rotas%s."], #present, #broken,
    #broken > 0 and (" (" .. table.concat(broken, ", ") .. ")") or ""))
end

------------------------------------------------------------------------ calendario del juego
local CAL_RAID = 1

local function setRaidTexture(ev)
  if not (ev.raid and CalendarEventGetTextures and CalendarEventSetTextureID) then return nil end
  local raw, list = { CalendarEventGetTextures(CAL_RAID) }, {}
  for i = 1, math.floor(#raw / 3) do list[#list + 1] = { index = i, title = raw[(i - 1) * 3 + 1], texture = raw[(i - 1) * 3 + 2] } end
  local idx, entry = ns.MatchCalendarTexture(list, ns.Data.RaidByKey[ev.raid], ev.size, ev.heroic)
  if idx then CalendarEventSetTextureID(idx) end
  return entry and entry.title
end

--- Escribe la convocatoria en el calendario de hermandad (un clic del oficial). true, banda | false, motivo
function CA:PushToCalendar(ev)
  if not Perm.IsOfficer() then return false, L["Solo los oficiales publican en el calendario."] end
  local newEvent = CalendarNewGuildEvent or CalendarNewEvent
  if not (newEvent and CalendarAddEvent and CalendarEventSetTitle) then return false, L["El calendario del juego no está disponible."] end
  if CalendarIsActionPending and CalendarIsActionPending() then return false, L["El calendario está ocupado, prueba en un momento."] end
  local d = date("*t", ev.at)
  local raidTitle
  local ok, err = pcall(function()
    if CalendarCloseEvent then CalendarCloseEvent() end
    newEvent()
    CalendarEventSetType(ev.raid and CAL_RAID or 5)
    raidTitle = setRaidTexture(ev)
    CalendarEventSetTitle(ev.title or "")
    CalendarEventSetDescription((ev.desc and ev.desc ~= "" and (ev.desc .. "\n") or "") .. L["[El Tártaro] Encadénate también en el addon."])
    CalendarEventSetDate(d.month, d.day, d.year)
    CalendarEventSetTime(d.hour, d.min)
    CalendarAddEvent()
  end)
  if not ok then return false, tostring(err) end
  return true, raidTitle
end

--- Fechas ocupadas del calendario (este mes y los dos siguientes): { [slot] = título }
function CA:ReadCalendar()
  local out = {}
  for offset = 0, 2 do
    local month, year, days = CalendarGetMonth(offset)
    for day = 1, days or 0 do
      for i = 1, (CalendarGetNumDayEvents(offset, day) or 0) do
        local title, hour, minute, kind = CalendarGetDayEvent(offset, day, i)
        if title and kind ~= "HOLIDAY" and kind ~= "SYSTEM" and kind ~= "RAID_LOCKOUT" and kind ~= "RAID_RESET" then
          out[ns.CalendarSlot(time({ year = year, month = month, day = day, hour = hour or 0, min = minute or 0 }))] = title
        end
      end
    end
  end
  self.slots = out
  return out
end
--- Publicada = está de verdad en el calendario del juego
function CA:IsPosted(ev) return self.slots and self.slots[ns.CalendarSlot(ev.at or 0)] ~= nil or false end

--- Publicador: escribe las pendientes con las acciones normales del oficial y las comprueba (CalendarLogic.lua).
-- Lo pedido se guarda por personaje: si te desconectas, sigue en la próxima sesión.
function CA:Publisher()
  if self.pub then return self.pub end
  TT.db.char.calPend = TT.db.char.calPend or {}
  local pend = TT.db.char.calPend
  self.pub = ns.NewCalendarPublisher({
    read = function() return CA:ReadCalendar() end,
    push = function(it) return CA:PushToCalendar(it.ev) end,
    valid = function(it)
      local cur = CA:View().events[it.ev.id]
      local ok = cur and not cur.cancelled and cur.at == it.at
      if not ok then pend[it.ev.id] = nil end
      return ok
    end,
    confirm = function(it) pend[it.ev.id] = nil end,
    done = function(n)
      if n > 0 then UI:Toast(format(L["%d convocatorias publicadas en el calendario."], n), "harvest") end
      if CA.AlPublicar then CA.AlPublicar() end
    end,
    fail = function(why, it)
      if why == "blocked" then why = L["el juego no deja que el addon escriba en él, ni siquiera con tus clics."]
      elseif why == "rank" then why = L["tu rango de hermandad no puede crear eventos."] end
      if it then pend[it.ev.id] = nil end
      TT:Print(format(L["Calendario: %s"], (it and (tostring(it.ev.title) .. " " .. date("%d/%m %H:%M", it.at) .. ". ") or "") .. tostring(why or L["el servidor no guardó el evento."])))
    end,
  })
  return self.pub
end
--- Deja en cola las convocatorias indicadas y empieza en cuanto llega el calendario
function CA:Publish(list, fromClick)
  local pub = self:Publisher()
  local pend = TT.db.char.calPend
  for _, ev in ipairs(list) do pend[ev.id] = true end
  local function go()
    CA:ReadCalendar()
    local items = {}
    for id in pairs(pend) do
      local ev = CA:View().events[id]
      if not ev or ev.cancelled or (ev.at or 0) <= time() or CA:IsPosted(ev) then pend[id] = nil else items[#items + 1] = { ev = ev, at = ev.at } end
    end
    table.sort(items, function(a, b) return a.at < b.at end)
    pub:Add(items)
    if CA.AlPublicar then CA.AlPublicar() end
  end
  if fromClick and pub.ready then go(); pub:Try("button") else pub:Refresh(go) end
end

-- Al entrar: sigue con lo pendiente del calendario, y aviso 30 minutos antes a quien se encadenó
CA:RegisterMessage("TT_GUILD_READY", function()
  CA:ScheduleTimer(function() if Perm.IsOfficer() then CA:Publish({}) end end, 40)
  CA:ScheduleRepeatingTimer(function()
    local ev = CA:Next()
    if not ev then return end
    local left = (ev.at or 0) - time()
    local s = CA:MySignup(ev.id)
    TT.db.char.warned = TT.db.char.warned or {}
    if s and s.status == "yes" and left > 0 and left <= 1800 and not TT.db.char.warned[ev.id] then
      TT.db.char.warned[ev.id] = true
      UI:Toast(format(L["%s empieza en %d minutos. Tu cadena te espera."], ev.title or "", math.ceil(left / 60)), "soul", CA.RaidIcon(ev.raid))
    end
  end, 60)
end)

------------------------------------------------------------------------ pestaña
local Tab = {}

local function roleIcon(parent, role, size)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetWidth(size or 18); t:SetHeight(size or 18)
  t:SetTexture(CA.ROLE_TEX)
  local c = CA.ROLE_TC[role]
  t:SetTexCoord(c[1], c[2], c[3], c[4])
  return t
end
CA.RoleIcon = roleIcon

function Tab:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["Convocatorias"], L["Encadénate a la banda con tu rol. Romper una cadena baja tu fiabilidad."])
  self.btnNew = h:Add(L["Nueva convocatoria"], "primary", 170, function() Tab:Form() end, "Interface\\Icons\\INV_Misc_Horn_01")
  self.btnPost = h:Add(L["Publicar pendientes"], "ghost", 160, function() Tab:PostMissing() end, "Interface\\Icons\\INV_Misc_Note_02")
  self.btnPost.tooltip = L["Escribe en el calendario de hermandad del juego las convocatorias que aún no están, con su banda."]

  self.list = W.ListView(panel, {
    { key = "when", label = L["Cuándo"], width = 128, get = function(r)
        local col = r.cancelled and "textDim" or ((r.at or 0) < time() and "textDim" or "text")
        return Theme:Hex(col, date("%a %d/%m %H:%M", r.at or 0)) end, sort = function(r) return r.at or 0 end },
    { key = "title", label = L["Convocatoria"], weight = 2, get = function(r)
        local t = r.title or "?"
        if r.cancelled then t = Theme:Hex("blood", L["(cancelada) "]) .. t end
        return t .. "  |cff9a8c80" .. CA.RaidName(r.raid) .. " " .. (r.size or "") .. (r.heroic and "H" or "") .. "|r" end },
    { key = "roles", label = L["T / S / D"], width = 90, align = "CENTER", get = function(r)
        local c = ns.RoleCount(CA:Signups(r.id))
        return format("%d / %d / %d", c.TANK, c.HEALER, c.DPS) end },
    { key = "me", label = L["Tú"], width = 74, align = "CENTER", get = function(r)
        local s = CA:MySignup(r.id)
        if not s then return Theme:Hex("textDim", "-") end
        return Theme:Hex(s.status == "yes" and "harvest" or (s.status == "maybe" and "warn" or "blood"), L[CA.STATUS_LABEL[s.status] or "?"]) end },
    { key = "cal", label = L["Calendario"], width = 86, align = "CENTER", get = function(r)
        return CA:IsPosted(r) and Theme:Hex("harvest", L["Publicada"]) or Theme:Hex("textDim", "-") end },
  }, 24)
  self.list:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMLEFT")
  self.list:SetWidth(560)
  self.list.onRowClick = function(r, button, frame)
    Tab.sel = r.id; Tab:RefreshDetail()
    if button == "RightButton" and Perm.IsOfficer() then Tab:Menu(r, frame) end
  end

  -- detalle
  local d = W.Card(panel, "", "gold")
  d:SetPoint("TOPLEFT", self.list, "TOPRIGHT", 14, 0); d:SetPoint("BOTTOMRIGHT")
  self.detail = d
  d.icon2 = d.body:CreateTexture(nil, "ARTWORK"); d.icon2:SetWidth(54); d.icon2:SetHeight(54); d.icon2:SetPoint("TOPLEFT")
  d.when = Theme:Text(d.body, "subtitle", "text"); d.when:SetPoint("TOPLEFT", d.icon2, "TOPRIGHT", 12, -2)
  d.countdown = Theme:Text(d.body, "kpi", "soul"); d.countdown:SetPoint("TOPLEFT", d.when, "BOTTOMLEFT", 0, -4)
  d.desc = Theme:Text(d.body, "small", "textDim"); d.desc:SetPoint("TOPLEFT", d.icon2, "BOTTOMLEFT", 0, -10)
  d.desc:SetPoint("RIGHT", d.body, "RIGHT"); d.desc:SetJustifyV("TOP"); d.desc:SetHeight(30)
  d.bars = {}
  local y = -110
  for i, role in ipairs({ "TANK", "HEALER", "DPS" }) do
    local ic = roleIcon(d.body, role, 22); ic:SetPoint("TOPLEFT", 0, y - (i - 1) * 28)
    local bar = W.ProgressBar(d.body, role == "TANK" and "sky" or (role == "HEALER" and "harvest" or "soul"), 18)
    bar:SetPoint("LEFT", ic, "RIGHT", 8, 0); bar:SetPoint("RIGHT", d.body, "RIGHT")
    d.bars[role] = bar
  end
  local by = y - 3 * 28 - 6
  d.yes = W.Button(d.body, L["Me encadeno"], "primary", 120, 28, function() Tab:Sign("yes") end)
  d.yes:SetPoint("TOPLEFT", 0, by)
  d.maybe = W.Button(d.body, L["Quizá"], "ghost", 80, 28, function() Tab:Sign("maybe") end)
  d.maybe:SetPoint("LEFT", d.yes, "RIGHT", 6, 0)
  d.no = W.Button(d.body, L["No voy"], "danger", 80, 28, function() Tab:Sign("no") end)
  d.no:SetPoint("LEFT", d.maybe, "RIGHT", 6, 0)
  d.role = W.Cycle(d.body, { { value = "TANK", label = L["Tanque"] }, { value = "HEALER", label = L["Sanador"] }, { value = "DPS", label = L["Daño"] } },
    function(_, v) TT.db.char.profile.role = v; local ev = Tab:Selected(); local s = ev and CA:MySignup(ev.id)
      if s then CA:SignUp(ev, s.status, v) end end, 110)
  d.role:SetPoint("LEFT", d.no, "RIGHT", 10, 0)
  d.signups = W.ListView(d.body, {
    { key = "name", label = L["Alma"], weight = 1.4, get = function(r) return Kit.Name(r.name) end, sort = function(r) return r.name end },
    { key = "role", label = L["Rol"], width = 80, get = function(r) return L[CA.ROLE_LABEL[r.role] or "Daño"] end },
    { key = "status", label = L["Estado"], width = 80, get = function(r)
        return Theme:Hex(r.status == "yes" and "harvest" or (r.status == "maybe" and "warn" or "blood"), L[CA.STATUS_LABEL[r.status] or "?"]) end,
      sort = function(r) return r.status == "yes" and 1 or (r.status == "maybe" and 2 or 3) end },
    { key = "rel", label = L["Fiab."], width = 60, align = "RIGHT", get = function(r) return r.rel and (r.rel .. "%") or "-" end },
  }, 20)
  d.signups:SetPoint("TOPLEFT", 0, by - 38); d.signups:SetPoint("BOTTOMRIGHT")
  d.signups.sortCol, d.signups.sortAsc = 3, true
  d.empty = Kit.Empty(d, L["Elige una convocatoria de la lista."])
  self.ticker = CA:ScheduleRepeatingTimer(function() if Tab.panel and Tab.panel:IsVisible() then Tab:RefreshCountdown() end end, 1)
end

function Tab:Selected() return self.sel and CA:View().events[self.sel] end

function Tab:Sign(status)
  local ev = self:Selected()
  if ev then CA:SignUp(ev, status, self.detail.role:GetValue()) end
end

function Tab:Menu(ev, frame)
  W.Menu(frame, {
    { label = L["Editar"], func = function() Tab:Form(ev) end },
    { label = L["Pasar lista con la banda"], func = function() Tab:RollForm(ev) end },
    { label = L["Publicar en el calendario"], func = function()
      CA:Publish({ ev }, true)
      UI:Toast(L["Se está escribiendo en el calendario."], "harvest")
      Tab:Refresh() end },
    { label = L["Anunciar en la hermandad"], func = function()
      SendChatMessage(format(L["[Tártaro] Convocatoria: %s, %s. Encadénate en el addon (/tartaro)."], ev.title or "",
        date("%A %d/%m %H:%M", ev.at)), "GUILD") end },
    { label = "|cffc8343a" .. L["Cancelar convocatoria"] .. "|r", func = function()
      UI:Confirm(L["¿Cancelar esta convocatoria?"], function() CA:Cancel(ev) end) end },
  })
end

function Tab:PostMissing()
  if not Perm.IsOfficer() then return end
  CA:Publisher():Refresh(function()
    CA:ReadCalendar()
    local list = {}
    for _, ev in ipairs(CA:Events(true)) do if not CA:IsPosted(ev) and ev.at > time() then list[#list + 1] = ev end end
    if #list == 0 then UI:Toast(L["El calendario está al día."], "harvest"); Tab:Refresh() return end
    CA:Publish(list)
    UI:Toast(format(L["%d convocatorias en espera: se escriben una a una mientras juegas."], #list), "soul")
  end)
end

function Tab:RollForm(ev)
  UI:Form({ title = L["Pasar lista"], icon = "Interface\\Icons\\INV_Misc_Note_01", width = 500, fields = {
    { type = "label", label = format(L["Se toma como presente a quien está ahora en tu banda (%d almas). Quien se encadenó y no está rompe su cadena."],
      #Kit.GroupNames()) },
    { key = "late", type = "text", full = true, label = L["Llegaron tarde (nombres separados por comas)"], value = "" },
    { key = "charge", type = "check", label = format(L["Cobrar %d óbolos por cadena rota"], TT:Config().ob.brokenChain), value = false },
  }, submit = L["Pasar lista"], onSubmit = function(v)
    local late = {}
    for _, n in ipairs(Util.SplitList(v.late)) do late[#late + 1] = Util.NormalizeName(n) end
    CA:Roll(ev, late, v.charge)
    return true
  end })
end

function Tab:Form(ev)
  ev = ev or {}
  local raids, order = {}, {}
  for _, r in ipairs(ns.Data.Raids) do raids[r.key] = r.nameES or r.name; order[#order + 1] = r.key end
  raids.OTHER = L["Otra"]; order[#order + 1] = "OTHER"
  local at = ev.at or (time() + 86400)
  local need = ev.need or {}
  UI:Form({ title = ev.id and L["Editar convocatoria"] or L["Nueva convocatoria"], icon = "Interface\\Icons\\INV_Misc_Horn_01", width = 560,
    fields = {
      { key = "title", type = "text", full = true, label = L["Título"], value = ev.title or L["Descenso al Tártaro"] },
      { key = "raid", type = "select", label = L["Banda"], values = raids, order = order, value = ev.raid or "ICC" },
      { key = "size", type = "select", label = L["Tamaño"], values = { [10] = "10", [25] = "25" }, order = { 10, 25 }, value = ev.size or 25 },
      { key = "date", type = "text", label = L["Fecha (dd/mm/aaaa)"], value = date("%d/%m/%Y", at) },
      { key = "time", type = "text", label = L["Hora (hh:mm)"], value = date("%H:%M", at) },
      { key = "heroic", type = "check", label = L["Heroico"], value = ev.heroic },
      { key = "weeks", type = "number", label = L["Repetir cada semana (veces)"], value = ev.id and 1 or 1 },
      { key = "tank", type = "number", label = L["Tanques"], value = need.TANK or 2, width = 150 },
      { key = "healer", type = "number", label = L["Sanadores"], value = need.HEALER or 6, width = 150 },
      { key = "dps", type = "number", label = L["Daño"], value = need.DPS or 17, width = 150 },
      { key = "desc", type = "multiline", label = L["Descripción"], value = ev.desc or "", lines = 3 },
      { key = "cal", type = "check", full = true, label = L["Publicar también en el calendario del juego"], value = not ev.id },
    },
    submit = L["Guardar"],
    onSubmit = function(v)
      local d, m, y = tostring(v.date or ""):match("(%d+)/(%d+)/(%d+)")
      local hh, mm = tostring(v.time or ""):match("(%d+):(%d+)")
      if not (d and hh) then return false, L["Revisa la fecha y la hora."] end
      local base = time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = tonumber(hh), min = tonumber(mm), sec = 0 })
      local times = math.max(1, math.min(12, tonumber(v.weeks) or 1))
      if ev.id then times = 1 end
      local created = {}
      for i = 1, times do
        local def = { eid = ev.id or TT:NewId() .. i, title = Util.Trim(v.title or ""), raid = v.raid ~= "OTHER" and v.raid or nil,
          size = tonumber(v.size), heroic = v.heroic and true or nil, at = base + (i - 1) * 7 * 86400, desc = v.desc,
          need = { TANK = tonumber(v.tank) or 0, HEALER = tonumber(v.healer) or 0, DPS = tonumber(v.dps) or 0 } }
        if CA:Save(def) then created[#created + 1] = def end
      end
      if v.cal and #created > 0 then
        TT:ScheduleTimer(function() Tab:PostMissing() end, 1)
      end
      return true
    end })
end

function Tab:RefreshCountdown()
  local ev = self:Selected()
  if not ev then return end
  local left = (ev.at or 0) - time()
  self.detail.countdown:SetText(left > 0 and format(L["Faltan %s"], Util.Duration(left)) or (left > -6 * 3600 and L["En curso"] or L["Terminada"]))
end

function Tab:RefreshDetail()
  local d, ev = self.detail, self:Selected()
  if not ev then
    d:SetTitle(L["Convocatoria"]); d.body:Hide(); d.empty:Show() return
  end
  d.body:Show(); d.empty:Hide()
  d:SetTitle(ev.title or "")
  d.icon2:SetTexture(CA.RaidIcon(ev.raid))
  d.when:SetText(format("%s  ·  %s %s%s", date("%A %d/%m  %H:%M", ev.at or 0), CA.RaidName(ev.raid), ev.size or "", ev.heroic and " " .. L["heroico"] or ""))
  d.desc:SetText(ev.desc or "")
  local c = ns.RoleCount(CA:Signups(ev.id))
  for role, bar in pairs(d.bars) do
    local need = ev.need and ev.need[role] or 0
    bar:SetProgress(c[role], need > 0 and need or math.max(1, c[role]), format("%s  %d / %d", L[CA.ROLE_LABEL[role]], c[role], need))
  end
  local mine = CA:MySignup(ev.id)
  d.role:SetValue(mine and mine.role or CA:MyRole(), true)
  d.yes:SetActive(mine and mine.status == "yes"); d.maybe:SetActive(mine and mine.status == "maybe"); d.no:SetActive(mine and mine.status == "no")
  local rel = CA:View().rel or {}
  local rows = {}
  for name, s in pairs(CA:Signups(ev.id)) do
    rows[#rows + 1] = { name = name, role = s.role, status = s.status, rel = ns.Reliability(rel[name]) }
  end
  d.signups:SetData(rows)
  self:RefreshCountdown()
end

function Tab:Refresh()
  if not self.panel then return end
  local off = Perm.IsOfficer()
  if off then self.btnNew:Show(); self.btnPost:Show() else self.btnNew:Hide(); self.btnPost:Hide() end
  local list = CA:Events(false)
  -- próximas primero, luego las pasadas más recientes
  local now, up, past = time(), {}, {}
  for _, ev in ipairs(list) do if (ev.at or 0) > now - 6 * 3600 then up[#up + 1] = ev else past[#past + 1] = ev end end
  for i = #past, math.max(1, #past - 20), -1 do up[#up + 1] = past[i] end
  self.list:SetData(up)
  if not self.sel and up[1] then self.sel = up[1].id end
  self:RefreshDetail()
end

function CA.AlPublicar() if Tab.panel and Tab.panel:IsVisible() then Tab:Refresh() end end

UI:RegisterTab({ key = "convocatorias", label = L["Convocatorias"],
  badge = function()
    local ev = CA:Next()
    return ev and not CA:MySignup(ev.id) and "!" or nil
  end,
  build = function(p) Tab:Build(p) end, refresh = function() Tab:Refresh() end })
