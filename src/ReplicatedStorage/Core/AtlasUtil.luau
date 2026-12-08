--!strict
-- Multi-category Roblox Atlas adapter (ItemIcons, MonsterIcons, EggIcons, etc.).
-- Prevents loading dozens/hundreds of standalone textures individually.

local AtlasLayoutRules = require(script.Parent.AtlasLayoutRules)

export type AtlasManifest = AtlasLayoutRules.AtlasManifest

export type IconInfo = {
	Image: string,
	ImageRectOffset: Vector2,
	ImageRectSize: Vector2,
	AtlasIndex: number,
	SlotIndex: number,
	HasAtlas: boolean,
}

export type ImageGui = ImageLabel | ImageButton

export type AtlasRegistry = {
	get: (entityId: number) -> IconInfo?,
	apply: (image: ImageGui, entityId: number?) -> boolean,
	clear: (image: ImageGui) -> (),
	getAtlasAssetIds: () -> { number },
	setAtlasImageId: (atlasIndex: number, assetId: number) -> (),
}

local AtlasUtil = {}

local function setImageGui(
	image: ImageGui,
	imageUrl: string,
	rectOffset: Vector2,
	rectSize: Vector2,
	imageColor3: Color3?
)
	local gui = image :: ImageLabel
	gui.Image = imageUrl
	gui.ImageRectOffset = rectOffset
	gui.ImageRectSize = rectSize
	if imageColor3 ~= nil then
		gui.ImageColor3 = imageColor3
	end
end

function AtlasUtil.clear(image: ImageGui)
	setImageGui(image, "", Vector2.zero, Vector2.zero, nil)
end

function AtlasUtil.createRegistry(manifest: AtlasManifest, pages: { [number]: number }): AtlasRegistry
	local function get(entityId: number): IconInfo?
		local cell = AtlasLayoutRules.computeCell(manifest, pages, entityId)
		if cell == nil then
			return nil
		end
		return {
			Image = cell.imageUrl,
			ImageRectOffset = Vector2.new(cell.offsetX, cell.offsetY),
			ImageRectSize = Vector2.new(cell.sizeX, cell.sizeY),
			AtlasIndex = cell.atlasIndex,
			SlotIndex = cell.slotIndex,
			HasAtlas = cell.hasAtlas,
		}
	end

	local function apply(image: ImageGui, entityId: number?): boolean
		if entityId == nil then
			AtlasUtil.clear(image)
			return false
		end

		local info = get(entityId)
		if info == nil or not info.HasAtlas then
			AtlasUtil.clear(image)
			return false
		end

		setImageGui(image, info.Image, info.ImageRectOffset, info.ImageRectSize, Color3.new(1, 1, 1))
		return true
	end

	local function getAtlasAssetIds(): { number }
		return AtlasLayoutRules.collectPageAssetIds(pages)
	end

	local function setAtlasImageId(atlasIndex: number, assetId: number)
		pages[atlasIndex] = assetId
	end

	return {
		get = get,
		apply = apply,
		clear = AtlasUtil.clear,
		getAtlasAssetIds = getAtlasAssetIds,
		setAtlasImageId = setAtlasImageId,
	}
end

return AtlasUtil
