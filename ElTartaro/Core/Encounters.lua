--[[ Core/Encounters.lua — detecta pulls, muertes y wipes de los jefes de banda (3.3.5 no tiene ENCOUNTER_START).
  · Un jefe se reconoce por el id de criatura de su GUID (Data/Raids.lua, npcIds).
  · Mientras dura el combate se mira la vida más baja del jefe (boss1..4 y los objetivos de la banda).
  · Muerte: UNIT_DIED del jefe (con requireAll, de todos). Wipe: nadie de la banda en combate durante 4 s.
  Mensajes: TT_BOSS_PULL(info), TT_BOSS_KILL(info), TT_BOSS_WIPE(info). info = { raid, boss, name, size, heroic, start, hp, dur }
]]
local _, ns = ...
local TT = ns.TT

local E = {}
TT.Encounters = E
LibStub("AceEvent-3.0"):Embed(E)

local BOSS_OF = {}   -- npcId -> { raid = def, boss = def }
for _, r in ipairs(ns.Data.Raids or {}) do
  for _, b in ipairs(r.bosses or {}) do
    for _, id in ipairs(b.npcIds or {}) do BOSS_OF[id] = { raid = r, boss = b } end
  end
end
E.BOSS_OF = BOSS_OF

function E.NpcId(guid)
  if type(guid) ~= "string" or #guid < 12 then return nil end
  return tonumber(guid:sub(9, 12), 16)
end

function E.BossName(b) return b and (b.nameES or b.name) or "?" end
function E.RaidName(r) return r and (r.nameES or r.name) or "?" end

function E:Difficulty()
  local _, itype, diff, _, maxPlayers, dyn = GetInstanceInfo()
  if itype ~= "raid" then return nil end
  local size = maxPlayers and maxPlayers > 0 and maxPlayers or ((diff == 2 or diff == 4) and 25 or 10)
  local heroic = (diff == 3 or diff == 4) or dyn == 1
  return size, heroic and true or false
end

local function groupUnits()
  local out = {}
  local n = GetNumRaidMembers()
  if n > 0 then for i = 1, n do out[#out + 1] = "raid" .. i end
  else
    out[1] = "player"
    for i = 1, GetNumPartyMembers() do out[#out + 1] = "party" .. i end
  end
  return out
end
E.GroupUnits = groupUnits

function E:Start(info)
  if self.cur then return end
  local size, heroic = self:Difficulty()
  self.cur = { raid = info.raid, boss = info.boss, name = E.BossName(info.boss), raidKey = info.raid.key,
    bossKey = info.boss.key, size = size or 25, heroic = heroic, start = time(), hp = 100, dead = {} }
  self.timer = TT:ScheduleRepeatingTimer(function() E:Tick() end, 1)
  TT:SendMessage("TT_BOSS_PULL", self.cur)
end

--- Vida más baja vista de los jefes del encuentro
function E:ReadHealth()
  local c = self.cur
  if not c then return end
  local function check(unit)
    if UnitExists(unit) and not UnitIsDead(unit) then
      local id = E.NpcId(UnitGUID(unit))
      local m = id and BOSS_OF[id]
      if m and m.boss == c.boss then
        local max = UnitHealthMax(unit)
        if max and max > 0 then
          local pct = math.floor(UnitHealth(unit) / max * 1000) / 10
          if pct < c.hp then c.hp = pct end
        end
      end
    end
  end
  for i = 1, 4 do check("boss" .. i) end
  check("target"); check("focus")
  for _, u in ipairs(groupUnits()) do check(u .. "target") end
end

function E:Tick()
  local c = self.cur
  if not c then return end
  self:ReadHealth()
  local anyone = false
  for _, u in ipairs(groupUnits()) do
    if UnitAffectingCombat(u) and not UnitIsDeadOrGhost(u) then anyone = true break end
  end
  if anyone then c.quiet = 0 return end
  c.quiet = (c.quiet or 0) + 1
  if c.quiet >= 4 then
    -- los jefes que no mueren (Hodir, Thorim, Freya, Mimiron, Algalon) acaban casi a 0 %
    if c.boss.manual and c.hp <= 2 then return self:Finish(true) end
    self:Finish(false)
  end
end

function E:Finish(kill)
  local c = self.cur
  if not c then return end
  if self.timer then TT:CancelTimer(self.timer, true); self.timer = nil end
  self.cur = nil
  c.dur = time() - c.start
  c.kill = kill
  if kill then c.hp = 0 end
  -- pulls de menos de 10 s sin muerte no cuentan (tirones, reseteos)
  if not kill and c.dur < 10 then return end
  TT:SendMessage(kill and "TT_BOSS_KILL" or "TT_BOSS_WIPE", c)
end

E:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED", function(_, _, event, srcGUID, _, _, dstGUID)
  if event == "UNIT_DIED" then
    local id = E.NpcId(dstGUID)
    local m = id and BOSS_OF[id]
    if m and E.cur and E.cur.boss == m.boss then
      E.cur.dead[id] = true
      local all = true
      if m.boss.requireAll then
        for _, nid in ipairs(m.boss.npcIds) do if not E.cur.dead[nid] then all = false end end
      end
      if all then E:Finish(true) end
    end
    return
  end
  if E.cur or (GetNumRaidMembers() == 0 and GetNumPartyMembers() == 0) then return end
  local _, itype = IsInInstance()
  if itype ~= "raid" then return end
  local m = BOSS_OF[E.NpcId(srcGUID) or 0] or BOSS_OF[E.NpcId(dstGUID) or 0]
  if m then E:Start(m) end
end)

E:RegisterEvent("PLAYER_ENTERING_WORLD", function() if E.cur then E:Finish(false) end end)
