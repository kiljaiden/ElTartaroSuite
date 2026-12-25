--[[ Modules/Purgatorio.lua — El Purgatorio: los aspirantes a prueba.
  Un oficial apunta al aspirante (pg.add). Va a sus bandas de prueba (se cuentan con las listas de Las Cadenas) y los
  veteranos votan (pg.vote). Al final un oficial decide (pg.decide: ACCEPTED / REJECTED / EXTENDED).
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme, Perm = ns.Util, TT.Theme, ns.Permissions
local UI = TT.UI
local W, Kit = UI.W, UI.Kit

local PG = {}
TT.Purgatorio = PG

PG.STATE = { TRIAL = "A prueba", ACCEPTED = "Aceptado", REJECTED = "Rechazado", EXTENDED = "Prueba ampliada" }
PG.STATE_COLOR = { TRIAL = "soul", ACCEPTED = "harvest", REJECTED = "blood", EXTENDED = "warn" }

function PG:List()
  local out = {}
  for _, a in pairs(TT:View("pg").aspirants or {}) do out[#out + 1] = a end
  table.sort(out, function(a, b) return (a.since or 0) > (b.since or 0) end)
  return out
end
function PG:Votes(pid) return TT:View("pg").votes[pid] or {} end
function PG:Raids(a) return ns.TrialRaids(a.name, a.since, TT:View("ca").rolls) end
function PG:Pending()
  local n = 0
  for _, a in ipairs(self:List()) do
    if (a.state == "TRIAL" or a.state == "EXTENDED") and not self:Votes(a.id)[TT:Me()] then n = n + 1 end
  end
  return n
end

local Tab = {}

function Tab:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["El Purgatorio"], L["Los aspirantes hacen sus bandas de prueba y los veteranos votan. Un oficial decide."])
  self.bAdd = h:Add(L["Nuevo aspirante"], "primary", 150, function() Tab:Form() end, "Interface\\Icons\\Spell_Holy_Resurrection")
  self.list = W.ListView(panel, {
    { key = "name", label = L["Aspirante"], weight = 1.2, get = function(r) return Kit.Name(r.name) end, sort = function(r) return r.name end },
    { key = "spec", label = L["Clase / spec"], weight = 1, get = function(r) return (r.class or "") .. " " .. (r.spec or "") end },
    { key = "since", label = L["Desde"], width = 80, get = function(r) return date("%d/%m", r.since or 0) end, sort = function(r) return r.since end },
    { key = "raids", label = L["Bandas"], width = 70, align = "CENTER", get = function(r)
        local need = TT:Config().pg.trialRaids
        local n = PG:Raids(r)
        return Theme:Hex(n >= need and "harvest" or "text", format("%d / %d", n, need)) end, sort = function(r) return PG:Raids(r) end },
    { key = "votes", label = L["A favor / en contra"], width = 130, align = "CENTER", get = function(r)
        local y, n = ns.VoteTally(PG:Votes(r.id))
        return Theme:Hex("harvest", y) .. " / " .. Theme:Hex("blood", n) end },
    { key = "me", label = L["Tu voto"], width = 80, align = "CENTER", get = function(r)
        local v = PG:Votes(r.id)[TT:Me()]
        if not v then return Theme:Hex("textDim", "-") end
        return v.vote == "yes" and Theme:Hex("harvest", L["a favor"]) or Theme:Hex("blood", L["en contra"]) end },
    { key = "state", label = L["Estado"], width = 120, get = function(r) return Theme:Hex(PG.STATE_COLOR[r.state] or "text", L[PG.STATE[r.state] or r.state]) end },
  }, 24)
  self.list:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMRIGHT", 0, 150)
  self.list.empty:SetText(L["El Purgatorio está vacío. Un oficial apunta a cada aspirante nuevo."])
  self.list.onRowClick = function(r, _, frame) Tab.sel = r.id; Tab:RefreshVotes(); Tab:Menu(r, frame) end

  self.votes = W.ListView(panel, {
    { key = "name", label = L["Veterano"], weight = 1, get = function(r) return Kit.Name(r.name) end },
    { key = "vote", label = L["Voto"], width = 100, get = function(r) return r.vote == "yes" and Theme:Hex("harvest", L["a favor"]) or Theme:Hex("blood", L["en contra"]) end },
    { key = "note", label = L["Por qué"], weight = 3 },
  }, 20)
  self.votes:SetPoint("TOPLEFT", self.list, "BOTTOMLEFT", 0, -10); self.votes:SetPoint("BOTTOMRIGHT")
  self.votes.empty:SetText(L["Elige un aspirante para ver los votos."])
end

function Tab:Menu(a, frame)
  local items = {
    { label = L["Votar a favor"], func = function() Tab:VoteForm(a, "yes") end },
    { label = L["Votar en contra"], func = function() Tab:VoteForm(a, "no") end },
  }
  if Perm.IsOfficer() then
    items[#items + 1] = { label = "|cff6fba62" .. L["Aceptar en la hermandad"] .. "|r", func = function()
      TT:Append("pg.decide", { pid = a.id, state = "ACCEPTED" })
      SendChatMessage(format(L["[Tártaro] %s sale del Purgatorio: bienvenido al Tártaro."], a.name), "GUILD") end }
    items[#items + 1] = { label = L["Ampliar la prueba"], func = function() TT:Append("pg.decide", { pid = a.id, state = "EXTENDED" }) end }
    items[#items + 1] = { label = "|cffc8343a" .. L["Rechazar"] .. "|r", func = function()
      UI:Prompt(L["Motivo (opcional):"], "", function(t) TT:Append("pg.decide", { pid = a.id, state = "REJECTED", reason = t }) end) end }
    items[#items + 1] = { label = L["Editar"], func = function() Tab:Form(a) end }
    items[#items + 1] = { label = L["Borrar"], func = function()
      UI:Confirm(format(L["¿Borrar a %s del Purgatorio?"], a.name), function() TT:Append("pg.remove", { pid = a.id }) end) end }
  end
  if a.note and a.note ~= "" then items[#items + 1] = { label = "|cff9a8c80" .. a.note .. "|r" } end
  W.Menu(frame, items)
end

function Tab:VoteForm(a, vote)
  UI:Prompt(format(vote == "yes" and L["¿Por qué %s debe quedarse? (opcional)"] or L["¿Por qué %s no debe quedarse? (opcional)"], a.name), "",
    function(t) TT:Append("pg.vote", { pid = a.id, vote = vote, note = t }) end)
end

function Tab:Form(a)
  a = a or {}
  UI:Form({ title = a.id and L["Editar aspirante"] or L["Nuevo aspirante"], icon = "Interface\\Icons\\Spell_Holy_Resurrection", fields = {
    { key = "name", type = "text", label = L["Nombre"], value = a.name or "" },
    { key = "class", type = "text", label = L["Clase"], value = a.class or "" },
    { key = "spec", type = "text", label = L["Spec / rol"], value = a.spec or "" },
    { key = "note", type = "multiline", label = L["Notas (de dónde viene, quién lo trae...)"], value = a.note or "", lines = 3 },
  }, submit = L["Guardar"], onSubmit = function(v)
    local n = Util.NormalizeName(v.name or "")
    if not n then return false, L["Escribe el nombre."] end
    local m = TT.RosterCache:Get(n)
    TT:Append("pg.add", { pid = a.id or TT:NewId(), name = n, class = v.class ~= "" and v.class or (m and m.class), spec = v.spec, note = v.note })
    return true
  end })
end

function Tab:RefreshVotes()
  local rows = {}
  if self.sel then for name, v in pairs(PG:Votes(self.sel)) do rows[#rows + 1] = { name = name, vote = v.vote, note = v.note } end end
  self.votes:SetData(rows)
end

function Tab:Refresh()
  if not self.panel then return end
  if Perm.IsOfficer() then self.bAdd:Show() else self.bAdd:Hide() end
  self.list:SetData(PG:List())
  self:RefreshVotes()
end

UI:RegisterTab({ key = "purgatorio", label = L["Purgatorio"], badge = function() local n = PG:Pending(); return n > 0 and n or nil end,
  build = function(p) Tab:Build(p) end, refresh = function() Tab:Refresh() end })
