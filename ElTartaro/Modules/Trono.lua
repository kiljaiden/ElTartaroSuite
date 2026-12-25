--[[ Modules/Trono.lua — El Trono: opciones y el libro firmado.
  · Opciones personales (sonidos, avisos, modo streamer, botón del minimapa).
  · Leyes de la hermandad (solo el maestro de la hermandad las cambia: gd.config): rangos de oficial y consejo,
    óbolos por jefe / a tiempo / cadena rota, decadencia, subastas, calidad mínima del botín, bandas de prueba.
  · Registro: cada entrada del libro con su firma; los oficiales pueden deshacerlas.
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme, Perm = ns.Util, TT.Theme, ns.Permissions
local UI = TT.UI
local W, Kit = UI.W, UI.Kit

------------------------------------------------------------------------ Opciones
local Opt = {}

function Opt:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["Opciones"], L["Tus preferencias y las leyes del Tártaro."])
  local me = W.Card(panel, L["Tus preferencias"], "soul", "Interface\\Icons\\INV_Misc_Gear_01")
  me:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); me:SetPoint("RIGHT", panel, "CENTER", -6, 0); me:SetHeight(220)
  local p = TT.db.profile
  local checks = {
    { L["Sonidos"], function() return p.sounds end, function(v) p.sounds = v end },
    { L["Avisos en pantalla"], function() return p.toasts end, function(v) p.toasts = v end },
    { L["Modo streamer (ocultar óbolos)"], function() return p.streamer end, function(v) p.streamer = v end },
    { L["Ocultar el botón del minimapa"], function() return p.minimap.hide end, function(v)
        p.minimap.hide = v
        local icon = LibStub("LibDBIcon-1.0", true)
        if icon then if v then icon:Hide("ElTartaro") else icon:Show("ElTartaro") end end
      end },
    { L["Cerbero al hacer \"¿Todos listos?\""], function() return p.cerbero.autoOnReady end, function(v) p.cerbero.autoOnReady = v end },
    { L["Apuntar muertes en la Estigia"], function() return p.estigia.track end, function(v) p.estigia.track = v end },
  }
  self.checks = {}
  for i, c in ipairs(checks) do
    local cb = W.Check(me.body, c[1], function(_, v) c[3](v) end)
    cb:SetPoint("TOPLEFT", 0, -(i - 1) * 26)
    cb.get = c[2]
    self.checks[i] = cb
  end

  local g = W.Card(panel, L["Leyes de la hermandad"], "gold", "Interface\\Icons\\INV_Crown_01")
  g:SetPoint("TOPLEFT", me, "TOPRIGHT", 12, 0); g:SetPoint("BOTTOMRIGHT")
  self.laws = Theme:Text(g.body, "body", "text"); self.laws:SetPoint("TOPLEFT"); self.laws:SetPoint("RIGHT", g.body, "RIGHT")
  self.laws:SetJustifyV("TOP")
  self.edit = W.Button(g.body, L["Cambiar las leyes"], "gold", 160, 28, function() Opt:LawsForm() end)
  self.edit:SetPoint("BOTTOMLEFT")
  self.sync = W.Button(g.body, L["Sincronizar ahora"], "ghost", 150, 28, function() if TT.Sync then TT.Sync:SyncNow(true) end end)
  self.sync:SetPoint("LEFT", self.edit, "RIGHT", 8, 0)

  local about = W.Card(panel, L["Sobre El Tártaro"], "soul", "Interface\\Icons\\Spell_Shadow_DemonicEmpathy")
  about:SetPoint("TOPLEFT", me, "BOTTOMLEFT", 0, -12); about:SetPoint("BOTTOMRIGHT", me, "BOTTOMRIGHT", 0, -200)
  self.about = Theme:Text(about.body, "small", "textDim"); self.about:SetPoint("TOPLEFT"); self.about:SetPoint("RIGHT", about.body, "RIGHT")
  self.about:SetJustifyV("TOP")
end

function Opt:LawsForm()
  if not Perm.IsLeader() then return UI:Toast(L["Solo el maestro de la hermandad cambia las leyes."], "warn") end
  local c = TT:Config()
  local ranks, order = {}, {}
  for i = 1, GuildControlGetNumRanks() do ranks[i - 1] = GuildControlGetRankName(i); order[#order + 1] = i - 1 end
  UI:Form({ title = L["Leyes de la hermandad"], icon = "Interface\\Icons\\INV_Crown_01", width = 560, fields = {
    { type = "heading", label = L["Rangos"] },
    { key = "officer", type = "select", label = L["Juez (oficial) hasta el rango"], values = ranks, order = order, value = c.officerRankIndex },
    { key = "council", type = "select", label = L["Consejo hasta el rango"], values = ranks, order = order, value = c.councilRankIndex },
    { type = "heading", label = L["Óbolos"] },
    { key = "perBoss", type = "number", label = L["Por jefe derribado"], value = c.ob.perBoss, width = 160 },
    { key = "onTime", type = "number", label = L["Por llegar a tiempo"], value = c.ob.onTime, width = 160 },
    { key = "broken", type = "number", label = L["Por cadena rota (cobro)"], value = c.ob.brokenChain, width = 160 },
    { key = "decay", type = "number", label = L["Decadencia (%)"], value = c.ob.decayPct, width = 160 },
    { key = "minBid", type = "number", label = L["Puja mínima"], value = c.ob.minBid, width = 160 },
    { key = "bidStep", type = "number", label = L["Subida mínima"], value = c.ob.bidStep, width = 160 },
    { key = "auction", type = "number", label = L["Segundos de subasta"], value = c.ob.auctionSeconds, width = 160 },
    { key = "negative", type = "check", label = L["Permitir saldos negativos"], value = c.ob.allowNegative },
    { type = "heading", label = L["Botín y Purgatorio"] },
    { key = "quality", type = "select", label = L["Calidad mínima del botín"], values = { [3] = L["Raro"], [4] = L["Épico"], [5] = L["Legendario"] },
      order = { 3, 4, 5 }, value = c.lc.minQuality },
    { key = "vote", type = "number", label = L["Segundos del consejo"], value = c.lc.voteSeconds, width = 160 },
    { key = "sr", type = "number", label = L["Reservas por alma"], value = c.sr.perPlayer, width = 160 },
    { key = "trial", type = "number", label = L["Bandas de prueba"], value = c.pg.trialRaids, width = 160 },
  }, submit = L["Promulgar"], onSubmit = function(v)
    local n = function(x, d) return math.max(0, math.floor(tonumber(x) or d)) end
    local cfg = {
      officerRankIndex = tonumber(v.officer) or c.officerRankIndex, councilRankIndex = tonumber(v.council) or c.councilRankIndex,
      ob = { perBoss = n(v.perBoss, 10), onTime = n(v.onTime, 5), brokenChain = n(v.broken, 5), decayPct = math.min(100, n(v.decay, 10)),
        minBid = n(v.minBid, 10), bidStep = math.max(1, n(v.bidStep, 5)), auctionSeconds = math.max(10, n(v.auction, 30)),
        allowNegative = v.negative and true or false, fullRaid = c.ob.fullRaid },
      lc = { minQuality = tonumber(v.quality) or 4, voteSeconds = math.max(20, n(v.vote, 90)) },
      sr = { perPlayer = math.max(1, n(v.sr, 2)) },
      pg = { trialRaids = math.max(1, n(v.trial, 6)), votesNeeded = c.pg.votesNeeded },
    }
    TT:Append("gd.config", { config = cfg })
    return true
  end })
end

function Opt:Refresh()
  if not self.panel then return end
  for _, cb in ipairs(self.checks) do cb:SetValue(cb.get()) end
  local c = TT:Config()
  local rn = function(i) return GuildControlGetRankName and GuildControlGetRankName((i or 0) + 1) or tostring(i) end
  self.laws:SetText(table.concat({
    format(L["Jueces: hasta %s · Consejo: hasta %s"], rn(c.officerRankIndex), rn(c.councilRankIndex)),
    format(L["Óbolos: %d por jefe · %d por llegar a tiempo · %d por cadena rota"], c.ob.perBoss, c.ob.onTime, c.ob.brokenChain),
    format(L["Decadencia %d %% · puja mínima %d (+%d) · subastas de %d s · negativos: %s"], c.ob.decayPct, c.ob.minBid, c.ob.bidStep,
      c.ob.auctionSeconds, c.ob.allowNegative and L["sí"] or L["no"]),
    format(L["Botín desde calidad %d · consejo %d s · %d reservas por alma"], c.lc.minQuality, c.lc.voteSeconds, c.sr.perPlayer),
    format(L["Purgatorio: %d bandas de prueba"], c.pg.trialRaids),
  }, "\n\n"))
  if Perm.IsLeader() then self.edit:Show() else self.edit:Hide() end
  self.about:SetText(format(L["El Tártaro Suite %s, hecho para la hermandad El Tártaro."], TT.VERSION) .. "\n\n" ..
    L["Todo lo compartido va en un libro firmado que se sincroniza entre las almas con el addon (/tartaro version)."] .. "\n\n" ..
    L["Comandos: /tartaro, /tartaro cerbero, /tartaro botin, /tartaro sync, /tartaro clasica."])
end

UI:RegisterTab({ key = "opciones", label = L["Opciones"], build = function(p) Opt:Build(p) end, refresh = function() Opt:Refresh() end })

------------------------------------------------------------------------ Registro
local Reg = {}

function Reg:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["El libro firmado"], L["Cada cambio compartido, con su firma. Clic derecho: deshacer (oficiales)."])
  self.search = W.EditBox(h, 220, L["Filtrar (tipo o alma)"]); self.search:SetHeight(26); self.search:SetPoint("TOPRIGHT", 0, -4)
  self.search.onChange = function() Reg:Refresh() end
  self.list = W.ListView(panel, {
    { key = "t", label = L["Fecha"], width = 110, get = function(r) return Util.ShortDate(r.t) end, sort = function(r) return r.t end },
    { key = "a", label = L["Firma"], width = 120, get = function(r) return Kit.Name(r.a) end },
    { key = "k", label = L["Tipo"], width = 130, get = function(r)
        if TT.ledger:IsReverted(r.id) then return Theme:Hex("textDim", r.k .. " (x)") end
        return r.k end },
    { key = "p", label = L["Datos"], weight = 1, get = function(r)
        local parts = {}
        for k, v in pairs(r.p or {}) do
          if type(v) ~= "table" and k ~= "_rk" then parts[#parts + 1] = k .. "=" .. tostring(v) end
        end
        table.sort(parts)
        return table.concat(parts, "  ") end },
  }, 20)
  self.list:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMRIGHT")
  self.list.onRowClick = function(r, button, frame)
    if button == "RightButton" and Perm.IsOfficer() and not r.k:find("%.undo$") and not TT.ledger:IsReverted(r.id) then
      W.Menu(frame, { { label = L["Deshacer esta entrada"], func = function()
        UI:Confirm(L["¿Deshacer esta entrada? Todas las vistas se recalculan."], function() TT:Undo(r.id) end) end } })
    end
  end
end

function Reg:Refresh()
  if not self.panel or not TT.ledger then return end
  local q = (self.search:GetText() or ""):lower()
  self.list:SetData(TT.ledger:Recent(600, function(e)
    return q == "" or e.k:lower():find(q, 1, true) or e.a:lower():find(q, 1, true)
  end))
end

UI:RegisterTab({ key = "registro", label = L["Registro"], officer = true, build = function(p) Reg:Build(p) end, refresh = function() Reg:Refresh() end })
