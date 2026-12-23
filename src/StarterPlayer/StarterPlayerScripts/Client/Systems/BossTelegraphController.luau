--!strict
-- 60FPS 4-layer boss ground telegraphs. The server owns hit judgment; this only draws its packets.
-- L1 Neon rim, L2 footprint + shape markers, L3 countdown fill + peak flash, L4 detonation burst.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnimationDriver = require(ReplicatedStorage.Core.AnimationDriver)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local BossGimmickRules = require(ReplicatedStorage.Shared.Rules.BossGimmickRules)
local BossPatternStageRules = require(ReplicatedStorage.Shared.Rules.BossPatternStageRules)
local BossPoseRules = require(ReplicatedStorage.Shared.Rules.BossPoseRules)
local EnvironmentRules = require(ReplicatedStorage.Shared.Rules.EnvironmentRules)
local ClientSettingsStore = require(script.Parent.ClientSettingsStore)
local SoundManager = require(script.Parent.SoundManager)
local VfxManager = require(script.Parent.VfxManager)

local BossTelegraphController = {}

local FOLDER_NAME = "WildHunterBossTelegraphs"
local RIM_TRANSPARENCY = 0.12
local RIM_WIDTH = 0.35
local BACKING_WIDTH = 0.95
local FOOTPRINT_TRANSPARENCY = 0.48
local FILL_TRANSPARENCY = 0.32
local MARKER_TRANSPARENCY = 0.18
local PEAK_LEAD_SEC = 0.2
local PEAK_RIM_SCALE = 1.6
local MAX_BURST_POOL = 64
local FAR_AWAY = CFrame.new(0, -10000, 0)
local PEAK_DEDUPE_SEC = 0.08
local EXPIRY_GRACE_SEC = 0.75
local BURST_SEC = 0.35
local PILLAR_HEIGHT = 14
local SPARK_COUNT = 12
local SWEEP_RIM_SEGMENTS = 40
local SWEEP_MARKERS = 12
local SWEEP_MARKER_SIZE = 0.9
local INVERTED_SEGMENTS = 32
local INVERTED_RIM_SEGMENTS = 48
local INVERTED_BURST_PILLARS = 12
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
	Unblockable = { base = Color3.fromRGB(239, 68, 68), accent = Color3.fromRGB(255, 59, 107) },
	Blockable = { base = Color3.fromRGB(245, 158, 11), accent = Color3.fromRGB(253, 224, 71) },
	Jump = { base = Color3.fromRGB(168, 85, 247), accent = Color3.fromRGB(233, 213, 255) },
	Gimmick = { base = Color3.fromRGB(34, 197, 94), accent = Color3.fromRGB(187, 247, 208) },
	SafeArea = { base = Color3.fromRGB(6, 182, 212), accent = Color3.fromRGB(103, 232, 249) },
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

type FillLayer = { piece: Piece, parts: { BasePart }, segments: number }

-- Parts of an expanding jump ring, moved every frame instead of rebuilt.
type Sweep = {
	startR: number,
	speed: number,
	maxR: number,
	half: number,
	rimBars: { BasePart },
	markerBars: { BasePart },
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

type Record = {
	key: string,
	seq: number,
	originX: number,
	originZ: number,
	floorY: number,
	startServerTime: number,
	hitStartServerTime: number,
	hitEndServerTime: number,
	palette: Palette,
	pieces: { Piece },
	folder: Folder,
	fills: { FillLayer },
	rim: { BasePart },
	flashed: boolean,
	burst: boolean,
	hitMode: string?,
	defenseTag: string,
	-- Server hazards (swept ring, residual zone) have no countdown, flash, or burst.
	isHazard: boolean,
	isResidual: boolean,
	ringStartR: number?,
	ringSpeed: number?,
	ringMaxR: number?,
	jumpWavePlayed: boolean,
	sweep: Sweep?,
	rotateSweep: RotateSweep?,
	locked: boolean,
	sequenceIndex: number?,
	sequenceLabel: TextLabel?,
	eyeLockTargetUserId: number?,
	tetherBar: BasePart?,
	invertedDanger: InvertedDanger?,
}

type BurstPart = { part: BasePart, origin: CFrame, velocity: Vector3, transparency: number, pooled: boolean }
type Burst = { key: string, extras: { BasePart }, parts: { BurstPart }, age: number }

local records: { [string]: Record } = {}
local closed: { [string]: boolean } = {}
local bursts: { Burst } = {}
local burstPillarPool: { Part } = {}
local burstSparkPool: { Part } = {}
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
local motionTrackers = {
	smoothMovers = {} :: { [Model]: { curX: number, curZ: number, initialized: boolean } },
	frostShrinks = {} :: {
		[Model]: { folder: Folder, ringParts: { BasePart }, outerParts: { BasePart }, segCount: number },
	},
	chainTethers = {} :: { [BasePart]: boolean },
}
local initialized = false
local generation = 0

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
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

local function createFill(parent: Instance, piece: Piece, color: Color3, transparency: number): FillLayer
	local parts: { BasePart } = {}
	local segments = 1
	local material = Enum.Material.SmoothPlastic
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
	return { piece = piece, parts = parts, segments = segments }
end

local function layoutFill(fill: FillLayer, originX: number, originZ: number, y: number, progress: number)
	local piece = fill.piece
	local parts = fill.parts
	local origin = Vector3.new(originX, y, originZ)
	local flat = Vector3.new(piece.dirX, 0, piece.dirZ)
	if not piece.sector then
		local from = piece.from * progress
		local to = piece.to * progress
		local center = origin + flat * ((from + to) * 0.5)
		parts[1].Size = Vector3.new(piece.halfWidth * 2, THICKNESS, math.max(0.05, to - from))
		parts[1].CFrame = CFrame.lookAt(center, center + flat)
		return
	end
	local radius = math.max(0.05, piece.inner + (piece.outer - piece.inner) * progress)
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
	local function bar(ax: number, az: number, bx: number, bz: number, width: number)
		makeBar(parent, ax, az, bx, bz, y, width, 0.04, color, Enum.Material.Neon, MARKER_TRANSPARENCY)
	end
	local function chevron(x: number, z: number, fx: number, fz: number, size: number)
		local tipX, tipZ = x + fx * size * 0.5, z + fz * size * 0.5
		local baseX, baseZ = x - fx * size * 0.5, z - fz * size * 0.5
		bar(baseX - fz * size, baseZ + fx * size, tipX, tipZ, 0.3)
		bar(baseX + fz * size, baseZ - fx * size, tipX, tipZ, 0.3)
	end
	local function mark(x: number, z: number, tx: number, tz: number, nx: number, nz: number)
		if tag == "Blockable" then
			bar(x - (tx + nx) * 0.4, z - (tz + nz) * 0.4, x + (tx + nx) * 0.4, z + (tz + nz) * 0.4, 1.1)
		elseif tag == "Jump" then
			chevron(x, z, nx, nz, 0.7)
		elseif tag == "Gimmick" then
			bar(x - tx * 0.8, z - tz * 0.8, x + tx * 0.8, z + tz * 0.8, 0.3)
		elseif tag == "SafeArea" then
			chevron(x, z, -nx, -nz, 0.9)
		else
			bar(x - (tx + nx) * 0.6, z - (tz + nz) * 0.6, x + (tx + nx) * 0.6, z + (tz + nz) * 0.6, 0.3)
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
		record.folder:Destroy()
	end
end

local function makeBurstPoolPart(): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	return part
end

local function takeBurstPart(pool: { Part }): Part
	local part = table.remove(pool)
	if part ~= nil then
		return part
	end
	return makeBurstPoolPart()
end

local function releaseBurstPart(pool: { Part }, part: Part)
	part.Parent = nil
	part.CFrame = FAR_AWAY
	part.Transparency = 1
	part.Shape = Enum.PartType.Block
	if #pool < MAX_BURST_POOL then
		table.insert(pool, part)
	else
		part:Destroy()
	end
end

local function pulseRimBar(part: BasePart)
	part.Color = WHITE
	part.Transparency = 0
	local size = part.Size
	part.Size = Vector3.new(size.X * PEAK_RIM_SCALE, size.Y, size.Z)
end

local function pulseRimParts(parts: { BasePart })
	for _, part in parts do
		pulseRimBar(part)
	end
end

local function releaseBurst(burst: Burst)
	for _, entry in burst.parts do
		if entry.pooled and entry.part:IsA("Part") then
			if entry.part.Shape == Enum.PartType.Cylinder then
				releaseBurstPart(burstPillarPool, entry.part)
			else
				releaseBurstPart(burstSparkPool, entry.part)
			end
		end
	end
	for _, extra in burst.extras do
		extra:Destroy()
	end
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

local function destroyBurstPools()
	for _, part in burstPillarPool do
		part:Destroy()
	end
	for _, part in burstSparkPool do
		part:Destroy()
	end
	table.clear(burstPillarPool)
	table.clear(burstSparkPool)
end

local function clearAll()
	for _, record in records do
		if record.invertedDanger ~= nil then
			record.invertedDanger.folder:Destroy()
		end
		record.folder:Destroy()
	end
	table.clear(records)
	destroyBursts(nil)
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
	local rimY = surfaceY(floorY, 0.26, 0.12)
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
end

local function updateRecord(record: Record, now: number, isActiveInverted: boolean?)
	updateTether(record)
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
	for _, fill in record.fills do
		layoutFill(fill, record.originX, record.originZ, y, progress)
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

local function createRecord(key: string, packet: any, previous: Record?): Record
	local geometry = packet.geometry :: BossPatternStageRules.StageGeometry
	local tag = if geometry.isSafeArea == true then "SafeArea" else packet.defenseTag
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
	local rimY = surfaceY(floorY, 0.26, 0.12)
	local pieces = buildPieces(geometry, packet.dirX, packet.dirZ)
	local isHazard = packet.isHazard == true
	local isResidual = packet.isResidual == true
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
	local sweep: Sweep? = nil
	local rotateSweep: RotateSweep? = nil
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
		table.insert(fills, createFill(folder, band, palette.base, FILL_TRANSPARENCY))
		sweep = {
			startR = startR,
			speed = speed,
			maxR = ringMaxR or (startR + speed * math.max(0, packet.hitEndServerTime - packet.hitStartServerTime)),
			half = half,
			rimBars = rimBars,
			markerBars = markerBars,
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
	for _, piece in if sweeping or rotating then {} else pieces do
		local footprint = createFill(folder, piece, palette.base, FOOTPRINT_TRANSPARENCY)
		layoutFill(footprint, originX, originZ, footprintY, 1)
		if not isResidual and not isInvertedSafe then
			table.insert(fills, createFill(folder, piece, palette.base, FILL_TRANSPARENCY))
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
				BACKING_WIDTH,
				0.06,
				BACKING_COLOR,
				Enum.Material.SmoothPlastic,
				0.35
			)
			local bar = makeBar(
				folder,
				ax,
				az,
				bx,
				bz,
				rimY,
				RIM_WIDTH,
				0.12,
				palette.base,
				Enum.Material.Neon,
				RIM_TRANSPARENCY
			)
			if bar ~= nil then
				table.insert(rim, bar)
			end
		end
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
	local isLocked = packet.locked == true or packet.kind == "Lock"
	local tetherBar: BasePart? = nil
	if eyeLockTargetUserId ~= nil and not isLocked then
		local bar = makePart(folder, palette.accent, Enum.Material.Neon, 0.22)
		bar.Name = "EyeLockTether"
		bar.Size = Vector3.new(0.28, 0.28, 0.5)
		tetherBar = bar
	end
	local record: Record = {
		key = key,
		seq = packet.seq,
		originX = originX,
		originZ = originZ,
		floorY = floorY,
		startServerTime = packet.startServerTime,
		hitStartServerTime = packet.hitStartServerTime,
		hitEndServerTime = packet.hitEndServerTime,
		palette = palette,
		pieces = pieces,
		folder = folder,
		fills = fills,
		rim = rim,
		flashed = isHazard or (previous ~= nil and previous.flashed),
		burst = isHazard or (previous ~= nil and previous.burst),
		hitMode = if type(packet.hitMode) == "string" then packet.hitMode else nil,
		defenseTag = tag,
		isHazard = isHazard,
		isResidual = isResidual,
		ringStartR = ringStartR,
		ringSpeed = ringSpeed,
		ringMaxR = ringMaxR,
		jumpWavePlayed = previous ~= nil and previous.jumpWavePlayed,
		sweep = sweep,
		rotateSweep = rotateSweep,
		locked = isLocked,
		sequenceIndex = seqIndex,
		sequenceLabel = seqLabel,
		eyeLockTargetUserId = eyeLockTargetUserId,
		tetherBar = tetherBar,
		invertedDanger = invertedDanger,
	}
	updateRecord(record, Workspace:GetServerTimeNow(), false)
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

local function spawnBurst(record: Record)
	record.burst = true
	local reduced = ClientSettingsStore.get().reducedVfx == true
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
	local function takePillar(color: Color3, transparency: number, height: number, diameter: number, cf: CFrame): Part
		local pillar = takeBurstPart(burstPillarPool)
		pillar.Color = color
		pillar.Material = Enum.Material.Neon
		pillar.Transparency = transparency
		pillar.Shape = Enum.PartType.Cylinder
		pillar.Size = Vector3.new(height, diameter, diameter)
		pillar.CFrame = cf
		pillar.Parent = root
		return pillar
	end
	local inverted = record.invertedDanger
	if inverted ~= nil then
		-- Detonation erupts across the 150-stud danger zone OUTSIDE the safe circle so players inside feel safe!
		local dangerPalette = PALETTES.Unblockable
		for _, rimPart in inverted.outerRim do
			local ghost = rimPart:Clone()
			ghost.Color = dangerPalette.accent
			ghost.Parent = root
			table.insert(extras, ghost)
			add(ghost, Vector3.new(0, 10, 0), false)
		end
		local pillarCount = if reduced then math.floor(INVERTED_BURST_PILLARS * 0.5) else INVERTED_BURST_PILLARS
		local height = if reduced then PILLAR_HEIGHT * 0.6 else PILLAR_HEIGHT * 1.25
		for index = 1, pillarCount do
			local angle = (index / pillarCount) * math.pi * 2
			local ux, uz = math.sin(angle), math.cos(angle)
			local maxR = rayArenaDistance(
				record.originX,
				record.originZ,
				inverted.safeR,
				inverted.dangerX,
				inverted.dangerZ,
				inverted.dangerR,
				ux,
				uz
			)
			local dist = math.min(maxR - 4, inverted.safeR + (maxR - inverted.safeR) * 0.55)
			local px = record.originX + ux * dist
			local pz = record.originZ + uz * dist
			local pillar = takePillar(
				dangerPalette.accent,
				0.25,
				height,
				4.2,
				CFrame.new(px, record.floorY + height * 0.5, pz) * CFrame.Angles(0, 0, math.pi * 0.5)
			)
			add(pillar, Vector3.new(0, 6, 0), true)
		end
		table.insert(bursts, { key = record.key, extras = extras, parts = parts, age = 0 })
		return
	end
	for _, rimPart in record.rim do
		local ghost = rimPart:Clone()
		ghost.Color = record.palette.accent
		ghost.Parent = root
		table.insert(extras, ghost)
		add(ghost, Vector3.new(0, 7, 0), false)
	end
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
	local height = if reduced then PILLAR_HEIGHT * 0.5 else PILLAR_HEIGHT
	local pillar = takePillar(
		record.palette.accent,
		0.35,
		height,
		2.2,
		CFrame.new(x, record.floorY + height * 0.5, z) * CFrame.Angles(0, 0, math.pi * 0.5)
	)
	add(pillar, Vector3.zero, true)
	if not reduced then
		for index = 1, SPARK_COUNT do
			local angle = (index / SPARK_COUNT) * math.pi * 2
			local spark = takeBurstPart(burstSparkPool)
			spark.Color = WHITE
			spark.Material = Enum.Material.Neon
			spark.Transparency = 0.1
			spark.Shape = Enum.PartType.Block
			spark.Size = Vector3.new(0.45, 0.45, 0.45)
			spark.CFrame = CFrame.new(x, record.floorY + 0.6, z)
			spark.Parent = root
			add(spark, Vector3.new(math.cos(angle) * 16, 14 + (index % 3) * 4, math.sin(angle) * 16), true)
		end
	end
	table.insert(bursts, { key = record.key, extras = extras, parts = parts, age = 0 })
end

local function onRender(dt: number)
	local now = Workspace:GetServerTimeNow()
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
		updateRecord(record, now, key == activeInvertedKey)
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
			pulseRimParts(record.rim)
			if record.sweep ~= nil then
				pulseRimParts(record.sweep.rimBars)
			end
			if record.rotateSweep ~= nil then
				pulseRimParts(record.rotateSweep.edgeBars)
			end
			if record.invertedDanger ~= nil then
				pulseRimParts(record.invertedDanger.outerRim)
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
		local alpha = burst.age / BURST_SEC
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
			local tilt = if rawAlpha < 0.92 then math.rad(-16) else 0
			cloneModel:PivotTo(
				CFrame.lookAt(
					Vector3.new(curX, pivotY :: number, curZ),
					Vector3.new(curX + ndx, pivotY :: number, curZ + ndz)
				) * CFrame.Angles(tilt, 0, 0)
			)
			if rawAlpha < 1 and state.animMode ~= "Dash" then
				state.animMode = "Dash"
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
					AnimationDriver.playClip(cloneModel, "Boss_Pen_Walk", {
						looped = true,
						speed = 2.6,
						priority = Enum.AnimationPriority.Action,
						fadeTime = 0.05,
					})
				end
			elseif rawAlpha >= 1 and state.animMode == "Dash" then
				state.animMode = "Done"
				AnimationDriver.stop(cloneModel, 0.08)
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
				state.animMode = "Idle"
				if
					not AnimationDriver.playClip(cloneModel, "Boss_AshWyvern_Idle", {
						looped = true,
						speed = 1.0,
						priority = Enum.AnimationPriority.Idle,
						fadeTime = 0.05,
					})
				then
					AnimationDriver.playClip(cloneModel, "Boss_Pen_Idle", {
						looped = true,
						speed = 1.0,
						priority = Enum.AnimationPriority.Idle,
						fadeTime = 0.05,
					})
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
	table.clear(motionTrackers.smoothMovers)
	for anchor, visual in motionTrackers.frostShrinks do
		visual.folder:Destroy()
		motionTrackers.frostShrinks[anchor] = nil
	end
	table.clear(motionTrackers.chainTethers)
	resetState()
	destroyBurstPools()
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
		local folder = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
		local remote = if folder ~= nil then folder:WaitForChild(RemoteNames.BossTelegraphEvent, 30) else nil
		if token == generation and remote ~= nil and remote:IsA("RemoteEvent") then
			table.insert(connections, remote.OnClientEvent:Connect(onPacket))
		end
	end)
end

return BossTelegraphController
