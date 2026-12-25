--[[ Modules/Jueces.lua — Los Tres Jueces: el botín en vivo. Lógica y mensajes (la interfaz está en JuecesUI.lua).
  Un oficial (el juez) abre una sesión con el botín del cadáver o con objetos añadidos a mano. Cada objeto se juzga
  con un método:
    council  Consejo: cada alma responde (BiS / Mejora / Menor / Secundaria / Paso) y el consejo vota.
    auction  Subasta de óbolos: pujas durante N segundos; gana la más alta que se pueda pagar.
    sr       SoftReserve: tiran solo quienes lo reservaron en la lista abierta (si nadie, tirada libre).
    roll     Tirada libre: /roll 1-100, gana la más alta.
  Mensajes por la banda (Comm, distribución RAID): LS sesión, LI estado de un objeto, LR respuesta, LV voto,
  LB puja, LA entrega, LX cierre. La entrega final es una entrada lt.award (y ob.charge si fue subasta).
]]
local _, ns = ...
local TT, L = ns.TT, ns.L
local Util, Perm = ns.Util, ns.Permissions
local Comm = TT.Comm
local Kit = TT.UI.Kit

local J = {}
TT.Jueces = J
LibStub("AceEvent-3.0"):Embed(J)
LibStub("AceTimer-3.0"):Embed(J)

J.METHODS = { "council", "auction", "sr", "roll" }
J.METHOD_LABEL = { council = "Consejo", auction = "Subasta de óbolos", sr = "SoftReserve", roll = "Tirada libre" }
J.RESPONSE_LABEL = { BIS = "BiS", MAIN = "Mejora", MINOR = "Mejora menor", OFF = "Secundaria", PASS = "Paso" }
J.RESPONSE_COLOR = { BIS = "soul", MAIN = "harvest", MINOR = "sky", OFF = "violet", PASS = "textDim" }

function J:HasLive() return self.session ~= nil end
function J:IsJudge() return self.session and self.session.owner == TT:Me() end
local function changed() TT:SendMessage("TT_LOOT_CHANGED") end

------------------------------------------------------------------------ SoftReserve
function J:OpenLists()
  local out = {}
  for _, l in pairs(TT:View("lt").lists or {}) do if l.open then out[#out + 1] = l end end
  table.sort(out, function(a, b) return a.t > b.t end)
  return out
end
function J:CurrentList() return self:OpenLists()[1] end
function J:Reservers(itemId)
  local list = self:CurrentList()
  if not list then return {} end
  return ns.Reservers(TT:View("lt").reserves[list.id], itemId)
end
function J:MyReserves(listId) return (TT:View("lt").reserves[listId] or {})[TT:Me()] or {} end

------------------------------------------------------------------------ sesión
local function newItem(link, method)
  local itemId = Util.ItemIdFrom(link)
  return { iid = tostring(itemId) .. ":" .. math.random(1000, 9999), link = link, itemId = itemId, method = method or "council",
           state = "WAIT", responses = {}, votes = {}, bids = {}, rolls = {} }
end

--- Método por defecto de un objeto: SR si alguien lo reservó, si no el de la sesión
function J:DefaultMethod(itemId, fallback)
  if #self:Reservers(itemId) > 0 then return "sr" end
  return fallback or "council"
end

--- Abre una sesión con una lista de enlaces. Solo oficiales.
function J:Open(links, method)
  if not Perm.IsOfficer() then return end
  local s = { sid = TT:NewId(), owner = TT:Me(), items = {}, order = {}, t = time() }
  for _, link in ipairs(links or {}) do
    local it = newItem(link, self:DefaultMethod(Util.ItemIdFrom(link), method))
    s.items[it.iid] = it; s.order[#s.order + 1] = it.iid
  end
  self.session = s
  self:Broadcast()
  changed()
  Kit.Say(format(L["Los Jueces abren el botín: %d objetos. Responded en el addon (/tartaro botin)."], #s.order))
  return s
end

function J:AddItem(link, method)
  local s = self.session
  if not (s and self:IsJudge()) then return end
  local it = newItem(link, self:DefaultMethod(Util.ItemIdFrom(link), method))
  s.items[it.iid] = it; s.order[#s.order + 1] = it.iid
  self:Broadcast()
  changed()
  return it
end

--- Estado compartido de la sesión (lo justo para que los demás pinten la ventana)
function J:Snapshot()
  local s = self.session
  local items = {}
  for _, iid in ipairs(s.order) do
    local it = s.items[iid]
    items[#items + 1] = { iid = iid, link = it.link, itemId = it.itemId, method = it.method, state = it.state, ends = it.ends,
      winner = it.winner, price = it.price }
  end
  return { sid = s.sid, owner = s.owner, items = items }
end
function J:Broadcast() if self.session then Comm:Send("LS", self:Snapshot(), "RAID", nil, "ALERT") end end

function J:Close()
  if not self:IsJudge() then return end
  Comm:Send("LX", { sid = self.session.sid }, "RAID", nil, "ALERT")
  self.session = nil
  changed()
end

function J:Item(iid) return self.session and self.session.items[iid] end

--- El juez cambia el método o arranca el juicio de un objeto
function J:SetMethod(iid, method)
  local it = self:Item(iid)
  if not (it and self:IsJudge()) or it.state == "DONE" then return end
  it.method = method; it.state = "WAIT"; it.ends = nil
  self:SendItem(it); changed()
end

function J:SendItem(it)
  Comm:Send("LI", { sid = self.session.sid, iid = it.iid, method = it.method, state = it.state, ends = it.ends, winner = it.winner,
    price = it.price }, "RAID", nil, "ALERT")
end

function J:Start(iid)
  local it = self:Item(iid)
  if not (it and self:IsJudge()) or it.state == "DONE" then return end
  local cfg = TT:Config()
  it.state = "OPEN"
  it.responses, it.votes, it.bids, it.rolls = {}, {}, {}, {}
  if it.method == "auction" then
    it.ends = time() + (cfg.ob.auctionSeconds or 30)
    Kit.Say(format(L["Subasta: %s. Puja mínima %d óbolos, %d segundos. Puja en el addon."], it.link, cfg.ob.minBid, cfg.ob.auctionSeconds))
    J:ScheduleTimer(function() J:Resolve(iid) end, cfg.ob.auctionSeconds + 1)
  elseif it.method == "roll" or it.method == "sr" then
    it.ends = time() + 20
    local only = it.method == "sr" and self:Reservers(it.itemId) or {}
    if it.method == "sr" and #only > 0 then
      Kit.Say(format(L["SoftReserve: %s. Tiran solo: %s. /roll"], it.link, table.concat(only, ", ")))
    else
      if it.method == "sr" then it.method = "roll" end
      Kit.Say(format(L["Tirada libre: %s. /roll en 20 segundos."], it.link))
    end
    J:ScheduleTimer(function() J:Resolve(iid) end, 21)
  else
    it.ends = time() + (cfg.lc.voteSeconds or 90)
    Kit.Say(format(L["Consejo: %s. Responde en el addon."], it.link))
  end
  self:SendItem(it); changed()
end

--- Cierra el juicio y propone ganador (el juez confirma la entrega)
function J:Resolve(iid)
  local it = self:Item(iid)
  if not (it and self:IsJudge()) or it.state ~= "OPEN" then return end
  it.state = "CLOSED"
  if it.method == "auction" then
    local w = ns.AuctionWinner(it.bids, TT.Obolos:Balances(), TT:Config().ob.allowNegative)
    if w then it.proposed, it.price = w.name, w.amount end
  elseif it.method == "roll" or it.method == "sr" then
    local only = it.method == "sr" and self:Reservers(it.itemId) or nil
    it.proposed = ns.RollWinner(it.rolls, only)
  else
    local rank = ns.CouncilRanking(self:Candidates(it))
    it.proposed = rank[1] and rank[1].name
  end
  if it.proposed then
    Kit.Say(format(L["%s: propuesta para %s%s."], it.link, it.proposed, it.price and format(L[" por %d óbolos"], it.price) or ""))
  else
    Kit.Say(format(L["%s: nadie lo quiere."], it.link))
  end
  self:SendItem(it); changed()
end

--- Candidatos del consejo con votos: { [name] = { response, note, ilvl, votes = { voter = true } } }
function J:Candidates(it)
  local out = {}
  for name, r in pairs(it.responses) do
    out[name] = { response = r.response, note = r.note, ilvl = r.ilvl, roll = r.roll, votes = it.votes[name] or {} }
  end
  return out
end

--- Entrega final: libro + óbolos si fue subasta
function J:Award(iid, name, price)
  local it = self:Item(iid)
  if not (it and self:IsJudge()) or not name then return end
  local method = it.method
  local list = self:CurrentList()
  local entry = TT:Append("lt.award", { itemId = it.itemId, link = it.link, name = name, method = method, price = price,
    response = it.responses[name] and it.responses[name].response, raid = self:RaidKey(), listId = list and list.id })
  if not entry then return end
  if method == "auction" and price and price > 0 then
    TT.Obolos:Charge(name, price, format(L["Botín: %s"], it.link), { item = it.itemId })
  end
  it.state, it.winner, it.price = "DONE", name, price
  Kit.Say(format(L["Los Jueces entregan %s a %s%s."], it.link, name, price and price > 0 and format(L[" por %d óbolos"], price) or ""))
  self:SendItem(it); changed()
end

function J:RaidKey()
  local zone = GetRealZoneText and GetRealZoneText() or ""
  for _, r in ipairs(ns.Data.Raids) do if r.nameES == zone or r.name == zone then return r.key end end
end

------------------------------------------------------------------------ lo que hace cada alma
local SLOTS = { INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
  INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
  INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
  INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 },
  INVTYPE_SHIELD = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 } }

--- Nivel de objeto que llevo en esa ranura (el peor de las dos si hay dos)
function J.EquippedLevel(link)
  local _, _, _, _, _, _, _, _, equipLoc = GetItemInfo(link or "")
  local slots = SLOTS[equipLoc or ""]
  if not slots then return nil end
  local worst
  for _, s in ipairs(slots) do
    local l = GetInventoryItemLink("player", s)
    local lvl = l and select(4, GetItemInfo(l)) or 0
    if not worst or lvl < worst then worst = lvl end
  end
  return worst
end

function J:Respond(iid, response, note)
  local s = self.session
  if not s then return end
  local it = s.items[iid]
  if not it then return end
  local payload = { sid = s.sid, iid = iid, response = response, note = note, ilvl = J.EquippedLevel(it.link) }
  it.responses[TT:Me()] = { response = response, note = note, ilvl = payload.ilvl }
  Comm:Send("LR", payload, "RAID", nil, "ALERT")
  changed()
end

function J:Vote(iid, cand, on)
  local s = self.session
  if not (s and Perm.IsCouncil()) then return end
  local it = s.items[iid]
  if not it then return end
  it.votes[cand] = it.votes[cand] or {}
  it.votes[cand][TT:Me()] = on and true or nil
  Comm:Send("LV", { sid = s.sid, iid = iid, cand = cand, on = on }, "RAID", nil, "ALERT")
  changed()
end

function J:Bid(iid, amount)
  local s = self.session
  local it = s and s.items[iid]
  if not (it and it.method == "auction" and it.state == "OPEN") then return false, L["Esa subasta no está abierta."] end
  local cfg = TT:Config().ob
  amount = math.floor(tonumber(amount) or 0)
  if amount < cfg.minBid then return false, format(L["La puja mínima es %d óbolos."], cfg.minBid) end
  local best = 0
  for _, b in ipairs(it.bids) do if b.amount > best then best = b.amount end end
  if best > 0 and amount < best + cfg.bidStep then return false, format(L["Tienes que pujar al menos %d."], best + cfg.bidStep) end
  if not cfg.allowNegative and amount > TT.Obolos:Balance(TT:Me()).net then return false, L["No tienes tantos óbolos."] end
  it.bids[#it.bids + 1] = { name = TT:Me(), amount = amount, t = time() }
  Comm:Send("LB", { sid = s.sid, iid = iid, amount = amount }, "RAID", nil, "ALERT")
  changed()
  return true
end

------------------------------------------------------------------------ mensajes
local function sameSession(d) return type(d) == "table" and J.session and d.sid == J.session.sid end
local function inGroup(name)
  for _, n in ipairs(Kit.GroupNames()) do if n == name then return true end end
  return false
end

Comm:On("LS", function(d, sender)
  if type(d) ~= "table" or d.owner ~= sender or ns.Permissions.LevelOf(sender) < ns.Permissions.LEVEL.OFFICER then return end
  local old = J.session and J.session.sid == d.sid and J.session or nil
  local s = { sid = d.sid, owner = d.owner, items = {}, order = {} }
  for _, x in ipairs(d.items or {}) do
    local prev = old and old.items[x.iid]
    s.items[x.iid] = { iid = x.iid, link = x.link, itemId = x.itemId, method = x.method, state = x.state, ends = x.ends,
      winner = x.winner, price = x.price, responses = prev and prev.responses or {}, votes = prev and prev.votes or {},
      bids = prev and prev.bids or {}, rolls = prev and prev.rolls or {} }
    s.order[#s.order + 1] = x.iid
  end
  local fresh = not old
  J.session = s
  changed()
  if fresh then
    TT.UI:Toast(format(L["Los Jueces abren el botín (%d objetos)."], #s.order), "soul", "Interface\\Icons\\INV_Misc_Bag_10_Red")
    if J.ShowPopup then J:ShowPopup() end
  end
end)

Comm:On("LI", function(d, sender)
  if not sameSession(d) or sender ~= J.session.owner then return end
  local it = J.session.items[d.iid]
  if not it then return end
  if d.state == "OPEN" and it.state ~= "OPEN" then it.responses, it.votes, it.bids, it.rolls = {}, {}, {}, {} end
  it.method, it.state, it.ends, it.winner, it.price = d.method, d.state, d.ends, d.winner, d.price
  changed()
  if d.state == "OPEN" and J.ShowPopup then J:ShowPopup() end
end)

Comm:On("LR", function(d, sender)
  if not sameSession(d) then return end
  local it = J.session.items[d.iid]
  if it and it.state == "OPEN" then
    it.responses[sender] = { response = d.response, note = d.note, ilvl = d.ilvl }
    changed()
  end
end)

Comm:On("LV", function(d, sender)
  if not sameSession(d) or ns.Permissions.LevelOf(sender) < ns.Permissions.LEVEL.COUNCIL then return end
  local it = J.session.items[d.iid]
  if not it or type(d.cand) ~= "string" then return end
  it.votes[d.cand] = it.votes[d.cand] or {}
  it.votes[d.cand][sender] = d.on and true or nil
  changed()
end)

Comm:On("LB", function(d, sender)
  if not sameSession(d) then return end
  local it = J.session.items[d.iid]
  if it and it.state == "OPEN" and it.method == "auction" and type(d.amount) == "number" then
    it.bids[#it.bids + 1] = { name = sender, amount = d.amount, t = time() }
    -- anti-francotirador: una puja en los últimos 5 s alarga 5 s
    if J:IsJudge() and it.ends and it.ends - time() < 5 then
      it.ends = time() + 5
      J:SendItem(it)
      J:ScheduleTimer(function() if it.ends and time() >= it.ends then J:Resolve(it.iid) end end, 6)
    end
    changed()
  end
end)

Comm:On("LX", function(d, sender)
  if sameSession(d) and sender == J.session.owner then J.session = nil; changed() end
end)

-- Las tiradas /roll de la banda: "Nombre tira los dados y obtiene 57 (1-100)" (RANDOM_ROLL_RESULT del cliente)
local rollPattern
J:RegisterEvent("CHAT_MSG_SYSTEM", function(_, msg)
  if not J.session then return end
  if not rollPattern then
    local p = RANDOM_ROLL_RESULT:gsub("([%(%)%-%.])", "%%%1")
    p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    rollPattern = "^" .. p .. "$"
  end
  local name, roll, lo, hi = msg:match(rollPattern)
  if not name then return end
  roll, lo, hi = tonumber(roll), tonumber(lo), tonumber(hi)
  if lo ~= 1 or hi ~= 100 then return end
  name = Util.NormalizeName(name)
  for _, iid in ipairs(J.session.order) do
    local it = J.session.items[iid]
    if it.state == "OPEN" and (it.method == "roll" or it.method == "sr") and not it.rolls[name] and inGroup(name) then
      it.rolls[name] = roll
      changed()
      break
    end
  end
end)

-- El botín del cadáver queda a mano del juez: objetos de calidad mínima o mejor
J:RegisterEvent("LOOT_OPENED", function()
  if not Perm.IsOfficer() then return end
  local min = TT:Config().lc.minQuality or 4
  local links = {}
  for i = 1, GetNumLootItems() do
    local _, _, _, quality = GetLootSlotInfo(i)
    local link = GetLootSlotLink(i)
    if link and quality and quality >= min then links[#links + 1] = link end
  end
  J.lastLoot = links
  if #links > 0 then changed() end
end)
