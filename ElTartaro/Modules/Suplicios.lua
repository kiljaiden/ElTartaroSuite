--[[ Modules/Suplicios.lua — Los Suplicios: para pasarlo bien.
  · La Roca de Sísifo: retos semanales que pagan óbolos (su.challenge, su.done + ob.award).
  · El Banquete de Tántalo: lotería de oro. El oficial apunta los boletos pagados (su.ticket) y sortea (su.draw) con un
    sorteo determinista que cualquiera puede comprobar (ns.LottoPick con el id del sorteo).
  · Juramentos: apuestas en óbolos sobre la noche ("¿cae Arthas?"). Cada alma jura una opción (su.wager); al resolver
    (su.settle) los que acertaron se reparten lo de los que fallaron (ob.award / ob.charge).
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme, Perm = ns.Util, TT.Theme, ns.Permissions
local UI = TT.UI
local W, Kit = UI.W, UI.Kit

local SU = {}
TT.Suplicios = SU

function SU:View() return TT:View("su") end
local function sorted(t, key)
  local out = {}
  for _, v in pairs(t or {}) do out[#out + 1] = v end
  table.sort(out, function(a, b) return (a[key or "t"] or 0) > (b[key or "t"] or 0) end)
  return out
end

------------------------------------------------------------------------ Sísifo
local Sis = {}

function Sis:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["La Roca de Sísifo"], L["Retos de la semana. Quien los cumple se lleva óbolos (y la roca vuelve a caer el lunes)."])
  self.bAdd = h:Add(L["Nuevo reto"], "primary", 120, function() Sis:Form() end, "Interface\\Icons\\INV_Stone_15")
  self.list = W.ListView(panel, {
    { key = "title", label = L["Reto"], weight = 1.6, get = function(r)
        return (r.done and Theme:Hex("harvest", "[OK] ") or "") .. (r.title or "") end },
    { key = "desc", label = L["Cómo"], weight = 2.4 },
    { key = "reward", label = L["Óbolos"], width = 70, align = "RIGHT", get = function(r) return Theme:Hex("gold", r.reward or 0) end },
    { key = "who", label = L["Lo lograron"], weight = 1.4, get = function(r)
        return r.done and table.concat(r.winners or {}, ", ") or Theme:Hex("textDim", L["pendiente"]) end },
  }, 26)
  self.list:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMRIGHT")
  self.list.empty:SetText(L["No hay retos. Los oficiales empujan la roca cada semana."])
  self.list.onRowClick = function(r, _, frame)
    if not Perm.IsOfficer() then return end
    local items = {}
    if not r.done then
      items[#items + 1] = { label = L["Cumplido por la banda actual"], func = function() Sis:Complete(r, Kit.GroupNames()) end }
      items[#items + 1] = { label = L["Cumplido por..."], func = function()
        UI:Prompt(L["Nombres separados por comas:"], "", function(t)
          local names = {}
          for _, n in ipairs(Util.SplitList(t)) do names[#names + 1] = Util.NormalizeName(n) end
          if #names > 0 then Sis:Complete(r, names) end
        end) end }
    end
    items[#items + 1] = { label = L["Editar"], func = function() Sis:Form(r) end }
    items[#items + 1] = { label = L["Borrar"], func = function() TT:Append("su.challenge", { cid = r.id, remove = true }) end }
    W.Menu(frame, items)
  end
end

function Sis:Complete(r, names)
  TT:Append("su.done", { cid = r.id, names = names })
  if (r.reward or 0) > 0 then TT.Obolos:Award(names, r.reward, format(L["Sísifo: %s"], r.title or "")) end
  SendChatMessage(format(L["[Tártaro] Reto de Sísifo cumplido: %s (%d óbolos para %d almas)."], r.title or "", r.reward or 0, #names), "GUILD")
end

function Sis:Form(r)
  r = r or {}
  UI:Form({ title = r.id and L["Editar reto"] or L["Nuevo reto"], icon = "Interface\\Icons\\INV_Stone_15", fields = {
    { key = "title", type = "text", full = true, label = L["Reto"], value = r.title or L["Sin muertes en el Rey Exánime"] },
    { key = "desc", type = "multiline", label = L["Cómo se cumple"], value = r.desc or "", lines = 3 },
    { key = "reward", type = "number", label = L["Óbolos para cada alma"], value = r.reward or 15 },
  }, submit = L["Guardar"], onSubmit = function(v)
    if Util.Trim(v.title or "") == "" then return false, L["Escribe el reto."] end
    TT:Append("su.challenge", { cid = r.id or TT:NewId(), title = Util.Trim(v.title), desc = v.desc, reward = tonumber(v.reward) or 0,
      week = Util.WeekIndex(time(), 3) })
    return true
  end })
end

function Sis:Refresh()
  if not self.panel then return end
  if Perm.IsOfficer() then self.bAdd:Show() else self.bAdd:Hide() end
  local rows = {}
  local week = Util.WeekIndex(time(), 3)
  for _, c in ipairs(sorted(SU:View().challenges)) do if not c.done or (c.week or week) >= week - 2 then rows[#rows + 1] = c end end
  self.list:SetData(rows)
end
UI:RegisterTab({ key = "sisifo", label = L["Sísifo"], build = function(p) Sis:Build(p) end, refresh = function() Sis:Refresh() end })

------------------------------------------------------------------------ Tántalo
local Tan = {}

function Tan:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["El Banquete de Tántalo"], L["Lotería de la hermandad: cada boleto se paga en oro al oficial. El sorteo es comprobable por todos."])
  self.bNew = h:Add(L["Nuevo sorteo"], "primary", 130, function() Tan:Form() end, "Interface\\Icons\\INV_Misc_Food_15")
  self.card = W.Card(panel, "", "gold", "Interface\\Icons\\INV_Misc_Food_15")
  self.card:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.card:SetPoint("RIGHT", panel, "RIGHT"); self.card:SetHeight(130)
  local b = self.card.body
  self.prize = Theme:Text(b, "big", "gold"); self.prize:SetPoint("TOPLEFT")
  self.info = Theme:Text(b, "small", "textDim"); self.info:SetPoint("TOPLEFT", self.prize, "BOTTOMLEFT", 0, -4)
  self.winner = Theme:Text(b, "title", "harvest"); self.winner:SetPoint("TOPLEFT", self.info, "BOTTOMLEFT", 0, -10)
  self.bTicket = W.Button(b, L["Apuntar boletos"], "gold", 140, 28, function() Tan:TicketForm() end); self.bTicket:SetPoint("BOTTOMRIGHT")
  self.bDraw = W.Button(b, L["Sortear"], "primary", 110, 28, function() Tan:Draw() end); self.bDraw:SetPoint("RIGHT", self.bTicket, "LEFT", -8, 0)
  self.list = W.ListView(panel, {
    { key = "name", label = L["Alma"], weight = 2, get = function(r) return Kit.Name(r.name) end },
    { key = "n", label = L["Boletos"], width = 90, align = "RIGHT", sort = function(r) return r.n end },
    { key = "pct", label = L["Probabilidad"], width = 110, align = "RIGHT", get = function(r) return format("%.1f %%", r.pct) end, sort = function(r) return r.pct end },
  }, 22)
  self.list:SetPoint("TOPLEFT", self.card, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMRIGHT")
  self.list.sortCol, self.list.sortAsc = 2, false
  self.list.empty:SetText(L["Aún no hay boletos."])
end

function Tan:Current() return sorted(SU:View().lottos)[1] end

function Tan:Form()
  UI:Form({ title = L["Nuevo sorteo"], icon = "Interface\\Icons\\INV_Misc_Food_15", fields = {
    { key = "title", type = "text", full = true, label = L["Nombre"], value = L["El Banquete de Tántalo"] .. " " .. date("%d/%m") },
    { key = "price", type = "number", label = L["Oro por boleto"], value = 10 },
    { key = "prize", type = "text", label = L["Premio"], value = L["La mitad del bote"] },
  }, submit = L["Abrir"], onSubmit = function(v)
    TT:Append("su.lotto", { lid = TT:NewId(), title = v.title, price = tonumber(v.price) or 0, prize = v.prize })
    SendChatMessage(format(L["[Tártaro] Se abre %s: %d de oro el boleto. Pagad a %s."], v.title or "", tonumber(v.price) or 0, TT:Me()), "GUILD")
    return true
  end })
end

function Tan:TicketForm()
  local l = self:Current()
  if not l or l.winner then return end
  UI:Form({ title = L["Apuntar boletos pagados"], icon = "Interface\\Icons\\INV_Misc_Coin_02", fields = {
    { key = "name", type = "search", label = L["Alma"], value = "", candidates = (function()
        local out = {}; for _, m in ipairs(TT.RosterCache:List()) do out[#out + 1] = m.name end; return out end)() },
    { key = "n", type = "number", label = L["Boletos"], value = 1 },
  }, submit = L["Apuntar"], onSubmit = function(v)
    local n = Util.NormalizeName(v.name or "")
    if not n or (tonumber(v.n) or 0) <= 0 then return false, L["Revisa el nombre y los boletos."] end
    TT:Append("su.ticket", { lid = l.id, name = n, n = math.floor(tonumber(v.n)) })
    return true
  end })
end

function Tan:Draw()
  local l = self:Current()
  if not l or l.winner then return end
  local w = ns.LottoPick(l.tickets, l.id)
  if not w then return UI:Toast(L["No hay boletos."], "warn") end
  UI:Confirm(format(L["¿Sortear ahora? Ganaría %s."], w), function()
    TT:Append("su.draw", { lid = l.id, winner = w })
    SendChatMessage(format(L["[Tártaro] ¡%s gana %s! (%s)"], w, l.prize or "", l.title or ""), "GUILD")
  end)
end

function Tan:Refresh()
  if not self.panel then return end
  local off = Perm.IsOfficer()
  if off then self.bNew:Show() else self.bNew:Hide() end
  local l = self:Current()
  local rows = {}
  if not l then
    self.card:SetTitle(L["Sin sorteo"]); self.prize:SetText(L["Ningún banquete abierto"]); self.info:SetText(""); self.winner:SetText("")
    self.bTicket:Hide(); self.bDraw:Hide()
  else
    local total = 0
    for _, n in pairs(l.tickets) do total = total + n end
    self.card:SetTitle(l.title or "")
    self.prize:SetText(format(L["Bote: %d de oro"], total * (l.price or 0)))
    self.info:SetText(format(L["%d boletos · %d de oro cada uno · premio: %s · lo lleva %s"], total, l.price or 0, l.prize or "-", l.by or "?"))
    self.winner:SetText(l.winner and format(L["Ganador: %s"], l.winner) or "")
    local mineOwner = off and l.by == TT:Me() and not l.winner
    if mineOwner then self.bTicket:Show(); self.bDraw:Show() else self.bTicket:Hide(); self.bDraw:Hide() end
    for name, n in pairs(l.tickets) do rows[#rows + 1] = { name = name, n = n, pct = total > 0 and n / total * 100 or 0 } end
  end
  self.list:SetData(rows)
end
UI:RegisterTab({ key = "tantalo", label = L["Tántalo"], build = function(p) Tan:Build(p) end, refresh = function() Tan:Refresh() end })

------------------------------------------------------------------------ Juramentos
local Jur = {}

function Jur:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["Juramentos"], L["Jura por una opción con tus óbolos. Quien acierta se reparte lo de quien falla."])
  self.bNew = h:Add(L["Nuevo juramento"], "primary", 150, function() Jur:Form() end, "Interface\\Icons\\INV_Misc_Dice_01")
  self.list = W.ListView(panel, {
    { key = "title", label = L["Juramento"], weight = 2, get = function(r)
        if r.result then return r.title .. Theme:Hex("harvest", "  -> " .. tostring(r.options[r.result] or "?")) end
        return r.title end },
    { key = "opts", label = L["Opciones"], weight = 2, get = function(r) return table.concat(r.options or {}, " / ") end },
    { key = "pot", label = L["Bote"], width = 70, align = "RIGHT", get = function(r)
        local s = 0; for _, w in pairs(r.wagers) do s = s + w.amount end; return Theme:Hex("gold", s) end },
    { key = "mine", label = L["Tu juramento"], width = 140, get = function(r)
        local w = r.wagers[TT:Me()]
        return w and format("%s · %d", tostring(r.options[w.option] or "?"), w.amount) or Theme:Hex("textDim", "-") end },
  }, 26)
  self.list:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMRIGHT")
  self.list.empty:SetText(L["No hay juramentos abiertos."])
  self.list.onRowClick = function(r, _, frame) Jur:Menu(r, frame) end
end

function Jur:Menu(b, frame)
  local items = {}
  if not b.result then
    for i, opt in ipairs(b.options or {}) do
      items[#items + 1] = { label = format(L["Jurar por: %s"], opt), func = function()
        UI:Prompt(format(L["¿Cuántos óbolos juras por %s? (tienes %d)"], opt, TT.Obolos:Balance(TT:Me()).net), "10", function(t)
          local n = math.floor(tonumber(t) or 0)
          if n <= 0 then return end
          if n > TT.Obolos:Balance(TT:Me()).net then return UI:Toast(L["No tienes tantos óbolos."], "blood") end
          TT:Append("su.wager", { bid = b.id, option = i, amount = n })
        end) end }
    end
    if Perm.IsOfficer() then
      for i, opt in ipairs(b.options or {}) do
        items[#items + 1] = { label = "|cff6fba62" .. format(L["Resolver: ganó %s"], opt) .. "|r", func = function() Jur:Settle(b, i) end }
      end
    end
  end
  local lines = {}
  for name, w in pairs(b.wagers) do lines[#lines + 1] = format("%s: %s (%d)", name, tostring(b.options[w.option] or "?"), w.amount) end
  table.sort(lines)
  for i = 1, math.min(8, #lines) do items[#items + 1] = { label = "|cff9a8c80" .. lines[i] .. "|r" } end
  if #items > 0 then W.Menu(frame, items) end
end

function Jur:Settle(b, option)
  UI:Confirm(format(L["¿Resolver \"%s\" con \"%s\"? Se reparten los óbolos."], b.title, b.options[option]), function()
    local deltas = ns.SettleBet(b.wagers, option)
    if not TT:Append("su.settle", { bid = b.id, option = option }) then return end
    for name, d in pairs(deltas) do
      if d > 0 then TT.Obolos:Award({ name }, d, format(L["Juramento: %s"], b.title))
      elseif d < 0 then TT.Obolos:Charge(name, -d, format(L["Juramento: %s"], b.title)) end
    end
    SendChatMessage(format(L["[Tártaro] Juramento resuelto: %s -> %s."], b.title, b.options[option]), "GUILD")
  end)
end

function Jur:Form()
  UI:Form({ title = L["Nuevo juramento"], icon = "Interface\\Icons\\INV_Misc_Dice_01", fields = {
    { key = "title", type = "text", full = true, label = L["Pregunta"], value = L["¿Cae el Rey Exánime esta noche?"] },
    { key = "options", type = "text", full = true, label = L["Opciones separadas por comas"], value = L["Sí, No"] },
  }, submit = L["Abrir"], onSubmit = function(v)
    local opts = Util.SplitList(v.options)
    if #opts < 2 then return false, L["Escribe al menos dos opciones."] end
    TT:Append("su.bet", { bid = TT:NewId(), title = Util.Trim(v.title or ""), options = opts })
    return true
  end })
end

function Jur:Refresh()
  if not self.panel then return end
  if Perm.IsOfficer() then self.bNew:Show() else self.bNew:Hide() end
  local rows = {}
  for _, b in ipairs(sorted(SU:View().bets)) do if not b.result or time() - (b.settledAt or 0) < 7 * 86400 then rows[#rows + 1] = b end end
  self.list:SetData(rows)
end
UI:RegisterTab({ key = "juramentos", label = L["Juramentos"], build = function(p) Jur:Build(p) end, refresh = function() Jur:Refresh() end })
