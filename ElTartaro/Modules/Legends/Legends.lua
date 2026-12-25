--[[ Modules/Guild/Legends.lua — Salón de las Leyendas (2.6).
  · Postulaciones para fragmentar Agonía de Sombras o Val'anyr: el segador se postula, el consejo vota, un oficial
    aprueba o rechaza.
  · Rastreo automático: el cliente de cada segador que fragmenta (o que se ha postulado) lee sus misiones de la cadena,
    las infusiones y los fragmentos de las bolsas y del banco, y lo publica (gd.legendprog). Así se sabe en qué etapa
    va y cuántos fragmentos lleva sin que nadie lo apunte a mano.
  · Salón de la fama con los legendarios forjados.
  La pestaña forma un grupo con Logros y Mentorías (UI/MainFrame.lua, AREAS).
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Theme, Perm = ns.Util, TT.Theme, ns.Permissions
local UI = TT.UI
local W = UI.W

local LG = TT:NewModule("Legends", "AceEvent-3.0", "AceBucket-3.0", "AceTimer-3.0")
local Tab = {}

LG.KINDS = {
  SHADOWMOURNE = { goal = 50, icon = "Interface\\Icons\\INV_Axe_113", fragIcon = "Interface\\Icons\\INV_Misc_Gem_Diamond_02" },
  VALANYR = { goal = 30, icon = "Interface\\Icons\\INV_Mace_99", fragIcon = "Interface\\Icons\\INV_Ingot_Titansteel_Red" },
}
LG.ORDER = { "SHADOWMOURNE", "VALANYR" }
local INFUSIONS = {
  { key = "unholy", icon = "Interface\\Icons\\Spell_Shadow_UnholyStrength" },
  { key = "blood", icon = "Interface\\Icons\\Spell_Deathknight_BloodPresence" },
  { key = "frost", icon = "Interface\\Icons\\Spell_Frost_FrostShock" },
}

function LG:KindLabel(k)
  return ({ SHADOWMOURNE = L["Shadowmourne"], VALANYR = L["Val'anyr, Hammer of Ancient Kings"] })[k] or k
end
function LG:StatusLabel(s)
  return ({ REQUEST = L["Requested"], ACTIVE = L["In progress"], DONE = L["Completed"], PAUSED = L["Paused"],
    PENDING = L["Pending"], DENIED = L["Denied"], WITHDRAWN = L["Withdrawn"], APPROVED = L["Approved"] })[s] or s
end
--- Nombre visible de una etapa ("Un festín de almas")
function LG:StageLabel(kind, key)
  if key == "done" then return L["Chain completed"] end
  local s = ns.LegendStep(kind, key)
  return s and L[s.name] or tostring(key or "?")
end

function LG:View() return TT.ledger and TT.ledger:View("gd") end

function LG:Legends(status)
  local out = {}
  for _, l in pairs(self:View() and self:View().legends or {}) do
    if not status or l.status == status then out[#out + 1] = l end
  end
  table.sort(out, function(a, b) return (a.created or 0) < (b.created or 0) end)
  return out
end

function LG:Votes(id) return Util.Count(self:View() and self:View().legendVotes[id]) end
function LG:MyVote(id) local v = self:View() and self:View().legendVotes[id]; return v and v[TT:Me()] end

function LG:PendingRequests(kind)
  local out = {}
  for _, r in pairs(self:View() and self:View().legendReqs or {}) do
    if r.state == "PENDING" and (not kind or r.kind == kind) then out[#out + 1] = r end
  end
  table.sort(out, function(a, b)
    local va, vb = LG:Votes(a.id), LG:Votes(b.id)
    if va ~= vb then return va > vb end
    return a.t < b.t
  end)
  return out
end

function LG:MyRequest(kind)
  for _, r in ipairs(self:PendingRequests(kind)) do if r.name == TT:Me() then return r end end
end

--- Progreso automático publicado por un segador (o nil)
function LG:AutoProgress(player, kind)
  local p = self:View() and self:View().legendProg[player or ""]
  return p and p[kind]
end

--- Legendario activo (o en pausa) de un segador
function LG:ActiveOf(player, kind)
  for _, l in ipairs(self:Legends()) do
    if l.player == player and l.kind == kind and (l.status == "ACTIVE" or l.status == "PAUSED") then return l end
  end
end

-- Escritura --------------------------------------------------------------------------------

function LG:Request(kind, note)
  local prof = TT.db.char.profile
  return TT:Append("gd.legendreq", { kind = kind, note = note, spec = prof.spec })
end
function LG:Withdraw(r) return TT:Append("gd.legendreq", { withdraw = r.id }) end
function LG:Deny(r, reason)
  if not Perm.IsOfficer() then return end
  return TT:Append("gd.legendreqstate", { rid = r.id, state = "DENIED", reason = reason })
end

function LG:Approve(req)
  if not Perm.IsOfficer() then return end
  return TT:Append("gd.legend", { lid = TT:NewId(), kind = req.kind, player = req.name, stage = L["Fragments"], cur = 0,
    goal = LG.KINDS[req.kind].goal, status = "ACTIVE", reqId = req.id })
end

function LG:Update(l, fields)
  if not Perm.IsOfficer() then return end
  fields.lid = l.id
  return TT:Append("gd.legend", fields)
end

--- Officer: add a legendary by hand (for example one forged before the addon) or overwrite every field of one.
function LG:SaveManual(def)
  if not Perm.IsOfficer() then return end
  return TT:Append("gd.legend", { lid = def.lid or TT:NewId(), kind = def.kind, player = def.player, stage = def.stage,
    cur = def.cur or 0, goal = def.goal or (LG.KINDS[def.kind] and LG.KINDS[def.kind].goal) or 0, status = def.status or "ACTIVE",
    note = def.note, doneAt = def.doneAt, manual = def.lid == nil or nil })
end

function LG:Remove(l)
  if not Perm.IsOfficer() then return end
  return TT:Append("gd.legend", { lid = l.id, remove = true })
end

function LG:Vote(id, on) return TT:Append("gd.legendvote", { lid = id, on = on }) end

function LG:MarkForged(l)
  LG:Update(l, { status = "DONE" })
  SendChatMessage(format(L["[El Tártaro] %s has forged %s! Glory to the Reapers."], tostring(l.player), LG:KindLabel(l.kind)), "GUILD")
end

-- Rastreo automático (cliente propio) ------------------------------------------------------

local WATCH = ns.LegendQuestIds()

function LG:OnInitialize()
  self:RegisterMessage("TT_GUILD_READY", "OnGuildReady")
end

function LG:OnGuildReady()
  TT.db.char.legendDone = TT.db.char.legendDone or {}
  self:RegisterBucketEvent({ "QUEST_LOG_UPDATE", "BAG_UPDATE", "BANKFRAME_CLOSED" }, 3, "Scan")
  self:RegisterEvent("QUEST_QUERY_COMPLETE")
  -- las misiones entregadas se piden al servidor una vez (la respuesta es asíncrona y con límite de frecuencia)
  self:ScheduleTimer(function() if QueryQuestsCompleted then QueryQuestsCompleted() end end, 12)
  self:ScheduleTimer("Scan", 15)
end

function LG:QUEST_QUERY_COMPLETE()
  if not GetQuestsCompleted then return end
  local all = {}
  GetQuestsCompleted(all)
  local mine = TT.db.char.legendDone
  for q in pairs(WATCH) do if all[q] then mine[q] = true end end
  self:Scan()
end

--- Lee el registro de misiones: { [questId] = { cur, goal, complete } } (solo las de los legendarios)
function LG:ReadQuestLog()
  local out = {}
  for i = 1, (GetNumQuestLogEntries() or 0) do
    local _, _, _, _, isHeader, _, isComplete, _, questId = GetQuestLogTitle(i)
    if not isHeader and questId and WATCH[questId] then
      local e = { complete = isComplete == 1 }
      for j = 1, (GetNumQuestLeaderBoards(i) or 0) do
        local text = GetQuestLogLeaderBoard(j, i)
        local a, b = ns.ParseObjective(text)
        if a and b and b > 1 then e.cur, e.goal = a, b end
      end
      out[questId] = e
    end
  end
  return out
end

function LG:Scan()
  if not TT.guild then return end
  local done = TT.db.char.legendDone or {}
  local log = self:ReadQuestLog()
  -- una misión completa que deja el registro se ha entregado
  for q, e in pairs(self.lastLog or {}) do if e.complete and not log[q] then done[q] = true end end
  self.lastLog = log
  local items = {}
  for _, c in pairs(ns.LEGEND_CHAINS) do items[c.item] = GetItemCount(c.item, true) or 0 end
  self.mine = self.mine or {}
  for _, kind in ipairs(LG.ORDER) do
    local p = ns.LegendProgress(kind, { done = done, log = log, items = items })
    self.mine[kind] = p
    -- solo se publica si fragmenta o se ha postulado, y si cambió
    local me = TT:Me()
    if p and (self:ActiveOf(me, kind) or self:MyRequest(kind)) then
      local sig = ns.LegendSignature(p)
      local pub = TT.db.char.legendSig or {}
      TT.db.char.legendSig = pub
      if pub[kind] ~= sig then
        pub[kind] = sig
        TT:Append("gd.legendprog", { kind = kind, step = p.step, steps = p.steps, stage = p.stage, cur = p.cur, goal = p.goal,
          frags = p.frags, fgoal = p.fgoal, inf = p.inf, ready = p.ready, done = p.done })
      end
    end
  end
end

--- Progreso a mostrar de un legendario: el automático si es más nuevo que lo apuntado a mano.
-- Devuelve { stage, cur, goal, frags, fgoal, inf, step, steps, done, ready, t, auto }
function LG:Progress(l)
  local a = self:AutoProgress(l.player, l.kind)
  if a and (a.t or 0) >= (l.t or 0) - 60 then
    local out = {}
    for k, v in pairs(a) do out[k] = v end
    out.auto = true
    return out
  end
  return { stage = nil, stageText = l.stage, cur = l.cur, goal = l.goal, frags = l.cur, fgoal = l.goal, inf = {}, t = l.t }
end

-- Tab -------------------------------------------------------------------------------------

local function stepDots(parent, n)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(8)
  f.dots = {}
  for i = 1, n do
    local d = Theme:Solid(f, "border", 1, "ARTWORK"); d:SetHeight(6)
    f.dots[i] = d
  end
  f:SetScript("OnSizeChanged", function(self)
    local w = self:GetWidth()
    local dw = (w - (n - 1) * 3) / n
    for i, d in ipairs(self.dots) do d:ClearAllPoints(); d:SetWidth(math.max(2, dw)); d:SetPoint("LEFT", (i - 1) * (dw + 3), 0) end
  end)
  function f:Set(step, steps, done)
    for i, d in ipairs(self.dots) do
      local key = (done or i < step) and "harvest" or (i == step and "gold" or "border")
      d:SetTexture(Theme.WHITE); d:SetVertexColor(Theme:Color(key))
      d:SetAlpha(i <= (steps or n) and 1 or 0)
    end
  end
  return f
end

function Tab:BuildCard(panel, kind)
  local def = LG.KINDS[kind]
  local chain = ns.LEGEND_CHAINS[kind]
  local c = CreateFrame("Button", nil, panel)
  Theme:Card(c, kind == "SHADOWMOURNE" and "violet" or "gold")
  c.glow = Theme:Gradient(c, "HORIZONTAL", kind == "SHADOWMOURNE" and "violet" or "gold", 0.16, "card", 0, "BORDER"); c.glow:SetAllPoints()
  c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetWidth(56); c.icon:SetHeight(56); c.icon:SetPoint("TOPLEFT", 14, -14)
  c.icon:SetTexture(def.icon); c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  c.ring = Theme:Solid(c, kind == "SHADOWMOURNE" and "violet" or "gold", 1, "OVERLAY"); c.ring:SetHeight(2)
  c.ring:SetPoint("TOPLEFT", c.icon, "BOTTOMLEFT", 0, -3); c.ring:SetPoint("TOPRIGHT", c.icon, "BOTTOMRIGHT", 0, -3)
  c.cap = Theme:Text(c, "tiny", kind == "SHADOWMOURNE" and "violet" or "gold"); c.cap:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 14, 0)
  c.cap:SetText(L["LEGENDARY"])
  c.title = Theme:Text(c, "subtitle", "text"); c.title:SetPoint("TOPLEFT", c.cap, "BOTTOMLEFT", 0, -2); c.title:SetPoint("RIGHT", -150, 0)
  c.title:SetText(LG:KindLabel(kind))
  c.who = Theme:Text(c, "body", "textDim"); c.who:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -4); c.who:SetPoint("RIGHT", -14, 0)
  c.action = W.Button(c, L["Apply"], "primary", 130, 24); c.action:SetPoint("TOPRIGHT", -12, -12)
  -- etapa
  c.stage = Theme:Text(c, "small", "text"); c.stage:SetPoint("TOPLEFT", c.icon, "BOTTOMLEFT", 0, -14); c.stage:SetPoint("RIGHT", -14, 0)
  c.dots = stepDots(c, #chain.steps); c.dots:SetPoint("TOPLEFT", c.stage, "BOTTOMLEFT", 0, -6); c.dots:SetPoint("RIGHT", -14, 0)
  -- fragmentos
  c.fragIcon = c:CreateTexture(nil, "ARTWORK"); c.fragIcon:SetWidth(18); c.fragIcon:SetHeight(18)
  c.fragIcon:SetPoint("TOPLEFT", c.dots, "BOTTOMLEFT", 0, -10); c.fragIcon:SetTexture(def.fragIcon); c.fragIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  c.frag = W.ProgressBar(c, kind == "SHADOWMOURNE" and "violet" or "gold", 18)
  c.frag:SetPoint("LEFT", c.fragIcon, "RIGHT", 8, 0); c.frag:SetPoint("RIGHT", -14, 0)
  -- infusiones (solo Agonía de Sombras) y la etapa con contador (almas)
  c.inf = {}
  if kind == "SHADOWMOURNE" then
    for i, inf in ipairs(INFUSIONS) do
      local t = c:CreateTexture(nil, "ARTWORK"); t:SetWidth(20); t:SetHeight(20); t:SetTexture(inf.icon)
      t:SetTexCoord(0.08, 0.92, 0.08, 0.92); t:SetPoint("TOPLEFT", c.fragIcon, "BOTTOMLEFT", (i - 1) * 24, -10)
      local ok = c:CreateTexture(nil, "OVERLAY"); ok:SetWidth(12); ok:SetHeight(12); ok:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 3, -3)
      ok:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
      c.inf[i] = { tex = t, ok = ok, key = inf.key }
    end
  end
  c.extra = Theme:Text(c, "small", "textDim")
  c.extra:SetPoint("TOPLEFT", c.fragIcon, "BOTTOMLEFT", kind == "SHADOWMOURNE" and 80 or 0, -13); c.extra:SetPoint("RIGHT", -14, 0)
  c.kind = kind
  c:RegisterForClicks("RightButtonUp")
  c:SetScript("OnClick", function(self) if self.legend then Tab:Actions(self.legend, self) end end)
  c:SetScript("OnEnter", function(self) Tab:CardTooltip(self) end)
  c:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return c
end

function Tab:Build(panel)
  self.panel = panel
  self.cards = { SHADOWMOURNE = self:BuildCard(panel, "SHADOWMOURNE"), VALANYR = self:BuildCard(panel, "VALANYR") }

  -- postulantes
  self.appCard = W.Card(panel, L["Applicants"], "soul", "Interface\\Icons\\INV_Misc_Note_06")
  self.apps = W.ListView(self.appCard.body, {
    { key = "name", label = L["Reaper"], width = 110, get = function(r)
        local m = TT.RosterCache:Get(r.name); return r.name, Theme:ClassRGB(m and m.classFile) end },
    { key = "kind", label = L["Legendary"], width = 120, get = function(r)
        return r.kind == "SHADOWMOURNE" and L["Shadowmourne"] or L["Val'anyr"], Theme:Color(r.kind == "SHADOWMOURNE" and "violet" or "gold") end },
    { key = "prog", label = L["Progress"], width = 120, get = function(r)
        local p = LG:AutoProgress(r.name, r.kind)
        if not p then return L["not started"], Theme:Color("textDim") end
        return format("%s · %d/%d", LG:StageLabel(r.kind, p.stage), p.frags or 0, p.fgoal or 0) end },
    { key = "note", label = L["Why"], get = function(r) return tostring(r.note or ""), Theme:Color("textDim") end },
    { key = "votes", label = L["Votes"], width = 50, align = "RIGHT", get = function(r)
        return tostring(LG:Votes(r.id)), Theme:Color(LG:MyVote(r.id) and "harvest" or "text") end,
      sort = function(r) return LG:Votes(r.id) end },
  }, 22)
  self.apps:SetAllPoints(self.appCard.body)
  self.apps.empty:SetText(L["Nobody has applied. Press \"Apply\" on a legendary to ask to fragment it."])
  self.apps.onRowClick = function(r, _, frame) Tab:RequestActions(r, frame) end
  if Perm.IsOfficer() then
    local add = W.Button(self.appCard.actions, L["Add manually"], "ghost", 120, 18, function() Tab:ManualForm() end)
    add:SetPoint("RIGHT"); add.tooltip = L["Officers: register a legendary by hand (in progress or already forged)."]
  end

  -- salón de la fama
  self.fame = W.Card(panel, L["Hall of Fame"], "gold", "Interface\\Icons\\INV_Misc_Trophy_Argent")
  self.fameList = W.ListView(self.fame.body, {
    { key = "player", label = L["Reaper"], width = 110, get = function(l)
        local m = TT.RosterCache:Get(l.player); return l.player or "?", Theme:ClassRGB(m and m.classFile) end },
    { key = "kind", label = L["Legendary"], get = function(l) return LG:KindLabel(l.kind), Theme:Color("gold") end },
    { key = "doneAt", label = L["Forged"], width = 80, align = "RIGHT", get = function(l) return date("%d/%m/%Y", l.doneAt or l.t or 0) end,
      sort = function(l) return l.doneAt or l.t or 0 end },
  }, 22)
  self.fameList:SetAllPoints(self.fame.body)
  self.fameList.empty:SetText(L["No legends forged yet. The harvest awaits."])
  self.fameList.onRowClick = function(l, _, frame) if Perm.IsOfficer() then Tab:Actions(l, frame) end end

  panel:SetScript("OnSizeChanged", function() Tab:Layout() end)
  self:Layout()
end

function Tab:Layout()
  local p = self.panel
  local w, h = p:GetWidth(), p:GetHeight()
  if not w or w <= 0 or not h or h <= 0 then return end
  local gap, cardH = 10, 176
  local half = (w - gap) / 2
  self.cards.SHADOWMOURNE:ClearAllPoints(); self.cards.SHADOWMOURNE:SetPoint("TOPLEFT"); self.cards.SHADOWMOURNE:SetWidth(half); self.cards.SHADOWMOURNE:SetHeight(cardH)
  self.cards.VALANYR:ClearAllPoints(); self.cards.VALANYR:SetPoint("TOPRIGHT"); self.cards.VALANYR:SetWidth(half); self.cards.VALANYR:SetHeight(cardH)
  local restH = h - cardH - gap
  local leftW = math.floor((w - gap) * 0.62)
  self.appCard:ClearAllPoints(); self.appCard:SetPoint("TOPLEFT", 0, -(cardH + gap)); self.appCard:SetWidth(leftW); self.appCard:SetHeight(restH)
  self.fame:ClearAllPoints(); self.fame:SetPoint("TOPLEFT", leftW + gap, -(cardH + gap)); self.fame:SetPoint("RIGHT"); self.fame:SetHeight(restH)
end

function Tab:RefreshCard(c)
  local kind = c.kind
  local chain = ns.LEGEND_CHAINS[kind]
  local actives = {}
  for _, l in ipairs(LG:Legends()) do
    if l.kind == kind and (l.status == "ACTIVE" or l.status == "PAUSED") then actives[#actives + 1] = l end
  end
  local l = actives[1]
  c.legend = l
  -- botón: postularse / retirar / (oficial) forjada
  local mine = LG:MyRequest(kind)
  local p = l and LG:Progress(l)
  if l and p and p.done and l.status ~= "DONE" and Perm.IsOfficer() then
    c.action:SetLabel(L["Confirm forged"]); c.action.onClick = function()
      UI:Confirm(format(L["%s forged %s?"], tostring(l.player), LG:KindLabel(kind)), function() LG:MarkForged(l) end) end
  elseif mine then
    c.action:SetLabel(L["Withdraw"]); c.action.onClick = function() LG:Withdraw(mine) end
  elseif LG:ActiveOf(TT:Me(), kind) then
    c.action:SetLabel(L["You are fragmenting"]); c.action.onClick = function() LG:Scan(); UI:Toast(L["Progress updated."], "harvest") end
  else
    c.action:SetLabel(L["Apply"]); c.action.onClick = function() Tab:ApplyForm(kind) end
  end

  if not l then
    local n = #LG:PendingRequests(kind)
    c.who:SetText(n > 0 and format(L["Nobody is fragmenting it. %d applicants waiting for the council."], n)
      or L["Nobody is fragmenting it. Apply to be the next one."])
    c.stage:SetText(""); c.dots:Hide(); c.frag:Hide(); c.fragIcon:Hide(); c.extra:SetText("")
    for _, i in ipairs(c.inf) do i.tex:Hide(); i.ok:Hide() end
    return
  end
  local m = TT.RosterCache:Get(l.player)
  c.who:SetText(format(L["Wielder: %s"], Theme:ClassHex(m and m.classFile, l.player or "?")) ..
    (l.status == "PAUSED" and ("  " .. Theme:Hex("warn", "(" .. L["Paused"] .. ")")) or "") ..
    (#actives > 1 and ("  " .. Theme:Hex("textDim", format(L["+%d more"], #actives - 1))) or ""))
  c.dots:Show(); c.frag:Show(); c.fragIcon:Show()
  local stepText
  if p.auto then
    stepText = format(L["Step %d of %d: %s"], math.min(p.step or 1, p.steps or #chain.steps), p.steps or #chain.steps, LG:StageLabel(kind, p.stage))
    if p.goal and p.cur and p.stage ~= "shards" and p.stage ~= "frags" then stepText = stepText .. format("  ·  %d/%d", p.cur, p.goal) end
    if p.ready then stepText = stepText .. "  " .. Theme:Hex("harvest", L["(ready to hand in)"]) end
    c.dots:Set(p.step or 1, p.steps, p.done)
  else
    stepText = tostring(p.stageText or L["Fragments"]) .. "  " .. Theme:Hex("textDim", L["(written by an officer)"])
    c.dots:Set(0, #chain.steps, false)
  end
  c.stage:SetText(stepText)
  c.frag:SetProgress(p.frags or 0, p.fgoal or chain.itemGoal, format(L["Fragments %d / %d"], p.frags or 0, p.fgoal or chain.itemGoal))
  for _, i in ipairs(c.inf) do
    i.tex:Show()
    local okDone = p.inf and p.inf[i.key]
    i.tex:SetDesaturated(not okDone); i.tex:SetAlpha(okDone and 1 or 0.55)
    if okDone then i.ok:Show() else i.ok:Hide() end
  end
  c.extra:SetText(p.auto and format(L["Updated by their client %s ago"], Util.Duration(time() - (p.t or time())))
    or L["Automatic tracking starts when the wielder logs in with the addon."])
end

function Tab:Refresh()
  if not self.panel then return end
  for _, c in pairs(self.cards) do self:RefreshCard(c) end
  self.apps:SetData(LG:PendingRequests())
  self.fameList:SetData(LG:Legends("DONE"))
end

function Tab:CardTooltip(c)
  local kind = c.kind
  GameTooltip:SetOwner(c, "ANCHOR_RIGHT")
  GameTooltip:AddLine(LG:KindLabel(kind), 1, 0.82, 0)
  local l = c.legend
  local p = l and LG:Progress(l)
  for i, s in ipairs(ns.LEGEND_CHAINS[kind].steps) do
    local doneStep = p and p.auto and (p.done or i < (p.step or 1))
    local cur = p and p.auto and i == p.step
    local r, g, b = 0.55, 0.58, 0.65
    if doneStep then r, g, b = 0.37, 0.75, 0.42 elseif cur then r, g, b = 0.89, 0.70, 0.25 end
    GameTooltip:AddDoubleLine(i .. ". " .. L[s.name], doneStep and L["done"] or (cur and L["now"] or ""), r, g, b, r, g, b)
  end
  if Perm.IsOfficer() and l then GameTooltip:AddLine(L["Right click: officer actions"], 0.31, 0.82, 0.9) end
  GameTooltip:Show()
end

function Tab:ApplyForm(kind)
  UI:Form({
    title = format(L["Apply for %s"], LG:KindLabel(kind)), icon = LG.KINDS[kind].icon, width = 480,
    fields = {
      { type = "label", label = L["The council votes the applicants and an officer approves one. While you apply or fragment, " ..
        "the addon reads your quests and fragments by itself and shares your progress with the guild."] },
      { key = "note", type = "multiline", label = L["Why should the council choose you?"], value = "", lines = 4 },
    },
    submit = L["Apply"],
    onSubmit = function(v)
      LG:Request(kind, Util.Trim(v.note or ""))
      TT:ScheduleTimer(function() LG:Scan() end, 2)
      return true
    end,
  })
end

function Tab:RequestActions(r, frame)
  local items = {}
  if Perm.IsCouncil() then
    local voted = LG:MyVote(r.id)
    items[#items + 1] = { label = voted and L["Remove my priority vote"] or L["Vote priority"], func = function() LG:Vote(r.id, not voted) end }
  end
  if Perm.IsOfficer() then
    items[#items + 1] = { label = "|cff" .. Theme.hex.harvest .. L["Approve"] .. "|r", func = function()
      UI:Confirm(format(L["%s starts fragmenting %s?"], r.name, LG:KindLabel(r.kind)), function() LG:Approve(r) end, L["Approve"]) end }
    items[#items + 1] = { label = "|cff" .. Theme.hex.blood .. L["Deny"] .. "|r", func = function()
      UI:Prompt(L["Reason (optional)"], "", function(t) LG:Deny(r, t) end) end }
  end
  if r.name == TT:Me() then items[#items + 1] = { label = L["Withdraw"], func = function() LG:Withdraw(r) end } end
  if r.note and r.note ~= "" then items[#items + 1] = { label = "|cff8a93a3" .. r.note .. "|r" } end
  if #items == 0 then items[1] = { label = L["No actions available."] } end
  W.Menu(frame, items)
end

function Tab:Actions(l, frame)
  local items = {}
  if Perm.IsCouncil() then
    local voted = LG:MyVote(l.id)
    items[#items + 1] = { label = voted and L["Remove my priority vote"] or L["Vote priority"], func = function() LG:Vote(l.id, not voted) end }
  end
  if Perm.IsOfficer() then
    items[#items + 1] = { label = L["Update progress"], func = function()
      UI:Form({ title = LG:KindLabel(l.kind) .. " · " .. tostring(l.player), fields = {
          { key = "stage", type = "text", full = true, label = L["Stage"], value = l.stage or "" },
          { key = "cur", type = "number", label = L["Current"], value = l.cur or 0 },
          { key = "goal", type = "number", label = L["Goal"], value = l.goal or 0 },
          { key = "note", type = "text", full = true, label = L["Note"], value = l.note or "" },
        }, onSubmit = function(v) LG:Update(l, { stage = v.stage, cur = v.cur, goal = v.goal, note = v.note }); return true end })
    end }
    items[#items + 1] = { label = L["Edit everything"], func = function() Tab:ManualForm(l) end }
    if l.status ~= "DONE" then
      items[#items + 1] = { label = L["Mark completed (Hall of Fame)"], func = function()
        UI:Confirm(format(L["%s forged %s?"], tostring(l.player), LG:KindLabel(l.kind)), function() LG:MarkForged(l) end)
      end }
      items[#items + 1] = { label = l.status == "PAUSED" and L["Resume"] or L["Pause"], func = function()
        LG:Update(l, { status = l.status == "PAUSED" and "ACTIVE" or "PAUSED" }) end }
    end
    items[#items + 1] = { label = "|cff" .. Theme.hex.blood .. L["Delete"] .. "|r", func = function()
      UI:Confirm(format(L["Delete the %s of %s? Its votes are deleted too."], LG:KindLabel(l.kind), tostring(l.player)),
        function() LG:Remove(l) end, L["Delete"])
    end }
  end
  if l.note and l.note ~= "" then items[#items + 1] = { label = "|cff8a93a3" .. l.note .. "|r" } end
  if #items == 0 then items[1] = { label = L["No actions available."] } end
  W.Menu(frame, items)
end

function Tab:ManualForm(l)
  l = l or {}
  local kinds = { SHADOWMOURNE = LG:KindLabel("SHADOWMOURNE"), VALANYR = LG:KindLabel("VALANYR") }
  local states = { ACTIVE = LG:StatusLabel("ACTIVE"), PAUSED = LG:StatusLabel("PAUSED"), DONE = LG:StatusLabel("DONE") }
  local kind = l.kind or "SHADOWMOURNE"
  UI:Form({
    title = l.id and L["Edit legendary"] or L["Add legendary"], icon = LG.KINDS[kind].icon, width = 480,
    fields = {
      { key = "player", type = "text", label = L["Reaper"], value = l.player or "" },
      { key = "kind", type = "select", label = L["Legendary"], values = kinds, order = { "SHADOWMOURNE", "VALANYR" }, value = kind },
      { key = "stage", type = "text", full = true, label = L["Stage"], value = l.stage or L["Fragments"] },
      { key = "cur", type = "number", label = L["Current"], value = l.cur or 0 },
      { key = "goal", type = "number", label = L["Goal"], value = l.goal or LG.KINDS[kind].goal },
      { key = "status", type = "select", label = L["State"], values = states, order = { "ACTIVE", "PAUSED", "DONE" },
        value = l.status or "ACTIVE" },
      { key = "done", type = "text", label = L["Forged on (dd/mm/yyyy, if completed)"],
        value = l.doneAt and date("%d/%m/%Y", l.doneAt) or "" },
      { key = "note", type = "text", full = true, label = L["Note"], value = l.note or "" },
    },
    submit = L["Save"],
    onSubmit = function(v)
      local player = Util.NormalizeName(Util.Trim(v.player or ""))
      if not player or player == "" then return false, L["Write the name of the reaper."] end
      local doneAt
      if v.status == "DONE" then
        local d, m, y = tostring(v.done or ""):match("(%d+)/(%d+)/(%d+)")
        doneAt = d and time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }) or l.doneAt or time()
      end
      LG:SaveManual({ lid = l.id, player = player, kind = v.kind, stage = v.stage, cur = tonumber(v.cur) or 0,
        goal = tonumber(v.goal), status = v.status, note = v.note, doneAt = doneAt })
      return true
    end,
  })
end

UI:RegisterTab({ key = "legends", label = L["Legends"], order = 9,
  badge = function() return Perm.IsOfficer() and #LG:PendingRequests() > 0 and #LG:PendingRequests() or nil end,
  build = function(panel) Tab:Build(panel) end, refresh = function() Tab:Refresh() end })
