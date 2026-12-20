--!strict
-- Thin Roblox helper. Lego stud / cartoon water surfaces are native MaterialVariants (opaque pass,
-- zero overlay depth bias) instead of Texture children, so floors never bleed through at distance.

local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LegoTerrainRules = require(ReplicatedStorage.Shared.Rules.LegoTerrainRules)

local LegoMaterialUtil = {}

local LEGACY_TEXTURE_NAMES = { LegoStuds = true, CartoonWater = true }

-- MaterialVariant.ColorMap needs Plugin capability (Studio command bar / MCP). Game scripts cannot read
-- or write it, so at runtime a variant authored into MaterialService (persisted in the place) is trusted.
local function configure(variant: MaterialVariant, textureId: string, studsPerTile: number): boolean
	local ok = pcall(function()
		variant.BaseMaterial = Enum.Material.SmoothPlastic
		variant.ColorMap = textureId
		variant.StudsPerTile = studsPerTile
		variant.MaterialPattern = Enum.MaterialPattern.Regular
	end)
	return ok
end

local function ensureVariant(name: string, textureId: string?, studsPerTile: number): boolean
	if not LegoTerrainRules.isValidAssetUri(textureId) then
		return false
	end
	local uri = textureId :: string
	local existing = MaterialService:FindFirstChild(name)
	if existing ~= nil and existing:IsA("MaterialVariant") then
		local variant: MaterialVariant = existing
		local readable, currentMap = pcall(function()
			return variant.ColorMap
		end)
		if not readable then
			return true
		end
		if currentMap == uri and variant.StudsPerTile == studsPerTile then
			return true
		end
		return configure(variant, uri, studsPerTile)
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local variant = Instance.new("MaterialVariant")
	variant.Name = name
	if not configure(variant, uri, studsPerTile) then
		variant:Destroy()
		return false
	end
	variant.Parent = MaterialService
	return true
end

-- Returns (studVariantReady, waterVariantReady). Idempotent.
function LegoMaterialUtil.ensureVariants(studTextureId: string?, waterTextureId: string?): (boolean, boolean)
	local studReady = ensureVariant(
		LegoTerrainRules.LEGO_STUD_MATERIAL_VARIANT,
		studTextureId,
		LegoTerrainRules.DEFAULT_STUD_TILE_STUDS
	)
	local waterReady = ensureVariant(
		LegoTerrainRules.CARTOON_WATER_MATERIAL_VARIANT,
		waterTextureId,
		LegoTerrainRules.DEFAULT_WATER_TILE_STUDS
	)
	return studReady, waterReady
end

local function clearLegacyTextures(part: BasePart)
	for _, child in part:GetChildren() do
		if child:IsA("Texture") and LEGACY_TEXTURE_NAMES[child.Name] == true then
			child:Destroy()
		end
	end
end

function LegoMaterialUtil.applyBiomeSurface(part: BasePart, spec: LegoTerrainRules.SurfaceMaterialSpec)
	clearLegacyTextures(part)
	local ok, material = pcall(function()
		return (Enum.Material :: any)[spec.baseMaterial]
	end)
	local baseMat = if ok and typeof(material) == "EnumItem" then material else Enum.Material.SmoothPlastic
	part.Material = baseMat
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Transparency = 0
	local name = spec.materialVariant
	local variant = if name and name ~= "" then MaterialService:FindFirstChild(name) else nil
	part.MaterialVariant = if variant
			and variant:IsA("MaterialVariant")
			and variant.BaseMaterial == baseMat
		then variant.Name
		else ""
end

local function applyVariant(part: BasePart, variantName: string, ready: boolean)
	clearLegacyTextures(part)
	part.Material = Enum.Material.SmoothPlastic
	part.BottomSurface = Enum.SurfaceType.Smooth
	if ready then
		part.TopSurface = Enum.SurfaceType.Smooth
		part.MaterialVariant = variantName
	else
		part.MaterialVariant = ""
		part.TopSurface = Enum.SurfaceType.Studs
	end
end

function LegoMaterialUtil.applyLegoStuds(part: BasePart, studTextureId: string?)
	local ready = ensureVariant(
		LegoTerrainRules.LEGO_STUD_MATERIAL_VARIANT,
		studTextureId,
		LegoTerrainRules.DEFAULT_STUD_TILE_STUDS
	)
	applyVariant(part, LegoTerrainRules.LEGO_STUD_MATERIAL_VARIANT, ready)
	part.Transparency = 0
end

function LegoMaterialUtil.applyCartoonWater(part: BasePart, waterTextureId: string?)
	local ready = ensureVariant(
		LegoTerrainRules.CARTOON_WATER_MATERIAL_VARIANT,
		waterTextureId,
		LegoTerrainRules.DEFAULT_WATER_TILE_STUDS
	)
	applyVariant(part, LegoTerrainRules.CARTOON_WATER_MATERIAL_VARIANT, ready)
	part.Transparency = 0
end

return LegoMaterialUtil
