--[[ UI/Dialogs.lua — modal windows with the "Centro de mando" look (2.1: no more AceGUI frames or StaticPopups).
  TT.UI:Form{ title, icon, width, fields = { { key, type, label, value, values, order, width, full, lines } }, submit,
              onSubmit(values) -> ok, err }
    field types: "text", "number", "multiline", "select", "check", "label", "heading"
    Fields flow left to right; "full", "heading", "label" and "multiline" take the whole row.
  TT.UI:Confirm(text, onAccept)       TT.UI:Prompt(text, default, onAccept(text))
  TT.UI:CopyBox(title, text, onAccept, acceptLabel)
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Theme = TT.Theme
local UI = TT.UI
local W = UI.W

local PAD = 18
local HEADER_H, FOOTER_H = 44, 48
local GAP_X, GAP_Y = 14, 12

------------------------------------------------------------------------ shell
local count = 0
local open = {}

--- Bare modal window: header (icon, title, X), body, footer (status text + buttons on the right).
local function Shell(width, name)
  count = count + 1
  name = name or ("ElTartaroDialog" .. count)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetWidth(width or 460); f:SetHeight(200)
  f:SetPoint("CENTER", 0, 60)
  f:SetFrameStrata("DIALOG"); f:SetToplevel(true)
  f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
  Theme:ApplyPanel(f, "bg", 0.98, "borderHi")
  Theme:Shadow(f, 8)
  Theme:Grain(f, 0.05, "BACKGROUND")
  tinsert(UISpecialFrames, name)

  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT", 1, -1); head:SetPoint("TOPRIGHT", -1, -1); head:SetHeight(HEADER_H)
  Theme:ApplyPanel(head, "panel", 1, "panel")
  head.grad = Theme:Gradient(head, "HORIZONTAL", "soul", 0.12, "panel", 0, "BORDER"); head.grad:SetAllPoints()
  head.line = Theme:AccentLine(head, "soul", 1); head.line:SetPoint("BOTTOMLEFT"); head.line:SetPoint("BOTTOMRIGHT")
  head:EnableMouse(true); head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() f:StartMoving() end)
  head:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
  f.icon = head:CreateTexture(nil, "ARTWORK"); f.icon:SetWidth(24); f.icon:SetHeight(24); f.icon:SetPoint("LEFT", 14, 0)
  f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); f.icon:Hide()
  f.title = Theme:Text(head, "title", "text"); f.title:SetPoint("LEFT", 16, 0); f.title:SetPoint("RIGHT", -44, 0)
  local close = W.Button(head, "X", "subtle", 26, 26, function() f:Hide() end)
  close:SetPoint("RIGHT", -10, 0)
  f.head = head

  local foot = CreateFrame("Frame", nil, f)
  foot:SetPoint("BOTTOMLEFT", 1, 1); foot:SetPoint("BOTTOMRIGHT", -1, 1); foot:SetHeight(FOOTER_H)
  Theme:ApplyPanel(foot, "panel", 1, "panel")
  foot.line = Theme:Solid(foot, "border", 1, "ARTWORK"); foot.line:SetHeight(1)
  foot.line:SetPoint("TOPLEFT"); foot.line:SetPoint("TOPRIGHT")
  f.status = Theme:Text(foot, "small", "textDim"); f.status:SetPoint("LEFT", PAD, 0)
  f.foot, f.buttons = foot, {}

  f.body = CreateFrame("Frame", nil, f)
  f.body:SetPoint("TOPLEFT", head, "BOTTOMLEFT", PAD, -PAD)
  f.body:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", -PAD, PAD)

  function f:SetTitle(text, icon)
    self.title:SetText(text or "El Tártaro")
    self.title:ClearAllPoints()
    if icon then
      self.icon:SetTexture(icon); self.icon:Show()
      self.title:SetPoint("LEFT", self.icon, "RIGHT", 10, 0)
    else
      self.icon:Hide()
      self.title:SetPoint("LEFT", 16, 0)
    end
    self.title:SetPoint("RIGHT", -44, 0)
  end
  function f:SetStatus(text, colorKey)
    self.status:SetText(text or "")
    self.status:SetTextColor(Theme:Color(colorKey or "textDim"))
    self.status:SetPoint("RIGHT", self.buttons[#self.buttons] or self.foot, "LEFT", -10, 0)
  end
  --- Buttons are added from right to left.
  function f:AddButton(text, kind, bw, onClick)
    local b = W.Button(self.foot, text, kind, bw or 120, 28, onClick)
    local prev = self.buttons[#self.buttons]
    if prev then b:SetPoint("RIGHT", prev, "LEFT", -8, 0) else b:SetPoint("RIGHT", -PAD + 4, 0) end
    self.buttons[#self.buttons + 1] = b
    return b
  end
  function f:SetBodyHeight(h)
    local maxH = math.floor((UIParent:GetHeight() or 768) * 0.86)
    self:SetHeight(math.min(maxH, HEADER_H + FOOTER_H + 2 * PAD + h + 2))
  end
  f:SetScript("OnShow", function() Theme:PlaySound("igMainMenuOpen") end)
  f:SetScript("OnHide", function(self)
    Theme:PlaySound("igMainMenuClose")
    if self.onHide then self.onHide(self) end
  end)
  return f
end
UI.DialogShell = Shell

------------------------------------------------------------------------ form
local function captioned(parent, text, ctrl, ctrlH)
  local holder = CreateFrame("Frame", nil, parent)
  holder.caption = W.Caption(holder, text); holder.caption:SetPoint("TOPLEFT", 1, 0); holder.caption:SetPoint("RIGHT")
  ctrl:SetParent(holder)
  ctrl:ClearAllPoints(); ctrl:SetPoint("TOPLEFT", 0, -16); ctrl:SetPoint("RIGHT")
  holder.ctrl = ctrl
  holder.h = 16 + ctrlH
  return holder
end

function UI:Form(def)
  local width = math.max(380, def.width or 460)
  local f = Shell(width)
  f:SetTitle(def.title, def.icon)
  local values, edits = {}, {}
  local cw = width - 2 * PAD - 12
  local half = math.floor((cw - GAP_X) / 2)

  local scroll = W.Scroll(f.body)
  scroll:SetAllPoints()
  local page = scroll.child
  page:SetWidth(cw)

  local function submit()
    local ok, err = true, nil
    if def.onSubmit then ok, err = def.onSubmit(values) end
    if ok == false then
      f:SetStatus(tostring(err or L["Check the form."]), "blood")
    else
      f:Hide()
    end
  end

  local x, y, rowH = 0, 0, 0
  local function newRow() if x > 0 then y = y + rowH + GAP_Y; x, rowH = 0, 0 end end
  local function place(holder, w, h, full)
    if full then newRow(); w = cw end
    if x > 0 and x + w > cw + 1 then newRow() end
    holder:SetParent(page)
    holder:ClearAllPoints(); holder:SetPoint("TOPLEFT", page, "TOPLEFT", x, -y)
    holder:SetWidth(w); holder:SetHeight(h)
    x = x + w + GAP_X
    rowH = math.max(rowH, h)
    if full then newRow() end
  end

  for _, fd in ipairs(def.fields or {}) do
    local t = fd.type or "text"
    if fd.key then values[fd.key] = fd.value end
    if t == "heading" then
      local s = W.Section(page, fd.label)
      if y > 0 or x > 0 then newRow(); y = y + 4 end
      place(s, cw, 22, true)
    elseif t == "label" then
      local holder = CreateFrame("Frame", nil, page)
      local fs = Theme:Text(holder, "body", "textDim"); fs:SetPoint("TOPLEFT"); fs:SetWidth(cw); fs:SetJustifyV("TOP")
      fs:SetText(fd.label or "")
      place(holder, cw, math.max(16, fs:GetStringHeight() + 2), true)
    elseif t == "multiline" then
      local h = (fd.lines or 5) * 14 + 14
      local area = W.TextArea(page, cw, h)
      area:SetText(fd.value or "")
      area.onChange = function(_, text) values[fd.key] = text end
      local holder = captioned(page, fd.label, area, h)
      area:SetHeight(h)
      place(holder, cw, holder.h, true)
    elseif t == "select" then
      local w = fd.full and cw or math.min(cw, fd.width or half)
      local dd = W.Dropdown(page, w, fd.values or {}, fd.order, function(_, v) values[fd.key] = v end)
      if fd.value ~= nil then dd:SetValue(fd.value, true) end
      local holder = captioned(page, fd.label, dd, 24)
      place(holder, w, holder.h, fd.full)
    elseif t == "search" then
      -- Text box with suggestions: typing filters fd.candidates (list of names) and shows the matches below.
      local w = fd.full and cw or math.min(cw, fd.width or half)
      local e = W.EditBox(page, w, fd.placeholder or "")
      e:SetHeight(26)
      local picking = false
      local function hideSuggestions()
        if e.menu and e.menu.owner == e then e.menu:Hide() end
      end
      local function suggest(text)
        local q = string.lower(ns.Util.Trim(text or ""))
        if q == "" or W.focusedEdit ~= e then return hideSuggestions() end
        local starts, contains = {}, {}
        for _, name in ipairs(fd.candidates or {}) do
          local low = string.lower(name)
          if low == q then return hideSuggestions() end
          local at = string.find(low, q, 1, true)
          if at == 1 then starts[#starts + 1] = name elseif at then contains[#contains + 1] = name end
        end
        table.sort(starts); table.sort(contains)
        local items = {}
        for _, n in ipairs(starts) do items[#items + 1] = { label = n, value = n } end
        for _, n in ipairs(contains) do items[#items + 1] = { label = n, value = n } end
        if #items == 0 then return hideSuggestions() end
        e.menu = W.Menu(e, items, function(v)
          picking = true; e:SetText(v); picking = false
          values[fd.key] = v
          e:ClearFocus()
        end, { minWidth = w })
        e.menu.owner = e
      end
      e:SetText(fd.value ~= nil and tostring(fd.value) or "")
      e.onChange = function(_, text)
        values[fd.key] = text
        if not picking then suggest(text) end
      end
      e:SetScript("OnEscapePressed", function(self) hideSuggestions(); self:ClearFocus() end)
      e:HookScript("OnHide", hideSuggestions)
      e.onEnter = function() hideSuggestions(); submit() end
      local holder = captioned(page, fd.label, e, 26)
      place(holder, w, holder.h, fd.full)
      edits[#edits + 1] = e
    elseif t == "button" then
      local w = math.min(cw, fd.width or 160)
      local b = W.Button(page, fd.label, fd.kind or "ghost", w, 26, function() if fd.onClick then fd.onClick(values) end end)
      b.tooltip = fd.tooltip
      place(b, w, 26, fd.full)
    elseif t == "check" then
      local holder = CreateFrame("Frame", nil, page)
      local c = W.Check(holder, fd.label, function(_, v) values[fd.key] = v end)
      c:SetPoint("LEFT", 0, 0); c:SetValue(fd.value)
      values[fd.key] = fd.value and true or false
      local w = fd.width or math.max(110, c.label:GetStringWidth() + 34)
      place(holder, math.min(cw, w), 22, fd.full)
    else -- text / number
      local w = fd.full and cw or math.min(cw, fd.width or half)
      local e = W.EditBox(page, w, fd.placeholder or "")
      e:SetHeight(26)
      e:SetText(fd.value ~= nil and tostring(fd.value) or "")
      e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
      e.onChange = function(_, text) values[fd.key] = (t == "number") and tonumber(text) or text end
      e.onEnter = function() submit() end
      local holder = captioned(page, fd.label, e, 26)
      place(holder, w, holder.h, fd.full)
      edits[#edits + 1] = e
    end
  end
  newRow()
  page:SetHeight(math.max(1, y))
  scroll:UpdateRange()

  -- Tab / Shift+Tab move between the text fields
  for i, e in ipairs(edits) do
    e:SetScript("OnTabPressed", function()
      local nextE = edits[(IsShiftKeyDown() and (i - 2) or i) % #edits + 1]
      if nextE then nextE:SetFocus() end
    end)
  end

  f:AddButton(def.submit or L["Save"], def.danger and "danger" or "primary", math.max(120, #(def.submit or L["Save"]) * 7 + 30), submit)
  f:AddButton(CANCEL, "ghost", 100, function() f:Hide() end)
  f:SetStatus(def.status or "")
  f:SetBodyHeight(y)
  f:Show()
  if edits[1] and def.focus ~= false then edits[1]:SetFocus() end
  open[#open + 1] = f
  return f, values
end

------------------------------------------------------------------------ confirm / prompt
local confirmFrame, promptFrame

function UI:Confirm(text, onAccept, acceptLabel)
  if not confirmFrame then
    local f = Shell(420, "ElTartaroConfirm")
    f:SetTitle("El Tártaro", "Interface\\Icons\\INV_Misc_QuestionMark")
    f.text = Theme:Text(f.body, "body", "text"); f.text:SetPoint("TOPLEFT"); f.text:SetPoint("TOPRIGHT"); f.text:SetJustifyV("TOP")
    f.yes = f:AddButton(YES, "primary", 110, function() local cb = f.cb; f.cb = nil; f:Hide(); if cb then cb() end end)
    f:AddButton(NO, "ghost", 100, function() f.cb = nil; f:Hide() end)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    confirmFrame = f
  end
  local f = confirmFrame
  f.cb = onAccept
  f.yes:SetLabel(acceptLabel or YES)
  f.text:SetText(text or "")
  f:SetBodyHeight(math.max(30, f.text:GetStringHeight() + 4))
  f:Show(); f:Raise()
end

function UI:Prompt(text, default, onAccept)
  if not promptFrame then
    local f = Shell(420, "ElTartaroPrompt")
    f:SetTitle("El Tártaro", "Interface\\Icons\\INV_Misc_Note_01")
    f.text = Theme:Text(f.body, "body", "text"); f.text:SetPoint("TOPLEFT"); f.text:SetPoint("TOPRIGHT"); f.text:SetJustifyV("TOP")
    f.edit = W.EditBox(f.body, 380, ""); f.edit:SetHeight(26)
    f.edit:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", 0, -10); f.edit:SetPoint("RIGHT", f.body, "RIGHT")
    f.edit:SetScript("OnEscapePressed", function() f:Hide() end)
    local function accept()
      local cb, value = f.cb, f.edit:GetText() or ""
      f.cb = nil; f:Hide()
      if cb then cb(value) end
    end
    f.edit.onEnter = accept
    f:AddButton(ACCEPT, "primary", 110, accept)
    f:AddButton(CANCEL, "ghost", 100, function() f.cb = nil; f:Hide() end)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    promptFrame = f
  end
  local f = promptFrame
  f.cb = onAccept
  f.text:SetText(text or "")
  f:SetBodyHeight(f.text:GetStringHeight() + 40)
  f:Show(); f:Raise()
  f.edit:SetText(default or "")
  f.edit:SetFocus(); f.edit:HighlightText()
end

------------------------------------------------------------------------ copy / paste box
--- Shows text in a multi-line box, selected, ready for Ctrl+C. Optional onAccept(text) adds an import button.
function UI:CopyBox(title, text, onAccept, acceptLabel)
  local f = Shell(680)
  f:SetTitle(title, onAccept and "Interface\\Icons\\INV_Misc_Note_02" or "Interface\\Icons\\INV_Scroll_03")
  local area = W.TextArea(f.body, 680 - 2 * PAD - 2, 300)
  area:SetAllPoints()
  area:SetText(text or "")
  if onAccept then
    f:AddButton(acceptLabel or L["Import"], "primary", 130, function()
      local t = area:GetText() or ""
      f:Hide()
      onAccept(t)
    end)
    f:AddButton(CANCEL, "ghost", 100, function() f:Hide() end)
    f:SetStatus(L["Paste the text and press the button."])
  else
    f:AddButton(CLOSE, "ghost", 110, function() f:Hide() end)
    f:SetStatus(L["Ctrl+C to copy."])
  end
  f:SetBodyHeight(300)
  f:Show()
  area:SetFocus()
  if not onAccept then area:HighlightText() end
  return f
end

--- Closes every open form (used when the hub closes, so no orphan windows stay on screen).
function UI:CloseDialogs()
  for _, f in ipairs(open) do if f:IsShown() then f:Hide() end end
  wipe(open)
end
