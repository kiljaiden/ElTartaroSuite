--[[ UI/Widgets.lua — reusable widgets with the "Salón" look (docs/04-guia-estilo-ui.md).
  TT.UI.W.Button / Label / Card / EditBox / Check / Cycle / Menu / ProgressBar / ListView / ItemButton / Badge / Tabs
  Every widget is a plain 3.3.5 frame (no templates that need names, no BackdropTemplate).
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Theme = TT.Theme

TT.UI = TT.UI or { tabs = {}, built = {} }
local W = {}
TT.UI.W = W

------------------------------------------------------------------------ Button
-- kind = { base color, text color, border color }
local KIND = {
  primary = { "sky", "text", "sky" }, ghost = { "panelHi", "text", "border" }, danger = { "blood", "text", "blood" },
  gold = { "gold", "bg", "gold" }, soul = { "soul", "bg", "soul" }, subtle = { "panel", "textDim", "border" },
}

function W.Button(parent, text, kind, width, height, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetWidth(width or 120); b:SetHeight(height or 24)
  local k = KIND[kind or "ghost"] or KIND.ghost
  Theme:ApplyPanel(b, k[1], (kind == "ghost" or kind == "subtle" or not kind) and 1 or 0.92, k[3])
  -- soft top highlight so flat colors read as modern buttons
  b.shine = Theme:Gradient(b, "VERTICAL", "shadow", 0, "text", 0.10, "BORDER")
  b.shine:SetPoint("TOPLEFT", 1, -1); b.shine:SetPoint("BOTTOMRIGHT", -1, 1)
  b.hover = Theme:Solid(b, "text", 0.06, "ARTWORK"); b.hover:SetPoint("TOPLEFT", 1, -1); b.hover:SetPoint("BOTTOMRIGHT", -1, 1)
  b.hover:Hide()
  b.fs = Theme:Text(b, "body", k[2]); b.fs:SetPoint("CENTER"); b.fs:SetJustifyH("CENTER")
  b.fs:SetText(text or "")
  b.kind = k
  b:SetScript("OnEnter", function(self)
    if self:IsEnabled() == 1 or self:IsEnabled() == true then
      self.hover:Show()
      if self.kind[3] == "border" then self:SetBackdropBorderColor(Theme:Color("soul")) end
    end
    if self.tooltip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(self.tooltip, 1, 1, 1, 1, true); GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    self.hover:Hide()
    self:SetBackdropBorderColor(Theme:Color(self.active and "gold" or self.kind[3]))
    GameTooltip:Hide()
  end)
  --- Optional icon on the left of the label.
  function b:SetIcon(path, coords)
    if not self.icon then
      self.icon = self:CreateTexture(nil, "OVERLAY")
      self.icon:SetWidth(self:GetHeight() - 8); self.icon:SetHeight(self:GetHeight() - 8)
      self.icon:SetPoint("LEFT", 5, 0)
    end
    self.icon:SetTexture(path)
    if coords then self.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) else self.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    self.fs:ClearAllPoints(); self.fs:SetPoint("LEFT", self.icon, "RIGHT", 6, 0); self.fs:SetPoint("RIGHT", -6, 0)
    self.fs:SetJustifyH("LEFT")
  end
  b:SetScript("OnClick", function(self, button) if self.onClick then self.onClick(self, button) end end)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.onClick = onClick
  function b:SetLabel(t) self.fs:SetText(t or "") end
  function b:SetActive(on)
    self.active = on and true or false
    if on then
      self.fs:SetTextColor(Theme:Color("gold"))
      self:SetBackdropBorderColor(Theme:Color("gold"))
    else
      self.fs:SetTextColor(Theme:Color(self.kind[2]))
      self:SetBackdropBorderColor(Theme:Color(self.kind[3]))
    end
  end
  b:SetScript("OnDisable", function(self) self.fs:SetTextColor(Theme:Color("textDim")) end)
  b:SetScript("OnEnable", function(self) self.fs:SetTextColor(Theme:Color(self.kind[2])) end)
  return b
end

------------------------------------------------------------------------ Label / Card / Badge
function W.Label(parent, text, kind, color)
  local fs = Theme:Text(parent, kind or "body", color or "text")
  fs:SetText(text or "")
  return fs
end

function W.Card(parent, title, titleColor, icon)
  local c = CreateFrame("Frame", nil, parent)
  Theme:Card(c, titleColor == "gold" and "gold" or "soul")
  c.title = Theme:Text(c, "subtitle", titleColor or "text")
  c.title:SetPoint("TOPLEFT", icon and 30 or 12, -9); c.title:SetPoint("TOPRIGHT", -12, -9)
  c.title:SetText(title or "")
  if icon then
    c.icon = c:CreateTexture(nil, "OVERLAY"); c.icon:SetWidth(16); c.icon:SetHeight(16); c.icon:SetPoint("TOPLEFT", 10, -7)
    c.icon:SetTexture(icon); c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
  c.line = Theme:Solid(c, "border", 1, "ARTWORK"); c.line:SetHeight(1)
  c.line:SetPoint("TOPLEFT", 8, -27); c.line:SetPoint("TOPRIGHT", -8, -27)
  -- right side of the header for small actions (buttons, counters)
  c.actions = CreateFrame("Frame", nil, c); c.actions:SetHeight(20)
  c.actions:SetPoint("TOPRIGHT", -8, -4); c.actions:SetWidth(1)
  c.body = CreateFrame("Frame", nil, c)
  c.body:SetPoint("TOPLEFT", 12, -34); c.body:SetPoint("BOTTOMRIGHT", -12, 10)
  function c:SetTitle(t) self.title:SetText(t or "") end
  return c
end

--- KPI tile: small caption, big number, sub text and optional icon (dashboard).
function W.Stat(parent, caption, colorKey, icon)
  local s = CreateFrame("Frame", nil, parent)
  Theme:Card(s, colorKey or "soul")
  s.cap = Theme:Text(s, "tiny", "textDim"); s.cap:SetPoint("TOPLEFT", 12, -9); s.cap:SetText((caption or ""):upper())
  s.value = Theme:Text(s, "kpi", colorKey or "text"); s.value:SetPoint("TOPLEFT", s.cap, "BOTTOMLEFT", 0, -4)
  s.sub = Theme:Text(s, "small", "textDim"); s.sub:SetPoint("TOPLEFT", s.value, "BOTTOMLEFT", 0, -3); s.sub:SetPoint("RIGHT", -10, 0)
  if icon then
    s.icon = s:CreateTexture(nil, "ARTWORK"); s.icon:SetWidth(30); s.icon:SetHeight(30); s.icon:SetPoint("TOPRIGHT", -10, -10)
    s.icon:SetTexture(icon); s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); s.icon:SetAlpha(0.85)
  end
  function s:Set(value, sub) self.value:SetText(value or "-"); self.sub:SetText(sub or "") end
  return s
end

--- Section title with a soul accent line underneath.
function W.Section(parent, text)
  local f = CreateFrame("Frame", nil, parent); f:SetHeight(20)
  f.fs = Theme:Text(f, "subtitle", "text"); f.fs:SetPoint("LEFT", 0, 2); f.fs:SetText(text or "")
  f.line = Theme:AccentLine(f, "soul", 1); f.line:SetPoint("BOTTOMLEFT"); f.line:SetPoint("BOTTOMRIGHT")
  function f:SetText(t) self.fs:SetText(t or "") end
  return f
end

--- Scrollable area: returns the scroll frame; put content in sf.child (set its height).
function W.Scroll(parent)
  local sf = CreateFrame("ScrollFrame", nil, parent)
  local child = CreateFrame("Frame", nil, sf)
  child:SetWidth(1); child:SetHeight(1)
  sf:SetScrollChild(child)
  sf.child = child
  sf.bar = CreateFrame("Slider", nil, sf)
  sf.bar:SetOrientation("VERTICAL"); sf.bar:SetWidth(8)
  sf.bar:SetPoint("TOPRIGHT", 0, 0); sf.bar:SetPoint("BOTTOMRIGHT", 0, 0)
  sf.bar.bg = Theme:Solid(sf.bar, "panel", 1); sf.bar.bg:SetAllPoints()
  sf.bar:SetThumbTexture(Theme.WHITE)
  local thumb = sf.bar:GetThumbTexture(); thumb:SetVertexColor(Theme:Color("borderHi")); thumb:SetWidth(8); thumb:SetHeight(40)
  sf.bar:SetMinMaxValues(0, 0); sf.bar:SetValueStep(1); sf.bar:SetValue(0)
  sf.bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta) self.bar:SetValue(self.bar:GetValue() - delta * 40) end)
  function sf:UpdateRange()
    local max = math.max(0, self.child:GetHeight() - self:GetHeight())
    self.bar:SetMinMaxValues(0, max)
    if max == 0 then self.bar:Hide() else self.bar:Show() end
    if self.bar:GetValue() > max then self.bar:SetValue(max) end
  end
  sf:SetScript("OnSizeChanged", function(self, w) self.child:SetWidth(math.max(1, w - 12)); self:UpdateRange() end)
  return sf
end

--- Horizontal slider with label and value. get() / set(v)
function W.Slider(parent, label, minV, maxV, step, get, set, width)
  local f = CreateFrame("Frame", nil, parent)
  f:SetWidth(width or 240); f:SetHeight(36)
  f.label = Theme:Text(f, "body", "text"); f.label:SetPoint("TOPLEFT"); f.label:SetText(label or "")
  f.value = Theme:Text(f, "body", "soul"); f.value:SetPoint("TOPRIGHT")
  local s = CreateFrame("Slider", nil, f)
  s:SetOrientation("HORIZONTAL"); s:SetHeight(8)
  s:SetPoint("BOTTOMLEFT", 0, 4); s:SetPoint("BOTTOMRIGHT", 0, 4)
  Theme:ApplyPanel(s, "bg", 1)
  s:SetThumbTexture(Theme.WHITE)
  local thumb = s:GetThumbTexture(); thumb:SetVertexColor(Theme:Color("soul")); thumb:SetWidth(8); thumb:SetHeight(14)
  s:SetMinMaxValues(minV, maxV); s:SetValueStep(step or 1)
  s:EnableMouseWheel(true)
  s:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * (step or 1)) end)
  local function show(v) f.value:SetText((step or 1) < 1 and format("%.2f", v) or tostring(math.floor(v + 0.5))) end
  s:SetScript("OnValueChanged", function(_, v)
    v = math.floor(v / (step or 1) + 0.5) * (step or 1)
    show(v)
    if not f.lock and set then set(v) end
  end)
  function f:Refresh() self.lock = true; local v = (get and get()) or minV; s:SetValue(v); show(v); self.lock = nil end
  function f:SetEnabled(on) if on then s:EnableMouse(true); f:SetAlpha(1) else s:EnableMouse(false); f:SetAlpha(0.5) end end
  f.slider = s
  f:Refresh()
  return f
end

function W.Badge(parent, text, colorKey)
  local f = CreateFrame("Frame", nil, parent)
  Theme:ApplyPanel(f, colorKey or "soul", 0.25, colorKey or "soul")
  f.fs = Theme:Text(f, "small", colorKey or "soul"); f.fs:SetPoint("CENTER")
  function f:SetLabel(t)
    self.fs:SetText(t or ""); self:SetWidth(math.max(18, self.fs:GetStringWidth() + 10)); self:SetHeight(16)
  end
  f:SetLabel(text)
  return f
end

------------------------------------------------------------------------ EditBox
function W.EditBox(parent, width, placeholder, numeric)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetWidth(width or 160); e:SetHeight(22)
  e:SetAutoFocus(false)
  e:SetFont(Theme.fonts.body, Theme:Size("body"))
  e:SetTextColor(Theme:Color("text"))
  e:SetTextInsets(6, 6, 2, 2)
  if numeric then e:SetNumeric(true) end
  Theme:ApplyPanel(e, "bg", 1)
  e.ph = Theme:Text(e, "body", "textDim"); e.ph:SetPoint("LEFT", 6, 0); e.ph:SetText(placeholder or "")
  local function refreshPh(self) if (self:GetText() or "") == "" then self.ph:Show() else self.ph:Hide() end end
  e:SetScript("OnEscapePressed", function(self)
    if (self:GetText() or "") ~= "" then
      self:SetText("")
    else
      self:ClearFocus()
    end
  end)
  e:SetScript("OnEnterPressed", function(self) if self.onEnter then self.onEnter(self, self:GetText()) end self:ClearFocus() end)
  e:SetScript("OnTextChanged", function(self) refreshPh(self); if self.onChange then self.onChange(self, self:GetText()) end end)
  e:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(Theme:Color("soul")); W.focusedEdit = self end)
  e:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(Theme:Color("border")); if W.focusedEdit == self then W.focusedEdit = nil end end)
  return e
end

-- Shift-click on an item inserts its link into the focused ElTartaro edit box.
if ChatEdit_InsertLink then
  hooksecurefunc("ChatEdit_InsertLink", function(link)
    local e = W.focusedEdit
    if e and e:IsVisible() and link then e:Insert(link) end
  end)
end

------------------------------------------------------------------------ Check
function W.Check(parent, label, onToggle)
  -- flat square check (native CheckButton keeps SetChecked/GetChecked)
  local c = CreateFrame("CheckButton", nil, parent)
  c:SetWidth(16); c:SetHeight(16)
  Theme:ApplyPanel(c, "bg", 1, "borderHi")
  local fill = c:CreateTexture(nil, "ARTWORK"); fill:SetTexture(Theme.WHITE)
  fill:SetPoint("TOPLEFT", 3, -3); fill:SetPoint("BOTTOMRIGHT", -3, 3); fill:SetVertexColor(Theme:Color("soul"))
  c:SetCheckedTexture(fill)
  local hl = c:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(Theme.WHITE); hl:SetAllPoints(); hl:SetVertexColor(1, 1, 1, 0.08)
  c.label = Theme:Text(c, "body", "text"); c.label:SetPoint("LEFT", c, "RIGHT", 7, 0); c.label:SetText(label or "")
  c:SetHitRectInsets(0, -math.max(40, c.label:GetStringWidth() + 10), 0, 0)
  c:SetScript("OnClick", function(self) if onToggle then onToggle(self, self:GetChecked() and true or false) end end)
  function c:SetValue(v) self:SetChecked(v and true or false) end
  function c:GetValue() return self:GetChecked() and true or false end
  return c
end

------------------------------------------------------------------------ Cycle (dropdown alternative, taint free)
-- options = { { value = x, label = "..." }, ... }; left click → next, right click → previous, wheel scrolls.
function W.Cycle(parent, options, onChange, width, prefix)
  local b = W.Button(parent, "", "ghost", width or 140, 22)
  b.options, b.index, b.prefix = options or {}, 1, prefix
  function b:Refresh()
    local o = self.options[self.index]
    self:SetLabel((self.prefix and (self.prefix .. ": ") or "") .. (o and o.label or "-") .. "  |cff8a93a3>|r")
  end
  function b:SetOptions(opts, keepValue)
    local cur = keepValue and self:GetValue()
    self.options, self.index = opts or {}, 1
    if cur ~= nil then self:SetValue(cur, true) end
    self:Refresh()
  end
  function b:GetValue() local o = self.options[self.index]; return o and o.value end
  function b:SetValue(v, silent)
    for i, o in ipairs(self.options) do if o.value == v then self.index = i end end
    self:Refresh()
    if not silent and onChange then onChange(self, self:GetValue()) end
  end
  b.onClick = function(self, button)
    if #self.options == 0 then return end
    if #self.options > 6 then
      W.Menu(self, self.options, function(v) self:SetValue(v) end, { current = self:GetValue() })
      return
    end
    local step = (button == "RightButton") and -1 or 1
    self.index = (self.index - 1 + step) % #self.options + 1
    self:Refresh()
    if onChange then onChange(self, self:GetValue()) end
  end
  b:EnableMouseWheel(true)
  b:SetScript("OnMouseWheel", function(self, delta)
    if #self.options == 0 then return end
    self.index = ns.Util.Clamp(self.index - delta, 1, #self.options)
    self:Refresh()
    if onChange then onChange(self, self:GetValue()) end
  end)
  b:Refresh()
  return b
end

------------------------------------------------------------------------ Menu (popup list)
-- items = { { label, value | func } }. opts = { current = value, minWidth = n } (optional).
-- More than MENU_ROWS items scroll with the mouse wheel.
local menu
local MENU_ROWS, MENU_ROW_H = 16, 20
local function drawMenu()
  local items, offset = menu.items, menu.offset
  local width = math.max(160, menu.minWidth or 0)
  for i = 1, MENU_ROWS do
    local b = menu.buttons[i]
    local it = items[offset + i]
    if not b then
      b = CreateFrame("Button", nil, menu)
      b:SetHeight(MENU_ROW_H)
      b.hl = Theme:Solid(b, "panelHi", 1, "BACKGROUND"); b.hl:SetAllPoints(); b.hl:Hide()
      b.mark = Theme:Solid(b, "soul", 1, "ARTWORK"); b.mark:SetWidth(2); b.mark:SetPoint("TOPLEFT"); b.mark:SetPoint("BOTTOMLEFT")
      b.fs = Theme:Text(b, "body", "text"); b.fs:SetPoint("LEFT", 10, 0)
      b:SetScript("OnEnter", function(self) self.hl:Show() end)
      b:SetScript("OnLeave", function(self) self.hl:Hide() end)
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", 2, -2 - (i - 1) * MENU_ROW_H); b:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * MENU_ROW_H)
      menu.buttons[i] = b
    end
    if it then
      local isCurrent = menu.current ~= nil and it.value == menu.current
      b.fs:SetText(it.label)
      b.fs:SetTextColor(Theme:Color(isCurrent and "soul" or "text"))
      if isCurrent then b.mark:Show() else b.mark:Hide() end
      width = math.max(width, b.fs:GetStringWidth() + 30)
      b:SetScript("OnClick", function()
        menu:Hide()
        if it.func then it.func() elseif menu.onPick then menu.onPick(it.value) end
      end)
      b:Show()
    else
      b:Hide()
    end
  end
  menu:SetWidth(width)
  if #items > MENU_ROWS then
    menu.more:SetText(format("%d-%d / %d", offset + 1, math.min(#items, offset + MENU_ROWS), #items)); menu.more:Show()
  else
    menu.more:Hide()
  end
end

function W.Menu(anchor, items, onPick, opts)
  if not menu then
    menu = CreateFrame("Frame", "ElTartaroMenu", UIParent)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetToplevel(true)
    Theme:ApplyPanel(menu, "panel", 0.99, "soul")
    menu:EnableMouse(true)
    menu:EnableMouseWheel(true)
    menu.buttons = {}
    menu.more = Theme:Text(menu, "tiny", "textDim"); menu.more:SetPoint("BOTTOMRIGHT", -6, 4)
    menu:SetScript("OnMouseWheel", function(self, delta)
      local max = math.max(0, #self.items - MENU_ROWS)
      self.offset = math.max(0, math.min(max, self.offset - delta * 3))
      drawMenu()
    end)
    tinsert(UISpecialFrames, "ElTartaroMenu")
  end
  opts = opts or {}
  menu.items, menu.onPick, menu.current, menu.offset = items or {}, onPick, opts.current, 0
  menu.minWidth = opts.minWidth or (anchor and anchor.GetWidth and anchor:GetWidth()) or 160
  if menu.current ~= nil then
    for i, it in ipairs(menu.items) do
      if it.value == menu.current and i > MENU_ROWS then menu.offset = math.min(i - 1, #menu.items - MENU_ROWS) end
    end
  end
  drawMenu()
  local rows = math.min(#menu.items, MENU_ROWS)
  menu:SetHeight(4 + rows * MENU_ROW_H + (#menu.items > MENU_ROWS and 14 or 0))
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  menu:Show()
  return menu
end

------------------------------------------------------------------------ Dropdown (button + popup list)
-- values = { [value] = label }, order = { value, ... } (optional; sorted by label otherwise).
function W.Dropdown(parent, width, values, order, onChange)
  local d = W.Button(parent, "", "ghost", width or 200, 24)
  d.fs:ClearAllPoints(); d.fs:SetPoint("LEFT", 8, 0); d.fs:SetPoint("RIGHT", -24, 0); d.fs:SetJustifyH("LEFT")
  d.arrow = Theme:Text(d, "small", "soul"); d.arrow:SetPoint("RIGHT", -8, 0); d.arrow:SetText("v")
  function d:SetList(vals, ord)
    self.items = {}
    if ord then
      for _, v in ipairs(ord) do if vals[v] ~= nil then self.items[#self.items + 1] = { value = v, label = tostring(vals[v]) } end end
    else
      for v, label in pairs(vals or {}) do self.items[#self.items + 1] = { value = v, label = tostring(label) } end
      table.sort(self.items, function(a, b) return a.label < b.label end)
    end
    self:SetValue(self.value, true)
  end
  function d:SetValue(v, silent)
    self.value = v
    local label
    for _, it in ipairs(self.items or {}) do if it.value == v then label = it.label end end
    self:SetLabel(label or "-")
    if not silent and onChange then onChange(self, v) end
  end
  function d:GetValue() return self.value end
  d.onClick = function(self)
    if #(self.items or {}) == 0 then return end
    W.Menu(self, self.items, function(v) self:SetValue(v) end, { current = self.value, minWidth = self:GetWidth() })
  end
  d:SetList(values or {}, order)
  return d
end

------------------------------------------------------------------------ TextArea (multi-line edit box with scroll)
function W.TextArea(parent, width, height, placeholder)
  local box = CreateFrame("Frame", nil, parent)
  box:SetWidth(width or 300); box:SetHeight(height or 100)
  Theme:ApplyPanel(box, "bg", 1)
  local sf = CreateFrame("ScrollFrame", nil, box)
  sf:SetPoint("TOPLEFT", 7, -6); sf:SetPoint("BOTTOMRIGHT", -16, 6)
  local e = CreateFrame("EditBox", nil, sf)
  e:SetMultiLine(true); e:SetAutoFocus(false)
  e:SetFont(Theme.fonts.body, Theme:Size("body"))
  e:SetTextColor(Theme:Color("text"))
  e:SetWidth(math.max(10, (width or 300) - 24)); e:SetHeight(20)
  sf:SetScrollChild(e)
  box.edit, box.scroll = e, sf

  local bar = CreateFrame("Slider", nil, box)
  bar:SetOrientation("VERTICAL"); bar:SetWidth(6)
  bar:SetPoint("TOPRIGHT", -4, -6); bar:SetPoint("BOTTOMRIGHT", -4, 6)
  bar:SetThumbTexture(Theme.WHITE)
  local thumb = bar:GetThumbTexture(); thumb:SetVertexColor(Theme:Color("borderHi")); thumb:SetWidth(6); thumb:SetHeight(30)
  bar:SetMinMaxValues(0, 0); bar:SetValue(0); bar:Hide()
  bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
  local function range()
    local max = math.max(0, e:GetHeight() - sf:GetHeight())
    bar:SetMinMaxValues(0, max)
    if max > 0 then bar:Show() else bar:Hide() end
    return max
  end
  sf:SetScript("OnScrollRangeChanged", function() range() end)
  sf:SetScript("OnSizeChanged", function(_, w) if w and w > 10 then e:SetWidth(w) end; range() end)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(_, delta)
    local max = range()
    bar:SetValue(math.max(0, math.min(max, sf:GetVerticalScroll() - delta * 28)))
  end)
  e:SetScript("OnCursorChanged", function(_, _, y, _, h)
    local top, view, cur = -y, sf:GetHeight(), sf:GetVerticalScroll()
    if top < cur then bar:SetValue(top) elseif top + h > cur + view then bar:SetValue(math.min(range(), top + h - view)) end
  end)

  box.ph = Theme:Text(box, "body", "textDim"); box.ph:SetPoint("TOPLEFT", 8, -7); box.ph:SetText(placeholder or "")
  e:SetScript("OnTextChanged", function(self)
    if (self:GetText() or "") == "" then box.ph:Show() else box.ph:Hide() end
    sf:UpdateScrollChildRect(); range()
    if box.onChange then box.onChange(box, self:GetText()) end
  end)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEditFocusGained", function() box:SetBackdropBorderColor(Theme:Color("soul")); W.focusedEdit = e end)
  e:SetScript("OnEditFocusLost", function() box:SetBackdropBorderColor(Theme:Color("border")); if W.focusedEdit == e then W.focusedEdit = nil end end)
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function() e:SetFocus() end)

  function box:SetText(t) e:SetText(t or "") end
  function box:GetText() return e:GetText() end
  function box:SetFocus() e:SetFocus() end
  function box:HighlightText() e:HighlightText() end
  return box
end

------------------------------------------------------------------------ Field (caption + control, used by forms)
function W.Caption(parent, text)
  local fs = Theme:Text(parent, "small", "textDim")
  fs:SetText(text or "")
  return fs
end

------------------------------------------------------------------------ ProgressBar
function W.ProgressBar(parent, colorKey, height)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetHeight(height or 14)
  bar:SetStatusBarTexture(Theme.WHITE)
  bar:SetStatusBarColor(Theme:Color(colorKey or "soul"))
  bar:SetMinMaxValues(0, 1); bar:SetValue(0)
  bar.bg = Theme:Solid(bar, "bg", 1, "BACKGROUND"); bar.bg:SetAllPoints()
  bar.gloss = Theme:Gradient(bar, "VERTICAL", "shadow", 0, "text", 0.14, "OVERLAY")
  bar.gloss:SetPoint("TOPLEFT"); bar.gloss:SetPoint("BOTTOMRIGHT")
  bar.fs = Theme:Text(bar, "small", "text"); bar.fs:SetPoint("CENTER"); bar.fs:SetJustifyH("CENTER")
  function bar:SetProgress(cur, max, text)
    max = (max and max > 0) and max or 1
    self:SetMinMaxValues(0, max); self:SetValue(math.min(cur or 0, max))
    self.fs:SetText(text or format("%d / %d", cur or 0, max))
  end
  return bar
end

------------------------------------------------------------------------ Tabs (sub-views inside a module tab)
-- Segmented control: flat labels, the active one gets a soul underline (modern "pill" tabs).
function W.Tabs(parent, defs, onSelect)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(26)
  row.buttons = {}
  local x = 0
  for i, d in ipairs(defs) do
    local b = CreateFrame("Button", nil, row)
    b:SetWidth(d.width or 120); b:SetHeight(26)
    b:SetPoint("LEFT", x, 0)
    x = x + (d.width or 120) + 2
    b.bg = Theme:Solid(b, "panelHi", 1, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetAlpha(0)
    b.fs = Theme:Text(b, "body", "textDim"); b.fs:SetPoint("CENTER"); b.fs:SetJustifyH("CENTER"); b.fs:SetText(d.label or "")
    b.under = Theme:Solid(b, "soul", 1, "ARTWORK"); b.under:SetHeight(2)
    b.under:SetPoint("BOTTOMLEFT", 6, 0); b.under:SetPoint("BOTTOMRIGHT", -6, 0); b.under:Hide()
    b.key = d.key
    b.tooltip = d.tooltip
    b:SetScript("OnClick", function() row:Select(d.key) end)
    b:SetScript("OnEnter", function(self)
      if row.current ~= self.key then self.bg:SetAlpha(0.6) end
      if self.tooltip then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(self.tooltip, 1, 1, 1, 1, true); GameTooltip:Show() end
    end)
    b:SetScript("OnLeave", function(self) if row.current ~= self.key then self.bg:SetAlpha(0) end; GameTooltip:Hide() end)
    function b:SetActive(on)
      self.bg:SetAlpha(on and 1 or 0)
      if on then self.under:Show() else self.under:Hide() end
      self.fs:SetTextColor(Theme:Color(on and "text" or "textDim"))
    end
    function b:SetLabel(t) self.fs:SetText(t or "") end
    row.buttons[i] = b
  end
  row:SetWidth(math.max(1, x))
  function row:Select(key)
    for _, b in ipairs(self.buttons) do b:SetActive(b.key == key) end
    self.current = key
    if onSelect then onSelect(key) end
  end
  return row
end

------------------------------------------------------------------------ Segments (2.6)
-- Subvistas de una pestaña fusionada: una cápsula con botones; el activo se rellena en dorado.
function W.Segments(parent, defs, onSelect)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(32)
  Theme:ApplyPanel(row, "panel", 1, "border")
  row.buttons = {}
  local x = 3
  for i, d in ipairs(defs) do
    local b = CreateFrame("Button", nil, row)
    b:SetWidth(d.width or 130); b:SetHeight(26)
    b:SetPoint("LEFT", x, 0)
    x = x + (d.width or 130) + 2
    b.bg = Theme:Solid(b, "gold", 1, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetAlpha(0)
    b.hover = Theme:Solid(b, "panelHi", 1, "BORDER"); b.hover:SetAllPoints(); b.hover:Hide()
    b.fs = Theme:Text(b, "body", "textDim"); b.fs:SetPoint("CENTER"); b.fs:SetJustifyH("CENTER"); b.fs:SetText(d.label or "")
    b.key = d.key
    b:SetScript("OnClick", function() row:Select(d.key) end)
    b:SetScript("OnEnter", function(self) if row.current ~= self.key then self.hover:Show() end end)
    b:SetScript("OnLeave", function(self) self.hover:Hide() end)
    function b:SetActive(on)
      self.bg:SetAlpha(on and 0.95 or 0)
      self.hover:Hide()
      self.fs:SetTextColor(Theme:Color(on and "bg" or "textDim"))
    end
    function b:SetLabel(t) self.fs:SetText(t or "") end
    row.buttons[i] = b
  end
  row:SetWidth(math.max(1, x + 1))
  function row:Select(key)
    for _, b in ipairs(self.buttons) do b:SetActive(b.key == key) end
    self.current = key
    if onSelect then onSelect(key) end
  end
  return row
end

------------------------------------------------------------------------ ItemButton
function W.ItemButton(parent, size)
  local b = CreateFrame("Button", nil, parent)
  b:SetWidth(size or 24); b:SetHeight(size or 24)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints()
  b.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
  function b:SetItem(item)
    self.itemId = ns.Util.ItemIdFrom(item)
    local _, link, _, _, _, _, _, _, _, tex = GetItemInfo(item or 0)
    self.link = link or (self.itemId and ("item:" .. self.itemId))
    self.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
  end
  b:SetScript("OnEnter", function(self)
    if not self.link then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(self.link:match("item:[%-%d:]+") or self.link)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetScript("OnClick", function(self)
    if not self.link then return end
    local full = select(2, GetItemInfo(self.link))
    if IsShiftKeyDown() and full then ChatEdit_InsertLink(full)
    elseif IsControlKeyDown() and full then DressUpItemLink(full)
    elseif self.onClick then self.onClick(self) end
  end)
  return b
end

------------------------------------------------------------------------ ListView (virtualized rows)
-- columns = { { key = "name", label = "Segador", width = 160 (nil = flex), weight = 1.5 (share of the flex space), align = "LEFT",
--               get = function(row) return text, r, g, b end, sort = function(row) return value end }, ... }
function W.ListView(parent, columns, rowHeight)
  local lv = CreateFrame("Frame", nil, parent)
  lv.columns, lv.rowHeight, lv.data, lv.offset, lv.rows = columns, rowHeight or 20, {}, 0, {}
  Theme:ApplyPanel(lv, "card", 1)

  lv.header = CreateFrame("Frame", nil, lv)
  lv.header:SetPoint("TOPLEFT", 1, -1); lv.header:SetPoint("TOPRIGHT", -15, -1); lv.header:SetHeight(20)
  lv.header.bg = Theme:Solid(lv.header, "panelHi", 1); lv.header.bg:SetAllPoints()
  lv.header.line = Theme:Solid(lv.header, "border", 1, "ARTWORK"); lv.header.line:SetHeight(1)
  lv.header.line:SetPoint("BOTTOMLEFT"); lv.header.line:SetPoint("BOTTOMRIGHT")
  lv.headers = {}
  for i, col in ipairs(columns) do
    local h = CreateFrame("Button", nil, lv.header)
    h:SetHeight(20)
    h.fs = Theme:Text(h, "small", "textDim"); h.fs:SetPoint("LEFT", 4, 0); h.fs:SetPoint("RIGHT", -4, 0)
    h.fs:SetJustifyH(col.align or "LEFT"); h.fs:SetText(col.label or "")
    h:SetScript("OnClick", function()
      if lv.sortCol == i then lv.sortAsc = not lv.sortAsc else lv.sortCol, lv.sortAsc = i, true end
      lv:Refresh()
    end)
    h:SetScript("OnEnter", function() if lv.sortCol ~= i then h.fs:SetTextColor(Theme:Color("text")) end end)
    h:SetScript("OnLeave", function() if lv.sortCol ~= i then h.fs:SetTextColor(Theme:Color("textDim")) end end)
    lv.headers[i] = h
  end

  lv.slider = CreateFrame("Slider", nil, lv)
  lv.slider:SetOrientation("VERTICAL")
  lv.slider:SetPoint("TOPRIGHT", -1, -21); lv.slider:SetPoint("BOTTOMRIGHT", -1, 1); lv.slider:SetWidth(14)
  lv.slider.bg = Theme:Solid(lv.slider, "bg", 1); lv.slider.bg:SetAllPoints()
  lv.slider:SetThumbTexture(Theme.WHITE)
  local thumb = lv.slider:GetThumbTexture()
  thumb:SetVertexColor(Theme:Color("border")); thumb:SetWidth(12); thumb:SetHeight(28)
  lv.slider:SetMinMaxValues(0, 0); lv.slider:SetValueStep(1); lv.slider:SetValue(0)
  lv.slider:SetScript("OnValueChanged", function(_, v)
    v = math.floor(v + 0.5)
    if v ~= lv.offset then lv.offset = v; lv:Draw() end
  end)
  lv:EnableMouseWheel(true)
  lv:SetScript("OnMouseWheel", function(_, delta) lv.slider:SetValue(lv.offset - delta * 3) end)

  lv.empty = Theme:Text(lv, "body", "textDim"); lv.empty:SetPoint("CENTER", 0, -10); lv.empty:SetText(L["Nothing to show."])

  function lv:Layout()
    local width = self:GetWidth() - 16
    local fixed, flex = 0, 0
    for _, col in ipairs(self.columns) do if col.width then fixed = fixed + col.width else flex = flex + (col.weight or 1) end end
    local unit = flex > 0 and (width - fixed) / flex or 0
    local x = 0
    self.colX = {}
    for i, col in ipairs(self.columns) do
      local w = col.width or math.max(40, unit * (col.weight or 1))
      self.colX[i] = { x = x, w = w }
      local h = self.headers[i]
      h:ClearAllPoints(); h:SetPoint("LEFT", self.header, "LEFT", x, 0); h:SetWidth(w)
      x = x + w
    end
    local visible = math.max(1, math.floor((self:GetHeight() - 22) / self.rowHeight))
    for i = 1, visible do
      local r = self.rows[i] or self:NewRow(i)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 1, -21 - (i - 1) * self.rowHeight); r:SetPoint("TOPRIGHT", -15, -21 - (i - 1) * self.rowHeight)
      for c, fs in ipairs(r.cells) do
        local cx = self.colX[c]
        -- fixed height = one line: long texts end in "..." instead of wrapping into the next row
        fs:ClearAllPoints(); fs:SetPoint("LEFT", r, "LEFT", cx.x + 4, 0); fs:SetWidth(cx.w - 8); fs:SetHeight(self.rowHeight)
      end
    end
    for i = visible + 1, #self.rows do self.rows[i]:Hide() end
    self.visible = visible
    self:Draw()
  end

  function lv:NewRow(i)
    local r = CreateFrame("Button", nil, self)
    r:SetHeight(self.rowHeight)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.zebra = Theme:Solid(r, "text", i % 2 == 0 and 0.025 or 0, "BACKGROUND"); r.zebra:SetAllPoints()
    r.hl = Theme:Solid(r, "soul", 0.08, "BORDER"); r.hl:SetAllPoints(); r.hl:Hide()
    r.sel = Theme:Solid(r, "soul", 0.16, "BORDER"); r.sel:SetAllPoints(); r.sel:Hide()
    r.selBar = Theme:Solid(r, "soul", 1, "ARTWORK"); r.selBar:SetWidth(2)
    r.selBar:SetPoint("TOPLEFT"); r.selBar:SetPoint("BOTTOMLEFT"); r.selBar:Hide()
    r.cells = {}
    for c, col in ipairs(self.columns) do
      local fs = Theme:Text(r, col.font or "body", "text")
      fs:SetJustifyH(col.align or "LEFT")
      r.cells[c] = fs
    end
    r:SetScript("OnEnter", function(row)
      row.hl:Show()
      if lv.onRowEnter and row.data then lv.onRowEnter(row.data, row) end
    end)
    r:SetScript("OnLeave", function(row) row.hl:Hide(); GameTooltip:Hide() end)
    r:SetScript("OnClick", function(row, button)
      if not row.data then return end
      lv.selected = row.data
      lv:Draw()
      if lv.onRowClick then lv.onRowClick(row.data, button, row) end
    end)
    self.rows[i] = r
    return r
  end

  function lv:SetData(data)
    self.data = data or {}
    self:Refresh()
  end

  function lv:Refresh()
    for i, h in ipairs(self.headers) do
      local c = self.columns[i]
      local lbl = c.label or ""
      if self.sortCol == i then
        h.fs:SetText(lbl .. (self.sortAsc and " ^" or " v"))
        h.fs:SetTextColor(Theme:Color("soul"))
      else
        h.fs:SetText(lbl)
        h.fs:SetTextColor(Theme:Color("textDim"))
      end
    end
    local col = self.sortCol and self.columns[self.sortCol]
    if col then
      local key = col.sort or function(row) return (col.get and (col.get(row))) or row[col.key] end
      local asc = self.sortAsc
      table.sort(self.data, function(a, b)
        local x, y = key(a), key(b)
        if type(x) ~= type(y) then x, y = tostring(x), tostring(y) end
        if x == nil or y == nil then return false end
        if asc then return x < y else return x > y end
      end)
    end
    local maxOffset = math.max(0, #self.data - (self.visible or 1))
    self.slider:SetMinMaxValues(0, maxOffset)
    if self.offset > maxOffset then self.offset = maxOffset end
    self.slider:SetValue(self.offset)
    self:Draw()
  end

  function lv:Draw()
    if not self.visible then return end
    for i = 1, self.visible do
      local r = self.rows[i]
      local row = self.data[self.offset + i]
      r.data = row
      if row then
        for c, colDef in ipairs(self.columns) do
          local text, cr, cg, cb
          if colDef.get then text, cr, cg, cb = colDef.get(row) else text = row[colDef.key] end
          r.cells[c]:SetText(text ~= nil and tostring(text) or "")
          if cr then r.cells[c]:SetTextColor(cr, cg, cb) else r.cells[c]:SetTextColor(Theme:Color("text")) end
        end
        if self.selected == row then r.sel:Show(); r.selBar:Show() else r.sel:Hide(); r.selBar:Hide() end
        r:Show()
      else
        r:Hide()
      end
    end
    if #self.data == 0 then self.empty:Show() else self.empty:Hide() end
  end

  lv:SetScript("OnSizeChanged", function(self) self:Layout() end)
  lv:SetScript("OnShow", function(self) self:Layout() end)
  return lv
end
