--!strict
export type TextureKey =
	"RimCurtain"
	| "LineChevron"
	| "FillGridNoise"
	| "DiscRadial"
	| "DonutRing"
	| "JumpWaveWall"
	| "BurstShockwave4x4"
	| "DecalCrack"
	| "DecalScorch"
	| "DecalFrost"
	| "DecalVenom"
	| "MarkerBlockable"
	| "MarkerSafeInward"

export type MeshKey = "Disc" | "Donut" | "Cone" | "ShockwaveRing"

export type TextureAssetInfo = {
	key: TextureKey,
	assetId: number,
	image: string, -- "" when assetId <= 0, else "rbxassetid://<id>"
	width: number,
	height: number,
	flipbookRows: number?, -- 4 for BurstShockwave4x4
	flipbookCols: number?, -- 4 for BurstShockwave4x4
}

export type MeshAssetInfo = {
	key: MeshKey,
	assetId: number,
	meshId: string, -- "" when assetId <= 0
}

local function url(id: number): string
	return if id > 0 then string.format("rbxassetid://%.0f", id) else ""
end

local textures: { [string]: TextureAssetInfo } = {}
local function texture(key: TextureKey, id: number, width: number, height: number, grid: number?)
	textures[key] = table.freeze({
		key = key,
		assetId = id,
		image = url(id),
		width = width,
		height = height,
		flipbookRows = grid,
		flipbookCols = grid,
	})
end

texture("RimCurtain", 107632153384241, 512, 128)
texture("LineChevron", 98473458763609, 256, 512)
texture("FillGridNoise", 112068375288629, 512, 512)
texture("DiscRadial", 93902923895968, 512, 512)
texture("DonutRing", 92028706525990, 512, 512)
texture("JumpWaveWall", 91205295717594, 512, 256)
texture("BurstShockwave4x4", 84639906204311, 1024, 1024, 4)
texture("DecalCrack", 94547340488159, 512, 512)
texture("DecalScorch", 129057562943280, 512, 512)
texture("DecalFrost", 104377964559597, 512, 512)
texture("DecalVenom", 103930372174140, 512, 512)
texture("MarkerBlockable", 102075673879147, 256, 256)
texture("MarkerSafeInward", 125041676243228, 256, 256)

local meshes: { [string]: MeshAssetInfo } = {}
local function mesh(key: MeshKey, id: number)
	meshes[key] = table.freeze({ key = key, assetId = id, meshId = url(id) })
end

mesh("Disc", 75985144408881)
mesh("Donut", 87845264544490)
mesh("Cone", 74420180749185)
mesh("ShockwaveRing", 84603982016694)

local TelegraphVfxAssets = {
	Textures = table.freeze(textures),
	Meshes = table.freeze(meshes),
}

function TelegraphVfxAssets.getTexture(key: string): TextureAssetInfo?
	local info = textures[key]
	return if info and info.assetId > 0 then info else nil
end

function TelegraphVfxAssets.getTextureUrl(key: string): string
	local info = TelegraphVfxAssets.getTexture(key)
	return if info then info.image else ""
end

function TelegraphVfxAssets.getMesh(key: string): MeshAssetInfo?
	local info = meshes[key]
	return if info and info.assetId > 0 then info else nil
end

function TelegraphVfxAssets.getMeshUrl(key: string): string
	local info = TelegraphVfxAssets.getMesh(key)
	return if info then info.meshId else ""
end

function TelegraphVfxAssets.getAssetIds(): { number }
	local ids: { number } = {}
	local seen: { [number]: boolean } = {}
	for _, info in textures do
		local id = info.assetId
		if id > 0 and id % 1 == 0 and not seen[id] then
			seen[id] = true
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

return table.freeze(TelegraphVfxAssets)
