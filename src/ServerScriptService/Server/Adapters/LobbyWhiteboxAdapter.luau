--!strict
-- Stage-1 lobby whitebox. Clones ServerStorage.Prefabs.PlayerPlotTemplate when a Tripo
-- prefab is present (Stage-2); otherwise builds one anchored plot and clones it 12 times.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local LegoMaterialUtil = require(ReplicatedStorage.Core.LegoMaterialUtil)
local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local TableData = require(ReplicatedStorage.Core.TableData)
local EnvironmentRules = require(ReplicatedStorage.Shared.Rules.EnvironmentRules)
local LegoTerrainRules = require(ReplicatedStorage.Shared.Rules.LegoTerrainRules)
local LobbyLayoutRules = require(ReplicatedStorage.Shared.Rules.LobbyLayoutRules)
local PenWorkoutRules = require(ReplicatedStorage.Shared.Rules.PenWorkoutRules)
local PenWorldRules = require(ReplicatedStorage.Shared.Rules.PenWorldRules)
local SignboardUiRules = require(ReplicatedStorage.Shared.Rules.SignboardUiRules)
local PrefabRegistry = require(script.Parent.Parent.Core.PrefabRegistry)
local TerrainFloorProbe = require(script.Parent.Parent.Core.TerrainFloorProbe)
local SceneryCollider = require(script.Parent.SceneryCollider)

local LobbyWhiteboxAdapter = {}
local LobbyDaylight = require(script.Parent.LobbyDaylight)
local PenAccentVisual = require(ReplicatedStorage.Core.PenAccentVisual)

export type LobbyBoot = {
	folder: Folder,
	maxPlayers: number,
}

local LOBBY_FOLDER_NAME = "WildHunterLobby"
local TEMPLATE_NAME = "PlayerPlotTemplate"
local PORTAL_NAME = "Lobby_DungeonPortal"

local FENCE_MOUNT_NAME = "FenceMount"
local FENCE_ASSEMBLY_NAME = "FenceAssembly"
local DEFAULT_FENCE_PREFAB = "PenFence_Lv1"
local DEFAULT_PLOT_SIDE_LENGTH = 44
local WALL_THICKNESS = 1
local PORTAL_SEGMENTS = 20
local PORTAL_RADIUS = 16

local PLAZA_COLOR = Color3.fromRGB(86, 92, 102)
local NEST_COLOR = Color3.fromRGB(214, 196, 150)
local DUMMY_COLOR = Color3.fromRGB(186, 150, 96)
local PORTAL_COLOR = Color3.fromRGB(88, 196, 255)
local PIT_COLOR = Color3.fromRGB(18, 24, 36)

local FENCE_WALL_STYLE = {
	{ color = Color3.fromRGB(120, 86, 54), material = Enum.Material.Wood },
	{ color = Color3.fromRGB(94, 62, 36), material = Enum.Material.WoodPlanks },
	{ color = Color3.fromRGB(108, 106, 100), material = Enum.Material.Slate },
	{ color = Color3.fromRGB(132, 128, 118), material = Enum.Material.Limestone },
	{ color = Color3.fromRGB(32, 28, 36), material = Enum.Material.Basalt },
	{ color = Color3.fromRGB(92, 100, 110), material = Enum.Material.Metal },
	{ color = Color3.fromRGB(74, 78, 82), material = Enum.Material.DiamondPlate },
	{ color = Color3.fromRGB(36, 28, 40), material = Enum.Material.Slate },
	{ color = Color3.fromRGB(28, 32, 40), material = Enum.Material.Metal },
	{ color = Color3.fromRGB(24, 22, 30), material = Enum.Material.Basalt },
}
local FENCE_CRIMSON = Color3.fromRGB(220, 36, 48)
local FENCE_GOLD = Color3.fromRGB(212, 168, 64)
local FENCE_HAZARD = Color3.fromRGB(230, 180, 24)
local FENCE_IRON = Color3.fromRGB(48, 52, 60)
local OPEN_GATE_PILLAR_EXTRA = {
	[1] = 2.0,
	[2] = 2.4,
	[3] = 2.8,
	[4] = 3.2,
	[6] = 2.6,
	[7] = 3.0,
	[9] = 3.5,
}

local DUMMY_VISUAL_NAME = "DummyPrefabVisual"
local DUMMY_PREFAB_ATTRIBUTE = "DummyPrefabName"
local DUMMY_WHITEBOX_PARTS = {
	"Post",
	"HumanoidRootPart",
	"LowerTorso",
	"UpperTorso",
	"Head",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}
local DUMMY_WHITEBOX_ALPHA_ATTRIBUTE = "WhiteboxTransparency"

local plotsBySlot: { [number]: Model } = {}
local fencePrefabsBySlot: { [number]: boolean } = {}
local lobbyFolder: Folder? = nil

type PartSpec = {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	parent: Instance,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	canCollide: boolean?,
}

local function readConst(rows: { { [string]: string } }, key: string): number
	for _, row in rows do
		if row.Key == key then
			local value = tonumber(row.Value)
			if value == nil or value ~= value or value == math.huge or value == -math.huge then
				error("ConstDataSheet value is not finite: " .. key, 2)
			end
			return value
		end
	end
	error("ConstDataSheet missing key: " .. key, 2)
end

local function readConstOptional(rows: { { [string]: string } }, key: string, fallback: number): number
	for _, row in rows do
		if row.Key == key then
			local value = tonumber(row.Value)
			if value ~= nil and value == value and value ~= math.huge and value ~= -math.huge then
				return value
			end
		end
	end
	return fallback
end

local function readConstString(rows: { { [string]: string } }, key: string): string
	for _, row in rows do
		if row.Key == key and type(row.Value) == "string" then
			return row.Value
		end
	end
	return ""
end

local function rgbColor(color: LegoTerrainRules.RgbColor): Color3
	return Color3.fromRGB(color.r, color.g, color.b)
end

local function applyLegoWalkSurface(part: BasePart, _textureId: string)
	part.Anchored = true
	part.CanCollide = true
	part.CanQuery = true
	LegoMaterialUtil.applyBiomeSurface(part, LegoTerrainRules.resolveSurfaceMaterial("Lobby", "Dirt"))
end

local function pinAttachmentToTop(ground: BasePart, name: string)
	local attachment = ground:FindFirstChild(name)
	if attachment ~= nil and attachment:IsA("Attachment") then
		attachment.Position = Vector3.new(attachment.Position.X, ground.Size.Y * 0.5, attachment.Position.Z)
	end
end

local function setPlotFloorVisible(root: Instance, visible: boolean)
	local function apply(part: BasePart)
		part.Transparency = if visible then 0 else 1
		part.CanCollide = visible
		part.CanQuery = visible
		if not visible then
			part.CastShadow = false
		end
	end
	if root:IsA("BasePart") then
		apply(root)
	end
	for _, desc in root:GetDescendants() do
		if desc:IsA("BasePart") then
			apply(desc)
		end
	end
end

local function makePart(spec: PartSpec): Part
	local part = Instance.new("Part")
	part.Name = spec.name
	part.Anchored = true
	part.Size = spec.size
	part.CFrame = spec.cframe
	part.Color = spec.color
	part.Material = spec.material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if spec.shape ~= nil then
		part.Shape = spec.shape
	end
	part.Transparency = spec.transparency or 0
	part.CanCollide = if spec.canCollide == nil then true else spec.canCollide
	part.Parent = spec.parent
	return part
end

local function ensureDummyDirtPad(model: Model, lateral: number, dummyOffset: number, textureId: string)
	local previous = model:FindFirstChild("DummyDirtPad")
	if previous ~= nil then
		previous:Destroy()
	end
	local spec = LegoTerrainRules.getLobbyLegoSpec(0)
	local pad = Instance.new("Model")
	pad.Name = "DummyDirtPad"
	local dirt = rgbColor(spec.colors.dirt)
	local rim = rgbColor(spec.colors.dirtRim)
	-- Pad top sits just above PlotGround (Y = 0) to avoid Z-fighting.
	for _, piece in LegoTerrainRules.computeDummyDirtPadTiles(lateral, -dummyOffset, 0.015) do
		local color = if piece.kind == "Rim" then rim else dirt
		local part = makePart({
			name = piece.name,
			size = Vector3.new(piece.sizeX, piece.sizeY, piece.sizeZ),
			cframe = CFrame.new(piece.centerX, piece.centerY, piece.centerZ),
			color = color,
			material = Enum.Material.SmoothPlastic,
			parent = pad,
			transparency = 0,
		})
		applyLegoWalkSurface(part, textureId)
	end
	pad.Parent = model
end

local function setSignAndFrameTransparency(sign: Instance?, transparency: number)
	if sign == nil then
		return
	end
	if sign:IsA("BasePart") then
		sign.Transparency = transparency
	end
	local frame = sign:FindFirstChild("SignBorderFrame")
	if frame == nil then
		return
	end
	for _, desc in frame:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Transparency = transparency
		end
	end
end

local function setPlotInteractiveVisualsVisible(plot: Model, occupied: boolean)
	local signAlpha = if occupied then 0 else 1
	setSignAndFrameTransparency(plot:FindFirstChild("PenUpgradeSign", true), signAlpha)
	setSignAndFrameTransparency(plot:FindFirstChild("DummyUpgradeSign", true), signAlpha)
	local ring = plot:FindFirstChild("DummyAutoRing", true)
	if ring ~= nil and ring:IsA("BasePart") then
		ring.Transparency = if occupied then 0.72 else 1
	end
end

local function plotIsOccupied(plot: Model): boolean
	local ownerId = plot:GetAttribute("OwnerUserId")
	return type(ownerId) == "number" and ownerId > 0
end

local function recenterTrainingDummy(dummy: Instance, lateral: number, localZ: number)
	local root = dummy:FindFirstChild("HumanoidRootPart", true)
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local delta = Vector3.new(lateral - root.Position.X, 0, localZ - root.Position.Z)
	if math.abs(delta.X) < 1e-6 and math.abs(delta.Z) < 1e-6 then
		return
	end
	for _, desc in dummy:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CFrame = desc.CFrame + delta
		end
	end
end

local function addAttachment(parent: BasePart, name: string, position: Vector3)
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = position
	attachment.Parent = parent
end

local function fenceGateWidth(side: number): number
	return math.clamp(side * 0.28, 4, side * 0.5)
end

local function buildWhiteboxFenceTier(width: number, depth: number, tier: number): Model
	local spec = PenWorldRules.getPenFenceTierSpec(tier)
	local style = FENCE_WALL_STYLE[spec.tier]
	local assembly = Instance.new("Model")
	assembly.Name = FENCE_ASSEMBLY_NAME
	assembly.WorldPivot = CFrame.new()

	local halfX = width / 2
	local halfZ = depth / 2
	local thick = WALL_THICKNESS
	local height = spec.wallHeight
	local gateWidth = fenceGateWidth(width)
	local segment = (width - gateWidth) / 2
	local segmentX = (gateWidth + segment) / 2
	local edgeX = halfX - thick / 2
	local edgeZ = halfZ - thick / 2
	local frontZ = -edgeZ
	local lightsLeft = 4

	local function addFence(
		name: string,
		size: Vector3,
		position: Vector3,
		color: Color3?,
		material: Enum.Material?,
		canCollide: boolean?
	): Part
		local part = makePart({
			name = name,
			size = size,
			cframe = CFrame.new(position),
			color = color or style.color,
			material = material or style.material,
			parent = assembly,
			canCollide = canCollide,
		})
		if canCollide == false then
			part.CanTouch = false
			part.CanQuery = false
			part.CastShadow = false
		end
		return part
	end

	local function addEmitter(parent: BasePart, name: string, rate: number, color: Color3)
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = name
		emitter.Rate = rate
		emitter.Lifetime = NumberRange.new(0.35, 0.9)
		emitter.Speed = NumberRange.new(0.4, 2.4)
		emitter.LightEmission = 0.7
		emitter.Size = NumberSequence.new(0.35)
		emitter.Color = ColorSequence.new(color)
		emitter:SetAttribute("PenFenceVfx", true)
		emitter:SetAttribute("BaseVfxRate", rate)
		emitter.Parent = parent
	end

	local function addPointLight(parent: BasePart, color: Color3, brightness: number, range: number)
		if lightsLeft <= 0 then
			return
		end
		lightsLeft -= 1
		local light = Instance.new("PointLight")
		light.Color = color
		light.Brightness = brightness
		light.Range = range
		light.Shadows = false
		light.Parent = parent
	end

	local function addSpotLight(parent: BasePart, color: Color3)
		if lightsLeft <= 0 then
			return
		end
		lightsLeft -= 1
		local light = Instance.new("SpotLight")
		light.Color = color
		light.Brightness = 2
		light.Range = 28
		light.Angle = 48
		light.Face = Enum.NormalId.Bottom
		light.Shadows = false
		light.Parent = parent
	end

	addFence("FenceBack", Vector3.new(width, height, thick), Vector3.new(0, height / 2, edgeZ))
	addFence("FenceLeft", Vector3.new(thick, height, depth), Vector3.new(-edgeX, height / 2, 0))
	addFence("FenceRight", Vector3.new(thick, height, depth), Vector3.new(edgeX, height / 2, 0))
	addFence("FenceFrontLeft", Vector3.new(segment, height, thick), Vector3.new(-segmentX, height / 2, frontZ))
	addFence("FenceFrontRight", Vector3.new(segment, height, thick), Vector3.new(segmentX, height / 2, frontZ))

	local pillarWidth = if spec.tier >= 9 then 3.4 elseif spec.tier >= 4 then 2.6 else 2.2
	local pillarExtra = if spec.tier >= 10 then 8 elseif spec.tier >= 9 then 6.5 else 1.4
	local pillarHeight = height + pillarExtra
	local cornerX = halfX - pillarWidth / 2 - 0.2
	local cornerZ = halfZ - pillarWidth / 2 - 0.2
	local corners = {
		Vector3.new(-cornerX, 0, -cornerZ),
		Vector3.new(cornerX, 0, -cornerZ),
		Vector3.new(-cornerX, 0, cornerZ),
		Vector3.new(cornerX, 0, cornerZ),
	}
	for _, corner in corners do
		local pillar = addFence(
			"CornerPillar",
			Vector3.new(pillarWidth, pillarHeight, pillarWidth),
			Vector3.new(corner.X, pillarHeight / 2, corner.Z)
		)
		if spec.tier >= 3 then
			addFence(
				"CornerCap",
				Vector3.new(pillarWidth + 0.45, 0.5, pillarWidth + 0.45),
				Vector3.new(corner.X, pillarHeight + 0.25, corner.Z),
				style.color,
				style.material,
				false
			)
		end
		if spec.hasTorches then
			local torch = addFence(
				"CornerTorch",
				Vector3.new(0.45, 0.7, 0.45),
				Vector3.new(corner.X, pillarHeight + 0.85, corner.Z),
				FENCE_IRON,
				Enum.Material.Metal,
				false
			)
			addEmitter(torch, "TorchFlame", 8, Color3.fromRGB(255, 150, 48))
			addPointLight(torch, Color3.fromRGB(255, 170, 70), 1.2, 14)
		end
		if spec.hasNeonTrim then
			addFence(
				"NeonSlit",
				Vector3.new(0.18, pillarHeight * 0.55, 0.18),
				Vector3.new(corner.X, pillarHeight * 0.55, corner.Z + pillarWidth / 2),
				FENCE_CRIMSON,
				Enum.Material.Neon,
				false
			)
		end
		if spec.hasSearchlights then
			local lamp = addFence(
				"Searchlight",
				Vector3.new(1.1, 0.45, 1.1),
				Vector3.new(corner.X, pillarHeight + 0.7, corner.Z),
				FENCE_IRON,
				Enum.Material.Metal,
				false
			)
			addSpotLight(lamp, FENCE_CRIMSON)
			addFence(
				"SearchlightCone",
				Vector3.new(1.6, 3.2, 1.6),
				Vector3.new(corner.X, pillarHeight - 1.2, corner.Z),
				FENCE_CRIMSON,
				Enum.Material.Neon,
				false
			).Transparency =
				0.72
		end
		if spec.hasRuneCrystals and spec.tier >= 11 then
			local center = corner + Vector3.new(0, pillarHeight + 2.1, 0)
			local gold = Color3.fromRGB(235, 190, 75)
			local iron = Color3.fromRGB(32, 36, 48)
			local function disc(name: string, thickness: number, diameter: number, color: Color3)
				local size = Vector3.new(thickness, diameter, diameter)
				local plate = addFence(name, size, center, color, Enum.Material.Metal, false)
				plate.Shape = Enum.PartType.Cylinder
			end
			disc("OlympiaRim", 0.55, 3.2, gold)
			disc("OlympiaPlate", 0.65, 2.86, iron)
			disc("OlympiaHub", 0.75, 0.88, gold)
		elseif spec.hasRuneCrystals then
			local crystal = addFence(
				"RuneCrystal",
				Vector3.new(0.9, 2.4, 0.9),
				Vector3.new(corner.X, pillarHeight + 1.8, corner.Z),
				FENCE_CRIMSON,
				Enum.Material.Neon,
				false
			)
			crystal.Transparency = 0.12
			addEmitter(crystal, "ArcaneSpark", 6, FENCE_CRIMSON)
			if not spec.hasSearchlights then
				addPointLight(crystal, FENCE_CRIMSON, 1.3, 16)
			end
		end
		if spec.tier == 6 then
			local beacon = addFence(
				"Beacon",
				Vector3.new(0.55, 0.55, 0.55),
				Vector3.new(corner.X, pillarHeight + 0.7, corner.Z),
				FENCE_CRIMSON,
				Enum.Material.Neon,
				false
			)
			addPointLight(beacon, FENCE_CRIMSON, 1.1, 12)
		end
		if spec.hasCitadelGoldTrim then
			addFence(
				"GoldBand",
				Vector3.new(pillarWidth + 0.2, 0.28, pillarWidth + 0.2),
				Vector3.new(corner.X, pillarHeight * 0.72, corner.Z),
				FENCE_GOLD,
				Enum.Material.Neon,
				false
			)
		end
		pillar.Name = "CornerPillar"
	end

	if spec.gateStyle == "OpenTop" then
		local extra = OPEN_GATE_PILLAR_EXTRA[spec.tier] or 2.5
		local gateHeight = height + extra
		local gateWidthStuds = if spec.tier >= 7 then 2.2 else 1.6
		local leftX = -(gateWidth / 2 + gateWidthStuds / 2)
		local rightX = gateWidth / 2 + gateWidthStuds / 2
		addFence(
			"GatePillarLeft",
			Vector3.new(gateWidthStuds, gateHeight, gateWidthStuds),
			Vector3.new(leftX, gateHeight / 2, frontZ)
		)
		addFence(
			"GatePillarRight",
			Vector3.new(gateWidthStuds, gateHeight, gateWidthStuds),
			Vector3.new(rightX, gateHeight / 2, frontZ)
		)
		addFence(
			"GateCap",
			Vector3.new(gateWidthStuds + 0.4, 0.4, gateWidthStuds + 0.4),
			Vector3.new(leftX, gateHeight + 0.2, frontZ),
			style.color,
			style.material,
			false
		)
		addFence(
			"GateCap",
			Vector3.new(gateWidthStuds + 0.4, 0.4, gateWidthStuds + 0.4),
			Vector3.new(rightX, gateHeight + 0.2, frontZ),
			style.color,
			style.material,
			false
		)
		if spec.tier == 4 then
			local brazier = addFence(
				"EntryBrazier",
				Vector3.new(1.1, 0.45, 1.1),
				Vector3.new(leftX, gateHeight + 0.7, frontZ),
				FENCE_IRON,
				Enum.Material.Metal,
				false
			)
			addEmitter(brazier, "BrazierFlame", 7, Color3.fromRGB(255, 140, 40))
			addPointLight(brazier, Color3.fromRGB(255, 150, 60), 1.1, 12)
		end
	else
		local jambHeight = 22.5
		local jambWidth = 2.2
		local lintelHeight = 2.5
		addFence(
			"GateJamb",
			Vector3.new(jambWidth, jambHeight, 2.2),
			Vector3.new(-(gateWidth / 2 + jambWidth / 2), jambHeight / 2, frontZ)
		)
		addFence(
			"GateJamb",
			Vector3.new(jambWidth, jambHeight, 2.2),
			Vector3.new(gateWidth / 2 + jambWidth / 2, jambHeight / 2, frontZ)
		)
		local lintel = addFence(
			"FenceLintel",
			Vector3.new(gateWidth + jambWidth * 2, lintelHeight, 2.4),
			Vector3.new(0, PenWorldRules.GATE_MIN_CLEARANCE_STUDS + lintelHeight / 2, frontZ),
			if spec.hasCitadelGoldTrim then FENCE_GOLD else style.color,
			if spec.hasCitadelGoldTrim then Enum.Material.Metal else style.material,
			false
		)
		addFence(
			"ArchCrown",
			Vector3.new(gateWidth + jambWidth, 1.2, 1.6),
			Vector3.new(0, PenWorldRules.GATE_MIN_CLEARANCE_STUDS + lintelHeight + 0.7, frontZ),
			if spec.hasCitadelGoldTrim then FENCE_GOLD else FENCE_CRIMSON,
			Enum.Material.Neon,
			false
		)
		if spec.hasNeonTrim then
			addPointLight(lintel, FENCE_CRIMSON, 1.4, 18)
		end
		if spec.hasRuneCrystals then
			addEmitter(lintel, "PortalAura", 5, FENCE_CRIMSON)
		end
		if spec.hasCitadelGoldTrim then
			addEmitter(lintel, "GoldSpark", 8, FENCE_GOLD)
		end
	end

	if spec.tier <= 2 then
		for _, y in { height * 0.35, height * 0.72 } do
			addFence(
				"TimberRail",
				Vector3.new(width, 0.32, thick + 0.25),
				Vector3.new(0, y, edgeZ),
				style.color,
				Enum.Material.Wood,
				false
			)
			addFence(
				"TimberRail",
				Vector3.new(thick + 0.25, 0.32, depth),
				Vector3.new(-edgeX, y, 0),
				style.color,
				Enum.Material.Wood,
				false
			)
			addFence(
				"TimberRail",
				Vector3.new(thick + 0.25, 0.32, depth),
				Vector3.new(edgeX, y, 0),
				style.color,
				Enum.Material.Wood,
				false
			)
		end
	end
	if spec.tier == 2 then
		addFence(
			"CrossBrace",
			Vector3.new(0.35, height * 0.7, thick + 0.2),
			Vector3.new(-width * 0.22, height * 0.5, edgeZ),
			style.color,
			Enum.Material.Wood,
			false
		)
		addFence(
			"CrossBrace",
			Vector3.new(0.35, height * 0.7, thick + 0.2),
			Vector3.new(width * 0.22, height * 0.5, edgeZ),
			style.color,
			Enum.Material.Wood,
			false
		)
	end
	if spec.tier == 3 then
		addFence(
			"StoneCurb",
			Vector3.new(width, 1.1, thick + 0.4),
			Vector3.new(0, 0.55, edgeZ),
			style.color,
			Enum.Material.Slate,
			false
		)
		addFence(
			"IronRail",
			Vector3.new(width - pillarWidth, 0.18, 0.18),
			Vector3.new(0, height * 0.82, edgeZ),
			FENCE_IRON,
			Enum.Material.Metal,
			false
		)
	end
	if spec.tier == 4 then
		local merlonSpan = math.max(4, math.floor(width / 8))
		for index = 0, merlonSpan do
			local x = -width / 2 + (index / merlonSpan) * width
			addFence(
				"Crenel",
				Vector3.new(1.4, 0.9, thick + 0.2),
				Vector3.new(x, height + 0.45, edgeZ),
				style.color,
				style.material,
				false
			)
		end
	end
	if spec.hasElectricFence then
		local wire = addFence(
			"ElectricWire",
			Vector3.new(width - pillarWidth, 0.16, 0.16),
			Vector3.new(0, height + 0.35, edgeZ),
			FENCE_CRIMSON,
			Enum.Material.Neon,
			false
		)
		addEmitter(wire, "ElectricSpark", 10, FENCE_CRIMSON)
		addFence(
			"ElectricWire",
			Vector3.new(0.16, 0.16, depth - pillarWidth),
			Vector3.new(-edgeX, height + 0.35, 0),
			FENCE_CRIMSON,
			Enum.Material.Neon,
			false
		)
	end
	if spec.tier == 7 then
		addFence(
			"HazardTrim",
			Vector3.new(width, 0.35, thick + 0.15),
			Vector3.new(0, 1.2, edgeZ),
			FENCE_HAZARD,
			Enum.Material.Neon,
			false
		)
	end
	if spec.hasHologramBarrier then
		local panelHeight = 2.4
		local panelY = height - panelHeight / 2 - 0.3
		local hologram = addFence(
			"HologramBarrier",
			Vector3.new(width - pillarWidth * 2, panelHeight, 0.2),
			Vector3.new(0, panelY, edgeZ),
			if spec.hasCitadelGoldTrim then FENCE_GOLD else FENCE_CRIMSON,
			Enum.Material.Neon,
			false
		)
		hologram.Transparency = 0.55
		addFence(
			"HologramBarrier",
			Vector3.new(0.2, panelHeight, depth - pillarWidth * 2),
			Vector3.new(-edgeX, panelY, 0),
			if spec.hasCitadelGoldTrim then FENCE_GOLD else FENCE_CRIMSON,
			Enum.Material.Neon,
			false
		).Transparency =
			0.55
		addFence(
			"HologramBarrier",
			Vector3.new(0.2, panelHeight, depth - pillarWidth * 2),
			Vector3.new(edgeX, panelY, 0),
			if spec.hasCitadelGoldTrim then FENCE_GOLD else FENCE_CRIMSON,
			Enum.Material.Neon,
			false
		).Transparency =
			0.55
	end
	if spec.tier == 8 then
		addFence(
			"RuneStrip",
			Vector3.new(width - pillarWidth, 0.22, 0.12),
			Vector3.new(0, height * 0.62, edgeZ),
			FENCE_CRIMSON,
			Enum.Material.Neon,
			false
		)
	end
	if spec.tier == 9 then
		addFence(
			"NeonAccent",
			Vector3.new(width - pillarWidth, 0.16, 0.12),
			Vector3.new(0, height * 0.84, edgeZ),
			FENCE_CRIMSON,
			Enum.Material.Neon,
			false
		)
	end

	return assembly
end

local function addLocalizedBillboard(
	parent: BasePart,
	name: string,
	key: string,
	studsOffset: Vector3,
	studSize: UDim2?
)
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = studSize or UDim2.fromScale(7.5, 1.8)
	gui.StudsOffset = studsOffset
	gui.MaxDistance = 120
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 248, 230)
	label.TextStrokeTransparency = 0.4
	label.Text = Localization.getText(key)
	label:SetAttribute("LocKey", key)
	label.Parent = gui

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 36
	constraint.Parent = label

	gui.Parent = parent
end

local function buildTrainingDummy(model: Model, dummyOffset: number, lateral: number)
	local dummy = Instance.new("Model")
	dummy.Name = "TrainingDummy"
	local origin = CFrame.new(lateral, 3, -dummyOffset)

	local root = makePart({
		name = "HumanoidRootPart",
		size = Vector3.new(2, 2, 1),
		cframe = origin,
		color = DUMMY_COLOR,
		parent = dummy,
		transparency = 1,
		canCollide = false,
	})
	dummy.PrimaryPart = root
	addAttachment(root, "DummyAnchor", Vector3.new(0, 0, 0))
	addAttachment(root, "DummyUpgradeAnchor", Vector3.new(0, 5.4, 0))

	makePart({
		name = "Post",
		size = Vector3.new(1.6, 0.45, 1.6),
		cframe = CFrame.new(lateral, 0.225, -dummyOffset),
		color = DUMMY_COLOR,
		material = Enum.Material.Wood,
		parent = dummy,
		canCollide = false,
	})

	local parts: { [string]: BasePart } = {
		HumanoidRootPart = root,
	}
	local function addLimb(name: string, size: Vector3, offset: Vector3, shape: Enum.PartType?)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = origin * CFrame.new(offset)
		part.Color = DUMMY_COLOR
		part.Material = Enum.Material.Wood
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Anchored = true
		part.CanCollide = false
		part.Massless = true
		if shape ~= nil then
			part.Shape = shape
		end
		part.Parent = dummy
		parts[name] = part
	end

	addLimb("LowerTorso", Vector3.new(1.6, 0.7, 0.9), Vector3.new(0, -0.15, 0), nil)
	addLimb("UpperTorso", Vector3.new(1.8, 1.15, 1), Vector3.new(0, 0.8, 0), nil)
	addLimb("Head", Vector3.new(1.3, 1.3, 1.3), Vector3.new(0, 1.9, 0), Enum.PartType.Ball)
	addLimb("LeftUpperArm", Vector3.new(0.55, 1.05, 0.55), Vector3.new(-1.15, 0.9, 0), nil)
	addLimb("LeftLowerArm", Vector3.new(0.5, 0.95, 0.5), Vector3.new(-1.15, -0.1, 0), nil)
	addLimb("LeftHand", Vector3.new(0.45, 0.35, 0.55), Vector3.new(-1.15, -0.72, 0), nil)
	addLimb("RightUpperArm", Vector3.new(0.55, 1.05, 0.55), Vector3.new(1.15, 0.9, 0), nil)
	addLimb("RightLowerArm", Vector3.new(0.5, 0.95, 0.5), Vector3.new(1.15, -0.1, 0), nil)
	addLimb("RightHand", Vector3.new(0.45, 0.35, 0.55), Vector3.new(1.15, -0.72, 0), nil)
	addLimb("LeftUpperLeg", Vector3.new(0.6, 1.15, 0.6), Vector3.new(-0.42, -1.05, 0), nil)
	addLimb("LeftLowerLeg", Vector3.new(0.55, 1.05, 0.55), Vector3.new(-0.42, -2.1, 0), nil)
	addLimb("LeftFoot", Vector3.new(0.55, 0.3, 0.9), Vector3.new(-0.42, -2.72, -0.12), nil)
	addLimb("RightUpperLeg", Vector3.new(0.6, 1.15, 0.6), Vector3.new(0.42, -1.05, 0), nil)
	addLimb("RightLowerLeg", Vector3.new(0.55, 1.05, 0.55), Vector3.new(0.42, -2.1, 0), nil)
	addLimb("RightFoot", Vector3.new(0.55, 0.3, 0.9), Vector3.new(0.42, -2.72, -0.12), nil)

	local function bindMotor(name: string, part0Name: string, part1Name: string)
		local part0 = parts[part0Name]
		local part1 = parts[part1Name]
		local joint = Instance.new("Motor6D")
		joint.Name = name
		joint.Part0 = part0
		joint.Part1 = part1
		joint.C0 = part0.CFrame:ToObjectSpace(part1.CFrame)
		joint.C1 = CFrame.identity
		joint.Parent = part0
	end

	bindMotor("Root", "HumanoidRootPart", "LowerTorso")
	bindMotor("Waist", "LowerTorso", "UpperTorso")
	bindMotor("Neck", "UpperTorso", "Head")
	bindMotor("LeftShoulder", "UpperTorso", "LeftUpperArm")
	bindMotor("LeftElbow", "LeftUpperArm", "LeftLowerArm")
	bindMotor("LeftWrist", "LeftLowerArm", "LeftHand")
	bindMotor("RightShoulder", "UpperTorso", "RightUpperArm")
	bindMotor("RightElbow", "RightUpperArm", "RightLowerArm")
	bindMotor("RightWrist", "RightLowerArm", "RightHand")
	bindMotor("LeftHip", "LowerTorso", "LeftUpperLeg")
	bindMotor("LeftKnee", "LeftUpperLeg", "LeftLowerLeg")
	bindMotor("LeftAnkle", "LeftLowerLeg", "LeftFoot")
	bindMotor("RightHip", "LowerTorso", "RightUpperLeg")
	bindMotor("RightKnee", "RightUpperLeg", "RightLowerLeg")
	bindMotor("RightAnkle", "RightLowerLeg", "RightFoot")

	for name, part in parts do
		if name ~= "HumanoidRootPart" then
			part.Anchored = false
		end
	end

	local animController = Instance.new("AnimationController")
	animController.Name = "AnimationController"
	animController.Parent = dummy
	local animator = Instance.new("Animator")
	animator.Parent = animController

	dummy.Parent = model
end

local function buildWhiteboxTemplate(
	config: LobbyLayoutRules.LobbyLayoutConfig,
	eggOffsets: { LobbyLayoutRules.Vec2 },
	autoRadius: number,
	avatarHeightY: number,
	dummySignHeightY: number,
	studTextureId: string
): Model
	local model = Instance.new("Model")
	local side = config.plotSideLength
	local depth = if config.plotDepth ~= nil then config.plotDepth else side
	local lateral = if config.dummyLateralOffset ~= nil then config.dummyLateralOffset else 0
	local halfX = side / 2
	local halfZ = depth / 2
	local thick = WALL_THICKNESS
	local gateWidth = fenceGateWidth(side)
	local frontZ = -halfZ + thick / 2
	local plate = LegoTerrainRules.computePlateElevation(0, true)
	local topLocal = plate.thickness * 0.5

	local ground = makePart({
		name = "PlotGround",
		size = Vector3.new(side, plate.thickness, depth),
		cframe = CFrame.new(0, plate.centerY, 0),
		color = rgbColor(LegoTerrainRules.getLobbyLegoSpec(0).colors.dirt),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})
	applyLegoWalkSurface(ground, studTextureId)
	model.PrimaryPart = ground
	ground.PivotOffset = CFrame.new(0, topLocal, 0)
	model:SetAttribute("PlotSideLength", side)
	model:SetAttribute("PlotDepth", depth)
	model:SetAttribute("DummyLateralOffset", lateral)
	model:SetAttribute("PenLevel", 1)
	model:SetAttribute("DummyLevel", 1)
	model:SetAttribute("PenVisualTier", 1)
	model:SetAttribute("PenPrefabName", DEFAULT_FENCE_PREFAB)
	addAttachment(ground, FENCE_MOUNT_NAME, Vector3.new(0, topLocal, 0))
	buildWhiteboxFenceTier(side, depth, 1).Parent = model
	addAttachment(ground, "PenBoundsMin", Vector3.new(-halfX, topLocal, -halfZ))
	addAttachment(ground, "PenBoundsMax", Vector3.new(halfX, topLocal, halfZ))
	addAttachment(ground, "DummyAnchor", Vector3.new(lateral, topLocal, -config.dummyOffset))
	ensureDummyDirtPad(model, lateral, config.dummyOffset, studTextureId)

	-- Owner profile floats over the front quarter of the gym. OwnerSign is not created.
	local avatarLocal = LobbyLayoutRules.computeOwnerAvatarAnchor(depth, avatarHeightY)
	local avatarAnchor = Instance.new("Attachment")
	avatarAnchor.Name = "OwnerAvatarAnchor"
	avatarAnchor.Position = Vector3.new(avatarLocal.x, avatarLocal.y, avatarLocal.z)
	avatarAnchor.Parent = ground

	local avatarBillboard = Instance.new("BillboardGui")
	avatarBillboard.Name = "OwnerAvatarBillboard"
	avatarBillboard.Size = UDim2.fromScale(8.5, 10.5)
	avatarBillboard.MaxDistance = 260
	avatarBillboard.LightInfluence = 0
	avatarBillboard.AlwaysOnTop = false
	avatarBillboard.Enabled = false
	avatarBillboard.Parent = avatarAnchor

	local avatarCircle = Instance.new("Frame")
	avatarCircle.Name = "AvatarCircle"
	avatarCircle.AnchorPoint = Vector2.new(0.5, 0)
	avatarCircle.Position = UDim2.fromScale(0.5, 0)
	avatarCircle.Size = UDim2.fromScale(0.76, 0.76)
	avatarCircle.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	avatarCircle.BorderSizePixel = 0
	avatarCircle.Parent = avatarBillboard

	local avatarAspect = Instance.new("UIAspectRatioConstraint")
	avatarAspect.AspectRatio = 1
	avatarAspect.Parent = avatarCircle

	local avatarCorner = Instance.new("UICorner")
	avatarCorner.CornerRadius = UDim.new(0.5, 0)
	avatarCorner.Parent = avatarCircle

	local avatarStroke = Instance.new("UIStroke")
	avatarStroke.Color = Color3.fromRGB(248, 250, 252)
	avatarStroke.Thickness = 3
	avatarStroke.Parent = avatarCircle

	local avatarImage = Instance.new("ImageLabel")
	avatarImage.Name = "AvatarImage"
	avatarImage.AnchorPoint = Vector2.new(0.5, 0.5)
	avatarImage.Position = UDim2.fromScale(0.5, 0.5)
	avatarImage.Size = UDim2.fromScale(0.92, 0.92)
	avatarImage.BackgroundTransparency = 1
	avatarImage.ScaleType = Enum.ScaleType.Fit
	avatarImage.Image = ""
	avatarImage.Parent = avatarCircle

	local imageCorner = Instance.new("UICorner")
	imageCorner.CornerRadius = UDim.new(0.5, 0)
	imageCorner.Parent = avatarImage

	local ownerName = Instance.new("TextLabel")
	ownerName.Name = "OwnerName"
	ownerName.AnchorPoint = Vector2.new(0.5, 1)
	ownerName.Position = UDim2.fromScale(0.5, 1)
	ownerName.Size = UDim2.fromScale(1, 0.22)
	ownerName.BackgroundTransparency = 1
	ownerName.Font = Enum.Font.GothamBlack
	ownerName.TextColor3 = Color3.fromRGB(248, 250, 252)
	ownerName.TextStrokeColor3 = Color3.fromRGB(9, 13, 22)
	ownerName.TextStrokeTransparency = 0
	ownerName.TextScaled = true
	ownerName.AutoLocalize = false
	ownerName.Text = ""
	ownerName.Parent = avatarBillboard

	local nameConstraint = Instance.new("UITextSizeConstraint")
	nameConstraint.MaxTextSize = 36
	nameConstraint.Parent = ownerName

	-- PenUpgradeSign (in front of FenceFrontLeft; kept outside the swappable fence).
	local penSign = makePart({
		name = "PenUpgradeSign",
		size = Vector3.new(6.8, 4.2, 0.5),
		cframe = CFrame.new(-(gateWidth / 2 + 4.2), 3.2, frontZ - thick / 2 - 0.35),
		color = Color3.fromRGB(20, 27, 45),
		material = Enum.Material.SmoothPlastic,
		parent = model,
		canCollide = false,
	})
	addAttachment(penSign, "PenUpgradeSign", Vector3.new(0, 0, 0))

	-- DummyAutoRing stays centered on the shifted Training Dummy.
	-- Thickness is the cylinder's local X; a 90° Z roll lays that axis on world Y.
	makePart({
		name = "DummyAutoRing",
		-- Spans Y = 0.035..0.075, between DummyDirtPad (0.015) and the dummy base (0.085).
		size = Vector3.new(0.04, autoRadius * 2, autoRadius * 2),
		cframe = CFrame.new(lateral, 0.055, -config.dummyOffset) * CFrame.Angles(0, 0, math.rad(90)),
		color = Color3.fromRGB(6, 182, 212),
		material = Enum.Material.Neon,
		parent = model,
		shape = Enum.PartType.Cylinder,
		transparency = 0.72,
		canCollide = false,
	})

	for index, offset in eggOffsets do
		local pad = makePart({
			name = "EggSlot_" .. tostring(index),
			size = Vector3.new(4, 0.35, 4),
			cframe = CFrame.new(offset.x, 0.175, offset.z),
			color = NEST_COLOR,
			material = Enum.Material.Fabric,
			parent = model,
			canCollide = false,
		})
		addAttachment(pad, "EggSlot_" .. tostring(index), Vector3.new(0, 0.2, 0))
	end

	buildTrainingDummy(model, config.dummyOffset, lateral)

	-- Rectangular board above the dummy head. A 4-stud board centered at 12.5 bottoms at Y=10.5.
	local dummySign = makePart({
		name = "DummyUpgradeSign",
		size = Vector3.new(6.8, 4, 0.45),
		cframe = CFrame.new(lateral, dummySignHeightY, -config.dummyOffset),
		color = Color3.fromRGB(20, 27, 45),
		material = Enum.Material.SmoothPlastic,
		parent = model,
		canCollide = false,
	})
	addAttachment(dummySign, "DummyUpgradeSign", Vector3.new(0, 0, 0))

	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

local function buildPlaza(folder: Folder, config: LobbyLayoutRules.LobbyLayoutConfig, hasLegoMap: boolean)
	local groundY = config.groundY or 0
	if hasLegoMap then
		local half = EnvironmentRules.DEFAULT_WORLD_SIZE * 0.5
		local thick = 4
		local height = 28
		local wallY = groundY + height * 0.5
		local span = EnvironmentRules.DEFAULT_WORLD_SIZE + thick * 2
		local walls = {
			{
				name = "LobbyWallNorth",
				size = Vector3.new(span, height, thick),
				cframe = CFrame.new(0, wallY, -half - thick * 0.5),
			},
			{
				name = "LobbyWallSouth",
				size = Vector3.new(span, height, thick),
				cframe = CFrame.new(0, wallY, half + thick * 0.5),
			},
			{
				name = "LobbyWallEast",
				size = Vector3.new(thick, height, EnvironmentRules.DEFAULT_WORLD_SIZE),
				cframe = CFrame.new(half + thick * 0.5, wallY, 0),
			},
			{
				name = "LobbyWallWest",
				size = Vector3.new(thick, height, EnvironmentRules.DEFAULT_WORLD_SIZE),
				cframe = CFrame.new(-half - thick * 0.5, wallY, 0),
			},
		}
		for _, spec in walls do
			local wall = makePart({
				name = spec.name,
				size = spec.size,
				cframe = spec.cframe,
				color = PLAZA_COLOR,
				parent = folder,
				transparency = 1,
				canCollide = true,
			})
			wall.CanQuery = false
			wall.CanTouch = false
			wall.CastShadow = false
		end
		return
	end

	-- Reach the outer plot edge so a blank baseplate has no floor gap around the plaza.
	local radius = config.plotCenterDist + (config.plotDepth or config.plotSideLength) / 2
	local layers = EnvironmentRules.LOBBY_FLOOR_LAYERS
	makePart({
		name = "Lobby_Plaza",
		size = Vector3.new(layers.plazaThickness, radius * 2, radius * 2),
		cframe = CFrame.new(
			0,
			EnvironmentRules.computeSlabCenterY(groundY, layers.plazaTopOffset, layers.plazaThickness),
			0
		) * CFrame.Angles(0, 0, math.rad(90)),
		color = PLAZA_COLOR,
		material = Enum.Material.Slate,
		shape = Enum.PartType.Cylinder,
		parent = folder,
	})
end

local function buildPortal(folder: Folder, groundY: number, legoMap: boolean)
	local portal = Instance.new("Model")
	portal.Name = PORTAL_NAME
	local prefabs = ServerStorage:FindFirstChild("Prefabs")
	local env = prefabs and prefabs:FindFirstChild("Environment")
	local fountain = env and env:FindFirstChild("Env_Lobby_BluePortalFountain")
	local template = if fountain and fountain:IsA("Model")
		then fountain
		else env and env:FindFirstChild("Env_PortalAltar")
	local hasAltar = template ~= nil and template:IsA("Model")
	if template and template:IsA("Model") then
		local altar = template:Clone()
		altar:PivotTo(CFrame.new(0, groundY, 0))
		LobbyDaylight.fountain(altar)
		local cf = altar:GetPivot()
		local _, yaw = cf:ToOrientation()
		SceneryCollider.attach(altar, template.Name, {
			x = cf.X,
			y = cf.Y,
			z = cf.Z,
			yaw = yaw,
			scale = 1,
		})
		altar.Parent = portal
	end

	-- Garden paths and colliders live on the authored map. Replace only
	-- its preview, even when the runtime portal needs the bare ring fallback.
	if legoMap then
		local map = Workspace:FindFirstChild("WildHunterLobbyMap")
		local preview = map and map:FindFirstChild("PortalPreview")
		if preview and preview:IsA("Model") then
			preview:Destroy()
		end
	end
	local previous = folder:FindFirstChild(PORTAL_NAME)
	if previous and previous:IsA("Model") then
		previous:Destroy()
	end

	-- Thickness stays 0.08. The bottom is held 0.08 above the accent walk plane so the dark disc
	-- does not share a face with CenterPlaza (the same lip grass uses under every accent plate).
	local pitThickness = if legoMap then 0.08 else 0.35
	local pitCenterY = if legoMap then groundY + 0.08 + 0.04 else groundY + 0.2
	local pit = makePart({
		name = "PortalPit",
		size = Vector3.new(pitThickness, PORTAL_RADIUS * 2, PORTAL_RADIUS * 2),
		cframe = CFrame.new(0, pitCenterY, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PIT_COLOR,
		material = Enum.Material.Slate,
		shape = Enum.PartType.Cylinder,
		parent = portal,
		canCollide = false,
	})

	local chord = 2 * PORTAL_RADIUS * math.sin(math.pi / PORTAL_SEGMENTS)
	for index = 1, PORTAL_SEGMENTS do
		local angle = (index - 1) * (2 * math.pi / PORTAL_SEGMENTS)
		local radius = if hasAltar then PORTAL_RADIUS - 1.3 else PORTAL_RADIUS
		local position =
			Vector3.new(math.cos(angle) * radius, groundY + (if hasAltar then 0.22 else 1.2), math.sin(angle) * radius)
		makePart({
			name = "RingSegment",
			size = if hasAltar then Vector3.new(chord, 0.12, 0.5) else Vector3.new(chord * 1.08, 2.2, 1.8),
			cframe = CFrame.lookAt(position, Vector3.new(0, position.Y, 0)),
			color = if hasAltar then Color3.fromRGB(193, 149, 81) else PORTAL_COLOR,
			material = if hasAltar then Enum.Material.Metal else Enum.Material.Neon,
			parent = portal,
			canCollide = false,
		})
	end

	if not hasAltar then
		local light = Instance.new("PointLight")
		light.Color = PORTAL_COLOR
		light.Range = 28
		light.Brightness = 2
		light.Parent = pit
	end
	addLocalizedBillboard(
		pit,
		"PortalName",
		LocalizationKeys.Lobby_DungeonPortal_Name,
		Vector3.new(0, 12, 0),
		UDim2.fromScale(12, 2.6)
	)

	portal.Parent = folder
end

local function ensureFolder(parent: Instance, name: string): Instance
	local existing = parent:FindFirstChild(name)
	if existing == nil then
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = parent
		return folder
	end
	return existing
end

local function ensureLobbyFolder(): Folder
	local existing = Workspace:FindFirstChild(LOBBY_FOLDER_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		existing:ClearAllChildren()
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = LOBBY_FOLDER_NAME
	folder.Parent = Workspace
	return folder
end

local function getFenceMountFrame(plot: Model): CFrame
	local ground = plot:FindFirstChild("PlotGround")
	if ground ~= nil and ground:IsA("BasePart") then
		local mount = ground:FindFirstChild(FENCE_MOUNT_NAME)
		if mount ~= nil and mount:IsA("Attachment") then
			return mount.WorldCFrame
		end
		return ground.CFrame * CFrame.new(0, ground.Size.Y / 2, 0)
	end
	return plot:GetPivot()
end

local function resolve3DMaterial(name: SignboardUiRules.SignboardFrame3DMaterial): Enum.Material
	if name == "Wood" then
		return Enum.Material.Wood
	elseif name == "Metal" then
		return Enum.Material.Metal
	elseif name == "Neon" then
		return Enum.Material.Neon
	end
	return Enum.Material.SmoothPlastic
end

local function applySignboard3DFrame(plot: Model, signName: string, level: number)
	local sign = plot:FindFirstChild(signName, true)
	if sign == nil or not sign:IsA("BasePart") then
		return
	end
	local style = SignboardUiRules.resolveBorderStyle(level, false)
	local color = Color3.fromRGB(style.frame3DColor.r, style.frame3DColor.g, style.frame3DColor.b)
	local material = resolve3DMaterial(style.frame3DMaterial)
	if material == Enum.Material.Neon then
		color = color:Lerp(Color3.new(), 0.45)
	end
	local borderThick = 0.16 + (style.tier - 1) * 0.022
	local depth = sign.Size.Z + 0.12
	local halfW = sign.Size.X * 0.5
	local halfH = sign.Size.Y * 0.5

	local frameFolder = sign:FindFirstChild("SignBorderFrame")
	if frameFolder == nil or not frameFolder:IsA("Folder") then
		if frameFolder ~= nil then
			frameFolder:Destroy()
		end
		local folder = Instance.new("Folder")
		folder.Name = "SignBorderFrame"
		folder.Parent = sign
		frameFolder = folder
	end
	local folder = frameFolder :: Folder

	local edges = {
		{
			name = "Top",
			size = Vector3.new(sign.Size.X + borderThick * 2, borderThick, depth),
			offset = CFrame.new(0, halfH + borderThick * 0.5, 0),
		},
		{
			name = "Bottom",
			size = Vector3.new(sign.Size.X + borderThick * 2, borderThick, depth),
			offset = CFrame.new(0, -(halfH + borderThick * 0.5), 0),
		},
		{
			name = "Left",
			size = Vector3.new(borderThick, sign.Size.Y, depth),
			offset = CFrame.new(-(halfW + borderThick * 0.5), 0, 0),
		},
		{
			name = "Right",
			size = Vector3.new(borderThick, sign.Size.Y, depth),
			offset = CFrame.new(halfW + borderThick * 0.5, 0, 0),
		},
	}

	for _, edge in edges do
		local existing = folder:FindFirstChild(edge.name)
		local strip: Part
		if existing ~= nil and existing:IsA("Part") then
			strip = existing
		else
			strip = Instance.new("Part")
			strip.Name = edge.name
			strip.Anchored = true
			strip.CanCollide = false
			strip.CanTouch = false
			strip.CanQuery = false
			strip.CastShadow = false
			strip.TopSurface = Enum.SurfaceType.Smooth
			strip.BottomSurface = Enum.SurfaceType.Smooth
			strip.Parent = folder
		end
		strip.Size = edge.size
		strip.CFrame = sign.CFrame * edge.offset
		strip.Color = color
		strip.Material = material
	end

	-- Corner jewel caps for Lv.4+ signboards.
	local cornerSize = borderThick * 1.45
	local corners = {
		{ name = "CornerTL", x = -(halfW + borderThick * 0.5), y = halfH + borderThick * 0.5 },
		{ name = "CornerTR", x = halfW + borderThick * 0.5, y = halfH + borderThick * 0.5 },
		{ name = "CornerBL", x = -(halfW + borderThick * 0.5), y = -(halfH + borderThick * 0.5) },
		{ name = "CornerBR", x = halfW + borderThick * 0.5, y = -(halfH + borderThick * 0.5) },
	}
	local accentColor = Color3.fromRGB(style.innerColor.r, style.innerColor.g, style.innerColor.b)
	for _, corner in corners do
		local existing = folder:FindFirstChild(corner.name)
		if style.hasCornerAccents then
			local cap: Part
			if existing ~= nil and existing:IsA("Part") then
				cap = existing
			else
				cap = Instance.new("Part")
				cap.Name = corner.name
				cap.Anchored = true
				cap.CanCollide = false
				cap.CanTouch = false
				cap.CanQuery = false
				cap.CastShadow = false
				cap.Parent = folder
			end
			cap.Size = Vector3.new(cornerSize, cornerSize, depth + 0.08)
			cap.CFrame = sign.CFrame * CFrame.new(corner.x, corner.y, 0)
			cap.Color = if style.tier >= 5 then accentColor:Lerp(Color3.new(), 0.45) else accentColor
			cap.Material = if style.tier >= 5 then Enum.Material.Neon else Enum.Material.Metal
		elseif existing ~= nil then
			existing:Destroy()
		end
	end
	setPlotInteractiveVisualsVisible(plot, plotIsOccupied(plot))
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function lookupPenSlots(penLevel: number): number
	for _, row in TableData.rows("FacilityUpgradeDataSheet") do
		if row.FacilityType == "Pen" and tonumber(row.Level) == penLevel then
			local slots = tonumber(row.PenSlots)
			if slots ~= nil and isFiniteNumber(slots) then
				return slots
			end
		end
	end
	return 4
end

local function resolvePenSlots(penLevel: number, penSlots: number?): number
	if isFiniteNumber(penSlots) and (penSlots :: number) >= 0 then
		return penSlots :: number
	end
	return lookupPenSlots(penLevel)
end

local function resolveAvailablePenPrefab(penLevel: number, explicitPrefabName: string?): (string, number)
	local available: { [string]: boolean } = {}
	local anyAvailable = false
	for tier = 1, PenWorldRules.MAX_AUTHORED_VISUAL_TIER do
		local candidate = "PenFence_Lv" .. tostring(tier)
		if PrefabRegistry.has(candidate) then
			available[candidate] = true
			anyAvailable = true
		end
	end
	if type(explicitPrefabName) == "string" and explicitPrefabName ~= "" and PrefabRegistry.has(explicitPrefabName) then
		available[explicitPrefabName] = true
		anyAvailable = true
	end
	local visual = PenWorldRules.resolvePenTier(penLevel, explicitPrefabName)
	if not anyAvailable then
		return visual.prefabName, visual.tier
	end
	local resolvedName = PenWorldRules.resolvePenTierWithFallback(penLevel, explicitPrefabName, available)
	local suffix = string.match(resolvedName, "_Lv(%d+)$")
	local resolvedTier = if suffix ~= nil
		then math.clamp(tonumber(suffix) or visual.tier, 1, PenWorldRules.MAX_AUTHORED_VISUAL_TIER)
		else visual.tier
	return resolvedName, resolvedTier
end

local function resolveAvailableDummyPrefab(dummyLevel: number): string
	local visualTier = math.clamp(math.floor(math.max(1, dummyLevel)), 1, PenWorldRules.MAX_DUMMY_VISUAL_TIER)
	local directCandidates = {
		"Dummy_Lv" .. tostring(visualTier),
		"TrainingDummy_Lv" .. tostring(visualTier),
	}
	for _, candidate in directCandidates do
		if PrefabRegistry.has(candidate) then
			return candidate
		end
	end
	-- Fallback down from visualTier (e.g. 16..30 -> 15) across both Dummy_LvN and TrainingDummy_LvN naming.
	for fallbackTier = visualTier, 1, -1 do
		local dummyName = "Dummy_Lv" .. tostring(fallbackTier)
		if PrefabRegistry.has(dummyName) then
			return dummyName
		end
		local legacyName = "TrainingDummy_Lv" .. tostring(fallbackTier)
		if PrefabRegistry.has(legacyName) then
			return legacyName
		end
	end
	return ""
end

function LobbyWhiteboxAdapter.setPlotPenTier(
	slotIndex: number,
	penLevel: number,
	explicitPrefabName: string?,
	penSlots: number?
)
	local plot = plotsBySlot[slotIndex]
	if plot == nil then
		return
	end

	local slots = resolvePenSlots(penLevel, penSlots)
	plot:SetAttribute("PenSlots", math.floor(slots))

	local resolvedPrefabName, resolvedTier = resolveAvailablePenPrefab(penLevel, explicitPrefabName)
	local whiteboxTier = math.clamp(resolvedTier, 1, PenWorldRules.MAX_PEN_VISUAL_TIER)
	local current = plot:FindFirstChild(FENCE_ASSEMBLY_NAME)
	local currentTier = plot:GetAttribute("PenVisualTier")
	local hasPrefab = PrefabRegistry.has(resolvedPrefabName)
	if
		current ~= nil
		and current:IsA("Model")
		and plot:GetAttribute("PenPrefabName") == resolvedPrefabName
		and (fencePrefabsBySlot[slotIndex] == true) == hasPrefab
		and (hasPrefab or currentTier == whiteboxTier)
	then
		plot:SetAttribute("PenLevel", penLevel)
		if currentTier ~= resolvedTier then
			plot:SetAttribute("PenVisualTier", resolvedTier)
		end
		applySignboard3DFrame(plot, "PenUpgradeSign", penLevel)
		return
	end

	local assembly = PrefabRegistry.clone(resolvedPrefabName, "PenFence", { anchored = true })
	local usedPrefab = assembly ~= nil
	if assembly ~= nil then
		assembly.Name = FENCE_ASSEMBLY_NAME
		PenAccentVisual.gate(assembly, resolvedTier)
		-- Fit a fresh tier clone. Preserve doorway, towers and end cap detail.
		local authored = assembly:FindFirstChild("FenceLeft", true)
		local depth = plot:GetAttribute("PlotDepth")
		if authored and authored:IsA("BasePart") and type(depth) == "number" then
			local delta = depth - authored.Size.Z
			local frame = assembly:GetPivot()
			for _, piece in assembly:GetDescendants() do
				if piece:IsA("BasePart") and piece ~= assembly.PrimaryPart then
					local cf = frame:ToObjectSpace(piece.CFrame)
					if piece.Size.Z > 75 and math.abs(cf.LookVector.Z) > 0.99 then
						piece.Size += Vector3.new(0, 0, delta)
					else
						piece.CFrame = frame * (cf + Vector3.new(0, 0, math.clamp(cf.Z / 40, -1, 1) * delta / 2))
					end
				end
			end
		end
		if assembly.PrimaryPart == nil then
			warn(resolvedPrefabName .. " has no PrimaryPart; using the model pivot for FenceMount")
		end
	else
		local side = plot:GetAttribute("PlotSideLength")
		local depthAttr = plot:GetAttribute("PlotDepth")
		local width = if type(side) == "number" then side else DEFAULT_PLOT_SIDE_LENGTH
		local depth = if type(depthAttr) == "number" then depthAttr else width
		assembly = buildWhiteboxFenceTier(width, depth, whiteboxTier)
	end
	-- The authored PrimaryPart pivot (including PivotOffset) or whitebox origin meets the ground mount.
	assembly:PivotTo(getFenceMountFrame(plot))

	if current ~= nil then
		current:Destroy()
	end
	assembly.Parent = plot
	fencePrefabsBySlot[slotIndex] = usedPrefab
	plot:SetAttribute("PenLevel", penLevel)
	plot:SetAttribute("PenPrefabName", resolvedPrefabName)
	plot:SetAttribute("PenVisualTier", resolvedTier)
	applySignboard3DFrame(plot, "PenUpgradeSign", penLevel)
end

local function setDummyWhiteboxVisible(dummy: Model, visible: boolean)
	for _, name in DUMMY_WHITEBOX_PARTS do
		local part = dummy:FindFirstChild(name)
		if part ~= nil and part:IsA("BasePart") then
			local stored = part:GetAttribute(DUMMY_WHITEBOX_ALPHA_ATTRIBUTE)
			if visible then
				if type(stored) == "number" then
					part.Transparency = stored
					part:SetAttribute(DUMMY_WHITEBOX_ALPHA_ATTRIBUTE, nil)
				end
			elseif stored == nil then
				part:SetAttribute(DUMMY_WHITEBOX_ALPHA_ATTRIBUTE, part.Transparency)
				part.Transparency = 1
			end
		end
	end
end

local function prepareDummyVisual(visual: Model)
	local doomed: { Instance } = {}
	for _, descendant in visual:GetDescendants() do
		if descendant:IsA("Humanoid") or descendant:IsA("LuaSourceContainer") then
			table.insert(doomed, descendant)
		end
	end
	for _, instance in doomed do
		instance:Destroy()
	end

	local rigged = visual:FindFirstChildWhichIsA("Motor6D", true) ~= nil
	local root = visual.PrimaryPart
	if root == nil then
		local found = visual:FindFirstChild("HumanoidRootPart", true)
		if found ~= nil and found:IsA("BasePart") then
			root = found
		end
	end
	if rigged then
		local controller = visual:FindFirstChildWhichIsA("AnimationController")
		if controller == nil then
			controller = Instance.new("AnimationController")
			controller.Name = "AnimationController"
			controller.Parent = visual
		end
		if controller:FindFirstChildWhichIsA("Animator") == nil then
			local animator = Instance.new("Animator")
			animator.Parent = controller
		end
	end

	local articulate = rigged and root ~= nil
	for _, descendant in visual:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			if articulate then
				local hold = descendant == root or descendant.Name == "Post"
				descendant.Anchored = hold
				if not hold then
					descendant.Massless = true
				end
			else
				descendant.Anchored = true
			end
		end
	end
end

local function faceLobbyCenter(mountPos: Vector3, fallbackLook: Vector3?): CFrame
	local target = Vector3.new(0, mountPos.Y, 0)
	if (target - mountPos).Magnitude < 1e-3 then
		local look = if fallbackLook ~= nil
			then Vector3.new(fallbackLook.X, 0, fallbackLook.Z)
			else Vector3.new(0, 0, -1)
		if look.Magnitude < 1e-3 then
			look = Vector3.new(0, 0, -1)
		end
		return CFrame.lookAt(mountPos, mountPos + look.Unit)
	end
	return CFrame.lookAt(mountPos, target)
end

local function orientWhiteboxDummyToLocalFront(dummy: Model)
	local root = dummy:FindFirstChild("HumanoidRootPart", true)
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-4 then
		return
	end
	flat = flat.Unit
	local currentYaw = math.atan2(-flat.X, -flat.Z)
	if math.abs(currentYaw) < 1e-3 then
		return
	end
	local pivot = dummy:GetPivot()
	local pos = pivot.Position
	dummy:PivotTo(CFrame.new(pos) * CFrame.Angles(0, -currentYaw, 0) * (pivot - pos))
	local post = dummy:FindFirstChild("Post", true)
	if post ~= nil and post:IsA("BasePart") then
		local postLook = post.CFrame.LookVector
		local postFlat = Vector3.new(postLook.X, 0, postLook.Z)
		if postFlat.Magnitude >= 1e-4 then
			local postYaw = math.atan2(-postFlat.Unit.X, -postFlat.Unit.Z)
			if math.abs(postYaw) >= 1e-3 then
				post.CFrame = CFrame.new(post.Position) * CFrame.Angles(0, -postYaw, 0) * (post.CFrame - post.Position)
			end
		end
	end
end

local function seatDummyVisual(visual: Model, mountFrame: CFrame)
	local rawYaw = visual:GetAttribute("FrontYawDeg")
	local explicitYaw = if type(rawYaw) == "number" then rawYaw else nil
	local faceX: number? = nil
	local faceZ: number? = nil
	local head = visual:FindFirstChild("Head", true)
	local faceFront = if head ~= nil then head:FindFirstChild("FaceFrontAttachment") else nil
	if faceFront ~= nil and faceFront:IsA("Attachment") then
		faceX = faceFront.Position.X
		faceZ = faceFront.Position.Z
	end
	local yawDeg = LobbyLayoutRules.inferDummyFrontYawDeg(explicitYaw, faceX, faceZ)
	local yawRad = LobbyLayoutRules.resolveDummyFrontYawRad(yawDeg)
	local facing = (mountFrame - mountFrame.Position) * CFrame.Angles(0, yawRad, 0)
	if visual.PrimaryPart ~= nil then
		visual.PrimaryPart.PivotOffset = CFrame.identity
	end
	visual:PivotTo(facing)
	local boxCf, boxSize = visual:GetBoundingBox()
	local bottom = Vector3.new(boxCf.Position.X, boxCf.Position.Y - boxSize.Y * 0.5, boxCf.Position.Z)
	-- Keep the dummy base clear of DummyDirtPad and DummyAutoRing.
	local seat = mountFrame.Position + Vector3.new(0, 0.085, 0)
	visual:PivotTo(visual:GetPivot() + (seat - bottom))
end

local function getDummyMountFrame(plot: Model, dummy: Model): CFrame?
	local fallbackLook = plot:GetPivot().LookVector
	local ground = plot:FindFirstChild("PlotGround")
	if ground ~= nil and ground:IsA("BasePart") then
		local anchor = ground:FindFirstChild("DummyAnchor")
		if anchor ~= nil and anchor:IsA("Attachment") then
			return faceLobbyCenter(anchor.WorldPosition, fallbackLook)
		end
	end
	local root = dummy:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		-- Whitebox root floats 3 studs above the ground; drop the prefab onto the plot surface.
		local groundPoint = Vector3.new(root.Position.X, plot:GetPivot().Position.Y, root.Position.Z)
		return faceLobbyCenter(groundPoint, fallbackLook)
	end
	return nil
end

-- Swaps the visible training dummy for Dummy_Lv1..30 when authored. The whitebox
-- TrainingDummy model and its HumanoidRootPart anchors stay so auto-train, camera, and the
-- overhead upgrade board keep working.
function LobbyWhiteboxAdapter.setPlotDummyTier(slotIndex: number, dummyLevel: number)
	local plot = plotsBySlot[slotIndex]
	if plot == nil then
		return
	end
	plot:SetAttribute("DummyLevel", dummyLevel)
	applySignboard3DFrame(plot, "DummyUpgradeSign", dummyLevel)
	local dummy = plot:FindFirstChild("TrainingDummy", true)
	if dummy == nil or not dummy:IsA("Model") then
		return
	end

	local desired = resolveAvailableDummyPrefab(dummyLevel)
	local existing = dummy:FindFirstChild(DUMMY_VISUAL_NAME)
	local mounted = dummy:GetAttribute(DUMMY_PREFAB_ATTRIBUTE)
	if (mounted or "") == desired and ((desired == "") == (existing == nil)) then
		return
	end

	if existing ~= nil then
		existing:Destroy()
	end
	local mountFrame = if desired ~= "" then getDummyMountFrame(plot, dummy) else nil
	local visual = if mountFrame ~= nil
		then PrefabRegistry.clone(desired, "TrainingDummy", { anchored = false })
		else nil
	if visual ~= nil and mountFrame ~= nil then
		visual.Name = DUMMY_VISUAL_NAME
		prepareDummyVisual(visual)
		seatDummyVisual(visual, mountFrame)
		local expectedMeshParts = 0
		local expectedBaseParts = 0
		local expectedSurfaces = 0
		for _, desc in visual:GetDescendants() do
			if desc:IsA("MeshPart") then
				expectedMeshParts += 1
			end
			if desc:IsA("BasePart") then
				expectedBaseParts += 1
			end
			if desc:IsA("SurfaceAppearance") or desc:IsA("Decal") or desc:IsA("Texture") then
				expectedSurfaces += 1
			end
		end
		visual:SetAttribute("ExpectedMeshCount", expectedMeshParts)
		visual:SetAttribute("ExpectedBasePartCount", expectedBaseParts)
		visual:SetAttribute("ExpectedSurfaceCount", expectedSurfaces)
		visual:SetAttribute("DummyTierLevel", dummyLevel)
		visual.Parent = dummy
		setDummyWhiteboxVisible(dummy, false)
		dummy:SetAttribute(DUMMY_PREFAB_ATTRIBUTE, desired)
	else
		setDummyWhiteboxVisible(dummy, true)
		dummy:SetAttribute(DUMMY_PREFAB_ATTRIBUTE, nil)
	end
end

local function groupLegacyFence(plot: Model)
	if plot:FindFirstChild(FENCE_ASSEMBLY_NAME) ~= nil then
		return
	end
	local assembly: Model? = nil
	for _, name in { "FenceBack", "FenceLeft", "FenceRight", "FenceFrontLeft", "FenceFrontRight", "FenceLintel" } do
		local wall = plot:FindFirstChild(name)
		if wall ~= nil and wall:IsA("BasePart") then
			if assembly == nil then
				assembly = Instance.new("Model")
				assembly.Name = FENCE_ASSEMBLY_NAME
				assembly.WorldPivot = getFenceMountFrame(plot)
			end
			-- A legacy template may have attached its signs to a wall. Move them
			-- to the plot on the unpublished clone so later swaps never touch them.
			for _, child in wall:GetDescendants() do
				if child:IsA("BasePart") and (child.Name == "PenUpgradeSign" or child.Name == "OwnerSign") then
					child.Parent = plot
				end
			end
			wall.Parent = assembly
		end
	end
	if assembly ~= nil then
		assembly.Parent = plot
		plot:SetAttribute("PenVisualTier", 1)
		plot:SetAttribute("PenPrefabName", DEFAULT_FENCE_PREFAB)
	end
end

local function placePlot(
	template: Model,
	folder: Folder,
	plot: LobbyLayoutRules.PlotTransform,
	config: LobbyLayoutRules.LobbyLayoutConfig,
	autoRadius: number,
	dummySignHeightY: number,
	studTextureId: string,
	avatarHeightY: number
)
	local side = config.plotSideLength
	local depth = if config.plotDepth ~= nil then config.plotDepth else side
	local lateral = if config.dummyLateralOffset ~= nil then config.dummyLateralOffset else 0
	local clone = template:Clone()
	clone.Name = string.format("Plot_%02d", plot.slotIndex)
	clone:SetAttribute("SlotIndex", plot.slotIndex)
	clone:SetAttribute("OwnerUserId", 0)
	clone:SetAttribute("DummyLevel", 1)
	clone:SetAttribute("DummyAutoRadius", autoRadius)
	clone:SetAttribute("PlotSideLength", side)
	clone:SetAttribute("PlotDepth", depth)
	clone:SetAttribute("DummyLateralOffset", lateral)
	local ground = clone:FindFirstChild("PlotGround")
	if ground ~= nil and ground:IsA("BasePart") then
		local plate = LegoTerrainRules.computePlateElevation(0, true)
		local rotation = ground.CFrame - ground.CFrame.Position
		local topY = ground.Position.Y + ground.Size.Y * 0.5
		ground.Size = Vector3.new(side, plate.thickness, depth)
		ground.CFrame = CFrame.new(ground.Position.X, topY - plate.thickness * 0.5, ground.Position.Z) * rotation
		ground.Color = rgbColor(LegoTerrainRules.getLobbyLegoSpec(0).colors.dirt)
		ground.PivotOffset = CFrame.new(0, plate.thickness * 0.5, 0)
		applyLegoWalkSurface(ground, studTextureId)
		if ground:FindFirstChild(FENCE_MOUNT_NAME) == nil then
			addAttachment(ground, FENCE_MOUNT_NAME, Vector3.new(0, ground.Size.Y * 0.5, 0))
		end
		pinAttachmentToTop(ground, FENCE_MOUNT_NAME)
		pinAttachmentToTop(ground, "PenBoundsMin")
		pinAttachmentToTop(ground, "PenBoundsMax")
		local top = ground.Size.Y / 2
		for _, sign in { -1, 1 } do
			local bound = ground:FindFirstChild(if sign < 0 then "PenBoundsMin" else "PenBoundsMax")
			if bound and bound:IsA("Attachment") then
				bound.Position = Vector3.new(side * sign / 2, top, depth * sign / 2)
			end
		end
		-- Local +X is viewer-left when looking from the door into the pen.
		for _, child in ground:GetChildren() do
			local name = child.Name
			if
				string.sub(name, 1, 19) == "PenWorkout_Dumbbell"
				or string.sub(name, 1, 16) == "PenWorkout_Squat"
				or string.sub(name, 1, 18) == "PenWorkout_Station"
			then
				child:Destroy()
			end
		end
		for _, station in PenWorkoutRules.buildStations(side, depth) do
			local attachmentName = "PenWorkout_Station" .. tostring(station.id)
			addAttachment(ground, attachmentName, Vector3.new(station.x, top, station.z))
			local attachment = ground:FindFirstChild(attachmentName)
			if attachment ~= nil then
				attachment:SetAttribute("StationId", station.id)
				attachment:SetAttribute("StationKind", station.kind)
				attachment:SetAttribute("StationYaw", station.yaw)
				attachment:SetAttribute("PropType", station.propType or "None")
			end
		end
		local anchor = ground:FindFirstChild("DummyAnchor")
		if anchor ~= nil and anchor:IsA("Attachment") then
			anchor.Position = Vector3.new(lateral, ground.Size.Y * 0.5, -config.dummyOffset)
		end
		local avatarLocal = LobbyLayoutRules.computeOwnerAvatarAnchor(depth, avatarHeightY)
		local avatarAnchor = ground:FindFirstChild("OwnerAvatarAnchor")
		if avatarAnchor ~= nil and avatarAnchor:IsA("Attachment") then
			avatarAnchor.Position = Vector3.new(avatarLocal.x, avatarLocal.y, avatarLocal.z)
		end
	end
	ensureDummyDirtPad(clone, lateral, config.dummyOffset, studTextureId)
	local trainingDummy = clone:FindFirstChild("TrainingDummy", true)
	if trainingDummy ~= nil then
		if trainingDummy:IsA("Model") then
			orientWhiteboxDummyToLocalFront(trainingDummy)
		end
		recenterTrainingDummy(trainingDummy, lateral, -config.dummyOffset)
		local dummyRoot = trainingDummy:FindFirstChild("HumanoidRootPart", true)
		if dummyRoot ~= nil and dummyRoot:IsA("BasePart") and dummyRoot:FindFirstChild("DummyUpgradeAnchor") == nil then
			addAttachment(dummyRoot, "DummyUpgradeAnchor", Vector3.new(0, 5.4, 0))
		end
	end
	local autoRing = clone:FindFirstChild("DummyAutoRing", true)
	if autoRing ~= nil and autoRing:IsA("BasePart") then
		autoRing.Size = Vector3.new(0.04, autoRadius * 2, autoRadius * 2)
		autoRing.CFrame = CFrame.new(lateral, 0.055, -config.dummyOffset) * CFrame.Angles(0, 0, math.rad(90))
	end
	local existingDummySign = clone:FindFirstChild("DummyUpgradeSign", true)
	if existingDummySign ~= nil and existingDummySign:IsA("BasePart") then
		existingDummySign.CFrame = CFrame.new(lateral, dummySignHeightY, -config.dummyOffset)
	else
		local dummySign = makePart({
			name = "DummyUpgradeSign",
			size = Vector3.new(6.8, 4, 0.45),
			cframe = CFrame.new(lateral, dummySignHeightY, -config.dummyOffset),
			color = Color3.fromRGB(20, 27, 45),
			material = Enum.Material.SmoothPlastic,
			parent = clone,
			canCollide = false,
		})
		addAttachment(dummySign, "DummyUpgradeSign", Vector3.new(0, 0, 0))
	end
	if ground ~= nil and ground:IsA("BasePart") then
		ground.Transparency = 0
		ground.CanCollide = true
		ground.CanQuery = true
	end
	local dirtPad = clone:FindFirstChild("DummyDirtPad")
	if dirtPad ~= nil then
		setPlotFloorVisible(dirtPad, true)
	end

	for index, offset in plot.eggLocalOffsets do
		local pad = clone:FindFirstChild("EggSlot_" .. tostring(index), true)
		if pad ~= nil and pad:IsA("BasePart") then
			local rot = pad.CFrame - pad.CFrame.Position
			pad.CFrame = CFrame.new(offset.x, pad.Position.Y, offset.z) * rot
		end
	end

	local center = plot.plotCenter
	local position = Vector3.new(center.x, center.y, center.z)
	local lookTarget = Vector3.new(0, center.y, 0)
	if (position - lookTarget).Magnitude < 1e-3 then
		clone:PivotTo(CFrame.new(position))
	else
		clone:PivotTo(CFrame.lookAt(position, lookTarget))
	end
	groupLegacyFence(clone)
	plotsBySlot[plot.slotIndex] = clone
	LobbyWhiteboxAdapter.setPlotPenTier(plot.slotIndex, 1, nil)
	LobbyWhiteboxAdapter.setPlotDummyTier(plot.slotIndex, 1)
	applySignboard3DFrame(clone, "DummyUpgradeSign", 1)
	clone.Parent = folder
	setPlotInteractiveVisualsVisible(clone, false)
end

local function findOwnerSign(plot: Model): BasePart?
	for _, descendant in plot:GetDescendants() do
		if descendant.Name == "OwnerSign" and descendant:IsA("BasePart") then
			return descendant
		end
	end
	return nil
end

local function addDummyAssetUri(seen: { [string]: boolean }, list: { string }, uri: string)
	if uri == "" or seen[uri] == true then
		return
	end
	seen[uri] = true
	table.insert(list, uri)
end

local function publishDummyAssetCatalog(lobby: Folder)
	local prefabs = ServerStorage:FindFirstChild("Prefabs")
	if prefabs == nil then
		return
	end
	for level = 1, PenWorldRules.MAX_DUMMY_VISUAL_TIER do
		local prefab = prefabs:FindFirstChild("Dummy_Lv" .. tostring(level))
			or prefabs:FindFirstChild("TrainingDummy_Lv" .. tostring(level))
		if prefab == nil then
			continue
		end
		local seen: { [string]: boolean } = {}
		local uris: { string } = {}
		for _, desc in prefab:GetDescendants() do
			if desc:IsA("MeshPart") then
				-- ContentProvider:PreloadAsync treats raw URI strings as Image assets; never include MeshId strings.
				-- SurfaceAppearance ColorMap/MetalnessMap/NormalMap/RoughnessMap require the Plugin capability
				-- and throw on the server. The client preloads the SurfaceAppearance instance itself.
				addDummyAssetUri(seen, uris, desc.TextureID)
			elseif desc:IsA("Decal") or desc:IsA("Texture") then
				addDummyAssetUri(seen, uris, desc.Texture)
			end
		end
		if #uris > 0 then
			lobby:SetAttribute("DummyAssets_Lv" .. tostring(level), table.concat(uris, "\n"))
		end
	end
end

-- Edit and Play must reserve the same plot, dummy and return positions.
function LobbyWhiteboxAdapter.readLayoutConfig(
	rows: { { [string]: string } }
): (LobbyLayoutRules.LobbyLayoutConfig, number)
	local side = readConst(rows, "LobbyPlotSideLength")
	local config: LobbyLayoutRules.LobbyLayoutConfig = {
		maxPlayers = readConst(rows, "LobbyMaxPlayers"),
		plotCenterDist = readConst(rows, "LobbyPlotCenterDist"),
		plotSideLength = side,
		plotDepth = readConstOptional(rows, "LobbyPlotDepth", side),
		dummyOffset = readConst(rows, "LobbyPlotDummyOffset"),
		dummyLateralOffset = readConstOptional(rows, "LobbyPlotDummyLateralOffset", 0),
		groundY = 0,
	}
	return config, readConstOptional(rows, "DummyExitOffsetRightStuds", -14)
end

function LobbyWhiteboxAdapter.init(): LobbyBoot
	table.clear(plotsBySlot)
	table.clear(fencePrefabsBySlot)
	local staleHidden = ServerStorage:FindFirstChild("WildHunterHiddenPlots")
	if staleHidden ~= nil then
		staleHidden:Destroy()
	end

	local rows = TableData.rows("ConstDataSheet")
	local config = LobbyWhiteboxAdapter.readLayoutConfig(rows)
	local autoRadius = readConstOptional(rows, "DummyAutoRadiusStuds", 5)
	local avatarHeightY = LobbyLayoutRules.resolveOwnerAvatarHeightY(
		readConstOptional(rows, "LobbyOwnerAvatarHeightY", LobbyLayoutRules.DEFAULT_OWNER_AVATAR_HEIGHT_Y)
	)
	local dummySignHeightY = LobbyLayoutRules.resolveDummySignHeightY(
		readConstOptional(rows, "LobbyDummySignHeightY", LobbyLayoutRules.DEFAULT_DUMMY_SIGN_HEIGHT_Y)
	)
	local studTextureId = readConstString(rows, "LegoStudTextureId")
	local plots = LobbyLayoutRules.computeAllPlots(config)
	local folder = ensureLobbyFolder()
	lobbyFolder = folder
	local hasLegoMap = TerrainFloorProbe.hasLegoLobbyMap()
	folder:SetAttribute("HasLegoLobbyMap", hasLegoMap)
	publishDummyAssetCatalog(folder)
	buildPlaza(folder, config, hasLegoMap)
	buildPortal(folder, config.groundY or 0, hasLegoMap)

	local prefabs = ensureFolder(ServerStorage, "Prefabs")
	local existingTemplate = prefabs:FindFirstChild(TEMPLATE_NAME)
	local template: Model
	if existingTemplate ~= nil and existingTemplate:IsA("Model") then
		template = existingTemplate
	else
		local eggOffsets = if plots[1] ~= nil then plots[1].eggLocalOffsets else {}
		template = buildWhiteboxTemplate(config, eggOffsets, autoRadius, avatarHeightY, dummySignHeightY, studTextureId)
		template.Name = TEMPLATE_NAME
		template.Parent = prefabs
	end

	for _, plot in plots do
		placePlot(template, folder, plot, config, autoRadius, dummySignHeightY, studTextureId, avatarHeightY)
	end
	folder:SetAttribute("LobbyMaxPlayers", config.maxPlayers)

	return {
		folder = folder,
		maxPlayers = config.maxPlayers,
	}
end

local function readPlotSpan(plot: Model): (number, number)
	local sideAttr = plot:GetAttribute("PlotSideLength")
	local depthAttr = plot:GetAttribute("PlotDepth")
	local side = if type(sideAttr) == "number" then sideAttr else 0
	local depth = if type(depthAttr) == "number" then depthAttr else side
	return side, depth
end

local function nudgeIntrudersOutOfPlot(plot: Model, ownerId: number)
	local side, depth = readPlotSpan(plot)
	if side <= 0 or depth <= 0 then
		return
	end
	local pivot = plot:GetPivot()
	local limitX = side / 2 + 2
	local limitZ = depth / 2 + 2
	local exitCf = pivot * CFrame.new(0, 3, -depth / 2 - 10)
	for _, player in Players:GetPlayers() do
		if player.UserId ~= ownerId then
			local character = player.Character
			if character ~= nil then
				local root = character:FindFirstChild("HumanoidRootPart")
				if root ~= nil and root:IsA("BasePart") then
					local localPos = pivot:PointToObjectSpace(root.Position)
					if math.abs(localPos.X) <= limitX and math.abs(localPos.Z) <= limitZ then
						character:PivotTo(exitCf)
						root.AssemblyLinearVelocity = Vector3.zero
						root.AssemblyAngularVelocity = Vector3.zero
					end
				end
			end
		end
	end
end

function LobbyWhiteboxAdapter.setPlotOwner(slotIndex: number, userId: number?, displayName: string?)
	local plot = plotsBySlot[slotIndex]
	if plot == nil then
		return
	end

	local ownerId = if userId ~= nil then userId else 0
	plot:SetAttribute("OwnerUserId", ownerId)
	plot:SetAttribute("OwnerDisplayName", if ownerId ~= 0 and displayName ~= nil then displayName else "")
	if ownerId == 0 then
		LobbyWhiteboxAdapter.setPlotPenTier(slotIndex, 1, nil)
		LobbyWhiteboxAdapter.setPlotDummyTier(slotIndex, 1)
	end

	local legacySign = findOwnerSign(plot)
	if legacySign ~= nil then
		legacySign:Destroy()
	end
	local labelText = if ownerId ~= 0 and displayName ~= nil then displayName else ""

	local ground = plot:FindFirstChild("PlotGround")
	local anchor = if ground ~= nil then ground:FindFirstChild("OwnerAvatarAnchor") else nil
	local billboard = if anchor ~= nil then anchor:FindFirstChild("OwnerAvatarBillboard") else nil
	if billboard ~= nil and billboard:IsA("BillboardGui") then
		if ownerId > 0 then
			billboard.Enabled = true
			local circle = billboard:FindFirstChild("AvatarCircle")
			if circle ~= nil then
				local image = circle:FindFirstChild("AvatarImage")
				if image ~= nil and image:IsA("ImageLabel") then
					image.Image = SignboardUiRules.formatAvatarHeadshotUri(ownerId)
				end
			end
			local nameLabel = billboard:FindFirstChild("OwnerName")
			if nameLabel ~= nil and nameLabel:IsA("TextLabel") then
				nameLabel.Text = labelText
			end
		else
			billboard.Enabled = false
			local circle = billboard:FindFirstChild("AvatarCircle")
			if circle ~= nil then
				local image = circle:FindFirstChild("AvatarImage")
				if image ~= nil and image:IsA("ImageLabel") then
					image.Image = ""
				end
			end
			local nameLabel = billboard:FindFirstChild("OwnerName")
			if nameLabel ~= nil and nameLabel:IsA("TextLabel") then
				nameLabel.Text = ""
			end
		end
	end

	local lobby = lobbyFolder
	if lobby ~= nil and plot.Parent ~= lobby then
		plot.Parent = lobby
	end
	if ownerId > 0 then
		nudgeIntrudersOutOfPlot(plot, ownerId)
	end
	setPlotInteractiveVisualsVisible(plot, ownerId > 0)
end

function LobbyWhiteboxAdapter.getPlot(slotIndex: number): Model?
	return plotsBySlot[slotIndex]
end

return LobbyWhiteboxAdapter
