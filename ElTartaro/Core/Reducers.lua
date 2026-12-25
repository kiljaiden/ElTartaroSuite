--[[ Core/Reducers.lua — reductores puros de El Tártaro (sin API de WoW: se prueban con lua tests/run.lua).
  Cada prefijo del libro tiene su vista:
    ob  Óbolo de Caronte     bal[name] = { net, earned, spent }
    ca  Las Cadenas          events[eid], signups[eid][name], rolls[eid], rel[name] = { promised, kept, broken, late, extra }
    lt  Los Tres Jueces      awards = { ... }, lists[listId], reserves[listId][name] = { itemId, ... }
    ti  Titanes encadenados  titans[key] = { boss, raid, diff, pulls, best, killed, firstKill, lastAt }
    es  Muro de la Estigia   nights = { ... }
    pg  El Purgatorio        aspirants[pid], votes[pid][voter]
    fg  La Forja             crafters[name][prof] = { rank, list, t }, orders[oid]
    ba  El Erario            tabs[tab], money, reqs[rid], dues[name] = { paid, t, note }
    fm  Campos Elíseos       fame[fid]
    su  Los Suplicios        challenges[cid], lottos[lid], bets[bid]
]]
local _, ns = ...
ns = ns or {}

local function sub(t, k) local s = t[k]; if not s then s = {}; t[k] = s end; return s end

------------------------------------------------------------------------ ob
function ns.NewObReducer()
  local R = {}
  function R.reset(view) view.bal = {} end
  local function acc(view, name)
    local b = view.bal[name]
    if not b then b = { net = 0, earned = 0, spent = 0 }; view.bal[name] = b end
    return b
  end
  function R.apply(view, e)
    local p = e.p or {}
    if e.k == "ob.award" then
      for _, n in ipairs(p.names or {}) do
        local b = acc(view, n); b.net = b.net + (p.amount or 0); b.earned = b.earned + (p.amount or 0)
      end
    elseif e.k == "ob.charge" and p.name then
      local b = acc(view, p.name); b.net = b.net - (p.amount or 0); b.spent = b.spent + (p.amount or 0)
    elseif e.k == "ob.decay" then
      local pct = math.max(0, math.min(100, p.pct or 0))
      for _, b in pairs(view.bal) do
        if b.net > 0 then b.net = math.floor(b.net * (100 - pct) / 100 + 0.5) end
      end
    elseif e.k == "ob.set" and p.name then
      acc(view, p.name).net = p.amount or 0
    end
  end
  return R
end

--- Ganador de una subasta de óbolos: puja más alta; empate -> la primera en llegar. bids = { { name, amount, t } }
function ns.AuctionWinner(bids, balances, allowNegative)
  local best
  for _, b in ipairs(bids or {}) do
    local net = balances and balances[b.name] and balances[b.name].net or 0
    if (allowNegative or b.amount <= net) and b.amount > 0 then
      if not best or b.amount > best.amount or (b.amount == best.amount and (b.t or 0) < (best.t or 0)) then best = b end
    end
  end
  return best
end

------------------------------------------------------------------------ ca
function ns.NewCaReducer()
  local R = {}
  function R.reset(view) view.events, view.signups, view.rolls, view.rel = {}, {}, {}, {} end
  local function rel(view, n)
    local r = view.rel[n]
    if not r then r = { promised = 0, kept = 0, broken = 0, late = 0, extra = 0 }; view.rel[n] = r end
    return r
  end
  function R.apply(view, e)
    local p = e.p or {}
    if e.k == "ca.event" and p.eid then
      if p.cancel then if view.events[p.eid] then view.events[p.eid].cancelled = true end return end
      local old = view.events[p.eid]
      view.events[p.eid] = { id = p.eid, title = p.title, at = p.at, raid = p.raid, size = p.size, heroic = p.heroic,
        desc = p.desc, need = p.need or {}, by = e.a, t = e.t, created = old and old.created or e.t, cancelled = false }
    elseif e.k == "ca.signup" and p.eid and view.events[p.eid] then
      local who = p.forName or e.a
      sub(view.signups, p.eid)[who] = { status = p.status, role = p.role, note = p.note, t = e.t }
    elseif e.k == "ca.roll" and p.eid and view.events[p.eid] and not view.rolls[p.eid] then
      -- la lista de una convocatoria cuenta una sola vez (la primera que se pasa)
      local present, late = {}, {}
      for _, n in ipairs(p.present or {}) do present[n] = true end
      for _, n in ipairs(p.late or {}) do late[n] = true end
      view.rolls[p.eid] = { present = present, late = late, t = e.t, by = e.a }
      for n, s in pairs(view.signups[p.eid] or {}) do
        if s.status == "yes" then
          local r = rel(view, n)
          r.promised = r.promised + 1
          if present[n] then
            r.kept = r.kept + 1
            if late[n] then r.late = r.late + 1 end
          else
            r.broken = r.broken + 1
          end
        end
      end
      for n in pairs(present) do
        local s = view.signups[p.eid] and view.signups[p.eid][n]
        if not s or s.status ~= "yes" then rel(view, n).extra = rel(view, n).extra + 1 end
      end
    end
  end
  return R
end

--- Fiabilidad 0..100 (nil si nunca prometió nada). Llegar tarde cuenta media cadena.
function ns.Reliability(r)
  if not r or (r.promised or 0) == 0 then return nil end
  local score = (r.kept - 0.5 * (r.late or 0)) / r.promised
  return math.max(0, math.floor(score * 100 + 0.5))
end

--- Cuenta de roles inscritos "yes" de una convocatoria
function ns.RoleCount(signups)
  local c = { TANK = 0, HEALER = 0, DPS = 0, yes = 0, maybe = 0, no = 0 }
  for _, s in pairs(signups or {}) do
    c[s.status or "no"] = (c[s.status or "no"] or 0) + 1
    if s.status == "yes" and c[s.role or "DPS"] then c[s.role or "DPS"] = c[s.role or "DPS"] + 1 end
  end
  return c
end

------------------------------------------------------------------------ lt
function ns.NewLtReducer()
  local R = {}
  function R.reset(view) view.awards, view.lists, view.reserves = {}, {}, {} end
  function R.apply(view, e)
    local p = e.p or {}
    if e.k == "lt.award" and (p.itemId or p.link) then
      view.awards[#view.awards + 1] = { id = e.id, itemId = p.itemId, link = p.link, name = p.name, method = p.method,
        price = p.price, response = p.response, raid = p.raid, boss = p.boss, t = e.t, by = e.a }
      -- con SoftReserve, quien recibe el objeto reservado lo libera de la lista abierta
      if p.method == "sr" and p.listId and view.reserves[p.listId] and view.reserves[p.listId][p.name] then
        local mine = view.reserves[p.listId][p.name]
        for i = #mine, 1, -1 do if mine[i] == p.itemId then table.remove(mine, i) break end end
      end
    elseif e.k == "lt.sropen" and p.listId then
      view.lists[p.listId] = { id = p.listId, raid = p.raid, title = p.title, limit = p.limit or 2, t = e.t, by = e.a, open = true }
      view.reserves[p.listId] = view.reserves[p.listId] or {}
    elseif e.k == "lt.srclose" and p.listId and view.lists[p.listId] then
      view.lists[p.listId].open = false
    elseif (e.k == "lt.reserve" or e.k == "lt.unreserve") and p.listId and view.lists[p.listId] and p.itemId then
      local list = view.lists[p.listId]
      if not list.open then return end
      local who = p.forName or e.a
      local mine = sub(view.reserves[p.listId], who)
      for i = #mine, 1, -1 do if mine[i] == p.itemId then table.remove(mine, i) end end
      if e.k == "lt.reserve" and #mine < (list.limit or 2) then mine[#mine + 1] = p.itemId end
    end
  end
  return R
end

--- Quién reservó un objeto en una lista: { name, ... } ordenado
function ns.Reservers(reserves, itemId)
  local out = {}
  for name, items in pairs(reserves or {}) do
    for _, id in ipairs(items) do if id == itemId then out[#out + 1] = name break end end
  end
  table.sort(out)
  return out
end

-- Respuestas del consejo, de más a menos prioridad
ns.LC_RESPONSES = { "BIS", "MAIN", "MINOR", "OFF", "PASS" }
ns.LC_PRIORITY = { BIS = 1, MAIN = 2, MINOR = 3, OFF = 4, PASS = 9 }

--- Orden de los candidatos del consejo: votos, luego respuesta, luego nombre. cands[name] = { response, votes = {voter=true} }
function ns.CouncilRanking(cands)
  local out = {}
  for name, c in pairs(cands or {}) do
    if c.response and c.response ~= "PASS" then
      local n = 0
      for _ in pairs(c.votes or {}) do n = n + 1 end
      out[#out + 1] = { name = name, response = c.response, votes = n, note = c.note, ilvl = c.ilvl, roll = c.roll }
    end
  end
  table.sort(out, function(a, b)
    if a.votes ~= b.votes then return a.votes > b.votes end
    local pa, pb = ns.LC_PRIORITY[a.response] or 5, ns.LC_PRIORITY[b.response] or 5
    if pa ~= pb then return pa < pb end
    if (a.roll or 0) ~= (b.roll or 0) then return (a.roll or 0) > (b.roll or 0) end
    return a.name < b.name
  end)
  return out
end

--- Ganador de una tirada: la más alta; entre reservantes de SR solo cuentan ellos. rolls = { [name] = n }
function ns.RollWinner(rolls, only)
  local best, bestN
  local allowed
  if only and #only > 0 then allowed = {}; for _, n in ipairs(only) do allowed[n] = true end end
  for name, n in pairs(rolls or {}) do
    if not allowed or allowed[name] then
      if not bestN or n > bestN or (n == bestN and name < best) then best, bestN = name, n end
    end
  end
  return best, bestN
end

------------------------------------------------------------------------ ti
--- Las cadenas de un Titán: se rompen al bajarle la vida a 80/60/40/20 % y la última al matarlo
ns.TITAN_CHAINS = { 80, 60, 40, 20, 0 }

function ns.TitanKey(boss, size, heroic) return tostring(boss) .. "|" .. tostring(size or 25) .. (heroic and "H" or "N") end

function ns.NewTiReducer()
  local R = {}
  function R.reset(view) view.titans = {} end
  function R.apply(view, e)
    local p = e.p or {}
    if e.k ~= "ti.attempt" or not p.boss then return end
    local key = ns.TitanKey(p.boss, p.size, p.heroic)
    local t = view.titans[key]
    if not t then
      t = { key = key, boss = p.boss, raid = p.raid, size = p.size or 25, heroic = p.heroic and true or false,
            pulls = 0, best = 100, killed = false, kills = 0, history = {} }
      view.titans[key] = t
    end
    -- el mismo intento lo puede publicar más de un cliente: se reconoce por el minuto del pull
    local slot = math.floor((p.at or e.t) / 120)
    t.seen = t.seen or {}
    if t.seen[slot] then return end
    t.seen[slot] = true
    t.pulls = t.pulls + 1
    t.lastAt = math.max(t.lastAt or 0, p.at or e.t)
    if p.kill then
      t.kills = t.kills + 1
      t.best = 0
      if not t.killed then t.killed, t.firstKill = true, p.at or e.t end
    elseif (p.hp or 100) < t.best then
      t.best = p.hp
    end
    t.history[#t.history + 1] = { at = p.at or e.t, hp = p.kill and 0 or p.hp, kill = p.kill and true or false, dur = p.dur }
    if #t.history > 40 then table.remove(t.history, 1) end
  end
  return R
end

--- Cuántas cadenas lleva rotas un Titán (0..#TITAN_CHAINS)
function ns.ChainsBroken(t)
  if not t then return 0 end
  if t.killed then return #ns.TITAN_CHAINS end
  local n = 0
  for i = 1, #ns.TITAN_CHAINS - 1 do if (t.best or 100) <= ns.TITAN_CHAINS[i] then n = i end end
  return n
end

------------------------------------------------------------------------ es
function ns.NewEsReducer()
  local R = {}
  function R.reset(view) view.nights = {} end
  function R.apply(view, e)
    local p = e.p or {}
    if e.k == "es.night" and p.nid then
      for i, n in ipairs(view.nights) do if n.id == p.nid then table.remove(view.nights, i) break end end
      view.nights[#view.nights + 1] = { id = p.nid, raid = p.raid, at = p.at or e.t, deaths = p.deaths or {},
        spells = p.spells or {}, total = p.total or 0, by = e.a, t = e.t }
    end
  end
  return R
end

--- Resumen de muertes: lista ordenada { key, n } de una tabla { [key] = n }
function ns.TopCounts(t, limit)
  local out = {}
  for k, n in pairs(t or {}) do out[#out + 1] = { key = k, n = n } end
  table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return tostring(a.key) < tostring(b.key) end)
  if limit then while #out > limit do table.remove(out) end end
  return out
end

--- Suma varias noches en un "Tributo de sangre" (semana): deaths y spells acumulados
function ns.BloodTribute(nights, from, to)
  local deaths, spells, total, count = {}, {}, 0, 0
  for _, n in ipairs(nights or {}) do
    if (n.at or 0) >= (from or 0) and (n.at or 0) <= (to or math.huge) then
      count = count + 1
      for k, v in pairs(n.deaths or {}) do deaths[k] = (deaths[k] or 0) + v end
      for k, v in pairs(n.spells or {}) do spells[k] = (spells[k] or 0) + v end
      total = total + (n.total or 0)
    end
  end
  return { deaths = deaths, spells = spells, total = total, nights = count }
end

------------------------------------------------------------------------ pg
function ns.NewPgReducer()
  local R = {}
  function R.reset(view) view.aspirants, view.votes = {}, {} end
  function R.apply(view, e)
    local p = e.p or {}
    if e.k == "pg.add" and p.pid then
      local old = view.aspirants[p.pid]
      view.aspirants[p.pid] = { id = p.pid, name = p.name, class = p.class, spec = p.spec, note = p.note,
        since = old and old.since or (p.since or e.t), state = old and old.state or "TRIAL", by = e.a, t = e.t }
    elseif e.k == "pg.vote" and p.pid and view.aspirants[p.pid] then
      sub(view.votes, p.pid)[e.a] = { vote = p.vote, note = p.note, t = e.t }
    elseif e.k == "pg.decide" and p.pid and view.aspirants[p.pid] then
      local a = view.aspirants[p.pid]
      a.state, a.decidedBy, a.decidedAt, a.reason = p.state, e.a, e.t, p.reason
    elseif e.k == "pg.remove" and p.pid then
      view.aspirants[p.pid] = nil; view.votes[p.pid] = nil
    end
  end
  return R
end

function ns.VoteTally(votes)
  local yes, no = 0, 0
  for _, v in pairs(votes or {}) do if v.vote == "yes" then yes = yes + 1 elseif v.vote == "no" then no = no + 1 end end
  return yes, no
end

--- Bandas a las que fue un aspirante desde que entró a prueba (listas de Las Cadenas)
function ns.TrialRaids(name, since, rolls)
  local n = 0
  for _, r in pairs(rolls or {}) do if (r.t or 0) >= (since or 0) and r.present[name] then n = n + 1 end end
  return n
end

------------------------------------------------------------------------ fg
function ns.NewFgReducer()
  local R = {}
  function R.reset(view) view.crafters, view.orders = {}, {} end
  function R.apply(view, e)
    local p = e.p or {}
    if e.k == "fg.recipes" and p.prof then
      local mine = sub(view.crafters, e.a)
      local cur = mine[p.prof]
      if not cur or (cur.t or 0) <= e.t then mine[p.prof] = { rank = p.rank, max = p.max, list = p.list or {}, t = e.t } end
    elseif e.k == "fg.order" and p.oid then
      view.orders[p.oid] = { id = p.oid, item = p.item, itemId = p.itemId, crafter = p.crafter, note = p.note, mats = p.mats,
        by = e.a, t = e.t, state = "OPEN" }
    elseif e.k == "fg.ostate" and p.oid and view.orders[p.oid] then
      local o = view.orders[p.oid]
      -- solo el artesano (o quien lo pidió, para cancelar) cambia un pedido
      if e.a == o.by and p.state == "CANCELLED" then o.state = "CANCELLED"
      elseif (e.a == o.crafter or not o.crafter) and (p.state == "ACCEPTED" or p.state == "DONE") then
        o.state, o.crafter = p.state, e.a
      end
      o.tState = e.t
    end
  end
  return R
end

--- Artesanos que saben hacer algo cuyo nombre contiene `q` (sin mayúsculas). Devuelve { { name, prof, recipe } }
function ns.FindCrafters(crafters, q, limit)
  q = tostring(q or ""):lower()
  local out = {}
  if q == "" then return out end
  for name, profs in pairs(crafters or {}) do
    for prof, data in pairs(profs) do
      for _, r in ipairs(data.list or {}) do
        local n = r[2] or r.n
        if n and n:lower():find(q, 1, true) then
          out[#out + 1] = { name = name, prof = prof, recipe = n, id = r[1] or r.id }
          if limit and #out >= limit then return out end
        end
      end
    end
  end
  table.sort(out, function(a, b) if a.recipe ~= b.recipe then return a.recipe < b.recipe end return a.name < b.name end)
  return out
end

------------------------------------------------------------------------ ba
function ns.NewBaReducer()
  local R = {}
  function R.reset(view) view.tabs, view.reqs, view.dues = {}, {}, {} end
  function R.apply(view, e)
    local p = e.p or {}
    if e.k == "ba.tab" and p.tab then
      local cur = view.tabs[p.tab]
      if not cur or (cur.t or 0) <= e.t then view.tabs[p.tab] = { name = p.name, items = p.items or {}, t = e.t, by = e.a } end
    elseif e.k == "ba.money" and p.money then
      if (view.moneyT or 0) <= e.t then view.money, view.moneyT = p.money, e.t end
    elseif e.k == "ba.req" and p.itemId then
      view.reqs[e.id] = { id = e.id, name = e.a, itemId = p.itemId, qty = p.qty or 1, note = p.note, t = e.t, state = "PENDING" }
    elseif e.k == "ba.reqstate" and p.rid and view.reqs[p.rid] then
      view.reqs[p.rid].state, view.reqs[p.rid].by = p.state, e.a
    elseif e.k == "ba.dues" and p.name then
      local d = sub(view.dues, p.name)
      d.paid = (d.paid or 0) + (p.gold or 0); d.t = e.t; d.note = p.note
      d.weeks = d.weeks or {}
      if p.week then d.weeks[p.week] = true end
    end
  end
  return R
end

--- Total de cada objeto en todas las pestañas: { [itemId] = count }
function ns.BankTotals(tabs)
  local out = {}
  for _, tab in pairs(tabs or {}) do
    for id, n in pairs(tab.items or {}) do out[id] = (out[id] or 0) + n end
  end
  return out
end

------------------------------------------------------------------------ fm
function ns.NewFmReducer()
  local R = {}
  function R.reset(view) view.fame = {} end
  function R.apply(view, e)
    local p = e.p or {}
    if e.k == "fm.add" and p.fid then
      view.fame[p.fid] = { id = p.fid, title = p.title, desc = p.desc, names = p.names or {}, icon = p.icon,
        cat = p.cat or "deed", at = p.at or e.t, by = e.a }
    elseif e.k == "fm.remove" and p.fid then
      view.fame[p.fid] = nil
    end
  end
  return R
end

------------------------------------------------------------------------ su
function ns.NewSuReducer()
  local R = {}
  function R.reset(view) view.challenges, view.lottos, view.bets = {}, {}, {} end
  function R.apply(view, e)
    local p = e.p or {}
    local k = e.k
    if k == "su.challenge" and p.cid then
      if p.remove then view.challenges[p.cid] = nil return end
      local old = view.challenges[p.cid]
      view.challenges[p.cid] = { id = p.cid, title = p.title, desc = p.desc, reward = p.reward or 0, week = p.week,
        done = old and old.done or nil, winners = old and old.winners or nil, t = e.t, by = e.a }
    elseif k == "su.done" and p.cid and view.challenges[p.cid] then
      view.challenges[p.cid].done, view.challenges[p.cid].winners = e.t, p.names or {}
    elseif k == "su.lotto" and p.lid then
      local old = view.lottos[p.lid]
      view.lottos[p.lid] = { id = p.lid, title = p.title, price = p.price or 0, prize = p.prize, closes = p.closes,
        tickets = old and old.tickets or {}, winner = old and old.winner, t = e.t, by = e.a }
    elseif k == "su.ticket" and p.lid and view.lottos[p.lid] and not view.lottos[p.lid].winner then
      local l = view.lottos[p.lid]
      l.tickets[p.name] = (l.tickets[p.name] or 0) + (p.n or 1)
    elseif k == "su.draw" and p.lid and view.lottos[p.lid] then
      view.lottos[p.lid].winner, view.lottos[p.lid].drawnAt = p.winner, e.t
    elseif k == "su.bet" and p.bid then
      local old = view.bets[p.bid]
      view.bets[p.bid] = { id = p.bid, title = p.title, options = p.options or {}, closes = p.closes,
        wagers = old and old.wagers or {}, result = old and old.result, t = e.t, by = e.a }
    elseif k == "su.wager" and p.bid and view.bets[p.bid] then
      local b = view.bets[p.bid]
      if b.result or (b.closes and e.t > b.closes) then return end
      b.wagers[e.a] = { option = p.option, amount = p.amount, t = e.t }
    elseif k == "su.settle" and p.bid and view.bets[p.bid] then
      view.bets[p.bid].result, view.bets[p.bid].settledAt = p.option, e.t
    end
  end
  return R
end

--- Sorteo determinista: con la semilla (por ejemplo el id del sorteo) elige un boleto. tickets = { [name] = n }
function ns.LottoPick(tickets, seed)
  local names, total = {}, 0
  for n, c in pairs(tickets or {}) do names[#names + 1] = n; total = total + c end
  table.sort(names)
  if total == 0 then return nil end
  local h = 5381
  local s = tostring(seed or "")
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
  local pick = h % total + 1
  for _, n in ipairs(names) do
    pick = pick - tickets[n]
    if pick <= 0 then return n end
  end
end

--- Reparto de un juramento: los que acertaron recuperan lo suyo y se reparten lo de los que fallaron en proporción.
-- Devuelve { [name] = delta } (positivo = gana óbolos, negativo = los pierde)
function ns.SettleBet(wagers, option)
  local winPool, losePool = 0, 0
  for _, w in pairs(wagers or {}) do
    if w.option == option then winPool = winPool + w.amount else losePool = losePool + w.amount end
  end
  local out = {}
  for name, w in pairs(wagers or {}) do
    if w.option == option then
      out[name] = winPool > 0 and math.floor(losePool * w.amount / winPool) or 0
    else
      out[name] = winPool > 0 and -w.amount or 0   -- si nadie acierta, nadie pierde
    end
  end
  return out
end

return ns
