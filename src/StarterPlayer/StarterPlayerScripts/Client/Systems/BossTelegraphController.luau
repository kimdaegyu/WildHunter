--!strict
-- 60FPS 4-layer boss ground telegraphs. The server owns hit judgment; this only draws its packets.
-- L1 Neon rim, L2 footprint + shape markers, L3 countdown fill + peak flash, L4 detonation burst.
-- Stage 3B: ForceField UV MeshParts with Stage 1/2 fallback, plus Layer 4 element theming.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local AnimationDriver = require(ReplicatedStorage.Core.AnimationDriver)
local TelegraphVfxAssets = require(ReplicatedStorage.Core.TelegraphVfxAssets)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local BossGimmickRules = require(ReplicatedStorage.Shared.Rules.BossGimmickRules)
local BossPatternStageRules = require(ReplicatedStorage.Shared.Rules.BossPatternStageRules)
local BossPoseRules = require(ReplicatedStorage.Shared.Rules.BossPoseRules)
local EnvironmentRules = require(ReplicatedStorage.Shared.Rules.EnvironmentRules)
local TelegraphVisualRules = require(ReplicatedStorage.Shared.Rules.TelegraphVisualRules)
local ClientSettingsStore = require(script.Parent.ClientSettingsStore)
local SoundManager = require(script.Parent.SoundManager)
local VfxManager = require(script.Parent.VfxManager)

local BossTelegraphController = {}

local FOLDER_NAME = "WildHunterBossTelegraphs"
local RIM_TRANSPARENCY = 0.10
local RIM_WIDTH = 0.15
local RIM_HEIGHT = 0.06
local BACKING_WIDTH = 0.36
local FILL_TRANSPARENCY = 0.32
local MARKER_TRANSPARENCY = 0.32
local PEAK_LEAD_SEC = 0.2
local PEAK_RIM_SCALE = 1.35
local MAX_BURST_POOL = 64
local FAR_AWAY = CFrame.new(0, -10000, 0)
local PEAK_DEDUPE_SEC = 0.15
local EXPIRY_GRACE_SEC = 0.75
local BURST_SEC = 0.35
local PILLAR_RAMP_SEC = 0.32
local SWEEP_RIM_SEGMENTS = 40
local SWEEP_MARKERS = 12
local SWEEP_MARKER_SIZE = 0.9
local INVERTED_SEGMENTS = 32
local INVERTED_RIM_SEGMENTS = 48
-- A wave sound this long after launch would be stale for a late joiner.
local WAVE_CUE_WINDOW_SEC = 0.5
local HEAVY_PATTERNS: { [string]: boolean } = {
	P045 = true,
	P041 = true,
	P010 = true,
	P001_RingDonut = true,
	P001_Cross = true,
	P002 = true,
	P015 = true,
	P036 = true,
	P047 = true,
	P023 = true,
	P030 = true,
	P042 = true,
	P051 = true,
	P056 = true,
	P048 = true,
	P058 = true,
	P055 = true,
	P046 = true,
	P059 = true,
	P044 = true,
	P054 = true,
	P062 = true,
	P038 = true,
	P028 = true,
	P032 = true,
	P034 = true,
	P008 = true,
	P014 = true,
	P022 = true,
	P031 = true,
	P006 = true,
	P025 = true,
	P061 = true,
	P035 = true,
}
local THICKNESS = EnvironmentRules.DUNGEON_FLOOR_LAYERS.telegraphBaseThickness

local WHITE = Color3.fromRGB(255, 255, 255)
local BACKING_COLOR = Color3.fromRGB(10, 15, 28)

type Palette = { base: Color3, accent: Color3 }

local PALETTES: { [string]: Palette } = {
	Unblockable = { base = Color3.fromRGB(228, 42, 36), accent = Color3.fromRGB(255, 148, 72) },
	Blockable = { base = Color3.fromRGB(245, 158, 11), accent = Color3.fromRGB(254, 232, 112) },
	Jump = { base = Color3.fromRGB(168, 85, 247), accent = Color3.fromRGB(233, 213, 255) },
	Gimmick = { base = Color3.fromRGB(34, 197, 94), accent = Color3.fromRGB(187, 247, 208) },
	SafeArea = { base = Color3.fromRGB(6, 182, 212), accent = Color3.fromRGB(103, 232, 249) },
	GazeBlue = { base = Color3.fromRGB(59, 130, 246), accent = Color3.fromRGB(147, 197, 253) },
	GazeRed = { base = Color3.fromRGB(228, 42, 36), accent = Color3.fromRGB(255, 165, 130) },
}

-- A sector (disc, cone, ring, pizza slice) or a rectangle (line, cross arm, star ray) in the XZ plane.
type Piece = {
	sector: boolean,
	dirX: number,
	dirZ: number,
	halfRad: number,
	inner: number,
	outer: number,
	from: number,
	to: number,
	halfWidth: number,
}

type FillLayer = {
	piece: Piece,
	parts: { BasePart },
	segments: number,
	leadingParts: { BasePart },
	overlay: BasePart?,
	images: { ImageLabel },
	useTexture: boolean,
	coneLike: boolean,
	useMesh: boolean,
	meshKey: string?,
}

type CurtainSegment = {
	carrier: BasePart,
	bottom: Attachment,
	top: Attachment,
	beam: Beam,
	ax: number,
	az: number,
	bx: number,
	bz: number,
}

type WaveWallSegment = {
	carrier: BasePart,
	bottom: Attachment,
	top: Attachment,
	beam: Beam,
}

-- Parts of an expanding jump ring, moved every frame instead of rebuilt.
type Sweep = {
	startR: number,
	speed: number,
	maxR: number,
	half: number,
	rimBars: { BasePart },
	markerBars: { BasePart },
	wallSpec: TelegraphVisualRules.JumpWaveWallSpec,
	wallSegments: { WaveWallSegment },
	crestBars: { BasePart },
}

-- 60FPS rotating 360-degree breath cone (P023).
type RotateSweep = {
	baseDirX: number,
	baseDirZ: number,
	angularSpeed: number,
	sweepDir: number,
	halfRad: number,
	radius: number,
	innerSafeRadius: number,
	edgeBars: { BasePart },
	beamCuePlayed: boolean,
	sparkAnchor: BasePart?,
}

-- 150-stud arena danger overlay punched cleanly around an inverted safe circle (e.g. B3F Wolf P036).
type InvertedSlice = {
	dirX: number,
	dirZ: number,
	innerR: number,
	outerR: number,
	fillCenter: BasePart,
	fillRight: BasePart,
	fillLeft: BasePart,
}

type InvertedDanger = {
	folder: Folder,
	slices: { InvertedSlice },
	outerRim: { BasePart },
	safeR: number,
	dangerX: number,
	dangerZ: number,
	dangerR: number,
	tanHalfStep: number,
	shown: boolean,
}

type StaticPartEntry = { part: BasePart, localCf: CFrame }

type Record = {
	key: string,
	seq: number,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	targetOriginX: number,
	targetOriginZ: number,
	targetDirX: number,
	targetDirZ: number,
	baseDirX: number,
	baseDirZ: number,
	originRef: string?,
	followBoss: boolean,
	followTargetUserId: number?,
	floorY: number,
	startServerTime: number,
	hitStartServerTime: number,
	hitEndServerTime: number,
	palette: Palette,
	pieces: { Piece },
	folder: Folder,
	fills: { FillLayer },
	fillBaseDirs: { { x: number, z: number } },
	staticParts: { StaticPartEntry },
	rim: { BasePart },
	curtains: { CurtainSegment },
	flashed: boolean,
	burst: boolean,
	hitMode: string?,
	defenseTag: string,
	-- Server hazards (swept ring, residual zone) have no countdown, flash, or burst.
	isHazard: boolean,
	isResidual: boolean,
	patternCode: string?,
	isHeavy: boolean,
	footprintRadius: number,
	residualTextures: { Texture },
	residualImages: { ImageLabel },
	ringStartR: number?,
	ringSpeed: number?,
	ringMaxR: number?,
	jumpWavePlayed: boolean,
	sweep: Sweep?,
	rotateSweep: RotateSweep?,
	locked: boolean,
	lockedAt: number?,
	sequenceIndex: number?,
	sequenceLabel: TextLabel?,
	eyeLockTargetUserId: number?,
	tetherBar: BasePart?,
	invertedDanger: InvertedDanger?,
}

type BurstPart = { part: BasePart, origin: CFrame, velocity: Vector3, transparency: number, pooled: boolean }
type Burst = {
	key: string,
	extras: { BasePart },
	parts: { BurstPart },
	age: number,
	duration: number,
	anchor: Part?,
	light: PointLight?,
	lightDuration: number,
	lightBrightness: number,
	pillarBeam: Beam?,
	pillarWidth0: number,
	pillarWidth1: number,
	fallbackRing: BasePart?,
	fallbackDiameter: number,
	shockwaveMesh: BasePart?,
	shockwaveMeshKey: string?,
	shockwaveDiameter: number,
	shockwaveDuration: number,
}
type Aftermath = {
	key: string,
	part: Part,
	decal: Decal,
	age: number,
	duration: number,
}

local records: { [string]: Record } = {}
local closed: { [string]: boolean } = {}
local bursts: { Burst } = {}
local burstAnchorPool: { Part } = {}
local aftermaths: { Aftermath } = {}
local aftermathPool: { Part } = {}
local connections: { RBXScriptConnection } = {}
local rootFolder: Folder? = nil
local instanceId: string? = nil
local resetSeq = -1
local lastPeakHitStart = -math.huge
local lastPeakClock = -math.huge
local lastHumCast: string? = nil
local lastEyeLockCast: string? = nil
local eyeLockSeq = 0
local groggyBreakSeq = 0
local cleanseSeq = 0
local coverWarnSeq = 0
local pillarSmashSeq = 0
local reflectWarnSeq = 0
local prisonTrapSeq = 0
local cloneSnipeSeq = 0
local chainSeparateSeq = 0
local chainStayCloseSeq = 0
local breakSpearSeq = 0
local gazeLookAwaySeq = 0
local gazeLookAtSeq = 0
local enterSafeDomeSeq = 0
local warmthBrazierSeq = 0
local crossBoomerangSeq = 0
local frostPausedSeq = 0
local arcticShrinkSeq = 0
local movingSafeRingSeq = 0
local climaxComboSeq = 0
local frozenSeq = 0
local trackedClones: { [Model]: { animMode: string } } = {}
local trackedMovingRings: { [Model]: boolean } = {}
local trackedBossModels: { [Model]: { lastX: number?, lastZ: number?, lastAt: number? } } = {}
local chillAuras: { [Player]: Folder } = {}
local blindState = {
	active = false,
	atmosphere = nil :: Atmosphere?,
	colorCorrection = nil :: ColorCorrectionEffect?,
	overlayGui = nil :: ScreenGui?,
	charLight = nil :: PointLight?,
	savedFogEnd = nil :: number?,
	savedFogStart = nil :: number?,
	savedFogColor = nil :: Color3?,
	hiddenAtmospheres = {} :: { { inst: Atmosphere, density: number, haze: number } },
}
local motionTrackers = {
	smoothMovers = {} :: { [Model]: { curX: number, curZ: number, initialized: boolean } },
	frostShrinks = {} :: {
		[Model]: { folder: Folder, ringParts: { BasePart }, outerParts: { BasePart }, segCount: number },
	},
	chainTethers = {} :: { [BasePart]: boolean },
}
local initialized = false
local generation = 0
local MESH_KEYS = { "Disc", "Donut", "Cone", "ShockwaveRing" }
local MESH_NAME_PREFIX = "TelegraphMesh_"
local meshTemplates: { [string]: MeshPart } = {}
local meshPools: { [string]: { MeshPart } } = {}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function currentFloor(): number?
	local attr = Players.LocalPlayer:GetAttribute("ActiveDungeonFloor")
	if isFinite(attr) then
		return attr :: number
	end
	return nil
end

local function rotate(x: number, z: number, angle: number): (number, number)
	local c = math.cos(angle)
	local s = math.sin(angle)
	return x * c - z * s, x * s + z * c
end

local function ensureRoot(): Folder
	local existing = rootFolder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = Workspace
	rootFolder = folder
	return folder
end

local function makePart(
	parent: Instance,
	color: Color3,
	material: Enum.Material,
	transparency: number,
	isWedge: boolean?
): BasePart
	local part: BasePart = if isWedge then Instance.new("WedgePart") else Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Color = color
	part.Material = material
	part.Transparency = transparency
	part.Parent = parent
	return part
end

-- Flat bar lying on the ground between two XZ points.
local function makeBar(
	parent: Instance,
	ax: number,
	az: number,
	bx: number,
	bz: number,
	y: number,
	width: number,
	height: number,
	color: Color3,
	material: Enum.Material,
	transparency: number
): BasePart?
	local delta = Vector3.new(bx - ax, 0, bz - az)
	local length = delta.Magnitude
	if length < 1e-3 then
		return nil
	end
	local mid = Vector3.new((ax + bx) * 0.5, y, (az + bz) * 0.5)
	local part = makePart(parent, color, material, transparency)
	part.Size = Vector3.new(width, height, length)
	part.CFrame = CFrame.lookAt(mid, mid + delta)
	return part
end

local function sectorPiece(dirX: number, dirZ: number, halfRad: number, inner: number, outer: number): Piece
	return {
		sector = true,
		dirX = dirX,
		dirZ = dirZ,
		halfRad = halfRad,
		inner = inner,
		outer = outer,
		from = 0,
		to = 0,
		halfWidth = 0,
	}
end

local function rectPiece(dirX: number, dirZ: number, from: number, to: number, halfWidth: number): Piece
	return {
		sector = false,
		dirX = dirX,
		dirZ = dirZ,
		halfRad = 0,
		inner = 0,
		outer = 0,
		from = from,
		to = to,
		halfWidth = halfWidth,
	}
end

-- Mirrors BossPatternStageRules.isPointInGeometry so the drawing matches server judgment.
local function buildPieces(geo: BossPatternStageRules.StageGeometry, dirX: number, dirZ: number): { Piece }
	local length = math.sqrt(dirX * dirX + dirZ * dirZ)
	local nx, nz = 0, 1
	if length > 1e-6 then
		nx, nz = dirX / length, dirZ / length
	end
	local shape = geo.shape
	local angle = geo.angleRad or 0
	local pieces: { Piece } = {}
	if shape == "Circle" then
		table.insert(pieces, sectorPiece(nx, nz, math.pi, 0, geo.radius :: number))
	elseif shape == "Cone" then
		local half = math.rad(math.clamp(geo.halfAngleDeg :: number, 0, 180))
		table.insert(pieces, sectorPiece(nx, nz, half, 0, geo.radius :: number))
	elseif shape == "Donut" then
		table.insert(pieces, sectorPiece(nx, nz, math.pi, geo.innerRadius :: number, geo.outerRadius :: number))
	elseif shape == "ExpandingJumpRing" then
		local radius = geo.radius :: number
		local half = (geo.ringThickness or BossPatternStageRules.DEFAULT_RING_THICKNESS) * 0.5
		table.insert(pieces, sectorPiece(nx, nz, math.pi, math.max(0, radius - half), radius + half))
	elseif shape == "Line" or shape == "Rect" then
		table.insert(pieces, rectPiece(nx, nz, 0, geo.length :: number, (geo.width :: number) * 0.5))
	elseif shape == "Cross" then
		local ax, az = rotate(nx, nz, angle)
		local reach = geo.length :: number
		local half = (geo.width :: number) * 0.5
		table.insert(pieces, rectPiece(ax, az, -reach, reach, half))
		table.insert(pieces, rectPiece(-az, ax, -reach, reach, half))
	elseif shape == "Star" then
		local rays = geo.rayCount :: number
		for index = 0, rays - 1 do
			local rx, rz = rotate(nx, nz, angle + (math.pi * 2 * index) / rays)
			table.insert(pieces, rectPiece(rx, rz, 0, geo.length :: number, (geo.width :: number) * 0.5))
		end
	elseif shape == "Pizza" then
		local slices = geo.sliceCount :: number
		local span = math.pi * 2 / slices
		local mask = geo.activeMask
		for index = 1, slices do
			if mask ~= nil and mask[index] == true then
				local theta = math.atan2(nx, nz) + angle + (index - 0.5) * span
				local sx, sz = math.sin(theta), math.cos(theta)
				table.insert(pieces, sectorPiece(sx, sz, span * 0.5, 0, geo.radius :: number))
			end
		end
	end
	return pieces
end

local function isFullDisc(piece: Piece): boolean
	return piece.sector and piece.inner <= 0 and piece.halfRad >= math.pi - 1e-4
end

local function fillTextureKey(piece: Piece): string
	if isFullDisc(piece) then
		return "DiscRadial"
	elseif piece.sector and piece.inner > 0 then
		return "DonutRing"
	end
	return "FillGridNoise"
end

local function rgbColor(color: TelegraphVisualRules.ColorRgb): Color3
	return Color3.fromRGB(color.r, color.g, color.b)
end

local function currentElementSpec(patternCode: string?): TelegraphVisualRules.ElementThemeSpec
	return TelegraphVisualRules.resolveElementThemeSpec(currentFloor(), patternCode)
end

local function meshTextureKey(piece: Piece, meshKey: string): string
	if meshKey == "Cone" then
		return "FillGridNoise"
	end
	return fillTextureKey(piece)
end

local function configureMeshPart(meshPart: MeshPart)
	meshPart.Anchored = true
	meshPart.CanCollide = false
	meshPart.CanQuery = false
	meshPart.CanTouch = false
	meshPart.CastShadow = false
	meshPart.Material = Enum.Material.ForceField
	meshPart.DoubleSided = true
end

local function takeMeshClone(key: string): MeshPart?
	local pool = meshPools[key]
	if pool ~= nil then
		local pooled = table.remove(pool)
		if pooled ~= nil then
			configureMeshPart(pooled)
			return pooled
		end
	end
	local template = meshTemplates[key]
	if template == nil then
		return nil
	end
	local clone = template:Clone()
	configureMeshPart(clone)
	clone.Name = MESH_NAME_PREFIX .. key
	return clone
end

local function releaseMeshClone(key: string, meshPart: MeshPart)
	meshPart.Parent = nil
	meshPart.CFrame = FAR_AWAY
	meshPart.Transparency = 1
	meshPart.TextureID = ""
	local pool = meshPools[key]
	if pool == nil then
		pool = {}
		meshPools[key] = pool
	end
	if #pool < MAX_BURST_POOL then
		table.insert(pool, meshPart)
	else
		meshPart:Destroy()
	end
end

local function reclaimFolderMeshes(folder: Folder)
	for _, descendant in folder:GetDescendants() do
		if descendant:IsA("MeshPart") and string.sub(descendant.Name, 1, #MESH_NAME_PREFIX) == MESH_NAME_PREFIX then
			local key = string.sub(descendant.Name, #MESH_NAME_PREFIX + 1)
			releaseMeshClone(key, descendant)
		end
	end
end

local function destroyMeshCache()
	for _, template in meshTemplates do
		template:Destroy()
	end
	table.clear(meshTemplates)
	for _, pool in meshPools do
		for _, meshPart in pool do
			meshPart:Destroy()
		end
	end
	table.clear(meshPools)
end

local function tryCreateMeshPart(meshUrl: string): MeshPart?
	if meshUrl == "" then
		return nil
	end
	local ok, result = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromUri(meshUrl))
	end)
	if ok and typeof(result) == "Instance" and result:IsA("MeshPart") then
		return result
	end
	local uriOk, uriResult = pcall(function()
		return (AssetService :: any):CreateMeshPartAsync(meshUrl)
	end)
	if uriOk and typeof(uriResult) == "Instance" and uriResult:IsA("MeshPart") then
		return uriResult
	end
	local insertOk, insertResult = pcall(function()
		local insertService = game:GetService("InsertService")
		return (insertService :: any):CreateMeshPartAsync(meshUrl)
	end)
	if insertOk and typeof(insertResult) == "Instance" and insertResult:IsA("MeshPart") then
		return insertResult
	end
	return nil
end

local function loadMeshTemplates(token: number)
	for _, key in MESH_KEYS do
		if token ~= generation then
			return
		end
		local meshUrl = TelegraphVfxAssets.getMeshUrl(key)
		local meshPart = tryCreateMeshPart(meshUrl)
		if token ~= generation then
			if meshPart ~= nil then
				meshPart:Destroy()
			end
			return
		end
		if meshPart ~= nil then
			configureMeshPart(meshPart)
			meshPart.Name = "TelegraphMeshTemplate_" .. key
			meshTemplates[key] = meshPart
		end
	end
end

local function resolveFillMeshKey(piece: Piece, allowMesh: boolean): string?
	if not allowMesh or not piece.sector then
		return nil
	end
	if isFullDisc(piece) then
		return if meshTemplates.Disc ~= nil then "Disc" else nil
	end
	if piece.inner > 0 and piece.halfRad >= math.pi - 1e-4 then
		if TelegraphVisualRules.canUseDonutMesh(piece.inner, piece.outer) and meshTemplates.Donut ~= nil then
			return "Donut"
		end
		return nil
	end
	if piece.inner <= 0 then
		local transform = TelegraphVisualRules.computeConeMeshTransform(piece.outer, math.deg(piece.halfRad))
		if transform.useMesh and meshTemplates.Cone ~= nil then
			return "Cone"
		end
	end
	return nil
end

local function createFill(
	parent: Instance,
	piece: Piece,
	color: Color3,
	transparency: number,
	allowMesh: boolean?
): FillLayer
	local parts: { BasePart } = {}
	local segments = 1
	local material = Enum.Material.SmoothPlastic
	local meshKey = resolveFillMeshKey(piece, allowMesh ~= false)
	local useMesh = false
	if meshKey ~= nil then
		local meshPart = takeMeshClone(meshKey)
		if meshPart ~= nil then
			meshPart.Color = color
			meshPart.Transparency = transparency
			local textureUrl = TelegraphVfxAssets.getTextureUrl(meshTextureKey(piece, meshKey))
			if textureUrl ~= "" then
				meshPart.TextureID = textureUrl
			end
			meshPart.Parent = parent
			table.insert(parts, meshPart)
			useMesh = true
		end
	end
	if not useMesh then
		if not piece.sector then
			table.insert(parts, makePart(parent, color, material, transparency))
		elseif isFullDisc(piece) then
			local disc = makePart(parent, color, material, transparency)
			if disc:IsA("Part") then
				disc.Shape = Enum.PartType.Cylinder
			end
			table.insert(parts, disc)
		elseif piece.inner <= 0 then
			segments = math.max(1, math.ceil(math.deg(piece.halfRad) * 2 / 12))
			for _ = 1, segments * 2 do
				table.insert(parts, makePart(parent, color, material, transparency, true))
			end
		else
			segments = math.max(3, math.ceil(math.deg(piece.halfRad) * 2 / 8))
			for _ = 1, segments do
				table.insert(parts, makePart(parent, color, material, transparency))
			end
		end
	end
	return {
		piece = piece,
		parts = parts,
		segments = segments,
		leadingParts = {},
		overlay = nil,
		images = {},
		useTexture = false,
		coneLike = piece.sector and not isFullDisc(piece) and piece.inner <= 0,
		useMesh = useMesh,
		meshKey = if useMesh then meshKey else nil,
	}
end

local function layoutFill(fill: FillLayer, originX: number, originZ: number, y: number, progress: number)
	local piece = fill.piece
	local parts = fill.parts
	local origin = Vector3.new(originX, y, originZ)
	local flat = Vector3.new(piece.dirX, 0, piece.dirZ)
	if fill.overlay ~= nil and piece.sector then
		local radius = if isFullDisc(piece)
			then math.max(0.05, piece.outer * progress)
			else math.max(0.05, piece.inner + (piece.outer - piece.inner) * progress)
		fill.overlay.Size = Vector3.new(radius * 2, 0.04, radius * 2)
		fill.overlay.CFrame = CFrame.new(originX, y, originZ)
	end
	if not piece.sector then
		local from = piece.from * progress
		local to = piece.to * progress
		local center = origin + flat * ((from + to) * 0.5)
		parts[1].Size = Vector3.new(piece.halfWidth * 2, THICKNESS, math.max(0.05, to - from))
		parts[1].CFrame = CFrame.lookAt(center, center + flat)
		return
	end
	local radius = math.max(0.05, piece.inner + (piece.outer - piece.inner) * progress)
	if fill.useMesh then
		local mesh = parts[1]
		if fill.meshKey == "Cone" then
			local transform = TelegraphVisualRules.computeConeMeshTransform(radius, math.deg(piece.halfRad))
			local center = origin + flat * transform.forwardOffset
			mesh.Size = Vector3.new(math.max(0.05, transform.scaleX * 2), 0.06, math.max(0.05, transform.scaleZ))
			-- tg_mesh_cone.fbx extends from apex Z=0 to outer arc Z=+1, so point local +Z along flat.
			mesh.CFrame = CFrame.lookAt(center, center - flat)
		else
			local discRadius = if isFullDisc(piece) then math.max(0.05, piece.outer * progress) else radius
			local scale = TelegraphVisualRules.computeFlatMeshScale(discRadius)
			mesh.Size = Vector3.new(scale.sizeX, scale.sizeY, scale.sizeZ)
			mesh.CFrame = CFrame.new(origin)
		end
		return
	end
	if isFullDisc(piece) then
		parts[1].Size = Vector3.new(THICKNESS, radius * 2, radius * 2)
		parts[1].CFrame = CFrame.new(origin) * CFrame.Angles(0, 0, math.pi * 0.5)
	elseif piece.inner <= 0 then
		local segments = BossPoseRules.computeConeFanSegments(radius, math.deg(piece.halfRad), fill.segments)
		local baseCf = CFrame.lookAt(origin, origin + flat)
		for index, seg in segments do
			local sliceCf = baseCf * CFrame.Angles(0, seg.angleRad + math.pi, 0)
			local size = Vector3.new(THICKNESS, math.max(0.05, seg.halfChord), math.max(0.05, seg.apothem))
			local right = parts[(index - 1) * 2 + 1]
			local left = parts[(index - 1) * 2 + 2]
			right.Size = size
			right.CFrame = sliceCf
				* CFrame.new(seg.halfChord * 0.5, 0, seg.apothem * 0.5)
				* CFrame.Angles(0, 0, -math.pi * 0.5)
			left.Size = size
			left.CFrame = sliceCf
				* CFrame.new(-seg.halfChord * 0.5, 0, seg.apothem * 0.5)
				* CFrame.Angles(0, 0, math.pi * 0.5)
		end
	else
		local step = piece.halfRad * 2 / fill.segments
		local mid = (piece.inner + radius) * 0.5
		local depth = math.max(0.05, radius - piece.inner)
		local width = math.max(0.05, 2 * mid * math.sin(step * 0.5))
		for index, part in parts do
			local dx, dz = rotate(piece.dirX, piece.dirZ, -piece.halfRad + (index - 0.5) * step)
			local dir = Vector3.new(dx, 0, dz)
			local center = origin + dir * mid
			part.Size = Vector3.new(width, THICKNESS, depth)
			part.CFrame = CFrame.lookAt(center, center + dir)
		end
	end
end

-- Outline segments of a piece as { ax, az, bx, bz }.
local function outline(piece: Piece, originX: number, originZ: number): { { number } }
	local edges: { { number } } = {}
	local function add(ax: number, az: number, bx: number, bz: number)
		table.insert(edges, { ax, az, bx, bz })
	end
	if not piece.sector then
		local sideX, sideZ = -piece.dirZ * piece.halfWidth, piece.dirX * piece.halfWidth
		local nearX, nearZ = originX + piece.dirX * piece.from, originZ + piece.dirZ * piece.from
		local farX, farZ = originX + piece.dirX * piece.to, originZ + piece.dirZ * piece.to
		add(nearX + sideX, nearZ + sideZ, farX + sideX, farZ + sideZ)
		add(nearX - sideX, nearZ - sideZ, farX - sideX, farZ - sideZ)
		add(nearX + sideX, nearZ + sideZ, nearX - sideX, nearZ - sideZ)
		add(farX + sideX, farZ + sideZ, farX - sideX, farZ - sideZ)
		return edges
	end
	local full = piece.halfRad >= math.pi - 1e-4
	local segments = if full then 40 else math.max(3, math.ceil(math.deg(piece.halfRad) * 2 / 9))
	local step = piece.halfRad * 2 / segments
	local function arc(radius: number)
		for index = 1, segments do
			local ax, az = rotate(piece.dirX, piece.dirZ, -piece.halfRad + (index - 1) * step)
			local bx, bz = rotate(piece.dirX, piece.dirZ, -piece.halfRad + index * step)
			add(originX + ax * radius, originZ + az * radius, originX + bx * radius, originZ + bz * radius)
		end
	end
	arc(piece.outer)
	if piece.inner > 0 then
		arc(piece.inner)
	end
	if not full then
		for _, edge in { -piece.halfRad, piece.halfRad } do
			local dx, dz = rotate(piece.dirX, piece.dirZ, edge)
			add(
				originX + dx * piece.inner,
				originZ + dz * piece.inner,
				originX + dx * piece.outer,
				originZ + dz * piece.outer
			)
		end
	end
	return edges
end

local function createChevronBeam(
	parent: Instance,
	originX: number,
	originZ: number,
	piece: Piece,
	y: number,
	color: Color3,
	textureUrl: string
)
	local fromX = originX + piece.dirX * piece.from
	local fromZ = originZ + piece.dirZ * piece.from
	local toX = originX + piece.dirX * piece.to
	local toZ = originZ + piece.dirZ * piece.to
	local delta = Vector3.new(toX - fromX, 0, toZ - fromZ)
	local length = delta.Magnitude
	if length < 1e-3 then
		return
	end
	local dir = delta.Unit
	local mid = Vector3.new((fromX + toX) * 0.5, y, (fromZ + toZ) * 0.5)
	local carrier = makePart(parent, color, Enum.Material.SmoothPlastic, 1)
	carrier.Name = "ChevronCarrier"
	carrier.Size = Vector3.new(0.1, 0.1, length)
	carrier.CFrame = CFrame.lookAt(mid, mid + dir)
	local basis = TelegraphVisualRules.computeGroundChevronLocalBasis()
	local localAxis = Vector3.new(basis.axisX, basis.axisY, basis.axisZ)
	local localSecondary = Vector3.new(basis.secondaryAxisX, basis.secondaryAxisY, basis.secondaryAxisZ)
	local startAtt = Instance.new("Attachment")
	startAtt.Name = "ChevronStart"
	startAtt.Position = Vector3.new(0, 0, length * 0.5)
	startAtt.Axis = localAxis
	startAtt.SecondaryAxis = localSecondary
	startAtt.Parent = carrier
	local endAtt = Instance.new("Attachment")
	endAtt.Name = "ChevronEnd"
	endAtt.Position = Vector3.new(0, 0, -length * 0.5)
	endAtt.Axis = localAxis
	endAtt.SecondaryAxis = localSecondary
	endAtt.Parent = carrier
	local width = math.clamp(piece.halfWidth * 1.15, 1.8, 5.5)
	local beam = Instance.new("Beam")
	beam.Name = "LineChevron"
	beam.Attachment0 = startAtt
	beam.Attachment1 = endAtt
	beam.LightEmission = 1
	beam.FaceCamera = false
	beam.Texture = textureUrl
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = 6
	beam.TextureSpeed = 2.2
	beam.Width0 = width
	beam.Width1 = width
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new(MARKER_TRANSPARENCY)
	beam.Parent = carrier
end

-- Shape-coded markers so the danger type reads without color or sound.
local function drawMarkers(
	parent: Instance,
	piece: Piece,
	originX: number,
	originZ: number,
	y: number,
	tag: string,
	color: Color3
)
	local function bar(ax: number, az: number, bx: number, bz: number, width: number, transparency: number?)
		makeBar(parent, ax, az, bx, bz, y, width, 0.03, color, Enum.Material.Neon, transparency or MARKER_TRANSPARENCY)
	end
	local function chevron(x: number, z: number, fx: number, fz: number, size: number)
		local tipX, tipZ = x + fx * size * 0.5, z + fz * size * 0.5
		local baseX, baseZ = x - fx * size * 0.5, z - fz * size * 0.5
		bar(baseX - fz * size, baseZ + fx * size, tipX, tipZ, 0.14, 0.25)
		bar(baseX + fz * size, baseZ - fx * size, tipX, tipZ, 0.14, 0.25)
	end
	local function mark(x: number, z: number, tx: number, tz: number, nx: number, nz: number)
		if tag == "Blockable" then
			bar(x - (tx + nx) * 0.28, z - (tz + nz) * 0.28, x + (tx + nx) * 0.28, z + (tz + nz) * 0.28, 0.36, 0.30)
		elseif tag == "Jump" then
			chevron(x, z, nx, nz, 0.55)
		elseif tag == "Gimmick" then
			bar(x - tx * 0.55, z - tz * 0.55, x + tx * 0.55, z + tz * 0.55, 0.14, 0.32)
		elseif tag == "SafeArea" then
			chevron(x, z, -nx, -nz, 0.65)
		else
			bar(x - (tx + nx) * 0.32, z - (tz + nz) * 0.32, x + (tx + nx) * 0.32, z + (tz + nz) * 0.32, 0.09, 0.52)
		end
	end
	if piece.sector then
		local radius = math.max(piece.inner + 0.5, piece.outer - 1.4)
		local count = math.clamp(math.floor(radius * piece.halfRad * 2 / 5), 2, 24)
		for index = 1, count do
			local offset = -piece.halfRad + (index - 0.5) * (piece.halfRad * 2 / count)
			local nx, nz = rotate(piece.dirX, piece.dirZ, offset)
			mark(originX + nx * radius, originZ + nz * radius, -nz, nx, nx, nz)
		end
		return
	end
	-- Direction chevrons run along the path, away from the origin (also backwards on centered arms).
	local chevronUrl = TelegraphVfxAssets.getTextureUrl("LineChevron")
	if chevronUrl ~= "" then
		createChevronBeam(parent, originX, originZ, piece, y, color, chevronUrl)
	else
		local size = math.clamp(piece.halfWidth * 0.4, 0.8, 2.2)
		for _, side in { { piece.to, 1 }, { -piece.from, -1 } } do
			local reach, sign = side[1], side[2]
			local distance = 4
			while distance < reach - 1 do
				local x, z = originX + piece.dirX * distance * sign, originZ + piece.dirZ * distance * sign
				chevron(x, z, piece.dirX * sign, piece.dirZ * sign, size)
				distance += 6
			end
		end
	end
	local inset = math.max(0, piece.halfWidth - 1)
	local span = piece.to - piece.from
	local count = math.clamp(math.floor(span / 6), 1, 12)
	for index = 1, count do
		local distance = piece.from + (index - 0.5) * (span / count)
		for _, side in { -1, 1 } do
			local nx, nz = -piece.dirZ * side, piece.dirX * side
			local x = originX + piece.dirX * distance + nx * inset
			local z = originZ + piece.dirZ * distance + nz * inset
			mark(x, z, piece.dirX, piece.dirZ, nx, nz)
		end
	end
end

local function isMobileClient(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function currentReducedVfx(): boolean
	return ClientSettingsStore.get().reducedVfx == true
end

local function lerpColor(a: Color3, b: Color3, alpha: number): Color3
	return a:Lerp(b, math.clamp(alpha, 0, 1))
end

local function coneFillTransparency(fillTransparency: number): number
	local alpha = math.clamp((0.68 - fillTransparency) / 0.44, 0, 1)
	return 0.80 - 0.30 * alpha
end

local function attachSurfaceGui(part: BasePart, textureUrl: string, color: Color3, transparency: number): ImageLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = "TelegraphSurface"
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0
	gui.Brightness = 2.0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(256, 256)
	gui.Parent = part
	local image = Instance.new("ImageLabel")
	image.Name = "Fill"
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.Size = UDim2.fromScale(1, 1)
	image.Image = textureUrl
	image.ImageColor3 = color
	image.ImageTransparency = transparency
	image.Parent = gui
	return image
end

local function applyConeTexture(part: BasePart, textureUrl: string)
	if textureUrl == "" then
		return
	end
	local existing = part:FindFirstChild("FillGridNoise")
	if existing ~= nil then
		return
	end
	local texture = Instance.new("Texture")
	texture.Name = "FillGridNoise"
	texture.Face = Enum.NormalId.Top
	texture.Texture = textureUrl
	texture.StudsPerTileU = 6
	texture.StudsPerTileV = 6
	texture.Transparency = 0.42
	texture.Parent = part
end

local function decorateFillLayer(
	parent: Instance,
	fill: FillLayer,
	originX: number,
	originZ: number,
	y: number,
	color: Color3,
	transparency: number,
	progress: number,
	countdownFill: boolean?
)
	local piece = fill.piece
	if fill.useMesh then
		local meshKey = fill.meshKey or "Disc"
		local textureUrl = TelegraphVfxAssets.getTextureUrl(meshTextureKey(piece, meshKey))
		local meshT = if countdownFill == true and fill.coneLike
			then coneFillTransparency(transparency)
			else transparency
		for _, part in fill.parts do
			part.Material = Enum.Material.ForceField
			part.Color = color
			part.Transparency = meshT
			if part:IsA("MeshPart") and textureUrl ~= "" then
				part.TextureID = textureUrl
			end
		end
		fill.useTexture = false
		return
	end
	if fill.coneLike then
		local gridUrl = TelegraphVfxAssets.getTextureUrl("FillGridNoise")
		local coneT = if countdownFill == true then coneFillTransparency(transparency) else transparency
		for _, part in fill.parts do
			part.Material = Enum.Material.Neon
			part.Transparency = coneT
			applyConeTexture(part, gridUrl)
		end
		return
	end
	local textureUrl = TelegraphVfxAssets.getTextureUrl(fillTextureKey(piece))
	if textureUrl == "" then
		fill.useTexture = false
		for _, part in fill.parts do
			part.Transparency = transparency
		end
		return
	end
	fill.useTexture = true
	if piece.sector then
		for _, part in fill.parts do
			part.Transparency = 1
		end
		local radius = if isFullDisc(piece)
			then math.max(0.05, piece.outer * progress)
			else math.max(0.05, piece.inner + (piece.outer - piece.inner) * progress)
		local plate = makePart(parent, color, Enum.Material.SmoothPlastic, 1)
		plate.Name = "TelegraphOverlay"
		plate.Size = Vector3.new(radius * 2, 0.04, radius * 2)
		plate.CFrame = CFrame.new(originX, y, originZ)
		fill.overlay = plate
		table.insert(fill.images, attachSurfaceGui(plate, textureUrl, color, transparency))
		return
	end
	for _, part in fill.parts do
		part.Transparency = 1
		table.insert(fill.images, attachSurfaceGui(part, textureUrl, color, transparency))
	end
end

local function createLeadingEdges(parent: Instance, piece: Piece, color: Color3, arcSegments: number): { BasePart }
	local parts: { BasePart } = {}
	if not piece.sector then
		local count = if piece.from < 0 then 2 else 1
		for _ = 1, count do
			table.insert(parts, makePart(parent, color, Enum.Material.Neon, 0.08))
		end
		return parts
	end
	local full = piece.halfRad >= math.pi - 1e-4
	local segments = if full then math.max(8, arcSegments) else math.max(3, math.ceil(math.deg(piece.halfRad) * 2 / 9))
	for _ = 1, segments do
		table.insert(parts, makePart(parent, color, Enum.Material.Neon, 0.08))
	end
	return parts
end

local function layoutLeadingEdges(
	fill: FillLayer,
	originX: number,
	originZ: number,
	y: number,
	progress: number,
	width: number,
	transparency: number,
	color: Color3
)
	local piece = fill.piece
	local origin = Vector3.new(originX, y, originZ)
	if not piece.sector then
		local flat = Vector3.new(piece.dirX, 0, piece.dirZ)
		local distances: { number } = {}
		if piece.from < 0 then
			table.insert(distances, piece.from * progress)
			table.insert(distances, piece.to * progress)
		else
			table.insert(distances, piece.from + (piece.to - piece.from) * progress)
		end
		for index, distance in distances do
			local part = fill.leadingParts[index]
			if part ~= nil then
				local center = origin + flat * distance
				part.Size = Vector3.new(piece.halfWidth * 2, 0.05, math.max(0.08, width))
				part.CFrame = CFrame.lookAt(center, center + flat)
				part.Transparency = transparency
				part.Color = color
			end
		end
		return
	end
	local radius = math.max(0.05, piece.inner + (piece.outer - piece.inner) * progress)
	local segments = #fill.leadingParts
	if segments <= 0 then
		return
	end
	local step = piece.halfRad * 2 / segments
	for index, part in fill.leadingParts do
		local ax, az = rotate(piece.dirX, piece.dirZ, -piece.halfRad + (index - 1) * step)
		local bx, bz = rotate(piece.dirX, piece.dirZ, -piece.halfRad + index * step)
		local delta = Vector3.new(bx - ax, 0, bz - az)
		local length = math.max(0.05, delta.Magnitude * radius)
		local mid = Vector3.new(originX + (ax + bx) * 0.5 * radius, y, originZ + (az + bz) * 0.5 * radius)
		part.Size = Vector3.new(width, 0.06, length)
		part.CFrame = CFrame.lookAt(mid, mid + delta)
		part.Transparency = transparency
		part.Color = color
	end
end

local function curtainTransparency(baseT: number): NumberSequence
	local mid = math.clamp(baseT + 0.25, 0, 1)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, math.clamp(baseT, 0, 1)),
		NumberSequenceKeypoint.new(0.35, mid),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local function createCurtainSegment(
	parent: Instance,
	ax: number,
	az: number,
	bx: number,
	bz: number,
	floorY: number,
	color: Color3,
	spec: TelegraphVisualRules.VerticalCurtainSpec,
	textureUrl: string
): CurtainSegment?
	local delta = Vector3.new(bx - ax, 0, bz - az)
	local length = delta.Magnitude
	if length < 1e-3 then
		return nil
	end
	local dir = delta.Unit
	local height = spec.heightStuds
	local bottomY = floorY + 0.12
	local mid = Vector3.new((ax + bx) * 0.5, bottomY + height * 0.5, (az + bz) * 0.5)
	local carrier = makePart(parent, color, Enum.Material.SmoothPlastic, 1)
	carrier.Name = "RimCurtainCarrier"
	carrier.Size = Vector3.new(0.12, height, length)
	carrier.CFrame = CFrame.lookAt(mid, mid + dir)
	local bottom = Instance.new("Attachment")
	bottom.Name = "CurtainBottom"
	bottom.Position = Vector3.new(0, -height * 0.5, 0)
	bottom.Axis = Vector3.yAxis
	bottom.SecondaryAxis = Vector3.xAxis
	bottom.Parent = carrier
	local top = Instance.new("Attachment")
	top.Name = "CurtainTop"
	top.Position = Vector3.new(0, height * 0.5, 0)
	top.Axis = Vector3.yAxis
	top.SecondaryAxis = Vector3.xAxis
	top.Parent = carrier
	local beam = Instance.new("Beam")
	beam.Name = "RimCurtain"
	beam.Attachment0 = bottom
	beam.Attachment1 = top
	beam.LightEmission = 1
	beam.FaceCamera = false
	beam.Texture = textureUrl
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.TextureSpeed = 0
	beam.Width0 = length
	beam.Width1 = length
	beam.Color = ColorSequence.new(color)
	beam.Transparency = curtainTransparency(spec.baseTransparency)
	beam.Parent = carrier
	return {
		carrier = carrier,
		bottom = bottom,
		top = top,
		beam = beam,
		ax = ax,
		az = az,
		bx = bx,
		bz = bz,
	}
end

local function curtainOutline(piece: Piece, originX: number, originZ: number, segments: number): { { number } }
	local edges: { { number } } = {}
	local function add(ax: number, az: number, bx: number, bz: number)
		table.insert(edges, { ax, az, bx, bz })
	end
	if not piece.sector then
		local sideX, sideZ = -piece.dirZ * piece.halfWidth, piece.dirX * piece.halfWidth
		local nearX, nearZ = originX + piece.dirX * piece.from, originZ + piece.dirZ * piece.from
		local farX, farZ = originX + piece.dirX * piece.to, originZ + piece.dirZ * piece.to
		add(nearX + sideX, nearZ + sideZ, farX + sideX, farZ + sideZ)
		add(nearX - sideX, nearZ - sideZ, farX - sideX, farZ - sideZ)
		add(nearX + sideX, nearZ + sideZ, nearX - sideX, nearZ - sideZ)
		add(farX + sideX, farZ + sideZ, farX - sideX, farZ - sideZ)
		return edges
	end
	local full = piece.halfRad >= math.pi - 1e-4
	local count = if full
		then math.max(8, segments)
		else math.max(3, math.min(segments, math.ceil(math.deg(piece.halfRad) * 2 / 9)))
	local step = piece.halfRad * 2 / count
	local function arc(radius: number)
		for index = 1, count do
			local ax, az = rotate(piece.dirX, piece.dirZ, -piece.halfRad + (index - 1) * step)
			local bx, bz = rotate(piece.dirX, piece.dirZ, -piece.halfRad + index * step)
			add(originX + ax * radius, originZ + az * radius, originX + bx * radius, originZ + bz * radius)
		end
	end
	arc(piece.outer)
	if piece.inner > 0 then
		arc(piece.inner)
	end
	if not full then
		for _, edge in { -piece.halfRad, piece.halfRad } do
			local dx, dz = rotate(piece.dirX, piece.dirZ, edge)
			add(
				originX + dx * piece.inner,
				originZ + dz * piece.inner,
				originX + dx * piece.outer,
				originZ + dz * piece.outer
			)
		end
	end
	return edges
end

local function applyCurtainSpec(
	segment: CurtainSegment,
	floorY: number,
	spec: TelegraphVisualRules.VerticalCurtainSpec,
	color: Color3,
	flashAlpha: number
)
	local height = spec.heightStuds
	local bottomY = floorY + 0.12
	local look = segment.carrier.CFrame.LookVector
	local dir = Vector3.new(look.X, 0, look.Z)
	if dir.Magnitude < 1e-3 then
		return
	end
	dir = dir.Unit
	local pos = segment.carrier.Position
	local mid = Vector3.new(pos.X, bottomY + height * 0.5, pos.Z)
	segment.carrier.Size = Vector3.new(0.12, height, segment.carrier.Size.Z)
	segment.carrier.CFrame = CFrame.lookAt(mid, mid + dir)
	segment.bottom.Position = Vector3.new(0, -height * 0.5, 0)
	segment.top.Position = Vector3.new(0, height * 0.5, 0)
	segment.beam.Color = ColorSequence.new(lerpColor(color, WHITE, flashAlpha))
	segment.beam.Transparency = curtainTransparency(spec.baseTransparency * (1 - flashAlpha))
end

local function surfaceY(floorY: number, topOffset: number, height: number): number
	return EnvironmentRules.computeSlabCenterY(floorY, topOffset, height)
end

local function destroyRecord(key: string)
	local record = records[key]
	if record ~= nil then
		records[key] = nil
		if record.invertedDanger ~= nil then
			record.invertedDanger.folder:Destroy()
		end
		reclaimFolderMeshes(record.folder)
		record.folder:Destroy()
	end
end

local function makeInvisibleAnchor(): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.4, 0.4, 0.4)
	part.Material = Enum.Material.SmoothPlastic
	return part
end

local function takePooledPart(pool: { Part }): Part
	local part = table.remove(pool)
	if part ~= nil then
		return part
	end
	return makeInvisibleAnchor()
end

local function releasePooledPart(pool: { Part }, part: Part)
	part.Parent = nil
	part.CFrame = FAR_AWAY
	part.Transparency = 1
	part.Shape = Enum.PartType.Block
	for _, child in part:GetChildren() do
		if child:IsA("ParticleEmitter") then
			child.Enabled = false
			child:Clear()
		elseif child:IsA("PointLight") or child:IsA("Decal") or child:IsA("Beam") or child:IsA("Attachment") then
			child:Destroy()
		end
	end
	if #pool < MAX_BURST_POOL then
		table.insert(pool, part)
	else
		part:Destroy()
	end
end

local function pulseRimBar(part: BasePart, accentColor: Color3?)
	part.Color = if accentColor ~= nil then lerpColor(accentColor, WHITE, 0.55) else WHITE
	part.Transparency = 0.04
	local size = part.Size
	part.Size = Vector3.new(RIM_WIDTH * PEAK_RIM_SCALE, size.Y, size.Z)
end

local function pulseRimParts(parts: { BasePart }, accentColor: Color3?)
	for _, part in parts do
		pulseRimBar(part, accentColor)
	end
end

local function releaseBurst(burst: Burst)
	for _, entry in burst.parts do
		if entry.pooled and entry.part:IsA("Part") then
			releasePooledPart(burstAnchorPool, entry.part)
		end
	end
	for _, extra in burst.extras do
		if extra:IsA("MeshPart") and burst.shockwaveMeshKey ~= nil and extra == burst.shockwaveMesh then
			releaseMeshClone(burst.shockwaveMeshKey, extra)
		else
			extra:Destroy()
		end
	end
	if burst.anchor ~= nil then
		releasePooledPart(burstAnchorPool, burst.anchor)
		burst.anchor = nil
	end
	burst.light = nil
	burst.pillarBeam = nil
	burst.fallbackRing = nil
	burst.shockwaveMesh = nil
	burst.shockwaveMeshKey = nil
	table.clear(burst.parts)
	table.clear(burst.extras)
end

local function destroyBursts(key: string?)
	for index = #bursts, 1, -1 do
		if key == nil or bursts[index].key == key then
			releaseBurst(bursts[index])
			table.remove(bursts, index)
		end
	end
end

local function releaseAftermath(entry: Aftermath)
	releasePooledPart(aftermathPool, entry.part)
end

local function destroyAftermaths(key: string?)
	for index = #aftermaths, 1, -1 do
		if key == nil or aftermaths[index].key == key then
			releaseAftermath(aftermaths[index])
			table.remove(aftermaths, index)
		end
	end
end

local function destroyBurstPools()
	for _, part in burstAnchorPool do
		part:Destroy()
	end
	table.clear(burstAnchorPool)
	for _, part in aftermathPool do
		part:Destroy()
	end
	table.clear(aftermathPool)
end

local function clearBlindVisual()
	if not blindState.active then
		return
	end
	blindState.active = false
	if blindState.atmosphere ~= nil then
		blindState.atmosphere:Destroy()
		blindState.atmosphere = nil
	end
	if blindState.colorCorrection ~= nil then
		blindState.colorCorrection:Destroy()
		blindState.colorCorrection = nil
	end
	if blindState.overlayGui ~= nil then
		blindState.overlayGui:Destroy()
		blindState.overlayGui = nil
	end
	if blindState.charLight ~= nil then
		blindState.charLight:Destroy()
		blindState.charLight = nil
	end
	for _, saved in blindState.hiddenAtmospheres do
		if saved.inst.Parent ~= nil then
			saved.inst.Density = saved.density
			saved.inst.Haze = saved.haze
		end
	end
	table.clear(blindState.hiddenAtmospheres)
	if blindState.savedFogEnd ~= nil then
		Lighting.FogEnd = blindState.savedFogEnd
		blindState.savedFogEnd = nil
	end
	if blindState.savedFogStart ~= nil then
		Lighting.FogStart = blindState.savedFogStart
		blindState.savedFogStart = nil
	end
	if blindState.savedFogColor ~= nil then
		Lighting.FogColor = blindState.savedFogColor
		blindState.savedFogColor = nil
	end
end

local function updateBlindVisual(now: number)
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		clearBlindVisual()
		return
	end
	local untilAttr = localPlayer:GetAttribute("BossBlindUntil")
	local isBlind = isFinite(untilAttr) and now < (untilAttr :: number)
	if not isBlind then
		clearBlindVisual()
		return
	end
	if not blindState.active then
		blindState.active = true
		blindState.savedFogStart = Lighting.FogStart
		blindState.savedFogEnd = Lighting.FogEnd
		blindState.savedFogColor = Lighting.FogColor
		Lighting.FogColor = Color3.fromRGB(16, 14, 24)
		Lighting.FogStart = 10
		Lighting.FogEnd = 48
		table.clear(blindState.hiddenAtmospheres)
		for _, child in Lighting:GetChildren() do
			if child:IsA("Atmosphere") then
				table.insert(blindState.hiddenAtmospheres, {
					inst = child,
					density = child.Density,
					haze = child.Haze,
				})
				child.Density = 0
				child.Haze = 0
			end
		end
		local atm = Instance.new("Atmosphere")
		atm.Name = "BossBlindAtmosphere"
		atm.Density = 0.62
		atm.Offset = 0
		atm.Color = Color3.fromRGB(18, 16, 28)
		atm.Decay = Color3.fromRGB(0, 0, 0)
		atm.Glare = 0
		atm.Haze = 4.5
		atm.Parent = Lighting
		blindState.atmosphere = atm

		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "BossBlindColorCorrection"
		cc.Brightness = -0.18
		cc.Contrast = 0.12
		cc.Saturation = -0.45
		cc.Parent = Lighting
		blindState.colorCorrection = cc

		local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
		if playerGui ~= nil then
			local gui = Instance.new("ScreenGui")
			gui.Name = "BossBlindOverlay"
			gui.IgnoreGuiInset = true
			gui.DisplayOrder = 18
			gui.ResetOnSpawn = false
			-- Frame edges darkened to simulate a tight ~3-stud forward vision cone in 3rd person.
			local function addBorder(pos: UDim2, size: UDim2)
				local f = Instance.new("Frame")
				f.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
				f.BackgroundTransparency = 0.48
				f.BorderSizePixel = 0
				f.Position = pos
				f.Size = size
				f.Parent = gui
			end
			addBorder(UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.16))
			addBorder(UDim2.fromScale(0, 0.84), UDim2.fromScale(1, 0.16))
			addBorder(UDim2.fromScale(0, 0.16), UDim2.fromScale(0.18, 0.68))
			addBorder(UDim2.fromScale(0.82, 0.16), UDim2.fromScale(0.18, 0.68))
			gui.Parent = playerGui
			blindState.overlayGui = gui
		end
	end
	local char = localPlayer.Character
	local root = if char ~= nil then char:FindFirstChild("HumanoidRootPart") else nil
	if root ~= nil and root:IsA("BasePart") then
		if blindState.charLight == nil or blindState.charLight.Parent ~= root then
			if blindState.charLight ~= nil then
				blindState.charLight:Destroy()
			end
			local light = Instance.new("PointLight")
			light.Name = "BossBlindNearLight"
			light.Color = Color3.fromRGB(220, 230, 255)
			light.Brightness = 2.0
			light.Range = 18
			light.Parent = root
			blindState.charLight = light
		end
	end
end

local function clearAll()
	clearBlindVisual()
	for _, record in records do
		if record.invertedDanger ~= nil then
			record.invertedDanger.folder:Destroy()
		end
		reclaimFolderMeshes(record.folder)
		record.folder:Destroy()
	end
	table.clear(records)
	destroyBursts(nil)
	destroyAftermaths(nil)
end

local function resetState()
	clearAll()
	table.clear(closed)
	instanceId = nil
	resetSeq = -1
end

local function fillProgress(record: Record, now: number): number
	local duration = record.hitStartServerTime - record.startServerTime
	if duration <= 1e-3 then
		return 1
	end
	return math.clamp((now - record.startServerTime) / duration, 0, 1)
end

local function placeBar(part: BasePart, ax: number, az: number, bx: number, bz: number, y: number, width: number)
	local delta = Vector3.new(bx - ax, 0, bz - az)
	local length = math.max(0.05, delta.Magnitude)
	local mid = Vector3.new((ax + bx) * 0.5, y, (az + bz) * 0.5)
	part.Size = Vector3.new(width, part.Size.Y, length)
	part.CFrame = CFrame.lookAt(mid, mid + delta)
end

local function updateSweep(record: Record, sweep: Sweep, now: number)
	local radius = math.min(sweep.maxR, sweep.startR + sweep.speed * math.max(0, now - record.hitStartServerTime))
	local inner = math.max(0, radius - sweep.half)
	local outer = radius + sweep.half
	local layers = EnvironmentRules.DUNGEON_FLOOR_LAYERS
	for _, fill in record.fills do
		fill.piece.inner = inner
		fill.piece.outer = outer
		layoutFill(
			fill,
			record.originX,
			record.originZ,
			surfaceY(record.floorY, layers.telegraphFillTopOffset, THICKNESS),
			1
		)
	end
	local rimY = surfaceY(record.floorY, 0.26, 0.12)
	local step = math.pi * 2 / SWEEP_RIM_SEGMENTS
	for index, part in sweep.rimBars do
		-- Odd bars trace the outer edge, even bars the inner edge.
		local segment = (index - 1) // 2
		local edge = if index % 2 == 1 then outer else inner
		local ax, az = rotate(0, edge, segment * step)
		local bx, bz = rotate(0, edge, (segment + 1) * step)
		placeBar(
			part,
			record.originX + ax,
			record.originZ + az,
			record.originX + bx,
			record.originZ + bz,
			rimY,
			if record.flashed then RIM_WIDTH * PEAK_RIM_SCALE else RIM_WIDTH
		)
		if record.flashed then
			part.Color = WHITE
			part.Transparency = 0
		end
	end
	local markerY = surfaceY(record.floorY, 0.22, 0.04)
	for index, part in sweep.markerBars do
		local marker = (index - 1) // 2
		local side = if index % 2 == 1 then 1 else -1
		local nx, nz = rotate(0, 1, marker * (math.pi * 2 / SWEEP_MARKERS))
		local x = record.originX + nx * radius
		local z = record.originZ + nz * radius
		local half = SWEEP_MARKER_SIZE * 0.5
		placeBar(
			part,
			x - nx * half - nz * SWEEP_MARKER_SIZE * side,
			z - nz * half + nx * SWEEP_MARKER_SIZE * side,
			x + nx * half,
			z + nz * half,
			markerY,
			0.3
		)
	end
	local wallSpec = sweep.wallSpec
	local wallBottom = record.floorY + 0.10
	local wallTop = wallBottom + wallSpec.wallHeightStuds
	local wallCount = #sweep.wallSegments
	if wallCount > 0 then
		local wallStep = math.pi * 2 / wallCount
		for index, segment in sweep.wallSegments do
			local ax, az = rotate(0, radius, (index - 1) * wallStep)
			local bx, bz = rotate(0, radius, index * wallStep)
			local delta = Vector3.new(bx - ax, 0, bz - az)
			local length = math.max(0.05, delta.Magnitude)
			local dir = if delta.Magnitude > 1e-4 then delta.Unit else Vector3.zAxis
			local mid = Vector3.new(
				record.originX + (ax + bx) * 0.5,
				wallBottom + wallSpec.wallHeightStuds * 0.5,
				record.originZ + (az + bz) * 0.5
			)
			segment.carrier.Size = Vector3.new(0.12, wallSpec.wallHeightStuds, length)
			segment.carrier.CFrame = CFrame.lookAt(mid, mid + dir)
			segment.bottom.Position = Vector3.new(0, -wallSpec.wallHeightStuds * 0.5, 0)
			segment.top.Position = Vector3.new(0, wallSpec.wallHeightStuds * 0.5, 0)
			segment.beam.Width0 = length
			segment.beam.Width1 = length
		end
	end
	local crestCount = #sweep.crestBars
	if crestCount > 0 then
		local crestStep = math.pi * 2 / crestCount
		for index, part in sweep.crestBars do
			local ax, az = rotate(0, radius, (index - 1) * crestStep)
			local bx, bz = rotate(0, radius, index * crestStep)
			placeBar(
				part,
				record.originX + ax,
				record.originZ + az,
				record.originX + bx,
				record.originZ + bz,
				wallTop,
				wallSpec.crestThicknessStuds
			)
			part.Color = PALETTES.Jump.accent
			part.Transparency = 0.04
		end
	end
end

local function rayArenaDistance(
	safeX: number,
	safeZ: number,
	safeR: number,
	arenaX: number,
	arenaZ: number,
	arenaR: number,
	ux: number,
	uz: number
): number
	local vx = safeX - arenaX
	local vz = safeZ - arenaZ
	local b = vx * ux + vz * uz
	local c = vx * vx + vz * vz - arenaR * arenaR
	local disc = math.max(0, b * b - c)
	return math.max(safeR + 1, -b + math.sqrt(disc))
end

local function layoutTrapezoid(
	centerPart: BasePart,
	rightWedge: BasePart,
	leftWedge: BasePart,
	originX: number,
	originZ: number,
	y: number,
	dirX: number,
	dirZ: number,
	innerR: number,
	outerR: number,
	tanHalfStep: number,
	transparency: number
)
	local depth = outerR - innerR
	if depth < 0.15 then
		centerPart.Transparency = 1
		rightWedge.Transparency = 1
		leftWedge.Transparency = 1
		return
	end
	centerPart.Transparency = transparency
	rightWedge.Transparency = transparency
	leftWedge.Transparency = transparency
	local origin = Vector3.new(originX, y, originZ)
	-- Local +Z points outward from the safe circle toward the arena perimeter.
	local sliceCf = CFrame.lookAt(origin, origin - Vector3.new(dirX, 0, dirZ))
	local zMid = (innerR + outerR) * 0.5
	local hIn = math.max(0.05, innerR * tanHalfStep)
	local hOut = math.max(hIn + 0.05, outerR * tanHalfStep)
	local wFlank = math.max(0.05, hOut - hIn)
	centerPart.Size = Vector3.new(hIn * 2, THICKNESS, depth)
	centerPart.CFrame = sliceCf * CFrame.new(0, 0, zMid)
	local wedgeSize = Vector3.new(THICKNESS, wFlank, depth)
	rightWedge.Size = wedgeSize
	rightWedge.CFrame = sliceCf * CFrame.new(hIn + wFlank * 0.5, 0, zMid) * CFrame.Angles(0, 0, -math.pi * 0.5)
	leftWedge.Size = wedgeSize
	leftWedge.CFrame = sliceCf * CFrame.new(-(hIn + wFlank * 0.5), 0, zMid) * CFrame.Angles(0, 0, math.pi * 0.5)
end

local function createInvertedDanger(
	originX: number,
	originZ: number,
	floorY: number,
	safeR: number,
	dangerX: number,
	dangerZ: number,
	dangerR: number
): InvertedDanger
	local dangerPalette = PALETTES.Unblockable
	local dangerFolder = Instance.new("Folder")
	dangerFolder.Name = "ArenaDangerCutout"
	local layers = EnvironmentRules.DUNGEON_FLOOR_LAYERS
	local baseY = surfaceY(floorY, layers.telegraphBaseTopOffset, THICKNESS)
	local backingY = surfaceY(floorY, 0.21, 0.06)
	local rimY = surfaceY(floorY, 0.24, RIM_HEIGHT)
	local step = math.pi * 2 / INVERTED_SEGMENTS
	local tanHalfStep = math.tan(step * 0.5)
	local slices: { InvertedSlice } = {}
	for index = 1, INVERTED_SEGMENTS do
		local theta = (index - 0.5) * step
		local ux = math.sin(theta)
		local uz = math.cos(theta)
		local outerR = rayArenaDistance(originX, originZ, safeR, dangerX, dangerZ, dangerR, ux, uz)
		-- Base crimson footprint covering the 150-stud arena outside the safe circle (zero overlap, zero gap).
		local baseCenter = makePart(dangerFolder, dangerPalette.base, Enum.Material.SmoothPlastic, 0.64)
		local baseRight = makePart(dangerFolder, dangerPalette.base, Enum.Material.SmoothPlastic, 0.64, true)
		local baseLeft = makePart(dangerFolder, dangerPalette.base, Enum.Material.SmoothPlastic, 0.64, true)
		layoutTrapezoid(
			baseCenter,
			baseRight,
			baseLeft,
			originX,
			originZ,
			baseY,
			ux,
			uz,
			safeR,
			outerR,
			tanHalfStep,
			0.64
		)
		-- Layer 3 inward-closing crimson countdown fill.
		local fillCenter = makePart(dangerFolder, dangerPalette.accent, Enum.Material.SmoothPlastic, 1)
		local fillRight = makePart(dangerFolder, dangerPalette.accent, Enum.Material.SmoothPlastic, 1, true)
		local fillLeft = makePart(dangerFolder, dangerPalette.accent, Enum.Material.SmoothPlastic, 1, true)
		table.insert(slices, {
			dirX = ux,
			dirZ = uz,
			innerR = safeR,
			outerR = outerR,
			fillCenter = fillCenter,
			fillRight = fillRight,
			fillLeft = fillLeft,
		})
	end
	-- Outer 150-stud boss arena perimeter crimson neon rim so players read the exact arena-wide blast boundary.
	local outerRim: { BasePart } = {}
	local rimStep = math.pi * 2 / INVERTED_RIM_SEGMENTS
	for index = 1, INVERTED_RIM_SEGMENTS do
		local a = (index - 1) * rimStep
		local b = index * rimStep
		local ax, az = dangerX + math.sin(a) * dangerR, dangerZ + math.cos(a) * dangerR
		local bx, bz = dangerX + math.sin(b) * dangerR, dangerZ + math.cos(b) * dangerR
		makeBar(dangerFolder, ax, az, bx, bz, backingY, 1.1, 0.06, BACKING_COLOR, Enum.Material.SmoothPlastic, 0.35)
		local bar = makeBar(
			dangerFolder,
			ax,
			az,
			bx,
			bz,
			rimY,
			0.55,
			0.14,
			dangerPalette.base,
			Enum.Material.Neon,
			RIM_TRANSPARENCY
		)
		if bar ~= nil then
			table.insert(outerRim, bar)
		end
	end
	return {
		folder = dangerFolder,
		slices = slices,
		outerRim = outerRim,
		safeR = safeR,
		dangerX = dangerX,
		dangerZ = dangerZ,
		dangerR = dangerR,
		tanHalfStep = tanHalfStep,
		shown = false,
	}
end

local function updateInvertedDanger(record: Record, danger: InvertedDanger, now: number, isActiveWave: boolean)
	if not isActiveWave then
		if danger.shown then
			danger.shown = false
			danger.folder.Parent = nil
		end
		return
	end
	if not danger.shown then
		danger.shown = true
		danger.folder.Parent = record.folder
	end
	local progress = fillProgress(record, now)
	local fillY = surfaceY(record.floorY, EnvironmentRules.DUNGEON_FLOOR_LAYERS.telegraphFillTopOffset, THICKNESS)
	local alpha = if progress <= 0.01 then 1 else 0.42
	for _, slice in danger.slices do
		-- Sweeps inward from the 150-stud arena rim straight onto the cyan safe circle edge.
		local frontR = slice.outerR - (slice.outerR - slice.innerR) * progress
		layoutTrapezoid(
			slice.fillCenter,
			slice.fillRight,
			slice.fillLeft,
			record.originX,
			record.originZ,
			fillY,
			slice.dirX,
			slice.dirZ,
			frontR,
			slice.outerR,
			danger.tanHalfStep,
			alpha
		)
	end
end

local function updateTether(record: Record)
	local bar = record.tetherBar
	if bar == nil then
		return
	end
	local targetId = record.eyeLockTargetUserId
	if record.locked or targetId == nil then
		bar.Transparency = 1
		return
	end
	local targetPlayer = Players:GetPlayerByUserId(targetId)
	local character = if targetPlayer ~= nil then targetPlayer.Character else nil
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		bar.Transparency = 1
		return
	end
	local a = Vector3.new(record.originX, record.floorY + 3.5, record.originZ)
	local b = root.Position + Vector3.new(0, 1.5, 0)
	local delta = b - a
	local dist = delta.Magnitude
	if dist < 0.5 then
		bar.Transparency = 1
		return
	end
	bar.Transparency = 0.22
	bar.Size = Vector3.new(0.28, 0.28, dist)
	bar.CFrame = CFrame.lookAt((a + b) * 0.5, b)
end

local function updateRotateSweep(record: Record, rot: RotateSweep, now: number)
	local elapsed = math.max(0, now - record.hitStartServerTime)
	local rawAngle = rot.angularSpeed * elapsed * rot.sweepDir
	local angle = math.clamp(rawAngle, -math.pi * 2, math.pi * 2)
	local dirX, dirZ = rotate(rot.baseDirX, rot.baseDirZ, angle)
	local fillY = surfaceY(record.floorY, EnvironmentRules.DUNGEON_FLOOR_LAYERS.telegraphFillTopOffset, THICKNESS)
	for _, fill in record.fills do
		fill.piece.dirX = dirX
		fill.piece.dirZ = dirZ
		layoutFill(fill, record.originX, record.originZ, fillY, 1)
	end
	local rimY = surfaceY(record.floorY, 0.26, 0.14)
	for index, side in { -rot.halfRad, rot.halfRad } do
		local bar = rot.edgeBars[index]
		if bar ~= nil then
			local sx, sz = rotate(dirX, dirZ, side)
			placeBar(
				bar,
				record.originX + sx * rot.innerSafeRadius,
				record.originZ + sz * rot.innerSafeRadius,
				record.originX + sx * rot.radius,
				record.originZ + sz * rot.radius,
				rimY,
				if record.flashed then RIM_WIDTH * 1.4 * PEAK_RIM_SCALE else RIM_WIDTH * 1.4
			)
			if record.flashed then
				bar.Color = WHITE
				bar.Transparency = 0
			end
		end
	end
	local spark = rot.sparkAnchor
	if spark ~= nil then
		local tip = rot.radius * 0.75
		spark.CFrame = CFrame.new(record.originX + dirX * tip, record.floorY + 0.18, record.originZ + dirZ * tip)
	end
end

local function normalizeDir2(dx: number, dz: number): (number, number)
	local len = math.sqrt(dx * dx + dz * dz)
	if len <= 1e-6 then
		return 0, 1
	end
	return dx / len, dz / len
end

local function recordBasisCFrame(originX: number, floorY: number, originZ: number, dirX: number, dirZ: number): CFrame
	local ndx, ndz = normalizeDir2(dirX, dirZ)
	local origin = Vector3.new(originX, floorY, originZ)
	return CFrame.lookAt(origin, origin + Vector3.new(ndx, 0, ndz))
end

local function findArenaBossRoot(): BasePart?
	for bossModel in trackedBossModels do
		if bossModel.Parent ~= nil then
			local attr = bossModel:GetAttribute("BossInstanceId")
			if instanceId == nil or attr == nil or attr == instanceId then
				local primary = bossModel.PrimaryPart or bossModel:FindFirstChild("HumanoidRootPart")
				if primary ~= nil and primary:IsA("BasePart") then
					return primary
				end
			end
		end
	end
	return nil
end

local function applyRecordTransform(record: Record)
	if #record.staticParts == 0 and #record.fills == 0 then
		return
	end
	local ndx, ndz = normalizeDir2(record.dirX, record.dirZ)
	record.dirX = ndx
	record.dirZ = ndz
	local worldCf = recordBasisCFrame(record.originX, record.floorY, record.originZ, ndx, ndz)
	for _, entry in record.staticParts do
		if entry.part.Parent ~= nil then
			entry.part.CFrame = worldCf * entry.localCf
		end
	end
	for index, fill in record.fills do
		local baseDir = record.fillBaseDirs[index]
		if baseDir ~= nil then
			local rx, rz =
				BossPoseRules.rotateTelegraphFillDir(baseDir.x, baseDir.z, record.baseDirX, record.baseDirZ, ndx, ndz)
			fill.piece.dirX = rx
			fill.piece.dirZ = rz
		end
	end
end

local function updateRecordFollow(record: Record, dt: number)
	if record.locked or record.isHazard or record.invertedDanger ~= nil then
		return
	end
	local goalX = record.targetOriginX
	local goalZ = record.targetOriginZ
	local goalDirX = record.targetDirX
	local goalDirZ = record.targetDirZ
	local hasClientSource = false

	if record.originRef == "TargetPos" and record.followTargetUserId ~= nil then
		local targetPlayer = Players:GetPlayerByUserId(record.followTargetUserId)
		local character = if targetPlayer ~= nil then targetPlayer.Character else nil
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if root ~= nil and root:IsA("BasePart") then
			goalX = root.Position.X
			goalZ = root.Position.Z
			hasClientSource = true
		end
	elseif record.followBoss then
		local bossRoot = findArenaBossRoot()
		if bossRoot ~= nil then
			goalX = bossRoot.Position.X
			goalZ = bossRoot.Position.Z
			hasClientSource = true
			if record.followTargetUserId ~= nil then
				local targetPlayer = Players:GetPlayerByUserId(record.followTargetUserId)
				local character = if targetPlayer ~= nil then targetPlayer.Character else nil
				local targetRoot = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
				if targetRoot ~= nil and targetRoot:IsA("BasePart") then
					local dx = targetRoot.Position.X - goalX
					local dz = targetRoot.Position.Z - goalZ
					if dx * dx + dz * dz > 1e-4 then
						goalDirX, goalDirZ = normalizeDir2(dx, dz)
					end
				end
			else
				local look = bossRoot.CFrame.LookVector
				if look.X * look.X + look.Z * look.Z > 1e-4 then
					goalDirX, goalDirZ = normalizeDir2(look.X, look.Z)
				end
			end
		end
	end

	if not hasClientSource then
		-- Still smoothly interpolate toward latest SnapshotSync target.
		local dx = goalX - record.originX
		local dz = goalZ - record.originZ
		local dDot = goalDirX * record.dirX + goalDirZ * record.dirZ
		if dx * dx + dz * dz < 1e-6 and dDot > 0.99999 then
			return
		end
	end

	local alpha = 1 - math.exp(-22 * math.clamp(dt, 0, 0.1))
	record.originX += (goalX - record.originX) * alpha
	record.originZ += (goalZ - record.originZ) * alpha
	local curAngle = math.atan2(record.dirX, record.dirZ)
	local targetAngle = math.atan2(goalDirX, goalDirZ)
	local diff = ((targetAngle - curAngle + math.pi) % (math.pi * 2)) - math.pi
	local nextAngle = curAngle + diff * alpha
	record.dirX = math.sin(nextAngle)
	record.dirZ = math.cos(nextAngle)
	applyRecordTransform(record)
end

local function updateFoxCircle(record: Record, now: number)
	local locked = record.locked
	local start = record.lockedAt or record.startServerTime
	local remaining =
		math.clamp((record.hitStartServerTime - now) / math.max(record.hitStartServerTime - start, 0.001), 0, 1)
	local radius = record.footprintRadius
	local segments = #record.rim / 2
	local step = 2 * math.pi / segments
	for index, bar in record.rim do
		local countdown = index > segments
		if now >= record.hitStartServerTime or now < record.startServerTime or (countdown and not locked) then
			bar.Transparency = 1
			continue
		end
		-- Keep the actual damage boundary visible while the inner clock contracts.
		local r = if countdown then radius * math.max(0.04, remaining) else radius
		local angle = (index - 1) * step
		local finish = angle + step * (if countdown then 1 else 0.58)
		bar.Color = if countdown then lerpColor(record.palette.accent, WHITE, 0.45) else record.palette.base
		bar.Transparency = if countdown then 0.03 elseif locked then 0.28 else 0.45
		placeBar(
			bar,
			record.originX + r * math.cos(angle),
			record.originZ + r * math.sin(angle),
			record.originX + r * math.cos(finish),
			record.originZ + r * math.sin(finish),
			record.floorY + (if countdown then 0.25 else 0.2),
			if countdown then 0.42 else 0.16
		)
	end
end

local function updateRecord(record: Record, now: number, isActiveInverted: boolean?, dt: number?)
	if dt ~= nil and dt > 0 then
		updateRecordFollow(record, dt)
	end
	updateTether(record)
	if record.patternCode == "P015" and not record.isHazard then
		updateFoxCircle(record, now)
		return
	end
	local inverted = record.invertedDanger
	if inverted ~= nil then
		local active = isActiveInverted == true
		updateInvertedDanger(record, inverted, now, active)
		local label = record.sequenceLabel
		if label ~= nil then
			label.TextColor3 = if active then Color3.fromRGB(253, 224, 71) else WHITE
		end
		-- Safe circle stays steady ice-cyan (the crimson 150-stud cutout carries the countdown fill).
		return
	end
	local rot = record.rotateSweep
	if rot ~= nil then
		updateRotateSweep(record, rot, now)
		return
	end
	local sweep = record.sweep
	if sweep ~= nil then
		updateSweep(record, sweep, now)
		return
	end
	local progress = fillProgress(record, now)
	local floorOffsets = EnvironmentRules.DUNGEON_FLOOR_LAYERS
	local y = surfaceY(record.floorY, floorOffsets.telegraphFillTopOffset, THICKNESS)
	local reduced = currentReducedVfx()
	local timeToHit = record.hitStartServerTime - now
	local timeSinceLock = if record.lockedAt ~= nil then now - record.lockedAt else nil
	local vis = TelegraphVisualRules.computeFillVisualState(progress, record.locked, timeToHit, timeSinceLock, reduced)
	local curtainSpec =
		TelegraphVisualRules.computeVerticalCurtainSpec(record.defenseTag, record.locked, reduced, isMobileClient())
	local edgeColor = lerpColor(record.palette.accent, WHITE, vis.peakPulseAlpha)
	for _, fill in record.fills do
		layoutFill(fill, record.originX, record.originZ, y, progress)
		if fill.useMesh then
			local meshT = if fill.coneLike then coneFillTransparency(vis.fillTransparency) else vis.fillTransparency
			local meshColor = lerpColor(record.palette.base, WHITE, vis.peakPulseAlpha * 0.55)
			for _, part in fill.parts do
				part.Transparency = meshT
				part.Color = meshColor
			end
		elseif fill.coneLike then
			local coneT = coneFillTransparency(vis.fillTransparency)
			for _, part in fill.parts do
				part.Transparency = coneT
				part.Color = lerpColor(record.palette.base, WHITE, vis.peakPulseAlpha * 0.65)
			end
		elseif fill.useTexture then
			for _, image in fill.images do
				image.ImageTransparency = vis.fillTransparency
				image.ImageColor3 = lerpColor(record.palette.base, WHITE, vis.peakPulseAlpha * 0.55)
			end
			for _, part in fill.parts do
				part.Transparency = 1
			end
			if fill.overlay ~= nil then
				fill.overlay.Transparency = 1
			end
		else
			for _, part in fill.parts do
				part.Transparency = vis.fillTransparency
				part.Color = lerpColor(record.palette.base, WHITE, vis.peakPulseAlpha * 0.55)
			end
		end
		if #fill.leadingParts > 0 then
			layoutLeadingEdges(
				fill,
				record.originX,
				record.originZ,
				y + 0.03,
				progress,
				vis.leadingEdgeWidth,
				vis.leadingEdgeTransparency * (1 - vis.peakPulseAlpha * 0.5),
				edgeColor
			)
		end
	end
	if not record.flashed then
		local rimTransparency = if record.locked then 0.12 else 0.36
		rimTransparency *= 1 - vis.lockFlashAlpha
		local rimColor = lerpColor(record.palette.base, WHITE, vis.lockFlashAlpha)
		local rimWidth = RIM_WIDTH * vis.lockSnapScale
		for _, part in record.rim do
			part.Transparency = rimTransparency
			part.Color = rimColor
			part.Size = Vector3.new(rimWidth, part.Size.Y, part.Size.Z)
		end
		for _, segment in record.curtains do
			if record.locked then
				applyCurtainSpec(segment, record.floorY, curtainSpec, record.palette.base, vis.lockFlashAlpha)
			else
				segment.beam.Color = ColorSequence.new(lerpColor(record.palette.base, WHITE, vis.lockFlashAlpha))
				segment.beam.Transparency = curtainTransparency(curtainSpec.baseTransparency * (1 - vis.lockFlashAlpha))
			end
		end
	end
end

-- Stud-scaled 3D number marker (1 / 2 / 3) for sequential memory circles (P036).
local function attachSequenceBadge(
	parent: Instance,
	originX: number,
	originZ: number,
	floorY: number,
	seqIndex: number,
	isSafeZone: boolean
): TextLabel
	local anchor = makePart(parent, WHITE, Enum.Material.SmoothPlastic, 1)
	anchor.Name = "SeqAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(originX, floorY + 3.2, originZ)
	local gui = Instance.new("BillboardGui")
	gui.Name = "SequenceBadge"
	-- Stud-based scale so world proportion stays identical across Mobile, Tablet, and 4K PC.
	local studs = if isSafeZone then 9 else 7
	gui.Size = UDim2.fromScale(studs, studs)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 240
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Name = "Number"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = tostring(seqIndex)
	label.TextScaled = true
	label.TextColor3 = WHITE
	label.TextStrokeColor3 = if isSafeZone then Color3.fromRGB(8, 51, 68) else BACKING_COLOR
	label.TextStrokeTransparency = 0.08
	label.Parent = gui
	return label
end

local function pieceFootprintRadius(piece: Piece): number
	if piece.sector then
		return math.max(0, piece.outer)
	end
	local reach = math.max(math.abs(piece.from), math.abs(piece.to))
	return reach + math.max(0, piece.halfWidth)
end

local function recordFootprintRadius(pieces: { Piece }, geometry: BossPatternStageRules.StageGeometry): number
	local radius = 0
	for _, piece in pieces do
		radius = math.max(radius, pieceFootprintRadius(piece))
	end
	if isFinite(geometry.radius) then
		radius = math.max(radius, geometry.radius :: number)
	end
	if isFinite(geometry.outerRadius) then
		radius = math.max(radius, geometry.outerRadius :: number)
	end
	if radius <= 0 then
		return 8
	end
	return radius
end

local function createJumpWaveWall(
	parent: Instance,
	wallSpec: TelegraphVisualRules.JumpWaveWallSpec,
	color: Color3,
	accent: Color3
): ({ WaveWallSegment }, { BasePart })
	local wallSegments: { WaveWallSegment } = {}
	local crestBars: { BasePart } = {}
	local textureUrl = TelegraphVfxAssets.getTextureUrl("JumpWaveWall")
	if wallSpec.showWallBeam then
		for _ = 1, wallSpec.wallSegments do
			local carrier = makePart(parent, color, Enum.Material.SmoothPlastic, 1)
			carrier.Name = "JumpWaveWallCarrier"
			carrier.Size = Vector3.new(0.12, wallSpec.wallHeightStuds, 1)
			local bottom = Instance.new("Attachment")
			bottom.Name = "WaveBottom"
			bottom.Axis = Vector3.yAxis
			bottom.SecondaryAxis = Vector3.xAxis
			bottom.Parent = carrier
			local top = Instance.new("Attachment")
			top.Name = "WaveTop"
			top.Axis = Vector3.yAxis
			top.SecondaryAxis = Vector3.xAxis
			top.Parent = carrier
			local beam = Instance.new("Beam")
			beam.Name = "JumpWaveWall"
			beam.Attachment0 = bottom
			beam.Attachment1 = top
			beam.LightEmission = 1
			beam.FaceCamera = false
			beam.Texture = textureUrl
			beam.TextureMode = Enum.TextureMode.Stretch
			beam.TextureSpeed = 0
			beam.Width0 = 1
			beam.Width1 = 1
			beam.Color = ColorSequence.new(color, accent)
			beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.18),
				NumberSequenceKeypoint.new(0.7, 0.42),
				NumberSequenceKeypoint.new(1, 0.85),
			})
			beam.Parent = carrier
			table.insert(wallSegments, {
				carrier = carrier,
				bottom = bottom,
				top = top,
				beam = beam,
			})
		end
	end
	for _ = 1, wallSpec.wallSegments do
		local bar = makePart(parent, accent, Enum.Material.Neon, 0.04)
		bar.Name = "JumpWaveCrest"
		bar.Size = Vector3.new(wallSpec.crestThicknessStuds, 0.10, 1)
		table.insert(crestBars, bar)
	end
	return wallSegments, crestBars
end

local function attachResidualPolish(
	folder: Folder,
	originX: number,
	originZ: number,
	floorY: number,
	palette: Palette,
	patternCode: string?
): ({ Texture }, { ImageLabel })
	local textures: { Texture } = {}
	local images: { ImageLabel } = {}
	local gridUrl = TelegraphVfxAssets.getTextureUrl("FillGridNoise")
	for _, descendant in folder:GetDescendants() do
		if descendant:IsA("Texture") then
			table.insert(textures, descendant)
		elseif descendant:IsA("ImageLabel") then
			table.insert(images, descendant)
		elseif descendant:IsA("BasePart") and gridUrl ~= "" then
			local existing = descendant:FindFirstChild("FillGridNoise")
			if existing == nil and descendant.Name == "TelegraphOverlay" then
				local texture = Instance.new("Texture")
				texture.Name = "FillGridNoise"
				texture.Face = Enum.NormalId.Top
				texture.Texture = gridUrl
				texture.StudsPerTileU = 6
				texture.StudsPerTileV = 6
				texture.Transparency = 0.55
				texture.Parent = descendant
				table.insert(textures, texture)
			end
		end
	end
	local anchor = makePart(folder, palette.accent, Enum.Material.SmoothPlastic, 1)
	anchor.Name = "ResidualBubbleAnchor"
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.CFrame = CFrame.new(originX, floorY + 0.22, originZ)
	local elementSpec = currentElementSpec(patternCode)
	local residualColor = rgbColor(elementSpec.residualRgb)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "ResidualBubbles"
	emitter.Color = ColorSequence.new(residualColor, residualColor)
	emitter.LightEmission = 0.7
	emitter.Size = NumberSequence.new(0.28, 0.08)
	emitter.Lifetime = NumberRange.new(0.6, 1.0)
	emitter.Rate = 8
	emitter.Speed = NumberRange.new(0.6, 1.4)
	emitter.SpreadAngle = Vector2.new(18, 18)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Acceleration = Vector3.new(0, 1.2, 0)
	emitter.Parent = anchor
	return textures, images
end

local function attachRotateSpark(folder: Folder, palette: Palette): BasePart
	local anchor = makePart(folder, palette.accent, Enum.Material.SmoothPlastic, 1)
	anchor.Name = "RotateBreathSpark"
	anchor.Size = Vector3.new(0.35, 0.35, 0.35)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "BreathGroundSparks"
	emitter.Color = ColorSequence.new(palette.accent, WHITE)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new(0.22, 0.04)
	emitter.Lifetime = NumberRange.new(0.18, 0.32)
	emitter.Rate = 22
	emitter.Speed = NumberRange.new(2, 5)
	emitter.SpreadAngle = Vector2.new(40, 40)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Acceleration = Vector3.new(0, -18, 0)
	emitter.Drag = 3
	emitter.Squash = NumberSequence.new(0.6)
	emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	emitter.Parent = anchor
	return anchor
end

local function createRecord(key: string, packet: any, previous: Record?): Record
	local geometry = packet.geometry :: BossPatternStageRules.StageGeometry
	local tag = if geometry.isSafeArea == true then "SafeArea" else packet.defenseTag
	if packet.gazeMode == "LookAt" then
		tag = "GazeBlue"
	elseif packet.gazeMode == "LookAway" then
		tag = "GazeRed"
	end
	if type(tag) ~= "string" or PALETTES[tag] == nil then
		tag = "Unblockable"
	end
	local palette = PALETTES[tag]
	local folder = Instance.new("Folder")
	folder.Name = key
	local originX, originZ, floorY = packet.originX, packet.originZ, packet.floorY
	local layers = EnvironmentRules.DUNGEON_FLOOR_LAYERS
	local footprintY = surfaceY(floorY, layers.telegraphBaseTopOffset, THICKNESS)
	local backingY = surfaceY(floorY, 0.21, 0.06)
	local markerY = surfaceY(floorY, 0.22, 0.04)
	local rimY = surfaceY(floorY, 0.24, RIM_HEIGHT)
	local pieces = buildPieces(geometry, packet.dirX, packet.dirZ)
	local isHazard = packet.isHazard == true
	local isResidual = packet.isResidual == true
	local patternCode: string? = if type(packet.patternCode) == "string" then packet.patternCode else nil
	local isHeavy = packet.isHazard ~= true and HEAVY_PATTERNS[packet.patternCode] == true
	local footprintRadius = recordFootprintRadius(pieces, geometry)
	local residualTextures: { Texture } = {}
	local residualImages: { ImageLabel } = {}
	local ringStartR = if isFinite(packet.ringStartR) then packet.ringStartR else nil
	local ringSpeed = if isFinite(packet.ringSpeed) then packet.ringSpeed else nil
	local ringMaxR = if isFinite(packet.ringMaxR) then packet.ringMaxR else nil
	local angularSpeed = if isFinite(packet.angularSpeedRadPerSec) then packet.angularSpeedRadPerSec else nil
	local sweeping = isHazard and packet.hitMode == "Swept" and ringSpeed ~= nil and ringSpeed > 0
	local rotating = isHazard
		and packet.hitMode == "Swept"
		and geometry.shape == "Cone"
		and angularSpeed ~= nil
		and angularSpeed > 0
	local fills: { FillLayer } = {}
	local rim: { BasePart } = {}
	local curtains: { CurtainSegment } = {}
	local sweep: Sweep? = nil
	local rotateSweep: RotateSweep? = nil
	local reduced = currentReducedVfx()
	local isLocked = packet.locked == true or packet.kind == "Lock"
	local backing = TelegraphVisualRules.resolveBiomeBackingSpec(currentFloor())
	local curtainSpec = TelegraphVisualRules.computeVerticalCurtainSpec(tag, isLocked, reduced, isMobileClient())
	local curtainUrl = TelegraphVfxAssets.getTextureUrl("RimCurtain")
	local footprintVis = TelegraphVisualRules.computeFillVisualState(1, isLocked, 1, nil, reduced)
	local footprintT = math.clamp(footprintVis.footprintTransparency - backing.footprintContrastBoost, 0.12, 1)
	local backingWidth = BACKING_WIDTH * backing.backingWidthMult
	local rimTransparency = if isLocked then 0.12 else 0.36
	if rotating then
		local halfRad = math.rad(math.clamp(geometry.halfAngleDeg or 22, 5, 180))
		local radius = geometry.radius :: number
		local innerSafe = if isFinite(packet.innerSafeRadius) then math.max(0, packet.innerSafeRadius) else 0
		local dirLen = math.sqrt(packet.dirX * packet.dirX + packet.dirZ * packet.dirZ)
		local bdx, bdz =
			if dirLen > 1e-6 then packet.dirX / dirLen else 0, if dirLen > 1e-6 then packet.dirZ / dirLen else 1
		local conePiece = sectorPiece(bdx, bdz, halfRad, innerSafe, radius)
		table.insert(fills, createFill(folder, conePiece, palette.accent, 0.34))
		local edgeBars: { BasePart } = {}
		for _ = 1, 2 do
			local bar = makePart(folder, palette.accent, Enum.Material.Neon, 0.08)
			bar.Size = Vector3.new(RIM_WIDTH * 1.4, 0.14, 1)
			table.insert(edgeBars, bar)
		end
		if innerSafe > 0 then
			-- Thin Ice Cyan inner safe-band ring so melee players see the walkable safe band around the boss.
			local safePalette = PALETTES.SafeArea
			local step = math.pi * 2 / 32
			for index = 1, 32 do
				local ax, az = rotate(0, innerSafe, (index - 1) * step)
				local bx, bz = rotate(0, innerSafe, index * step)
				makeBar(
					folder,
					originX + ax,
					originZ + az,
					originX + bx,
					originZ + bz,
					rimY,
					0.3,
					0.1,
					safePalette.accent,
					Enum.Material.Neon,
					0.2
				)
			end
		end
		local sparkAnchor: BasePart? = nil
		if not reduced then
			sparkAnchor = attachRotateSpark(folder, palette)
		end
		rotateSweep = {
			baseDirX = bdx,
			baseDirZ = bdz,
			angularSpeed = angularSpeed :: number,
			sweepDir = if packet.sweepDir == -1 then -1 else 1,
			halfRad = halfRad,
			radius = radius,
			innerSafeRadius = innerSafe,
			edgeBars = edgeBars,
			beamCuePlayed = previous ~= nil and previous.rotateSweep ~= nil and previous.rotateSweep.beamCuePlayed,
			sparkAnchor = sparkAnchor,
		}
	elseif sweeping then
		local half = (geometry.ringThickness or BossPatternStageRules.DEFAULT_RING_THICKNESS) * 0.5
		local speed = ringSpeed :: number
		local startR = ringStartR or (geometry.radius :: number)
		local rimBars: { BasePart } = {}
		local markerBars: { BasePart } = {}
		for _ = 1, SWEEP_RIM_SEGMENTS * 2 do
			local bar = makePart(folder, palette.base, Enum.Material.Neon, RIM_TRANSPARENCY)
			bar.Size = Vector3.new(RIM_WIDTH, 0.12, RIM_WIDTH)
			table.insert(rimBars, bar)
		end
		for _ = 1, SWEEP_MARKERS * 2 do
			local bar = makePart(folder, palette.accent, Enum.Material.Neon, MARKER_TRANSPARENCY)
			bar.Size = Vector3.new(0.3, 0.04, 0.3)
			table.insert(markerBars, bar)
		end
		local band = sectorPiece(0, 1, math.pi, math.max(0, startR - half), startR + half)
		table.insert(fills, createFill(folder, band, palette.base, FILL_TRANSPARENCY, false))
		local wallSpec = TelegraphVisualRules.computeJumpWaveWallSpec(geometry.waveHeight, reduced, isMobileClient())
		local wallSegments, crestBars = createJumpWaveWall(folder, wallSpec, PALETTES.Jump.base, PALETTES.Jump.accent)
		sweep = {
			startR = startR,
			speed = speed,
			maxR = ringMaxR or (startR + speed * math.max(0, packet.hitEndServerTime - packet.hitStartServerTime)),
			half = half,
			rimBars = rimBars,
			markerBars = markerBars,
			wallSpec = wallSpec,
			wallSegments = wallSegments,
			crestBars = crestBars,
		}
	end
	local isInvertedSafe = geometry.invertHit == true
		and geometry.shape == "Circle"
		and isFinite(geometry.radius)
		and isFinite(geometry.dangerOriginX)
		and isFinite(geometry.dangerOriginZ)
		and isFinite(geometry.dangerRadius)
	local invertedDanger: InvertedDanger? = nil
	if isInvertedSafe then
		invertedDanger = createInvertedDanger(
			originX,
			originZ,
			floorY,
			geometry.radius :: number,
			geometry.dangerOriginX :: number,
			geometry.dangerOriginZ :: number,
			geometry.dangerRadius :: number
		)
	end
	local foxCircle = patternCode == "P015" and not isHazard
	if foxCircle then
		local segments = if reduced or isMobileClient() then 20 else 32
		for _ = 1, segments * 2 do
			local bar = makePart(folder, palette.base, Enum.Material.Neon, 1)
			bar.Size = Vector3.new(0.16, RIM_HEIGHT, 1)
			table.insert(rim, bar)
		end
	end
	for _, piece in if sweeping or rotating or foxCircle then {} else pieces do
		local footprint = createFill(folder, piece, palette.base, footprintT)
		layoutFill(footprint, originX, originZ, footprintY, 1)
		decorateFillLayer(folder, footprint, originX, originZ, footprintY, palette.base, footprintT, 1, false)
		if not isResidual and not isInvertedSafe then
			-- Donut countdown fills sweep outward from inner -> outer, so never scale a fixed-hole Donut mesh.
			local allowFillMesh = not (piece.sector and piece.inner > 0)
			local fill = createFill(folder, piece, palette.base, FILL_TRANSPARENCY, allowFillMesh)
			fill.leadingParts = createLeadingEdges(folder, piece, palette.accent, curtainSpec.segments)
			table.insert(fills, fill)
		end
		drawMarkers(folder, piece, originX, originZ, markerY, tag, palette.accent)
		for _, edge in outline(piece, originX, originZ) do
			local ax, az, bx, bz = edge[1], edge[2], edge[3], edge[4]
			makeBar(
				folder,
				ax,
				az,
				bx,
				bz,
				backingY,
				backingWidth,
				0.04,
				BACKING_COLOR,
				Enum.Material.SmoothPlastic,
				backing.backingTransparency
			)
			local bar = makeBar(
				folder,
				ax,
				az,
				bx,
				bz,
				rimY,
				RIM_WIDTH,
				RIM_HEIGHT,
				palette.base,
				Enum.Material.Neon,
				rimTransparency
			)
			if bar ~= nil then
				table.insert(rim, bar)
			end
		end
		if curtainSpec.enabled and curtainUrl ~= "" then
			for _, edge in curtainOutline(piece, originX, originZ, curtainSpec.segments) do
				local segment = createCurtainSegment(
					folder,
					edge[1],
					edge[2],
					edge[3],
					edge[4],
					floorY,
					palette.base,
					curtainSpec,
					curtainUrl
				)
				if segment ~= nil then
					table.insert(curtains, segment)
				end
			end
		end
	end
	if not sweeping and not rotating then
		local fillY = surfaceY(floorY, layers.telegraphFillTopOffset, THICKNESS)
		for _, fill in fills do
			layoutFill(fill, originX, originZ, fillY, 0)
			decorateFillLayer(folder, fill, originX, originZ, fillY, palette.base, FILL_TRANSPARENCY, 0, true)
		end
	end
	if isResidual and not reduced then
		residualTextures, residualImages = attachResidualPolish(folder, originX, originZ, floorY, palette, patternCode)
	end
	local seqIndex: number? = if isFinite(packet.sequenceIndex) and packet.sequenceIndex >= 1
		then math.floor(packet.sequenceIndex)
		else nil
	local seqLabel: TextLabel? = nil
	if seqIndex ~= nil then
		seqLabel = attachSequenceBadge(folder, originX, originZ, floorY, seqIndex, isInvertedSafe)
	end
	local eyeLockTargetUserId: number? = if isFinite(packet.eyeLockTargetUserId)
		then math.floor(packet.eyeLockTargetUserId)
		else nil
	local tetherBar: BasePart? = nil
	if eyeLockTargetUserId ~= nil and not isLocked then
		local bar = makePart(folder, palette.accent, Enum.Material.Neon, 0.22)
		bar.Name = "EyeLockTether"
		bar.Size = Vector3.new(0.28, 0.28, 0.5)
		tetherBar = bar
	end
	local initDirX, initDirZ = normalizeDir2(packet.dirX, packet.dirZ)
	local baseCf = recordBasisCFrame(originX, floorY, originZ, initDirX, initDirZ)
	local fillPartSet: { [BasePart]: boolean } = {}
	for _, fill in fills do
		for _, part in fill.parts do
			fillPartSet[part] = true
		end
	end
	if tetherBar ~= nil then
		fillPartSet[tetherBar] = true
	end
	for _, fill in fills do
		for _, part in fill.leadingParts do
			fillPartSet[part] = true
		end
		if fill.overlay ~= nil then
			fillPartSet[fill.overlay] = true
		end
	end
	local staticParts: { StaticPartEntry } = {}
	if not sweeping and not rotating and invertedDanger == nil then
		for _, child in folder:GetChildren() do
			if child:IsA("BasePart") and not fillPartSet[child] then
				table.insert(staticParts, {
					part = child,
					localCf = baseCf:ToObjectSpace(child.CFrame),
				})
			end
		end
	end
	local fillBaseDirs: { { x: number, z: number } } = {}
	for _, fill in fills do
		table.insert(fillBaseDirs, { x = fill.piece.dirX, z = fill.piece.dirZ })
	end
	local followTargetUserId: number? = if isFinite(packet.followTargetUserId)
		then math.floor(packet.followTargetUserId)
		else nil
	local record: Record = {
		key = key,
		seq = packet.seq,
		originX = originX,
		originZ = originZ,
		dirX = initDirX,
		dirZ = initDirZ,
		targetOriginX = originX,
		targetOriginZ = originZ,
		targetDirX = initDirX,
		targetDirZ = initDirZ,
		baseDirX = initDirX,
		baseDirZ = initDirZ,
		originRef = if type(packet.originRef) == "string" then packet.originRef else nil,
		followBoss = packet.followBoss == true,
		followTargetUserId = followTargetUserId,
		floorY = floorY,
		startServerTime = packet.startServerTime,
		hitStartServerTime = packet.hitStartServerTime,
		hitEndServerTime = packet.hitEndServerTime,
		palette = palette,
		pieces = pieces,
		folder = folder,
		fills = fills,
		fillBaseDirs = fillBaseDirs,
		staticParts = staticParts,
		rim = rim,
		curtains = curtains,
		flashed = isHazard or (previous ~= nil and previous.flashed),
		burst = isHazard or (previous ~= nil and previous.burst),
		hitMode = if type(packet.hitMode) == "string" then packet.hitMode else nil,
		defenseTag = tag,
		isHazard = isHazard,
		isResidual = isResidual,
		patternCode = patternCode,
		isHeavy = isHeavy,
		footprintRadius = footprintRadius,
		residualTextures = residualTextures,
		residualImages = residualImages,
		ringStartR = ringStartR,
		ringSpeed = ringSpeed,
		ringMaxR = ringMaxR,
		jumpWavePlayed = previous ~= nil and previous.jumpWavePlayed,
		sweep = sweep,
		rotateSweep = rotateSweep,
		locked = isLocked,
		lockedAt = if isLocked
			then (if previous ~= nil and previous.lockedAt ~= nil
				then previous.lockedAt
				else Workspace:GetServerTimeNow())
			else nil,
		sequenceIndex = seqIndex,
		sequenceLabel = seqLabel,
		eyeLockTargetUserId = eyeLockTargetUserId,
		tetherBar = tetherBar,
		invertedDanger = invertedDanger,
	}
	updateRecord(record, Workspace:GetServerTimeNow(), false, 0)
	folder.Parent = ensureRoot()
	return record
end

local function playPeakCue(hitStart: number)
	-- One peak sound per detonation moment, however many telegraphs share it.
	local clock = os.clock()
	if math.abs(hitStart - lastPeakHitStart) <= PEAK_DEDUPE_SEC or clock - lastPeakClock < PEAK_DEDUPE_SEC then
		return
	end
	lastPeakHitStart = hitStart
	lastPeakClock = clock
	if not SoundManager.playCue("BossTelegraphPeak") then
		SoundManager.playCue("BossTelegraph", { playbackSpeed = 1.35 })
	end
end

local function ensureNamedEmitter(parent: BasePart, name: string): ParticleEmitter
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("ParticleEmitter") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Rate = 0
	emitter.Enabled = false
	emitter.Parent = parent
	return emitter
end

local function burstDetonationCenter(record: Record): (number, number)
	local x, z = record.originX, record.originZ
	local first = record.pieces[1]
	if first ~= nil and #record.pieces == 1 then
		local reach = 0
		if not first.sector then
			reach = (first.from + first.to) * 0.5
		elseif first.halfRad < math.pi - 1e-4 then
			reach = first.outer * 0.6
		end
		x += first.dirX * reach
		z += first.dirZ * reach
	end
	return x, z
end

local function spawnAftermath(record: Record, spec: TelegraphVisualRules.BurstImpactSpec, x: number, z: number)
	if spec.aftermathDurationSec <= 0 then
		return
	end
	while #aftermaths >= spec.maxConcurrentAftermaths do
		local oldest = table.remove(aftermaths, 1)
		if oldest ~= nil then
			releaseAftermath(oldest)
		end
	end
	local part = takePooledPart(aftermathPool)
	part.Name = "TelegraphAftermath"
	part.Shape = Enum.PartType.Block
	part.Size = Vector3.new(spec.aftermathDiameterStuds, 0.05, spec.aftermathDiameterStuds)
	part.Transparency = 1
	part.CFrame = CFrame.new(x, record.floorY + 0.06, z)
	part.Parent = ensureRoot()
	local decal = Instance.new("Decal")
	decal.Name = "AftermathDecal"
	decal.Face = Enum.NormalId.Top
	local elementSpec = currentElementSpec(record.patternCode)
	decal.Texture = TelegraphVfxAssets.getTextureUrl(elementSpec.aftermathDecalKey)
	decal.Transparency = 0
	decal.Parent = part
	table.insert(aftermaths, {
		key = record.key,
		part = part,
		decal = decal,
		age = 0,
		duration = spec.aftermathDurationSec,
	})
end

local function makeBurstRecord(key: string, extras: { BasePart }, parts: { BurstPart }, duration: number): Burst
	return {
		key = key,
		extras = extras,
		parts = parts,
		age = 0,
		duration = duration,
		anchor = nil,
		light = nil,
		lightDuration = 0,
		lightBrightness = 0,
		pillarBeam = nil,
		pillarWidth0 = 0,
		pillarWidth1 = 0,
		fallbackRing = nil,
		fallbackDiameter = 0,
		shockwaveMesh = nil,
		shockwaveMeshKey = nil,
		shockwaveDiameter = 0,
		shockwaveDuration = duration,
	}
end

local function spawnBurst(record: Record)
	record.burst = true
	local reduced = currentReducedVfx()
	local root = ensureRoot()
	local extras: { BasePart } = {}
	local parts: { BurstPart } = {}
	local function add(part: BasePart, velocity: Vector3, pooled: boolean)
		table.insert(parts, {
			part = part,
			origin = part.CFrame,
			velocity = velocity,
			transparency = part.Transparency,
			pooled = pooled,
		})
	end
	if record.patternCode == "P015" and not record.isHazard then
		for _, bar in record.rim do
			bar.Transparency = 1
		end
		local count = if reduced then 4 else 7
		for i = 1, count do
			local angle = i * 2 * math.pi / count
			local x, z = record.originX, record.originZ
			for j = 1, 3 do
				local a = angle + (if j == 2 then 0.21 else -0.06)
				local distance = record.footprintRadius * j * (if i % 2 == 0 then 0.21 else 0.29)
				local nx, nz = record.originX + distance * math.cos(a), record.originZ + distance * math.sin(a)
				local crack = makeBar(
					root,
					x,
					z,
					nx,
					nz,
					record.floorY + 0.16,
					0.46 - 0.1 * j,
					0.04,
					Color3.fromRGB(93, 39, 27),
					Enum.Material.SmoothPlastic,
					0.08
				)
				if crack then
					table.insert(extras, crack)
					add(crack, Vector3.zero, false)
				end
				x, z = nx, nz
			end
		end
		table.insert(bursts, makeBurstRecord(record.key, extras, parts, 0.22))
		return
	end
	local inverted = record.invertedDanger
	if inverted ~= nil then
		-- Detonation erupts along the outer rim without red vertical pillars (#7 B3 Wolf P036).
		local dangerPalette = PALETTES.Unblockable
		for _, rimPart in inverted.outerRim do
			local ghost = rimPart:Clone()
			ghost.Color = dangerPalette.accent
			ghost.Parent = root
			table.insert(extras, ghost)
			add(ghost, Vector3.new(0, 10, 0), false)
		end
		table.insert(bursts, makeBurstRecord(record.key, extras, parts, BURST_SEC))
		return
	end

	local spec = TelegraphVisualRules.resolveBurstImpactSpec(
		record.footprintRadius,
		record.defenseTag,
		record.isHeavy,
		reduced,
		isMobileClient()
	)
	local x, z = burstDetonationCenter(record)
	local duration = math.max(spec.shockwaveDurationSec, spec.pointLightDurationSec, BURST_SEC)
	if spec.pillarHeightStuds > 0 then
		duration = math.max(duration, PILLAR_RAMP_SEC)
	end
	local burst = makeBurstRecord(record.key, extras, parts, duration)
	burst.shockwaveDuration = spec.shockwaveDurationSec
	burst.shockwaveDiameter = spec.shockwaveDiameterStuds
	burst.lightDuration = spec.pointLightDurationSec
	burst.lightBrightness = spec.pointLightBrightness
	local elementSpec = currentElementSpec(record.patternCode)
	local burstAccent = lerpColor(rgbColor(elementSpec.burstAccentRgb), record.palette.accent, 0.35)

	local anchor = takePooledPart(burstAnchorPool)
	anchor.Name = "TelegraphBurstAnchor"
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.Transparency = 1
	anchor.CFrame = CFrame.new(x, record.floorY + 0.12, z)
	anchor.Parent = root
	burst.anchor = anchor

	local shockUrl = TelegraphVfxAssets.getTextureUrl("BurstShockwave4x4")
	if shockUrl ~= "" then
		local shock = ensureNamedEmitter(anchor, "BurstShockwave")
		shock.Texture = shockUrl
		shock.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		shock.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		shock.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		shock.EmissionDirection = Enum.NormalId.Top
		shock.Speed = NumberRange.new(0.05)
		shock.Lifetime = NumberRange.new(spec.shockwaveDurationSec)
		shock.LightEmission = 1
		shock.SpreadAngle = Vector2.new(0, 0)
		shock.Rotation = NumberRange.new(0)
		shock.RotSpeed = NumberRange.new(0)
		shock.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, spec.shockwaveDiameterStuds * 0.18),
			NumberSequenceKeypoint.new(1, spec.shockwaveDiameterStuds * 0.5),
		})
		shock.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.75, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		shock.Color = ColorSequence.new(burstAccent, WHITE)
		shock.Enabled = false
		shock:Emit(1)
	elseif meshTemplates.ShockwaveRing == nil then
		local ring = makePart(root, record.palette.accent, Enum.Material.Neon, 0.12)
		ring.Name = "BurstShockwaveFallback"
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.12, spec.shockwaveDiameterStuds * 0.25, spec.shockwaveDiameterStuds * 0.25)
		ring.CFrame = CFrame.new(x, record.floorY + 0.14, z) * CFrame.Angles(0, 0, math.rad(90))
		table.insert(extras, ring)
		burst.fallbackRing = ring
		burst.fallbackDiameter = spec.shockwaveDiameterStuds
	end

	local shockMesh = takeMeshClone("ShockwaveRing")
	if shockMesh ~= nil then
		shockMesh.Material = Enum.Material.ForceField
		local wallUrl = TelegraphVfxAssets.getTextureUrl("JumpWaveWall")
		if wallUrl ~= "" then
			shockMesh.TextureID = wallUrl
		end
		shockMesh.Color = burstAccent
		shockMesh.Transparency = 0.15
		local startScale = TelegraphVisualRules.computeShockwaveRingMeshScale(spec.shockwaveDiameterStuds, 0)
		shockMesh.Size = Vector3.new(startScale.sizeX, startScale.sizeY, startScale.sizeZ)
		shockMesh.CFrame = CFrame.new(x, record.floorY + 0.08, z)
		shockMesh.Parent = root
		table.insert(extras, shockMesh)
		burst.shockwaveMesh = shockMesh
		burst.shockwaveMeshKey = "ShockwaveRing"
	end

	if spec.sparkCount > 0 then
		local sparks = ensureNamedEmitter(anchor, "BurstSparks")
		sparks.Texture = ""
		sparks.Squash = NumberSequence.new(0.8)
		sparks.Orientation = Enum.ParticleOrientation.VelocityParallel
		sparks.LightEmission = 1
		sparks.Drag = 4
		sparks.Acceleration = Vector3.new(0, -35, 0)
		sparks.EmissionDirection = Enum.NormalId.Top
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Speed = NumberRange.new(14, 22)
		sparks.Lifetime = NumberRange.new(0.22, 0.38)
		sparks.Size = NumberSequence.new(0.28, 0.06)
		sparks.Color = ColorSequence.new(burstAccent, WHITE)
		sparks.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(1, 1),
		})
		sparks.Enabled = false
		sparks:Emit(spec.sparkCount)
	end

	if spec.pointLightRange > 0 then
		local light = Instance.new("PointLight")
		light.Name = "BurstFlash"
		light.Color = record.palette.accent
		light.Range = spec.pointLightRange
		light.Brightness = spec.pointLightBrightness
		light.Parent = anchor
		burst.light = light
	end

	if spec.pillarHeightStuds > 0 then
		local carrier = makePart(root, record.palette.accent, Enum.Material.SmoothPlastic, 1)
		carrier.Name = "BurstPillarCarrier"
		carrier.Size = Vector3.new(0.2, spec.pillarHeightStuds, 0.2)
		carrier.CFrame = CFrame.new(x, record.floorY + spec.pillarHeightStuds * 0.5, z)
		local bottom = Instance.new("Attachment")
		bottom.Name = "PillarBottom"
		bottom.Position = Vector3.new(0, -spec.pillarHeightStuds * 0.5, 0)
		bottom.Parent = carrier
		local top = Instance.new("Attachment")
		top.Name = "PillarTop"
		top.Position = Vector3.new(0, spec.pillarHeightStuds * 0.5, 0)
		top.Parent = carrier
		local beam = Instance.new("Beam")
		beam.Name = "BurstPillar"
		beam.Attachment0 = bottom
		beam.Attachment1 = top
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.Texture = TelegraphVfxAssets.getTextureUrl("RimCurtain")
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = 8
		beam.TextureSpeed = 2.4
		beam.Width0 = spec.pillarRadiusStuds * 2
		beam.Width1 = spec.pillarRadiusStuds * 0.7
		beam.Color = ColorSequence.new(burstAccent, WHITE)
		beam.Transparency = NumberSequence.new(0.08, 0.55)
		beam.Parent = carrier
		table.insert(extras, carrier)
		burst.pillarBeam = beam
		burst.pillarWidth0 = beam.Width0
		burst.pillarWidth1 = beam.Width1
	end

	spawnAftermath(record, spec, x, z)
	table.insert(bursts, burst)
end

local function destroyBossDashTrail(model: Model)
	local primary = model.PrimaryPart
	if primary == nil then
		return
	end
	local trail = primary:FindFirstChild("BossDashTrail")
	if trail ~= nil then
		trail:Destroy()
	end
	local top = primary:FindFirstChild("BossDashTrailTop")
	if top ~= nil then
		top:Destroy()
	end
	local bot = primary:FindFirstChild("BossDashTrailBot")
	if bot ~= nil then
		bot:Destroy()
	end
end

local function ensureBossDashTrail(model: Model): Trail?
	local primary = model.PrimaryPart
	if primary == nil then
		return nil
	end
	local existing = primary:FindFirstChild("BossDashTrail")
	if existing ~= nil and existing:IsA("Trail") then
		return existing
	end
	local top = primary:FindFirstChild("BossDashTrailTop")
	if top == nil or not top:IsA("Attachment") then
		if top ~= nil then
			top:Destroy()
		end
		top = Instance.new("Attachment")
		top.Name = "BossDashTrailTop"
		top.Position = Vector3.new(0, 4, 0)
		top.Parent = primary
	end
	local bot = primary:FindFirstChild("BossDashTrailBot")
	if bot == nil or not bot:IsA("Attachment") then
		if bot ~= nil then
			bot:Destroy()
		end
		bot = Instance.new("Attachment")
		bot.Name = "BossDashTrailBot"
		bot.Position = Vector3.new(0, -2, 0)
		bot.Parent = primary
	end
	local trail = Instance.new("Trail")
	trail.Name = "BossDashTrail"
	trail.Attachment0 = top :: Attachment
	trail.Attachment1 = bot :: Attachment
	trail.Lifetime = 0.28
	trail.LightEmission = 0.85
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(220, 38, 38)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(250, 204, 21)),
	})
	trail.Parent = primary
	return trail
end

local function clearChillAura(player: Player)
	local folder = chillAuras[player]
	if folder ~= nil then
		folder:Destroy()
		chillAuras[player] = nil
	end
end

local function clearAllChillAuras()
	for player in chillAuras do
		clearChillAura(player)
	end
	table.clear(chillAuras)
end

local function ensureChillAura(player: Player, root: BasePart): Folder
	local folder = chillAuras[player]
	if folder ~= nil and folder.Parent ~= nil then
		return folder
	end
	folder = Instance.new("Folder")
	folder.Name = "BossChillAura"
	local anchor = Instance.new("Part")
	anchor.Name = "BossChillAnchor"
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.CFrame = root.CFrame
	anchor.Parent = folder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "BossChillFrost"
	emitter.Color = ColorSequence.new(Color3.fromRGB(186, 230, 253), Color3.fromRGB(125, 211, 252))
	emitter.LightEmission = 0.45
	emitter.Size = NumberSequence.new(0.35, 0.08)
	emitter.Lifetime = NumberRange.new(0.35, 0.55)
	emitter.Rate = 18
	emitter.Speed = NumberRange.new(0.4, 1.2)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Parent = anchor
	local light = Instance.new("PointLight")
	light.Name = "BossChillLight"
	light.Color = Color3.fromRGB(125, 211, 252)
	light.Brightness = 1.15
	light.Range = 8
	light.Parent = anchor
	folder.Parent = Workspace
	chillAuras[player] = folder
	return folder
end

local function updateChillAuras()
	local seen: { [Player]: boolean } = {}
	for _, player in Players:GetPlayers() do
		seen[player] = true
		local character = player.Character
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if player:GetAttribute("BossChillDebuff") == true and root ~= nil and root:IsA("BasePart") then
			local folder = ensureChillAura(player, root)
			local anchor = folder:FindFirstChild("BossChillAnchor")
			if anchor ~= nil and anchor:IsA("BasePart") then
				anchor.CFrame = root.CFrame
			end
		else
			clearChillAura(player)
		end
	end
	for player in chillAuras do
		if seen[player] ~= true then
			clearChillAura(player)
		end
	end
end

local function updateBossDashTrails(now: number)
	for model, track in trackedBossModels do
		if model.Parent == nil then
			trackedBossModels[model] = nil
			continue
		end
		local trail = ensureBossDashTrail(model)
		local primary = model.PrimaryPart
		local dashStart = model:GetAttribute("BossDashStartAt")
		local dashEnd = model:GetAttribute("BossDashEndAt")
		local dashing = isFinite(dashStart)
			and isFinite(dashEnd)
			and now >= (dashStart :: number)
			and now <= (dashEnd :: number)
		local speeding = false
		if primary ~= nil then
			local pos = primary.Position
			if track.lastX ~= nil and track.lastZ ~= nil and track.lastAt ~= nil then
				local dt = now - track.lastAt
				if dt > 1e-4 then
					local dx = pos.X - track.lastX
					local dz = pos.Z - track.lastZ
					speeding = math.sqrt(dx * dx + dz * dz) / dt > 45
				end
			end
			track.lastX = pos.X
			track.lastZ = pos.Z
			track.lastAt = now
		end
		if trail ~= nil then
			trail.Enabled = dashing or speeding
		end
	end
end

local function onRender(dt: number)
	local now = Workspace:GetServerTimeNow()
	updateBlindVisual(now)
	updateChillAuras()
	updateBossDashTrails(now)
	-- Only the earliest pending inverted-safe wave displays the 150-stud red danger overlay so it never covers #1.
	local activeInvertedKey: string? = nil
	local activeInvertedHitStart = math.huge
	for key, record in records do
		if record.invertedDanger ~= nil and not record.burst and record.hitStartServerTime < activeInvertedHitStart then
			activeInvertedHitStart = record.hitStartServerTime
			activeInvertedKey = key
		end
	end
	for key, record in records do
		local grace = if record.isHazard then 0 else EXPIRY_GRACE_SEC
		if now > record.hitEndServerTime + grace then
			destroyRecord(key)
			continue
		end
		updateRecord(record, now, key == activeInvertedKey, dt)
		if record.isResidual and not currentReducedVfx() then
			local scroll = now * 0.35
			for _, texture in record.residualTextures do
				if texture.Parent ~= nil then
					texture.OffsetStudsU = scroll
					texture.OffsetStudsV = scroll * 0.6
				end
			end
			for _, image in record.residualImages do
				if image.Parent ~= nil then
					image.Position = UDim2.fromOffset((scroll * 8) % 32, (scroll * 5) % 32)
				end
			end
		end
		if record.rotateSweep ~= nil and not record.rotateSweep.beamCuePlayed and now >= record.hitStartServerTime then
			record.rotateSweep.beamCuePlayed = true
			if now < record.hitStartServerTime + WAVE_CUE_WINDOW_SEC then
				SoundManager.playCue(
					"BossLaserBeam",
					{ position = Vector3.new(record.originX, record.floorY, record.originZ) }
				)
			end
		end
		if record.sweep ~= nil and not record.jumpWavePlayed and now >= record.hitStartServerTime then
			record.jumpWavePlayed = true
			if now < record.hitStartServerTime + WAVE_CUE_WINDOW_SEC then
				SoundManager.playCue(
					"BossJumpWave",
					{ position = Vector3.new(record.originX, record.floorY, record.originZ) }
				)
			end
		end
		if not record.flashed and now >= record.hitStartServerTime - PEAK_LEAD_SEC then
			record.flashed = true
			if record.patternCode ~= "P015" then
				pulseRimParts(record.rim, record.palette.accent)
			end
			if record.sweep ~= nil then
				pulseRimParts(record.sweep.rimBars, record.palette.accent)
			end
			if record.rotateSweep ~= nil then
				pulseRimParts(record.rotateSweep.edgeBars, record.palette.accent)
			end
			if record.invertedDanger ~= nil then
				pulseRimParts(record.invertedDanger.outerRim, PALETTES.Unblockable.accent)
			end
			-- Late joiners get the visual state without a stale sound.
			if now < record.hitStartServerTime then
				playPeakCue(record.hitStartServerTime)
			end
		end
		if not record.burst and now >= record.hitStartServerTime then
			spawnBurst(record)
		end
	end
	for index = #bursts, 1, -1 do
		local burst = bursts[index]
		burst.age += dt
		local duration = math.max(burst.duration, 1e-3)
		local alpha = burst.age / duration
		if alpha >= 1 then
			releaseBurst(burst)
			table.remove(bursts, index)
			continue
		end
		local drop = Vector3.new(0, -30 * burst.age * burst.age, 0)
		for _, entry in burst.parts do
			local offset = entry.velocity * burst.age
			if entry.velocity.X ~= 0 or entry.velocity.Z ~= 0 then
				offset += drop
			end
			entry.part.CFrame = entry.origin + offset
			entry.part.Transparency = entry.transparency + (1 - entry.transparency) * alpha
		end
		if burst.light ~= nil then
			local lightAlpha = if burst.lightDuration > 0 then math.clamp(burst.age / burst.lightDuration, 0, 1) else 1
			burst.light.Brightness = burst.lightBrightness * (1 - lightAlpha)
		end
		if burst.pillarBeam ~= nil then
			local pillarAlpha = math.clamp(burst.age / PILLAR_RAMP_SEC, 0, 1)
			burst.pillarBeam.Width0 = burst.pillarWidth0 * (1 - pillarAlpha)
			burst.pillarBeam.Width1 = burst.pillarWidth1 * (1 - pillarAlpha)
		end
		local ring = burst.fallbackRing
		if ring ~= nil and burst.shockwaveDuration > 0 then
			local shockAlpha = math.clamp(burst.age / burst.shockwaveDuration, 0, 1)
			local diameter = burst.fallbackDiameter * (0.25 + 0.75 * shockAlpha)
			ring.Size = Vector3.new(0.12, diameter, diameter)
			ring.Transparency = 0.12 + 0.88 * shockAlpha
		end
		local shockMesh = burst.shockwaveMesh
		if shockMesh ~= nil and burst.shockwaveDuration > 0 then
			local shockAlpha = math.clamp(burst.age / burst.shockwaveDuration, 0, 1)
			local scale = TelegraphVisualRules.computeShockwaveRingMeshScale(burst.shockwaveDiameter, shockAlpha)
			shockMesh.Size = Vector3.new(scale.sizeX, scale.sizeY, scale.sizeZ)
			shockMesh.Transparency = 0.15 + 0.85 * shockAlpha
		end
	end
	for index = #aftermaths, 1, -1 do
		local entry = aftermaths[index]
		entry.age += dt
		local visibility = TelegraphVisualRules.computeAftermathAlpha(entry.age, entry.duration)
		if visibility <= 0 then
			releaseAftermath(entry)
			table.remove(aftermaths, index)
		else
			entry.decal.Transparency = 1 - visibility
		end
	end

	-- 60 FPS client-side clone dash interpolation + ready-pose sway + dash Trail (zero server PivotTo traffic).
	for cloneModel, state in trackedClones do
		if cloneModel.Parent == nil or cloneModel.PrimaryPart == nil then
			AnimationDriver.cleanup(cloneModel)
			trackedClones[cloneModel] = nil
			continue
		end
		local sx = cloneModel:GetAttribute("CloneStartX")
		local sz = cloneModel:GetAttribute("CloneStartZ")
		local dx = cloneModel:GetAttribute("CloneDirX")
		local dz = cloneModel:GetAttribute("CloneDirZ")
		local pivotY = cloneModel:GetAttribute("ClonePivotY")
		local length = cloneModel:GetAttribute("CloneDashLength")
		if not isFinite(sx) or not isFinite(sz) or not isFinite(dx) or not isFinite(dz) or not isFinite(pivotY) then
			continue
		end
		local dirLen = math.sqrt((dx :: number) * (dx :: number) + (dz :: number) * (dz :: number))
		local ndx = if dirLen > 1e-4 then (dx :: number) / dirLen else 0
		local ndz = if dirLen > 1e-4 then (dz :: number) / dirLen else 1
		local trailInst = cloneModel.PrimaryPart:FindFirstChild("CloneDashTrail")
		local dashStart = cloneModel:GetAttribute("CloneDashStartAt")
		local dashEnd = cloneModel:GetAttribute("CloneDashEndAt")
		if isFinite(dashStart) and now >= (dashStart :: number) then
			local endAt = if isFinite(dashEnd) then dashEnd :: number else (dashStart :: number) + 0.55
			local duration = math.max(0.22, endAt - (dashStart :: number))
			local rawAlpha = math.clamp((now - (dashStart :: number)) / duration, 0, 1)
			if trailInst ~= nil and trailInst:IsA("Trail") then
				trailInst.Enabled = rawAlpha < 1
			end
			-- EaseOutQuad for snappy launch and smooth deceleration into the slash finish.
			local eased = 1 - (1 - rawAlpha) * (1 - rawAlpha)
			local dashDist = if isFinite(length) then length :: number else 44
			local curX = (sx :: number) + ndx * (dashDist * eased)
			local curZ = (sz :: number) + ndz * (dashDist * eased)
			-- Hold aggressive forward lunge stance even after reaching dash finish (no stiff upright snap).
			local tilt = math.rad(-16)
			cloneModel:PivotTo(
				CFrame.lookAt(
					Vector3.new(curX, pivotY :: number, curZ),
					Vector3.new(curX + ndx, pivotY :: number, curZ + ndz)
				) * CFrame.Angles(tilt, 0, 0)
			)
			if state.animMode ~= "Dash" then
				if AnimationDriver.ensureAnimator(cloneModel) ~= nil then
					local played = AnimationDriver.playClip(cloneModel, "Boss_AshWyvern_LungingBite_01", {
						looped = true,
						speed = 2.0,
						priority = Enum.AnimationPriority.Action,
						fadeTime = 0.05,
					})
					if not played then
						played = AnimationDriver.playClip(cloneModel, "Boss_AshWyvern_Walk", {
							looped = true,
							speed = 2.6,
							priority = Enum.AnimationPriority.Action,
							fadeTime = 0.05,
						})
					end
					if not played then
						played = AnimationDriver.playClip(cloneModel, "Boss_Pen_Walk", {
							looped = true,
							speed = 2.6,
							priority = Enum.AnimationPriority.Action,
							fadeTime = 0.05,
						})
					end
					if played then
						state.animMode = "Dash"
					end
				end
			end
		else
			if trailInst ~= nil and trailInst:IsA("Trail") then
				trailInst.Enabled = false
			end
			local spawnAt = cloneModel:GetAttribute("CloneSpawnAt")
			local readyElapsed = if isFinite(spawnAt) then math.max(0, now - (spawnAt :: number)) else 0
			local pose = BossGimmickRules.computeCloneReadyPose(readyElapsed)
			local readyY = (pivotY :: number) - pose.bobY
			cloneModel:PivotTo(
				CFrame.lookAt(
					Vector3.new(sx :: number, readyY, sz :: number),
					Vector3.new((sx :: number) + ndx, readyY, (sz :: number) + ndz)
				) * CFrame.Angles(pose.pitchRad, 0, pose.rollRad)
			)
			if state.animMode == "None" then
				if AnimationDriver.ensureAnimator(cloneModel) ~= nil then
					local played = AnimationDriver.playClip(cloneModel, "Boss_AshWyvern_Idle", {
						looped = true,
						speed = 1.0,
						priority = Enum.AnimationPriority.Idle,
						fadeTime = 0.05,
					})
					if not played then
						played = AnimationDriver.playClip(cloneModel, "Boss_Pen_Idle", {
							looped = true,
							speed = 1.0,
							priority = Enum.AnimationPriority.Idle,
							fadeTime = 0.05,
						})
					end
					if played then
						state.animMode = "Idle"
					end
				end
			end
		end
	end

	-- 60 FPS client-side Moving Safe Ring smooth orbit (server still owns hit protection).
	for ringModel in trackedMovingRings do
		if ringModel.Parent == nil or ringModel.PrimaryPart == nil then
			trackedMovingRings[ringModel] = nil
			continue
		end
		local cx = ringModel:GetAttribute("RingCenterX")
		local cz = ringModel:GetAttribute("RingCenterZ")
		local orbitR = ringModel:GetAttribute("RingOrbitR")
		local startAngle = ringModel:GetAttribute("RingStartAngle")
		local angularSpeed = ringModel:GetAttribute("RingAngularSpeed")
		local startTime = ringModel:GetAttribute("RingStartTime")
		local floorY = ringModel:GetAttribute("RingFloorY")
		if
			isFinite(cx)
			and isFinite(cz)
			and isFinite(orbitR)
			and isFinite(startAngle)
			and isFinite(angularSpeed)
			and isFinite(startTime)
			and isFinite(floorY)
		then
			local elapsed = math.max(0, now - (startTime :: number))
			local angle = (startAngle :: number) + (angularSpeed :: number) * elapsed
			local rx = (cx :: number) + math.cos(angle) * (orbitR :: number)
			local rz = (cz :: number) + math.sin(angle) * (orbitR :: number)
			ringModel:PivotTo(CFrame.new(rx, (floorY :: number) + 0.30, rz) * CFrame.Angles(0, 0, math.rad(90)))
		end
	end

	-- 60 FPS client-side Tracking Dumbbells (P058) & Cross Boomerangs (P031) smooth motion + spin.
	local smoothAlpha = 1 - math.exp(-18 * math.clamp(dt, 0, 0.1))
	for moverModel, state in motionTrackers.smoothMovers do
		if moverModel.Parent == nil or moverModel.PrimaryPart == nil then
			motionTrackers.smoothMovers[moverModel] = nil
			continue
		end
		local mx = moverModel:GetAttribute("MotionX")
		local my = moverModel:GetAttribute("MotionY")
		local mz = moverModel:GetAttribute("MotionZ")
		if not isFinite(mx) or not isFinite(my) or not isFinite(mz) then
			continue
		end
		local vxAttr = moverModel:GetAttribute("MotionVelX")
		local vzAttr = moverModel:GetAttribute("MotionVelZ")
		local updatedAt = moverModel:GetAttribute("MotionUpdatedAt")
		local spinAttr = moverModel:GetAttribute("MotionSpinSpeed")
		local vx = if isFinite(vxAttr) then vxAttr :: number else 0
		local vz = if isFinite(vzAttr) then vzAttr :: number else 0
		local extrap = if isFinite(updatedAt) then math.clamp(now - (updatedAt :: number), 0, 0.15) else 0
		local goalX = (mx :: number) + vx * extrap
		local goalZ = (mz :: number) + vz * extrap
		if not state.initialized then
			state.curX = goalX
			state.curZ = goalZ
			state.initialized = true
		else
			local dx = goalX - state.curX
			local dz = goalZ - state.curZ
			if dx * dx + dz * dz > 25 * 25 then
				state.curX = goalX
				state.curZ = goalZ
			else
				state.curX += dx * smoothAlpha
				state.curZ += dz * smoothAlpha
			end
		end
		local spinSpeed = if isFinite(spinAttr) then spinAttr :: number else 6.0
		local spinAngle = (now * spinSpeed) % (math.pi * 2)
		moverModel:PivotTo(CFrame.new(state.curX, my :: number, state.curZ) * CFrame.Angles(0, spinAngle, 0))
	end

	-- 60 FPS client-side Frost Shrink Ring (P025) matching BossGimmickRules.computeShrinkSafeRadius.
	for anchor, visual in motionTrackers.frostShrinks do
		if anchor.Parent == nil then
			visual.folder:Destroy()
			motionTrackers.frostShrinks[anchor] = nil
			continue
		end
		local cx = anchor:GetAttribute("FrostCenterX")
		local cz = anchor:GetAttribute("FrostCenterZ")
		local arenaR = anchor:GetAttribute("FrostArenaRadius")
		local startAt = anchor:GetAttribute("FrostStartAt")
		local floorY = anchor:GetAttribute("FrostFloorY")
		if
			not isFinite(cx)
			or not isFinite(cz)
			or not isFinite(arenaR)
			or not isFinite(startAt)
			or not isFinite(floorY)
		then
			continue
		end
		if now < (startAt :: number) then
			for _, seg in visual.ringParts do
				seg.Transparency = 1
			end
			for _, outer in visual.outerParts do
				outer.Transparency = 1
			end
			continue
		end
		local safeRadius = BossGimmickRules.computeShrinkSafeRadius(arenaR :: number, startAt :: number, now)
		local segCount = visual.segCount
		local segWidth = (2 * math.pi * safeRadius / segCount) + 1.4
		local outerEdge = (arenaR :: number) + 4.0
		local outerDepth = math.max(0.5, outerEdge - safeRadius)
		local outerMidR = (safeRadius + outerEdge) * 0.5
		local outerWidth = (2 * math.pi * outerEdge / segCount) + 2.4
		local centerX, centerZ, yVal = cx :: number, cz :: number, floorY :: number
		for i, seg in visual.ringParts do
			local angle = (i - 1) * (2 * math.pi / segCount)
			local px = centerX + math.cos(angle) * safeRadius
			local pz = centerZ + math.sin(angle) * safeRadius
			seg.Size = Vector3.new(segWidth, 1.8, 2.0)
			seg.CFrame = CFrame.lookAt(Vector3.new(px, yVal + 0.9, pz), Vector3.new(centerX, yVal + 0.9, centerZ))
			seg.Transparency = 0.15
		end
		local outerTrans = if outerDepth <= 1.0 then 1 else 0.42
		for i, outer in visual.outerParts do
			local angle = (i - 1) * (2 * math.pi / segCount)
			local ox = centerX + math.cos(angle) * outerMidR
			local oz = centerZ + math.sin(angle) * outerMidR
			outer.Size = Vector3.new(outerWidth, 0.35, outerDepth)
			outer.CFrame = CFrame.lookAt(Vector3.new(ox, yVal + 0.18, oz), Vector3.new(centerX, yVal + 0.18, centerZ))
			outer.Transparency = outerTrans
		end
	end

	-- 60 FPS client-side Chain Tether (P028) endpoint tracking.
	for beam in motionTrackers.chainTethers do
		if beam.Parent == nil then
			motionTrackers.chainTethers[beam] = nil
			continue
		end
		local userA = beam:GetAttribute("ChainUserA")
		local floorY = beam:GetAttribute("ChainFloorY")
		if not isFinite(userA) or not isFinite(floorY) then
			continue
		end
		local playerA = Players:GetPlayerByUserId(math.floor(userA :: number))
		local charA = if playerA ~= nil then playerA.Character else nil
		local rootA = if charA ~= nil then charA:FindFirstChild("HumanoidRootPart") else nil
		if rootA == nil or not rootA:IsA("BasePart") then
			continue
		end
		local aVec = Vector3.new(rootA.Position.X, floorY :: number, rootA.Position.Z)
		local bVec: Vector3? = nil
		local mode = beam:GetAttribute("ChainMode")
		if mode == "PlayerLink" then
			local userB = beam:GetAttribute("ChainUserB")
			if isFinite(userB) and (userB :: number) > 0 then
				local playerB = Players:GetPlayerByUserId(math.floor(userB :: number))
				local charB = if playerB ~= nil then playerB.Character else nil
				local rootB = if charB ~= nil then charB:FindFirstChild("HumanoidRootPart") else nil
				if rootB ~= nil and rootB:IsA("BasePart") then
					bVec = Vector3.new(rootB.Position.X, floorY :: number, rootB.Position.Z)
				end
			end
		else
			local bx = beam:GetAttribute("ChainBossX")
			local bz = beam:GetAttribute("ChainBossZ")
			if isFinite(bx) and isFinite(bz) then
				bVec = Vector3.new(bx :: number, floorY :: number, bz :: number)
			end
		end
		if bVec ~= nil then
			local delta = bVec - aVec
			local distVal = math.max(0.5, delta.Magnitude)
			beam.Size = Vector3.new(0.85, 0.85, distVal)
			beam.CFrame = CFrame.lookAt(aVec:Lerp(bVec, 0.5), bVec)
		end
	end
end

local function isValidStage(packet: any): boolean
	for _, field in { "originX", "originZ", "dirX", "dirZ", "floorY" } do
		if not isFinite(packet[field]) then
			return false
		end
	end
	for _, field in { "startServerTime", "hitStartServerTime", "hitEndServerTime" } do
		if not isFinite(packet[field]) then
			return false
		end
	end
	return type(packet.geometry) == "table" and (BossPatternStageRules.validateGeometry(packet.geometry))
end

local function onPacket(packet: any)
	if
		type(packet) ~= "table"
		or type(packet.kind) ~= "string"
		or type(packet.instanceId) ~= "string"
		or not isFinite(packet.resetSeq)
		or not isFinite(packet.castId)
		or not isFinite(packet.stageId)
		or not isFinite(packet.seq)
	then
		return
	end
	if packet.instanceId ~= instanceId then
		for cloneModel in trackedClones do
			AnimationDriver.cleanup(cloneModel)
		end
		table.clear(trackedClones)
		table.clear(trackedMovingRings)
		resetState()
		instanceId = packet.instanceId
		resetSeq = packet.resetSeq
	elseif packet.resetSeq > resetSeq then
		clearAll()
		table.clear(closed)
		resetSeq = packet.resetSeq
	elseif packet.resetSeq < resetSeq then
		return
	end

	local key = tostring(packet.castId) .. ":" .. tostring(packet.stageId)
	local kind = packet.kind
	if kind == "ApproachStep" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			local pos = Vector3.new(packet.originX, packet.floorY, packet.originZ)
			SoundManager.playCue("BossStepHeavy", { position = pos })
			VfxManager.playAt("VFX_Boss_ApproachDust", CFrame.new(pos + Vector3.new(0, 0.3, 0)))
		end
		return
	end
	if kind == "GroggyBreak" then
		SoundManager.playCue("BossGroggyBreak")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_StateGroggy", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		groggyBreakSeq += 1
		Players.LocalPlayer:SetAttribute("BossGroggyBreakSeq", groggyBreakSeq)
		return
	end
	if kind == "CoverWarning" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_CoverRock", CFrame.new(packet.originX, packet.floorY + 1.0, packet.originZ))
		end
		coverWarnSeq += 1
		Players.LocalPlayer:SetAttribute("BossCoverWarnSeq", coverWarnSeq)
		return
	end
	if kind == "PillarSmash" then
		SoundManager.playCue("BossPartBreak")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt(
				"VFX_Boss_TrackingDumbbell",
				CFrame.new(packet.originX, packet.floorY + 2.5, packet.originZ)
			)
		end
		pillarSmashSeq += 1
		Players.LocalPlayer:SetAttribute("BossPillarSmashSeq", pillarSmashSeq)
		return
	end
	if kind == "ReflectWindow" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_StateReflect", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		reflectWarnSeq += 1
		Players.LocalPlayer:SetAttribute("BossReflectWarnSeq", reflectWarnSeq)
		return
	end
	if kind == "InvulnWindow" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_StateInvuln", CFrame.new(packet.originX, packet.floorY + 3.5, packet.originZ))
		end
		return
	end
	if kind == "PrisonSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_PrisonWall", CFrame.new(packet.originX, packet.floorY + 2.0, packet.originZ))
		end
		prisonTrapSeq += 1
		Players.LocalPlayer:SetAttribute("BossPrisonTrapSeq", prisonTrapSeq)
		return
	end
	if kind == "CloneStrike" then
		SoundManager.playCue("BossEyeLock")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_CloneStrike", CFrame.new(packet.originX, packet.floorY + 2.0, packet.originZ))
		end
		cloneSnipeSeq += 1
		Players.LocalPlayer:SetAttribute("BossCloneSnipeSeq", cloneSnipeSeq)
		return
	end
	if kind == "ReflectHit" then
		SoundManager.playCue("BossPartBreak")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_StateReflect", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		return
	end
	if kind == "ChainSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_ChainTether", CFrame.new(packet.originX, packet.floorY + 2.5, packet.originZ))
		end
		if packet.mode == "BossTether" then
			chainStayCloseSeq += 1
			Players.LocalPlayer:SetAttribute("BossChainStayCloseSeq", chainStayCloseSeq)
		else
			chainSeparateSeq += 1
			Players.LocalPlayer:SetAttribute("BossChainSeparateSeq", chainSeparateSeq)
		end
		return
	end
	if kind == "SpearSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_SpearBarrier", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		breakSpearSeq += 1
		Players.LocalPlayer:SetAttribute("BossBreakSpearSeq", breakSpearSeq)
		return
	end
	if kind == "GazeWarn" then
		SoundManager.playCue("BossEyeLock")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_GazeFlash", CFrame.new(packet.originX, packet.floorY + 4.0, packet.originZ))
		end
		if packet.mode == "LookAt" then
			gazeLookAtSeq += 1
			Players.LocalPlayer:SetAttribute("BossGazeLookAtSeq", gazeLookAtSeq)
		else
			gazeLookAwaySeq += 1
			Players.LocalPlayer:SetAttribute("BossGazeLookAwaySeq", gazeLookAwaySeq)
		end
		return
	end
	if kind == "SafeDomeSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_SafeDome", CFrame.new(packet.originX, packet.floorY + 2.0, packet.originZ))
		end
		enterSafeDomeSeq += 1
		Players.LocalPlayer:SetAttribute("BossEnterSafeDomeSeq", enterSafeDomeSeq)
		return
	end
	if kind == "BrazierSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_BrazierWarmth", CFrame.new(packet.originX, packet.floorY + 2.0, packet.originZ))
		end
		warmthBrazierSeq += 1
		Players.LocalPlayer:SetAttribute("BossWarmthBrazierSeq", warmthBrazierSeq)
		return
	end
	if kind == "BoomerangSpawn" then
		SoundManager.playCue("BossEyeLock")
		crossBoomerangSeq += 1
		Players.LocalPlayer:SetAttribute("BossCrossBoomerangSeq", crossBoomerangSeq)
		return
	end
	if kind == "FrostPaused" then
		SoundManager.playCue("BossPartBreak")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_BrazierWarmth", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		frostPausedSeq += 1
		Players.LocalPlayer:SetAttribute("BossFrostPausedSeq", frostPausedSeq)
		return
	end
	if kind == "FrostShrinkStart" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_FrostShrink", CFrame.new(packet.originX, packet.floorY + 2.5, packet.originZ))
		end
		arcticShrinkSeq += 1
		Players.LocalPlayer:SetAttribute("BossArcticShrinkSeq", arcticShrinkSeq)
		return
	end
	if kind == "MovingSafeRingSpawn" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt(
				"VFX_Boss_MovingSafeRing",
				CFrame.new(packet.originX, packet.floorY + 2.0, packet.originZ)
			)
		end
		movingSafeRingSeq += 1
		Players.LocalPlayer:SetAttribute("BossMovingSafeRingSeq", movingSafeRingSeq)
		return
	end
	if kind == "ClimaxStart" then
		SoundManager.playCue("BossEyeLock")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_ClimaxBeam", CFrame.new(packet.originX, packet.floorY + 3.0, packet.originZ))
		end
		climaxComboSeq += 1
		Players.LocalPlayer:SetAttribute("BossClimaxComboSeq", climaxComboSeq)
		return
	end
	if kind == "PlayerFrozen" then
		SoundManager.playCue("BossPartBreak")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_FrostShrink", CFrame.new(packet.originX, packet.floorY + 2.5, packet.originZ))
		end
		frozenSeq += 1
		Players.LocalPlayer:SetAttribute("BossFrozenSeq", frozenSeq)
		return
	end
	if kind == "FrostShrinkTick" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_FrostShrink", CFrame.new(packet.originX, packet.floorY + 1.5, packet.originZ))
		end
		return
	end
	if kind == "CloneSlashFx" then
		SoundManager.playCue("BossSwing")
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			VfxManager.playAt("VFX_Boss_CloneStrike", CFrame.new(packet.originX, packet.floorY + 2.5, packet.originZ))
		end
		return
	end
	if kind == "GimmickHitFx" then
		if isFinite(packet.originX) and isFinite(packet.originZ) and isFinite(packet.floorY) then
			local pos = Vector3.new(packet.originX, packet.floorY + 2.5, packet.originZ)
			SoundManager.playCue("BossPartBreak", { position = pos, volumeMult = 0.65, playbackSpeed = 1.25 })
			VfxManager.playAt("VFX_Boss_GimmickHit", CFrame.new(pos))
		end
		return
	end
	if kind == "Cancel" then
		closed[key] = true
		destroyRecord(key)
		destroyBursts(key)
		destroyAftermaths(key)
		return
	end
	if kind == "End" then
		closed[key] = true
		local record = records[key]
		if record ~= nil and not record.burst and Workspace:GetServerTimeNow() >= record.hitStartServerTime - 0.1 then
			spawnBurst(record)
		end
		destroyRecord(key)
		return
	end
	if kind ~= "Spawn" and kind ~= "Lock" and kind ~= "SnapshotSync" then
		return
	end
	local previous = records[key]
	if
		closed[key]
		or not isValidStage(packet)
		or BossPatternStageRules.isPacketStale(
			packet.resetSeq,
			resetSeq,
			packet.seq,
			if previous ~= nil then previous.seq else nil,
			packet.hitEndServerTime,
			Workspace:GetServerTimeNow()
		)
	then
		return
	end
	-- Update existing telegraph in-place on SnapshotSync / Lock so ground effects never flicker or stutter.
	if
		previous ~= nil
		and (kind == "SnapshotSync" or kind == "Lock")
		and not previous.isHazard
		and previous.invertedDanger == nil
	then
		previous.seq = packet.seq
		local ndx, ndz = normalizeDir2(packet.dirX, packet.dirZ)
		previous.targetOriginX = packet.originX
		previous.targetOriginZ = packet.originZ
		previous.targetDirX = ndx
		previous.targetDirZ = ndz
		if kind == "Lock" or packet.locked == true then
			if not previous.locked then
				previous.lockedAt = Workspace:GetServerTimeNow()
			end
			previous.locked = true
			previous.originX = packet.originX
			previous.originZ = packet.originZ
			previous.dirX = ndx
			previous.dirZ = ndz
			applyRecordTransform(previous)
			updateRecord(previous, Workspace:GetServerTimeNow(), false, 0)
		end
		return
	end
	destroyRecord(key)
	records[key] = createRecord(key, packet, previous)
	if kind == "Spawn" and packet.isCleanseSafe == true then
		VfxManager.playAt("VFX_Telegraph_SafeArea", CFrame.new(packet.originX, packet.floorY + 0.5, packet.originZ))
		cleanseSeq += 1
		Players.LocalPlayer:SetAttribute("BossCleanseSeq", cleanseSeq)
	end
	if kind == "Spawn" and packet.isHazard ~= true and HEAVY_PATTERNS[packet.patternCode] == true then
		-- One charge hum per cast, however many stages it has.
		local cast = tostring(instanceId) .. ":" .. tostring(resetSeq) .. ":" .. tostring(packet.castId)
		if cast ~= lastHumCast then
			lastHumCast = cast
			SoundManager.playCue(
				"BossChargeHum",
				{ position = Vector3.new(packet.originX, packet.floorY, packet.originZ) }
			)
		end
	end
	if
		kind == "Spawn"
		and isFinite(packet.eyeLockTargetUserId)
		and math.floor(packet.eyeLockTargetUserId) == Players.LocalPlayer.UserId
	then
		local eyeCast = tostring(instanceId) .. ":" .. tostring(resetSeq) .. ":" .. tostring(packet.castId)
		if eyeCast ~= lastEyeLockCast then
			lastEyeLockCast = eyeCast
			SoundManager.playCue("BossEyeLock")
			eyeLockSeq += 1
			Players.LocalPlayer:SetAttribute("BossEyeLockSeq", eyeLockSeq)
			local character = Players.LocalPlayer.Character
			local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
			if root ~= nil and root:IsA("BasePart") then
				VfxManager.playAt("VFX_Boss_EyeLockTether", root.CFrame * CFrame.new(0, 2.2, 0))
			end
		end
	end
end

function BossTelegraphController.destroy()
	initialized = false
	generation += 1
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for cloneModel in trackedClones do
		AnimationDriver.cleanup(cloneModel)
	end
	table.clear(trackedClones)
	table.clear(trackedMovingRings)
	table.clear(trackedBossModels)
	clearAllChillAuras()
	table.clear(motionTrackers.smoothMovers)
	for anchor, visual in motionTrackers.frostShrinks do
		visual.folder:Destroy()
		motionTrackers.frostShrinks[anchor] = nil
	end
	table.clear(motionTrackers.chainTethers)
	resetState()
	destroyBurstPools()
	destroyMeshCache()
	if rootFolder ~= nil then
		rootFolder:Destroy()
		rootFolder = nil
	end
end

function BossTelegraphController.init()
	if initialized then
		return
	end
	initialized = true
	generation += 1
	local token = generation
	local player = Players.LocalPlayer
	table.insert(connections, player:GetAttributeChangedSignal("ActiveDungeonFloor"):Connect(resetState))
	-- The server re-sends a live stage after respawn.
	table.insert(connections, player.CharacterRemoving:Connect(clearAll))
	table.insert(connections, RunService.RenderStepped:Connect(onRender))
	local function registerClone(inst: Instance)
		if inst:IsA("Model") and trackedClones[inst] == nil then
			trackedClones[inst] = { animMode = "None" }
		end
	end
	local function unregisterClone(inst: Instance)
		if inst:IsA("Model") then
			AnimationDriver.cleanup(inst)
			trackedClones[inst] = nil
		end
	end
	for _, inst in CollectionService:GetTagged("BossAnimatedClone") do
		registerClone(inst)
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("BossAnimatedClone"):Connect(registerClone))
	table.insert(connections, CollectionService:GetInstanceRemovedSignal("BossAnimatedClone"):Connect(unregisterClone))

	local function registerRing(inst: Instance)
		if inst:IsA("Model") then
			trackedMovingRings[inst] = true
		end
	end
	local function unregisterRing(inst: Instance)
		if inst:IsA("Model") then
			trackedMovingRings[inst] = nil
		end
	end
	for _, inst in CollectionService:GetTagged("BossMovingRing") do
		registerRing(inst)
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("BossMovingRing"):Connect(registerRing))
	table.insert(connections, CollectionService:GetInstanceRemovedSignal("BossMovingRing"):Connect(unregisterRing))

	local function registerSmoothMover(inst: Instance)
		if inst:IsA("Model") and motionTrackers.smoothMovers[inst] == nil then
			motionTrackers.smoothMovers[inst] = { curX = 0, curZ = 0, initialized = false }
		end
	end
	local function unregisterSmoothMover(inst: Instance)
		if inst:IsA("Model") then
			motionTrackers.smoothMovers[inst] = nil
		end
	end
	for _, inst in CollectionService:GetTagged("BossSmoothMover") do
		registerSmoothMover(inst)
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("BossSmoothMover"):Connect(registerSmoothMover))
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal("BossSmoothMover"):Connect(unregisterSmoothMover)
	)

	local function registerFrostShrink(inst: Instance)
		if not inst:IsA("Model") or motionTrackers.frostShrinks[inst] ~= nil then
			return
		end
		local segAttr = inst:GetAttribute("FrostSegCount")
		local segCount = if isFinite(segAttr) then math.clamp(math.floor(segAttr :: number), 8, 48) else 24
		local folder = Instance.new("Folder")
		folder.Name = "ClientFrostShrinkRing"
		folder.Parent = ensureRoot()
		local ringParts: { BasePart } = {}
		local outerParts: { BasePart } = {}
		for _ = 1, segCount do
			table.insert(ringParts, makePart(folder, Color3.fromRGB(125, 211, 252), Enum.Material.Neon, 1))
			table.insert(outerParts, makePart(folder, Color3.fromRGB(14, 165, 233), Enum.Material.Ice, 1))
		end
		motionTrackers.frostShrinks[inst] = {
			folder = folder,
			ringParts = ringParts,
			outerParts = outerParts,
			segCount = segCount,
		}
	end
	local function unregisterFrostShrink(inst: Instance)
		if inst:IsA("Model") then
			local visual = motionTrackers.frostShrinks[inst]
			if visual ~= nil then
				visual.folder:Destroy()
				motionTrackers.frostShrinks[inst] = nil
			end
		end
	end
	for _, inst in CollectionService:GetTagged("BossFrostShrinkRing") do
		registerFrostShrink(inst)
	end
	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal("BossFrostShrinkRing"):Connect(registerFrostShrink)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal("BossFrostShrinkRing"):Connect(unregisterFrostShrink)
	)

	local function registerBossModel(inst: Instance)
		if inst:IsA("Model") then
			trackedBossModels[inst] = {}
			ensureBossDashTrail(inst)
		end
	end
	local function unregisterBossModel(inst: Instance)
		if inst:IsA("Model") then
			destroyBossDashTrail(inst)
			trackedBossModels[inst] = nil
		end
	end
	for _, inst in CollectionService:GetTagged("BossArenaModel") do
		registerBossModel(inst)
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("BossArenaModel"):Connect(registerBossModel))
	table.insert(connections, CollectionService:GetInstanceRemovedSignal("BossArenaModel"):Connect(unregisterBossModel))

	local function registerChainTether(inst: Instance)
		if inst:IsA("BasePart") then
			motionTrackers.chainTethers[inst] = true
		end
	end
	local function unregisterChainTether(inst: Instance)
		if inst:IsA("BasePart") then
			motionTrackers.chainTethers[inst] = nil
		end
	end
	for _, inst in CollectionService:GetTagged("BossChainTether") do
		registerChainTether(inst)
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("BossChainTether"):Connect(registerChainTether))
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal("BossChainTether"):Connect(unregisterChainTether)
	)
	task.spawn(function()
		loadMeshTemplates(token)
	end)
	task.spawn(function()
		local folder = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
		local remote = if folder ~= nil then folder:WaitForChild(RemoteNames.BossTelegraphEvent, 30) else nil
		if token == generation and remote ~= nil and remote:IsA("RemoteEvent") then
			table.insert(connections, remote.OnClientEvent:Connect(onPacket))
		end
	end)
end

return BossTelegraphController
