--[[ Modules/JuecesUI.lua — pestañas Botín, Reservas e Historial y la ventana de respuesta de cada alma. ]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme, Perm = ns.Util, TT.Theme, ns.Permissions
local UI = TT.UI
local W, Kit = UI.W, UI.Kit
local J = TT.Jueces

local function itemText(it) return it.link or ("item:" .. tostring(it.itemId)) end
local function stateText(it)
  if it.state == "DONE" then return Theme:Hex("harvest", format(L["Para %s"], it.winner or "?")) end
  if it.state == "OPEN" then
    local left = it.ends and math.max(0, it.ends - time())
    return Theme:Hex("soul", left and format(L["Abierto · %d s"], left) or L["Abierto"])
  end
  if it.state == "CLOSED" then return Theme:Hex("warn", L["Por entregar"]) end
  return Theme:Hex("textDim", L["En espera"])
end

------------------------------------------------------------------------ Botín
local Tab = {}

function Tab:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["Botín en vivo"], L["Consejo, subasta de óbolos, SoftReserve o tirada libre, objeto a objeto."])
  self.head = h
  self.bOpen = h:Add(L["Abrir con el botín"], "primary", 170, function()
    if not J.lastLoot or #J.lastLoot == 0 then return UI:Toast(L["Abre un cadáver con botín épico primero (o añade objetos a mano)."], "warn") end
    if J.session and J:IsJudge() then for _, l in ipairs(J.lastLoot) do J:AddItem(l) end else J:Open(J.lastLoot) end
  end, "Interface\\Icons\\INV_Misc_Bag_10_Red")
  self.bAdd = h:Add(L["Añadir objeto"], "ghost", 130, function()
    UI:Prompt(L["Enlace del objeto (Mayús + clic en el objeto) o su id:"], "", function(t)
      local id = Util.ItemIdFrom(t)
      if not id then return end
      local link = select(2, GetItemInfo(id)) or ("item:" .. id)
      if J.session and J:IsJudge() then J:AddItem(link) else J:Open({ link }) end
    end)
  end)
  self.bClose = h:Add(L["Cerrar sesión"], "danger", 120, function() UI:Confirm(L["¿Cerrar la sesión de botín?"], function() J:Close() end) end)
  self.bAnswer = h:Add(L["Responder"], "gold", 110, function() J:ShowPopup() end)

  self.list = W.ListView(panel, {
    { key = "item", label = L["Objeto"], weight = 2, get = function(r) return itemText(r) end },
    { key = "method", label = L["Juicio"], width = 140, get = function(r) return L[J.METHOD_LABEL[r.method] or r.method] end },
    { key = "state", label = L["Estado"], width = 130, get = function(r) return stateText(r) end },
  }, 26)
  self.list:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMLEFT"); self.list:SetWidth(470)
  self.list.onRowClick = function(r) Tab.sel = r.iid; Tab:RefreshDetail() end
  self.list.onRowEnter = function(r, row)
    if r.link then GameTooltip:SetOwner(row, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(r.link:match("item:[%-%d:]+") or r.link); GameTooltip:Show() end
  end
  self.list.empty:SetText(L["No hay sesión de botín. El juez la abre al despojar un jefe."])

  local d = W.Card(panel, "", "gold")
  d:SetPoint("TOPLEFT", self.list, "TOPRIGHT", 14, 0); d:SetPoint("BOTTOMRIGHT")
  self.detail = d
  d.item = W.ItemButton(d.body, 44); d.item:SetPoint("TOPLEFT")
  d.name = Theme:Text(d.body, "subtitle", "text"); d.name:SetPoint("TOPLEFT", d.item, "TOPRIGHT", 10, -2); d.name:SetPoint("RIGHT", d.body, "RIGHT")
  d.info = Theme:Text(d.body, "small", "textDim"); d.info:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4); d.info:SetPoint("RIGHT", d.body, "RIGHT")
  local opts = {}
  for _, m in ipairs(J.METHODS) do opts[#opts + 1] = { value = m, label = L[J.METHOD_LABEL[m]] } end
  d.method = W.Cycle(d.body, opts, function(_, v) if Tab.sel then J:SetMethod(Tab.sel, v) end end, 170)
  d.method:SetPoint("TOPLEFT", d.item, "BOTTOMLEFT", 0, -12)
  d.start = W.Button(d.body, L["Empezar juicio"], "primary", 130, 26, function() if Tab.sel then J:Start(Tab.sel) end end)
  d.start:SetPoint("LEFT", d.method, "RIGHT", 8, 0)
  d.stop = W.Button(d.body, L["Cerrar ya"], "ghost", 90, 26, function() if Tab.sel then J:Resolve(Tab.sel) end end)
  d.stop:SetPoint("LEFT", d.start, "RIGHT", 6, 0)
  d.give = W.Button(d.body, L["Entregar"], "gold", 110, 26, function() Tab:GiveForm() end)
  d.give:SetPoint("LEFT", d.stop, "RIGHT", 6, 0)
  d.cands = W.ListView(d.body, {
    { key = "name", label = L["Alma"], weight = 1.3, get = function(r) return Kit.Name(r.name) end, sort = function(r) return r.name end },
    { key = "what", label = L["Respuesta / puja / tirada"], weight = 1.3, get = function(r) return r.what end, sort = function(r) return r.order end },
    { key = "ilvl", label = L["Lleva"], width = 56, align = "RIGHT", get = function(r) return r.ilvl or "" end },
    { key = "votes", label = L["Votos"], width = 56, align = "RIGHT", get = function(r) return r.votes or "" end, sort = function(r) return r.votes or 0 end },
    { key = "bal", label = L["Óbolos"], width = 70, align = "RIGHT", get = function(r) return Theme:Hex("gold", TT.Obolos:Balance(r.name).net) end },
  }, 22)
  d.cands:SetPoint("TOPLEFT", d.method, "BOTTOMLEFT", 0, -12); d.cands:SetPoint("BOTTOMRIGHT")
  d.cands.onRowClick = function(r, _, frame) Tab:CandMenu(r, frame) end
  d.empty = Kit.Empty(d, L["Elige un objeto de la lista."])
  J:ScheduleRepeatingTimer(function() if Tab.panel and Tab.panel:IsVisible() and J.session then Tab:Refresh() end end, 1)
end

function Tab:Selected() return self.sel and J:Item(self.sel) end

function Tab:CandMenu(r, frame)
  local it = self:Selected()
  if not it then return end
  local items = {}
  if Perm.IsCouncil() and it.method == "council" and it.state == "OPEN" then
    local mine = it.votes[r.name] and it.votes[r.name][TT:Me()]
    items[#items + 1] = { label = mine and L["Quitar mi voto"] or L["Votar a esta alma"], func = function() J:Vote(it.iid, r.name, not mine) end }
  end
  if J:IsJudge() and it.state ~= "DONE" then
    items[#items + 1] = { label = format(L["Entregar a %s"], r.name), func = function()
      local price = it.method == "auction" and (r.amount or it.price) or nil
      UI:Confirm(format(L["¿Entregar %s a %s%s?"], itemText(it), r.name, price and format(L[" por %d óbolos"], price) or ""),
        function() J:Award(it.iid, r.name, price) end)
    end }
  end
  if r.note and r.note ~= "" then items[#items + 1] = { label = "|cff9a8c80" .. r.note .. "|r" } end
  if #items > 0 then W.Menu(frame, items) end
end

function Tab:GiveForm()
  local it = self:Selected()
  if not (it and J:IsJudge()) then return end
  UI:Form({ title = L["Entregar"] .. " " .. itemText(it), icon = "Interface\\Icons\\INV_Misc_Bag_10_Red", fields = {
    { key = "name", type = "search", label = L["Alma"], value = it.proposed or "", candidates = Kit.GroupNames() },
    { key = "price", type = "number", label = L["Óbolos (solo subasta)"], value = it.method == "auction" and (it.price or 0) or 0 },
  }, submit = L["Entregar"], onSubmit = function(v)
    local n = Util.NormalizeName(v.name or "")
    if not n then return false, L["Escribe el nombre."] end
    J:Award(it.iid, n, (tonumber(v.price) or 0) > 0 and tonumber(v.price) or nil)
    return true
  end })
end

function Tab:RefreshDetail()
  local d, it = self.detail, self:Selected()
  if not it then d:SetTitle(L["Juicio"]); d.body:Hide(); d.empty:Show() return end
  d.body:Show(); d.empty:Hide()
  d:SetTitle(L[J.METHOD_LABEL[it.method] or it.method])
  d.item:SetItem(it.link or it.itemId)
  d.name:SetText(itemText(it))
  local res = J:Reservers(it.itemId)
  d.info:SetText(stateText(it) .. (#res > 0 and ("   ·   " .. L["Reservado por: "] .. table.concat(res, ", ")) or "")
    .. (it.proposed and it.state == "CLOSED" and ("   ·   " .. L["Propuesta: "] .. it.proposed) or ""))
  d.method:SetValue(it.method, true)
  local judge = J:IsJudge()
  for _, b in ipairs({ d.method, d.start, d.stop, d.give }) do if judge then b:Show() else b:Hide() end end
  if judge then
    if it.state == "OPEN" then d.start:Disable(); d.stop:Enable() else d.start:Enable(); d.stop:Disable() end
    if it.state == "DONE" then d.start:Disable(); d.give:Disable() else d.give:Enable() end
  end
  local rows = {}
  if it.method == "auction" then
    local best = {}
    for _, b in ipairs(it.bids) do if not best[b.name] or b.amount > best[b.name] then best[b.name] = b.amount end end
    for name, a in pairs(best) do rows[#rows + 1] = { name = name, amount = a, what = Theme:Hex("gold", a .. " " .. L["óbolos"]), order = -a } end
    d.cands.sortCol, d.cands.sortAsc = 2, true
  elseif it.method == "roll" or it.method == "sr" then
    for name, n in pairs(it.rolls) do rows[#rows + 1] = { name = name, what = tostring(n), order = -n } end
    d.cands.sortCol, d.cands.sortAsc = 2, true
  else
    for _, c in ipairs(ns.CouncilRanking(J:Candidates(it))) do
      rows[#rows + 1] = { name = c.name, note = c.note, ilvl = c.ilvl, votes = c.votes, order = ns.LC_PRIORITY[c.response] or 5,
        what = Theme:Hex(J.RESPONSE_COLOR[c.response] or "text", L[J.RESPONSE_LABEL[c.response] or c.response]) }
    end
    d.cands.sortCol = nil
  end
  d.cands:SetData(rows)
end

function Tab:Refresh()
  if not self.panel then return end
  local s = J.session
  local off, judge = Perm.IsOfficer(), J:IsJudge()
  if off then self.bOpen:Show(); self.bAdd:Show() else self.bOpen:Hide(); self.bAdd:Hide() end
  if judge then self.bClose:Show() else self.bClose:Hide() end
  if s then self.bAnswer:Show() else self.bAnswer:Hide() end
  local rows = {}
  if s then for _, iid in ipairs(s.order) do rows[#rows + 1] = s.items[iid] end end
  self.list:SetData(rows)
  if (not self.sel or not J:Item(self.sel)) and rows[1] then self.sel = rows[1].iid end
  self.head:SetSub(s and format(L["Juez: %s · %d objetos"], s.owner, #s.order) or L["Consejo, subasta de óbolos, SoftReserve o tirada libre, objeto a objeto."])
  self:RefreshDetail()
end

UI:RegisterTab({ key = "botin", label = L["Botín"], badge = function() return J.session and "!" or nil end,
  build = function(p) Tab:Build(p) end, refresh = function() Tab:Refresh() end })

------------------------------------------------------------------------ ventana de respuesta
local popup
local POP_ROW = 58

function J:ShowPopup()
  local s = self.session
  if not s then return end
  if not popup then
    popup = UI.DialogShell(620, "ElTartaroLootPopup")
    popup:SetTitle(L["Los Tres Jueces"], "Interface\\Icons\\Spell_Holy_RighteousFury")
    popup:AddButton(CLOSE, "ghost", 100, function() popup:Hide() end)
    popup.rows = {}
    J:ScheduleRepeatingTimer(function() if popup:IsShown() then J:DrawPopup() end end, 1)
  end
  popup:Show()
  self:DrawPopup()
end

local function popRow(parent)
  local r = CreateFrame("Frame", nil, parent)
  r:SetHeight(POP_ROW - 6)
  Theme:Card(r, "soul")
  r.item = W.ItemButton(r, 36); r.item:SetPoint("LEFT", 8, 0)
  r.name = Theme:Text(r, "body", "text"); r.name:SetPoint("TOPLEFT", r.item, "TOPRIGHT", 8, -1); r.name:SetWidth(230)
  r.info = Theme:Text(r, "small", "textDim"); r.info:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3); r.info:SetWidth(230)
  r.btns = {}
  for i, resp in ipairs(ns.LC_RESPONSES) do
    local b = W.Button(r, L[J.RESPONSE_LABEL[resp]], resp == "PASS" and "subtle" or "ghost", resp == "MINOR" and 88 or 62, 24)
    r.btns[i] = b; b.resp = resp
  end
  r.bid = W.EditBox(r, 70, L["óbolos"], true); r.bid:SetHeight(24)
  r.bidBtn = W.Button(r, L["Pujar"], "gold", 70, 24)
  r.roll = W.Button(r, L["Tirar /roll"], "primary", 110, 24, function() RandomRoll(1, 100) end)
  return r
end

function J:DrawPopup()
  local s = self.session
  if not s then popup:Hide() return end
  local open = {}
  for _, iid in ipairs(s.order) do if s.items[iid].state == "OPEN" then open[#open + 1] = s.items[iid] end end
  for i = #open + 1, #popup.rows do popup.rows[i]:Hide() end
  for i, it in ipairs(open) do
    local r = popup.rows[i] or popRow(popup.body)
    popup.rows[i] = r
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * POP_ROW); r:SetPoint("RIGHT", popup.body, "RIGHT")
    r.item:SetItem(it.link or it.itemId)
    r.name:SetText(itemText(it))
    local left = it.ends and math.max(0, it.ends - time())
    r.info:SetText(L[J.METHOD_LABEL[it.method]] .. (left and format(" · %d s", left) or ""))
    for _, b in ipairs(r.btns) do b:Hide() end
    r.bid:Hide(); r.bidBtn:Hide(); r.roll:Hide()
    if it.method == "council" then
      local mine = it.responses[TT:Me()]
      local x = -6
      for k = #r.btns, 1, -1 do
        local b = r.btns[k]
        b:ClearAllPoints(); b:SetPoint("RIGHT", r, "RIGHT", x, 0); x = x - b:GetWidth() - 4
        b:SetActive(mine and mine.response == b.resp)
        b.onClick = function() J:Respond(it.iid, b.resp) end
        b:Show()
      end
    elseif it.method == "auction" then
      r.bidBtn:ClearAllPoints(); r.bidBtn:SetPoint("RIGHT", -6, 0)
      r.bid:ClearAllPoints(); r.bid:SetPoint("RIGHT", r.bidBtn, "LEFT", -6, 0)
      local best = 0
      for _, b in ipairs(it.bids) do if b.amount > best then best = b.amount end end
      r.info:SetText(r.info:GetText() .. format(L[" · puja más alta %d · tienes %d"], best, TT.Obolos:Balance(TT:Me()).net))
      r.bidBtn.onClick = function()
        local ok, err = J:Bid(it.iid, r.bid:GetText())
        if not ok then UI:Toast(err, "blood") else r.bid:SetText("") end
      end
      r.bid.onEnter = r.bidBtn.onClick
      r.bid:Show(); r.bidBtn:Show()
    else
      r.roll:ClearAllPoints(); r.roll:SetPoint("RIGHT", -6, 0)
      local only = it.method == "sr" and J:Reservers(it.itemId) or {}
      if #only > 0 then r.info:SetText(r.info:GetText() .. " · " .. L["solo reservantes"]) end
      if it.rolls[TT:Me()] then r.roll:SetLabel(format(L["Sacaste %d"], it.rolls[TT:Me()])); r.roll:Disable()
      else r.roll:SetLabel(L["Tirar /roll"]); r.roll:Enable() end
      r.roll:Show()
    end
    r:Show()
  end
  if #open == 0 then
    popup:SetStatus(L["No hay objetos en juicio ahora mismo."])
  else
    popup:SetStatus(format(L["%d objetos en juicio"], #open))
  end
  popup:SetBodyHeight(math.max(40, #open * POP_ROW))
end

------------------------------------------------------------------------ Reservas (SoftReserve)
local SR = {}

function SR:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["Reservas"], L["SoftReserve: reserva los objetos que quieres de la banda. Con reservas, solo tiran quienes reservaron."])
  self.head = h
  self.bNew = h:Add(L["Abrir lista"], "primary", 130, function() SR:OpenForm() end, "Interface\\Icons\\INV_Misc_Note_01")
  self.bClose = h:Add(L["Cerrar lista"], "ghost", 120, function()
    local l = J:CurrentList()
    if l then UI:Confirm(L["¿Cerrar la lista de reservas?"], function() TT:Append("lt.srclose", { listId = l.id }) end) end
  end)
  self.bMine = h:Add(L["Reservar objeto"], "gold", 140, function() SR:ReserveForm() end)

  self.mine = W.Card(panel, L["Tus reservas"], "gold", "Interface\\Icons\\INV_Misc_Note_01")
  self.mine:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.mine:SetPoint("RIGHT", panel, "RIGHT"); self.mine:SetHeight(80)
  self.mine.slots = {}
  for i = 1, 4 do
    local b = W.ItemButton(self.mine.body, 36); b:SetPoint("LEFT", (i - 1) * 230, 0)
    b.fs = Theme:Text(self.mine.body, "small", "text"); b.fs:SetPoint("LEFT", b, "RIGHT", 8, 0); b.fs:SetWidth(180)
    b.onClick = function(self) if self.itemId then SR:Unreserve(self.itemId) end end
    self.mine.slots[i] = b
  end
  self.list = W.ListView(panel, {
    { key = "item", label = L["Objeto"], weight = 2, get = function(r) return r.link or ("item:" .. r.itemId) end },
    { key = "n", label = L["Reservas"], width = 80, align = "RIGHT", sort = function(r) return r.n end },
    { key = "names", label = L["Almas"], weight = 2.5 },
  }, 22)
  self.list:SetPoint("TOPLEFT", self.mine, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMRIGHT")
  self.list.sortCol, self.list.sortAsc = 2, false
  self.list.onRowEnter = function(r, row) GameTooltip:SetOwner(row, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink("item:" .. r.itemId); GameTooltip:Show() end
  self.list.empty:SetText(L["Nadie ha reservado nada todavía."])
end

function SR:OpenForm()
  local raids, order = {}, {}
  for _, r in ipairs(ns.Data.Raids) do raids[r.key] = r.nameES or r.name; order[#order + 1] = r.key end
  UI:Form({ title = L["Abrir lista de reservas"], icon = "Interface\\Icons\\INV_Misc_Note_01", fields = {
    { key = "raid", type = "select", label = L["Banda"], values = raids, order = order, value = "ICC" },
    { key = "limit", type = "number", label = L["Reservas por alma"], value = TT:Config().sr.perPlayer },
    { key = "title", type = "text", full = true, label = L["Título"], value = date("%d/%m") .. " " .. L["reservas"] },
  }, submit = L["Abrir"], onSubmit = function(v)
    for _, l in ipairs(J:OpenLists()) do TT:Append("lt.srclose", { listId = l.id }) end
    TT:Append("lt.sropen", { listId = TT:NewId(), raid = v.raid, limit = math.max(1, tonumber(v.limit) or 2), title = v.title })
    SendChatMessage(format(L["[Tártaro] Reservas abiertas para %s: %d por alma. Reserva en el addon (/tartaro reservas)."],
      raids[v.raid] or v.raid, math.max(1, tonumber(v.limit) or 2)), "GUILD")
    return true
  end })
end

function SR:ReserveForm()
  local l = J:CurrentList()
  if not l then return UI:Toast(L["No hay ninguna lista de reservas abierta."], "warn") end
  UI:Prompt(L["Enlace del objeto que reservas (Mayús + clic) o su id:"], "", function(t)
    local id = Util.ItemIdFrom(t)
    if not id then return end
    if #J:MyReserves(l.id) >= (l.limit or 2) then return UI:Toast(format(L["Ya tienes %d reservas: quita una antes."], l.limit or 2), "warn") end
    TT:Append("lt.reserve", { listId = l.id, itemId = id })
  end)
end

function SR:Unreserve(itemId)
  local l = J:CurrentList()
  if not l then return end
  UI:Confirm(L["¿Quitar esta reserva?"], function() TT:Append("lt.unreserve", { listId = l.id, itemId = itemId }) end)
end

function SR:Refresh()
  if not self.panel then return end
  local l = J:CurrentList()
  local off = Perm.IsOfficer()
  if off then self.bNew:Show() else self.bNew:Hide() end
  if off and l then self.bClose:Show() else self.bClose:Hide() end
  if l then self.bMine:Show() else self.bMine:Hide() end
  self.head:SetSub(l and format(L["Lista abierta: %s · %s · %d por alma"], l.title or "", ns.Data.RaidByKey[l.raid or ""] and
    ns.Data.RaidByKey[l.raid].nameES or (l.raid or ""), l.limit or 2) or L["No hay lista abierta. Un oficial la abre antes de la banda."])
  local mine = l and J:MyReserves(l.id) or {}
  for i, b in ipairs(self.mine.slots) do
    local id = mine[i]
    if id then
      b:SetItem(id); b.itemId = id; b:Show()
      b.fs:SetText((select(2, GetItemInfo(id))) or ("item:" .. id)); b.fs:Show()
    elseif l and i <= (l.limit or 2) then
      b.itemId = nil; b.link = nil; b.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot"); b:Show()
      b.fs:SetText(Theme:Hex("textDim", L["libre"])); b.fs:Show()
    else
      b:Hide(); b.fs:Hide()
    end
  end
  local rows = {}
  if l then
    local by = {}
    for name, items in pairs(TT:View("lt").reserves[l.id] or {}) do
      for _, id in ipairs(items) do by[id] = by[id] or {}; table.insert(by[id], name) end
    end
    for id, names in pairs(by) do
      table.sort(names)
      rows[#rows + 1] = { itemId = id, link = select(2, GetItemInfo(id)), n = #names, names = table.concat(names, ", ") }
    end
  end
  self.list:SetData(rows)
end

UI:RegisterTab({ key = "reservas", label = L["Reservas"], build = function(p) SR:Build(p) end, refresh = function() SR:Refresh() end })

------------------------------------------------------------------------ Historial
local Hist = {}

function Hist:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["Historial del botín"], L["Todo lo que han entregado los Jueces. Clic derecho: deshacer (oficiales)."])
  self.search = W.EditBox(h, 200, L["Buscar alma u objeto"]); self.search:SetHeight(26); self.search:SetPoint("TOPRIGHT", 0, -4)
  self.search.onChange = function() Hist:Refresh() end
  self.list = W.ListView(panel, {
    { key = "t", label = L["Fecha"], width = 104, get = function(r) return Util.ShortDate(r.t) end, sort = function(r) return r.t end },
    { key = "item", label = L["Objeto"], weight = 2.2, get = function(r) return r.link or ("item:" .. tostring(r.itemId)) end },
    { key = "name", label = L["Para"], weight = 1, get = function(r) return Kit.Name(r.name) end, sort = function(r) return r.name end },
    { key = "method", label = L["Juicio"], width = 130, get = function(r)
        local t = L[J.METHOD_LABEL[r.method] or r.method or "?"]
        if r.response then t = t .. " · " .. L[J.RESPONSE_LABEL[r.response] or r.response] end
        return t end },
    { key = "price", label = L["Óbolos"], width = 70, align = "RIGHT", get = function(r) return r.price and Theme:Hex("gold", r.price) or "" end },
    { key = "raid", label = L["Banda"], width = 70, get = function(r) return r.raid or "" end },
  }, 22)
  self.list:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMRIGHT")
  self.list.sortCol, self.list.sortAsc = 1, false
  self.list.onRowEnter = function(r, row)
    if r.link then GameTooltip:SetOwner(row, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(r.link:match("item:[%-%d:]+") or r.link); GameTooltip:Show() end
  end
  self.list.onRowClick = function(r, button, frame)
    if button == "RightButton" and Perm.IsOfficer() then
      W.Menu(frame, { { label = L["Deshacer esta entrega"], func = function()
        UI:Confirm(L["¿Deshacer esta entrega? Si fue subasta, deshaz también el cobro en Óbolo > Movimientos."], function() TT:Undo(r.id) end)
      end } })
    end
  end
end

function Hist:Refresh()
  if not self.panel then return end
  local q = (self.search:GetText() or ""):lower()
  local rows = {}
  for _, a in ipairs(TT:View("lt").awards or {}) do
    local hay = ((a.name or "") .. " " .. (a.link or "")):lower()
    if q == "" or hay:find(q, 1, true) then rows[#rows + 1] = a end
  end
  self.list:SetData(rows)
end

UI:RegisterTab({ key = "historial", label = L["Historial"], build = function(p) Hist:Build(p) end, refresh = function() Hist:Refresh() end })
