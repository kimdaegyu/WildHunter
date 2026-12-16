--!strict
-- WildHunter Studio Command Bar: generate 500x500 flat Smooth Terrain floors.
-- WildHunter Studio 명령 창: 1F/던전 500x500 평탄 Smooth Terrain 바닥을 생성합니다.
-- Paste this entire file into Roblox Studio Command Bar. Keep it outside src/ so Rojo never syncs it.
-- 이 파일 전체를 Roblox Studio 명령 창에 붙여넣으세요. src/ 밖에 두어 Rojo가 런타임 스크립트로 동기화하지 않습니다.
-- BUILD_LOBBY / DUNGEON_FLOORS 를 바꾼 뒤 다시 실행하면 대상 층만 다시 채웁니다.

local BUILD_LOBBY = true
-- Slot indexes, not floor numbers. Slot 1 paints Y=-500, slot 3 paints Y=-1500.
-- Borders are runtime parts (created when a hunter makes a dungeon), not terrain voxels.
local DUNGEON_FLOORS = { 1 }
local APPLY_STYLIZED_COLORS = true -- bright stylized material colors; 3D grass blades stay off

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WORLD_SIZE = 500
local VOXEL = 4
local GUIDE_PATH_WIDTH = 12

-- Mirrors EnvironmentRules.LOBBY_FLOOR_PAINT for Command Bar runs before Rojo connects.
local FALLBACK_LOBBY_PAINT = {
	decorationEnabled = false,
	lawnMaterial = "LeafyGrass",
	stoneMaterial = "Pavement",
	dirtMaterial = "Ground",
	plazaRadius = 75,
	pathWidth = 12,
	dummyPadRadius = 10,
	lawnColor = { r = 37, g = 166, b = 51 },
	dirtColor = { r = 151, g = 107, b = 86 },
	stoneColor = { r = 164, g = 158, b = 146 },
}

local FALLBACK_BIOME_MATERIALS: { [string]: { primary: string, path: string, arena: string } } = {
	ForestCavern = { primary = "Grass", path = "Ground", arena = "Limestone" },
	MossyMire = { primary = "LeafyGrass", path = "Mud", arena = "Limestone" },
	SunlitCanyon = { primary = "Sand", path = "Sandstone", arena = "Pavement" },
	VolcanicDepths = { primary = "Basalt", path = "Asphalt", arena = "CrackedLava" },
	FrostAbyss = { primary = "Snow", path = "Ice", arena = "Glacier" },
}

local STYLIZED_COLORS: { [string]: Color3 } = {
	Grass = Color3.fromRGB(106, 186, 82),
	Ground = Color3.fromRGB(151, 107, 86),
	Rock = Color3.fromRGB(148, 152, 160),
	Mud = Color3.fromRGB(92, 78, 52),
	LeafyGrass = Color3.fromRGB(37, 166, 51),
	Cobblestone = Color3.fromRGB(128, 132, 138),
	Sand = Color3.fromRGB(214, 186, 122),
	Sandstone = Color3.fromRGB(196, 154, 102),
	Pavement = Color3.fromRGB(168, 164, 156),
	Basalt = Color3.fromRGB(62, 54, 58),
	Asphalt = Color3.fromRGB(72, 70, 74),
	CrackedLava = Color3.fromRGB(168, 64, 36),
	Snow = Color3.fromRGB(232, 238, 246),
	Ice = Color3.fromRGB(168, 206, 230),
	Glacier = Color3.fromRGB(140, 186, 214),
	Slate = Color3.fromRGB(164, 158, 146),
	Limestone = Color3.fromRGB(186, 178, 154),
}

local function tryRequire(moduleScript: Instance?): any
	if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, moduleScript)
	if ok then
		return result
	end
	return nil
end

local function findRulesModule(name: string): any
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	if shared == nil then
		return nil
	end
	local rules = shared:FindFirstChild("Rules")
	if rules == nil then
		return nil
	end
	return tryRequire(rules:FindFirstChild(name))
end

local EnvironmentRules = findRulesModule("EnvironmentRules")
local DungeonLayoutRules = findRulesModule("DungeonLayoutRules")
local LobbyLayoutRules = findRulesModule("LobbyLayoutRules")
local TableData = tryRequire(
	if ReplicatedStorage:FindFirstChild("Core") ~= nil then ReplicatedStorage.Core:FindFirstChild("TableData") else nil
)

local function finiteOr(value: any, fallback: number): number
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		return value
	end
	return fallback
end

local function fallbackBiomeId(floorNumber: number): string
	if floorNumber <= 3 then
		return "ForestCavern"
	end
	if floorNumber <= 6 then
		return "MossyMire"
	end
	if floorNumber <= 9 then
		return "SunlitCanyon"
	end
	if floorNumber <= 12 then
		return "VolcanicDepths"
	end
	return "FrostAbyss"
end

local function lobbyPaint(): any
	if EnvironmentRules ~= nil and type(EnvironmentRules.getLobbyFloorPaint) == "function" then
		return EnvironmentRules.getLobbyFloorPaint()
	end
	return FALLBACK_LOBBY_PAINT
end

local function penYardSize(plot: any, sideLength: number): number
	local half = if type(plot) == "table" then plot.penInnerHalfSize else nil
	if EnvironmentRules ~= nil and type(EnvironmentRules.lobbyPenYardSize) == "function" then
		return EnvironmentRules.lobbyPenYardSize(half, sideLength)
	end
	if type(half) == "number" and half == half and half > 0 then
		return half * 2
	end
	if sideLength > 0 then
		return math.max(8, sideLength - 6)
	end
	return 38
end

local function penYardExtents(plot: any, width: number, depth: number): (number, number)
	local halfW = if type(plot) == "table" then (plot.penInnerHalfWidth or plot.penInnerHalfSize) else nil
	local halfD = if type(plot) == "table" then (plot.penInnerHalfDepth or plot.penInnerHalfSize) else nil
	if EnvironmentRules ~= nil and type(EnvironmentRules.lobbyPenYardDimensions) == "function" then
		return EnvironmentRules.lobbyPenYardDimensions(halfW, halfD, width, depth)
	end
	local yard = penYardSize(plot, width)
	return yard, yard
end

local function colorFromRgb(color: any, fallback: Color3): Color3
	if type(color) ~= "table" then
		return fallback
	end
	local r = color.r
	local g = color.g
	local b = color.b
	if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
		return fallback
	end
	return Color3.fromRGB(r, g, b)
end

local function dungeonMaterials(floorNumber: number): (string, string, string)
	if EnvironmentRules ~= nil and type(EnvironmentRules.getAtmospherePreset) == "function" then
		local preset = EnvironmentRules.getAtmospherePreset(floorNumber)
		local mats = preset.terrainMaterials
		return mats.primary, mats.path, mats.arena
	end
	local fallback = FALLBACK_BIOME_MATERIALS[fallbackBiomeId(floorNumber)]
	return fallback.primary, fallback.path, fallback.arena
end

local function materialFromName(name: string): Enum.Material
	local ok, material = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	if ok and typeof(material) == "EnumItem" then
		return material
	end
	return Enum.Material.Grass
end

local function readConst(key: string, fallback: number): number
	if TableData == nil or type(TableData.rows) ~= "function" then
		return fallback
	end
	local ok, rows = pcall(function()
		return TableData.rows("ConstDataSheet")
	end)
	if not ok or type(rows) ~= "table" then
		return fallback
	end
	for _, row in rows do
		if type(row) == "table" and row.Key == key then
			return finiteOr(tonumber(row.Value), fallback)
		end
	end
	return fallback
end

local function fallbackPlots(): { any }
	local plots = {}
	local count = 12
	local radius = 155
	local dummyOffset = 59
	local lateral = 12
	for slotIndex = 1, count do
		local angleRad = (slotIndex - 1) * (2 * math.pi / count)
		local cosine = math.cos(angleRad)
		local sine = math.sin(angleRad)
		local facingX = -cosine
		local facingZ = -sine
		local rightX = -facingZ
		local rightZ = facingX
		table.insert(plots, {
			plotCenter = { x = cosine * radius, z = sine * radius },
			dummyPos = {
				x = cosine * radius + facingX * dummyOffset + rightX * lateral,
				z = sine * radius + facingZ * dummyOffset + rightZ * lateral,
			},
			penInnerHalfWidth = 22,
			penInnerHalfDepth = 47,
		})
	end
	return plots
end

local function lobbyPlots(): { any }
	local side = readConst("LobbyPlotSideLength", 50)
	local depth = readConst("LobbyPlotDepth", side)
	if LobbyLayoutRules ~= nil and type(LobbyLayoutRules.computeAllPlots) == "function" then
		return LobbyLayoutRules.computeAllPlots({
			maxPlayers = readConst("LobbyMaxPlayers", 12),
			plotCenterDist = readConst("LobbyPlotCenterDist", 155),
			plotSideLength = side,
			plotDepth = depth,
			dummyOffset = readConst("LobbyPlotDummyOffset", 59),
			dummyLateralOffset = readConst("LobbyPlotDummyLateralOffset", 12),
			groundY = 0,
		})
	end
	return fallbackPlots()
end

local function floorMetrics(floorNumber: number): (number, number)
	local diameter = 200
	local distance = 180
	if TableData == nil or type(TableData.rows) ~= "function" then
		return diameter, distance
	end
	local ok, rows = pcall(function()
		return TableData.rows("DungeonDataSheet")
	end)
	if not ok or type(rows) ~= "table" then
		return diameter, distance
	end
	for _, row in rows do
		if type(row) == "table" and tonumber(row.Floor) == floorNumber then
			local sheetDiameter = tonumber(row.BossArenaDiameter)
			local sheetDistance = tonumber(row.PortalToBossDist)
			if type(sheetDiameter) == "number" and sheetDiameter > 0 then
				diameter = sheetDiameter
			end
			if type(sheetDistance) == "number" and sheetDistance > 0 then
				distance = sheetDistance
			end
			break
		end
	end
	return diameter, distance
end

local function fallbackLayout(originY: number, diameter: number, distance: number): any
	local half = WORLD_SIZE * 0.5
	local portalZ = half - 40
	local radius = math.min(diameter * 0.5, half * 0.4)
	local gap = 14
	local entranceZ = portalZ - distance
	local arenaZ = entranceZ - gap - radius
	return {
		originY = originY,
		dungeonEntrance = { x = 0, z = portalZ },
		bossEntrance = { x = 0, z = entranceZ },
		bossArenaCenter = { x = 0, z = arenaZ },
		bossArenaRadius = radius,
		warpSafeRadius = 22,
		bossEntranceSafeRadius = 18,
		guidePathStart = { z = portalZ - 18 },
		guidePathEnd = { z = entranceZ + 12 },
	}
end

local function floorLayout(slotIndex: number): any
	local originY = -WORLD_SIZE * slotIndex
	if DungeonLayoutRules ~= nil and type(DungeonLayoutRules.originYForSlot) == "function" then
		local slotted = DungeonLayoutRules.originYForSlot(slotIndex)
		if type(slotted) == "number" then
			originY = slotted
		end
	end
	local diameter, distance = floorMetrics(slotIndex)
	-- A place that has not synced Rojo still has the old layout module. BORDER_HEIGHT
	-- is exported only by the current rules, so a stale require cannot paint old anchors.
	if
		DungeonLayoutRules ~= nil
		and type(DungeonLayoutRules.computeFloorLayout) == "function"
		and DungeonLayoutRules.BORDER_HEIGHT == 30
	then
		return DungeonLayoutRules.computeFloorLayout(slotIndex, originY, WORLD_SIZE, {
			bossArenaDiameter = diameter,
			portalToBossDist = distance,
		})
	end
	return fallbackLayout(originY, diameter, distance)
end

local terrain = Workspace.Terrain

local function occupancyAt(voxelY: number, surfaceY: number): number
	if EnvironmentRules ~= nil and type(EnvironmentRules.flatFillLayers) == "function" then
		for _, layer in EnvironmentRules.flatFillLayers(surfaceY) do
			if math.abs(voxelY - layer.voxelY) < 0.1 then
				return layer.occupancy
			end
		end
		return 0
	end
	local top = math.floor(surfaceY / VOXEL + 0.5) * VOXEL
	local delta = voxelY - top
	if math.abs(delta + 12) < 0.1 then
		return 0.5
	end
	if math.abs(delta + 8) < 0.1 then
		return 1
	end
	if math.abs(delta + 4) < 0.1 then
		return 0.5
	end
	return 0
end

-- One occupancy column for the whole deck. FillCylinder/FillBlock leave the top voxel full and lift that patch ~2 studs.
local function writeFlatDeck(surfaceY: number, materialAt: (number, number) -> Enum.Material)
	local top = math.floor(finiteOr(surfaceY, 0) / VOXEL + 0.5) * VOXEL
	local extent = WORLD_SIZE * 0.5
	local y0 = top - VOXEL * 4
	local y1 = top + VOXEL
	local band = VOXEL * 16
	local x = -extent
	while x < extent do
		local x1 = math.min(extent, x + band)
		local region = Region3.new(Vector3.new(x, y0, -extent), Vector3.new(x1, y1, extent)):ExpandToGrid(VOXEL)
		local materials, occupancies = terrain:ReadVoxels(region, VOXEL)
		local size = materials.Size
		local origin = region.CFrame.Position - region.Size * 0.5
		for ix = 1, size.X do
			for iz = 1, size.Z do
				local cx = origin.X + (ix - 1) * VOXEL + VOXEL * 0.5
				local cz = origin.Z + (iz - 1) * VOXEL + VOXEL * 0.5
				local material = materialAt(cx, cz)
				for iy = 1, size.Y do
					local voxelY = origin.Y + (iy - 1) * VOXEL
					local occupancy = occupancyAt(voxelY, top)
					if occupancy > 0 then
						materials[ix][iy][iz] = material
						occupancies[ix][iy][iz] = occupancy
					else
						materials[ix][iy][iz] = Enum.Material.Air
						occupancies[ix][iy][iz] = 0
					end
				end
			end
		end
		terrain:WriteVoxels(region, VOXEL, materials, occupancies)
		x = x1
		task.wait()
	end
end

local function inDisc(x: number, z: number, cx: number, cz: number, radius: number): boolean
	local dx = x - cx
	local dz = z - cz
	return dx * dx + dz * dz <= radius * radius
end

local function onSegment(
	px: number,
	pz: number,
	ax: number,
	az: number,
	bx: number,
	bz: number,
	halfWidth: number
): boolean
	local dx = bx - ax
	local dz = bz - az
	local len2 = dx * dx + dz * dz
	if len2 < 1 then
		return false
	end
	local t = ((px - ax) * dx + (pz - az) * dz) / len2
	if t < 0 or t > 1 then
		return false
	end
	local ex = px - (ax + dx * t)
	local ez = pz - (az + dz * t)
	return ex * ex + ez * ez <= halfWidth * halfWidth
end

local function applyStylizedColors()
	local paint = lobbyPaint()
	terrain.Decoration = paint.decorationEnabled == true
	if not APPLY_STYLIZED_COLORS then
		return
	end
	STYLIZED_COLORS.LeafyGrass = colorFromRgb(paint.lawnColor, STYLIZED_COLORS.LeafyGrass)
	STYLIZED_COLORS.Ground = colorFromRgb(paint.dirtColor, STYLIZED_COLORS.Ground)
	local stoneName = if type(paint.stoneMaterial) == "string" then paint.stoneMaterial else "Pavement"
	local stoneFallback = STYLIZED_COLORS[stoneName]
	if typeof(stoneFallback) ~= "Color3" then
		stoneFallback = STYLIZED_COLORS.Pavement
	end
	STYLIZED_COLORS[stoneName] = colorFromRgb(paint.stoneColor, stoneFallback)
	for name, color in STYLIZED_COLORS do
		local material = materialFromName(name)
		pcall(function()
			terrain:SetMaterialColor(material, color)
		end)
	end
end

local function buildLobby()
	local paint = lobbyPaint()
	local lawn = materialFromName(paint.lawnMaterial)
	local stone = materialFromName(paint.stoneMaterial)
	local dirt = materialFromName(paint.dirtMaterial)
	local plazaRadius = finiteOr(paint.plazaRadius, 75)
	local pathHalf = finiteOr(paint.pathWidth, 12) * 0.5
	local dummyRadius = finiteOr(paint.dummyPadRadius, 10)
	local sideLength = readConst("LobbyPlotSideLength", 50)
	local plotDepth = readConst("LobbyPlotDepth", sideLength)
	local plots = lobbyPlots()
	writeFlatDeck(0, function(x: number, z: number): Enum.Material
		local material = lawn
		for _, plot in plots do
			local center = plot.plotCenter
			if
				type(center) == "table"
				and onSegment(x, z, 0, 0, finiteOr(center.x, 0), finiteOr(center.z, 0), pathHalf)
			then
				material = stone
			end
		end
		for _, plot in plots do
			local center = plot.plotCenter
			if type(center) == "table" then
				local cx = finiteOr(center.x, 0)
				local cz = finiteOr(center.z, 0)
				local yardW, yardD = penYardExtents(plot, sideLength, plotDepth)
				local halfW = yardW * 0.5
				local halfD = yardD * 0.5
				local facingX = -cx
				local facingZ = -cz
				local facingLen = math.sqrt(facingX * facingX + facingZ * facingZ)
				if facingLen > 1 then
					facingX /= facingLen
					facingZ /= facingLen
					local dx = x - cx
					local dz = z - cz
					local localZ = dx * facingX + dz * facingZ
					local localX = dx * facingZ + dz * -facingX
					if math.abs(localX) <= halfW and math.abs(localZ) <= halfD then
						material = dirt
					end
				end
				local dummy = plot.dummyPos
				if
					type(dummy) == "table" and inDisc(x, z, finiteOr(dummy.x, cx), finiteOr(dummy.z, cz), dummyRadius)
				then
					material = dirt
				end
			end
		end
		if inDisc(x, z, 0, 0, plazaRadius) then
			material = stone
		end
		return material
	end)
end

local function buildDungeonFloor(floorNumber: number)
	local layout = floorLayout(floorNumber)
	local originY = finiteOr(layout.originY, -WORLD_SIZE * floorNumber)
	local primaryName, pathName, arenaName = dungeonMaterials(floorNumber)
	local fieldMaterial = materialFromName(primaryName)
	local pathMaterial = materialFromName(pathName)
	local arenaMaterial = materialFromName(arenaName)
	writeFlatDeck(originY, function(x: number, z: number): Enum.Material
		local kind = "field"
		if EnvironmentRules ~= nil and type(EnvironmentRules.dungeonTerrainKind) == "function" then
			kind = EnvironmentRules.dungeonTerrainKind(x, z, layout, GUIDE_PATH_WIDTH * 0.5)
		else
			local arena = layout.bossArenaCenter
			if
				type(arena) == "table"
				and inDisc(x, z, finiteOr(arena.x, 0), finiteOr(arena.z, -84), finiteOr(layout.bossArenaRadius, 100))
			then
				kind = "arena"
			else
				local entrance = layout.dungeonEntrance
				local gate = layout.bossEntrance
				local pathX = if type(entrance) == "table" then finiteOr(entrance.x, 0) else 0
				local startZ = if type(layout.guidePathStart) == "table"
					then finiteOr(layout.guidePathStart.z, 192)
					else 192
				local endZ = if type(layout.guidePathEnd) == "table" then finiteOr(layout.guidePathEnd.z, 42) else 42
				local minZ = math.min(startZ, endZ)
				local maxZ = math.max(startZ, endZ)
				if math.abs(x - pathX) <= GUIDE_PATH_WIDTH * 0.5 and z >= minZ and z <= maxZ then
					kind = "path"
				elseif
					type(entrance) == "table"
					and inDisc(
						x,
						z,
						finiteOr(entrance.x, 0),
						finiteOr(entrance.z, 210),
						finiteOr(layout.warpSafeRadius, 22)
					)
				then
					kind = "path"
				elseif
					type(gate) == "table"
					and inDisc(
						x,
						z,
						finiteOr(gate.x, 0),
						finiteOr(gate.z, 30),
						finiteOr(layout.bossEntranceSafeRadius, 18)
					)
				then
					kind = "path"
				end
			end
		end
		if kind == "arena" then
			return arenaMaterial
		end
		if kind == "path" then
			return pathMaterial
		end
		return fieldMaterial
	end)
end

applyStylizedColors()

local summary: { string } = {}
if BUILD_LOBBY then
	buildLobby()
	table.insert(summary, "Lobby (Y=0)")
end
for _, floorNumber in DUNGEON_FLOORS do
	if type(floorNumber) == "number" and floorNumber >= 1 then
		buildDungeonFloor(floorNumber)
		table.insert(summary, string.format("Slot %d (Y=%d)", floorNumber, -WORLD_SIZE * floorNumber))
	end
end
print("[WildHunter Terrain] Generated: " .. table.concat(summary, ", "))
