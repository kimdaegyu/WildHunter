--!strict
-- Prefab-keyed client pool for field shots, landing disks and impact bursts.
-- Weld once, park with trails cleared, and never scan descendants per frame.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FieldMobLodRules = require(ReplicatedStorage.Shared.Rules.FieldMobLodRules)
local FieldVisualAssembly = require(script.Parent.FieldVisualAssembly)

local PARK_Y = -20000
local MAX_BURSTS = 8
local WHITE = Color3.fromRGB(255, 250, 237)
local GOLD = Color3.fromRGB(255, 185, 56)
local DISK_COLOR = Color3.fromRGB(255, 52, 89)

export type FieldShotPool = {
	acquire: (self: FieldShotPool, path: string) -> BasePart,
	acquireLanding: (self: FieldShotPool, center: Vector3, radius: number) -> BasePart,
	release: (self: FieldShotPool, part: BasePart, landingFloor: number?) -> (),
	playImpact: (self: FieldShotPool, position: Vector3, floor: number) -> (),
	applyFloorTint: (self: FieldShotPool, part: BasePart, floor: number) -> (),
	applyShotStyle: (
		self: FieldShotPool,
		part: BasePart,
		path: string?,
		floor: number,
		speed: number?,
		reduced: boolean?
	) -> (),
	applyLod: (self: FieldShotPool, part: BasePart, distanceStuds: number) -> (),
	enableAfterPlace: (self: FieldShotPool, part: BasePart) -> (),
	activeCount: (self: FieldShotPool) -> number,
	retainedCount: (self: FieldShotPool) -> number,
	destroy: (self: FieldShotPool) -> (),
}

type TrailAuthored = {
	lifetime: number,
	widthScale: NumberSequence,
	color: ColorSequence,
}

type ShotRecord = {
	key: string,
	owner: Instance,
	root: BasePart,
	parts: { BasePart },
	colors: { Color3 },
	transparencies: { number },
	trails: { Trail },
	trailAuthored: { TrailAuthored },
	scaledWidths: { [number]: NumberSequence },
	emitters: { ParticleEmitter },
	welded: boolean,
	active: boolean,
	landing: boolean,
}

type BurstRecord = {
	part: BasePart,
	emitter: ParticleEmitter,
	busyUntil: number,
}

type LandingImpact = (Vector3, number) -> ()

type PoolState = {
	onLanding: LandingImpact?,
	parent: Folder,
	capacity: number,
	records: { [BasePart]: ShotRecord },
	parked: { [string]: { ShotRecord } },
	bursts: { BurstRecord },
	active: number,
	retained: number,
	destroyed: boolean,
}

local FieldShotPool = {}
FieldShotPool.__index = FieldShotPool

local function findPath(root: Instance?, path: string): Instance?
	if root == nil or path == "" then
		return nil
	end
	local current: Instance = root
	for segment in string.gmatch(path, "[^/]+") do
		local nextChild = current:FindFirstChild(segment)
		if nextChild == nil then
			return nil
		end
		current = nextChild
	end
	return current
end

local function colorFromHex(hex: string): Color3
	local raw = string.gsub(hex, "#", "")
	if #raw ~= 6 then
		return WHITE
	end
	local value = tonumber(raw, 16)
	if value == nil then
		return WHITE
	end
	local r = bit32.rshift(value, 16)
	local g = bit32.band(bit32.rshift(value, 8), 255)
	local b = bit32.band(value, 255)
	return Color3.fromRGB(r, g, b)
end

local function configurePart(part: BasePart, anchored: boolean)
	part.Anchored = anchored
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
end

local function weaponPrimary(weapon: Instance): BasePart?
	if weapon:IsA("BasePart") then
		return weapon
	end
	if weapon:IsA("Model") then
		if weapon.PrimaryPart ~= nil then
			return weapon.PrimaryPart
		end
		local found = weapon:FindFirstChildWhichIsA("BasePart", true)
		if found ~= nil then
			weapon.PrimaryPart = found
			return found
		end
	end
	return nil
end

local function authoredWidth(trail: Trail): NumberSequence
	local width = trail.WidthScale
	if width ~= nil then
		return width
	end
	return NumberSequence.new(1, 0)
end

local function collectVisuals(
	owner: Instance
): ({ BasePart }, { Color3 }, { number }, { Trail }, { TrailAuthored }, { ParticleEmitter })
	local parts: { BasePart } = {}
	local colors: { Color3 } = {}
	local transparencies: { number } = {}
	local trails: { Trail } = {}
	local trailAuthored: { TrailAuthored } = {}
	local emitters: { ParticleEmitter } = {}
	if owner:IsA("BasePart") then
		table.insert(parts, owner)
		table.insert(colors, owner.Color)
		table.insert(transparencies, owner.Transparency)
	end
	for _, descendant in owner:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
			table.insert(colors, descendant.Color)
			table.insert(transparencies, descendant.Transparency)
		elseif descendant:IsA("Trail") then
			table.insert(trails, descendant)
			table.insert(trailAuthored, {
				lifetime = descendant.Lifetime,
				widthScale = authoredWidth(descendant),
				color = descendant.Color,
			})
		elseif descendant:IsA("ParticleEmitter") then
			table.insert(emitters, descendant)
		end
	end
	return parts, colors, transparencies, trails, trailAuthored, emitters
end

local function weldOnce(record: ShotRecord)
	if record.welded then
		return
	end
	for _, part in record.parts do
		if part ~= record.root then
			configurePart(part, false)
		end
	end
	configurePart(record.root, true)
	FieldVisualAssembly.bind(record.root, record.parts, CFrame.new(0, PARK_Y, 0))
	record.welded = true
end

local function resetTrail(trail: Trail, enabled: boolean)
	trail.Enabled = false
	pcall(function()
		trail:Clear()
	end)
	trail.Enabled = enabled
end

local function clearTrails(record: ShotRecord)
	for _, trail in record.trails do
		resetTrail(trail, false)
	end
	for _, emitter in record.emitters do
		emitter.Enabled = false
	end
end

local function restoreTrails(record: ShotRecord)
	for index, trail in record.trails do
		local authored = record.trailAuthored[index]
		if authored ~= nil then
			trail.Lifetime = authored.lifetime
			trail.WidthScale = authored.widthScale
			trail.Color = authored.color
		end
	end
end

local function restoreAppearance(record: ShotRecord)
	for index, part in record.parts do
		part.Color = record.colors[index]
		part.Transparency = record.transparencies[index]
		part.LocalTransparencyModifier = 0
	end
	restoreTrails(record)
	record.root.CFrame = CFrame.new(0, PARK_Y, 0)
end

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function scaleWidth(authored: NumberSequence, widthScale: number): NumberSequence
	if widthScale == 1 then
		return authored
	end
	local keypoints = table.create(#authored.Keypoints)
	for index, keypoint in authored.Keypoints do
		keypoints[index] =
			NumberSequenceKeypoint.new(keypoint.Time, keypoint.Value * widthScale, keypoint.Envelope * widthScale)
	end
	return NumberSequence.new(keypoints)
end

local function trailLifetime(trailStuds: number, speed: number?, authored: number): number
	if not isFinite(trailStuds) or trailStuds <= 0 or not isFinite(speed) or (speed :: number) <= 0 then
		return authored
	end
	return math.clamp(trailStuds / (speed :: number), 0.05, 0.18)
end

local function blendTrailColor(weaponHex: string?, floorAccent: Color3): ColorSequence
	if weaponHex == nil or weaponHex == "" then
		return ColorSequence.new(WHITE, floorAccent)
	end
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, WHITE),
		ColorSequenceKeypoint.new(0.5, colorFromHex(weaponHex)),
		ColorSequenceKeypoint.new(1, floorAccent),
	})
end

local function parkRecord(state: PoolState, record: ShotRecord)
	clearTrails(record)
	restoreAppearance(record)
	record.active = false
	if state.retained < state.capacity then
		local list = state.parked[record.key]
		if list == nil then
			list = {}
			state.parked[record.key] = list
		end
		table.insert(list, record)
		state.retained += 1
		return
	end
	state.records[record.root] = nil
	record.owner:Destroy()
end

local function makeFallback(): (Instance, BasePart)
	local part = Instance.new("Part")
	part.Name = "MobProjectile"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(0.7, 0.7, 0.7)
	part.Material = Enum.Material.Neon
	part.Color = WHITE
	configurePart(part, true)
	return part, part
end

local function makeLanding(): BasePart
	local disk = Instance.new("Part")
	disk.Name = "MobLanding"
	disk.Shape = Enum.PartType.Cylinder
	disk.Material = Enum.Material.Neon
	disk.Color = DISK_COLOR
	disk.Transparency = 0.62
	disk.Size = Vector3.new(0.09, 4, 4)
	configurePart(disk, true)
	return disk
end

local function tryCloneShot(path: string): (Instance?, BasePart?)
	local prefabs = ReplicatedStorage:FindFirstChild("Prefabs")
	local template = findPath(prefabs, path)
	if template == nil then
		return nil, nil
	end
	local clone = template:Clone()
	local primary = weaponPrimary(clone)
	if primary == nil then
		clone:Destroy()
		return nil, nil
	end
	return clone, primary
end

local function parkedCount(state: PoolState, key: string): number
	local list = state.parked[key]
	if list == nil then
		return 0
	end
	return #list
end

local function takeParked(state: PoolState, key: string): ShotRecord?
	local list = state.parked[key]
	if list == nil or #list == 0 then
		return nil
	end
	local record = table.remove(list)
	if record ~= nil then
		state.retained -= 1
	end
	return record
end

local function makeFallbackRecord(): ShotRecord
	local owner, root = makeFallback()
	local parts, colors, transparencies, trails, trailAuthored, emitters = collectVisuals(owner)
	return {
		key = FieldMobLodRules.EMPTY_SHOT_KEY,
		owner = owner,
		root = root,
		parts = parts,
		colors = colors,
		transparencies = transparencies,
		trails = trails,
		trailAuthored = trailAuthored,
		scaledWidths = {},
		emitters = emitters,
		welded = false,
		active = false,
		landing = false,
	}
end

local function makeCloneRecord(owner: Instance, root: BasePart, key: string): ShotRecord
	local parts, colors, transparencies, trails, trailAuthored, emitters = collectVisuals(owner)
	return {
		key = key,
		owner = owner,
		root = root,
		parts = parts,
		colors = colors,
		transparencies = transparencies,
		trails = trails,
		trailAuthored = trailAuthored,
		scaledWidths = {},
		emitters = emitters,
		welded = false,
		active = false,
		landing = false,
	}
end

local function activate(state: PoolState, record: ShotRecord): BasePart
	weldOnce(record)
	restoreAppearance(record)
	clearTrails(record)
	record.owner.Parent = state.parent
	record.active = true
	state.active += 1
	state.records[record.root] = record
	return record.root
end

function FieldShotPool.new(parent: Folder, capacity: number, onLanding: LandingImpact?): FieldShotPool
	local resolved = if capacity == capacity and capacity >= 1 then math.floor(capacity) else FieldMobLodRules.MAX_SHOTS
	local state: PoolState = {
		onLanding = onLanding,
		parent = parent,
		capacity = resolved,
		records = {},
		parked = {},
		bursts = {},
		active = 0,
		retained = 0,
		destroyed = false,
	}
	return setmetatable(state, FieldShotPool) :: any
end

function FieldShotPool.acquire(self: FieldShotPool, path: string): BasePart
	local state = self :: any
	local requestedKey = FieldMobLodRules.shotPoolKey(path)
	local plan = FieldMobLodRules.resolveShotAcquire(
		path,
		state.destroyed,
		parkedCount(state, requestedKey),
		"Unknown",
		parkedCount(state, FieldMobLodRules.EMPTY_SHOT_KEY)
	)
	if plan.step == "Reject" then
		error("FieldShotPool is destroyed", 2)
	end
	local parked: ShotRecord? = nil
	if plan.step == "Reuse" then
		parked = takeParked(state, plan.key)
	elseif plan.step == "Clone" then
		local owner, root = tryCloneShot(plan.key)
		if owner ~= nil and root ~= nil then
			parked = makeCloneRecord(owner, root, plan.key)
		else
			plan = FieldMobLodRules.resolveShotAcquire(
				path,
				false,
				0,
				"Missing",
				parkedCount(state, FieldMobLodRules.EMPTY_SHOT_KEY)
			)
			if plan.step == "Reuse" then
				parked = takeParked(state, plan.key)
			end
		end
	end
	if parked == nil then
		parked = makeFallbackRecord()
	end
	return activate(state, parked :: ShotRecord)
end

function FieldShotPool.acquireLanding(self: FieldShotPool, center: Vector3, radius: number): BasePart
	local state = self :: any
	if state.destroyed then
		error("FieldShotPool is destroyed", 2)
	end
	local parked = takeParked(state, FieldMobLodRules.LANDING_SHOT_KEY)
	if parked == nil then
		local disk = makeLanding()
		local parts, colors, transparencies, trails, trailAuthored, emitters = collectVisuals(disk)
		parked = {
			key = FieldMobLodRules.LANDING_SHOT_KEY,
			owner = disk,
			root = disk,
			parts = parts,
			colors = colors,
			transparencies = transparencies,
			trails = trails,
			trailAuthored = trailAuthored,
			scaledWidths = {},
			emitters = emitters,
			welded = true,
			active = false,
			landing = true,
		}
	end
	local record = parked :: ShotRecord
	local diameter = math.max(0.4, radius * 2)
	record.root.Size = Vector3.new(0.09, diameter, diameter)
	local root = activate(state, record)
	root.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2)
	root.Transparency = 0.62
	return root
end

function FieldShotPool.release(self: FieldShotPool, part: BasePart, landingFloor: number?)
	local state = self :: any
	local record = state.records[part]
	if record == nil or record.active ~= true then
		return
	end
	if record.landing and landingFloor ~= nil then
		if state.onLanding then
			state.onLanding(part.CFrame.Position, landingFloor)
		else
			self:playImpact(part.CFrame.Position, landingFloor)
		end
	end
	state.active -= 1
	parkRecord(state, record)
end

local function tintShotParts(record: ShotRecord, floorAccent: Color3)
	for index, piece in record.parts do
		local original = record.colors[index]
		if piece.Name == "Core" or piece.Name == "MobProjectile" then
			piece.Color = WHITE
		elseif piece.Name == "Fin" then
			piece.Color = floorAccent
		elseif piece.Name == "Arrowhead" then
			piece.Color = GOLD
		else
			piece.Color = original
		end
	end
end

function FieldShotPool.applyFloorTint(self: FieldShotPool, part: BasePart, floor: number)
	local state = self :: any
	local record = state.records[part]
	if record == nil or record.landing then
		return
	end
	local accent = colorFromHex(FieldMobLodRules.shotAccentHex(floor))
	tintShotParts(record, accent)
	for _, trail in record.trails do
		trail.Color = ColorSequence.new(WHITE, accent)
	end
end

function FieldShotPool.applyShotStyle(
	self: FieldShotPool,
	part: BasePart,
	path: string?,
	floor: number,
	speed: number?,
	reduced: boolean?
)
	local state = self :: any
	local record = state.records[part]
	if record == nil or record.landing then
		return
	end
	local floorAccent = colorFromHex(FieldMobLodRules.shotAccentHex(floor))
	tintShotParts(record, floorAccent)
	local style = FieldMobLodRules.shotStyle(path or record.key, reduced == true)
	local trailColor = blendTrailColor(style.accentHex, floorAccent)
	for index, trail in record.trails do
		local authored = record.trailAuthored[index]
		trail.Color = trailColor
		if authored ~= nil then
			trail.Lifetime = trailLifetime(style.trailStuds, speed, authored.lifetime)
			local scaled = record.scaledWidths[style.widthScale]
			if scaled == nil then
				scaled = scaleWidth(authored.widthScale, style.widthScale)
				record.scaledWidths[style.widthScale] = scaled
			end
			trail.WidthScale = scaled
		end
	end
end

function FieldShotPool.applyLod(self: FieldShotPool, part: BasePart, distanceStuds: number)
	local state = self :: any
	local record = state.records[part]
	if record == nil then
		return
	end
	if record.landing then
		record.root.LocalTransparencyModifier = 0
		return
	end
	local policy = FieldMobLodRules.resolveShotVfx(distanceStuds)
	for index, piece in record.parts do
		if piece.Name == "Fin" then
			piece.Transparency = if policy.showTail then record.transparencies[index] else 1
		elseif piece ~= record.root or policy.showBody then
			piece.LocalTransparencyModifier = 0
		end
	end
	for _, trail in record.trails do
		trail.Enabled = policy.showTrail and record.active
	end
end

function FieldShotPool.enableAfterPlace(self: FieldShotPool, part: BasePart)
	local state = self :: any
	local record = state.records[part]
	if record == nil then
		return
	end
	for _, trail in record.trails do
		resetTrail(trail, true)
	end
	for _, emitter in record.emitters do
		emitter.Enabled = true
	end
end

function FieldShotPool.playImpact(self: FieldShotPool, position: Vector3, floor: number)
	local state = self :: any
	if state.destroyed then
		return
	end
	local now = os.clock()
	local chosen: BurstRecord? = nil
	for _, burst in state.bursts do
		if burst.busyUntil <= now then
			chosen = burst
			break
		end
	end
	if chosen == nil and #state.bursts < MAX_BURSTS then
		local part = Instance.new("Part")
		part.Name = "MobShotImpact"
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.new(0.35, 0.35, 0.35)
		part.Material = Enum.Material.Neon
		part.Transparency = 1
		configurePart(part, true)
		part.Parent = state.parent
		local emitter = Instance.new("ParticleEmitter")
		emitter.Rate = 0
		emitter.Lifetime = NumberRange.new(0.12, 0.2)
		emitter.Speed = NumberRange.new(4, 8)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.LightEmission = 0.6
		emitter.LightInfluence = 0
		emitter.Size = NumberSequence.new(0.28, 0)
		emitter.Parent = part
		chosen = {
			part = part,
			emitter = emitter,
			busyUntil = 0,
		}
		table.insert(state.bursts, chosen)
	end
	if chosen == nil then
		return
	end
	local accent = colorFromHex(FieldMobLodRules.shotAccentHex(floor))
	chosen.part.CFrame = CFrame.new(position)
	chosen.emitter.Color = ColorSequence.new(WHITE, accent)
	chosen.emitter:Emit(6)
	chosen.busyUntil = now + 0.22
end

function FieldShotPool.activeCount(self: FieldShotPool): number
	return (self :: any).active
end

function FieldShotPool.retainedCount(self: FieldShotPool): number
	return (self :: any).retained
end

function FieldShotPool.destroy(self: FieldShotPool)
	local state = self :: any
	if state.destroyed then
		return
	end
	state.destroyed = true
	for _, record in state.records do
		record.owner:Destroy()
	end
	for _, burst in state.bursts do
		burst.part:Destroy()
	end
	table.clear(state.records)
	table.clear(state.parked)
	table.clear(state.bursts)
	state.active = 0
	state.retained = 0
end

return FieldShotPool
