--[[ Core/Init.lua — El Tártaro Suite.
  Crea el addon, la base de datos (AceDB "ElTartaroDB"), el registro de reductores del libro compartido, el comando
  /tartaro y el botón del minimapa. El libro (Core/Ledger.lua) se abre cuando se conoce la hermandad.
]]
local ADDON_NAME, ns = ...

local TT = LibStub("AceAddon-3.0"):NewAddon("ElTartaro",
  "AceConsole-3.0", "AceEvent-3.0", "AceTimer-3.0", "AceBucket-3.0", "AceComm-3.0", "AceSerializer-3.0")

ns.TT = TT
ns.ER = TT            -- los módulos portados de Eternal Reapers usan ns.ER
ns.Data = ns.Data or {}
_G.ElTartaro = TT     -- única global intencionada (más ElTartaroDB y SLASH_*)

local L = ns.L

TT.VERSION = GetAddOnMetadata(ADDON_NAME, "Version") or "dev"
TT.DB_VERSION = 1
TT.DEBUG = false

local defaults = {
  global = { dbVersion = 0, guilds = {} },
  profile = {
    minimap = { hide = false },
    mainFrame = { point = "CENTER", relPoint = "CENTER", x = 0, y = 0, scale = 1.0, w = 1200, h = 760 },
    sounds = true, toasts = true, streamer = false, fontScale = 1,
    cerbero = { autoOnReady = true },
    estigia = { track = true },
  },
  char = {
    profile = { spec = "", role = "DPS" },
    legendDone = {}, legendSig = {},
    estigia = { deaths = {}, raid = nil, started = nil },
    recipesSig = {},
    remindersSeen = {},
  },
}

-- Configuración compartida por defecto. El maestro de la hermandad la cambia con entradas gd.config (Trono > Opciones).
TT.DEFAULT_GUILD_CONFIG = {
  officerRankIndex = 1,
  councilRankIndex = 2,
  ob = { perBoss = 10, onTime = 5, fullRaid = 10, decayPct = 10, minBid = 10, bidStep = 5, auctionSeconds = 30,
         brokenChain = 5, allowNegative = false },
  lc = { voteSeconds = 90, minQuality = 4 },
  sr = { perPlayer = 2 },
  pg = { trialRaids = 6, votesNeeded = 3 },
}

function TT:Debug(...)
  if self.DEBUG then self:Print("|cff9a8c80[debug]|r", ...) end
end

--- "1.2.10" frente a "1.2.9" -> 1 / 0 / -1
function TT.CompareVersions(a, b)
  local function parts(v)
    local out = {}
    for n in tostring(v or ""):gmatch("%d+") do out[#out + 1] = tonumber(n) end
    return out
  end
  local pa, pb = parts(a), parts(b)
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i] or 0, pb[i] or 0
    if x ~= y then return x > y and 1 or -1 end
  end
  return 0
end

-- Reductores ------------------------------------------------------------------------------
TT.reducerParts = {}

local function composite(prefix)
  local parts = TT.reducerParts[prefix]
  return {
    reset = function(view) for _, part in ipairs(parts) do part.reset(view) end end,
    apply = function(view, e, ledger) for _, part in ipairs(parts) do part.apply(view, e, ledger) end end,
  }
end

function TT:AddReducer(prefix, reducer)
  self.reducerParts[prefix] = self.reducerParts[prefix] or {}
  table.insert(self.reducerParts[prefix], reducer)
  if self.ledger then self.ledger:RegisterReducer(prefix, composite(prefix)) end
end

TT:AddReducer("gd", {
  reset = function(view) view.config, view.configT, view.seasons = nil, nil, {} end,
  apply = function(view, e)
    if e.k == "gd.config" and type(e.p.config) == "table" and e.t >= (view.configT or 0) then
      view.config, view.configT, view.configBy = e.p.config, e.t, e.a
    elseif e.k == "gd.season" then
      view.seasons[#view.seasons + 1] = { epoch = e.ep, t = e.t, by = e.a, note = e.p.note }
    end
  end,
})

function TT:Config()
  if self.configCache then return self.configCache end
  local gd = self.ledger and self.ledger:View("gd")
  self.configCache = ns.Util.Merge(self.DEFAULT_GUILD_CONFIG, gd and gd.config)
  return self.configCache
end
function TT:InvalidateConfig() self.configCache = nil end

-- Ciclo de vida -----------------------------------------------------------------------------

function TT:OnInitialize()
  self.db = LibStub("AceDB-3.0"):New("ElTartaroDB", defaults, true)
  self.db.global.dbVersion = self.DB_VERSION
  self:RegisterChatCommand("tartaro", "SlashCommand")
  self:RegisterChatCommand("tt", "SlashCommand")
  self:SetupMinimapButton()
end

function TT:OnEnable()
  self:RegisterEvent("PLAYER_ENTERING_WORLD", "TryResolveGuild")
  self:RegisterEvent("PLAYER_GUILD_UPDATE", "TryResolveGuild")
  self.Comm:Enable()
  self:RegisterMessage("TT_LEDGER_APPLIED", function() TT:InvalidateConfig() end)
  self:RegisterMessage("TT_LEDGER_REBUILT", function() TT:InvalidateConfig() end)
end

function TT:GetGuildKey()
  local guildName = GetGuildInfo("player")
  if not guildName then return nil end
  return guildName .. "-" .. GetRealmName()
end

function TT:TryResolveGuild()
  if self.guildKey or not IsInGuild() then return end
  local key = self:GetGuildKey()
  if not key then
    self.guildRetries = (self.guildRetries or 0) + 1
    if self.guildRetries <= 15 then self:ScheduleTimer("TryResolveGuild", 2) end
    GuildRoster()
    return
  end
  self.guildKey = key
  local guilds = self.db.global.guilds
  guilds[key] = guilds[key] or {}
  local store = guilds[key]
  store.local_ = store.local_ or {}
  self.guild = store
  self.ledger = ns.NewLedger(store, {
    validator = function(entry) return ns.Permissions.ValidateEntry(entry) end,
    onApplied = function(entry) TT:InvalidateConfig(); TT:SendMessage("TT_LEDGER_APPLIED", entry) end,
    onRebuilt = function() TT:InvalidateConfig(); TT:SendMessage("TT_LEDGER_REBUILT") end,
  })
  for prefix in pairs(self.reducerParts) do self.ledger:RegisterReducer(prefix, composite(prefix)) end
  self.ledger:Rebuild()
  self:SendMessage("TT_GUILD_READY", key, store)
end

function TT:Me() return ns.Util.NormalizeName(UnitName("player")) end

--- Crea una entrada del libro firmada por el jugador y la difunde. Devuelve entry o nil, err.
function TT:Append(kind, payload, revertId)
  if not self.ledger then return nil, "no guild" end
  payload = payload or {}
  local entry, err = self.ledger:Append(self:Me(), kind, payload, revertId)
  if entry then
    self.Comm:Send("LE", { entry }, "GUILD")
  else
    self:Debug("append failed", kind, err)
    if err and self.UI and self.UI.Toast then self.UI:Toast(L["No se pudo guardar: "] .. tostring(err), "blood") end
  end
  return entry, err
end

--- Deshace una entrada (tipo <prefijo>.undo)
function TT:Undo(id, reason)
  local e = self.ledger and self.ledger:Get(id)
  if not e then return nil, "unknown entry" end
  return self:Append(ns.Ledger.PrefixOf(e.k) .. ".undo", { reason = reason }, id)
end

function TT:NewId() return self:Me() .. ":" .. time() .. ":" .. math.random(100, 999) end

--- Hora del juego a mostrar (fecha local del cliente)
function TT:Now() return time() end

-- Comandos -------------------------------------------------------------------------------

function TT:SlashCommand(input)
  local cmd, arg1 = self:GetArgs(input, 2)
  cmd = cmd and cmd:lower() or "show"
  if cmd == "show" or cmd == "abrir" then
    self.UI:Toggle()
  elseif cmd == "version" then
    self:Print(format(L["Versión %s"], self.VERSION))
    local list = {}
    for name, p in pairs(self.Sync and self.Sync:Peers() or {}) do list[#list + 1] = name .. " " .. tostring(p.ver or "?") end
    table.sort(list)
    self:Print(format(L["%d almas con el addon"], #list) .. ": " .. table.concat(list, ", "))
  elseif cmd == "cerbero" or cmd == "check" then
    if self.Cerbero then self.Cerbero:Start() end
  elseif cmd == "sync" then
    if self.Sync then self.Sync:SyncNow(true) end
  elseif cmd == "botin" or cmd == "loot" then
    self.UI:Open("botin")
  elseif cmd == "clasica" then
    self.UI:OpenClassicGuild()
  elseif cmd == "debug" then
    self.DEBUG = not self.DEBUG
    self:Print("debug", tostring(self.DEBUG))
  elseif self.UI:TabDef(cmd) or self.UI:AreaDef(cmd) then
    self.UI:Open(cmd)
  else
    self:Print(L["Uso: /tartaro [abrir | cerbero | botin | sync | version | clasica | <pestaña>]"])
  end
  local _ = arg1
end

function TT:SetupMinimapButton()
  local LDB = LibStub("LibDataBroker-1.1", true)
  local icon = LibStub("LibDBIcon-1.0", true)
  if not LDB then return end
  self.ldb = LDB:NewDataObject("ElTartaro", {
    type = "launcher",
    text = "El Tártaro",
    icon = "Interface\\Icons\\Spell_Shadow_DemonicEmpathy",
    OnClick = function(frame, button)
      if button == "RightButton" then TT.UI:QuickMenu(frame) else TT.UI:Toggle() end
    end,
    OnTooltipShow = function(tt)
      tt:AddLine("|cffc9a15aEl|r |cffe2672fTártaro|r")
      tt:AddLine(L["Del abismo nadie vuelve igual."], 0.6, 0.55, 0.5)
      local Ob = TT.Obolos
      if Ob and TT.ledger then tt:AddLine(TT.Theme:Ob(Ob:Balance(TT:Me()).net)) end
      tt:AddLine(L["Clic: abrir · Clic derecho: menú"], 0.6, 0.55, 0.5)
    end,
  })
  if icon then icon:Register("ElTartaro", self.ldb, self.db.profile.minimap) end
end
