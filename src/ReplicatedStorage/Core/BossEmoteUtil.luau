--!strict
local AtlasUtil = require(script.Parent.AtlasUtil)
local slots = require(script.Parent.Atlases.BossEmotesSlots)
local pages = require(script.Parent.Atlases.BossEmotesPages)
-- AtlasUtil expects numeric IDs, while BossEmotesPages stores Roblox image URIs.
local assetIds: { [number]: number } = {}
for index, uri in pairs(pages) do
	local digits = uri:match("^rbxassetid://(%d+)$")
	if digits then
		assetIds[index] = tonumber(digits)
	end
end
local registry = AtlasUtil.createRegistry(slots, assetIds)

local Ids = table.freeze({
	Surprised = 1,
	Joy = 2,
	Love = 3,
	FiredUp = 4,
	Drool = 5,
	Smug = 6,
})

local function hasAsset(id: number): boolean
	local entry = registry.get(id)
	return entry ~= nil and type(entry.Image) == "string" and entry.Image ~= ""
end

return {
	Ids = Ids,
	get = registry.get,
	apply = registry.apply,
	hasAsset = hasAsset,
	getAtlasAssetIds = registry.getAtlasAssetIds,
}
