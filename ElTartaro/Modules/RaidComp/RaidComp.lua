--[[ Modules/Raid/RaidComp/RaidComp.lua — "Raid composition" (Info de Banda), laid out like wowtbc.gg/wotlk/raid-comp:
  spec palette (10 class boxes x 3 specs) · groups in a 3-column grid + bench · "Add group" · buffs / debuffs coverage.
  Click a spec then a slot, drag a spec onto a slot, or drag slot to slot (swap). Right click a slot: name / clear.
  Tools: fill from my raid, apply the groups to the real raid (leader/assistant), save/load, export/import (own code
  and wowtbc.gg links, BETA). Logic → RaidCompLogic.lua
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Theme, Util = TT.Theme, ns.Util
local UI = TT.UI
local W = UI.W
local RC = ns.RaidComp

local Tab = {}
TT.RaidCompUI = Tab

local SLOT_H, ICON = 34, 30

local function specIcon(i) return "Interface\\Icons\\" .. RC.SPECS[i].icon end
local function specLabel(i)
  local s = RC.SPECS[i]
  local className = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[s.class] or s.class
  return format("%s %s", s.es or s.spec, className)
end

function Tab:Comp()
  local store = TT.db.global
  store.raidcomp = store.raidcomp or { current = nil, saved = {} }
  if not self.comp then
    self.comp = store.raidcomp.current and RC.Decode(store.raidcomp.current) or RC.NewComp(5)
  end
  return self.comp
end

function Tab:Save() TT.db.global.raidcomp.current = RC.Encode(self.comp) end

-- ---------------------------------------------------------------------------
-- Drag & drop (plain frames: a floating icon follows the cursor)
-- ---------------------------------------------------------------------------
local dragIcon
local function startDrag(spec, fromSlot)
  if not dragIcon then
    dragIcon = CreateFrame("Frame", nil, UIParent)
    dragIcon:SetFrameStrata("TOOLTIP"); dragIcon:SetWidth(ICON); dragIcon:SetHeight(ICON)
    dragIcon.tex = dragIcon:CreateTexture(nil, "OVERLAY"); dragIcon.tex:SetAllPoints(); dragIcon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    dragIcon:SetScript("OnUpdate", function(self)
      local x, y = GetCursorPosition()
      local s = UIParent:GetEffectiveScale()
      self:ClearAllPoints(); self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    end)
  end
  Tab.drag = { spec = spec, from = fromSlot }
  dragIcon.tex:SetTexture(specIcon(spec))
  dragIcon:Show()
end

local function endDrag()
  if dragIcon then dragIcon:Hide() end
  local d = Tab.drag
  Tab.drag = nil
  if not d then return end
  for _, slot in ipairs(Tab.slots or {}) do
    if slot:IsVisible() and MouseIsOver(slot) then
      local target = slot.ref
      if d.from then
        local src = d.from.ref
        src.spec, target.spec = target.spec, src.spec
        src.name, target.name = target.name, src.name
      else
        target.spec = d.spec
      end
      Tab:Save(); Tab:Refresh()
      return
    end
  end
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------
function Tab:Build(panel)
  self.panel = panel
  self:Comp()

  -- right column: roles + buffs
  local right = W.Card(panel, L["Buffs and debuffs"], nil, "Interface\\Icons\\Spell_Holy_WordFortitude")
  right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(270)
  self.roles = Theme:Text(right.body, "body", "text"); self.roles:SetPoint("TOPLEFT"); self.roles:SetPoint("TOPRIGHT")
  self.buffScroll = W.Scroll(right.body)
  self.buffScroll:SetPoint("TOPLEFT", 0, -24); self.buffScroll:SetPoint("BOTTOMRIGHT")
  self.buffRows = {}
  local y = 0
  local function addHeader(text)
    local h = W.Section(self.buffScroll.child, text); h:SetPoint("TOPLEFT", 0, -y); h:SetPoint("RIGHT", -4, 0)
    y = y + 26
  end
  local function addRow(b)
    local r = CreateFrame("Frame", nil, self.buffScroll.child); r:SetHeight(18)
    r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT", -4, 0)
    r.dot = Theme:Solid(r, "harvest", 1, "ARTWORK"); r.dot:SetWidth(6); r.dot:SetHeight(6); r.dot:SetPoint("LEFT", 2, 0)
    r.fs = Theme:Text(r, "small", "text"); r.fs:SetPoint("LEFT", 14, 0); r.fs:SetText(L[b.label])
    r.n = Theme:Text(r, "small", "textDim"); r.n:SetPoint("RIGHT")
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:AddLine(L[b.label], 1, 1, 1)
      GameTooltip:AddLine(b.source, 0.55, 0.58, 0.65, true)
      local cov = Tab.coverage and Tab.coverage[b.key]
      if cov and #cov.by > 0 then
        for _, idx in ipairs(cov.by) do GameTooltip:AddLine("|T" .. specIcon(idx) .. ":14:14:0:0:64:64:5:59:5:59|t " .. specLabel(idx), 0.31, 0.82, 0.9) end
      else
        GameTooltip:AddLine(L["Missing in this composition"], 0.82, 0.27, 0.3)
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.key = b.key
    self.buffRows[#self.buffRows + 1] = r
    y = y + 19
  end
  addHeader(L["Buffs"])
  for _, b in ipairs(RC.BUFFS) do addRow(b) end
  y = y + 6
  addHeader(L["Debuffs"])
  for _, b in ipairs(RC.DEBUFFS) do addRow(b) end
  self.buffScroll.child:SetHeight(y + 10)

  -- left area
  local left = CreateFrame("Frame", nil, panel)
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -12, 0)
  self.left = left

  local palCap = Theme:Text(left, "small", "textDim"); palCap:SetPoint("TOPLEFT")
  palCap:SetText(L["Specs (drag & drop or click to add)"])
  self.palette = CreateFrame("Frame", nil, left)
  self.palette:SetPoint("TOPLEFT", 0, -16); self.palette:SetPoint("RIGHT"); self.palette:SetHeight(80)
  self.classBoxes, self.specButtons = {}, {}
  for ci, classFile in ipairs(RC.CLASSES) do
    local box = CreateFrame("Frame", nil, self.palette)
    Theme:ApplyPanel(box, "card", 1, "card")
    box:SetHeight(38)
    box.classFile = classFile
    self.classBoxes[ci] = box
    local n = 0
    for si, s in ipairs(RC.SPECS) do
      if s.class == classFile then
        n = n + 1
        local b = CreateFrame("Button", nil, box)
        b:SetWidth(28); b:SetHeight(28)
        b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints(); b.tex:SetTexture(specIcon(si)); b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.sel = Theme:Solid(b, "soul", 1, "OVERLAY"); b.sel:SetPoint("TOPLEFT", -2, 2); b.sel:SetPoint("BOTTOMRIGHT", 2, -2)
        b.sel:SetDrawLayer("BACKGROUND"); b.sel:Hide()
        b.idx = si
        b.n = n
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnClick", function(self) Tab.pick = (Tab.pick ~= self.idx) and self.idx or nil; Tab:PaintPalette() end)
        b:SetScript("OnDragStart", function(self) startDrag(self.idx) end)
        b:SetScript("OnDragStop", endDrag)
        b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(specLabel(self.idx)); GameTooltip:Show() end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        self.specButtons[si] = b
      end
    end
  end

  -- groups (scrollable grid)
  self.grid = W.Scroll(left)
  self.grid:SetPoint("TOPLEFT", self.palette, "BOTTOMLEFT", 0, -10); self.grid:SetPoint("BOTTOMRIGHT", 0, 40)
  self.cards, self.slots = {}, {}

  -- bottom tools
  local tools = CreateFrame("Frame", nil, left)
  tools:SetPoint("BOTTOMLEFT"); tools:SetPoint("BOTTOMRIGHT"); tools:SetHeight(30)
  self.addGroup = W.Button(tools, L["Add group"], "primary", 200, 30, function()
    local comp = Tab:Comp()
    if #comp.groups >= 8 then return TT:Print(L["A raid has at most 8 groups."]) end
    local g = {}
    for s = 1, 5 do g[s] = {} end
    comp.groups[#comp.groups + 1] = g
    Tab:Save(); Tab:Layout(); Tab:Refresh()
  end)
  self.addGroup:SetPoint("LEFT")
  local x = 208
  local function tool(label, w, fn, tip)
    local b = W.Button(tools, label, "ghost", w, 30, fn); b:SetPoint("LEFT", x, 0); b.tooltip = tip; x = x + w + 6; return b
  end
  tool(L["From my raid"], 110, function() Tab:FillFromRaid() end, L["Fills the groups with your current raid (spec from each member's profile)."])
  tool(L["Apply to raid"], 110, function() Tab:ApplyToRaid() end, L["Moves the real raid members to the groups of this composition (raid leader or assistant, out of combat)."])
  tool(L["Saved"], 80, function(b) Tab:SavedMenu(b) end)
  tool(L["Import"], 80, function() Tab:ImportBox() end, L["Your own code (ERC1:...) or a wowtbc.gg raid-comp link (BETA)."])
  tool(L["Export"], 80, function() UI:CopyBox(L["Raid composition"], RC.Encode(Tab:Comp())) end)
  tool(L["Clear"], 70, function() UI:Confirm(L["Clear the whole composition?"], function() Tab.comp = RC.NewComp(5); Tab:Save(); Tab:Layout(); Tab:Refresh() end) end)

  self.grid:SetScript("OnSizeChanged", function(sf, w) sf.child:SetWidth(math.max(1, w - 12)); Tab:Layout(); sf:UpdateRange() end)
  left:SetScript("OnSizeChanged", function() Tab:LayoutPalette() end)
  self:LayoutPalette()
  self:Layout()
end

function Tab:LayoutPalette()
  local w = self.palette:GetWidth()
  if w <= 0 then return end
  local gap = 8
  local bw = (w - gap * 4) / 5
  for ci, box in ipairs(self.classBoxes) do
    local col, row = (ci - 1) % 5, math.floor((ci - 1) / 5)
    box:ClearAllPoints(); box:SetPoint("TOPLEFT", col * (bw + gap), -row * 42); box:SetWidth(bw)
    local start = (bw - (3 * 28 + 2 * 10)) / 2
    for _, b in pairs(self.specButtons) do
      if b:GetParent() == box then b:ClearAllPoints(); b:SetPoint("LEFT", start + (b.n - 1) * 38, 0) end
    end
  end
end

local function slotFrame(parent)
  local s = CreateFrame("Button", nil, parent)
  s:SetHeight(SLOT_H)
  s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  s:RegisterForDrag("LeftButton")
  s.iconBg = Theme:Solid(s, "panelHi", 1, "BACKGROUND"); s.iconBg:SetPoint("TOPLEFT", 4, -2); s.iconBg:SetWidth(ICON); s.iconBg:SetHeight(ICON)
  s.icon = s:CreateTexture(nil, "ARTWORK"); s.icon:SetAllPoints(s.iconBg); s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  s.nameBg = Theme:Solid(s, "panelHi", 1, "BACKGROUND"); s.nameBg:SetPoint("TOPLEFT", s.iconBg, "TOPRIGHT", 4, 0)
  s.nameBg:SetPoint("BOTTOMRIGHT", -4, 2)
  s.name = Theme:Text(s, "body", "text"); s.name:SetPoint("LEFT", s.nameBg, "LEFT", 8, 0); s.name:SetPoint("RIGHT", s.nameBg, "RIGHT", -6, 0)
  s.hl = Theme:Solid(s, "soul", 0.10, "HIGHLIGHT"); s.hl:SetAllPoints(s.nameBg)
  s:SetScript("OnClick", function(self, button)
    local ref = self.ref
    if button == "RightButton" then
      W.Menu(self, {
        { label = L["Set name"], func = function()
            UI:Prompt(L["Player name:"], ref.name or "", function(t)
              ref.name = (t and t ~= "") and Util.NormalizeName(t) or nil
              Tab:Save(); Tab:Refresh()
            end)
          end },
        { label = L["Clear slot"], func = function() ref.spec, ref.name = nil, nil; Tab:Save(); Tab:Refresh() end },
      })
    elseif Tab.pick then
      ref.spec = Tab.pick; Tab:Save(); Tab:Refresh()
    elseif not ref.spec then
      TT:Print(L["Pick a spec in the palette first, or drag it here."])
    end
  end)
  s:SetScript("OnDragStart", function(self) if self.ref.spec then startDrag(self.ref.spec, self) end end)
  s:SetScript("OnDragStop", endDrag)
  s:SetScript("OnEnter", function(self)
    if not self.ref.spec then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(specLabel(self.ref.spec))
    if self.ref.name then GameTooltip:AddLine(self.ref.name, 1, 1, 1) end
    GameTooltip:AddLine(L["Drag to move. Right click: name / clear."], 0.55, 0.58, 0.65)
    GameTooltip:Show()
  end)
  s:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return s
end

function Tab:Layout()
  local comp = self:Comp()
  local child = self.grid.child
  local w = child:GetWidth()
  if w <= 1 then w = self.grid:GetWidth() - 12 end
  if w <= 0 then return end
  local gap = 12
  local cw = (w - gap * 2) / 3
  local cardH = 26 + 5 * (SLOT_H + 2) + 10
  local lists = {}
  for g, group in ipairs(comp.groups) do lists[#lists + 1] = { title = format(L["Group %d"], g), slots = group } end
  lists[#lists + 1] = { title = L["Bench"], slots = comp.bench, bench = true }
  for _, c in ipairs(self.cards) do c:Hide() end
  local si = 0
  for i, entry in ipairs(lists) do
    local card = self.cards[i]
    if not card then
      card = CreateFrame("Frame", nil, child)
      Theme:ApplyPanel(card, "card", 1, "card")
      card.title = Theme:Text(card, "body", "text"); card.title:SetPoint("BOTTOMLEFT", card, "TOPLEFT", 2, 4)
      card.box = CreateFrame("Frame", nil, card); card.box:SetPoint("TOPLEFT", 4, -6); card.box:SetPoint("BOTTOMRIGHT", -4, 6)
      self.cards[i] = card
    end
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    card:ClearAllPoints(); card:SetPoint("TOPLEFT", col * (cw + gap), -(22 + row * (cardH + 34))); card:SetWidth(cw); card:SetHeight(cardH - 26)
    card.title:SetText(entry.title)
    card.title:SetTextColor(Theme:Color(entry.bench and "textDim" or "text"))
    for s = 1, 5 do
      si = si + 1
      local slot = self.slots[si]
      if not slot then slot = slotFrame(child); self.slots[si] = slot end
      slot:SetParent(card.box)
      slot:ClearAllPoints(); slot:SetPoint("TOPLEFT", 0, -(s - 1) * (SLOT_H + 2)); slot:SetPoint("RIGHT")
      slot.ref = entry.slots[s]
      slot:Show()
    end
    card:Show()
  end
  for i = si + 1, #self.slots do self.slots[i]:Hide() end
  local rows = math.ceil(#lists / 3)
  child:SetHeight(rows * (cardH + 34) + 10)
  self.grid:UpdateRange()
end

function Tab:PaintPalette()
  for idx, b in pairs(self.specButtons) do if idx == self.pick then b.sel:Show() else b.sel:Hide() end end
end

function Tab:Refresh()
  if not self.panel then return end
  self:PaintPalette()
  for _, slot in ipairs(self.slots) do
    if slot:IsShown() and slot.ref then
      local ref = slot.ref
      if ref.spec then
        slot.icon:SetTexture(specIcon(ref.spec)); slot.icon:Show()
        local s = RC.SPECS[ref.spec]
        slot.name:SetText(ref.name or (s.es or s.spec))
        slot.name:SetTextColor(Theme:ClassRGB(s.class))
      else
        slot.icon:Hide(); slot.name:SetText("")
      end
    end
  end
  local comp = self:Comp()
  self.coverage = RC.Coverage(comp)
  local r = RC.Roles(comp)
  self.roles:SetText(format(L["%d players  |  %d tanks  |  %d healers  |  %d melee  |  %d ranged"], r.total, r.T, r.H, r.M, r.R))
  for _, row in ipairs(self.buffRows) do
    local c = self.coverage[row.key]
    local ok = c and c.count > 0
    row.dot:SetTexture(Theme.WHITE)
    row.dot:SetVertexColor(Theme:Color(ok and "harvest" or "blood"))
    row.fs:SetTextColor(Theme:Color(ok and "text" or "textDim"))
    row.n:SetText(ok and tostring(c.count) or "")
  end
end

-- ---------------------------------------------------------------------------
-- Tools
-- ---------------------------------------------------------------------------
function Tab:FillFromRaid()
  local n = GetNumRaidMembers()
  if n == 0 then return TT:Print(L["You are not in a raid."]) end
  local comp = RC.NewComp(math.max(5, math.min(8, math.ceil(n / 5))))
  local Roster = TT:GetModule("Roster", true)
  local counts = {}
  for i = 1, n do
    local name, _, subgroup, _, _, classFile = GetRaidRosterInfo(i)
    if name and subgroup and comp.groups[subgroup] then
      local prof = Roster and Roster:Profile(name)
      local spec = RC.GuessSpec(classFile, prof and (prof.detectedSpec or prof.spec), prof and prof.role)
      counts[subgroup] = (counts[subgroup] or 0) + 1
      local slot = comp.groups[subgroup][counts[subgroup]]
      if slot then slot.spec, slot.name = spec, Util.NormalizeName(name) end
    end
  end
  self.comp = comp
  self:Save(); self:Layout(); self:Refresh()
end

--- Moves real raid members into the planned groups (only named slots; one move every 0.3 s).
function Tab:ApplyToRaid()
  if GetNumRaidMembers() == 0 then return TT:Print(L["You are not in a raid."]) end
  if not (IsRaidLeader() or IsRaidOfficer()) then return TT:Print(L["You must be raid leader or assistant."]) end
  if InCombatLockdown() then return TT:Print(L["Not in combat."]) end
  local want = {}
  for g, group in ipairs(self:Comp().groups) do
    for _, slot in ipairs(group) do if slot.name then want[slot.name] = g end end
  end
  local function step()
    local index, groupCount = {}, {}
    for i = 1, GetNumRaidMembers() do
      local name, _, subgroup = GetRaidRosterInfo(i)
      name = Util.NormalizeName(name)
      if name then index[name] = { i = i, g = subgroup }; groupCount[subgroup] = (groupCount[subgroup] or 0) + 1 end
    end
    for name, g in pairs(want) do
      local cur = index[name]
      if cur and cur.g ~= g then
        if (groupCount[g] or 0) < 5 then
          SetRaidSubgroup(cur.i, g)
        else
          -- swap with someone in the target group who should not be there
          for other, o in pairs(index) do
            if o.g == g and want[other] ~= g then SwapRaidSubgroup(cur.i, o.i) break end
          end
        end
        return TT:ScheduleTimer(step, 0.3)
      end
    end
    TT:Print(L["Raid groups arranged."])
  end
  step()
end

function Tab:SavedMenu(anchor)
  local store = TT.db.global.raidcomp
  local items = { { label = Theme:Hex("soul", L["Save current as..."]), func = function()
    UI:Prompt(L["Name of the composition:"], "", function(t)
      if t and t ~= "" then store.saved[t] = RC.Encode(Tab:Comp()); TT:Print(format(L["Composition \"%s\" saved."], t)) end
    end)
  end } }
  local names = {}
  for k in pairs(store.saved) do names[#names + 1] = k end
  table.sort(names)
  for _, k in ipairs(names) do
    items[#items + 1] = { label = k, func = function()
      local comp = RC.Decode(store.saved[k])
      if comp then Tab.comp = comp; Tab:Save(); Tab:Layout(); Tab:Refresh() end
    end }
  end
  if #names > 0 then
    items[#items + 1] = { label = Theme:Hex("blood", L["Delete a saved composition..."]), func = function()
      UI:Prompt(L["Name to delete:"], "", function(t) if t and store.saved[t] then store.saved[t] = nil end end)
    end }
  end
  W.Menu(anchor, items)
end

function Tab:ImportBox()
  UI:CopyBox(L["Import composition"], "", function(text)
    text = Util.Trim(text or "")
    local comp, info
    if text:find("ERC1:", 1, true) then
      comp = RC.Decode(text)
    elseif text:find("c=", 1, true) then
      comp, info = RC.FromWowtbc(text)
      if comp then TT:Print(L["wowtbc.gg import is in BETA: check the result. If the specs look wrong, send the link to the addon author."]) end
      if comp and info and info > 0 then TT:Print(format(L["%d slots had an unknown code."], info)) end
    end
    if not comp then return TT:Print(L["Unrecognized composition."]) end
    Tab.comp = comp
    Tab:Save(); Tab:Layout(); Tab:Refresh()
  end, L["Import"])
end

UI:RegisterTab({ key = "raidcomp", label = L["Raid composition"], order = 9.4,
  build = function(panel) Tab:Build(panel) end, refresh = function() Tab:Refresh() end })
