--[[ Core/Ledger.lua — append-only, author-signed event log with deterministic replay.
  Pure Lua 5.1 (no WoW API) so it can be unit tested. See docs/02-protocolo-sync.md.

  store (persisted in SavedVariables):
    epoch, seq, ledger = { [id] = entry }, order = { id, ... }, heads = { [author] = maxSeq }, views = { [prefix] = {} },
    archive = { [epoch] = { count, closedAt } }

  entry = { id = "Author:seq", a = "Author", s = seq, t = time, k = "ec.award", p = {...}, r = revertedId?, ep = epoch }

  Reducers: ledger:RegisterReducer("ec", { reset = function(view) end, apply = function(view, entry, ledger) end })
  Any kind ending in ".undo" with r = id reverts that entry (for every prefix).
]]
local _, ns = ...
ns = ns or {}

local Ledger = {}
Ledger.__index = Ledger

local tinsert = table.insert

--- Deterministic total order: (time, author, seq).
local function before(x, y)
  if x.t ~= y.t then return x.t < y.t end
  if x.a ~= y.a then return x.a < y.a end
  return x.s < y.s
end
Ledger.Before = before

local function prefixOf(kind) return kind:match("^([^%.]+)%.") end
Ledger.PrefixOf = prefixOf

local function isUndo(kind) return kind:match("%.undo$") ~= nil end
Ledger.IsUndo = isUndo

function ns.NewLedger(store, opts)
  opts = opts or {}
  store.epoch = store.epoch or 1
  store.seq = store.seq or 0
  store.ledger = store.ledger or {}
  store.order = store.order or {}
  store.heads = store.heads or {}
  store.views = store.views or {}
  store.archive = store.archive or {}
  local self = setmetatable({
    store = store,
    reducers = {},
    reverted = {},
    validator = opts.validator,
    onApplied = opts.onApplied,
    onRebuilt = opts.onRebuilt,
    now = opts.now or time,
  }, Ledger)
  return self
end

--- Registers a reducer and rebuilds its view from the existing entries (modules may register late).
function Ledger:RegisterReducer(prefix, reducer)
  assert(type(reducer.apply) == "function" and type(reducer.reset) == "function", "reducer needs apply/reset")
  self.reducers[prefix] = reducer
  local view = {}
  self.store.views[prefix] = view
  reducer.reset(view)
  for _, id in ipairs(self.store.order) do
    local e = self.store.ledger[id]
    if e and not self.reverted[id] and not isUndo(e.k) and prefixOf(e.k) == prefix then
      reducer.apply(view, e, self)
    end
  end
end

function Ledger:View(prefix) return self.store.views[prefix] end
function Ledger:Get(id) return self.store.ledger[id] end
function Ledger:IsReverted(id) return self.reverted[id] == true end
function Ledger:Count() return #self.store.order end

--- Structural validation (independent from permissions).
local function wellFormed(e, epoch)
  if type(e) ~= "table" then return false, "not a table" end
  if type(e.a) ~= "string" or type(e.s) ~= "number" or type(e.t) ~= "number" then return false, "bad header" end
  if type(e.k) ~= "string" or not prefixOf(e.k) then return false, "bad kind" end
  if e.id ~= (e.a .. ":" .. e.s) then return false, "bad id" end
  if e.ep ~= epoch then return false, "wrong epoch" end
  if e.p ~= nil and type(e.p) ~= "table" then return false, "bad payload" end
  if isUndo(e.k) and type(e.r) ~= "string" then return false, "undo without target" end
  return true
end
Ledger.WellFormed = wellFormed

--- Create and ingest a new local entry.
function Ledger:Append(author, kind, payload, revertId)
  local store = self.store
  local seq = math.max(store.seq, store.heads[author] or 0) + 1
  -- Lamport-style timestamp: a new entry must sort AFTER everything this client has already seen, even if another
  -- author's clock is ahead (otherwise e.g. a reservation could be ordered before the list was opened).
  -- Skews larger than one hour are not followed so a broken clock cannot drag every timestamp.
  local now = self.now()
  local last = store.order[#store.order]
  local maxT = math.max(last and store.ledger[last].t or 0, self.lastT or 0)
  local t = now
  if maxT >= now and maxT - now < 3600 then t = maxT + 1 end
  self.lastT = t
  local entry = { id = author .. ":" .. seq, a = author, s = seq, t = t, k = kind,
                  p = payload or {}, r = revertId, ep = store.epoch }
  local ok, err = self:Ingest(entry)
  if not ok then return nil, err end
  store.seq = seq
  return entry
end

-- Inserts without applying. Returns "tail" (appended at the end, no undo), "replay" or nil, err.
function Ledger:Insert(entry, via)
  local store = self.store
  if store.ledger[entry and entry.id or ""] then return nil, "duplicate" end
  local ok, err = wellFormed(entry, store.epoch)
  if not ok then return nil, err end
  if self.validator then
    ok, err = self.validator(entry, via)
    if not ok then return nil, err end
  end
  if via then entry.via = via end

  store.ledger[entry.id] = entry
  local order = store.order
  local pos = #order + 1
  while pos > 1 and before(entry, store.ledger[order[pos - 1]]) do pos = pos - 1 end
  tinsert(order, pos, entry.id)
  if (store.heads[entry.a] or 0) < entry.s then store.heads[entry.a] = entry.s end

  if pos == #order and not entry.r and not self.reverted[entry.id] then return "tail" end
  return "replay"
end

--- Ingest an entry (local or received). Returns true, or false + reason.
function Ledger:Ingest(entry, via)
  local mode, err = self:Insert(entry, via)
  if not mode then return false, err end
  if mode == "tail" then self:ApplyOne(entry) else self:Rebuild() end
  if self.onApplied then self.onApplied(entry) end
  return true
end

--- Ingest many entries with at most one replay. Returns accepted count and list of { entry, err } rejects.
function Ledger:IngestBatch(entries, via)
  local accepted, rejected, needReplay, tail = 0, {}, false, {}
  for _, entry in ipairs(entries) do
    local v = (type(entry) == "table" and via and entry.a ~= via) and via or nil
    local mode, err = self:Insert(entry, v)
    if mode then
      accepted = accepted + 1
      if mode == "replay" then needReplay = true end
      tail[#tail + 1] = entry
    elseif err ~= "duplicate" then
      rejected[#rejected + 1] = { entry = entry, err = err }
    end
  end
  if needReplay then self:Rebuild() else
    for _, e in ipairs(tail) do self:ApplyOne(e) end
  end
  if self.onApplied then for _, e in ipairs(tail) do self.onApplied(e) end end
  return accepted, rejected
end

function Ledger:ApplyOne(entry)
  if isUndo(entry.k) then return end
  local prefix = prefixOf(entry.k)
  local reducer = self.reducers[prefix]
  if reducer then reducer.apply(self.store.views[prefix], entry, self) end
end

--- Reset every view and replay all non-reverted entries in order.
function Ledger:Rebuild()
  local store = self.store
  local reverted = {}
  for _, id in ipairs(store.order) do
    local e = store.ledger[id]
    if e and e.r and isUndo(e.k) then reverted[e.r] = true end
  end
  self.reverted = reverted
  for prefix, reducer in pairs(self.reducers) do
    store.views[prefix] = {}
    reducer.reset(store.views[prefix])
  end
  for _, id in ipairs(store.order) do
    if not reverted[id] then self:ApplyOne(store.ledger[id]) end
  end
  if self.onRebuilt then self.onRebuilt() end
end

--- Entries of `author` with seq in (fromSeq, toSeq], in seq order (used by Sync to answer RQ).
function Ledger:EntriesFrom(author, fromSeq, toSeq)
  local out = {}
  local last = toSeq or self.store.heads[author] or 0
  for s = (fromSeq or 0) + 1, last do
    local e = self.store.ledger[author .. ":" .. s]
    if e then out[#out + 1] = e end
  end
  return out
end

--- Compare our heads to a peer's: what we should send and what we should request.
function Ledger:Diff(peerHeads)
  local toSend, toRequest = {}, {}
  for author, mine in pairs(self.store.heads) do
    local theirs = peerHeads[author] or 0
    if mine > theirs then toSend[author] = theirs end
  end
  for author, theirs in pairs(peerHeads) do
    local mine = self.store.heads[author] or 0
    if type(theirs) == "number" and theirs > mine then toRequest[author] = mine end
  end
  return toSend, toRequest
end

--- Iterate entries (newest first) matching an optional filter function. Returns up to `limit` entries.
function Ledger:Recent(limit, filter)
  local out, order = {}, self.store.order
  for i = #order, 1, -1 do
    local e = self.store.ledger[order[i]]
    if e and (not filter or filter(e)) then
      out[#out + 1] = e
      if limit and #out >= limit then break end
    end
  end
  return out
end

--- Close the current epoch (season): archive a summary, wipe entries and start `newEpoch`.
-- The caller must append the first entry of the new epoch (normally gd.season + ec.set).
-- Returns true and a backup that RestoreEpoch() can put back if the new season could not be signed.
function Ledger:StartEpoch(newEpoch, now)
  local store = self.store
  if newEpoch <= store.epoch then return false end
  local backup = { epoch = store.epoch, ledger = store.ledger, order = store.order, heads = store.heads, seq = store.seq,
                   lastT = self.lastT }
  store.archive[store.epoch] = { count = #store.order, closedAt = now or self.now() }
  store.epoch = newEpoch
  store.ledger, store.order, store.heads = {}, {}, {}
  store.seq = 0
  self:Rebuild()
  return true, backup
end

function Ledger:RestoreEpoch(backup)
  local store = self.store
  store.archive[backup.epoch] = nil
  store.epoch, store.ledger, store.order, store.heads, store.seq = backup.epoch, backup.ledger, backup.order, backup.heads, backup.seq
  self.lastT = backup.lastT
  self:Rebuild()
end

ns.Ledger = Ledger
return Ledger
