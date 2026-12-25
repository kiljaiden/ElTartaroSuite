--[[ Modules/Cerbero.lua — Cerbero, el guardián de la puerta: revisión antes del pull.
  · Sin addon: frasco (o elixires) y comida de cada alma de la banda (UnitBuff, nombres del propio cliente).
  · Con addon: cada alma revisa su equipo (encantamientos y gemas que faltan, durabilidad, nivel medio) y lo manda.
  Mensajes: CQ (pregunta, RAID) y CR (respuesta, RAID). Se lanza a mano, con /tartaro cerbero o al hacer un
  "¿Todos listos?" si eres líder.
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme = ns.Util, TT.Theme
local UI = TT.UI
local W, Kit = UI.W, UI.Kit
local Comm = TT.Comm

local C = { reports = {} }
TT.Cerbero = C
LibStub("AceEvent-3.0"):Embed(C)
LibStub("AceTimer-3.0"):Embed(C)

local ENCHANT_SLOTS = { 1, 3, 5, 7, 8, 9, 10, 15, 16 }
local SLOT_NAME = { [1] = "Cabeza", [3] = "Hombros", [5] = "Pecho", [6] = "Cintura", [7] = "Piernas", [8] = "Pies", [9] = "Muñecas",
  [10] = "Manos", [15] = "Espalda", [16] = "Arma", [17] = "Mano izq.", [2] = "Cuello", [11] = "Anillo", [12] = "Anillo",
  [13] = "Abalorio", [14] = "Abalorio", [18] = "A distancia" }

--- Revisa mi equipo: { ench = n, gems = n, dur = pct, ilvl = media, missing = { "Cabeza: encantamiento", ... } }
function C.ScanSelf()
  local out = { ench = 0, gems = 0, dur = 100, missing = {} }
  local total, count = 0, 0
  for slot = 1, 18 do
    local link = GetInventoryItemLink("player", slot)
    if link and slot ~= 4 then
      local _, _, _, ilvl, _, _, _, _, equipLoc = GetItemInfo(link)
      if ilvl then total, count = total + ilvl, count + 1 end
      local fields = { strsplit(":", link:match("item:([%-%d:]+)") or "") }
      local enchant = tonumber(fields[2] or 0) or 0
      local need = false
      for _, s in ipairs(ENCHANT_SLOTS) do if s == slot then need = true end end
      -- la mano izquierda solo se encanta si es arma o escudo
      if slot == 17 and (equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_WEAPONOFFHAND") then need = true end
      if need and enchant == 0 then
        out.ench = out.ench + 1
        out.missing[#out.missing + 1] = L[SLOT_NAME[slot] or "?"] .. ": " .. L["sin encantar"]
      end
      local stats = GetItemStats(link) or {}
      local sockets = 0
      for k, v in pairs(stats) do if k:find("EMPTY_SOCKET", 1, true) then sockets = sockets + v end end
      local gems = 0
      for i = 3, 5 do if (tonumber(fields[i] or 0) or 0) ~= 0 then gems = gems + 1 end end
      if gems < sockets then
        out.gems = out.gems + (sockets - gems)
        out.missing[#out.missing + 1] = L[SLOT_NAME[slot] or "?"] .. ": " .. format(L["%d huecos sin gema"], sockets - gems)
      end
      local cur, max = GetInventoryItemDurability(slot)
      if cur and max and max > 0 then out.dur = math.min(out.dur, math.floor(cur / max * 100)) end
    end
  end
  out.ilvl = count > 0 and math.floor(total / count) or 0
  return out
end

local foodName, flaskWords = nil, { "frasco", "flask" }
local function buffs(unit)
  foodName = foodName or GetSpellInfo(57399)
  local flask, elixirs, food = false, 0, false
  for i = 1, 40 do
    local name = UnitBuff(unit, i)
    if not name then break end
    local low = name:lower()
    if food == false and foodName and name == foodName then food = true end
    for _, w in ipairs(flaskWords) do if low:find(w, 1, true) then flask = true end end
    if low:find("elixir", 1, true) then elixirs = elixirs + 1 end
  end
  return flask or elixirs >= 2, food, elixirs
end

--- Revisión completa de la banda: rellena self.rows
function C:Start()
  self.started = time()
  self.reports = {}
  self.reports[TT:Me()] = C.ScanSelf()
  Comm:Send("CQ", { t = self.started }, "RAID", nil, "ALERT")
  self:ScheduleTimer(function() C:Collect(); TT:SendMessage("TT_CERBERO") end, 3)
  self:Collect()
  UI:Open("cerbero")
end

function C:Collect()
  local rows = {}
  for _, u in ipairs(TT.Encounters.GroupUnits()) do
    local name = Util.NormalizeName(UnitName(u))
    if name then
      local flask, food = buffs(u)
      local _, classFile = UnitClass(u)
      local r = self.reports[name]
      rows[#rows + 1] = { name = name, classFile = classFile, flask = flask, food = food, rep = r,
        online = UnitIsConnected(u), dead = UnitIsDeadOrGhost(u) }
    end
  end
  self.rows = rows
  TT:SendMessage("TT_CERBERO")
  return rows
end

--- Problemas de una fila (lista de textos cortos)
function C.Problems(r)
  local p = {}
  if not r.flask then p[#p + 1] = L["sin frasco"] end
  if not r.food then p[#p + 1] = L["sin comida"] end
  if r.rep then
    if r.rep.ench > 0 then p[#p + 1] = format(L["%d sin encantar"], r.rep.ench) end
    if r.rep.gems > 0 then p[#p + 1] = format(L["%d sin gema"], r.rep.gems) end
    if r.rep.dur < 30 then p[#p + 1] = format(L["durabilidad %d %%"], r.rep.dur) end
  end
  return p
end

function C:Announce()
  local bad = {}
  for _, r in ipairs(self.rows or {}) do
    local p = C.Problems(r)
    if #p > 0 then bad[#bad + 1] = r.name .. " (" .. table.concat(p, ", ") .. ")" end
  end
  if #bad == 0 then return Kit.Say(L["Cerbero os deja pasar: todos listos."]) end
  Kit.Say(format(L["Cerbero gruñe a %d almas:"], #bad))
  local line = ""
  for _, b in ipairs(bad) do
    if #line + #b > 230 then Kit.Say(line); line = "" end
    line = line == "" and b or (line .. "; " .. b)
  end
  if line ~= "" then Kit.Say(line) end
end

Comm:On("CQ", function(_, sender)
  Comm:Send("CR", C.ScanSelf(), "RAID", nil, "NORMAL")
  local _ = sender
end)
Comm:On("CR", function(d, sender)
  if type(d) == "table" and type(d.ench) == "number" then
    C.reports[sender] = { ench = d.ench, gems = d.gems or 0, dur = d.dur or 100, ilvl = d.ilvl or 0, missing = d.missing or {} }
    if C.rows then C:Collect() end
  end
end)

C:RegisterEvent("READY_CHECK", function()
  if TT.db.profile.cerbero.autoOnReady and (IsRaidLeader() or IsPartyLeader()) then C:Start() end
end)

------------------------------------------------------------------------ pestaña
local Tab = {}

local function yesno(v) return v and Theme:Hex("harvest", L["sí"]) or Theme:Hex("blood", L["no"]) end

function Tab:Build(panel)
  self.panel = panel
  local h = Kit.Header(panel, L["Cerbero"], L["El guardián de la puerta: frasco, comida, encantamientos, gemas y durabilidad de cada alma."])
  h:Add(L["Comprobar la banda"], "primary", 170, function() C:Start() end, "Interface\\Icons\\Ability_Hunter_Pet_Wolf")
  h:Add(L["Avisar en la banda"], "ghost", 150, function() C:Announce() end)
  self.auto = W.Check(h, L["Al hacer \"¿Todos listos?\""], function(_, v) TT.db.profile.cerbero.autoOnReady = v end)
  self.auto:SetPoint("RIGHT", h.buttons[2], "LEFT", -190, 0)

  self.mine = W.Card(panel, L["Tu equipo"], "gold", "Interface\\Icons\\INV_Chest_Plate16")
  self.mine:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12); self.mine:SetPoint("RIGHT", panel, "RIGHT"); self.mine:SetHeight(96)
  self.mine.stats = Kit.Stats(self.mine.body, {
    { L["Encantamientos"], "soul" }, { L["Gemas"], "soul" }, { L["Durabilidad"], "harvest" }, { L["Nivel medio"], "gold" } }, 52)
  self.mine.stats:SetPoint("TOPLEFT"); self.mine.stats:SetPoint("RIGHT", self.mine.body, "RIGHT", -300, 0)
  self.mine.list = Theme:Text(self.mine.body, "small", "textDim"); self.mine.list:SetPoint("TOPLEFT", self.mine.stats, "TOPRIGHT", 14, 0)
  self.mine.list:SetPoint("RIGHT", self.mine.body, "RIGHT"); self.mine.list:SetJustifyV("TOP"); self.mine.list:SetHeight(56)

  self.list = W.ListView(panel, {
    { key = "name", label = L["Alma"], weight = 1.3, get = function(r) return Theme:ClassHex(r.classFile, r.name) end, sort = function(r) return r.name end },
    { key = "flask", label = L["Frasco"], width = 70, align = "CENTER", get = function(r) return yesno(r.flask) end, sort = function(r) return r.flask and 1 or 0 end },
    { key = "food", label = L["Comida"], width = 70, align = "CENTER", get = function(r) return yesno(r.food) end, sort = function(r) return r.food and 1 or 0 end },
    { key = "ench", label = L["Encant."], width = 70, align = "CENTER", get = function(r)
        if not r.rep then return Theme:Hex("textDim", "?") end
        return r.rep.ench == 0 and Theme:Hex("harvest", "ok") or Theme:Hex("blood", "-" .. r.rep.ench) end },
    { key = "gems", label = L["Gemas"], width = 70, align = "CENTER", get = function(r)
        if not r.rep then return Theme:Hex("textDim", "?") end
        return r.rep.gems == 0 and Theme:Hex("harvest", "ok") or Theme:Hex("blood", "-" .. r.rep.gems) end },
    { key = "dur", label = L["Durab."], width = 70, align = "RIGHT", get = function(r)
        if not r.rep then return "" end
        return Theme:Hex(r.rep.dur < 30 and "blood" or (r.rep.dur < 60 and "warn" or "text"), r.rep.dur .. "%") end },
    { key = "ilvl", label = L["Nivel"], width = 60, align = "RIGHT", get = function(r) return r.rep and r.rep.ilvl or "" end,
      sort = function(r) return r.rep and r.rep.ilvl or 0 end },
    { key = "state", label = L["Veredicto"], weight = 1.6, get = function(r)
        local p = C.Problems(r)
        if not r.rep then p[#p + 1] = L["sin addon"] end
        return #p == 0 and Theme:Hex("harvest", L["puede pasar"]) or Theme:Hex("warn", table.concat(p, ", ")) end },
  }, 22)
  self.list:SetPoint("TOPLEFT", self.mine, "BOTTOMLEFT", 0, -12); self.list:SetPoint("BOTTOMRIGHT")
  self.list.empty:SetText(L["Pulsa \"Comprobar la banda\" (o haz un \"¿Todos listos?\" como líder)."])
  self.list.onRowEnter = function(r, row)
    if not (r.rep and #r.rep.missing > 0) then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT"); GameTooltip:AddLine(r.name, 1, 1, 1)
    for _, m in ipairs(r.rep.missing) do GameTooltip:AddLine(m, 0.9, 0.5, 0.3) end
    GameTooltip:Show()
  end
  C:RegisterMessage("TT_CERBERO", function() if Tab.panel and Tab.panel:IsVisible() then Tab:Refresh() end end)
end

function Tab:Refresh()
  if not self.panel then return end
  self.auto:SetValue(TT.db.profile.cerbero.autoOnReady)
  local me = C.ScanSelf()
  local s = self.mine.stats.stats
  s[1]:Set(me.ench == 0 and "OK" or ("-" .. me.ench), me.ench == 0 and L["todo encantado"] or L["faltan"])
  s[2]:Set(me.gems == 0 and "OK" or ("-" .. me.gems), me.gems == 0 and L["todo engarzado"] or L["huecos vacíos"])
  s[3]:Set(me.dur .. "%", L["la pieza más gastada"])
  s[4]:Set(tostring(me.ilvl), L["de tu equipo puesto"])
  self.mine.list:SetText(#me.missing > 0 and table.concat(me.missing, "\n") or Theme:Hex("harvest", L["Cerbero no ve nada que reprocharte."]))
  self.list:SetData(C.rows or {})
end

UI:RegisterTab({ key = "cerbero", label = L["Cerbero"], build = function(p) Tab:Build(p) end, refresh = function() Tab:Refresh() end })
