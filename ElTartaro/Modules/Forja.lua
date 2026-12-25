--[[ Modules/Forja.lua — La Forja de Hefesto: quién fabrica qué y los pedidos.
  · Al abrir una profesión se leen sus recetas (TRADE_SKILL_SHOW) y, si cambiaron, se publican (fg.recipes).
  · Buscador: escribe un objeto y salen los artesanos que lo saben hacer.
  · Pedidos (fg.order): a un artesano o abiertos; el artesano acepta y marca hecho (fg.ostate).
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme = ns.Util, TT.Theme
local UI = TT.UI
local W, Kit = UI.W, UI.Kit

local FG = {}
TT.Forja = FG
LibStub("AceEvent-3.0"):Embed(FG)
LibStub("AceBucket-3.0"):Embed(FG)

function FG:Crafters() return TT:View("fg").crafters or {} end
function FG:Orders()
  local out = {}
  for _, o in pairs(TT:View("fg").orders or {}) do out[#out + 1] = o end
  table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
  return out
end
function FG:MyOpenOrders()
  local n = 0
  for _, o in ipairs(self:Orders()) do
    if (o.state == "OPEN" or o.state == "ACCEPTED") and (o.crafter == TT:Me() or (not o.crafter and o.state == "OPEN" and self:CanCraft(o.item))) then n = n + 1 end
  end
  return n
end
function FG:CanCraft(item)
  local mine = self:Crafters()[TT:Me()]
  if not (mine and item) then return false end
  local q = tostring(item):lower()
  for _, data in pairs(mine) do for _, r in ipairs(data.list or {}) do if (r[2] or ""):lower() == q then return true end end end
  return false
end

--- Lee la profesión abierta y la publica si cambió
function FG:Scan()
  if not TT.ledger or not GetTradeSkillLine then return end
  local prof, rank, max = GetTradeSkillLine()
  if not prof or prof == "UNKNOWN" then return end
  if IsTradeSkillLinked and IsTradeSkillLinked() then return end   -- la de otro jugador, no la mía
  local list = {}
  for i = 1, GetNumTradeSkills() do
    local name, kind = GetTradeSkillInfo(i)
    if name and kind ~= "header" then
      local link = GetTradeSkillItemLink(i)
      local id = link and (tonumber(link:match("item:(%d+)")) or tonumber(link:match("enchant:(%d+)")))
      list[#list + 1] = { id or 0, name }
    end
  end
  if #list == 0 then return end
  local names = {}
  for _, r in ipairs(list) do names[#names + 1] = r[2] end
  local sig = Util.Hash(names) .. ":" .. tostring(rank)
  local seen = TT.db.char.recipesSig
  if seen[prof] == sig then return end
  seen[prof] = sig
  TT:Append("fg.recipes", { prof = prof, rank = rank, max = max, list = list })
  UI:Toast(format(L["La Forja apunta tus %d recetas de %s."], #list, prof), "gold", "Interface\\Icons\\Trade_BlackSmithing")
end
FG:RegisterBucketEvent({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE" }, 2, function() FG:Scan() end)

function FG:Order(item, crafter, note)
  return TT:Append("fg.order", { oid = TT:NewId(), item = item, crafter = crafter, note = note })
end
function FG:SetState(o, state) return TT:Append("fg.ostate", { oid = o.id, state = state }) end

------------------------------------------------------------------------ pestaña
local Tab = {}
local STATE = { OPEN = "Abierto", ACCEPTED = "En la forja", DONE = "Hecho", CANCELLED = "Cancelado" }
local STATE_COLOR = { OPEN = "soul", ACCEPTED = "warn", DONE = "harvest", CANCELLED = "textDim" }

function Tab:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["La Forja de Hefesto"], L["Abre tus profesiones una vez y la hermandad sabrá lo que fabricas. Busca un objeto y pide."])
  h:Add(L["Nuevo pedido"], "primary", 130, function() Tab:OrderForm() end, "Interface\\Icons\\Trade_BlackSmithing")
  self.search = W.EditBox(panel, 320, L["¿Qué buscas? (gema, encantamiento, frasco...)"]); self.search:SetHeight(28)
  self.search:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12)
  self.search.onChange = function() Tab:RefreshSearch() end
  self.count = Theme:Text(panel, "small", "textDim"); self.count:SetPoint("LEFT", self.search, "RIGHT", 12, 0)

  self.found = W.ListView(panel, {
    { key = "recipe", label = L["Receta"], weight = 2 },
    { key = "name", label = L["Artesano"], weight = 1, get = function(r)
        local on = TT.RosterCache:IsOnline(r.name)
        return Kit.Name(r.name) .. (on and Theme:Hex("harvest", " ·") or "") end },
    { key = "prof", label = L["Profesión"], width = 120 },
  }, 22)
  self.found:SetPoint("TOPLEFT", self.search, "BOTTOMLEFT", 0, -10); self.found:SetPoint("BOTTOMLEFT"); self.found:SetWidth(520)
  self.found.empty:SetText(L["Escribe arriba para buscar entre las recetas de la hermandad."])
  self.found.onRowClick = function(r, _, frame)
    W.Menu(frame, {
      { label = format(L["Pedírselo a %s"], r.name), func = function() Tab:OrderForm(r.recipe, r.name) end },
      { label = L["Susurrar"], func = function() ChatFrame_OpenChat("/w " .. r.name .. " ") end },
    })
  end

  self.orders = W.ListView(panel, {
    { key = "item", label = L["Pedido"], weight = 1.6 },
    { key = "by", label = L["Lo pide"], weight = 1, get = function(r) return Kit.Name(r.by) end },
    { key = "crafter", label = L["Artesano"], weight = 1, get = function(r) return r.crafter and Kit.Name(r.crafter) or Theme:Hex("textDim", L["cualquiera"]) end },
    { key = "state", label = L["Estado"], width = 96, get = function(r) return Theme:Hex(STATE_COLOR[r.state] or "text", L[STATE[r.state] or r.state]) end },
  }, 22)
  self.orders:SetPoint("TOPLEFT", self.found, "TOPRIGHT", 14, 0); self.orders:SetPoint("BOTTOMRIGHT")
  self.orders.empty:SetText(L["No hay pedidos en la Forja."])
  self.orders.onRowClick = function(o, _, frame) Tab:OrderMenu(o, frame) end
end

function Tab:OrderMenu(o, frame)
  local me, items = TT:Me(), {}
  if o.state == "OPEN" and (o.crafter == me or not o.crafter) then
    items[#items + 1] = { label = L["Aceptar el pedido"], func = function() FG:SetState(o, "ACCEPTED") end }
  end
  if (o.state == "ACCEPTED" or o.state == "OPEN") and (o.crafter == me or not o.crafter) then
    items[#items + 1] = { label = L["Marcar como hecho"], func = function()
      FG:SetState(o, "DONE")
      SendChatMessage(format(L["[Tártaro] Tu pedido de la Forja está listo: %s."], o.item or ""), "WHISPER", nil, o.by) end }
  end
  if o.by == me and o.state ~= "DONE" and o.state ~= "CANCELLED" then
    items[#items + 1] = { label = L["Cancelar mi pedido"], func = function() FG:SetState(o, "CANCELLED") end }
  end
  if o.note and o.note ~= "" then items[#items + 1] = { label = "|cff9a8c80" .. o.note .. "|r" } end
  if #items > 0 then W.Menu(frame, items) end
end

function Tab:OrderForm(item, crafter)
  UI:Form({ title = L["Nuevo pedido"], icon = "Interface\\Icons\\Trade_BlackSmithing", fields = {
    { key = "item", type = "text", full = true, label = L["Qué necesitas"], value = item or "" },
    { key = "crafter", type = "text", label = L["Artesano (vacío = cualquiera)"], value = crafter or "" },
    { key = "note", type = "multiline", label = L["Notas (materiales que pones, propina...)"], value = "", lines = 3 },
  }, submit = L["Pedir"], onSubmit = function(v)
    if Util.Trim(v.item or "") == "" then return false, L["Escribe qué necesitas."] end
    FG:Order(Util.Trim(v.item), Util.NormalizeName(v.crafter or ""), v.note)
    return true
  end })
end

function Tab:RefreshSearch()
  local q = self.search:GetText() or ""
  local rows = ns.FindCrafters(FG:Crafters(), q, 300)
  self.found:SetData(rows)
  local crafters = Util.Count(FG:Crafters())
  self.count:SetText(q ~= "" and format(L["%d resultados"], #rows) or format(L["%d artesanos con recetas publicadas"], crafters))
end

function Tab:Refresh()
  if not self.panel then return end
  self:RefreshSearch()
  local rows = {}
  for _, o in ipairs(FG:Orders()) do if o.state ~= "CANCELLED" and not (o.state == "DONE" and time() - (o.tState or o.t) > 14 * 86400) then rows[#rows + 1] = o end end
  self.orders:SetData(rows)
end

UI:RegisterTab({ key = "forja", label = L["Forja"], badge = function() local n = FG:MyOpenOrders(); return n > 0 and n or nil end,
  build = function(p) Tab:Build(p) end, refresh = function() Tab:Refresh() end })
