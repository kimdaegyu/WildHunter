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
local DUNGEON_TINT = { Color3.fromRGB(145, 221, 232), Color3.fromRGB(91, 186, 210) }
local LAVA_TINT = Color3.fromRGB(255, 148, 72)

type TileFlow = {
	startU: number,
	startV: number,
	textures: { Texture },
}

type Session = {
	root: Instance,
	biome: string,
	layers: { WaterFlowRules.Layer },
	tiles: { [BasePart]: TileFlow },
	connections: { RBXScriptConnection },
	cleanup: () -> (),
	textureId: string,
	probe: Texture?,
	pending: thread?,
	startedAt: number,
	accum: number,
}

local session: Session? = nil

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

local function applyOffsets(current: Session)
	local elapsed = os.clock() - current.startedAt
	for _, tile in current.tiles do
		for index, texture in tile.textures do
			local u, v = WaterFlowRules.offset(current.layers[index], elapsed, tile.startU, tile.startV)
			texture.OffsetStudsU = u
			texture.OffsetStudsV = v
		end
	end
end

local function registerTile(current: Session, part: BasePart)
	if current.tiles[part] then
		return
	end
	local u, v = topFaceStart(part)
	local tile: TileFlow = { startU = u, startV = v, textures = {} }
	current.tiles[part] = tile
	local lava = current.biome == "VolcanicDepths"
	local tint = if current.biome == "Lobby" then LAYER_TINT else DUNGEON_TINT
	for index, layer in current.layers do
		local texture = Instance.new("Texture")
		texture.Name = TEXTURE_PREFIX .. tostring(index)
		texture.Face = Enum.NormalId.Top
		texture.Texture = current.textureId
		texture.StudsPerTileU = layer.period
		texture.StudsPerTileV = layer.periodV or layer.period
		texture.Transparency = layer.alpha
		texture.Color3 = if lava then LAVA_TINT else tint[index] or tint[1]
		texture.ZIndex = index
		texture.Parent = part
		table.insert(tile.textures, texture)
	end
	applyOffsets(current)
end

local function removeTile(current: Session, part: BasePart)
	local tile = current.tiles[part]
	if tile then
		current.tiles[part] = nil
		for _, texture in tile.textures do
			texture:Destroy()
		end
	end
end

local function stopSession()
	local current = session
	if current == nil then
		return
	end
	session = nil
	if current.pending then
		task.cancel(current.pending)
	end
	if current.probe then
		current.probe:Destroy()
	end
	for _, connection in current.connections do
		connection:Disconnect()
	end
	table.clear(current.connections)
	for part in current.tiles do
		removeTile(current, part)
	end
end

local function activate(current: Session)
	for _, item in current.root:GetDescendants() do
		if isWaterTile(item) then
			registerTile(current, item :: BasePart)
		end
	end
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
		current.root.DescendantRemoving:Connect(function(item)
			if item:IsA("BasePart") then
				removeTile(current, item)
			end
		end)
	)
	table.insert(
		current.connections,
		RunService.Heartbeat:Connect(function(dt)
			current.accum += dt
			if current.accum >= UPDATE_INTERVAL then
				current.accum %= UPDATE_INTERVAL
				applyOffsets(current)
			end
		end)
	)
end

local function preload(current: Session)
	-- Preload the image as a Texture. A bare URI can report Failure for the same asset.
	local probe = Instance.new("Texture")
	probe.Texture = current.textureId
	current.probe = probe
	current.pending = task.defer(function()
		local loaded = false
		local ok = pcall(function()
			ContentProvider:PreloadAsync({ probe }, function(_, status)
				loaded = status == Enum.AssetFetchStatus.Success
			end)
		end)
		current.pending = nil
		current.probe = nil
		probe:Destroy()
		if session == current and ok and loaded then
			activate(current)
		end
	end)
end

function WaterFlowController.bind(root: Instance?, biome: string, reduced: boolean): () -> ()
	if session ~= nil and not reduced and session.root == root and session.biome == biome then
		return session.cleanup
	end

	stopSession()
	local layers = WaterFlowRules.layers(biome, reduced)
	if root == nil or #layers == 0 then
		return function() end
	end

	local current: Session
	local function cleanup()
		if session == current then
			stopSession()
		end
	end
	current = {
		root = root,
		biome = biome,
		layers = layers,
		tiles = {},
		connections = {},
		cleanup = cleanup,
		textureId = readTextureId(),
		probe = nil,
		pending = nil,
		startedAt = os.clock(),
		accum = 0,
	}
	session = current
	preload(current)
	return cleanup
end

return WaterFlowController
