--[[ Modules/Agenda/CalendarLogic.lua — 2.6: lo puro del calendario del juego (testeable).
  · Qué fechas de una convocatoria hay que tener publicadas (semanal / mensual / diaria / única) en una ventana.
  · Clave para reconocer un evento ya publicado (misma fecha y hora; el título solo ayuda si coincide la banda).
  · Qué banda del calendario (CalendarEventGetTextures) corresponde a la banda de la convocatoria.
]]
local _, ns = ...
ns = ns or {}

-- Días hacia delante que se mantienen publicados en el calendario según la repetición.
ns.CAL_HORIZON = { weekly = 28, monthly = 35, daily = 7, none = 35 }   -- dentro del mes actual y el siguiente (lo que el servidor manda)

--- Fechas (epoch) de una convocatoria dentro de [now, now + horizonte]. ev = { at, rep, cancelled }
function ns.CalendarOccurrences(ev, now, dateFn, timeFn)
  local out = {}
  if not ev or ev.cancelled or not ev.at then return out end
  local rep = ev.rep or "none"
  local horizon = now + (ns.CAL_HORIZON[rep] or 28) * 86400
  local t = ns.NextOccurrence(ev.at, ev.rep, now, 0, dateFn, timeFn)
  local guard = 0
  while t and t <= horizon and guard < 40 do
    if t >= now then out[#out + 1] = t end
    if not ev.rep or rep == "none" then break end
    local nxt = ns.NextOccurrence(ev.at, ev.rep, t + 60, 0, dateFn, timeFn)
    if not nxt or nxt <= t then break end
    t = nxt
    guard = guard + 1
  end
  return out
end

--- Clave de un minuto concreto (para cruzar convocatorias con eventos del calendario)
function ns.CalendarSlot(at, dateFn) return (dateFn or date)("%Y%m%d%H%M", at) end

local function lower(s) return tostring(s or ""):lower() end

--- ¿El título del calendario es el de esa banda? (por nombre local, nombre inglés o palabra clave de la textura)
local TEX_HINT = { ICC = "icecrown", RS = "ruby", TOC = "argentraid", ULD = "ulduar", NAXX = "naxx", OS = "chamber",
  EOE = "malygos", VOA = "archavon", ONY = "onyxia" }

--- Elige la banda del calendario. list = { { index, title, texture } }, raid = { key, name, nameES }.
-- Devuelve index, entry (o nil si no hay ninguna que sea esa banda).
function ns.MatchCalendarTexture(list, raid, size, heroic)
  if not raid then return nil end
  local best, bestScore
  local names = { lower(raid.nameES), lower(raid.name) }
  local hint = TEX_HINT[raid.key]
  for _, e in ipairs(list or {}) do
    local title, tex = lower(e.title), lower(e.texture)
    local score = 0
    for _, n in ipairs(names) do if n ~= "" and title:find(n, 1, true) then score = 10 end end
    if score == 0 and hint and (tex:find(hint, 1, true) or title:find(hint, 1, true)) then score = 8 end
    if score > 0 then
      if size and title:find(tostring(size), 1, true) then score = score + 3 end
      local isH = title:find("heroic", 1, true) or title:find("heroico", 1, true) or title:find("(h)", 1, true) or tex:find("heroic", 1, true)
      if heroic and isH then score = score + 2 elseif not heroic and isH then score = score - 2 end
      if not bestScore or score > bestScore then best, bestScore = e, score end
    end
  end
  if best then return best.index, best end
  return nil
end

--[[ Publicador del calendario (igual en Eternal Reapers y El Tártaro).
  CalendarAddEvent es una función protegida: desde un temporizador el juego la bloquea sin dar error. El publicador guarda
  las fechas que faltan y escribe UNA en cada acción normal del jugador (clic en el mundo, salto o botón del addon), que es
  cuando el juego la puede aceptar. Una fecha solo cuenta como publicada cuando se lee de vuelta en el calendario.
  Si el juego bloquea también un tipo de acción, deja de usarla; si las bloquea todas, se para y avisa.
  o.read() -> { [slot] = evento } · o.push(item) -> ok, motivo · o.valid(item) · o.confirm(item) · o.done(n) · o.fail(motivo, item)
]]
function ns.NewCalendarPublisher(o)
  local P = { queue = {}, n = 0, bad = {}, ready = false, nextTry = 0 }
  local clock = CreateFrame("Frame"); clock:Hide()
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "CALENDAR_UPDATE_EVENT_LIST", "CALENDAR_UPDATE_ERROR", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do ev:RegisterEvent(e) end
  local calls = {}

  local function open() return CalendarFrame and CalendarFrame:IsShown() end
  local function finish()
    if #P.queue > 0 or P.waiting then return end
    local n = P.n
    P.n = 0
    if o.done then o.done(n) end
  end
  local function drop(item) for i, q in ipairs(P.queue) do if q == item then table.remove(P.queue, i) return end end end

  --- Pide el calendario y llama a fn cuando el servidor ya ha contestado: con el calendario vacío se duplicarían fechas.
  function P:Refresh(fn)
    if not (OpenCalendar and CalendarGetDate) then return end
    if not open() then
      local _, month, _, year = CalendarGetDate()
      if month and month > 0 and CalendarSetAbsMonth then CalendarSetAbsMonth(month, year) end   -- los meses se leen respecto al que se está mirando
    end
    OpenCalendar()
    if fn then calls[#calls + 1] = { fn = fn, at = GetTime() + 2 }; clock:Show() end
  end

  --- items = { { ev, at } }
  function P:Add(items)
    local seen = {}
    for _, q in ipairs(self.queue) do seen[ns.CalendarSlot(q.at)] = true end
    for _, it in ipairs(items) do
      local slot = ns.CalendarSlot(it.at)
      if not seen[slot] then seen[slot] = true; self.queue[#self.queue + 1] = it end
    end
  end
  function P:Pending() return #self.queue end

  local function failed(item, why, blocked)
    P.waiting = nil
    if blocked then
      P.bad[blocked] = (P.bad[blocked] or 0) + 1
      P.nextTry = GetTime() + 1
      if (P.bad.down or 0) >= 2 and (P.bad.up or 0) >= 2 and (P.bad.jump or 0) >= 2 then
        wipe(P.queue)
        P.n = 0
        if not P.off then P.off = true; o.fail("blocked", item) end
      end
      return
    end
    item.tries = (item.tries or 0) + 1
    P.nextTry = GetTime() + 10
    drop(item)
    if item.tries < 3 then P.queue[#P.queue + 1] = item else o.fail(why, item); finish() end
  end

  --- Se llama SIEMPRE desde una acción del jugador. source = "down" | "up" | "jump" | "button"
  function P:Try(source)
    if #self.queue == 0 or self.waiting or self.off or not self.ready then return end
    if (self.bad[source] or 0) >= 2 or GetTime() < self.nextTry or InCombatLockdown() or open() then return end
    if CalendarIsActionPending and CalendarIsActionPending() then return end
    if CanEditGuildEvent and not CanEditGuildEvent() then wipe(self.queue); self.n = 0; o.fail("rank") return end
    local slots = o.read()
    local item = self.queue[1]
    while item and (slots[ns.CalendarSlot(item.at)] or item.at <= time() or (o.valid and not o.valid(item))) do
      if slots[ns.CalendarSlot(item.at)] and o.confirm then o.confirm(item) end
      table.remove(self.queue, 1)
      item = self.queue[1]
    end
    if not item then finish() return end
    self.nextTry = GetTime() + 2
    self.waiting = { item = item, t = GetTime(), source = source }
    clock:Show()
    local ok, err = o.push(item)
    if not ok and self.waiting then failed(item, err) end
  end

  local function check()                                   -- ¿está ya en el calendario?
    local w = P.waiting
    if not w then return end
    if o.read()[ns.CalendarSlot(w.item.at)] then
      P.waiting = nil
      P.n = P.n + 1
      drop(w.item)
      if o.confirm then o.confirm(w.item) end
      finish()
    elseif GetTime() - w.t > 12 then failed(w.item, w.err) end
  end

  local acc = 0
  clock:SetScript("OnUpdate", function(self, dt)
    acc = acc + dt
    if acc < 1 then return end
    acc = 0
    if P.ready then
      local now = GetTime()
      for i = #calls, 1, -1 do if calls[i].at <= now then table.remove(calls, i).fn() end end
    end
    if P.waiting and GetTime() - P.waiting.t >= 2 then check() end
    if not P.waiting and (#calls == 0 or not P.ready) then self:Hide() end
  end)
  ev:SetScript("OnEvent", function(_, e, a1, a2)
    if e == "CALENDAR_UPDATE_EVENT_LIST" then
      P.ready = true
      if #calls > 0 or P.waiting then clock:Show() end
    elseif not P.waiting then return
    elseif e == "CALENDAR_UPDATE_ERROR" then P.waiting.err = a1; P.waiting.t = P.waiting.t - 12      -- el motivo lo da el propio juego
    elseif tostring(a2):find("CalendarAddEvent", 1, true) then failed(P.waiting.item, nil, P.waiting.source) end
  end)

  WorldFrame:HookScript("OnMouseDown", function() P:Try("down") end)
  WorldFrame:HookScript("OnMouseUp", function() P:Try("up") end)
  hooksecurefunc("JumpOrAscendStart", function() P:Try("jump") end)
  return P
end

return ns
