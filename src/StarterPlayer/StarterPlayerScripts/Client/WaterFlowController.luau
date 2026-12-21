--!strict
-- Client-only water/lava flow on the visible WaterPlane. Creates local Top-face Textures,
-- seams tiles from world UV starts, and tears down its own instances on unbind.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TableData = require(ReplicatedStorage.Core.TableData)
local LegoTerrainRules = require(ReplicatedStorage.Shared.Rules.LegoTerrainRules)
local WaterFlowRules = require(ReplicatedStorage.Shared.Rules.WaterFlowRules)

local WaterFlowController = {}

local TEXTURE_PREFIX = "WildHunterWaterFlow"
local FALLBACK_TEXTURE_ID = "rbxassetid://112673744194176"
local UPDATE_INTERVAL = 1 / 20
local LAYER_TINT = {
	Color3.new(1, 1, 1),
	Color3.fromRGB(214, 232, 240),
}
local LAVA_TINT = Color3.fromRGB(255, 148, 72)

type TileFlow = {
	part: BasePart,
	startU: number,
	startV: number,
	textures: { Texture },
}

type Session = {
	root: Instance,
	biome: string,
	reduced: boolean,
	layers: { WaterFlowRules.Layer },
	tiles: { TileFlow },
	connections: { RBXScriptConnection },
	cleanup: () -> (),
	textureId: string,
	ready: boolean,
	failed: boolean,
	token: number,
	startedAt: number,
	accum: number,
}

local session: Session? = nil
local nextToken = 0

local function readTextureId(): string
	local ok, rows = pcall(function()
		return TableData.rows("ConstDataSheet")
	end)
	if ok and type(rows) == "table" then
		for _, row in rows do
			if row.Key == "CartoonWaterTextureId" and LegoTerrainRules.isValidAssetUri(row.Value) then
				return row.Value
			end
		end
	end
	return FALLBACK_TEXTURE_ID
end

local function topFaceStart(part: BasePart): (number, number)
	local cf = part.CFrame
	local size = part.Size
	local uAxis = cf.RightVector
	local vAxis = cf:VectorToWorldSpace(Vector3.zAxis)
	local hx = size.X * 0.5
	local hy = size.Y * 0.5
	local hz = size.Z * 0.5
	local minU = math.huge
	local minV = math.huge
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local world = cf * Vector3.new(sx * hx, hy, sz * hz)
			local pu = world:Dot(uAxis)
			local pv = world:Dot(vAxis)
			if pu < minU then
				minU = pu
			end
			if pv < minV then
				minV = pv
			end
		end
	end
	return minU, minV
end

local function isWaterTile(item: Instance): boolean
	if not item:IsA("BasePart") or item.Name ~= "WaterTile" then
		return false
	end
	local parent = item.Parent
	return parent ~= nil and parent.Name == "WaterPlane"
end

local function destroyOwnTextures(part: BasePart)
	for _, child in part:GetChildren() do
		if child:IsA("Texture") and string.sub(child.Name, 1, #TEXTURE_PREFIX) == TEXTURE_PREFIX then
			child:Destroy()
		end
	end
end

local function applyOffsets(current: Session, timeSec: number)
	for _, tile in current.tiles do
		if tile.part.Parent ~= nil then
			for index, texture in tile.textures do
				local layer = current.layers[index]
				if layer ~= nil and texture.Parent ~= nil then
					local offsetU, offsetV = WaterFlowRules.offset(layer, timeSec, tile.startU, tile.startV)
					texture.OffsetStudsU = offsetU
					texture.OffsetStudsV = offsetV
				end
			end
		end
	end
end

local function attachTileTextures(current: Session, tile: TileFlow)
	if not current.ready or current.failed or #tile.textures > 0 then
		return
	end
	local lava = current.biome == "VolcanicDepths"
	for index, layer in current.layers do
		local texture = Instance.new("Texture")
		texture.Name = TEXTURE_PREFIX .. tostring(index)
		texture.Face = Enum.NormalId.Top
		texture.Texture = current.textureId
		texture.StudsPerTileU = layer.period
		texture.StudsPerTileV = layer.period
		texture.Transparency = layer.alpha
		texture.Color3 = if lava then LAVA_TINT else LAYER_TINT[index] or LAYER_TINT[1]
		texture.ZIndex = index
		texture.Parent = tile.part
		table.insert(tile.textures, texture)
	end
	applyOffsets(current, math.max(0, os.clock() - current.startedAt))
end

local function findTile(current: Session, part: BasePart): TileFlow?
	for _, tile in current.tiles do
		if tile.part == part then
			return tile
		end
	end
	return nil
end

local function registerTile(current: Session, part: BasePart)
	if findTile(current, part) ~= nil then
		return
	end
	destroyOwnTextures(part)
	local startU, startV = topFaceStart(part)
	local tile: TileFlow = {
		part = part,
		startU = startU,
		startV = startV,
		textures = {},
	}
	table.insert(current.tiles, tile)
	attachTileTextures(current, tile)
end

local function collectTiles(current: Session)
	for _, item in current.root:GetDescendants() do
		if isWaterTile(item) then
			registerTile(current, item :: BasePart)
		end
	end
end

local function stopSession()
	local current = session
	if current == nil then
		return
	end
	session = nil
	for _, connection in current.connections do
		connection:Disconnect()
	end
	table.clear(current.connections)
	for _, tile in current.tiles do
		for _, texture in tile.textures do
			if texture.Parent ~= nil then
				texture:Destroy()
			end
		end
		table.clear(tile.textures)
		if tile.part.Parent ~= nil then
			destroyOwnTextures(tile.part)
		end
	end
	table.clear(current.tiles)
end

local function preload(current: Session)
	local token = current.token
	task.spawn(function()
		local fetchStatus: Enum.AssetFetchStatus? = nil
		local ok = pcall(function()
			ContentProvider:PreloadAsync({ current.textureId }, function(_, status)
				fetchStatus = status
			end)
		end)
		if session ~= current or current.token ~= token then
			return
		end
		if not ok or fetchStatus == Enum.AssetFetchStatus.Failure or fetchStatus == Enum.AssetFetchStatus.TimedOut then
			current.failed = true
			current.ready = false
			for _, tile in current.tiles do
				for _, texture in tile.textures do
					if texture.Parent ~= nil then
						texture:Destroy()
					end
				end
				table.clear(tile.textures)
				if tile.part.Parent ~= nil then
					destroyOwnTextures(tile.part)
				end
			end
			return
		end
		current.ready = true
		for _, tile in current.tiles do
			attachTileTextures(current, tile)
		end
	end)
end

function WaterFlowController.bind(root: Instance?, biome: string, reduced: boolean): () -> ()
	local layers = if type(biome) == "string" then WaterFlowRules.layers(biome, reduced == true) else {}
	if session ~= nil and session.root == root and session.biome == biome and session.reduced == (reduced == true) then
		return session.cleanup
	end

	stopSession()

	if root == nil or reduced == true or #layers == 0 then
		return function() end
	end

	nextToken += 1
	local current: Session
	local function cleanup()
		if session == current then
			stopSession()
		end
	end
	current = {
		root = root,
		biome = biome,
		reduced = reduced == true,
		layers = layers,
		tiles = {},
		connections = {},
		cleanup = cleanup,
		textureId = readTextureId(),
		ready = false,
		failed = false,
		token = nextToken,
		startedAt = os.clock(),
		accum = 0,
	}
	session = current

	collectTiles(current)
	table.insert(
		current.connections,
		current.root.DescendantAdded:Connect(function(item)
			if session == current and isWaterTile(item) then
				registerTile(current, item :: BasePart)
			end
		end)
	)
	table.insert(
		current.connections,
		RunService.Heartbeat:Connect(function(dt)
			if session ~= current or not current.ready or current.failed then
				return
			end
			current.accum += dt
			if current.accum < UPDATE_INTERVAL then
				return
			end
			current.accum -= UPDATE_INTERVAL * math.floor(current.accum / UPDATE_INTERVAL)
			applyOffsets(current, math.max(0, os.clock() - current.startedAt))
		end)
	)
	preload(current)
	return cleanup
end

return WaterFlowController
