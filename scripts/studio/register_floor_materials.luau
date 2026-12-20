--!strict
-- Run in Roblox Studio Edit to register all 14 custom cartoon PBR MaterialVariants (WH_*)
-- in MaterialService. Auto-picked up by LegoTerrainRules.resolveSurfaceMaterial +
-- LegoMaterialUtil.applyBiomeSurface across Lobby and B1F-B15F Dungeons.

local MaterialService = game:GetService("MaterialService")

type VariantSpec = {
	name: string,
	baseMaterial: Enum.Material,
	studsPerTile: number,
	pattern: Enum.MaterialPattern,
	colorMap: string,
	normalMap: string,
	roughnessMap: string,
}

local GRASS_COLOR = "rbxassetid://80820507973573"
local GRASS_NORMAL = "rbxassetid://96822303648821"
local GRASS_ROUGH = "rbxassetid://108530369156891"

local PLAZA_COLOR = "rbxassetid://75633875473558"
local PLAZA_NORMAL = "rbxassetid://104664306610425"
local PLAZA_ROUGH = "rbxassetid://88120790010429"

local DIRT_COLOR = "rbxassetid://112068173836404"
local DIRT_NORMAL = "rbxassetid://119338042582493"
local DIRT_ROUGH = "rbxassetid://137514848541866"

local MIRE_COLOR = "rbxassetid://109037928023435"
local MIRE_NORMAL = "rbxassetid://88225409728813"
local MIRE_ROUGH = "rbxassetid://95390596715419"

local CANYON_COLOR = "rbxassetid://137488448040186"
local CANYON_NORMAL = "rbxassetid://121220348661117"
local CANYON_ROUGH = "rbxassetid://92574966811408"

local BASALT_COLOR = "rbxassetid://89153196806851"
local BASALT_NORMAL = "rbxassetid://77300803489415"
local BASALT_ROUGH = "rbxassetid://136800652528299"

local SNOW_COLOR = "rbxassetid://115803672665812"
local SNOW_NORMAL = "rbxassetid://120236151961788"
local SNOW_ROUGH = "rbxassetid://113359834860839"

local VARIANTS: { VariantSpec } = {
	-- Lobby (4)
	{
		name = "WH_LobbyGrass",
		baseMaterial = Enum.Material.Grass,
		studsPerTile = 22,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = GRASS_COLOR,
		normalMap = GRASS_NORMAL,
		roughnessMap = GRASS_ROUGH,
	},
	{
		name = "WH_LobbyPlaza",
		baseMaterial = Enum.Material.Limestone,
		studsPerTile = 18,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = PLAZA_COLOR,
		normalMap = PLAZA_NORMAL,
		roughnessMap = PLAZA_ROUGH,
	},
	{
		name = "WH_LobbyPath",
		baseMaterial = Enum.Material.Cobblestone,
		studsPerTile = 14,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = PLAZA_COLOR,
		normalMap = PLAZA_NORMAL,
		roughnessMap = PLAZA_ROUGH,
	},
	{
		name = "WH_LobbyDirt",
		baseMaterial = Enum.Material.WoodPlanks,
		studsPerTile = 16,
		pattern = Enum.MaterialPattern.Regular,
		colorMap = DIRT_COLOR,
		normalMap = DIRT_NORMAL,
		roughnessMap = DIRT_ROUGH,
	},
	-- Zone 1: ForestCavern (2)
	{
		name = "WH_ForestGrass",
		baseMaterial = Enum.Material.Grass,
		studsPerTile = 20,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = GRASS_COLOR,
		normalMap = GRASS_NORMAL,
		roughnessMap = GRASS_ROUGH,
	},
	{
		name = "WH_DeepForest",
		baseMaterial = Enum.Material.LeafyGrass,
		studsPerTile = 18,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = GRASS_COLOR,
		normalMap = GRASS_NORMAL,
		roughnessMap = GRASS_ROUGH,
	},
	-- Zone 2: MossyMire (2)
	{
		name = "WH_MireMoss",
		baseMaterial = Enum.Material.LeafyGrass,
		studsPerTile = 20,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = MIRE_COLOR,
		normalMap = MIRE_NORMAL,
		roughnessMap = MIRE_ROUGH,
	},
	{
		name = "WH_JungleRuins",
		baseMaterial = Enum.Material.Ground,
		studsPerTile = 18,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = MIRE_COLOR,
		normalMap = MIRE_NORMAL,
		roughnessMap = MIRE_ROUGH,
	},
	-- Zone 3: SunlitCanyon (2)
	{
		name = "WH_CanyonSand",
		baseMaterial = Enum.Material.Sand,
		studsPerTile = 20,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = CANYON_COLOR,
		normalMap = CANYON_NORMAL,
		roughnessMap = CANYON_ROUGH,
	},
	{
		name = "WH_GoldSandstone",
		baseMaterial = Enum.Material.Sandstone,
		studsPerTile = 18,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = CANYON_COLOR,
		normalMap = CANYON_NORMAL,
		roughnessMap = CANYON_ROUGH,
	},
	-- Zone 4: VolcanicDepths (2)
	{
		name = "WH_BasaltTile",
		baseMaterial = Enum.Material.Basalt,
		studsPerTile = 18,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = BASALT_COLOR,
		normalMap = BASALT_NORMAL,
		roughnessMap = BASALT_ROUGH,
	},
	{
		name = "WH_VolcanicCracks",
		baseMaterial = Enum.Material.Basalt,
		studsPerTile = 16,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = BASALT_COLOR,
		normalMap = BASALT_NORMAL,
		roughnessMap = BASALT_ROUGH,
	},
	-- Zone 5: FrostAbyss (2)
	{
		name = "WH_SnowStuds",
		baseMaterial = Enum.Material.Snow,
		studsPerTile = 18,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = SNOW_COLOR,
		normalMap = SNOW_NORMAL,
		roughnessMap = SNOW_ROUGH,
	},
	{
		name = "WH_RoyalIceTile",
		baseMaterial = Enum.Material.Glacier,
		studsPerTile = 16,
		pattern = Enum.MaterialPattern.Organic,
		colorMap = SNOW_COLOR,
		normalMap = SNOW_NORMAL,
		roughnessMap = SNOW_ROUGH,
	},
}

local summary = {}
for _, spec in VARIANTS do
	local existing = MaterialService:FindFirstChild(spec.name)
	local variant: MaterialVariant
	if existing and existing:IsA("MaterialVariant") then
		variant = existing
	else
		if existing then
			existing:Destroy()
		end
		variant = Instance.new("MaterialVariant")
		variant.Name = spec.name
		variant.Parent = MaterialService
	end
	variant.BaseMaterial = spec.baseMaterial
	variant.StudsPerTile = spec.studsPerTile
	variant.MaterialPattern = spec.pattern
	variant.ColorMap = spec.colorMap
	variant.NormalMap = spec.normalMap
	variant.RoughnessMap = spec.roughnessMap
	table.insert(summary, string.format("%s (%s, %.0f studs)", spec.name, spec.baseMaterial.Name, spec.studsPerTile))
end

game:GetService("ChangeHistoryService"):SetWaypoint("Register all 14 WildHunter cartoon PBR MaterialVariants")
print(table.concat(summary, "\n"))
return summary
