--[[ Core/Register.lua — engancha los reductores puros (Core/Reducers.lua) al libro de la hermandad. ]]
local _, ns = ...
local TT = ns.TT

TT:AddReducer("ob", ns.NewObReducer())
TT:AddReducer("ca", ns.NewCaReducer())
TT:AddReducer("lt", ns.NewLtReducer())
TT:AddReducer("ti", ns.NewTiReducer())
TT:AddReducer("es", ns.NewEsReducer())
TT:AddReducer("pg", ns.NewPgReducer())
TT:AddReducer("fg", ns.NewFgReducer())
TT:AddReducer("ba", ns.NewBaReducer())
TT:AddReducer("fm", ns.NewFmReducer())
TT:AddReducer("su", ns.NewSuReducer())

--- Vista de un prefijo (o una tabla vacía si el libro aún no está listo)
local EMPTY = setmetatable({}, { __index = function() return {} end })
function TT:View(prefix)
  local v = self.ledger and self.ledger:View(prefix)
  return v or EMPTY
end
