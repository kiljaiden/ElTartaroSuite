--[[ Core/Sync.lua — handshake, catch-up, presence and seasons (docs/02-protocolo-sync.md).
  HI (GUILD)  → peers compare heads → LE (WHISPER, BULK, jittered; cancelled if someone else already sent it) / RQ
  RQ (WHISPER) → LE                      PG (GUILD) presence every 5 min          EQ (WHISPER) full dump of an epoch
  Epoch change: a batch containing a gd.season entry (authored by the guild leader) for a newer epoch upgrades us.
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Comm = TT.Comm
local Util = ns.Util

local Sync = { peers = {}, pending = {}, lastSync = nil }
TT.Sync = Sync
LibStub("AceEvent-3.0"):Embed(Sync)

local MAX_ENTRIES_PER_MSG = 25
local PRESENCE_EVERY = 300
local PRESENCE_STALE = 900
local HELLO_EVERY = 600

local function me() return Util.NormalizeName(UnitName("player")) end

local function sendEntries(entries, distribution, target)
  for i = 1, #entries, MAX_ENTRIES_PER_MSG do
    local chunk = {}
    for j = i, math.min(i + MAX_ENTRIES_PER_MSG - 1, #entries) do chunk[#chunk + 1] = entries[j] end
    Comm:Send("LE", chunk, distribution, target, "BULK")
  end
end
Sync.SendEntries = sendEntries

-- Presence ---------------------------------------------------------------------

function Sync:MarkPeer(name, ver)
  if not name then return end
  local p = self.peers[name] or {}
  -- Someone (re)appeared after a while (login, reconnect): say hello again so both sides catch up now.
  local wasAway = not p.t or (time() - p.t) > PRESENCE_STALE
  p.ver, p.t = ver or p.ver, time()
  self.peers[name] = p
  if wasAway and name ~= me() then self:QueueHello(4 + math.random() * 6) end
  if ver and TT.CompareVersions(ver, TT.VERSION) > 0 and not self.warnedVersion then
    self.warnedVersion = true
    TT:Print(format(L["New addon version available: %s"], ver))
  end
end

--- { name = { ver, t } } of addon users seen in the last 15 minutes (always includes me).
function Sync:Peers()
  local out, now = {}, time()
  for name, p in pairs(self.peers) do
    if now - (p.t or 0) <= PRESENCE_STALE then out[name] = p end
  end
  out[me() or "?"] = { ver = TT.VERSION, t = now }
  return out
end

function Sync:PeerCount() return Util.Count(self:Peers()) end
function Sync:HasAddon(name) return self:Peers()[name] ~= nil end

function Sync:Ping() Comm:Send("PG", { ver = TT.VERSION }, "GUILD", nil, "BULK") end

-- Hello / catch-up -------------------------------------------------------------

function Sync:Hello()
  if not TT.ledger then return end
  self.lastHello = time()
  Comm:Send("HI", { ver = TT.VERSION, ep = TT.guild.epoch, heads = TT.guild.heads, n = TT.ledger:Count() }, "GUILD")
  TT:SendMessage("TT_SYNC_STATE")
end

--- Hello after `delay` seconds, at most once per minute (presence bursts, manual clicks...).
function Sync:QueueHello(delay)
  if not self.greeted or self.helloTimer then return end
  if self.lastHello and time() - self.lastHello < 60 then return end
  self.helloTimer = TT:ScheduleTimer(function() Sync.helloTimer = nil; Sync:Hello() end, delay or 3)
end

--- Manual "synchronize now" (hub sync button, /er sync).
function Sync:SyncNow(verbose)
  if not TT.ledger then return end
  self:Ping()
  self:Hello()
  self.repairAt = nil -- allow a gap repair right away
  if verbose then TT:Print(L["Synchronizing with the guild..."]) end
end

--- Short state for the hub: text, theme color key.
function Sync:StateText()
  if not IsInGuild() then return L["No guild"], "blood" end
  if not TT.ledger then return L["Starting..."], "warn" end
  if self.receivingUntil and time() < self.receivingUntil then return L["Receiving data..."], "sky" end
  local peers = self:PeerCount()
  if peers <= 1 then return L["Only you online"], "warn" end
  local ago = self.lastSync or self.lastHello
  return format(L["Synced %s"], ago and ns.Util.Duration(time() - ago) or "-"), "harvest"
end

--- A peer has more entries than us although our heads match: entries we rejected while running an older
--- version (unknown kinds) never come back through the head diff, so we ask for the whole season once.
function Sync:MaybeRepair(peer, theirCount)
  local mine = TT.ledger:Count()
  if type(theirCount) ~= "number" or theirCount <= mine then return end
  -- the last repair brought nothing new (they run a newer version we cannot read): back off for 6 hours
  local wait = (self.repairBase and mine <= self.repairBase) and 21600 or 1800
  if self.repairAt and time() - self.repairAt < wait then return end
  self.repairAt, self.repairBase = time(), mine
  TT:Debug("sync: gap repair from", peer, theirCount, TT.ledger:Count())
  Comm:Send("EQ", { ep = TT.guild.epoch }, "WHISPER", peer, "BULK")
end

local function scheduleSend(author, fromSeq, target)
  local key = target .. "|" .. author
  if Sync.pending[key] then return end
  local delay = ns.Permissions.IsOfficer() and (math.random() * 2) or (3 + math.random() * 5)
  Sync.pending[key] = TT:ScheduleTimer(function()
    Sync.pending[key] = nil
    -- Tell everyone we are serving this (target, author) so their pending answers are cancelled.
    Comm:Send("SV", { to = target, a = author }, "GUILD", nil, "ALERT")
    sendEntries(TT.ledger:EntriesFrom(author, fromSeq), "WHISPER", target)
  end, delay)
end

local function cancelPending(target, author)
  local key = target .. "|" .. author
  if Sync.pending[key] then
    TT:CancelTimer(Sync.pending[key], true)
    Sync.pending[key] = nil
  end
end

Comm:On("SV", function(d)
  if type(d) == "table" and type(d.to) == "string" and type(d.a) == "string" then cancelPending(d.to, d.a) end
end)

function Sync:SendFullEpoch(target)
  local all = {}
  for _, id in ipairs(TT.guild.order) do all[#all + 1] = TT.guild.ledger[id] end
  sendEntries(all, "WHISPER", target)
end

Comm:On("HI", function(d, sender)
  if type(d) ~= "table" then return end
  Sync:MarkPeer(sender, d.ver)
  if not TT.ledger or type(d.heads) ~= "table" then return end
  if type(d.ep) == "number" and d.ep > TT.guild.epoch then
    Comm:Send("EQ", { ep = d.ep }, "WHISPER", sender, "NORMAL")       -- they are in a newer season
    return
  elseif type(d.ep) == "number" and d.ep < TT.guild.epoch then
    TT:ScheduleTimer(function() Sync:SendFullEpoch(sender) end, 2 + math.random() * 4)
    return
  end
  local toSend, toRequest = TT.ledger:Diff(d.heads)
  for author, theirSeq in pairs(toSend) do scheduleSend(author, theirSeq, sender) end
  if next(toRequest) then
    Comm:Send("RQ", toRequest, "WHISPER", sender, "NORMAL")
  elseif not next(toSend) then
    Sync:MaybeRepair(sender, d.n)
  end
end)

Comm:On("PG", function(d, sender) if type(d) == "table" then Sync:MarkPeer(sender, d.ver) end end)

Comm:On("EQ", function(d, sender)
  if TT.ledger and type(d) == "table" and d.ep == TT.guild.epoch then Sync:SendFullEpoch(sender) end
end)

Comm:On("RQ", function(d, sender)
  if not TT.ledger or type(d) ~= "table" then return end
  for author, fromSeq in pairs(d) do
    if type(author) == "string" and type(fromSeq) == "number" then
      sendEntries(TT.ledger:EntriesFrom(author, fromSeq), "WHISPER", sender)
    end
  end
end)

--- Accept a newer epoch if the batch proves it with a gd.season authored by the guild leader.
local function tryUpgradeEpoch(entries)
  local target
  for _, e in ipairs(entries) do
    if type(e) == "table" and e.k == "gd.season" and type(e.ep) == "number" and e.ep > TT.guild.epoch
       and ns.Permissions.LevelOf(e.a) >= ns.Permissions.LEVEL.LEADER then
      target = e.ep
    end
  end
  if not target then return false end
  TT.ledger:StartEpoch(target)
  TT:Print(format(L["New season started (%d)."], target))
  return true
end

Comm:On("LE", function(d, sender, distribution)
  if not TT.ledger or type(d) ~= "table" then return end
  Sync:MarkPeer(sender)
  local accepted, rejected = TT.ledger:IngestBatch(d, sender)
  if #rejected > 0 then
    local wrongEpoch = false
    for _, r in ipairs(rejected) do if r.err == "wrong epoch" then wrongEpoch = true end end
    if wrongEpoch and tryUpgradeEpoch(d) then
      accepted, rejected = TT.ledger:IngestBatch(d, sender)
    end
    for _, r in ipairs(rejected) do TT:Debug("sync: rejected", r.entry and r.entry.id, r.err) end
  end
  if accepted > 0 then
    Sync.lastSync = time()
    Sync.receivingUntil = time() + 4
    TT:SendMessage("TT_SYNC_STATE")
  end
  if distribution == "GUILD" then TT:Debug("sync: live entries from", sender, accepted) end
end)

-- Say hello once the roster is known (permissions need it), then keep presence fresh.
Sync:RegisterMessage("TT_ROSTER_READY", function()
  if Sync.greeted then return end
  Sync.greeted = true
  TT:ScheduleTimer(function() Sync:Hello() end, 5 + math.random() * 5)
  TT:ScheduleRepeatingTimer(function() Sync:Ping() end, PRESENCE_EVERY + math.random() * 30)
  -- Automatic catch-up: compare heads with the guild every ~10 minutes (entries missed while zoning, lag...).
  TT:ScheduleRepeatingTimer(function() Sync:Hello() end, HELLO_EVERY + math.random() * 60)
end)
