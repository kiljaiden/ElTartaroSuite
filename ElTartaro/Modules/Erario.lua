--[[ Modules/Erario.lua — El Erario de Hades: el banco de la hermandad.
  · Quien abre el banco de hermandad publica lo que ve de cada pestaña (ba.tab) y el oro (ba.money), si cambió.
  · Peticiones de material (ba.req) que un oficial aprueba o rechaza (ba.reqstate). La entrega la hace él en el banco.
  · Cuotas: un oficial apunta el oro que paga cada alma (ba.dues) por semana.
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme, Perm = ns.Util, TT.Theme, ns.Permissions
local UI = TT.UI
local W, Kit = UI.W, UI.Kit

local BA = {}
TT.Erario = BA
LibStub("AceEvent-3.0"):Embed(BA)
LibStub("AceBucket-3.0"):Embed(BA)

function BA:View() return TT:View("ba") end
function BA:PendingReqs()
  local out = {}
  for _, r in pairs(self:View().reqs or {}) do if r.state == "PENDING" then out[#out + 1] = r end end
  table.sort(out, function(a, b) return a.t < b.t end)
  return out
end
function BA:Week() return Util.WeekIndex(time(), 3) end

local function money(c)
  c = c or 0
  return format("%d|cffffd700o|r %d|cffc7c7cfp|r", math.floor(c / 10000), math.floor(c / 100) % 100)
end
BA.Money = money

--- Lee las pestañas del banco que se pueden ver
function BA:Scan()
  if not (TT.ledger and GetNumGuildBankTabs) then return end
  self.sig = self.sig or {}
  for tab = 1, GetNumGuildBankTabs() do
    local name, _, isViewable = GetGuildBankTabInfo(tab)
    if isViewable then
      local items, parts = {}, {}
      for slot = 1, 98 do
        local link = GetGuildBankItemLink(tab, slot)
        if link then
          local id = Util.ItemIdFrom(link)
          local _, count = GetGuildBankItemInfo(tab, slot)
          if id then items[id] = (items[id] or 0) + (count or 1) end
        end
      end
      for id, n in pairs(items) do parts[#parts + 1] = id .. "x" .. n end
      table.sort(parts)
      local sig = table.concat(parts, ",")
      if sig ~= "" and self.sig[tab] ~= sig then
        local cur = self:View().tabs[tab]
        local same = cur and cur.name == name
        if same then
          local cp = {}
          for id, n in pairs(cur.items or {}) do cp[#cp + 1] = id .. "x" .. n end
          table.sort(cp)
          same = table.concat(cp, ",") == sig
        end
        self.sig[tab] = sig
        if not same then TT:Append("ba.tab", { tab = tab, name = name, items = items }) end
      end
    end
  end
  local m = GetGuildBankMoney and GetGuildBankMoney()
  if m and m > 0 and m ~= self:View().money then TT:Append("ba.money", { money = m }) end
end

BA:RegisterEvent("GUILDBANKFRAME_OPENED", function()
  for tab = 1, (GetNumGuildBankTabs and GetNumGuildBankTabs() or 0) do QueryGuildBankTab(tab) end
end)
BA:RegisterBucketEvent({ "GUILDBANKBAGSLOTS_CHANGED", "GUILDBANK_UPDATE_MONEY" }, 3, function() BA:Scan() end)

------------------------------------------------------------------------ pestaña
local Tab = {}

function Tab:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["El Erario de Hades"], L["Lo que guarda el banco (se actualiza cuando alguien lo abre), las peticiones y las cuotas."])
  h:Add(L["Pedir material"], "primary", 140, function() Tab:ReqForm() end, "Interface\\Icons\\INV_Misc_Bag_10_Blue")
  self.bDues = h:Add(L["Apuntar cuota"], "ghost", 130, function() Tab:DuesForm() end)

  self.stats = Kit.Stats(panel, {
    { L["Oro del banco"], "gold", "Interface\\Icons\\INV_Misc_Coin_01" },
    { L["Objetos distintos"], "text", "Interface\\Icons\\INV_Misc_Bag_10_Blue" },
    { L["Peticiones pendientes"], "soul", "Interface\\Icons\\INV_Misc_Note_01" },
    { L["Cuotas de la semana"], "harvest", "Interface\\Icons\\INV_Misc_Coin_02" },
  })
  self.stats:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.stats:SetPoint("RIGHT", panel, "RIGHT")

  self.search = W.EditBox(panel, 260, L["Buscar en el banco"]); self.search:SetHeight(26)
  self.search:SetPoint("TOPLEFT", self.stats, "BOTTOMLEFT", 0, -12)
  self.search.onChange = function() Tab:Refresh() end
  self.items = W.ListView(panel, {
    { key = "name", label = L["Objeto"], weight = 2, get = function(r) return r.link or r.name end, sort = function(r) return r.name end },
    { key = "n", label = L["Cantidad"], width = 80, align = "RIGHT", sort = function(r) return r.n end },
  }, 22)
  self.items:SetPoint("TOPLEFT", self.search, "BOTTOMLEFT", 0, -8); self.items:SetPoint("BOTTOMLEFT"); self.items:SetWidth(470)
  self.items.empty:SetText(L["Nadie ha abierto el banco con el addon todavía."])
  self.items.onRowEnter = function(r, row) GameTooltip:SetOwner(row, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink("item:" .. r.id); GameTooltip:Show() end
  self.items.onRowClick = function(r, _, frame) W.Menu(frame, { { label = L["Pedir este objeto"], func = function() Tab:ReqForm(r.id) end } }) end

  self.reqs = W.ListView(panel, {
    { key = "t", label = L["Fecha"], width = 70, get = function(r) return date("%d/%m", r.t) end, sort = function(r) return r.t end },
    { key = "who", label = L["Alma"], weight = 1, get = function(r) return Kit.Name(r.name) end },
    { key = "item", label = L["Objeto"], weight = 1.6, get = function(r) return (select(2, GetItemInfo(r.itemId)) or ("item:" .. r.itemId)) .. " x" .. r.qty end },
    { key = "state", label = L["Estado"], width = 90, get = function(r)
        local m = { PENDING = { "soul", "Pendiente" }, APPROVED = { "harvest", "Aprobada" }, DENIED = { "blood", "Rechazada" }, DONE = { "textDim", "Entregada" } }
        local s = m[r.state] or { "text", r.state }
        return Theme:Hex(s[1], L[s[2]]) end },
  }, 22)
  self.reqs:SetPoint("TOPLEFT", self.items, "TOPRIGHT", 14, 0); self.reqs:SetPoint("BOTTOMRIGHT")
  self.reqs.empty:SetText(L["No hay peticiones."])
  self.reqs.onRowClick = function(r, _, frame)
    if not Perm.IsOfficer() then return end
    W.Menu(frame, {
      { label = L["Aprobar"], func = function() TT:Append("ba.reqstate", { rid = r.id, state = "APPROVED" }) end },
      { label = L["Marcar entregada"], func = function() TT:Append("ba.reqstate", { rid = r.id, state = "DONE" }) end },
      { label = L["Rechazar"], func = function() TT:Append("ba.reqstate", { rid = r.id, state = "DENIED" }) end },
      r.note and r.note ~= "" and { label = "|cff9a8c80" .. r.note .. "|r" } or nil,
    })
  end
end

function Tab:ReqForm(itemId)
  UI:Form({ title = L["Pedir material del banco"], icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue", fields = {
    { key = "item", type = "text", full = true, label = L["Objeto (enlace con Mayús + clic, o id)"], value = itemId and tostring(itemId) or "" },
    { key = "qty", type = "number", label = L["Cantidad"], value = 1 },
    { key = "note", type = "text", label = L["Para qué"], value = "" },
  }, submit = L["Pedir"], onSubmit = function(v)
    local id = Util.ItemIdFrom(v.item)
    if not id then return false, L["No reconozco ese objeto."] end
    TT:Append("ba.req", { itemId = id, qty = math.max(1, tonumber(v.qty) or 1), note = v.note })
    return true
  end })
end

function Tab:DuesForm()
  UI:Form({ title = L["Apuntar cuota"], icon = "Interface\\Icons\\INV_Misc_Coin_02", fields = {
    { key = "name", type = "search", label = L["Alma"], value = "", candidates = (function()
        local out = {}; for _, m in ipairs(TT.RosterCache:List()) do out[#out + 1] = m.name end; return out end)() },
    { key = "gold", type = "number", label = L["Oro pagado"], value = 50 },
    { key = "note", type = "text", full = true, label = L["Nota"], value = "" },
  }, submit = L["Apuntar"], onSubmit = function(v)
    local n = Util.NormalizeName(v.name or "")
    if not n or not tonumber(v.gold) then return false, L["Revisa el nombre y el oro."] end
    TT:Append("ba.dues", { name = n, gold = tonumber(v.gold), week = BA:Week(), note = v.note })
    return true
  end })
end

function Tab:Refresh()
  if not self.panel then return end
  if Perm.IsOfficer() then self.bDues:Show() else self.bDues:Hide() end
  local v = BA:View()
  local totals = ns.BankTotals(v.tabs)
  local q = (self.search:GetText() or ""):lower()
  local rows = {}
  for id, n in pairs(totals) do
    local name, link = GetItemInfo(id)
    name = name or ("item:" .. id)
    if q == "" or name:lower():find(q, 1, true) then rows[#rows + 1] = { id = id, name = name, link = link, n = n } end
  end
  self.items:SetData(rows)
  local reqs = {}
  for _, r in pairs(v.reqs or {}) do if r.state ~= "DONE" or time() - r.t < 7 * 86400 then reqs[#reqs + 1] = r end end
  table.sort(reqs, function(a, b) return a.t > b.t end)
  self.reqs:SetData(reqs)
  local week, paid, gold = BA:Week(), 0, 0
  for _, d in pairs(v.dues or {}) do if d.weeks and d.weeks[week] then paid = paid + 1 end; gold = gold + (d.paid or 0) end
  local s = self.stats.stats
  s[1]:Set(v.money and money(v.money) or "-", v.moneyT and Kit.Ago(v.moneyT) or L["sin datos"])
  s[2]:Set(tostring(Util.Count(totals)), format(L["en %d pestañas"], Util.Count(v.tabs)))
  s[3]:Set(tostring(#BA:PendingReqs()), L["esperan a un oficial"])
  s[4]:Set(tostring(paid), format(L["almas al día · %d de oro en total"], gold))
end

UI:RegisterTab({ key = "erario", label = L["Erario"], badge = function() local n = Perm.IsOfficer() and #BA:PendingReqs() or 0; return n > 0 and n or nil end,
  build = function(p) Tab:Build(p) end, refresh = function() Tab:Refresh() end })
