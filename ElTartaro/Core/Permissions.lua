--[[ Core/Permissions.lua
  Quién puede firmar cada tipo de entrada del libro. The pure part (LevelFor, CheckKind, CheckExtra) is unit tested;
  ValidateEntry resolves the author's rank through RosterCache at runtime (in the RECEIVER).
]]
local _, ns = ...
ns = ns or {}

local Permissions = {}
ns.Permissions = Permissions

-- Levels: MEMBER < COUNCIL < OFFICER < LEADER.
Permissions.LEVEL = { MEMBER = 1, COUNCIL = 2, OFFICER = 3, LEADER = 4 }
local LV = Permissions.LEVEL

Permissions.RULES = {
  -- Óbolo de Caronte (moneda de la hermandad)
  ["ob.award"] = LV.OFFICER, ["ob.charge"] = LV.OFFICER, ["ob.decay"] = LV.OFFICER, ["ob.set"] = LV.LEADER,
  ["ob.undo"] = LV.OFFICER,
  -- Las Cadenas (convocatorias, inscripciones, lista)
  ["ca.event"] = LV.OFFICER, ["ca.signup"] = LV.MEMBER, ["ca.roll"] = LV.OFFICER, ["ca.undo"] = LV.OFFICER,
  -- Los Tres Jueces (botín: entregas y SoftReserve)
  ["lt.award"] = LV.OFFICER, ["lt.sropen"] = LV.OFFICER, ["lt.srclose"] = LV.OFFICER, ["lt.reserve"] = LV.MEMBER,
  ["lt.unreserve"] = LV.MEMBER, ["lt.undo"] = LV.OFFICER,
  -- Titanes encadenados (intentos, los publica el líder de banda) y Muro de la Estigia (noches)
  ["ti.attempt"] = LV.MEMBER, ["ti.undo"] = LV.OFFICER,
  ["es.night"] = LV.MEMBER, ["es.undo"] = LV.OFFICER,
  -- El Purgatorio (aspirantes)
  ["pg.add"] = LV.OFFICER, ["pg.vote"] = LV.MEMBER, ["pg.decide"] = LV.OFFICER, ["pg.remove"] = LV.OFFICER,
  ["pg.undo"] = LV.OFFICER,
  -- La Forja de Hefesto (recetas y pedidos)
  ["fg.recipes"] = LV.MEMBER, ["fg.order"] = LV.MEMBER, ["fg.ostate"] = LV.MEMBER, ["fg.undo"] = LV.OFFICER,
  -- El Erario de Hades (banco, peticiones, cuotas)
  ["ba.tab"] = LV.MEMBER, ["ba.money"] = LV.MEMBER, ["ba.req"] = LV.MEMBER, ["ba.reqstate"] = LV.OFFICER,
  ["ba.dues"] = LV.OFFICER, ["ba.undo"] = LV.OFFICER,
  -- Campos Elíseos (salón de la fama)
  ["fm.add"] = LV.OFFICER, ["fm.remove"] = LV.OFFICER, ["fm.undo"] = LV.OFFICER,
  -- Los Suplicios (Sísifo, Tántalo, juramentos)
  ["su.challenge"] = LV.OFFICER, ["su.done"] = LV.OFFICER, ["su.lotto"] = LV.OFFICER, ["su.ticket"] = LV.OFFICER,
  ["su.draw"] = LV.OFFICER, ["su.bet"] = LV.OFFICER, ["su.wager"] = LV.MEMBER, ["su.settle"] = LV.OFFICER,
  ["su.undo"] = LV.OFFICER,
  -- Hermandad: configuración, temporada y legendarios (módulo portado de Eternal Reapers)
  ["gd.config"] = LV.LEADER, ["gd.season"] = LV.LEADER, ["gd.undo"] = LV.OFFICER,
  ["gd.legend"] = LV.OFFICER, ["gd.legendreq"] = LV.MEMBER, ["gd.legendvote"] = LV.COUNCIL,
  ["gd.legendprog"] = LV.MEMBER, ["gd.legendreqstate"] = LV.OFFICER,
}

--- Level of a member given their guild rank index (0 = guild master) and the guild config.
function Permissions.LevelFor(rankIndex, config, name)
  if rankIndex == nil then return 0 end
  config = config or {}
  if rankIndex == 0 then return LV.LEADER end
  if rankIndex <= (config.officerRankIndex or 1) then return LV.OFFICER end
  if rankIndex <= (config.councilRankIndex or 2) then return LV.COUNCIL end
  for _, extra in ipairs(config.councilExtra or {}) do
    if extra == name then return LV.COUNCIL end
  end
  return LV.MEMBER
end

--- Pure check: may someone with this level author this kind?
function Permissions.CheckKind(kind, level)
  local required = Permissions.RULES[kind]
  if not required then return false, "unknown kind " .. tostring(kind) end
  if level < required then return false, "insufficient rank for " .. kind end
  return true
end

--- Pure per-kind rules that depend on the payload. entry, author level, config → ok, err
function Permissions.CheckExtra(entry, level)
  local k, p = entry.k, entry.p or {}
  if k == "ob.award" or k == "ob.charge" then
    if type(p.amount) ~= "number" or p.amount < 0 or p.amount > 5000 then return false, "bad amount" end
  elseif k == "ca.signup" or k == "lt.reserve" or k == "lt.unreserve" then
    if p.forName and p.forName ~= entry.a and level < LV.OFFICER then return false, "only officers act for others" end
  elseif k == "su.wager" then
    if type(p.amount) ~= "number" or p.amount <= 0 or p.amount > 1000 then return false, "bad wager" end
  elseif k == "fg.ostate" then
    -- el artesano del pedido o quien lo pidió (se comprueba en el reductor); aquí solo el formato
    if type(p.oid) ~= "string" then return false, "bad order" end
  end
  return true
end

--- Runtime validation used by the Ledger for every entry (local and received).
function Permissions.ValidateEntry(entry)
  local TT = ns.TT
  local config = TT:Config()
  local member = TT.RosterCache and TT.RosterCache:Get(entry.a)
  if not member then return false, "author not in guild: " .. tostring(entry.a) end
  local level = Permissions.LevelFor(member.rankIndex, config, entry.a)
  local ok, err = Permissions.CheckKind(entry.k, level)
  if not ok then return false, err end
  return Permissions.CheckExtra(entry, level, config)
end

--- Level of any guild member by name (0 if unknown).
function Permissions.LevelOf(name)
  local TT = ns.TT
  local member = TT.RosterCache and TT.RosterCache:Get(name)
  if not member then return 0 end
  return Permissions.LevelFor(member.rankIndex, TT:Config(), ns.Util.NormalizeName(name))
end

-- Convenience for UI gating (current player).
function Permissions.MyLevel()
  local TT = ns.TT
  local _, _, rankIndex = GetGuildInfo("player")
  return Permissions.LevelFor(rankIndex, TT:Config(), ns.Util.NormalizeName(UnitName("player")))
end
function Permissions.IsOfficer() return Permissions.MyLevel() >= LV.OFFICER end
function Permissions.IsCouncil() return Permissions.MyLevel() >= LV.COUNCIL end
function Permissions.IsLeader() return Permissions.MyLevel() >= LV.LEADER end
function Permissions.CanAward() return Permissions.IsOfficer() end

return Permissions
