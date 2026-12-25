--[[ Modules/Guild/LegendsLogic.lua — 2.6: rastreo automático de las cadenas de los legendarios (sin UI, testeable).
  Cada segador que fragmenta lee en su propio cliente el registro de misiones, las misiones ya entregadas y los
  fragmentos de sus bolsas; este archivo traduce eso a "en qué etapa va" y "cuántos fragmentos lleva".

  Entrada de LegendProgress(kind, input):
    input.done  = { [questId] = true }                      misiones entregadas (GetQuestsCompleted)
    input.log   = { [questId] = { cur, goal, complete } }   misiones en el registro (GetQuestLogLeaderBoard)
    input.items = { [itemId] = n }                          GetItemCount (con banco)
]]
local _, ns = ...
ns = ns or {}

-- Ids de misiones y objetos (iguales para Horda y Alianza en 3.3.5a; nombres esES en los Locales).
ns.LEGEND_CHAINS = {
  SHADOWMOURNE = {
    item = 50274, itemGoal = 50,           -- Fragmento de escarcha de las Sombras
    steps = {
      { q = 24545, key = "sacred", name = "The Sacred and the Corrupt" },
      { q = 24743, key = "edge", name = "Shadow's Edge" },
      { q = 24547, key = "souls", name = "A Feast of Souls", goal = 1000 },
      { q = 24749, key = "unholy", name = "Unholy Infusion", infusion = true },
      { q = 24756, key = "blood", name = "Blood Infusion", infusion = true },
      { q = 24757, key = "frost", name = "Frost Infusion", infusion = true },
      { q = 24548, key = "shards", name = "The Splintered Throne", goal = 50, item = 50274 },
      { q = 24549, key = "forge", name = "Shadowmourne..." },
      { q = 24748, key = "lk", name = "The Lich King's Last Stand" },
    },
  },
  VALANYR = {
    item = 45038, itemGoal = 30,           -- Fragmento de Val'anyr
    steps = {
      { q = 13622, key = "frags", name = "Ancient History", goal = 30, item = 45038 },
      { q = 13629, key = "hammer", name = "Val'anyr, Hammer of Ancient Kings" },
    },
  },
}

--- Todas las misiones que hay que vigilar: { [questId] = kind }
function ns.LegendQuestIds()
  local out = {}
  for kind, c in pairs(ns.LEGEND_CHAINS) do for _, s in ipairs(c.steps) do out[s.q] = kind end end
  return out
end

--- "Almas cosechadas: 345/1000" -> 345, 1000
function ns.ParseObjective(text)
  local a, b = tostring(text or ""):match("(%d+)%s*/%s*(%d+)")
  return tonumber(a), tonumber(b)
end

--- Progreso de un legendario. Devuelve nil si el jugador no ha empezado (ni misiones ni fragmentos).
-- { step, steps, stage (clave), cur, goal, frags, fgoal, inf = { unholy, blood, frost }, done, started }
function ns.LegendProgress(kind, input)
  local chain = ns.LEGEND_CHAINS[kind]
  if not chain then return nil end
  input = input or {}
  local done, log, items = input.done or {}, input.log or {}, input.items or {}
  local out = { steps = #chain.steps, step = #chain.steps + 1, inf = {}, fgoal = chain.itemGoal }
  local started = false
  for i, s in ipairs(chain.steps) do
    local isDone = done[s.q] and true or false
    local inLog = log[s.q]
    if isDone or inLog then started = true end
    if s.infusion then out.inf[s.key] = isDone end
    if not isDone and out.step > #chain.steps then
      out.step, out.stage = i, s.key
      if s.goal then
        local cur = inLog and inLog.cur or 0
        if s.item then cur = math.max(cur, items[s.item] or 0) end
        out.cur, out.goal = math.min(cur, s.goal), s.goal
      end
      out.inLog = inLog ~= nil
      out.ready = inLog and inLog.complete or false
    end
  end
  -- fragmentos: los de la bolsa, o todos si la etapa de fragmentos ya se entregó
  local frags = items[chain.item] or 0
  for _, s in ipairs(chain.steps) do
    if s.item == chain.item then
      if done[s.q] then frags = chain.itemGoal
      elseif log[s.q] and log[s.q].cur then frags = math.max(frags, log[s.q].cur) end
    end
  end
  out.frags = math.min(frags, chain.itemGoal)
  if frags > 0 then started = true end
  out.done = out.step > #chain.steps
  if out.done then out.stage = "done"; out.frags = chain.itemGoal end
  out.started = started
  if not started then return nil end
  return out
end

--- Firma corta para saber si el progreso cambió (y no publicarlo de más).
function ns.LegendSignature(p)
  if not p then return "" end
  return table.concat({ p.step or 0, p.cur or 0, p.frags or 0, p.inf.unholy and 1 or 0, p.inf.blood and 1 or 0,
    p.inf.frost and 1 or 0, p.ready and 1 or 0, p.done and 1 or 0 }, ":")
end

--- Paso de la cadena por su clave
function ns.LegendStep(kind, key)
  local chain = ns.LEGEND_CHAINS[kind]
  for i, s in ipairs(chain and chain.steps or {}) do if s.key == key then return s, i end end
end

return ns
