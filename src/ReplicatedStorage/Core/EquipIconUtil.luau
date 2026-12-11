--!strict
-- Convenience atlas registry for EquipIcons (Weapon + ArmorPart + Accessory ids, 64x64 cells, 16x16 per 1024x1024 page).

local AtlasUtil = require(script.Parent.AtlasUtil)
local Slots = require(script.Parent.Atlases.EquipIconsSlots)
local Pages = require(script.Parent.Atlases.EquipIconsPages)

return AtlasUtil.createRegistry(Slots, Pages)
