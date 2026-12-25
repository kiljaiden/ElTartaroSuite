--[[ Modules/Raid/RaidComp/RaidCompLogic.lua — raid composition planner, pure Lua 5.1 (unit tested).

  comp = { groups = { { { spec = 1..30 | nil, name = "Thrall" }, x5 }, ... }, bench = { x5 } }
  ns.RaidComp.SPECS        30 specs in the order of wowtbc.gg (class boxes of 3: DK, Druid, Hunter, Mage, Paladin,
                           Priest, Rogue, Shaman, Warlock, Warrior)
  ns.RaidComp.BUFFS / DEBUFFS { key, label, providers = { specIndex... } }
  RC.Coverage(comp)        → { [buffKey] = { count, by = { specIndex... } } } (bench excluded)
  RC.Encode / RC.Decode    → own format "ERC1:<groups>:<specs>:<names>"
  RC.FromWowtbc(url)       → comp (BETA: c = 2 chars per slot, 30 slots = groups 1-5 + bench; n = names split by "!")
]]
local _, ns = ...
ns = ns or {}

local RC = {}
ns.RaidComp = RC

-- role: T tank, H healer, M melee, R ranged
RC.SPECS = {
  { class = "DEATHKNIGHT", spec = "Blood", es = "Sangre", icon = "Spell_Deathknight_BloodPresence", role = "T" },
  { class = "DEATHKNIGHT", spec = "Frost", es = "Escarcha", icon = "Spell_Deathknight_FrostPresence", role = "M" },
  { class = "DEATHKNIGHT", spec = "Unholy", es = "Profano", icon = "Spell_Deathknight_UnholyPresence", role = "M" },
  { class = "DRUID", spec = "Balance", es = "Equilibrio", icon = "Spell_Nature_StarFall", role = "R" },
  { class = "DRUID", spec = "Feral", es = "Combate feral", icon = "Ability_Racial_BearForm", role = "T" },
  { class = "DRUID", spec = "Restoration", es = "Restauración", icon = "Spell_Nature_HealingTouch", role = "H" },
  { class = "HUNTER", spec = "Beast Mastery", es = "Dominio de bestias", icon = "Ability_Hunter_BeastTaming", role = "R" },
  { class = "HUNTER", spec = "Marksmanship", es = "Puntería", icon = "Ability_Marksmanship", role = "R" },
  { class = "HUNTER", spec = "Survival", es = "Supervivencia", icon = "Ability_Hunter_SwiftStrike", role = "R" },
  { class = "MAGE", spec = "Arcane", es = "Arcano", icon = "Spell_Holy_MagicalSentry", role = "R" },
  { class = "MAGE", spec = "Fire", es = "Fuego", icon = "Spell_Fire_FlameBolt", role = "R" },
  { class = "MAGE", spec = "Frost", es = "Escarcha", icon = "Spell_Frost_FrostBolt02", role = "R" },
  { class = "PALADIN", spec = "Holy", es = "Sagrado", icon = "Spell_Holy_HolyBolt", role = "H" },
  { class = "PALADIN", spec = "Protection", es = "Protección", icon = "Spell_Holy_DevotionAura", role = "T" },
  { class = "PALADIN", spec = "Retribution", es = "Reprensión", icon = "Spell_Holy_AuraOfLight", role = "M" },
  { class = "PRIEST", spec = "Discipline", es = "Disciplina", icon = "Spell_Holy_WordFortitude", role = "H" },
  { class = "PRIEST", spec = "Holy", es = "Sagrado", icon = "Spell_Holy_GuardianSpirit", role = "H" },
  { class = "PRIEST", spec = "Shadow", es = "Sombra", icon = "Spell_Shadow_ShadowWordPain", role = "R" },
  { class = "ROGUE", spec = "Assassination", es = "Asesinato", icon = "Ability_Rogue_Eviscerate", role = "M" },
  { class = "ROGUE", spec = "Combat", es = "Combate", icon = "Ability_BackStab", role = "M" },
  { class = "ROGUE", spec = "Subtlety", es = "Sutileza", icon = "Ability_Stealth", role = "M" },
  { class = "SHAMAN", spec = "Elemental", es = "Elemental", icon = "Spell_Nature_Lightning", role = "R" },
  { class = "SHAMAN", spec = "Enhancement", es = "Mejora", icon = "Spell_Nature_LightningShield", role = "M" },
  { class = "SHAMAN", spec = "Restoration", es = "Restauración", icon = "Spell_Nature_MagicImmunity", role = "H" },
  { class = "WARLOCK", spec = "Affliction", es = "Aflicción", icon = "Spell_Shadow_DeathCoil", role = "R" },
  { class = "WARLOCK", spec = "Demonology", es = "Demonología", icon = "Spell_Shadow_Metamorphosis", role = "R" },
  { class = "WARLOCK", spec = "Destruction", es = "Destrucción", icon = "Spell_Shadow_RainOfFire", role = "R" },
  { class = "WARRIOR", spec = "Arms", es = "Armas", icon = "Ability_Warrior_SavageBlow", role = "M" },
  { class = "WARRIOR", spec = "Fury", es = "Furia", icon = "Ability_Warrior_InnerRage", role = "M" },
  { class = "WARRIOR", spec = "Protection", es = "Protección", icon = "Ability_Warrior_DefensiveStance", role = "T" },
}
RC.CLASSES = { "DEATHKNIGHT", "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }

-- spec indexes by class (helper for "any spec of the class")
local function class(c)
  local out = {}
  for i, s in ipairs(RC.SPECS) do if s.class == c then out[#out + 1] = i end end
  return out
end
local function join(...)
  local out = {}
  for _, t in ipairs({ ... }) do for _, v in ipairs(t) do out[#out + 1] = v end end
  return out
end
local DK, DR, HU, MA, PA, PR, RO, SH, WL, WA =
  class("DEATHKNIGHT"), class("DRUID"), class("HUNTER"), class("MAGE"), class("PALADIN"), class("PRIEST"),
  class("ROGUE"), class("SHAMAN"), class("WARLOCK"), class("WARRIOR")

RC.BUFFS = {
  { key = "statpct", label = "Stats %", providers = PA, source = "Blessing of Kings" },
  { key = "allstats", label = "All stats", providers = DR, source = "Mark of the Wild" },
  { key = "stamina", label = "Stamina", providers = PR, source = "Power Word: Fortitude" },
  { key = "health", label = "Health", providers = join(WA, WL), source = "Commanding Shout / Blood Pact" },
  { key = "agistr", label = "Agility & Strength", providers = join(SH, DK), source = "Strength of Earth / Horn of Winter" },
  { key = "ap", label = "Attack Power", providers = join(WA, PA), source = "Battle Shout / Blessing of Might" },
  { key = "appct", label = "Attack Power %", providers = { 8, 23, 1 }, source = "Trueshot Aura / Unleashed Rage / Abomination's Might" },
  { key = "meleecrit", label = "Melee Crit", providers = { 5, 29 }, source = "Leader of the Pack / Rampage" },
  { key = "meleehaste", label = "Melee Haste", providers = join(SH, { 2 }), source = "Windfury Totem / Improved Icy Talons" },
  { key = "sp", label = "Spell Power", providers = join(SH, { 26 }), source = "Totem of Wrath / Flametongue / Demonic Pact" },
  { key = "spellcrit", label = "Spell Crit", providers = { 4, 22 }, source = "Moonkin Aura / Elemental Oath" },
  { key = "spellhaste", label = "Spell Haste", providers = SH, source = "Wrath of Air Totem" },
  { key = "haste", label = "Haste %", providers = { 4, 15 }, source = "Improved Moonkin Form / Swift Retribution" },
  { key = "dmgpct", label = "Damage %", providers = { 15, 10, 7 }, source = "Sanctified Retribution / Arcane Empowerment / Ferocious Inspiration" },
  { key = "intellect", label = "Intellect", providers = join(MA, WL), source = "Arcane Intellect / Fel Intelligence" },
  { key = "spirit", label = "Spirit", providers = { 16, 17 }, source = "Divine Spirit" },
  { key = "mp5", label = "MP5", providers = join(PA, SH), source = "Blessing of Wisdom / Mana Spring" },
  { key = "replenish", label = "Replenishment", providers = { 9, 15, 18, 12, 27 },
    source = "Hunting Party / Judgements of the Wise / Vampiric Touch / Enduring Winter / Soul Leech" },
  { key = "dmgred", label = "Damage Reduction %", providers = { 16, 14, 30 }, source = "Renewed Hope / Blessing of Sanctuary / Vigilance" },
  { key = "healrecv", label = "Healing Received %", providers = { 6, 13, 14 }, source = "Tree of Life / Improved Devotion Aura" },
  { key = "bloodlust", label = "Bloodlust / Heroism", providers = SH, source = "Bloodlust / Heroism" },
}
RC.DEBUFFS = {
  { key = "majorarmor", label = "Major Armor", providers = join(WA, RO, HU), source = "Sunder Armor / Expose Armor / Acid Spit" },
  { key = "minorarmor", label = "Minor Armor", providers = join(DR, WL, HU), source = "Faerie Fire / Curse of Weakness / Sting" },
  { key = "apred", label = "Attack Power Reduction", providers = join(WA, WL, { 5, 14, 15 }), source = "Demoralizing Shout / Curse of Weakness / Demoralizing Roar / Vindication" },
  { key = "bleed", label = "Bleed Damage", providers = { 5, 28 }, source = "Mangle / Trauma" },
  { key = "cast", label = "Cast Speed", providers = join(WL, RO, { 10 }), source = "Curse of Tongues / Mind-numbing Poison / Slow" },
  { key = "critrecv", label = "Crit Taken", providers = { 15, 19, 22 }, source = "Heart of the Crusader / Master Poisoner / Totem of Wrath" },
  { key = "healred", label = "Healing Reduction", providers = join(RO, { 28, 8 }), source = "Mortal Strike / Wound Poison / Aimed Shot" },
  { key = "atkspeed", label = "Attack Speed Reduction", providers = join(WA, DK, SH, { 5, 14 }),
    source = "Thunder Clap / Frost Fever / Earth Shock / Infected Wounds / Judgements of the Just" },
  { key = "physvuln", label = "Physical Vulnerability", providers = { 28, 20 }, source = "Blood Frenzy / Savage Combat" },
  { key = "spellcritrecv", label = "Spell Crit Taken", providers = { 27, 11, 12 }, source = "Improved Shadow Bolt / Improved Scorch / Winter's Chill" },
  { key = "spelldmg", label = "Spell Damage Taken", providers = join(WL, { 4, 3 }), source = "Curse of the Elements / Earth and Moon / Ebon Plaguebringer" },
  { key = "spellhit", label = "Spell Hit", providers = { 4, 18 }, source = "Improved Faerie Fire / Misery" },
  { key = "restore", label = "Health / Mana Restore", providers = PA, source = "Judgement of Light / Wisdom" },
}

function RC.NewComp(groups)
  local comp = { groups = {}, bench = {} }
  for g = 1, groups or 5 do
    comp.groups[g] = {}
    for s = 1, 5 do comp.groups[g][s] = {} end
  end
  for s = 1, 5 do comp.bench[s] = {} end
  return comp
end

--- Every filled slot of the raid groups (bench excluded): { { spec, name, g, s } }
function RC.Members(comp, includeBench)
  local out = {}
  for g, group in ipairs(comp.groups) do
    for s, slot in ipairs(group) do if slot.spec then out[#out + 1] = { spec = slot.spec, name = slot.name, g = g, s = s } end end
  end
  if includeBench then
    for s, slot in ipairs(comp.bench) do if slot.spec then out[#out + 1] = { spec = slot.spec, name = slot.name, g = 0, s = s } end end
  end
  return out
end

function RC.Coverage(comp)
  local present = {}
  for _, m in ipairs(RC.Members(comp)) do present[m.spec] = (present[m.spec] or 0) + 1 end
  local out = {}
  for _, list in ipairs({ RC.BUFFS, RC.DEBUFFS }) do
    for _, b in ipairs(list) do
      local c = { count = 0, by = {} }
      for _, idx in ipairs(b.providers) do
        if present[idx] then c.count = c.count + present[idx]; c.by[#c.by + 1] = idx end
      end
      out[b.key] = c
    end
  end
  return out
end

function RC.Roles(comp)
  local r = { T = 0, H = 0, M = 0, R = 0, total = 0 }
  for _, m in ipairs(RC.Members(comp)) do
    local role = RC.SPECS[m.spec].role
    r[role] = r[role] + 1
    r.total = r.total + 1
  end
  return r
end

-- Own format ---------------------------------------------------------------------
local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local function enc(n) n = n or 0; return B36:sub(math.floor(n / 36) + 1, math.floor(n / 36) + 1) .. B36:sub(n % 36 + 1, n % 36 + 1) end
local function dec(s) local a, b = B36:find(s:sub(1, 1), 1, true), B36:find(s:sub(2, 2), 1, true); if not a or not b then return nil end; return (a - 1) * 36 + (b - 1) end

function RC.Encode(comp)
  local specs, names = {}, {}
  local function add(slot) specs[#specs + 1] = enc(slot.spec); names[#names + 1] = (slot.name or ""):gsub("[,:]", "") end
  for _, group in ipairs(comp.groups) do for _, slot in ipairs(group) do add(slot) end end
  for _, slot in ipairs(comp.bench) do add(slot) end
  return format("ERC1:%d:%s:%s", #comp.groups, table.concat(specs), table.concat(names, ","))
end

function RC.Decode(text)
  local groups, specs, names = tostring(text or ""):match("ERC1:(%d+):([%w]*):(.*)$")
  groups = tonumber(groups)
  if not groups or groups < 1 or groups > 8 then return nil, "bad code" end
  local comp = RC.NewComp(groups)
  local list = {}
  for n in (names .. ","):gmatch("([^,]*),") do list[#list + 1] = n end
  local i = 0
  local function fill(slot)
    i = i + 1
    local v = dec(specs:sub(i * 2 - 1, i * 2))
    if v and v > 0 and RC.SPECS[v] then slot.spec = v end
    if list[i] and list[i] ~= "" then slot.name = list[i] end
  end
  for _, group in ipairs(comp.groups) do for _, slot in ipairs(group) do fill(slot) end end
  for _, slot in ipairs(comp.bench) do fill(slot) end
  return comp
end

-- wowtbc.gg (BETA) -----------------------------------------------------------------
local function urldecode(s)
  s = s:gsub("%+", " ")
  return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

--- Reads ?c=<60 chars>&n=<names split by "!"> from a wowtbc.gg raid-comp link (or just the query).
--- Slot order assumed: group 1 slot 1..5, ..., group 5, then the bench. Each slot = 2 decimal digits = index of the
--- spec in the site's grid (01 = Blood DK ... 30 = Protection Warrior), 00 = empty.
function RC.FromWowtbc(url)
  url = tostring(url or "")
  local c = url:match("[?&]c=([%w]+)") or url:match("^c=([%w]+)")
  local n = url:match("[?&]n=([^&#]*)") or ""
  if not c or #c < 2 then return nil, "no c= parameter" end
  local comp = RC.NewComp(5)
  local names = {}
  for part in (urldecode(n) .. "!"):gmatch("([^!]*)!") do names[#names + 1] = part end
  local unknown = 0
  for slotIdx = 1, math.min(30, math.floor(#c / 2)) do
    local code = c:sub(slotIdx * 2 - 1, slotIdx * 2)
    local v = tonumber(code)
    local slot = slotIdx <= 25 and comp.groups[math.floor((slotIdx - 1) / 5) + 1][(slotIdx - 1) % 5 + 1] or comp.bench[slotIdx - 25]
    if v and v >= 1 and v <= 30 then slot.spec = v
    elseif code ~= "00" then unknown = unknown + 1 end
    if names[slotIdx] and names[slotIdx] ~= "" then slot.name = names[slotIdx] end
  end
  return comp, unknown
end

--- Spec index for a class file and a spec name (any language guess) or the first spec of the class.
function RC.GuessSpec(classFile, specText, role)
  local first
  specText = tostring(specText or ""):lower()
  for i, s in ipairs(RC.SPECS) do
    if s.class == classFile then
      first = first or i
      if specText ~= "" and (s.spec:lower() == specText or (s.es and s.es:lower() == specText)) then return i end
      if role and role == "TANK" and s.role == "T" then return i end
      if role and role == "HEALER" and s.role == "H" then return i end
    end
  end
  if role == "DPS" then
    for i, s in ipairs(RC.SPECS) do if s.class == classFile and (s.role == "M" or s.role == "R") then return i end end
  end
  return first
end

return RC
