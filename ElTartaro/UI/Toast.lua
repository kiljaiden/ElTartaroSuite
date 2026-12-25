--[[ UI/Toast.lua — small notifications at the top of the screen ("Has recibido 10 EC", "Nueva misión"...).
  TT.UI:Toast(text, colorKey, icon). Up to 3 stacked, each visible 5 s, then fades (short OnUpdate animation only).
]]
local _, ns = ...
local TT = ns.TT
local UI, Theme = TT.UI, TT.Theme

local pool, active = {}, {}
local MAX, LIFE, FADE = 3, 5, 0.6

local function layout()
  for i, f in ipairs(active) do
    f:ClearAllPoints()
    f:SetPoint("TOP", UIParent, "TOP", 0, -120 - (i - 1) * 46)
  end
end

local function release(f)
  f:Hide()
  f:SetScript("OnUpdate", nil)
  for i, x in ipairs(active) do if x == f then table.remove(active, i) break end end
  pool[#pool + 1] = f
  layout()
end

local function acquire()
  local f = table.remove(pool)
  if f then return f end
  f = CreateFrame("Frame", nil, UIParent)
  f:SetFrameStrata("DIALOG")
  f:SetWidth(320); f:SetHeight(40)
  Theme:ApplyPanel(f, "panel", 0.96, "soul")
  f.bar = Theme:Solid(f, "soul", 1, "ARTWORK"); f.bar:SetPoint("TOPLEFT", 1, -1); f.bar:SetPoint("BOTTOMLEFT", 1, 1); f.bar:SetWidth(3)
  f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetWidth(26); f.icon:SetHeight(26); f.icon:SetPoint("LEFT", 10, 0)
  f.text = Theme:Text(f, "body", "text"); f.text:SetPoint("LEFT", f.icon, "RIGHT", 8, 0); f.text:SetPoint("RIGHT", -10, 0)
  f:EnableMouse(true)
  f:SetScript("OnMouseUp", function(self) release(self) end)
  return f
end

function UI:Toast(text, colorKey, icon)
  if TT.db and not TT.db.profile.toasts then return end
  if #active >= MAX then release(active[1]) end
  local f = acquire()
  f.bar:SetTexture(Theme:Color(colorKey or "soul"))
  f:SetBackdropBorderColor(Theme:Color(colorKey or "soul"))
  f.icon:SetTexture(icon or "Interface\\Icons\\Spell_Shadow_SoulLeech_3")
  f.text:SetText(text)
  f:SetAlpha(1)
  f:Show()
  active[#active + 1] = f
  layout()
  Theme:PlaySound("igMiniMapOpen")
  f.gen = (f.gen or 0) + 1
  local gen = f.gen
  TT:ScheduleTimer(function()
    if not f:IsShown() or f.gen ~= gen then return end
    local elapsed = 0
    f:SetScript("OnUpdate", function(self, dt)
      elapsed = elapsed + dt
      self:SetAlpha(math.max(0, 1 - elapsed / FADE))
      if elapsed >= FADE then release(self) end
    end)
  end, LIFE)
end
