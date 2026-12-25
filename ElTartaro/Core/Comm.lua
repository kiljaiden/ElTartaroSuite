--[[ Core/Comm.lua — the ONLY place that talks to the addon channel.
  Wire format: AceSerializer({ v = PROTOCOL_VERSION, m = msgType, d = payload })
               → LibDeflate:CompressDeflate → LibDeflate:EncodeForWoWAddonChannel → AceComm (prefix "TTRO")
]]
local ADDON_NAME, ns = ...
local TT, L = ns.TT, ns.L
local LibDeflate = LibStub("LibDeflate")

local Comm = { handlers = {} }
TT.Comm = Comm

Comm.PREFIX = "TTRO"
Comm.PROTOCOL_VERSION = 1

local warnedVersion = false

function Comm:Enable()
  TT:RegisterComm(self.PREFIX, function(prefix, message, distribution, sender)
    Comm:OnReceive(prefix, message, distribution, sender)
  end)
end

--- Register a handler: Comm:On("LE", function(payload, sender, distribution, version) end)
function Comm:On(msgType, fn) self.handlers[msgType] = fn end

--- Send a message. distribution: "GUILD" | "RAID" | "PARTY" | "WHISPER". prio: "ALERT" | "NORMAL" | "BULK".
function Comm:Send(msgType, payload, distribution, target, prio)
  if distribution == "GUILD" and not IsInGuild() then return end
  if distribution == "RAID" and GetNumRaidMembers() == 0 then
    if GetNumPartyMembers() == 0 then return end
    distribution = "PARTY"
  end
  local serialized = TT:Serialize({ v = self.PROTOCOL_VERSION, m = msgType, d = payload })
  local compressed = LibDeflate:CompressDeflate(serialized, { level = 6 })
  local encoded = LibDeflate:EncodeForWoWAddonChannel(compressed)
  TT:SendCommMessage(self.PREFIX, encoded, distribution, target, prio or "NORMAL")
end

function Comm:OnReceive(prefix, message, distribution, sender)
  if prefix ~= self.PREFIX then return end
  sender = ns.Util.NormalizeName(sender)
  if sender == ns.Util.NormalizeName(UnitName("player")) then return end -- own GUILD/RAID echo

  local decoded = LibDeflate:DecodeForWoWAddonChannel(message)
  if not decoded then return TT:Debug("comm: decode failed from", sender) end
  local inflated = LibDeflate:DecompressDeflate(decoded)
  if not inflated then return TT:Debug("comm: inflate failed from", sender) end
  local ok, msg = TT:Deserialize(inflated)
  if not ok or type(msg) ~= "table" then return TT:Debug("comm: deserialize failed from", sender) end

  if type(msg.v) == "number" and msg.v > self.PROTOCOL_VERSION and not warnedVersion then
    warnedVersion = true
    TT:Print(format(L["New addon version available: %s"], "protocol " .. msg.v))
  end
  local handler = self.handlers[msg.m]
  if handler then
    local hok, err = pcall(handler, msg.d, sender, distribution, msg.v)
    if not hok then TT:Debug("comm handler error", msg.m, err) end
  end
end
