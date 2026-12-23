--!strict
-- 60FPS 4-layer boss ground telegraphs. The server owns hit judgment; this only draws its packets.
-- L1 Neon rim, L2 footprint + shape markers, L3 countdown fill + peak flash, L4 detonation burst.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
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
local BACKING_WIDTH = 0.75
local FOOTPRINT_TRANSPARENCY = 0.62
local FILL_TRANSPARENCY = 0.42
local MARKER_TRANSPARENCY = 0.18
local PEAK_LEAD_SEC = 0.2
local PEAK_DEDUPE_SEC = 0.08
local EXPIRY_GRACE_SEC = 0.75
local BURST_SEC = 0.35
local PILLAR_HEIGHT = 14
local SPARK_COUNT = 12
local SWEEP_RIM_SEGMENTS = 40
local SWEEP_MARKERS = 12
local SWEEP_MARKER_SIZE = 0.9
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
}
local THICKNESS = EnvironmentRules.DUNGEON_FLOOR_LAYERS.telegraphBaseThickness

local WHITE = Color3.fromRGB(255, 255, 255)
local BACKING_COLOR = Color3.fromRGB(17, 24, 39)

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
	locked: boolean,
	sequenceIndex: number?,
	eyeLockTargetUserId: number?,
	tetherBar: BasePart?,
}

type BurstPart = { part: BasePart, origin: CFrame, velocity: Vector3, transparency: number }
type Burst = { key: string, folder: Folder, parts: { BurstPart }, age: number }

local records: { [string]: Record } = {}
local closed: { [string]: boolean } = {}
local bursts: { Burst } = {}
local connections: { RBXScriptConnection } = {}
local rootFolder: Folder? = nil
local instanceId: string? = nil
local resetSeq = -1
local lastPeakHitStart = -math.huge
local lastPeakClock = -math.huge
local lastHumCast: string? = nil
local lastEyeLockCast: string? = nil
local eyeLockSeq = 0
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
		record.folder:Destroy()
	end
end

local function destroyBursts(key: string?)
	for index = #bursts, 1, -1 do
		if key == nil or bursts[index].key == key then
			bursts[index].folder:Destroy()
			table.remove(bursts, index)
		end
	end
end

local function clearAll()
	for _, record in records do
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
			RIM_WIDTH
		)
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

local function updateRecord(record: Record, now: number)
	updateTether(record)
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
local function attachSequenceBadge(parent: Instance, originX: number, originZ: number, floorY: number, seqIndex: number)
	local anchor = makePart(parent, WHITE, Enum.Material.SmoothPlastic, 1)
	anchor.Name = "SeqAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(originX, floorY + 2.8, originZ)
	local gui = Instance.new("BillboardGui")
	gui.Name = "SequenceBadge"
	-- Stud-based scale so world proportion stays identical across Mobile, Tablet, and 4K PC.
	gui.Size = UDim2.fromScale(7, 7)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 220
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Name = "Number"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = tostring(seqIndex)
	label.TextScaled = true
	label.TextColor3 = WHITE
	label.TextStrokeColor3 = BACKING_COLOR
	label.TextStrokeTransparency = 0.1
	label.Parent = gui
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
	local sweeping = isHazard and packet.hitMode == "Swept" and ringSpeed ~= nil and ringSpeed > 0
	local fills: { FillLayer } = {}
	local rim: { BasePart } = {}
	local sweep: Sweep? = nil
	if sweeping then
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
	for _, piece in if sweeping then {} else pieces do
		local footprint = createFill(folder, piece, palette.base, FOOTPRINT_TRANSPARENCY)
		layoutFill(footprint, originX, originZ, footprintY, 1)
		if not isResidual then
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
	if seqIndex ~= nil then
		attachSequenceBadge(folder, originX, originZ, floorY, seqIndex)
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
		locked = isLocked,
		sequenceIndex = seqIndex,
		eyeLockTargetUserId = eyeLockTargetUserId,
		tetherBar = tetherBar,
	}
	updateRecord(record, Workspace:GetServerTimeNow())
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
	local folder = Instance.new("Folder")
	folder.Name = record.key .. "_Burst"
	local parts: { BurstPart } = {}
	local function add(part: BasePart, velocity: Vector3)
		table.insert(
			parts,
			{ part = part, origin = part.CFrame, velocity = velocity, transparency = part.Transparency }
		)
	end
	for _, rimPart in record.rim do
		local ghost = rimPart:Clone()
		ghost.Color = record.palette.accent
		ghost.Parent = folder
		add(ghost, Vector3.new(0, 7, 0))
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
	local pillar = makePart(folder, record.palette.accent, Enum.Material.Neon, 0.35)
	if pillar:IsA("Part") then
		pillar.Shape = Enum.PartType.Cylinder
	end
	pillar.Size = Vector3.new(height, 2.2, 2.2)
	pillar.CFrame = CFrame.new(x, record.floorY + height * 0.5, z) * CFrame.Angles(0, 0, math.pi * 0.5)
	add(pillar, Vector3.zero)
	if not reduced then
		for index = 1, SPARK_COUNT do
			local angle = (index / SPARK_COUNT) * math.pi * 2
			local spark = makePart(folder, WHITE, Enum.Material.Neon, 0.1)
			spark.Size = Vector3.new(0.45, 0.45, 0.45)
			spark.CFrame = CFrame.new(x, record.floorY + 0.6, z)
			add(spark, Vector3.new(math.cos(angle) * 16, 14 + (index % 3) * 4, math.sin(angle) * 16))
		end
	end
	folder.Parent = ensureRoot()
	table.insert(bursts, { key = record.key, folder = folder, parts = parts, age = 0 })
end

local function onRender(dt: number)
	local now = Workspace:GetServerTimeNow()
	for key, record in records do
		local grace = if record.isHazard then 0 else EXPIRY_GRACE_SEC
		if now > record.hitEndServerTime + grace then
			destroyRecord(key)
			continue
		end
		updateRecord(record, now)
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
			for _, part in record.rim do
				part.Color = WHITE
				part.Transparency = 0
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
			burst.folder:Destroy()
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
	resetState()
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
	task.spawn(function()
		local folder = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
		local remote = if folder ~= nil then folder:WaitForChild(RemoteNames.BossTelegraphEvent, 30) else nil
		if token == generation and remote ~= nil and remote:IsA("RemoteEvent") then
			table.insert(connections, remote.OnClientEvent:Connect(onPacket))
		end
	end)
end

return BossTelegraphController
