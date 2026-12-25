--[[ Modules/Obolos.lua — El Óbolo de Caronte: la moneda de la hermandad (estilo DKP).
  Se gana por jefe derribado (automático si eres oficial y líder de banda), por llegar a tiempo (lista de Las Cadenas),
  por retos de Sísifo y juramentos; se gasta en las subastas de Los Tres Jueces. Todo son entradas ob.* del libro.
  Pestañas: Saldos y Movimientos.
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme, Perm = ns.Util, TT.Theme, ns.Permissions
local UI = TT.UI
local W, Kit = UI.W, UI.Kit

local Ob = {}
TT.Obolos = Ob
LibStub("AceEvent-3.0"):Embed(Ob)

local ZERO = { net = 0, earned = 0, spent = 0 }
function Ob:Balances() return TT:View("ob").bal or {} end
function Ob:Balance(name) return self:Balances()[name or ""] or ZERO end

function Ob:Award(names, amount, reason, extra)
  if not Perm.IsOfficer() or not names or #names == 0 or not amount or amount <= 0 then return end
  local p = { names = names, amount = math.floor(amount), reason = reason }
  for k, v in pairs(extra or {}) do p[k] = v end
  return TT:Append("ob.award", p)
end

function Ob:Charge(name, amount, reason, extra)
  if not Perm.IsOfficer() or not name or not amount or amount <= 0 then return end
  local p = { name = name, amount = math.floor(amount), reason = reason }
  for k, v in pairs(extra or {}) do p[k] = v end
  return TT:Append("ob.charge", p)
end

function Ob:Decay(pct) if Perm.IsOfficer() then return TT:Append("ob.decay", { pct = pct }) end end
function Ob:Set(name, amount) if Perm.IsLeader() then return TT:Append("ob.set", { name = name, amount = amount }) end end

--- Puesto de un jugador en la clasificación (1 = el que más tiene)
function Ob:Rank(name)
  local list = {}
  for n, b in pairs(self:Balances()) do list[#list + 1] = { n = n, v = b.net } end
  table.sort(list, function(a, b) return a.v > b.v end)
  for i, e in ipairs(list) do if e.n == name then return i, #list end end
  return nil, #list
end

-- Óbolos por jefe: solo los reparte el líder de banda (si es oficial), así no se reparten dos veces
Ob:RegisterMessage("TT_BOSS_KILL", function(_, info)
  local cfg = TT:Config().ob
  if not (Perm.IsOfficer() and IsRaidLeader() and cfg.perBoss > 0) then return end
  local names = Kit.GroupNames()
  local entry = Ob:Award(names, cfg.perBoss, format(L["Jefe: %s"], info.name), { boss = info.bossKey, raid = info.raidKey })
  if entry then Kit.Say(format(L["%d óbolos para cada alma por derribar a %s."], cfg.perBoss, info.name)) end
end)

------------------------------------------------------------------------ pestaña Saldos
local Saldos = {}

function Saldos:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["Saldos"], L["Óbolos de cada alma. Clic derecho en una fila: acciones de oficial."])
  self.head = h
  h:Add(L["Repartir a la banda"], "primary", 160, function() Saldos:AwardForm(Kit.GroupNames()) end, "Interface\\Icons\\INV_Misc_Coin_17")
  h:Add(L["Decadencia"], "ghost", 120, function()
    local pct = TT:Config().ob.decayPct
    UI:Confirm(format(L["¿Aplicar una decadencia del %d %% a todos los saldos positivos?"], pct), function() Ob:Decay(pct) end)
  end)
  self.officerButtons = { h.buttons[1], h.buttons[2] }

  self.stats = Kit.Stats(panel, {
    { L["Tus óbolos"], "gold", "Interface\\Icons\\INV_Misc_Coin_17" },
    { L["Tu puesto"], "soul", "Interface\\Icons\\Achievement_Quests_Completed_08" },
    { L["En circulación"], "text", "Interface\\Icons\\INV_Misc_Coin_02" },
    { L["Ganados por ti"], "harvest", "Interface\\Icons\\INV_Misc_Coin_06" },
  })
  self.stats:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.stats:SetPoint("RIGHT", panel, "RIGHT")

  self.list = W.ListView(panel, {
    { key = "name", label = L["Alma"], weight = 1.6, get = function(r) return Kit.Name(r.name) end, sort = function(r) return r.name end },
    { key = "net", label = L["Óbolos"], width = 110, align = "RIGHT", get = function(r) return Theme:Hex("gold", r.net) end, sort = function(r) return r.net end },
    { key = "earned", label = L["Ganados"], width = 100, align = "RIGHT" },
    { key = "spent", label = L["Gastados"], width = 100, align = "RIGHT" },
    { key = "rel", label = L["Fiabilidad"], width = 110, align = "RIGHT", get = function(r)
        if not r.rel then return "-" end
        return Theme:Hex(r.rel >= 90 and "harvest" or (r.rel >= 70 and "warn" or "blood"), r.rel .. " %")
      end, sort = function(r) return r.rel or -1 end },
    { key = "rank", label = L["Rango"], weight = 1, get = function(r) return r.rankName or "" end },
  }, 22)
  self.list:SetPoint("TOPLEFT", self.stats, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMRIGHT")
  self.list.sortCol, self.list.sortAsc = 2, false
  self.list.onRowClick = function(r, button, frame) if button == "RightButton" then Saldos:Menu(r, frame) end end
end

function Saldos:Menu(r, frame)
  if not Perm.IsOfficer() then return end
  W.Menu(frame, {
    { label = format(L["Dar óbolos a %s"], r.name), func = function() Saldos:AwardForm({ r.name }) end },
    { label = format(L["Cobrar óbolos a %s"], r.name), func = function()
      UI:Form({ title = format(L["Cobrar a %s"], r.name), icon = "Interface\\Icons\\INV_Misc_Coin_02", fields = {
        { key = "amount", type = "number", label = L["Óbolos"], value = 10 },
        { key = "reason", type = "text", label = L["Motivo"], value = "" } },
        onSubmit = function(v)
          if not v.amount or v.amount <= 0 then return false, L["Escribe una cantidad."] end
          Ob:Charge(r.name, v.amount, v.reason); return true
        end })
    end },
    Perm.IsLeader() and { label = L["Fijar el saldo exacto"], func = function()
      UI:Prompt(format(L["Saldo exacto de %s:"], r.name), tostring(r.net), function(t)
        local n = tonumber(t); if n then Ob:Set(r.name, math.floor(n)) end
      end)
    end } or nil,
  })
end

function Saldos:AwardForm(names)
  if not Perm.IsOfficer() then return end
  UI:Form({ title = L["Repartir óbolos"], icon = "Interface\\Icons\\INV_Misc_Coin_17", width = 500, fields = {
    { key = "names", type = "multiline", label = L["Almas (separadas por comas)"], value = table.concat(names or {}, ", "), lines = 3 },
    { key = "amount", type = "number", label = L["Óbolos para cada una"], value = TT:Config().ob.perBoss },
    { key = "reason", type = "text", label = L["Motivo"], value = "" },
  }, submit = L["Repartir"], onSubmit = function(v)
    local list = {}
    for _, n in ipairs(Util.SplitList(v.names)) do list[#list + 1] = Util.NormalizeName(n) end
    if #list == 0 then return false, L["No hay nadie a quien repartir."] end
    if not v.amount or v.amount <= 0 then return false, L["Escribe una cantidad."] end
    Ob:Award(list, v.amount, v.reason)
    return true
  end })
end

function Saldos:Refresh()
  if not self.panel then return end
  local off = Perm.IsOfficer()
  for _, b in ipairs(self.officerButtons) do if off then b:Show() else b:Hide() end end
  local me = TT:Me()
  local mine = Ob:Balance(me)
  local rank, total = Ob:Rank(me)
  local sum = 0
  local rel = TT:View("ca").rel or {}
  local rows, seen = {}, {}
  for name, b in pairs(Ob:Balances()) do
    sum = sum + b.net
    local m = TT.RosterCache:Get(name)
    rows[#rows + 1] = { name = name, net = b.net, earned = b.earned, spent = b.spent, rel = ns.Reliability(rel[name]),
      rankName = m and m.rank }
    seen[name] = true
  end
  for _, m in ipairs(TT.RosterCache:List()) do
    if not seen[m.name] and m.level and m.level >= 80 then
      rows[#rows + 1] = { name = m.name, net = 0, earned = 0, spent = 0, rel = ns.Reliability(rel[m.name]), rankName = m.rank }
    end
  end
  self.stats.stats[1]:Set(Theme:Ob(mine.net), format(L["%d ganados · %d gastados"], mine.earned, mine.spent))
  self.stats.stats[2]:Set(rank and ("#" .. rank) or "-", format(L["de %d almas"], total))
  self.stats.stats[3]:Set(tostring(sum), L["óbolos en todas las bolsas"])
  self.stats.stats[4]:Set(tostring(mine.earned), L["desde que empezó la temporada"])
  self.list:SetData(rows)
end

UI:RegisterTab({ key = "saldos", label = L["Saldos"], build = function(p) Saldos:Build(p) end, refresh = function() Saldos:Refresh() end })

------------------------------------------------------------------------ pestaña Movimientos
local Mov = {}
local KIND_LABEL = { ["ob.award"] = "Reparto", ["ob.charge"] = "Cobro", ["ob.decay"] = "Decadencia", ["ob.set"] = "Ajuste" }

function Mov:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["Movimientos"], L["Cada óbolo que entra o sale, firmado por quien lo hizo. Clic derecho: deshacer (oficiales)."])
  self.list = W.ListView(panel, {
    { key = "t", label = L["Fecha"], width = 110, get = function(r) return Util.ShortDate(r.t) end, sort = function(r) return r.t end },
    { key = "kind", label = L["Tipo"], width = 100, get = function(r)
        local col = r.k == "ob.award" and "harvest" or (r.k == "ob.charge" and "blood" or "warn")
        return Theme:Hex(col, L[KIND_LABEL[r.k] or r.k]) end },
    { key = "amount", label = L["Óbolos"], width = 80, align = "RIGHT", get = function(r)
        if r.k == "ob.decay" then return (r.p.pct or 0) .. " %" end
        return tostring(r.p.amount or 0) end },
    { key = "who", label = L["Almas"], weight = 2, get = function(r)
        if r.k == "ob.award" then
          local n = #(r.p.names or {})
          return n > 3 and format(L["%d almas"], n) or table.concat(r.p.names or {}, ", ")
        end
        return r.p.name or L["todas"] end },
    { key = "reason", label = L["Motivo"], weight = 2, get = function(r) return r.p.reason or "" end },
    { key = "a", label = L["Firmado por"], width = 120, get = function(r) return Kit.Name(r.a) end },
  }, 22)
  self.list:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMRIGHT")
  self.list.onRowClick = function(r, button, frame)
    if button == "RightButton" and Perm.IsOfficer() then
      W.Menu(frame, { { label = L["Deshacer este movimiento"], func = function()
        UI:Confirm(L["¿Deshacer este movimiento? Los saldos se recalculan."], function() TT:Undo(r.id) end) end } })
    end
  end
end

function Mov:Refresh()
  if not self.panel or not TT.ledger then return end
  self.list:SetData(TT.ledger:Recent(400, function(e)
    return e.k:sub(1, 3) == "ob." and e.k ~= "ob.undo" and not TT.ledger:IsReverted(e.id)
  end))
end

UI:RegisterTab({ key = "movimientos", label = L["Movimientos"], build = function(p) Mov:Build(p) end, refresh = function() Mov:Refresh() end })
