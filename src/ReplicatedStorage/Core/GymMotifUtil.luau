--!strict
local AtlasUtil = require(script.Parent.AtlasUtil)
local slots = require(script.Parent.Atlases.GymMotifsSlots)
local pages = require(script.Parent.Atlases.GymMotifsPages)
local registry = AtlasUtil.createRegistry(slots, pages)

return {
	Ids = table.freeze({ DumbbellPower = 7, ProteinPowder = 8, ProteinShake = 9, Banner = 10 }),
	get = registry.get,
	apply = registry.apply,
	getAtlasAssetIds = registry.getAtlasAssetIds,
}
