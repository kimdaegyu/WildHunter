--!strict
-- HudIcons atlas registry (128x128 cells, 8x8) plus stable icon ids.

local AtlasUtil = require(script.Parent.AtlasUtil)
local Slots = require(script.Parent.Atlases.HudIconsSlots)
local Pages = require(script.Parent.Atlases.HudIconsPages)

local registry = AtlasUtil.createRegistry(Slots, Pages)

local function hasAtlas(entityId: number): boolean
	local info = registry.get(entityId)
	return info ~= nil and info.HasAtlas
end

local HudIconUtil = {
	Ids = table.freeze({
		Settings = 9001,
		Equipment = 9002,
		Craft = 9003,
		Skills = 9004,
		Beasts = 9005,
		FriendBonus = 9006,
		Mastery = 9007,
		Gold = 9008,
		SkillSpecial = 9009,
		Skill1 = 9010,
		Skill2 = 9011,
		SkillDodge = 9012,
		Pvp = 9013,
		Attack = 9014,
		Jump = 9015,
		OrbHealth = 9016,
		OrbGreatsword = 9017,
		OrbHammer = 9018,
		OrbDualBlades = 9019,
		OrbStaff = 9020,
		OrbGlassOverlay = 9021,
	}),
	get = registry.get,
	apply = registry.apply,
	clear = registry.clear,
	getAtlasAssetIds = registry.getAtlasAssetIds,
	setAtlasImageId = registry.setAtlasImageId,
	getCell = registry.get,
	hasAtlas = hasAtlas,
	applyIcon = registry.apply,
	applyToImage = registry.apply,
}

return HudIconUtil
