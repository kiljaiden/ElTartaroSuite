--[[ UI/Kit.lua — piezas comunes de las pestañas de El Tártaro (diseño moderno):
  Kit.Header(panel, titulo, sub)  cabecera de página con botones a la derecha (:Add(texto, tipo, ancho, fn, icono))
  Kit.Stats(parent, defs)         fila de tarjetas KPI { { caption, color, icon } } -> lista de W.Stat
  Kit.Name(name)                  nombre coloreado por clase (si está en la hermandad)
  Kit.Ago(t)                      "hace 3 h"
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Theme = TT.Theme
local UI = TT.UI
local W = UI.W

local Kit = {}
UI.Kit = Kit

function Kit.Header(panel, title, sub)
  local h = CreateFrame("Frame", nil, panel)
  h:SetPoint("TOPLEFT"); h:SetPoint("TOPRIGHT"); h:SetHeight(40)
  h.title = Theme:Text(h, "title", "text"); h.title:SetPoint("TOPLEFT", 0, -2); h.title:SetText(title or "")
  h.sub = Theme:Text(h, "small", "textDim"); h.sub:SetPoint("TOPLEFT", h.title, "BOTTOMLEFT", 0, -3); h.sub:SetText(sub or "")
  h.sub:SetPoint("RIGHT", h, "RIGHT", -360, 0)
  h.buttons = {}
  function h:Add(text, kind, width, fn, icon)
    local b = W.Button(self, text, kind or "ghost", width or 130, 28, fn)
    if icon then b:SetIcon(icon) end
    local prev = self.buttons[#self.buttons]
    if prev then b:SetPoint("RIGHT", prev, "LEFT", -8, 0) else b:SetPoint("TOPRIGHT", 0, -4) end
    self.buttons[#self.buttons + 1] = b
    return b
  end
  function h:SetSub(t) self.sub:SetText(t or "") end
  return h
end

--- Fila de KPI con el mismo ancho para cada tarjeta. Devuelve la fila (row.stats[i])
function Kit.Stats(parent, defs, height)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(height or 76)
  row.stats = {}
  for i, d in ipairs(defs) do row.stats[i] = W.Stat(row, d[1], d[2], d[3]) end
  row:SetScript("OnSizeChanged", function(self, w)
    local n, gap = #self.stats, 10
    local cw = (w - gap * (n - 1)) / n
    for i, s in ipairs(self.stats) do
      s:ClearAllPoints(); s:SetPoint("TOPLEFT", (i - 1) * (cw + gap), 0); s:SetWidth(cw); s:SetHeight(self:GetHeight())
    end
  end)
  return row
end

function Kit.Name(name)
  local m = TT.RosterCache and TT.RosterCache:Get(name)
  if m and m.classFile then return Theme:ClassHex(m.classFile, name) end
  return tostring(name or "?")
end

function Kit.Ago(t)
  if not t then return "-" end
  return format(L["hace %s"], ns.Util.Duration(time() - t))
end

--- Texto vacío grande en el centro de un panel (para estados sin datos)
function Kit.Empty(parent, text)
  local fs = Theme:Text(parent, "body", "textDim"); fs:SetPoint("CENTER"); fs:SetJustifyH("CENTER"); fs:SetText(text or "")
  fs:SetWidth(420)
  return fs
end

--- Nombres de la banda o grupo actual (normalizados, solo conectados)
function Kit.GroupNames()
  local out = {}
  local n = GetNumRaidMembers()
  if n > 0 then
    for i = 1, n do
      local name, _, _, _, _, _, _, online = GetRaidRosterInfo(i)
      if name and online then out[#out + 1] = ns.Util.NormalizeName(name) end
    end
  else
    out[1] = TT:Me()
    for i = 1, GetNumPartyMembers() do
      local name = UnitName("party" .. i)
      if name then out[#out + 1] = ns.Util.NormalizeName(name) end
    end
  end
  return out
end

--- Canal de banda o de grupo para avisos
function Kit.GroupChannel()
  if GetNumRaidMembers() > 0 then return "RAID" end
  if GetNumPartyMembers() > 0 then return "PARTY" end
end

--- Mensaje al chat con la etiqueta de El Tártaro
function Kit.Say(text, channel)
  channel = channel or Kit.GroupChannel()
  if channel then SendChatMessage("[Tártaro] " .. text, channel) else TT:Print(text) end
end
