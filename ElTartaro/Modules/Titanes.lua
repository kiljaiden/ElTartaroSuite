--[[ Modules/Titanes.lua — Titanes encadenados: el progreso de la hermandad contra cada jefe.
  Cada jefe (por tamaño y dificultad) es un Titán con 5 cadenas: se rompen al bajarle la vida a 80/60/40/20 % y la
  última al matarlo. El líder de banda publica cada intento (ti.attempt) al acabar el combate (Core/Encounters.lua).
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme = ns.Util, TT.Theme
local UI = TT.UI
local W, Kit = UI.W, UI.Kit

local T = {}
TT.Titanes = T
LibStub("AceEvent-3.0"):Embed(T)

function T:Titans() return TT:View("ti").titans or {} end
function T:Get(boss, size, heroic) return self:Titans()[ns.TitanKey(boss, size, heroic)] end

local function publish(info, kill)
  -- solo el líder publica (si no hay banda, quien lleva el grupo); así cada intento entra una vez
  if not (IsRaidLeader() or (GetNumRaidMembers() == 0 and IsPartyLeader())) then return end
  TT:Append("ti.attempt", { boss = info.bossKey, raid = info.raidKey, size = info.size, heroic = info.heroic or nil,
    hp = info.hp, kill = kill or nil, dur = info.dur, at = info.start })
  local t = T:Get(info.bossKey, info.size, info.heroic)
  if kill and t and t.kills == 1 then
    Kit.Say(format(L["¡%s cae por primera vez! Sus cadenas están rotas. Gloria al Tártaro."], info.name), "GUILD")
  elseif not kill then
    Kit.Say(format(L["Intento contra %s: %.1f %% de vida. Cadenas rotas: %d de %d."], info.name, info.hp, ns.ChainsBroken(t), #ns.TITAN_CHAINS))
  end
end
T:RegisterMessage("TT_BOSS_KILL", function(_, info) publish(info, true) end)
T:RegisterMessage("TT_BOSS_WIPE", function(_, info) publish(info, false) end)

------------------------------------------------------------------------ pestaña
local Tab = {}
local CARD_W, CARD_H = 250, 118

local function chainBar(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(12)
  f.links = {}
  for i = 1, #ns.TITAN_CHAINS do
    local l = Theme:Solid(f, "border", 1, "ARTWORK"); l:SetHeight(10)
    f.links[i] = l
  end
  f:SetScript("OnSizeChanged", function(self, w)
    local n = #self.links
    local lw = (w - (n - 1) * 4) / n
    for i, l in ipairs(self.links) do l:ClearAllPoints(); l:SetWidth(lw); l:SetPoint("LEFT", (i - 1) * (lw + 4), 0) end
  end)
  function f:Set(broken)
    for i, l in ipairs(self.links) do
      l:SetTexture(Theme.WHITE)
      if i <= broken then l:SetVertexColor(Theme:Color(i == #self.links and "harvest" or "soul")) else l:SetVertexColor(Theme:Color("border")) end
    end
  end
  return f
end

local function titanCard(parent)
  local c = CreateFrame("Frame", nil, parent)
  c:SetWidth(CARD_W); c:SetHeight(CARD_H)
  Theme:Card(c, "soul")
  c.name = Theme:Text(c, "subtitle", "text"); c.name:SetPoint("TOPLEFT", 12, -10); c.name:SetPoint("RIGHT", -12, 0)
  c.state = Theme:Text(c, "small", "textDim"); c.state:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -4); c.state:SetPoint("RIGHT", -12, 0)
  c.chains = chainBar(c); c.chains:SetPoint("TOPLEFT", c.state, "BOTTOMLEFT", 0, -10); c.chains:SetPoint("RIGHT", -12, 0)
  c.best = Theme:Text(c, "kpi", "text"); c.best:SetPoint("BOTTOMLEFT", 12, 10)
  c.pulls = Theme:Text(c, "small", "textDim"); c.pulls:SetPoint("BOTTOMRIGHT", -12, 14); c.pulls:SetJustifyH("RIGHT")
  c:EnableMouse(true)
  c:SetScript("OnEnter", function(self)
    local t = self.titan
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(self.name:GetText() or "", 1, 1, 1)
    if t then
      for i = #t.history, math.max(1, #t.history - 9), -1 do
        local hst = t.history[i]
        GameTooltip:AddDoubleLine(Util.ShortDate(hst.at), hst.kill and L["muerto"] or format("%.1f %%", hst.hp or 100),
          0.7, 0.65, 0.6, hst.kill and 0.4 or 0.9, hst.kill and 0.8 or 0.5, 0.3)
      end
    else
      GameTooltip:AddLine(L["Aún no lo hemos intentado."], 0.6, 0.55, 0.5)
    end
    GameTooltip:Show()
  end)
  c:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return c
end

function Tab:Build(panel)
  self.panel = panel
  self.raid, self.size, self.heroic = "ICC", 25, false
  local h = Kit.Header(panel, L["Titanes encadenados"], L["Cada jefe tiene cinco cadenas: se rompen al bajarle la vida a 80, 60, 40 y 20 %, y la última al matarlo."])
  local opts = {}
  for _, r in ipairs(ns.Data.Raids) do opts[#opts + 1] = { value = r.key, label = r.nameES or r.name } end
  self.raidSel = W.Cycle(h, opts, function(_, v) Tab.raid = v; Tab:Refresh() end, 250)
  self.raidSel:SetPoint("TOPRIGHT", -220, -4)
  self.sizeSel = W.Cycle(h, { { value = 25, label = "25" }, { value = 10, label = "10" } }, function(_, v) Tab.size = v; Tab:Refresh() end, 60)
  self.sizeSel:SetPoint("LEFT", self.raidSel, "RIGHT", 8, 0)
  self.hcSel = W.Cycle(h, { { value = false, label = L["Normal"] }, { value = true, label = L["Heroico"] } },
    function(_, v) Tab.heroic = v; Tab:Refresh() end, 130)
  self.hcSel:SetPoint("LEFT", self.sizeSel, "RIGHT", 8, 0)

  self.stats = Kit.Stats(panel, {
    { L["Titanes caídos"], "harvest", "Interface\\Icons\\Achievement_Boss_LichKing" },
    { L["Cadenas rotas"], "soul", "Interface\\Icons\\Spell_Shadow_ShadowWordDominate" },
    { L["Intentos"], "text", "Interface\\Icons\\Ability_Warrior_BattleShout" },
    { L["Siguiente Titán"], "gold", "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" },
  })
  self.stats:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.stats:SetPoint("RIGHT", panel, "RIGHT")
  self.scroll = W.Scroll(panel)
  self.scroll:SetPoint("TOPLEFT", self.stats, "BOTTOMLEFT", 0, -12); self.scroll:SetPoint("BOTTOMRIGHT")
  self.cards = {}
end

function Tab:Refresh()
  if not self.panel then return end
  local raid = ns.Data.RaidByKey[self.raid]
  if not raid then return end
  local bosses = {}
  for _, b in ipairs(raid.bosses) do if b.key ~= "trash" and b.key ~= "tribute" and #b.npcIds > 0 then bosses[#bosses + 1] = b end end
  local w = self.scroll:GetWidth() - 12
  local cols = math.max(1, math.floor((w + 10) / (CARD_W + 10)))
  local cw = (w - (cols - 1) * 10) / cols
  local down, chains, pulls, nextT = 0, 0, 0, nil
  for i, b in ipairs(bosses) do
    local c = self.cards[i] or titanCard(self.scroll.child)
    self.cards[i] = c
    local t = T:Get(b.key, self.size, self.heroic)
    c.titan = t
    local broken = ns.ChainsBroken(t)
    c.name:SetText(b.nameES or b.name)
    c.chains:Set(broken)
    if t and t.killed then
      down = down + 1
      c.state:SetText(Theme:Hex("harvest", format(L["Caído el %s"], date("%d/%m/%Y", t.firstKill))))
      c.best:SetText(Theme:Hex("harvest", format(L["%d muertes"], t.kills)))
      c:SetBackdropBorderColor(Theme:Color("harvest"))
    elseif t then
      c.state:SetText(Theme:Hex("soul", format(L["Encadenado · %d de %d cadenas rotas"], broken, #ns.TITAN_CHAINS)))
      c.best:SetText(format("%.1f %%", t.best or 100))
      c:SetBackdropBorderColor(Theme:Color("soul"))
      if not nextT then nextT = b end
    else
      c.state:SetText(Theme:Hex("textDim", L["Sin intentar"]))
      c.best:SetText(Theme:Hex("textDim", "100 %"))
      c:SetBackdropBorderColor(Theme:Color("border"))
      if not nextT then nextT = b end
    end
    c.pulls:SetText(format(L["%d intentos"], t and t.pulls or 0))
    chains, pulls = chains + broken, pulls + (t and t.pulls or 0)
    local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
    c:ClearAllPoints(); c:SetPoint("TOPLEFT", col * (cw + 10), -row * (CARD_H + 10)); c:SetWidth(cw); c:Show()
  end
  for i = #bosses + 1, #self.cards do self.cards[i]:Hide() end
  self.scroll.child:SetHeight(math.ceil(#bosses / cols) * (CARD_H + 10))
  self.scroll:UpdateRange()
  local s = self.stats.stats
  s[1]:Set(format("%d / %d", down, #bosses), (raid.nameES or raid.name) .. " " .. self.size .. (self.heroic and " H" or ""))
  s[2]:Set(format("%d / %d", chains, #bosses * #ns.TITAN_CHAINS), L["en esta banda"])
  s[3]:Set(tostring(pulls), L["pulls registrados"])
  s[4]:Set(nextT and (nextT.nameES or nextT.name) or L["Ninguno"], nextT and L["os espera encadenado"] or L["la banda está limpia"])
end

UI:RegisterTab({ key = "titanes", label = L["Titanes"], build = function(p) Tab:Build(p) end, refresh = function() Tab:Refresh() end })
