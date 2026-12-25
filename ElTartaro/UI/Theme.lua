--[[ UI/Theme.lua — single source of colors, fonts and backdrops (docs/04-guia-estilo-ui.md).
  El Tártaro: abismo, bronce y brasa.
  Every helper keeps the 1.x signature so all modules restyle automatically.
]]
local _, ns = ...
local TT = ns.TT

local Theme = {}
TT.Theme = Theme

local function hex(h)
  return tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255
end
Theme.HexToRGB = hex

Theme.hex = {
  -- El Tártaro: negro de abismo, bronce envejecido y brasa
  bg = "0a0809", panel = "141012", panelHi = "1f191b", card = "171214", border = "33282a", borderHi = "54403a",
  text = "ece3d6", textDim = "9a8c80", soul = "e2672f", gold = "c9a15a", blood = "c8343a", harvest = "6fba62",
  warn = "e8953a", violet = "9a7cf0", sky = "4aa8d8", market = "0a0607", shadow = "000000",
}
Theme.colors = {}
for k, v in pairs(Theme.hex) do Theme.colors[k] = { hex(v) } end

Theme.fonts = {
  title = "Fonts\\MORPHEUS.TTF",
  body = "Fonts\\FRIZQT__.TTF",
  number = "Fonts\\ARIALN.TTF",
}
-- 2.5: tamaños más grandes (antes 18/13/12/10/9/12/26/34/22) y una escala del texto en Opciones > Personal.
Theme.sizes = { title = 20, subtitle = 15, body = 13, small = 12, tiny = 11, number = 14, big = 30, huge = 38, kpi = 26 }

--- Tamaño final de un tipo de texto con la escala del jugador (TT.db.profile.fontScale, 0.9 - 1.4).
function Theme:Size(kind)
  local scale = TT.db and TT.db.profile and TT.db.profile.fontScale or 1
  return math.floor((self.sizes[kind or "body"] or 13) * scale + 0.5)
end

Theme.WHITE = "Interface\\Buttons\\WHITE8X8"
Theme.flatBackdrop = {
  bgFile = Theme.WHITE, edgeFile = Theme.WHITE, tile = false, tileSize = 0, edgeSize = 1,
  insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

function Theme:Color(key) local c = self.colors[key] or self.colors.text; return c[1], c[2], c[3] end

--- Flat panel look. In 3.3.5 SetBackdrop is available on every Frame (no BackdropTemplate).
function Theme:ApplyPanel(frame, bgKey, alpha, borderKey)
  frame:SetBackdrop(self.flatBackdrop)
  local r, g, b = self:Color(bgKey or "panel")
  frame:SetBackdropColor(r, g, b, alpha or 0.96)
  frame:SetBackdropBorderColor(self:Color(borderKey or "border"))
end

function Theme:Text(parent, kind, colorKey, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  local font = ((kind == "title" or kind == "big" or kind == "huge") and self.fonts.title)
    or ((kind == "number" or kind == "kpi") and self.fonts.number) or self.fonts.body
  fs:SetFont(font, self:Size(kind))
  fs:SetTextColor(self:Color(colorKey or "text"))
  fs:SetShadowOffset(1, -1)
  fs:SetShadowColor(0, 0, 0, 0.8)
  fs:SetJustifyH("LEFT")
  return fs
end

--- Solid texture (3.3.5: SetTexture(r,g,b,a), there is no SetColorTexture).
function Theme:Solid(parent, colorKey, alpha, layer)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  local r, g, b = self:Color(colorKey)
  t:SetTexture(r, g, b, alpha or 1)
  return t
end

--- Gradient texture between two theme colors ("VERTICAL": a = bottom, b = top; "HORIZONTAL": a = left, b = right).
function Theme:Gradient(parent, orient, aKey, aAlpha, bKey, bAlpha, layer)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  t:SetTexture(self.WHITE)
  local r1, g1, b1 = self:Color(aKey)
  local r2, g2, b2 = self:Color(bKey)
  t:SetGradientAlpha(orient or "VERTICAL", r1, g1, b1, aAlpha or 1, r2, g2, b2, bAlpha or 1)
  return t
end

--- 1-2 px accent line that fades out to the right (under headers, active tabs...).
function Theme:AccentLine(parent, colorKey, height, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(self.WHITE)
  t:SetHeight(height or 2)
  local r, g, b = self:Color(colorKey or "soul")
  t:SetGradientAlpha("HORIZONTAL", r, g, b, 1, r, g, b, 0)
  return t
end

--- Soft drop shadow around a frame (a slightly larger black frame behind it).
function Theme:Shadow(frame, size)
  size = size or 6
  local s = CreateFrame("Frame", nil, frame)
  s:SetPoint("TOPLEFT", -size, size); s:SetPoint("BOTTOMRIGHT", size, -size)
  s:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 1))
  s:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16 })
  s:SetBackdropBorderColor(0, 0, 0, 0.7)
  return s
end

--- Surface used by cards: panel color with a faint top highlight.
function Theme:Card(frame, accentKey)
  self:ApplyPanel(frame, "card", 0.97)
  if not frame.erShine then
    frame.erShine = self:Gradient(frame, "VERTICAL", "card", 0, "borderHi", 0.18, "BORDER")
    frame.erShine:SetPoint("TOPLEFT", 1, -1); frame.erShine:SetPoint("TOPRIGHT", -1, -1); frame.erShine:SetHeight(26)
  end
  if not frame.erGrain then frame.erGrain = self:Grain(frame, 0.035) end
  if accentKey then
    if not frame.erAccent then
      frame.erAccent = frame:CreateTexture(nil, "ARTWORK"); frame.erAccent:SetTexture(self.WHITE)
      frame.erAccent:SetPoint("TOPLEFT", 1, -1); frame.erAccent:SetPoint("BOTTOMLEFT", 1, 1); frame.erAccent:SetWidth(2)
    end
    frame.erAccent:SetVertexColor(self:Color(accentKey))
  end
end


--- Sin texturas generadas: el grano queda desactivado (solo arte del cliente).
function Theme:Grain() return nil end

--- Óbolos con el color del bronce (modo streamer: ocultos)
function Theme:Ob(amount)
  if TT.db and TT.db.profile.streamer then return "|cff" .. self.hex.gold .. "*** ób.|r" end
  return "|cff" .. self.hex.gold .. tostring(amount) .. " ób.|r"
end

function Theme:Hex(key, text) return "|cff" .. (self.hex[key] or self.hex.text) .. tostring(text) .. "|r" end

function Theme:QualityHex(q)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
  if not c then return "ffffff" end
  return format("%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255)
end

function Theme:ClassRGB(classFile)
  local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
  if not c then return self:Color("text") end
  return c.r, c.g, c.b
end

function Theme:ClassHex(classFile, text)
  local r, g, b = self:ClassRGB(classFile)
  return format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, tostring(text))
end

--- Class icon on a texture (Glues class sheet + CLASS_ICON_TCOORDS, both exist in 3.3.5).
function Theme:SetClassIcon(tex, classFile)
  local tc = CLASS_ICON_TCOORDS and classFile and CLASS_ICON_TCOORDS[classFile]
  if tc then
    tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
  else
    tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
end

function Theme:PlaySound(name)
  if TT.db and TT.db.profile.sounds then PlaySound(name or "igMainMenuOpen") end
end
