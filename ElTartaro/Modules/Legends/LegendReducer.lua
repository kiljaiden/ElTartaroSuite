--[[ Modules/Legends/LegendReducer.lua — parte "legendarios" de la vista gd (portada de Eternal Reapers 2.6).
  legends[lid] = { id, kind, player, stage, cur, goal, status, note, t, by }   legendReqs[reqId]   legendVotes[lid][voter]
  legendProg[name][kind] = progreso que publica el cliente de cada jugador (misiones y fragmentos)
]]
local _, ns = ...
ns = ns or {}

local function sub(t, k) local s = t[k]; if not s then s = {}; t[k] = s end; return s end

function ns.NewLegendReducer()
  local R = {}
  function R.reset(view) view.legends, view.legendReqs, view.legendVotes, view.legendProg = {}, {}, {}, {} end
  function R.apply(view, e)
    local p, k = e.p or {}, e.k
    if k == "gd.legendreq" and p.withdraw then
      local q = view.legendReqs[p.withdraw]
      if q and q.name == e.a and q.state == "PENDING" then q.state = "WITHDRAWN" end
    elseif k == "gd.legendreq" and p.kind then
      for _, q in pairs(view.legendReqs) do
        if q.name == e.a and q.kind == p.kind and q.state == "PENDING" then q.state = "REPLACED" end
      end
      view.legendReqs[e.id] = { id = e.id, kind = p.kind, name = e.a, note = p.note, spec = p.spec, gs = p.gs, t = e.t, state = "PENDING" }
    elseif k == "gd.legendreqstate" and p.rid and view.legendReqs[p.rid] then
      view.legendReqs[p.rid].state, view.legendReqs[p.rid].by, view.legendReqs[p.rid].reason = p.state, e.a, p.reason
    elseif k == "gd.legendprog" and p.kind then
      local mine = sub(view.legendProg, e.a)
      local cur = mine[p.kind]
      if not cur or (cur.t or 0) <= e.t then
        mine[p.kind] = { step = p.step, steps = p.steps, stage = p.stage, cur = p.cur, goal = p.goal, frags = p.frags,
                         fgoal = p.fgoal, inf = p.inf or {}, ready = p.ready, done = p.done, t = e.t }
      end
    elseif k == "gd.legend" and p.lid then
      if p.remove then view.legends[p.lid] = nil; view.legendVotes[p.lid] = nil return end
      local l = view.legends[p.lid] or { id = p.lid, created = e.t }
      for _, key in ipairs({ "kind", "player", "stage", "cur", "goal", "status", "note", "doneAt", "manual" }) do
        if p[key] ~= nil then l[key] = p[key] end
      end
      l.t, l.by = e.t, e.a
      if l.status == "DONE" and not l.doneAt then l.doneAt = e.t end
      view.legends[p.lid] = l
      if p.reqId and view.legendReqs[p.reqId] then view.legendReqs[p.reqId].state = "APPROVED" end
    elseif k == "gd.legendvote" and p.lid then
      sub(view.legendVotes, p.lid)[e.a] = p.on and true or nil
    end
  end
  return R
end

if ns.TT then ns.TT:AddReducer("gd", ns.NewLegendReducer()) end

return ns
