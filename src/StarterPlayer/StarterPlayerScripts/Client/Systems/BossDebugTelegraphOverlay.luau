--!strict
-- Studio-only boss ground-hitbox debug overlay. Live servers never allocate instances or do per-frame work.
local RunService = game:GetService("RunService")

local IS_STUDIO = RunService:IsStudio()

local BossDebugTelegraphOverlay = {}

export type DebugStageSnapshot = {
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	floorY: number,
	geometry: any,
	startServerTime: number,
	hitStartServerTime: number,
	hitEndServerTime: number,
	locked: boolean,
	defenseTag: string?,
	isSafeArea: boolean?,
	ringStartR: number?,
	ringSpeed: number?,
	ringMaxR: number?,
	patternCode: string,
	stageId: number,
}

if not IS_STUDIO then
	function BossDebugTelegraphOverlay.init() end
	function BossDebugTelegraphOverlay.syncStage(_key: string, _stageData: DebugStageSnapshot) end
	function BossDebugTelegraphOverlay.removeStage(_key: string) end
	function BossDebugTelegraphOverlay.step(_now: number, _bossModel: Model?) end
	function BossDebugTelegraphOverlay.clearAll() end
	function BossDebugTelegraphOverlay.destroy() end
	return BossDebugTelegraphOverlay
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local TelegraphVfxAssets = require(ReplicatedStorage.Core.TelegraphVfxAssets)
local BossPatternStageRules = require(ReplicatedStorage.Shared.Rules.BossPatternStageRules)
local BossPoseRules = require(ReplicatedStorage.Shared.Rules.BossPoseRules)
local EnvironmentRules = require(ReplicatedStorage.Shared.Rules.EnvironmentRules)
local TelegraphVisualRules = require(ReplicatedStorage.Shared.Rules.TelegraphVisualRules)

local FOLDER_NAME = "WildHunterDebugTelegraphs"
local RIM_WIDTH = 0.15
local RIM_HEIGHT = 0.06
local THICKNESS = EnvironmentRules.DUNGEON_FLOOR_LAYERS.telegraphBaseThickness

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
}

type StageVisual = {
	folder: Folder,
	snapshot: DebugStageSnapshot,
	fills: { FillLayer },
	footprints: { FillLayer },
	rim: { BasePart },
	signature: string,
}

local snapshots: { [string]: DebugStageSnapshot } = {}
local visuals: { [string]: StageVisual } = {}
local connections: { RBXScriptConnection } = {}
local rootFolder: Folder? = nil
local canvas: ResponsiveCanvas.CanvasHandle? = nil
local hudLabel: TextLabel? = nil
local initialized = false
local overlayEnabled = false
local timingEnabled = false

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function rotate(x: number, z: number, angle: number): (number, number)
	local c = math.cos(angle)
	local s = math.sin(angle)
	return x * c - z * s, x * s + z * c
end

local function rgbColor(color: TelegraphVisualRules.ColorRgb): Color3
	return Color3.fromRGB(color.r, color.g, color.b)
end

local function surfaceY(floorY: number, topOffset: number, height: number): number
	return EnvironmentRules.computeSlabCenterY(floorY, topOffset, height)
end

local function fillProgress(snapshot: DebugStageSnapshot, now: number): number
	local duration = snapshot.hitStartServerTime - snapshot.startServerTime
	if duration <= 1e-3 then
		return 1
	end
	return math.clamp((now - snapshot.startServerTime) / duration, 0, 1)
end

local function overlayOn(): boolean
	local player = Players.LocalPlayer
	return player ~= nil and player:GetAttribute("CheatBossDebugTelegraph") == true
end

local function timingOn(): boolean
	local player = Players.LocalPlayer
	return overlayOn() and player ~= nil and player:GetAttribute("CheatBossDebugTiming") == true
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

local function placeBar(part: BasePart, ax: number, az: number, bx: number, bz: number, y: number, width: number)
	local delta = Vector3.new(bx - ax, 0, bz - az)
	local length = math.max(0.05, delta.Magnitude)
	local mid = Vector3.new((ax + bx) * 0.5, y, (az + bz) * 0.5)
	part.Size = Vector3.new(width, part.Size.Y, length)
	part.CFrame = CFrame.lookAt(mid, mid + delta)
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

local function liveRingRadius(snapshot: DebugStageSnapshot, now: number): number
	local geo = snapshot.geometry
	local startR = if isFinite(snapshot.ringStartR)
		then snapshot.ringStartR :: number
		elseif type(geo) == "table" and isFinite(geo.radius) then geo.radius
		else 4
	local speed = if isFinite(snapshot.ringSpeed) then snapshot.ringSpeed :: number else 0
	local maxR = if isFinite(snapshot.ringMaxR) then snapshot.ringMaxR :: number else math.huge
	local elapsed = math.max(0, now - snapshot.hitStartServerTime)
	return math.min(maxR, startR + elapsed * speed)
end

local function buildPieces(geo: any, dirX: number, dirZ: number, ringRadius: number?): { Piece }
	local pieces: { Piece } = {}
	if type(geo) ~= "table" or type(geo.shape) ~= "string" then
		return pieces
	end
	local length = math.sqrt(dirX * dirX + dirZ * dirZ)
	local nx, nz = 0, 1
	if length > 1e-6 then
		nx, nz = dirX / length, dirZ / length
	end
	local shape = geo.shape
	local angle = if isFinite(geo.angleRad) then geo.angleRad else 0
	if shape == "Circle" and isFinite(geo.radius) then
		table.insert(pieces, sectorPiece(nx, nz, math.pi, 0, geo.radius))
	elseif shape == "Cone" and isFinite(geo.radius) and isFinite(geo.halfAngleDeg) then
		local half = math.rad(math.clamp(geo.halfAngleDeg, 0, 180))
		table.insert(pieces, sectorPiece(nx, nz, half, 0, geo.radius))
	elseif shape == "Donut" and isFinite(geo.innerRadius) and isFinite(geo.outerRadius) then
		table.insert(pieces, sectorPiece(nx, nz, math.pi, geo.innerRadius, geo.outerRadius))
	elseif shape == "ExpandingJumpRing" then
		local radius = if isFinite(ringRadius)
			then ringRadius :: number
			elseif isFinite(geo.radius) then geo.radius
			else 4
		local thickness = if isFinite(geo.ringThickness)
			then geo.ringThickness
			else BossPatternStageRules.DEFAULT_RING_THICKNESS
		local half = thickness * 0.5
		table.insert(pieces, sectorPiece(nx, nz, math.pi, math.max(0, radius - half), radius + half))
	elseif (shape == "Line" or shape == "Rect") and isFinite(geo.length) and isFinite(geo.width) then
		table.insert(pieces, rectPiece(nx, nz, 0, geo.length, geo.width * 0.5))
	elseif shape == "Cross" and isFinite(geo.length) and isFinite(geo.width) then
		local ax, az = rotate(nx, nz, angle)
		local reach = geo.length
		local half = geo.width * 0.5
		table.insert(pieces, rectPiece(ax, az, -reach, reach, half))
		table.insert(pieces, rectPiece(-az, ax, -reach, reach, half))
	elseif shape == "Star" and isFinite(geo.rayCount) and isFinite(geo.length) and isFinite(geo.width) then
		local rays = math.max(1, math.floor(geo.rayCount))
		for index = 0, rays - 1 do
			local rx, rz = rotate(nx, nz, angle + (math.pi * 2 * index) / rays)
			table.insert(pieces, rectPiece(rx, rz, 0, geo.length, geo.width * 0.5))
		end
	elseif shape == "Pizza" and isFinite(geo.sliceCount) and isFinite(geo.radius) then
		local slices = math.max(1, math.floor(geo.sliceCount))
		local span = math.pi * 2 / slices
		local mask = geo.activeMask
		for index = 1, slices do
			if mask ~= nil and mask[index] == true then
				local theta = math.atan2(nx, nz) + angle + (index - 0.5) * span
				local sx, sz = math.sin(theta), math.cos(theta)
				table.insert(pieces, sectorPiece(sx, sz, span * 0.5, 0, geo.radius))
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

local function applyFillTexture(part: BasePart, piece: Piece)
	local textureUrl = TelegraphVfxAssets.getTextureUrl(fillTextureKey(piece))
	if textureUrl == "" then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "DebugFillTex"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 16
	gui.LightInfluence = 0
	gui.Parent = part
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = textureUrl
	image.ImageTransparency = 0.35
	image.Parent = gui
end

local function createFill(parent: Instance, piece: Piece, color: Color3, transparency: number): FillLayer
	local parts: { BasePart } = {}
	local segments = 1
	local material = Enum.Material.SmoothPlastic
	if not piece.sector then
		local part = makePart(parent, color, material, transparency)
		applyFillTexture(part, piece)
		table.insert(parts, part)
	elseif isFullDisc(piece) then
		local disc = makePart(parent, color, material, transparency)
		if disc:IsA("Part") then
			disc.Shape = Enum.PartType.Cylinder
		end
		applyFillTexture(disc, piece)
		table.insert(parts, disc)
	elseif piece.inner <= 0 then
		segments = math.max(1, math.ceil(math.deg(piece.halfRad) * 2 / 12))
		for _ = 1, segments * 2 do
			table.insert(parts, makePart(parent, color, material, transparency, true))
		end
	else
		segments = math.max(3, math.ceil(math.deg(piece.halfRad) * 2 / 8))
		for _ = 1, segments do
			local part = makePart(parent, color, material, transparency)
			applyFillTexture(part, piece)
			table.insert(parts, part)
		end
	end
	return {
		piece = piece,
		parts = parts,
		segments = segments,
		leadingParts = {},
	}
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
			if right ~= nil and left ~= nil then
				right.Size = size
				right.CFrame = sliceCf
					* CFrame.new(seg.halfChord * 0.5, 0, seg.apothem * 0.5)
					* CFrame.Angles(0, 0, -math.pi * 0.5)
				left.Size = size
				left.CFrame = sliceCf
					* CFrame.new(-seg.halfChord * 0.5, 0, seg.apothem * 0.5)
					* CFrame.Angles(0, 0, math.pi * 0.5)
			end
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

local function geometrySignature(snapshot: DebugStageSnapshot, ringRadius: number?): string
	local geo = snapshot.geometry
	if type(geo) ~= "table" then
		return "none"
	end
	local mask = ""
	if type(geo.activeMask) == "table" then
		local bits = {}
		for index, on in geo.activeMask do
			if on == true then
				table.insert(bits, tostring(index))
			end
		end
		table.sort(bits)
		mask = table.concat(bits, ",")
	end
	return table.concat({
		tostring(geo.shape),
		tostring(geo.radius),
		tostring(geo.innerRadius),
		tostring(geo.outerRadius),
		tostring(geo.length),
		tostring(geo.width),
		tostring(geo.halfAngleDeg),
		tostring(geo.angleRad),
		tostring(geo.rayCount),
		tostring(geo.sliceCount),
		tostring(geo.ringThickness),
		mask,
		string.format("%.3f", snapshot.dirX),
		string.format("%.3f", snapshot.dirZ),
		if ringRadius ~= nil then string.format("%.2f", ringRadius) else "",
	}, "|")
end

local function destroyVisual(key: string)
	local visual = visuals[key]
	if visual ~= nil then
		visual.folder:Destroy()
		visuals[key] = nil
	end
end

local function destroyHud()
	if canvas ~= nil then
		canvas.destroy()
		canvas = nil
	end
	hudLabel = nil
end

local function ensureHud()
	if canvas ~= nil and hudLabel ~= nil then
		return
	end
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui == nil then
		return
	end
	local handle = ResponsiveCanvas.create(playerGui, "WildHunterDebugTelegraphHud", {
		displayOrder = 40,
		resetOnSpawn = false,
		replaceExisting = true,
	})
	local label = Instance.new("TextLabel")
	label.Name = "TimingReadout"
	label.BackgroundColor3 = Color3.fromRGB(12, 16, 24)
	label.BackgroundTransparency = 0.22
	label.BorderSizePixel = 0
	label.AnchorPoint = Vector2.new(0, 0)
	label.Position = UDim2.new(0, 16, 0, 72)
	label.Size = UDim2.fromOffset(720, 220)
	label.Font = Enum.Font.GothamBold
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextColor3 = Color3.fromRGB(235, 242, 255)
	label.TextWrapped = true
	label.Text = ""
	label.AutoLocalize = false
	label.Active = false
	ResponsiveCanvas.fitText(label, 20, 10)
	label.Parent = handle.root
	canvas = handle
	hudLabel = label
end

local function rebuildVisual(key: string, snapshot: DebugStageSnapshot, now: number)
	destroyVisual(key)
	local ringRadius = if type(snapshot.geometry) == "table" and snapshot.geometry.shape == "ExpandingJumpRing"
		then liveRingRadius(snapshot, now)
		else nil
	local pieces = buildPieces(snapshot.geometry, snapshot.dirX, snapshot.dirZ, ringRadius)
	if #pieces == 0 then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = key
	folder.Parent = ensureRoot()
	local layers = EnvironmentRules.DUNGEON_FLOOR_LAYERS
	local footprintY = surfaceY(snapshot.floorY, layers.telegraphBaseTopOffset, THICKNESS)
	local fillY = surfaceY(snapshot.floorY, layers.telegraphFillTopOffset, THICKNESS)
	local rimY = surfaceY(snapshot.floorY, 0.24, RIM_HEIGHT)
	local fills: { FillLayer } = {}
	local footprints: { FillLayer } = {}
	local rim: { BasePart } = {}
	for _, piece in pieces do
		local footprint = createFill(folder, piece, Color3.fromRGB(40, 40, 48), 0.62)
		layoutFill(footprint, snapshot.originX, snapshot.originZ, footprintY, 1)
		table.insert(footprints, footprint)
		local fill = createFill(folder, piece, Color3.fromRGB(240, 140, 25), 0.72)
		fill.leadingParts = createLeadingEdges(folder, piece, Color3.fromRGB(255, 220, 90), 36)
		layoutFill(fill, snapshot.originX, snapshot.originZ, fillY, 0)
		table.insert(fills, fill)
		for _, edge in outline(piece, snapshot.originX, snapshot.originZ) do
			local bar = makeBar(
				folder,
				edge[1],
				edge[2],
				edge[3],
				edge[4],
				rimY,
				RIM_WIDTH,
				RIM_HEIGHT,
				Color3.fromRGB(255, 190, 45),
				Enum.Material.Neon,
				0.18
			)
			if bar ~= nil then
				table.insert(rim, bar)
			end
		end
	end
	visuals[key] = {
		folder = folder,
		snapshot = snapshot,
		fills = fills,
		footprints = footprints,
		rim = rim,
		signature = geometrySignature(snapshot, ringRadius),
	}
end

local function layoutRim(visual: StageVisual, snapshot: DebugStageSnapshot)
	local ringRadius = if type(snapshot.geometry) == "table" and snapshot.geometry.shape == "ExpandingJumpRing"
		then liveRingRadius(snapshot, Workspace:GetServerTimeNow())
		else nil
	local pieces = buildPieces(snapshot.geometry, snapshot.dirX, snapshot.dirZ, ringRadius)
	local rimY = surfaceY(snapshot.floorY, 0.24, RIM_HEIGHT)
	local cursor = 1
	for _, piece in pieces do
		for _, edge in outline(piece, snapshot.originX, snapshot.originZ) do
			local part = visual.rim[cursor]
			if part ~= nil then
				placeBar(part, edge[1], edge[2], edge[3], edge[4], rimY, RIM_WIDTH)
			end
			cursor += 1
		end
	end
end

local function paintVisual(visual: StageVisual, snapshot: DebugStageSnapshot, now: number)
	local isSafe = snapshot.isSafeArea == true
		or (type(snapshot.geometry) == "table" and snapshot.geometry.isSafeArea == true)
	local style = TelegraphVisualRules.resolveDebugTelegraphState(
		now,
		snapshot.startServerTime,
		snapshot.hitStartServerTime,
		snapshot.hitEndServerTime,
		snapshot.locked,
		snapshot.defenseTag,
		isSafe
	)
	local progress = if style.phase == "ActiveHit" or style.phase == "Expired" then 1 else fillProgress(snapshot, now)
	if style.phase == "Pending" then
		progress = 0
	end
	local layers = EnvironmentRules.DUNGEON_FLOOR_LAYERS
	local footprintY = surfaceY(snapshot.floorY, layers.telegraphBaseTopOffset, THICKNESS)
	local fillY = surfaceY(snapshot.floorY, layers.telegraphFillTopOffset, THICKNESS)
	local fillColor = rgbColor(style.fillRgb)
	local rimColor = rgbColor(style.rimRgb)
	for _, footprint in visual.footprints do
		layoutFill(footprint, snapshot.originX, snapshot.originZ, footprintY, 1)
		for _, part in footprint.parts do
			part.Color = fillColor
			part.Transparency = 0.62
		end
	end
	for _, fill in visual.fills do
		layoutFill(fill, snapshot.originX, snapshot.originZ, fillY, progress)
		for _, part in fill.parts do
			part.Color = fillColor
			part.Transparency = style.fillTransparency
		end
		layoutLeadingEdges(
			fill,
			snapshot.originX,
			snapshot.originZ,
			fillY + 0.03,
			progress,
			0.16,
			style.rimTransparency,
			rimColor
		)
	end
	layoutRim(visual, snapshot)
	for _, part in visual.rim do
		part.Color = rimColor
		part.Transparency = style.rimTransparency
	end
	visual.snapshot = snapshot
end

local function refreshHud(now: number, bossModel: Model?)
	if not timingEnabled then
		destroyHud()
		return
	end
	ensureHud()
	local label = hudLabel
	if label == nil then
		return
	end
	local clip = if bossModel ~= nil then bossModel:GetAttribute("BossAnimClip") else nil
	local marker = if bossModel ~= nil then bossModel:GetAttribute("BossLastMarker") else nil
	local bossPhase = if bossModel ~= nil then bossModel:GetAttribute("BossPhase") else nil
	local lines = { Localization.getText(LocalizationKeys.Cheat_DebugTelegraph_Name) }
	local keys = {}
	for key in snapshots do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in keys do
		local snapshot = snapshots[key]
		local geo = snapshot.geometry
		local shape = if type(geo) == "table" and type(geo.shape) == "string" then geo.shape else "?"
		local phase = TelegraphVisualRules.resolveDebugTelegraphState(
			now,
			snapshot.startServerTime,
			snapshot.hitStartServerTime,
			snapshot.hitEndServerTime,
			snapshot.locked,
			snapshot.defenseTag,
			snapshot.isSafeArea == true or (type(geo) == "table" and geo.isSafeArea == true)
		).phase
		table.insert(
			lines,
			TelegraphVisualRules.formatDebugTelegraphLine({
				patternCode = snapshot.patternCode,
				stageId = snapshot.stageId,
				shape = shape,
				radius = if type(geo) == "table" then geo.radius else nil,
				innerRadius = if type(geo) == "table" then geo.innerRadius else nil,
				outerRadius = if type(geo) == "table" then geo.outerRadius else nil,
				length = if type(geo) == "table" then geo.length else nil,
				width = if type(geo) == "table" then geo.width else nil,
				halfAngleDeg = if type(geo) == "table" then geo.halfAngleDeg else nil,
				elapsedFromStartSec = now - snapshot.startServerTime,
				castDurationSec = snapshot.hitStartServerTime - snapshot.startServerTime,
				hitWindowSec = snapshot.hitEndServerTime - snapshot.hitStartServerTime,
				phase = phase,
				bossPhase = if type(bossPhase) == "string" then bossPhase else nil,
				bossAnimClip = if type(clip) == "string" then clip else nil,
				bossLastMarker = if type(marker) == "string" then marker else nil,
			})
		)
	end
	label.Text = table.concat(lines, "\n")
end

local function rebuildAllFromSnapshots(now: number)
	for key in visuals do
		destroyVisual(key)
	end
	if not overlayEnabled then
		return
	end
	for key, snapshot in snapshots do
		rebuildVisual(key, snapshot, now)
	end
end

local function refreshFlags()
	overlayEnabled = overlayOn()
	timingEnabled = timingOn()
	if not overlayEnabled then
		BossDebugTelegraphOverlay.clearAll()
		return
	end
	rebuildAllFromSnapshots(Workspace:GetServerTimeNow())
	if not timingEnabled then
		destroyHud()
	end
end

function BossDebugTelegraphOverlay.init()
	if not IS_STUDIO or initialized then
		return
	end
	initialized = true
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	table.insert(connections, player:GetAttributeChangedSignal("CheatBossDebugTelegraph"):Connect(refreshFlags))
	table.insert(connections, player:GetAttributeChangedSignal("CheatBossDebugTiming"):Connect(refreshFlags))
	refreshFlags()
end

function BossDebugTelegraphOverlay.syncStage(key: string, stageData: DebugStageSnapshot)
	if not IS_STUDIO or type(key) ~= "string" or type(stageData) ~= "table" then
		return
	end
	snapshots[key] = stageData
	if not overlayEnabled then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local ringRadius = if type(stageData.geometry) == "table"
			and stageData.geometry.shape == "ExpandingJumpRing"
		then liveRingRadius(stageData, now)
		else nil
	local signature = geometrySignature(stageData, ringRadius)
	local visual = visuals[key]
	if visual == nil or visual.signature ~= signature then
		rebuildVisual(key, stageData, now)
		visual = visuals[key]
	end
	if visual ~= nil then
		paintVisual(visual, stageData, now)
	end
end

function BossDebugTelegraphOverlay.removeStage(key: string)
	if not IS_STUDIO then
		return
	end
	snapshots[key] = nil
	destroyVisual(key)
end

function BossDebugTelegraphOverlay.step(now: number, bossModel: Model?)
	if not IS_STUDIO or not overlayEnabled then
		return
	end
	local stamp = if isFinite(now) then now else Workspace:GetServerTimeNow()
	for key, snapshot in snapshots do
		local ringRadius = if type(snapshot.geometry) == "table"
				and snapshot.geometry.shape == "ExpandingJumpRing"
			then liveRingRadius(snapshot, stamp)
			else nil
		local signature = geometrySignature(snapshot, ringRadius)
		local visual = visuals[key]
		if visual == nil or visual.signature ~= signature then
			rebuildVisual(key, snapshot, stamp)
			visual = visuals[key]
		end
		if visual ~= nil then
			paintVisual(visual, snapshot, stamp)
		end
	end
	refreshHud(stamp, bossModel)
end

function BossDebugTelegraphOverlay.clearAll()
	if not IS_STUDIO then
		return
	end
	for key in visuals do
		destroyVisual(key)
	end
	table.clear(snapshots)
	destroyHud()
	if rootFolder ~= nil then
		rootFolder:Destroy()
		rootFolder = nil
	end
end

function BossDebugTelegraphOverlay.destroy()
	if not IS_STUDIO then
		return
	end
	initialized = false
	overlayEnabled = false
	timingEnabled = false
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	BossDebugTelegraphOverlay.clearAll()
end

return BossDebugTelegraphOverlay
