--[[ Core/Util.lua — pure helpers (no WoW API unless guarded), safe to load in tests. ]]
local _, ns = ...
ns = ns or {}

local Util = {}
ns.Util = Util

local strtrim = strtrim or function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
Util.Trim = strtrim

--- Normalizes a character name: trims, drops "-Realm", first byte uppercase, rest ASCII lowercase.
-- UTF-8 multibyte characters are left untouched (Lua 5.1 string functions are byte based).
function Util.NormalizeName(name)
  if type(name) ~= "string" then return nil end
  name = strtrim(name)
  name = name:match("^([^%-]+)") or name
  if name == "" then return nil end
  local first, rest = name:sub(1, 1), name:sub(2)
  if first:byte() < 128 then first = first:upper() end
  rest = rest:gsub("%u", string.lower)
  return first .. rest
end

function Util.DeepCopy(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do out[k] = Util.DeepCopy(v) end
  return out
end

--- Returns a new table: defaults deep-merged with overrides (overrides win, tables merged recursively).
function Util.Merge(defaults, overrides)
  local out = Util.DeepCopy(defaults or {})
  for k, v in pairs(overrides or {}) do
    if type(v) == "table" and type(out[k]) == "table" and #v == 0 and next(v) ~= nil then
      out[k] = Util.Merge(out[k], v)
    else
      out[k] = Util.DeepCopy(v)
    end
  end
  return out
end

function Util.Round(x) return math.floor(x + 0.5) end
function Util.Clamp(x, lo, hi) if x < lo then return lo elseif x > hi then return hi end return x end
function Util.Count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end

function Util.Keys(t)
  local out = {}
  for k in pairs(t or {}) do out[#out + 1] = k end
  table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
  return out
end

function Util.Contains(list, value)
  for _, v in ipairs(list or {}) do if v == value then return true end end
  return false
end

--- Returns the itemId from an item link, "item:123" string, wowhead URL or number.
function Util.ItemIdFrom(value)
  if type(value) == "number" then return value end
  if type(value) ~= "string" then return nil end
  return tonumber(value:match("item:(%d+)") or value:match("item=(%d+)") or value:match("^%s*(%d+)%s*$"))
end

--- Color a string with a "rrggbb" hex.
function Util.Color(hex, text) return "|cff" .. hex .. tostring(text) .. "|r" end

--- Class-colored name (falls back to plain name outside WoW).
function Util.ClassColoredName(name, classFile)
  local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
  if not c then return name end
  return format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, name)
end

--- Week number (since epoch, weeks starting on resetDay 1=Mon..7=Sun) — used for weekly decay/missions.
function Util.WeekIndex(t, resetDay)
  resetDay = resetDay or 3
  local days = math.floor(t / 86400)
  -- 1970-01-01 was a Thursday (ISO day 4).
  local isoDay = (days + 3) % 7 + 1
  local offset = (isoDay - resetDay) % 7
  return math.floor((days - offset) / 7)
end

function Util.DayIndex(t) return math.floor(t / 86400) end

--- "2 h 05 min", "35 s"
function Util.Duration(sec)
  sec = math.max(0, math.floor(sec or 0))
  if sec < 60 then return sec .. " s" end
  local m = math.floor(sec / 60)
  if m < 60 then return m .. " min" end
  local h = math.floor(m / 60)
  if h < 48 then return format("%d h %02d min", h, m % 60) end
  return math.floor(h / 24) .. " d"
end

function Util.DateString(t) return date and date("%d/%m/%Y %H:%M", t) or tostring(t) end
function Util.ShortDate(t) return date and date("%d/%m %H:%M", t) or tostring(t) end

--- Splits "a, b ,c" into { "a", "b", "c" } (empty pieces dropped).
function Util.SplitList(s, sep)
  local out = {}
  for piece in tostring(s or ""):gmatch("[^" .. (sep or ",") .. "]+") do
    piece = strtrim(piece)
    if piece ~= "" then out[#out + 1] = piece end
  end
  return out
end

--- Simple hash of a list of numbers/strings (for "did my recipe list change?").
function Util.Hash(list)
  local h = 5381
  for _, v in ipairs(list) do
    local s = tostring(v)
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
    h = (h * 33 + 44) % 4294967296
  end
  return h
end

--- CSV field escaping (RFC 4180).
function Util.CSVField(v)
  local s = tostring(v == nil and "" or v)
  if s:find('[",\r\n]') then s = '"' .. s:gsub('"', '""') .. '"' end
  return s
end

function Util.CSVLine(fields)
  local out = {}
  for i, v in ipairs(fields) do out[i] = Util.CSVField(v) end
  return table.concat(out, ",")
end

------------------------------------------------------------------------ JSON (WebBridge)
-- Arrays: tables whose keys are exactly 1..n. Everything else is an object (keys converted to strings).
local function isArray(t)
  local n = #t
  if n == 0 then return next(t) == nil end
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then return false end
  end
  return true
end

local escapes = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local function encodeString(s)
  return '"' .. s:gsub('[%c"\\]', function(c) return escapes[c] or format("\\u%04x", c:byte()) end) .. '"'
end

function Util.JSONEncode(v)
  local t = type(v)
  if t == "nil" then return "null"
  elseif t == "boolean" then return v and "true" or "false"
  elseif t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if v % 1 == 0 and math.abs(v) < 2 ^ 53 then return format("%d", v) end
    return format("%.14g", v)
  elseif t == "string" then return encodeString(v)
  elseif t == "table" then
    local out = {}
    if isArray(v) then
      for i = 1, #v do out[i] = Util.JSONEncode(v[i]) end
      return "[" .. table.concat(out, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    for _, k in ipairs(keys) do
      local val = v[k]
      if val == nil then val = v[tonumber(k)] end
      out[#out + 1] = encodeString(k) .. ":" .. Util.JSONEncode(val)
    end
    return "{" .. table.concat(out, ",") .. "}"
  end
  return "null"
end

--- Minimal JSON decoder. Returns value or nil, err.
function Util.JSONDecode(s)
  local pos = 1
  local function ws() pos = s:find("[^ \t\r\n]", pos) or #s + 1 end
  local value
  local function str()
    local out, i = {}, pos + 1
    while true do
      local c = s:sub(i, i)
      if c == "" then error("unterminated string") end
      if c == '"' then pos = i + 1; return table.concat(out) end
      if c == "\\" then
        local n = s:sub(i + 1, i + 1)
        local map = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
        if n == "u" then
          local code = tonumber(s:sub(i + 2, i + 5), 16) or 63
          if code < 128 then out[#out + 1] = string.char(code)
          elseif code < 2048 then out[#out + 1] = string.char(192 + math.floor(code / 64), 128 + code % 64)
          else out[#out + 1] = string.char(224 + math.floor(code / 4096), 128 + math.floor(code / 64) % 64, 128 + code % 64) end
          i = i + 6
        else
          out[#out + 1] = map[n] or n; i = i + 2
        end
      else
        out[#out + 1] = c; i = i + 1
      end
    end
  end
  function value()
    ws()
    local c = s:sub(pos, pos)
    if c == "{" then
      local obj = {}; pos = pos + 1; ws()
      if s:sub(pos, pos) == "}" then pos = pos + 1; return obj end
      while true do
        ws()
        if s:sub(pos, pos) ~= '"' then error("expected key at " .. pos) end
        local k = str(); ws()
        if s:sub(pos, pos) ~= ":" then error("expected ':' at " .. pos) end
        pos = pos + 1
        obj[k] = value(); ws()
        local d = s:sub(pos, pos); pos = pos + 1
        if d == "}" then return obj end
        if d ~= "," then error("expected ',' at " .. pos) end
      end
    elseif c == "[" then
      local arr = {}; pos = pos + 1; ws()
      if s:sub(pos, pos) == "]" then pos = pos + 1; return arr end
      while true do
        arr[#arr + 1] = value(); ws()
        local d = s:sub(pos, pos); pos = pos + 1
        if d == "]" then return arr end
        if d ~= "," then error("expected ',' at " .. pos) end
      end
    elseif c == '"' then return str()
    elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
    elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
    elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
    else
      local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
      if not num or num == "" then error("unexpected character at " .. pos) end
      pos = pos + #num
      return tonumber(num)
    end
  end
  local ok, result = pcall(value)
  if not ok then return nil, result end
  return result
end

return Util
