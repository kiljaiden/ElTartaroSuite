--[[ Modules/Estigia.lua — El Muro de la Estigia: quién cae en la banda y qué lo mató.
  · Dentro de una banda, el registro de combate guarda el último golpe recibido por cada alma; cuando muere se apunta
    (local, db.char.estigia). Se puede publicar la noche (es.night) para que la hermandad la vea.
  · Tributo de sangre: suma de las noches publicadas de la semana, con tono de humor.
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme, Perm = ns.Util, TT.Theme, ns.Permissions
local UI = TT.UI
local W, Kit = UI.W, UI.Kit

local ES = {}
TT.Estigia = ES
LibStub("AceEvent-3.0"):Embed(ES)
LibStub("AceBucket-3.0"):Embed(ES)

local band = bit and bit.band
local PLAYER = COMBATLOG_OBJECT_TYPE_PLAYER or 0x400
local lastHit = {}
local members = {}

function ES:Night() return TT.db.char.estigia end

local function refreshMembers()
  wipe(members)
  for _, n in ipairs(Kit.GroupNames()) do members[n] = true end
end
ES:RegisterBucketEvent({ "RAID_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED" }, 2, refreshMembers)

--- Empieza una noche nueva si cambia el día o la banda
function ES:EnsureNight(raidName)
  local n = self:Night()
  local today = date("%Y%m%d")
  if n.day ~= today or n.raid ~= raidName then
    n.day, n.raid, n.started, n.deaths, n.published = today, raidName, time(), {}, nil
  end
  return n
end

local DAMAGE = { SWING_DAMAGE = true, RANGE_DAMAGE = true, SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true,
  DAMAGE_SHIELD = true, ENVIRONMENTAL_DAMAGE = true, SPELL_INSTAKILL = true }

ES:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED", function(_, _, event, _, srcName, _, _, dstName, dstFlags, a1, a2, _, a4)
  if not TT.db.profile.estigia.track then return end
  if not (event == "UNIT_DIED" or DAMAGE[event]) then return end
  if not (band and dstFlags and band(dstFlags, PLAYER) > 0) then return end
  local name = Util.NormalizeName(dstName)
  if not name or not members[name] then return end
  if event == "UNIT_DIED" then
    local _, itype = IsInInstance()
    if itype ~= "raid" then return end
    if UnitIsFeignDeath and UnitIsFeignDeath(dstName) then return end
    local n = ES:EnsureNight(GetRealZoneText())
    local hit = lastHit[name] or {}
    local enc = TT.Encounters.cur
    n.deaths[#n.deaths + 1] = { name = name, spell = hit.spell or L["Desconocido"], src = hit.src, amount = hit.amount, t = time(),
      boss = enc and enc.name }
    lastHit[name] = nil
    TT:SendMessage("TT_ESTIGIA")
    return
  end
  local spell, amount
  if event == "SWING_DAMAGE" then spell, amount = L["Cuerpo a cuerpo"], a1
  elseif event == "ENVIRONMENTAL_DAMAGE" then spell, amount = L["El entorno"] .. " (" .. tostring(a1) .. ")", a2
  else spell, amount = a2, a4 end
  lastHit[name] = { spell = spell, src = srcName, amount = amount }
end)
refreshMembers()

--- Resumen de la noche local: deaths { [name] = n }, spells { [spell] = n }
function ES:Summary(n)
  n = n or self:Night()
  local deaths, spells = {}, {}
  for _, d in ipairs(n.deaths or {}) do
    deaths[d.name] = (deaths[d.name] or 0) + 1
    spells[d.spell] = (spells[d.spell] or 0) + 1
  end
  return deaths, spells, #(n.deaths or {})
end

function ES:Publish()
  local n = self:Night()
  if not n.deaths or #n.deaths == 0 then return UI:Toast(L["La Estigia no tiene muertos de esta noche."], "warn") end
  local deaths, spells, total = self:Summary(n)
  TT:Append("es.night", { nid = TT:Me() .. ":" .. (n.day or "?") .. ":" .. tostring(n.raid), raid = n.raid, at = n.started,
    deaths = deaths, spells = spells, total = total })
  n.published = time()
  UI:Toast(L["Noche publicada en el Muro de la Estigia."], "harvest")
end

--- Tributo de sangre de los últimos 7 días (noches publicadas)
function ES:Tribute() return ns.BloodTribute(TT:View("es").nights, time() - 7 * 86400, time()) end

function ES:AnnounceTribute()
  local t = self:Tribute()
  if t.nights == 0 then return UI:Toast(L["No hay noches publicadas esta semana."], "warn") end
  local fallen = ns.TopCounts(t.deaths, 3)
  local killers = ns.TopCounts(t.spells, 3)
  local f, k = {}, {}
  for _, e in ipairs(fallen) do f[#f + 1] = e.key .. " (" .. e.n .. ")" end
  for _, e in ipairs(killers) do k[#k + 1] = e.key .. " (" .. e.n .. ")" end
  SendChatMessage(format(L["[Tártaro] Tributo de sangre de la semana: %d almas cruzaron la Estigia en %d noches."], t.total, t.nights), "GUILD")
  if #f > 0 then SendChatMessage(L["[Tártaro] Clientes fieles de Caronte: "] .. table.concat(f, ", "), "GUILD") end
  if #k > 0 then SendChatMessage(L["[Tártaro] Lo que más mató: "] .. table.concat(k, ", "), "GUILD") end
end

------------------------------------------------------------------------ pestaña
local Tab = {}

function Tab:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["El Muro de la Estigia"], L["Cada caído de la banda y lo que lo mató. Publica la noche para el Tributo de sangre."])
  h:Add(L["Publicar la noche"], "primary", 150, function() ES:Publish() end, "Interface\\Icons\\Spell_Shadow_DeathScream")
  h:Add(L["Anunciar el tributo"], "ghost", 160, function() ES:AnnounceTribute() end)
  h:Add(L["Vaciar la noche"], "subtle", 120, function()
    UI:Confirm(L["¿Borrar los muertos apuntados esta noche en tu cliente?"], function() ES:Night().deaths = {}; Tab:Refresh() end)
  end)
  self.track = W.Check(h, L["Apuntar muertes"], function(_, v) TT.db.profile.estigia.track = v end)
  self.track:SetPoint("RIGHT", h.buttons[3], "LEFT", -130, 0)

  self.list = W.ListView(panel, {
    { key = "t", label = L["Hora"], width = 60, get = function(r) return date("%H:%M", r.t) end, sort = function(r) return r.t end },
    { key = "name", label = L["Caído"], weight = 1, get = function(r) return Kit.Name(r.name) end, sort = function(r) return r.name end },
    { key = "spell", label = L["Lo mató"], weight = 1.5, get = function(r) return Theme:Hex("soul", r.spell or "?") end },
    { key = "src", label = L["De"], weight = 1.1, get = function(r) return r.src or "" end },
    { key = "boss", label = L["Jefe"], weight = 1, get = function(r) return r.boss or Theme:Hex("textDim", L["bichos"]) end },
  }, 22)
  self.list:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMLEFT"); self.list:SetWidth(560)
  self.list.sortCol, self.list.sortAsc = 1, false
  self.list.empty:SetText(L["Nadie ha cruzado la Estigia esta noche. De momento."])

  local t = W.Card(panel, L["Tributo de sangre"], "gold", "Interface\\Icons\\Spell_Shadow_DeathScream")
  t:SetPoint("TOPLEFT", self.list, "TOPRIGHT", 14, 0); t:SetPoint("BOTTOMRIGHT")
  self.trib = t
  t.total = Theme:Text(t.body, "kpi", "soul"); t.total:SetPoint("TOPLEFT")
  t.sub = Theme:Text(t.body, "small", "textDim"); t.sub:SetPoint("TOPLEFT", t.total, "BOTTOMLEFT", 0, -2)
  t.cap1 = Theme:Text(t.body, "small", "gold"); t.cap1:SetPoint("TOPLEFT", t.sub, "BOTTOMLEFT", 0, -14); t.cap1:SetText(L["CLIENTES FIELES DE CARONTE"])
  t.fallen = Theme:Text(t.body, "body", "text"); t.fallen:SetPoint("TOPLEFT", t.cap1, "BOTTOMLEFT", 0, -6); t.fallen:SetJustifyV("TOP")
  t.fallen:SetPoint("RIGHT", t.body, "RIGHT")
  t.cap2 = Theme:Text(t.body, "small", "gold"); t.cap2:SetPoint("TOPLEFT", t.fallen, "BOTTOMLEFT", 0, -14); t.cap2:SetText(L["LO QUE MÁS MATÓ"])
  t.killers = Theme:Text(t.body, "body", "text"); t.killers:SetPoint("TOPLEFT", t.cap2, "BOTTOMLEFT", 0, -6); t.killers:SetJustifyV("TOP")
  t.killers:SetPoint("RIGHT", t.body, "RIGHT")
  t.tonight = Theme:Text(t.body, "small", "textDim"); t.tonight:SetPoint("BOTTOMLEFT"); t.tonight:SetPoint("RIGHT", t.body, "RIGHT")
  ES:RegisterMessage("TT_ESTIGIA", function() if Tab.panel and Tab.panel:IsVisible() then Tab:Refresh() end end)
end

local function lines(list, color)
  local out = {}
  for i, e in ipairs(list) do out[#out + 1] = format("%d. %s  |cff9a8c80x%d|r", i, Theme:Hex(color, e.key), e.n) end
  return #out > 0 and table.concat(out, "\n") or Theme:Hex("textDim", "-")
end

function Tab:Refresh()
  if not self.panel then return end
  self.track:SetValue(TT.db.profile.estigia.track)
  local n = ES:Night()
  self.list:SetData(n.deaths or {})
  local t = ES:Tribute()
  local tr = self.trib
  tr.total:SetText(format(L["%d almas"], t.total))
  tr.sub:SetText(format(L["cruzaron la Estigia en %d noches publicadas (7 días)"], t.nights))
  tr.fallen:SetText(lines(ns.TopCounts(t.deaths, 5), "text"))
  tr.killers:SetText(lines(ns.TopCounts(t.spells, 5), "soul"))
  local _, _, total = ES:Summary(n)
  tr.tonight:SetText(format(L["Esta noche en tu cliente: %d muertes en %s%s"], total, n.raid or "-",
    n.published and (" · " .. L["publicada"]) or ""))
  local _ = Perm
end

UI:RegisterTab({ key = "estigia", label = L["Estigia"], build = function(p) Tab:Build(p) end, refresh = function() Tab:Refresh() end })
