--!strict
-- Convenience atlas registry for ItemIcons (64x64 cells, 16x16 = 256 items per 1024x1024 page).

local AtlasUtil = require(script.Parent.AtlasUtil)
local Slots = require(script.Parent.Atlases.ItemIconsSlots)
local Pages = require(script.Parent.Atlases.ItemIconsPages)

return AtlasUtil.createRegistry(Slots, Pages)
