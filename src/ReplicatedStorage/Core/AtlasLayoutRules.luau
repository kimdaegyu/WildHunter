--!strict
-- Pure Luau atlas slot & rect calculation (zero Roblox Vector2/Color3 dependency).
-- Shared across all large-volume image categories (items, monsters, eggs, weapons, etc.).

local AtlasLayoutRules = {}

export type AtlasManifest = {
	CellSize: number,
	Grid: number,
	Padding: number,
	Slots: { [number]: number },
}

export type AtlasCell = {
	atlasIndex: number,
	slotIndex: number,
	column: number,
	row: number,
	offsetX: number,
	offsetY: number,
	sizeX: number,
	sizeY: number,
	assetId: number?,
	imageUrl: string,
	hasAtlas: boolean,
}

function AtlasLayoutRules.computeCell(
	manifest: AtlasManifest,
	pages: { [number]: number },
	entityId: number
): AtlasCell?
	local slotIndex = manifest.Slots[entityId]
	if slotIndex == nil then
		return nil
	end

	local grid = manifest.Grid
	local cellSize = manifest.CellSize
	local slotsPerAtlas = grid * grid
	local atlasIndex = math.floor(slotIndex / slotsPerAtlas) + 1
	local localSlot = slotIndex % slotsPerAtlas
	local column = localSlot % grid
	local row = math.floor(localSlot / grid)

	local assetId = pages[atlasIndex]
	local hasAtlas = type(assetId) == "number" and assetId > 0
	local imageUrl = if hasAtlas then "rbxassetid://" .. tostring(assetId) else ""

	return {
		atlasIndex = atlasIndex,
		slotIndex = slotIndex,
		column = column,
		row = row,
		offsetX = column * cellSize,
		offsetY = row * cellSize,
		sizeX = cellSize,
		sizeY = cellSize,
		assetId = if hasAtlas then assetId else nil,
		imageUrl = imageUrl,
		hasAtlas = hasAtlas,
	}
end

function AtlasLayoutRules.collectPageAssetIds(pages: { [number]: number }): { number }
	local indexes: { number } = {}
	for index, assetId in pairs(pages) do
		if type(assetId) == "number" and assetId > 0 then
			table.insert(indexes, index)
		end
	end
	table.sort(indexes)

	local assetIds: { number } = {}
	for _, index in ipairs(indexes) do
		table.insert(assetIds, pages[index])
	end
	return assetIds
end

return AtlasLayoutRules
