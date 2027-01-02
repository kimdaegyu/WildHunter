--!strict
-- Server-authoritative boss pattern stage clock, 9-shape geometry, and telegraph packets.
-- Zero Roblox engine globals so Lune can verify hit judgment independently of visuals.

local BossPatternStageRules = {}

export type OriginRef = "BossStart" | "BossLanding" | "TargetPos" | "ArenaCenter"
export type DefenseTag = "Unblockable" | "Blockable" | "Jump" | "Gimmick"
export type HitMode = "Instant" | "Swept" | "Periodic"
export type StageShape = "Circle" | "Cone" | "Rect" | "Line" | "Donut" | "Cross" | "Star" | "Pizza" | "ExpandingJumpRing"
export type TelegraphPacketKind = "Spawn" | "Lock" | "Cancel" | "End" | "SnapshotSync"

export type StageGeometry = {
	shape: StageShape,
	radius: number?,
	innerRadius: number?,
	outerRadius: number?,
	length: number?,
	width: number?,
	halfAngleDeg: number?,
	angleRad: number?,
	rayCount: number?,
	sliceCount: number?,
	activeMask: { [number]: boolean }?,
	ringThickness: number?,
	waveHeight: number?,
	isSafeArea: boolean?,
	invertHit: boolean?,
	dangerOriginX: number?,
	dangerOriginZ: number?,
	dangerRadius: number?,
}

export type ResolvedStageState = {
	resetSeq: number,
	castId: number,
	stageId: number,
	patternCode: string,
	originRef: OriginRef,
	defenseTag: DefenseTag,
	hitMode: HitMode,
	geometry: StageGeometry,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	floorY: number,
	startServerTime: number,
	lockAtServerTime: number,
	hitStartServerTime: number,
	hitEndServerTime: number,
	locked: boolean,
	seq: number,
	tickIntervalSec: number?,
}

export type PlayerPointSample = {
	userId: number,
	prevX: number,
	prevZ: number,
	x: number,
	z: number,
	footY: number,
}

export type LegacyStageOpts = {
	resetSeq: number,
	castId: number,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	floorY: number,
	startServerTime: number,
	speedMult: number?,
	effectiveRange: number?,
}

local TWO_PI = math.pi * 2
local DEFAULT_RING_THICKNESS = 4.5
local DEFAULT_WAVE_HEIGHT = 4.0
local CONE_HALF_MIN = 5
local CONE_HALF_MAX = 180

local KNOWN_SHAPES: { [string]: boolean } = {
	Circle = true,
	Cone = true,
	Rect = true,
	Line = true,
	Donut = true,
	Cross = true,
	Star = true,
	Pizza = true,
	ExpandingJumpRing = true,
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function positiveFinite(value: any): boolean
	return isFiniteNumber(value) and value > 0
end

local function copyGeometry(geo: StageGeometry): StageGeometry
	local mask: { [number]: boolean }? = nil
	if geo.activeMask ~= nil then
		mask = {}
		for index, flag in geo.activeMask do
			mask[index] = flag
		end
	end
	return {
		shape = geo.shape,
		radius = geo.radius,
		innerRadius = geo.innerRadius,
		outerRadius = geo.outerRadius,
		length = geo.length,
		width = geo.width,
		halfAngleDeg = geo.halfAngleDeg,
		angleRad = geo.angleRad,
		rayCount = geo.rayCount,
		sliceCount = geo.sliceCount,
		activeMask = mask,
		ringThickness = geo.ringThickness,
		waveHeight = geo.waveHeight,
		isSafeArea = geo.isSafeArea,
		invertHit = geo.invertHit,
		dangerOriginX = geo.dangerOriginX,
		dangerOriginZ = geo.dangerOriginZ,
		dangerRadius = geo.dangerRadius,
	}
end

local function copyStage(stage: ResolvedStageState): ResolvedStageState
	return {
		resetSeq = stage.resetSeq,
		castId = stage.castId,
		stageId = stage.stageId,
		patternCode = stage.patternCode,
		originRef = stage.originRef,
		defenseTag = stage.defenseTag,
		hitMode = stage.hitMode,
		geometry = copyGeometry(stage.geometry),
		originX = stage.originX,
		originZ = stage.originZ,
		dirX = stage.dirX,
		dirZ = stage.dirZ,
		floorY = stage.floorY,
		startServerTime = stage.startServerTime,
		lockAtServerTime = stage.lockAtServerTime,
		hitStartServerTime = stage.hitStartServerTime,
		hitEndServerTime = stage.hitEndServerTime,
		locked = stage.locked,
		seq = stage.seq,
		tickIntervalSec = stage.tickIntervalSec,
	}
end

local function normalizeDir(dirX: number, dirZ: number): (number, number)
	if not isFiniteNumber(dirX) or not isFiniteNumber(dirZ) then
		return 0, 1
	end
	local lenSq = dirX * dirX + dirZ * dirZ
	if lenSq <= 1e-12 then
		return 0, 1
	end
	local len = math.sqrt(lenSq)
	return dirX / len, dirZ / len
end

local function wrapAngle(angle: number): number
	local wrapped = angle % TWO_PI
	if wrapped < 0 then
		wrapped += TWO_PI
	end
	return wrapped
end

local function facingAngle(dirX: number, dirZ: number): number
	return math.atan2(dirX, dirZ)
end

local function pointAngle(dx: number, dz: number): number
	return math.atan2(dx, dz)
end

local function rotateDir(dirX: number, dirZ: number, angleRad: number): (number, number)
	local c = math.cos(angleRad)
	local s = math.sin(angleRad)
	return dirX * c - dirZ * s, dirX * s + dirZ * c
end

local function alongPerp(
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	px: number,
	pz: number
): (number, number)
	local dx = px - originX
	local dz = pz - originZ
	local along = dx * dirX + dz * dirZ
	local perp = dx * -dirZ + dz * dirX
	return along, perp
end

local function inCenteredArm(along: number, perp: number, length: number, halfWidth: number): boolean
	return along >= -length and along <= length and math.abs(perp) <= halfWidth
end

local function inForwardArm(along: number, perp: number, length: number, halfWidth: number): boolean
	return along >= 0 and along <= length and math.abs(perp) <= halfWidth
end

function BossPatternStageRules.isKnownShape(raw: any): boolean
	return type(raw) == "string" and KNOWN_SHAPES[raw] == true
end

function BossPatternStageRules.validateGeometry(geo: StageGeometry): (boolean, string?)
	if type(geo) ~= "table" or not BossPatternStageRules.isKnownShape(geo.shape) then
		return false, "UnknownShape"
	end
	local shape = geo.shape
	if shape == "Circle" then
		if not positiveFinite(geo.radius) then
			return false, "InvalidDimension"
		end
	elseif shape == "Donut" then
		if not positiveFinite(geo.innerRadius) or not positiveFinite(geo.outerRadius) then
			return false, "InvalidDimension"
		end
		if (geo.innerRadius :: number) >= (geo.outerRadius :: number) then
			return false, "InvalidDonut"
		end
	elseif shape == "Cone" then
		if not positiveFinite(geo.radius) then
			return false, "InvalidDimension"
		end
		local half = geo.halfAngleDeg
		if not isFiniteNumber(half) or (half :: number) <= 0 or (half :: number) > 180 then
			return false, "InvalidCone"
		end
	elseif shape == "Rect" or shape == "Line" or shape == "Cross" then
		if not positiveFinite(geo.length) or not positiveFinite(geo.width) then
			return false, "InvalidDimension"
		end
	elseif shape == "Star" then
		if not positiveFinite(geo.length) or not positiveFinite(geo.width) then
			return false, "InvalidDimension"
		end
		local rays = geo.rayCount
		if
			not isFiniteNumber(rays)
			or (rays :: number) < 3
			or (rays :: number) > 12
			or (rays :: number) ~= math.floor(rays :: number)
		then
			return false, "InvalidStar"
		end
	elseif shape == "Pizza" then
		if not positiveFinite(geo.radius) then
			return false, "InvalidDimension"
		end
		local slices = geo.sliceCount
		if
			not isFiniteNumber(slices)
			or (slices :: number) < 2
			or (slices :: number) > 16
			or (slices :: number) ~= math.floor(slices :: number)
		then
			return false, "InvalidPizza"
		end
	elseif shape == "ExpandingJumpRing" then
		if not positiveFinite(geo.radius) then
			return false, "InvalidDimension"
		end
		if geo.ringThickness ~= nil and not positiveFinite(geo.ringThickness) then
			return false, "InvalidDimension"
		end
		if geo.waveHeight ~= nil and not positiveFinite(geo.waveHeight) then
			return false, "InvalidDimension"
		end
	end
	if geo.angleRad ~= nil and not isFiniteNumber(geo.angleRad) then
		return false, "InvalidDimension"
	end
	if geo.dangerRadius ~= nil and not positiveFinite(geo.dangerRadius) then
		return false, "InvalidDimension"
	end
	if
		(geo.dangerOriginX ~= nil and not isFiniteNumber(geo.dangerOriginX))
		or (geo.dangerOriginZ ~= nil and not isFiniteNumber(geo.dangerOriginZ))
	then
		return false, "InvalidDimension"
	end
	return true, nil
end

local function inferLegacyShape(pattern: any): string?
	local shape = pattern.telegraphShape
	if type(shape) == "string" and shape ~= "" then
		if shape == "Ring" then
			return "Circle"
		end
		return shape
	end
	local code = pattern.patternCode
	if code == "ClawSwipe" or code == "TailSweep" then
		return "Cone"
	end
	if code == "LungingBite" then
		return "Line"
	end
	if code == "AshRoarSlam" then
		return "Circle"
	end
	return nil
end

function BossPatternStageRules.buildLegacyStageFromPattern(
	pattern: any,
	opts: LegacyStageOpts
): (ResolvedStageState?, string?)
	if type(pattern) ~= "table" or type(opts) ~= "table" then
		return nil, "InvalidPattern"
	end
	if
		not isFiniteNumber(opts.originX)
		or not isFiniteNumber(opts.originZ)
		or not isFiniteNumber(opts.dirX)
		or not isFiniteNumber(opts.dirZ)
		or not isFiniteNumber(opts.floorY)
		or not isFiniteNumber(opts.startServerTime)
		or not isFiniteNumber(opts.resetSeq)
		or not isFiniteNumber(opts.castId)
	then
		return nil, "InvalidOpts"
	end

	local shape = inferLegacyShape(pattern)
	if shape == nil or not BossPatternStageRules.isKnownShape(shape) then
		return nil, "UnknownShape"
	end

	local speedMult = 1
	if opts.speedMult ~= nil then
		if not positiveFinite(opts.speedMult) then
			return nil, "InvalidSpeedMult"
		end
		speedMult = opts.speedMult
	end
	local timeScale = 1 / speedMult

	local range = opts.effectiveRange
	if range == nil then
		range = pattern.hitboxRange
	end
	if not positiveFinite(range) then
		range = pattern.maxRange
	end
	if not positiveFinite(range) then
		return nil, "InvalidDimension"
	end

	local geometry: StageGeometry
	if shape == "Cone" then
		local fullAngle = pattern.hitboxWidth
		if not positiveFinite(fullAngle) then
			fullAngle = 110
		end
		local half = math.clamp((fullAngle :: number) * 0.5, CONE_HALF_MIN, CONE_HALF_MAX)
		geometry = {
			shape = "Cone",
			radius = range :: number,
			halfAngleDeg = half,
		}
	elseif shape == "Line" or shape == "Rect" then
		local width = pattern.hitboxWidth
		if not positiveFinite(width) then
			width = 12
		end
		geometry = {
			shape = if shape == "Rect" then "Rect" else "Line",
			length = range :: number,
			width = width :: number,
		}
	else
		geometry = {
			shape = "Circle",
			radius = range :: number,
		}
	end

	local ok, err = BossPatternStageRules.validateGeometry(geometry)
	if not ok then
		return nil, err
	end

	local lockAtSec = pattern.trackStopSec
	if not isFiniteNumber(lockAtSec) then
		lockAtSec = pattern.telegraphSec
	end
	if not isFiniteNumber(lockAtSec) then
		lockAtSec = 0
	end
	local hitStartSec = pattern.hitStartSec
	local hitEndSec = pattern.hitEndSec
	if not isFiniteNumber(hitStartSec) or not isFiniteNumber(hitEndSec) then
		return nil, "InvalidTiming"
	end

	local dirX, dirZ = normalizeDir(opts.dirX, opts.dirZ)
	local startTime = opts.startServerTime
	return {
		resetSeq = opts.resetSeq,
		castId = opts.castId,
		stageId = 1,
		patternCode = if type(pattern.patternCode) == "string" then pattern.patternCode else "",
		originRef = "BossStart",
		defenseTag = "Unblockable",
		hitMode = "Instant",
		geometry = geometry,
		originX = opts.originX,
		originZ = opts.originZ,
		dirX = dirX,
		dirZ = dirZ,
		floorY = opts.floorY,
		startServerTime = startTime,
		lockAtServerTime = startTime + (lockAtSec :: number) * timeScale,
		hitStartServerTime = startTime + (hitStartSec :: number) * timeScale,
		hitEndServerTime = startTime + (hitEndSec :: number) * timeScale,
		locked = false,
		seq = 0,
		tickIntervalSec = nil,
	},
		nil
end

function BossPatternStageRules.updateAimBeforeLock(
	stage: ResolvedStageState,
	nowServerTime: number,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number
): (ResolvedStageState, boolean)
	local nextStage = copyStage(stage)
	if stage.locked then
		return nextStage, false
	end
	if stage.originRef == "BossStart" or stage.originRef == "TargetPos" then
		if isFiniteNumber(originX) and isFiniteNumber(originZ) then
			nextStage.originX = originX
			nextStage.originZ = originZ
		end
	end
	local nextDirX, nextDirZ = normalizeDir(dirX, dirZ)
	nextStage.dirX = nextDirX
	nextStage.dirZ = nextDirZ
	if isFiniteNumber(nowServerTime) and nowServerTime >= stage.lockAtServerTime then
		nextStage.locked = true
		nextStage.seq = stage.seq + 1
		return nextStage, true
	end
	return nextStage, false
end

-- The fox advances after aim lock. Keep contact at the hands relative to its
-- live body, using the locked direction so sidesteps and rear escapes still work.
function BossPatternStageRules.isFoxContactHit(
	stage: ResolvedStageState,
	bossX: number,
	bossZ: number,
	px: number,
	pz: number
): boolean
	if stage.patternCode ~= "N01" and stage.patternCode ~= "P015" then
		return false
	end
	local dx, dz = px - bossX, pz - bossZ
	local forward = dx * stage.dirX + dz * stage.dirZ
	local lateral = dx * stage.dirZ - dz * stage.dirX
	return forward >= 0 and dx * dx + dz * dz <= 7.5 ^ 2 and math.abs(lateral) <= 4
end

function BossPatternStageRules.isPointInGeometry(
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	px: number,
	pz: number,
	geo: StageGeometry
): boolean
	if
		not isFiniteNumber(originX)
		or not isFiniteNumber(originZ)
		or not isFiniteNumber(dirX)
		or not isFiniteNumber(dirZ)
		or not isFiniteNumber(px)
		or not isFiniteNumber(pz)
		or type(geo) ~= "table"
	then
		return false
	end
	local ok = BossPatternStageRules.validateGeometry(geo)
	if not ok then
		return false
	end

	local dx = px - originX
	local dz = pz - originZ
	local distSq = dx * dx + dz * dz
	local shape = geo.shape

	if shape == "Circle" then
		local radius = geo.radius :: number
		local inside = distSq <= radius * radius
		if geo.invertHit == true then
			if inside then
				return false
			end
			if geo.dangerRadius ~= nil and geo.dangerOriginX ~= nil and geo.dangerOriginZ ~= nil then
				local ddx = px - (geo.dangerOriginX :: number)
				local ddz = pz - (geo.dangerOriginZ :: number)
				local reach = (geo.dangerRadius :: number) + 8
				return ddx * ddx + ddz * ddz <= reach * reach
			end
			return true
		end
		return inside
	end

	if shape == "Donut" then
		local inner = geo.innerRadius :: number
		local outer = geo.outerRadius :: number
		return distSq >= inner * inner and distSq <= outer * outer
	end

	if shape == "ExpandingJumpRing" then
		local radius = geo.radius :: number
		local thickness = if positiveFinite(geo.ringThickness)
			then geo.ringThickness :: number
			else DEFAULT_RING_THICKNESS
		local halfT = thickness * 0.5
		local dist = math.sqrt(distSq)
		return dist >= radius - halfT and dist <= radius + halfT
	end

	if shape == "Pizza" then
		local radius = geo.radius :: number
		if distSq > radius * radius then
			return false
		end
		local sliceCount = geo.sliceCount :: number
		local mask = geo.activeMask
		if mask == nil then
			return false
		end
		local ndx, ndz = normalizeDir(dirX, dirZ)
		local rel = wrapAngle(pointAngle(dx, dz) - facingAngle(ndx, ndz) - (geo.angleRad or 0))
		local sliceSpan = TWO_PI / sliceCount
		local idx = math.floor(rel / sliceSpan) + 1
		if idx > sliceCount then
			idx = sliceCount
		end
		if idx < 1 then
			idx = 1
		end
		return mask[idx] == true
	end

	local ndx, ndz = normalizeDir(dirX, dirZ)
	local dirLenSq = dirX * dirX + dirZ * dirZ
	if dirLenSq <= 1e-12 then
		return false
	end

	if shape == "Cone" then
		local radius = geo.radius :: number
		if distSq > radius * radius then
			return false
		end
		if distSq <= 1e-12 then
			return true
		end
		local half = math.clamp(geo.halfAngleDeg :: number, 0, 180)
		if half >= 180 then
			return true
		end
		local forward = dx * ndx + dz * ndz
		local cosine = forward / math.sqrt(distSq)
		return cosine >= math.cos(math.rad(half)) - 1e-6
	end

	local along, perp = alongPerp(originX, originZ, ndx, ndz, px, pz)
	if shape == "Rect" or shape == "Line" then
		return inForwardArm(along, perp, geo.length :: number, (geo.width :: number) * 0.5)
	end

	local angle = geo.angleRad or 0
	local ax, az = rotateDir(ndx, ndz, angle)
	local alongA, perpA = alongPerp(originX, originZ, ax, az, px, pz)
	local halfWidth = (geo.width :: number) * 0.5
	local length = geo.length :: number

	if shape == "Cross" then
		local bx, bz = -az, ax
		local alongB, perpB = alongPerp(originX, originZ, bx, bz, px, pz)
		return inCenteredArm(alongA, perpA, length, halfWidth) or inCenteredArm(alongB, perpB, length, halfWidth)
	end

	if shape == "Star" then
		local rayCount = geo.rayCount :: number
		for i = 0, rayCount - 1 do
			local rayAngle = angle + (TWO_PI * i) / rayCount
			local rx, rz = rotateDir(ndx, ndz, rayAngle)
			local rayAlong, rayPerp = alongPerp(originX, originZ, rx, rz, px, pz)
			if inForwardArm(rayAlong, rayPerp, length, halfWidth) then
				return true
			end
		end
		return false
	end

	return false
end

local function distAt(
	originX: number,
	originZ: number,
	prevX: number,
	prevZ: number,
	x: number,
	z: number,
	t: number
): number
	local px = prevX + (x - prevX) * t
	local pz = prevZ + (z - prevZ) * t
	local dx = px - originX
	local dz = pz - originZ
	return math.sqrt(dx * dx + dz * dz)
end

function BossPatternStageRules.isSweptRingHit(
	originX: number,
	originZ: number,
	floorY: number,
	prevRingR: number,
	nextRingR: number,
	thickness: number,
	waveHeight: number,
	sample: PlayerPointSample
): boolean
	if
		not isFiniteNumber(originX)
		or not isFiniteNumber(originZ)
		or not isFiniteNumber(floorY)
		or not isFiniteNumber(prevRingR)
		or not isFiniteNumber(nextRingR)
		or not isFiniteNumber(thickness)
		or not isFiniteNumber(waveHeight)
		or type(sample) ~= "table"
		or not isFiniteNumber(sample.prevX)
		or not isFiniteNumber(sample.prevZ)
		or not isFiniteNumber(sample.x)
		or not isFiniteNumber(sample.z)
		or not isFiniteNumber(sample.footY)
	then
		return false
	end
	if thickness <= 0 or waveHeight <= 0 then
		return false
	end
	if (sample.footY - floorY) >= waveHeight then
		return false
	end

	local halfT = thickness * 0.5
	local function gap(t: number): number
		local dist = distAt(originX, originZ, sample.prevX, sample.prevZ, sample.x, sample.z, t)
		local ringR = prevRingR + (nextRingR - prevRingR) * t
		return dist - ringR
	end

	local g0 = gap(0)
	local g1 = gap(1)
	if math.abs(g0) <= halfT or math.abs(g1) <= halfT then
		return true
	end

	-- dist(p(t)) is convex and ringR(t) is linear, so gap(t) is convex.
	-- Maximum sits on an endpoint; minimum is at the unique critical point or an endpoint.
	local minGap = math.min(g0, g1)
	local maxGap = math.max(g0, g1)

	local vx = sample.x - sample.prevX
	local vz = sample.z - sample.prevZ
	local speedSq = vx * vx + vz * vz
	if speedSq > 1e-12 then
		local wx = sample.prevX - originX
		local wz = sample.prevZ - originZ
		-- d/dt dist = ((p-origin) · v) / dist; set equal to ring speed for critical gap.
		-- Sample closest approach of the player path to the origin as a robust candidate,
		-- then refine with a few convex probes so opposite-direction motion cannot tunnel.
		local tClosest = math.clamp(-(wx * vx + wz * vz) / speedSq, 0, 1)
		local gClosest = gap(tClosest)
		if gClosest < minGap then
			minGap = gClosest
		end
		if gClosest > maxGap then
			maxGap = gClosest
		end
		for i = 1, 8 do
			local t = i / 9
			local g = gap(t)
			if g < minGap then
				minGap = g
			end
			if g > maxGap then
				maxGap = g
			end
		end
	end

	return minGap <= halfT and maxGap >= -halfT
end

function BossPatternStageRules.buildPacket(
	kind: TelegraphPacketKind,
	stage: ResolvedStageState,
	serverNow: number
): { [string]: any }
	return {
		kind = kind,
		resetSeq = stage.resetSeq,
		castId = stage.castId,
		stageId = stage.stageId,
		patternCode = stage.patternCode,
		originRef = stage.originRef,
		defenseTag = stage.defenseTag,
		hitMode = stage.hitMode,
		geometry = copyGeometry(stage.geometry),
		originX = stage.originX,
		originZ = stage.originZ,
		dirX = stage.dirX,
		dirZ = stage.dirZ,
		floorY = stage.floorY,
		startServerTime = stage.startServerTime,
		lockAtServerTime = stage.lockAtServerTime,
		hitStartServerTime = stage.hitStartServerTime,
		hitEndServerTime = stage.hitEndServerTime,
		locked = stage.locked,
		seq = stage.seq,
		serverNow = serverNow,
	}
end

function BossPatternStageRules.isPacketStale(
	packetResetSeq: number,
	currentResetSeq: number,
	packetSeq: number,
	lastSeq: number?,
	hitEndServerTime: number,
	nowServerTime: number
): boolean
	if not isFiniteNumber(packetResetSeq) or not isFiniteNumber(currentResetSeq) then
		return true
	end
	if packetResetSeq ~= currentResetSeq then
		return true
	end
	if lastSeq ~= nil and isFiniteNumber(packetSeq) and isFiniteNumber(lastSeq) and packetSeq <= lastSeq then
		return true
	end
	if isFiniteNumber(hitEndServerTime) and isFiniteNumber(nowServerTime) and nowServerTime > hitEndServerTime then
		return true
	end
	return false
end

BossPatternStageRules.DEFAULT_RING_THICKNESS = DEFAULT_RING_THICKNESS
BossPatternStageRules.DEFAULT_WAVE_HEIGHT = DEFAULT_WAVE_HEIGHT

return BossPatternStageRules
