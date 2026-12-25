-- GENERADO por tools/build_itemdb.lua — no editar a mano.
-- Fuentes: AtlasLoot Enhanced v5.11.04 (WotLK 3.3.5) y Deadly Boss Mods 3.3.5 (SetCreatureID, localization.es).
local _, ns = ...
ns.Data = ns.Data or {}

ns.Data.Raids = {
  { key = "NAXX", name = "Naxxramas", nameES = "Naxxramas", sizes = { 10, 25 }, heroic = false, bosses = {
    { key = "anubrekhan", name = "Anub'Rekhan", nameES = "Anub'Rekhan", npcIds = { 15956 } },
    { key = "faerlina", name = "Faerlina", nameES = "Gran Viuda Faerlina", npcIds = { 15953 } },
    { key = "maexxna", name = "Maexxna", nameES = "Maexxna", npcIds = { 15952 } },
    { key = "noth", name = "Noth", nameES = "Noth el Pesteador", npcIds = { 15954 } },
    { key = "heigan", name = "Heigan", nameES = "Heigan el Impuro", npcIds = { 15936 } },
    { key = "loatheb", name = "Loatheb", nameES = "Loatheb", npcIds = { 16011 } },
    { key = "razuvious", name = "Razuvious", nameES = "Instructor Razuvious", npcIds = { 16061 } },
    { key = "gothik", name = "Gothik", nameES = "Gothik el Cosechador", npcIds = { 16060 } },
    { key = "horsemen", name = "Horsemen", nameES = "Los Cuatro Jinetes", npcIds = { 16063, 16064, 16065, 30549 }, requireAll = true },
    { key = "patchwerk", name = "Patchwerk", nameES = "Remendejo", npcIds = { 16028 } },
    { key = "grobbulus", name = "Grobbulus", nameES = "Grobbulus", npcIds = { 15931 } },
    { key = "gluth", name = "Gluth", nameES = "Gluth", npcIds = { 15932 } },
    { key = "thaddius", name = "Thaddius", nameES = "Thaddius", npcIds = { 15928 } },
    { key = "sapphiron", name = "Sapphiron", nameES = "Sapphiron", npcIds = { 15989 } },
    { key = "kelthuzad", name = "Kel'Thuzad", nameES = "Kel'Thuzad", npcIds = { 15990 } },
    { key = "trash", name = "Trash", nameES = "Bichos", npcIds = {  }, manual = true },
  } },
  { key = "OS", name = "The Obsidian Sanctum", nameES = "El Sagrario Obsidiana", sizes = { 10, 25 }, heroic = false, bosses = {
    { key = "sartharion", name = "Sartharion", nameES = "Sartharion", npcIds = { 28860 } },
  } },
  { key = "EOE", name = "The Eye of Eternity", nameES = "El Ojo de la Eternidad", sizes = { 10, 25 }, heroic = false, bosses = {
    { key = "malygos", name = "Malygos", nameES = "Malygos", npcIds = { 28859 } },
  } },
  { key = "VOA", name = "Vault of Archavon", nameES = "La Cámara de Archavon", sizes = { 10, 25 }, heroic = false, bosses = {
    { key = "archavon", name = "Archavon", nameES = "Archavon el Vigía de Piedra", npcIds = { 31125 } },
    { key = "emalon", name = "Emalon", nameES = "Emalon el Vigía de la Tormenta", npcIds = { 33993 } },
    { key = "koralon", name = "Koralon", nameES = "Koralon el Vigía de las Llamas", npcIds = { 35013 } },
    { key = "toravon", name = "Toravon", nameES = "Toravon el Vigía de Hielo", npcIds = { 38433 } },
  } },
  { key = "ULD", name = "Ulduar", nameES = "Ulduar", sizes = { 10, 25 }, heroic = false, bosses = {
    { key = "leviathan", name = "FlameLeviathan", nameES = "Leviatán de llamas", npcIds = { 33113 } },
    { key = "ignis", name = "Ignis", nameES = "Ignis el Maestro de la Caldera", npcIds = { 33118 } },
    { key = "razorscale", name = "Razorscale", nameES = "Tajoescama", npcIds = { 33186 } },
    { key = "xt002", name = "XT002", nameES = "Desarmador XA-002", npcIds = { 33293 } },
    { key = "ironcouncil", name = "IronCouncil", nameES = "La Asamblea de Hierro", npcIds = { 32867, 32927, 32857 }, requireAll = true },
    { key = "kologarn", name = "Kologarn", nameES = "Kologarn", npcIds = { 32930 } },
    { key = "auriaya", name = "Auriaya", nameES = "Auriaya", npcIds = { 33515 } },
    { key = "hodir", name = "Hodir", nameES = "Hodir", npcIds = { 32845, 32926 }, manual = true },
    { key = "thorim", name = "Thorim", nameES = "Thorim", npcIds = { 32865 }, manual = true },
    { key = "freya", name = "Freya", nameES = "Freya", npcIds = { 32906 }, manual = true },
    { key = "mimiron", name = "Mimiron", nameES = "Mimiron", npcIds = { 33432 }, manual = true },
    { key = "vezax", name = "GeneralVezax", nameES = "General Vezax", npcIds = { 33271 } },
    { key = "yoggsaron", name = "YoggSaron", nameES = "Yogg-Saron", npcIds = { 33288 } },
    { key = "algalon", name = "Algalon", nameES = "Algalon el Observador", npcIds = { 32871 }, manual = true },
    { key = "trash", name = "Trash", nameES = "Bichos", npcIds = {  }, manual = true },
  } },
  { key = "TOC", name = "Trial of the Crusader", nameES = "Prueba del Cruzado", sizes = { 10, 25 }, heroic = true, bosses = {
    { key = "beasts", name = "NorthrendBeasts", nameES = "Las bestias de Rasganorte", npcIds = { 34796, 35144, 34799, 34797 }, requireAll = true },
    { key = "jaraxxus", name = "Jaraxxus", nameES = "Lord Jaraxxus", npcIds = { 34780 } },
    { key = "champions", name = "Champions", nameES = "Champions", npcIds = { 34458, 34451, 34459, 34448, 34449, 34445, 34456, 34447, 34441, 34454, 34444, 34455, 34450, 34453, 34461, 34460, 34469, 34467, 34468, 34471, 34465, 34466, 34473, 34472, 34470, 34463, 34474, 34475 }, manual = true },
    { key = "twins", name = "ValkTwins", nameES = "Gemelas Val'kyr", npcIds = { 34497, 34496 }, requireAll = true },
    { key = "anubarak", name = "Anub'arak_Coliseum", nameES = "Anub'arak", npcIds = { 34564 } },
    { key = "tribute", name = "Tribute Chest", nameES = "Cofre de tributo", npcIds = {  }, manual = true },
  } },
  { key = "ONY", name = "Onyxia's Lair", nameES = "Guarida de Onyxia", sizes = { 10, 25 }, heroic = false, bosses = {
    { key = "onyxia", name = "Onyxia", nameES = "Onyxia", npcIds = { 10184 } },
  } },
  { key = "ICC", name = "Icecrown Citadel", nameES = "Ciudadela de la Corona de Hielo", sizes = { 10, 25 }, heroic = true, bosses = {
    { key = "marrowgar", name = "LordMarrowgar", nameES = "Lord Tuétano", npcIds = { 36612 } },
    { key = "deathwhisper", name = "Deathwhisper", nameES = "Lady Susurramuerte", npcIds = { 36855 } },
    { key = "gunship", name = "GunshipBattle", nameES = "Batalla aérea", npcIds = { 36939, 37215 }, manual = true },
    { key = "saurfang", name = "Deathbringer", nameES = "Libramorte Colmillosauro", npcIds = { 37813 } },
    { key = "festergut", name = "Festergut", nameES = "Panzachancro", npcIds = { 36626 } },
    { key = "rotface", name = "Rotface", nameES = "Carapútrea", npcIds = { 36627 } },
    { key = "putricide", name = "Putricide", nameES = "Profesor Putricidio", npcIds = { 36678 } },
    { key = "princes", name = "BPCouncil", nameES = "Consejo de Príncipes de Sangre", npcIds = { 37970, 37972, 37973 }, requireAll = true },
    { key = "lanathel", name = "Lanathel", nameES = "Reina de Sangre Lana'thel", npcIds = { 37955 } },
    { key = "valithria", name = "Valithria", nameES = "Valithria Caminasueños", npcIds = { 36789 }, manual = true },
    { key = "sindragosa", name = "Sindragosa", nameES = "Sindragosa", npcIds = { 36853 } },
    { key = "lichking", name = "LichKing", nameES = "El Rey Exánime", npcIds = { 36597 } },
    { key = "trash", name = "Trash", nameES = "Bichos", npcIds = {  }, manual = true },
  } },
  { key = "RS", name = "The Ruby Sanctum", nameES = "El Sagrario Rubí", sizes = { 10, 25 }, heroic = true, bosses = {
    { key = "halion", name = "Halion", nameES = "Halion el Destructor Crepuscular", npcIds = { 39863 }, manual = true },
  } },
}

ns.Data.RaidByKey, ns.Data.BossByNpc = {}, {}
for _, raid in ipairs(ns.Data.Raids) do
  ns.Data.RaidByKey[raid.key] = raid
  raid.bossByKey = {}
  for _, boss in ipairs(raid.bosses) do
    raid.bossByKey[boss.key] = boss
    for _, npcId in ipairs(boss.npcIds) do
      ns.Data.BossByNpc[npcId] = { raid = raid.key, boss = boss.key }
    end
  end
end

--- npcId de un GUID de criatura 3.3.5 ("0xF130..."): caracteres 9..12 (igual que DBM 3.3.5).
function ns.Data.NpcIdFromGUID(guid)
  if type(guid) ~= "string" then return nil end
  return tonumber(guid:sub(9, 12), 16)
end

--- Nombre localizado de un jefe/raid (esES/esMX usan nameES).
function ns.Data.LocalName(def)
  local loc = GetLocale and GetLocale()
  if (loc == "esES" or loc == "esMX") and def.nameES then return def.nameES end
  return def.name
end
