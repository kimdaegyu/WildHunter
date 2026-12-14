--!strict
-- Server probe for authored 500x500 flat Terrain floors. ReadVoxels stays inside pcall.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnvironmentRules = require(ReplicatedStorage.Shared.Rules.EnvironmentRules)

local TerrainFloorProbe = {}

local SAMPLE_POINTS = {
	{ x = 0, z = 0 },
	{ x = -120, z = 0 },
	{ x = 120, z = 0 },
	{ x = 0, z = -110 },
	{ x = 0, z = 110 },
}

local function snapVoxel(value: number): number
	local voxel = EnvironmentRules.TERRAIN_VOXEL_SIZE
	return math.floor(value / voxel) * voxel
end

function TerrainFloorProbe.hasFloorAt(originY: number): boolean
	local terrain = Workspace.Terrain
	local voxel = EnvironmentRules.TERRAIN_VOXEL_SIZE
	local topY = EnvironmentRules.computeTerrainSlabBox(originY).topY
	local solidCount = 0
	for _, sample in SAMPLE_POINTS do
		local gx = snapVoxel(sample.x)
		local gz = snapVoxel(sample.z)
		local region = Region3.new(Vector3.new(gx, topY - voxel, gz), Vector3.new(gx + voxel, topY, gz + voxel))
		local ok, materials, occupancies = pcall(function()
			return terrain:ReadVoxels(region, voxel)
		end)
		if ok and type(materials) == "table" and type(occupancies) == "table" then
			local column = materials[1]
			local occupancyColumn = occupancies[1]
			local material = if column ~= nil and column[1] ~= nil then column[1][1] else nil
			local occupancy = if occupancyColumn ~= nil and occupancyColumn[1] ~= nil
				then occupancyColumn[1][1]
				else nil
			if
				material ~= nil
				and material ~= Enum.Material.Air
				and material ~= Enum.Material.Water
				and type(occupancy) == "number"
				and occupancy >= 0.5
			then
				solidCount += 1
			end
		end
	end
	return EnvironmentRules.hasAuthoredTerrainFloor(solidCount, #SAMPLE_POINTS)
end

return TerrainFloorProbe
