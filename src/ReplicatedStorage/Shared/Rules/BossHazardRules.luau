--!strict
-- Deterministic concurrent boss-hazard manager: Instant / Swept / Periodic, 24-cap, safe-area-first.
-- Zero Roblox engine globals.

local loadModule = require :: any
local BossPatternStageRules = if script
	then require((script.Parent :: any).BossPatternStageRules)
	else loadModule("./BossPatternStageRules")

local BossHazardRules = {}

BossHazardRules.MAX_HAZARDS = 24

export type HazardSpec = {
	hazardId: number,
	resetSeq: number,
	castId: number,
	groupId: string?,
	dedupeGroup: string?,
	isSafeArea: boolean?,
	hitMode: BossPatternStageRules.HitMode,
	defenseTag: BossPatternStageRules.DefenseTag,
	geometry: BossPatternStageRules.StageGeometry,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	floorY: number,
	damage: number,
	startTime: number,
	hitStartTime: number,
	expiresAt: number,
	tickIntervalSec: number?,
	ringStartR: number?,
	ringSpeed: number?,
	ringMaxR: number?,
	fired: boolean?,
	lastTickAt: number?,
	lastRingR: number?,
	persistOnCancel: boolean?,
	hitUsers: { [number]: boolean }?,
	angularSpeedRadPerSec: number?,
	sweepDir: number?, -- +1 (CW) or -1 (CCW); defaults to +1
	sweptAngleRad: number?, -- accumulated rotation since hitStartTime (starts at 0)
	innerSafeRadius: number?, -- optional safe inner band near boss body (r <= innerSafeRadius is safe)
	hitCooldownSec: number?, -- per-user repeat hit cooldown for rotating cones (default 0.75)
	lastHitAtByUser: { [number]: number }?,
}

export type HazardWorld = {
	resetSeq: number,
	nextHazardId: number,
	hazards: { HazardSpec },
}

export type HazardHitEvent = {
	userId: number,
	hazardId: number,
	damage: number,
	defenseTag: BossPatternStageRules.DefenseTag,
	dedupeGroup: string?,
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function copyGeometry(geo: BossPatternStageRules.StageGeometry): BossPatternStageRules.StageGeometry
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

local function copyHitUsers(source: { [number]: boolean }?): { [number]: boolean }?
	if source == nil then
		return nil
	end
	local copy: { [number]: boolean } = {}
	for userId, flag in source do
		copy[userId] = flag
	end
	return copy
end

local function copyLastHitAt(source: { [number]: number }?): { [number]: number }?
	if source == nil then
		return nil
	end
	local copy: { [number]: number } = {}
	for userId, at in source do
		copy[userId] = at
	end
	return copy
end

local function positiveFinite(value: any): boolean
	return isFiniteNumber(value) and value > 0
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

local function copyHazard(spec: HazardSpec): HazardSpec
	return {
		hazardId = spec.hazardId,
		resetSeq = spec.resetSeq,
		castId = spec.castId,
		groupId = spec.groupId,
		dedupeGroup = spec.dedupeGroup,
		isSafeArea = spec.isSafeArea,
		hitMode = spec.hitMode,
		defenseTag = spec.defenseTag,
		geometry = copyGeometry(spec.geometry),
		originX = spec.originX,
		originZ = spec.originZ,
		dirX = spec.dirX,
		dirZ = spec.dirZ,
		floorY = spec.floorY,
		damage = spec.damage,
		startTime = spec.startTime,
		hitStartTime = spec.hitStartTime,
		expiresAt = spec.expiresAt,
		tickIntervalSec = spec.tickIntervalSec,
		ringStartR = spec.ringStartR,
		ringSpeed = spec.ringSpeed,
		ringMaxR = spec.ringMaxR,
		fired = spec.fired,
		lastTickAt = spec.lastTickAt,
		lastRingR = spec.lastRingR,
		persistOnCancel = spec.persistOnCancel,
		hitUsers = copyHitUsers(spec.hitUsers),
		angularSpeedRadPerSec = spec.angularSpeedRadPerSec,
		sweepDir = spec.sweepDir,
		sweptAngleRad = spec.sweptAngleRad,
		innerSafeRadius = spec.innerSafeRadius,
		hitCooldownSec = spec.hitCooldownSec,
		lastHitAtByUser = copyLastHitAt(spec.lastHitAtByUser),
	}
end

local function copyWorld(world: HazardWorld): HazardWorld
	local hazards: { HazardSpec } = {}
	for _, hazard in world.hazards do
		table.insert(hazards, copyHazard(hazard))
	end
	return {
		resetSeq = world.resetSeq,
		nextHazardId = world.nextHazardId,
		hazards = hazards,
	}
end

local function isSafeHazard(hazard: HazardSpec): boolean
	return hazard.isSafeArea == true or hazard.geometry.isSafeArea == true
end

function BossHazardRules.createWorld(resetSeq: number): HazardWorld
	local seq = if isFiniteNumber(resetSeq) then resetSeq else 0
	return {
		resetSeq = seq,
		nextHazardId = 1,
		hazards = {},
	}
end

function BossHazardRules.reserveGroup(world: HazardWorld, specs: { HazardSpec }): (boolean, HazardWorld, { number })
	if type(world) ~= "table" or type(specs) ~= "table" then
		return false, world, {}
	end
	if #world.hazards + #specs > BossHazardRules.MAX_HAZARDS then
		return false, world, {}
	end
	for _, spec in specs do
		if type(spec) ~= "table" then
			return false, world, {}
		end
		local ok = BossPatternStageRules.validateGeometry(spec.geometry)
		if not ok then
			return false, world, {}
		end
		if spec.hitMode == "Periodic" then
			local interval = spec.tickIntervalSec
			if not isFiniteNumber(interval) or (interval :: number) <= 0 then
				return false, world, {}
			end
		end
	end

	local nextWorld = copyWorld(world)
	local ordered: { HazardSpec } = {}
	for _, spec in specs do
		if isSafeHazard(spec) then
			table.insert(ordered, spec)
		end
	end
	for _, spec in specs do
		if not isSafeHazard(spec) then
			table.insert(ordered, spec)
		end
	end

	local ids: { number } = {}
	for _, spec in ordered do
		local inserted = copyHazard(spec)
		inserted.hazardId = nextWorld.nextHazardId
		inserted.resetSeq = nextWorld.resetSeq
		nextWorld.nextHazardId += 1
		table.insert(nextWorld.hazards, inserted)
		table.insert(ids, inserted.hazardId)
	end
	return true, nextWorld, ids
end

local function playerInHazard(hazard: HazardSpec, sample: BossPatternStageRules.PlayerPointSample): boolean
	return BossPatternStageRules.isPointInGeometry(
		hazard.originX,
		hazard.originZ,
		hazard.dirX,
		hazard.dirZ,
		sample.x,
		sample.z,
		hazard.geometry
	)
end

local function collectSafeAreas(hazards: { HazardSpec }, now: number): { [string]: { HazardSpec } }
	local byGroup: { [string]: { HazardSpec } } = {}
	for _, hazard in hazards do
		if isSafeHazard(hazard) and now >= hazard.hitStartTime and now <= hazard.expiresAt then
			local groupId = hazard.groupId
			if groupId ~= nil and groupId ~= "" then
				local list = byGroup[groupId]
				if list == nil then
					list = {}
					byGroup[groupId] = list
				end
				table.insert(list, hazard)
			end
		end
	end
	return byGroup
end

local function protectedBySafeArea(
	safeByGroup: { [string]: { HazardSpec } },
	hazard: HazardSpec,
	sample: BossPatternStageRules.PlayerPointSample
): boolean
	if isSafeHazard(hazard) then
		return false
	end
	local groupId = hazard.groupId
	if groupId == nil or groupId == "" then
		return false
	end
	local zones = safeByGroup[groupId]
	if zones == nil then
		return false
	end
	for _, zone in zones do
		if playerInHazard(zone, sample) then
			return true
		end
	end
	return false
end

local function emitHit(events: { HazardHitEvent }, hazard: HazardSpec, userId: number)
	table.insert(events, {
		userId = userId,
		hazardId = hazard.hazardId,
		damage = hazard.damage,
		defenseTag = hazard.defenseTag,
		dedupeGroup = hazard.dedupeGroup,
	})
end

local function dedupeEvents(events: { HazardHitEvent }): { HazardHitEvent }
	local bestByKey: { [string]: HazardHitEvent } = {}
	local passthrough: { HazardHitEvent } = {}
	for _, event in events do
		local group = event.dedupeGroup
		if group == nil or group == "" then
			table.insert(passthrough, event)
		else
			local key = tostring(event.userId) .. ":" .. group
			local current = bestByKey[key]
			if current == nil or event.damage > current.damage then
				bestByKey[key] = event
			end
		end
	end
	local merged: { HazardHitEvent } = {}
	for _, event in passthrough do
		table.insert(merged, event)
	end
	for _, event in bestByKey do
		table.insert(merged, event)
	end
	return merged
end

function BossHazardRules.step(
	world: HazardWorld,
	now: number,
	dt: number,
	players: { BossPatternStageRules.PlayerPointSample }
): (HazardWorld, { HazardHitEvent })
	local nextWorld = copyWorld(world)
	local elapsed = dt
	if not isFiniteNumber(elapsed) or elapsed < 0 then
		elapsed = 0
	end
	if not isFiniteNumber(now) then
		return nextWorld, {}
	end
	local samples = if type(players) == "table" then players else {}
	local safeByGroup = collectSafeAreas(nextWorld.hazards, now)
	local events: { HazardHitEvent } = {}

	for _, hazard in nextWorld.hazards do
		local active = now >= hazard.hitStartTime and now <= hazard.expiresAt
		if active and not isSafeHazard(hazard) then
			if hazard.hitMode == "Instant" then
				if hazard.fired ~= true then
					hazard.fired = true
					for _, sample in samples do
						if not protectedBySafeArea(safeByGroup, hazard, sample) and playerInHazard(hazard, sample) then
							emitHit(events, hazard, sample.userId)
						end
					end
				end
			elseif hazard.hitMode == "Swept" then
				if
					hazard.geometry.shape == "Cone"
					and isFiniteNumber(hazard.angularSpeedRadPerSec)
					and (hazard.angularSpeedRadPerSec :: number) > 0
				then
					local prevAngle = hazard.sweptAngleRad or 0
					local dirSign = if hazard.sweepDir == -1 then -1 else 1
					local deltaAngle = (hazard.angularSpeedRadPerSec :: number) * elapsed * dirSign
					local nextAngle = prevAngle + deltaAngle
					if math.abs(nextAngle) > 2 * math.pi then
						nextAngle = dirSign * 2 * math.pi
					end
					hazard.sweptAngleRad = nextAngle
					hazard.fired = true
					hazard.geometry.angleRad = nil

					local baseDirX, baseDirZ = normalizeDir(hazard.dirX, hazard.dirZ)
					local rotated: { { x: number, z: number } } = {}
					for _, t in { 0, 0.5, 1.0 } do
						local angle = prevAngle + (nextAngle - prevAngle) * t
						local c = math.cos(angle)
						local s = math.sin(angle)
						table.insert(rotated, {
							x = baseDirX * c - baseDirZ * s,
							z = baseDirX * s + baseDirZ * c,
						})
					end

					local lastHitAtByUser = hazard.lastHitAtByUser
					if lastHitAtByUser == nil then
						lastHitAtByUser = {}
						hazard.lastHitAtByUser = lastHitAtByUser
					end
					local innerSafe = hazard.innerSafeRadius
					local cooldown = if positiveFinite(hazard.hitCooldownSec)
						then hazard.hitCooldownSec :: number
						else 0.75
					for _, sample in samples do
						if not protectedBySafeArea(safeByGroup, hazard, sample) then
							local skip = false
							if innerSafe ~= nil and innerSafe > 0 then
								local dx = sample.x - hazard.originX
								local dz = sample.z - hazard.originZ
								if dx * dx + dz * dz <= innerSafe * innerSafe then
									skip = true
								end
							end
							local lastHit = lastHitAtByUser[sample.userId]
							if lastHit ~= nil and (now - lastHit) < cooldown then
								skip = true
							end
							if not skip then
								local hit = false
								for _, dir in rotated do
									if
										BossPatternStageRules.isPointInGeometry(
											hazard.originX,
											hazard.originZ,
											dir.x,
											dir.z,
											sample.x,
											sample.z,
											hazard.geometry
										)
									then
										hit = true
										break
									end
								end
								if hit then
									lastHitAtByUser[sample.userId] = now
									emitHit(events, hazard, sample.userId)
								end
							end
						end
					end
				else
					local prevR = hazard.lastRingR
					if prevR == nil then
						prevR = hazard.ringStartR or hazard.geometry.radius or 0
					end
					local speed = hazard.ringSpeed or 0
					local maxR = hazard.ringMaxR or prevR
					local nextR = math.min(maxR, prevR + speed * elapsed)
					hazard.lastRingR = nextR
					local thickness = hazard.geometry.ringThickness or BossPatternStageRules.DEFAULT_RING_THICKNESS
					local waveHeight = hazard.geometry.waveHeight or BossPatternStageRules.DEFAULT_WAVE_HEIGHT
					local hitUsers = hazard.hitUsers
					if hitUsers == nil then
						hitUsers = {}
						hazard.hitUsers = hitUsers
					end
					for _, sample in samples do
						if hitUsers[sample.userId] ~= true and not protectedBySafeArea(safeByGroup, hazard, sample) then
							if
								BossPatternStageRules.isSweptRingHit(
									hazard.originX,
									hazard.originZ,
									hazard.floorY,
									prevR,
									nextR,
									thickness,
									waveHeight,
									sample
								)
							then
								hitUsers[sample.userId] = true
								emitHit(events, hazard, sample.userId)
							end
						end
					end
					hazard.fired = true
				end
			elseif hazard.hitMode == "Periodic" then
				local interval = hazard.tickIntervalSec
				if isFiniteNumber(interval) and (interval :: number) > 0 then
					local due = hazard.lastTickAt == nil
						or (now - (hazard.lastTickAt :: number)) >= (interval :: number)
					if due then
						hazard.lastTickAt = now
						hazard.fired = true
						for _, sample in samples do
							if
								not protectedBySafeArea(safeByGroup, hazard, sample) and playerInHazard(hazard, sample)
							then
								emitHit(events, hazard, sample.userId)
							end
						end
					end
				end
			end
		end
	end

	local kept: { HazardSpec } = {}
	for _, hazard in nextWorld.hazards do
		local expired = now > hazard.expiresAt
		if hazard.hitMode == "Instant" and hazard.fired == true and now >= hazard.expiresAt then
			expired = true
		end
		if not expired then
			table.insert(kept, hazard)
		end
	end
	nextWorld.hazards = kept
	return nextWorld, dedupeEvents(events)
end

function BossHazardRules.cancelUnfired(world: HazardWorld, castId: number?): HazardWorld
	local nextWorld = copyWorld(world)
	local kept: { HazardSpec } = {}
	for _, hazard in nextWorld.hazards do
		local matches = castId == nil or hazard.castId == castId
		if not matches or hazard.persistOnCancel == true then
			table.insert(kept, hazard)
		end
	end
	nextWorld.hazards = kept
	return nextWorld
end

function BossHazardRules.resetForEncounter(world: HazardWorld, newResetSeq: number): HazardWorld
	local seq = if isFiniteNumber(newResetSeq) then newResetSeq else world.resetSeq
	return {
		resetSeq = seq,
		nextHazardId = 1,
		hazards = {},
	}
end

return BossHazardRules
