--!strict
-- Convenience atlas registry for MonsterIcons (128x128 cells, 8x8 = 64 monsters per 1024x1024 page).

local AtlasUtil = require(script.Parent.AtlasUtil)
local Slots = require(script.Parent.Atlases.MonsterIconsSlots)
local Pages = require(script.Parent.Atlases.MonsterIconsPages)

return AtlasUtil.createRegistry(Slots, Pages)
