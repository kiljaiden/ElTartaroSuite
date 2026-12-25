--[[ Core/RosterCache.lua — cached guild roster keyed by normalized name.
  GUILD_ROSTER_UPDATE is bucketed (2 s) to avoid rescanning on every event.
]]
local _, ns = ...
local TT = ns.TT
local Util = ns.Util

local RosterCache = { members = {}, count = 0, online = 0 }
TT.RosterCache = RosterCache
LibStub("AceEvent-3.0"):Embed(RosterCache)
LibStub("AceBucket-3.0"):Embed(RosterCache)

function RosterCache:Get(name) return self.members[Util.NormalizeName(name) or ""] end

--- Array of member tables (unsorted).
function RosterCache:List()
  local out = {}
  for _, m in pairs(self.members) do out[#out + 1] = m end
  return out
end

function RosterCache:IsOnline(name)
  local m = self:Get(name)
  return m and m.online or false
end

--- Fresh roster index for a name (indexes change: never store them).
function RosterCache:IndexOf(name)
  name = Util.NormalizeName(name)
  for i = 1, GetNumGuildMembers(true) do
    if Util.NormalizeName((GetGuildRosterInfo(i))) == name then return i end
  end
end

function RosterCache:Scan()
  if not IsInGuild() then return end
  local members, online = {}, 0
  local n = GetNumGuildMembers(true)
  for i = 1, n do
    local name, rank, rankIndex, level, class, zone, note, officerNote, isOnline, status, classFile = GetGuildRosterInfo(i)
    name = Util.NormalizeName(name)
    if name then
      -- horas desde la ultima conexion (solo desconectados; GetGuildRosterLastOnline existe en 3.3.5)
      local lastSeen
      if not isOnline and GetGuildRosterLastOnline then
        local y, mo, d, h = GetGuildRosterLastOnline(i)
        if y then lastSeen = (((y or 0) * 12 + (mo or 0)) * 30 + (d or 0)) * 24 + (h or 0) end
      end
      members[name] = {
        lastSeen = lastSeen,
        name = name, rank = rank, rankIndex = rankIndex, level = level, class = class, classFile = classFile,
        zone = zone, note = note, officerNote = officerNote, online = isOnline and true or false, status = status,
      }
      if isOnline then online = online + 1 end
    end
  end
  self.members, self.count, self.online = members, n, online
  TT:SendMessage("TT_ROSTER_UPDATED")
  if not self.ready and n > 0 then
    self.ready = true
    TT:SendMessage("TT_ROSTER_READY")
  end
end

RosterCache:RegisterMessage("TT_GUILD_READY", function()
  -- Offline members must be visible to GetGuildRosterInfo. Toggling this inside Scan() would fire
  -- GUILD_ROSTER_UPDATE again and loop, so it is set once here. TODO Fase 1: verify on the target server and
  -- consider restoring the player's preference when the Blizzard guild frame is shown.
  if not GetGuildRosterShowOffline() then SetGuildRosterShowOffline(true) end
  RosterCache:RegisterBucketEvent("GUILD_ROSTER_UPDATE", 2, function() RosterCache:Scan() end)
  GuildRoster()
  -- Periodic refresh (server throttles GuildRoster to ~10 s anyway).
  TT:ScheduleRepeatingTimer(function() GuildRoster() end, 60)
end)
