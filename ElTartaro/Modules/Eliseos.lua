--[[ Modules/Eliseos.lua — Campos Elíseos: el salón de la fama.
  Se llena solo con las primeras muertes de cada Titán (Titanes) y los legendarios forjados (Legendarios), y los
  oficiales añaden gestas a mano (fm.add): el héroe del mes, una hazaña, un logro de hermandad.
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme, Perm = ns.Util, TT.Theme, ns.Permissions
local UI = TT.UI
local W, Kit = UI.W, UI.Kit

local EL = {}
TT.Eliseos = EL

EL.CATS = { kill = "Primera muerte", legend = "Legendario", hero = "Héroe del mes", deed = "Gesta" }
EL.CAT_ICON = { kill = "Interface\\Icons\\Achievement_Boss_LichKing", legend = "Interface\\Icons\\INV_Axe_113",
  hero = "Interface\\Icons\\Achievement_Reputation_01", deed = "Interface\\Icons\\Achievement_Quests_Completed_08" }

--- Todas las entradas del salón, de la más nueva a la más vieja
function EL:Entries()
  local out = {}
  for _, f in pairs(TT:View("fm").fame or {}) do out[#out + 1] = f end
  for _, t in pairs(TT:View("ti").titans or {}) do
    if t.killed then
      local r = ns.Data.RaidByKey[t.raid or ""]
      local bname = t.boss
      for _, b in ipairs(r and r.bosses or {}) do if b.key == t.boss then bname = b.nameES or b.name end end
      out[#out + 1] = { auto = true, cat = "kill", title = format("%s %d%s", bname, t.size or 25, t.heroic and " H" or ""),
        desc = format(L["Primera muerte de la hermandad en %s."], r and (r.nameES or r.name) or "?"), at = t.firstKill }
    end
  end
  local gd = TT:View("gd")
  for _, l in pairs(gd.legends or {}) do
    if l.status == "DONE" then
      out[#out + 1] = { auto = true, cat = "legend", title = l.kind == "VALANYR" and L["Val'anyr, Martillo de los Reyes Antiguos"] or L["Agonía de Sombras"],
        names = { l.player }, desc = format(L["Forjado por %s."], tostring(l.player)), at = l.doneAt or l.t }
    end
  end
  table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
  return out
end

local Tab = {}
local CARD_H = 84

function Tab:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["Campos Elíseos"], L["Donde descansan las glorias del Tártaro: primeras muertes, legendarios, héroes y gestas."])
  self.bAdd = h:Add(L["Añadir gesta"], "primary", 130, function() Tab:Form() end, "Interface\\Icons\\Achievement_Quests_Completed_08")
  self.filter = W.Segments(panel, {
    { key = "all", label = L["Todo"], width = 90 }, { key = "kill", label = L["Primeras muertes"], width = 150 },
    { key = "legend", label = L["Legendarios"], width = 120 }, { key = "hero", label = L["Héroes"], width = 100 },
    { key = "deed", label = L["Gestas"], width = 100 } }, function(k) Tab.cat = k; Tab:Refresh() end)
  self.filter:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -10)
  self.cat = "all"
  self.scroll = W.Scroll(panel)
  self.scroll:SetPoint("TOPLEFT", self.filter, "BOTTOMLEFT", 0, -12); self.scroll:SetPoint("BOTTOMRIGHT")
  self.cards = {}
  self.empty = Kit.Empty(panel, L["El salón aún está vacío. Derribad un Titán."])
end

local function card(parent)
  local c = CreateFrame("Frame", nil, parent)
  c:SetHeight(CARD_H - 8)
  Theme:Card(c, "gold")
  c.glow = Theme:Gradient(c, "HORIZONTAL", "gold", 0.12, "card", 0, "BORDER"); c.glow:SetPoint("TOPLEFT", 1, -1); c.glow:SetPoint("BOTTOMLEFT", 1, 1); c.glow:SetWidth(240)
  c.icon = UI.FramedIcon(c, 54); c.icon:SetPoint("LEFT", 12, 0); c.icon:SetBackdropBorderColor(Theme:Color("gold"))
  c.cat = Theme:Text(c, "tiny", "gold"); c.cat:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 14, -2)
  c.title = Theme:Text(c, "title", "text"); c.title:SetPoint("TOPLEFT", c.cat, "BOTTOMLEFT", 0, -2); c.title:SetPoint("RIGHT", -160, 0)
  c.desc = Theme:Text(c, "small", "textDim"); c.desc:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -3); c.desc:SetPoint("RIGHT", -160, 0)
  c.date = Theme:Text(c, "subtitle", "gold"); c.date:SetPoint("RIGHT", -16, 0); c.date:SetJustifyH("RIGHT")
  c:EnableMouse(true)
  c:SetScript("OnMouseUp", function(self, button)
    local f = self.fame
    if button == "RightButton" and f and not f.auto and Perm.IsOfficer() then
      W.Menu(self, { { label = L["Borrar del salón"], func = function()
        UI:Confirm(L["¿Borrar esta entrada del salón de la fama?"], function() TT:Append("fm.remove", { fid = f.id }) end) end } })
    end
  end)
  return c
end

function Tab:Form()
  local cats, order = {}, { "hero", "deed" }
  for _, k in ipairs(order) do cats[k] = L[EL.CATS[k]] end
  UI:Form({ title = L["Añadir gesta"], icon = "Interface\\Icons\\Achievement_Quests_Completed_08", fields = {
    { key = "cat", type = "select", label = L["Tipo"], values = cats, order = order, value = "hero" },
    { key = "title", type = "text", label = L["Título"], value = "" },
    { key = "names", type = "text", full = true, label = L["Almas (separadas por comas)"], value = "" },
    { key = "desc", type = "multiline", label = L["Qué hicieron"], value = "", lines = 3 },
  }, submit = L["Guardar"], onSubmit = function(v)
    if Util.Trim(v.title or "") == "" then return false, L["Escribe un título."] end
    local names = {}
    for _, n in ipairs(Util.SplitList(v.names)) do names[#names + 1] = Util.NormalizeName(n) end
    TT:Append("fm.add", { fid = TT:NewId(), cat = v.cat, title = Util.Trim(v.title), names = names, desc = v.desc })
    return true
  end })
end

function Tab:Refresh()
  if not self.panel then return end
  if Perm.IsOfficer() then self.bAdd:Show() else self.bAdd:Hide() end
  if self.filter.current ~= self.cat then self.filter:Select(self.cat) return end
  local list = {}
  for _, e in ipairs(EL:Entries()) do if self.cat == "all" or e.cat == self.cat then list[#list + 1] = e end end
  for i, e in ipairs(list) do
    local c = self.cards[i] or card(self.scroll.child)
    self.cards[i] = c
    c.fame = e
    c.icon:SetTexture(e.icon or EL.CAT_ICON[e.cat] or EL.CAT_ICON.deed)
    c.cat:SetText(L[EL.CATS[e.cat] or "Gesta"]:upper())
    c.title:SetText(e.title or "")
    local who = e.names and #e.names > 0 and (table.concat(e.names, ", ") .. " · ") or ""
    c.desc:SetText(who .. (e.desc or ""))
    c.date:SetText(e.at and date("%d/%m/%Y", e.at) or "")
    c:ClearAllPoints(); c:SetPoint("TOPLEFT", 0, -(i - 1) * CARD_H); c:SetPoint("RIGHT", self.scroll.child, "RIGHT"); c:Show()
  end
  for i = #list + 1, #self.cards do self.cards[i]:Hide() end
  self.scroll.child:SetHeight(#list * CARD_H)
  self.scroll:UpdateRange()
  if #list == 0 then self.empty:Show() else self.empty:Hide() end
end

UI:RegisterTab({ key = "fama", label = L["Salón de la fama"], build = function(p) Tab:Build(p) end, refresh = function() Tab:Refresh() end })
