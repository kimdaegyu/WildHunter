--!strict

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")

local PenWorldRules = {}

export type Vec2 = {
	x: number,
	z: number,
}

export type RoamBounds = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

export type PenTierVisual = {
	tier: number,
	prefabName: string,
}

export type PenFenceGateStyle = "OpenTop" | "TallArch"

export type PenFenceTierSpec = {
	tier: number,
	prefabName: string,
	wallHeight: number,
	gateStyle: PenFenceGateStyle,
	gateClearanceY: number?,
	hasTorches: boolean,
	hasNeonTrim: boolean,
	hasElectricFence: boolean,
	hasSearchlights: boolean,
	hasRuneCrystals: boolean,
	hasHologramBarrier: boolean,
	hasCitadelGoldTrim: boolean,
}

export type WanderConfig = {
	walkSpeedMin: number,
	walkSpeedMax: number,
	idleSecMin: number,
	idleSecMax: number,
	minStepDist: number,
	arrivalRadius: number,
	bobAmplitude: number,
	bobFrequency: number,
	turnRateRad: number,
	maxDt: number,
}

export type WanderAgent = {
	uid: string,
	x: number,
	z: number,
	yaw: number,
	state: "Idle" | "Walk",
	targetX: number,
	targetZ: number,
	speed: number,
	waitRemaining: number,
	walkPhase: number,
	bobY: number,
}

export type GoldEarner = {
	uid: string,
	x: number,
	y: number,
	z: number,
	goldPerSec: number,
	gradeId: number?,
}

export type FencePoofNode = {
	x: number,
	y: number,
	z: number,
	diameter: number,
	delaySec: number,
	toneIndex: number,
}

export type FencePoofPlan = {
	nodes: { FencePoofNode },
	emitterOrigins: { { x: number, y: number, z: number } },
	shockwaveDiameter: number,
}

export type GoldPopupSpec = {
	uid: string,
	x: number,
	y: number,
	z: number,
	amount: number,
	aggregated: boolean,
	gradeId: number?,
}

local DEFAULT_WANDER: WanderConfig = {
	walkSpeedMin = 4.2,
	walkSpeedMax = 6.8,
	idleSecMin = 1.2,
	idleSecMax = 3.0,
	minStepDist = 4.0,
	arrivalRadius = 0.5,
	bobAmplitude = 0.35,
	bobFrequency = 9.0,
	turnRateRad = 7.5,
	maxDt = 0.25,
}
local BOSS_WANDER: WanderConfig = {
	walkSpeedMin = 3.2,
	walkSpeedMax = 5.0,
	idleSecMin = 1.8,
	idleSecMax = 4.0,
	minStepDist = 6.0,
	arrivalRadius = 1.0,
	bobAmplitude = 0,
	bobFrequency = 9.0,
	turnRateRad = 4.2,
	maxDt = 0.25,
}
local MAX_ROLL = 1 - 2 ^ -53

PenWorldRules.MAX_PEN_VISUAL_TIER = 15
PenWorldRules.MAX_AUTHORED_VISUAL_TIER = 15
PenWorldRules.MAX_DUMMY_VISUAL_TIER = 30
PenWorldRules.GATE_MIN_CLEARANCE_STUDS = 20

local FENCE_TIER_SPECS: { PenFenceTierSpec } = {
	{
		tier = 1,
		prefabName = "PenFence_Lv1",
		wallHeight = 6.5,
		gateStyle = "OpenTop",
		gateClearanceY = nil,
		hasTorches = false,
		hasNeonTrim = false,
		hasElectricFence = false,
		hasSearchlights = false,
		hasRuneCrystals = false,
		hasHologramBarrier = false,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 2,
		prefabName = "PenFence_Lv2",
		wallHeight = 7.5,
		gateStyle = "OpenTop",
		gateClearanceY = nil,
		hasTorches = false,
		hasNeonTrim = false,
		hasElectricFence = false,
		hasSearchlights = false,
		hasRuneCrystals = false,
		hasHologramBarrier = false,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 3,
		prefabName = "PenFence_Lv3",
		wallHeight = 8.5,
		gateStyle = "OpenTop",
		gateClearanceY = nil,
		hasTorches = true,
		hasNeonTrim = false,
		hasElectricFence = false,
		hasSearchlights = false,
		hasRuneCrystals = false,
		hasHologramBarrier = false,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 4,
		prefabName = "PenFence_Lv4",
		wallHeight = 9.5,
		gateStyle = "OpenTop",
		gateClearanceY = nil,
		hasTorches = false,
		hasNeonTrim = false,
		hasElectricFence = false,
		hasSearchlights = false,
		hasRuneCrystals = false,
		hasHologramBarrier = false,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 5,
		prefabName = "PenFence_Lv5",
		wallHeight = 10.0,
		gateStyle = "TallArch",
		gateClearanceY = 20.0,
		hasTorches = false,
		hasNeonTrim = true,
		hasElectricFence = false,
		hasSearchlights = false,
		hasRuneCrystals = false,
		hasHologramBarrier = false,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 6,
		prefabName = "PenFence_Lv6",
		wallHeight = 10.5,
		gateStyle = "OpenTop",
		gateClearanceY = nil,
		hasTorches = false,
		hasNeonTrim = false,
		hasElectricFence = true,
		hasSearchlights = false,
		hasRuneCrystals = false,
		hasHologramBarrier = false,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 7,
		prefabName = "PenFence_Lv7",
		wallHeight = 11.5,
		gateStyle = "OpenTop",
		gateClearanceY = nil,
		hasTorches = false,
		hasNeonTrim = false,
		hasElectricFence = true,
		hasSearchlights = true,
		hasRuneCrystals = false,
		hasHologramBarrier = false,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 8,
		prefabName = "PenFence_Lv8",
		wallHeight = 11.5,
		gateStyle = "TallArch",
		gateClearanceY = 20.0,
		hasTorches = false,
		hasNeonTrim = false,
		hasElectricFence = false,
		hasSearchlights = false,
		hasRuneCrystals = true,
		hasHologramBarrier = false,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 9,
		prefabName = "PenFence_Lv9",
		wallHeight = 12.5,
		gateStyle = "OpenTop",
		gateClearanceY = nil,
		hasTorches = false,
		hasNeonTrim = false,
		hasElectricFence = false,
		hasSearchlights = false,
		hasRuneCrystals = false,
		hasHologramBarrier = true,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 10,
		prefabName = "PenFence_Lv10",
		wallHeight = 13.5,
		gateStyle = "TallArch",
		gateClearanceY = 20.0,
		hasTorches = false,
		hasNeonTrim = false,
		hasElectricFence = false,
		hasSearchlights = true,
		hasRuneCrystals = true,
		hasHologramBarrier = true,
		hasCitadelGoldTrim = true,
	},
	{
		tier = 11,
		prefabName = "PenFence_Lv11",
		wallHeight = 14.0,
		gateStyle = "TallArch",
		gateClearanceY = 20.0,
		hasTorches = true,
		hasNeonTrim = false,
		hasElectricFence = false,
		hasSearchlights = false,
		hasRuneCrystals = true,
		hasHologramBarrier = false,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 12,
		prefabName = "PenFence_Lv12",
		wallHeight = 14.5,
		gateStyle = "TallArch",
		gateClearanceY = 20.0,
		hasTorches = true,
		hasNeonTrim = true,
		hasElectricFence = false,
		hasSearchlights = false,
		hasRuneCrystals = true,
		hasHologramBarrier = false,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 13,
		prefabName = "PenFence_Lv13",
		wallHeight = 15.0,
		gateStyle = "TallArch",
		gateClearanceY = 20.0,
		hasTorches = false,
		hasNeonTrim = true,
		hasElectricFence = false,
		hasSearchlights = true,
		hasRuneCrystals = true,
		hasHologramBarrier = false,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 14,
		prefabName = "PenFence_Lv14",
		wallHeight = 15.5,
		gateStyle = "TallArch",
		gateClearanceY = 20.0,
		hasTorches = false,
		hasNeonTrim = true,
		hasElectricFence = true,
		hasSearchlights = true,
		hasRuneCrystals = true,
		hasHologramBarrier = true,
		hasCitadelGoldTrim = false,
	},
	{
		tier = 15,
		prefabName = "PenFence_Lv15",
		wallHeight = 16.0,
		gateStyle = "TallArch",
		gateClearanceY = 20.0,
		hasTorches = false,
		hasNeonTrim = true,
		hasElectricFence = false,
		hasSearchlights = true,
		hasRuneCrystals = true,
		hasHologramBarrier = true,
		hasCitadelGoldTrim = true,
	},
}

local function finiteOr(value: number?, fallback: number): number
	if value ~= nil and BigNumberRules.isFinite(value) then
		return value
	end
	return fallback
end

local function rollRange(lo: number, hi: number, rng: () -> number): number
	local value = rng()
	local unit = if value == value then math.clamp(value, 0, MAX_ROLL) else 0
	return lo * (1 - unit) + hi * unit
end

local function shrinkAxis(a: number, b: number, margin: number): (number, number)
	local lo = math.min(a, b) + margin
	local hi = math.max(a, b) - margin
	if lo > hi then
		local middle = a * 0.5 + b * 0.5
		return middle, middle
	end
	return lo, hi
end

local function clampPosition(x: number, z: number, bounds: RoamBounds): (number, number)
	return math.clamp(if x == x then x else 0, bounds.minX, bounds.maxX),
		math.clamp(if z == z then z else 0, bounds.minZ, bounds.maxZ)
end

function PenWorldRules.defaultWanderConfig(): WanderConfig
	return table.clone(DEFAULT_WANDER)
end

function PenWorldRules.bossWanderConfig(): WanderConfig
	return table.clone(BOSS_WANDER)
end

function PenWorldRules.formatRemainingTime(remainingSec: number): string
	if
		type(remainingSec) ~= "number"
		or remainingSec ~= remainingSec
		or remainingSec <= 0
		or remainingSec >= math.huge
	then
		return ""
	end
	local total = math.ceil(remainingSec)
	if total ~= total or total <= 0 or total >= math.huge then
		return ""
	end
	if total >= 3600 then
		local hours = math.floor(total / 3600)
		local minutes = math.floor((total % 3600) / 60)
		local seconds = total % 60
		return string.format("%d:%02d:%02d", hours, minutes, seconds)
	end
	if total >= 60 then
		local minutes = math.floor(total / 60)
		local seconds = total % 60
		return string.format("%d:%02d", minutes, seconds)
	end
	return string.format("%ds", total)
end

function PenWorldRules.computeCageRemainingSeconds(
	readyAt: number?,
	now: number?,
	syncedAt: number?,
	remainingAtSync: number?
): number
	if
		BigNumberRules.isFinite(syncedAt)
		and BigNumberRules.isFinite(remainingAtSync)
		and BigNumberRules.isFinite(now)
		and (remainingAtSync :: number) >= 0
	then
		local elapsed = math.max(0, (now :: number) - (syncedAt :: number))
		return math.max(0, (remainingAtSync :: number) - elapsed)
	end
	if BigNumberRules.isFinite(readyAt) and BigNumberRules.isFinite(now) then
		return math.max(0, (readyAt :: number) - (now :: number))
	end
	return 0
end

function PenWorldRules.computeCageProgress(totalDurationSec: number?, remainingSec: number?): number
	if not BigNumberRules.isFinite(totalDurationSec) or (totalDurationSec :: number) <= 0 then
		if BigNumberRules.isFinite(remainingSec) and (remainingSec :: number) <= 0 then
			return 1
		end
		return 0
	end
	local finiteRemaining = if BigNumberRules.isFinite(remainingSec) then remainingSec :: number else 0
	local progress = 1 - (math.max(0, finiteRemaining) / (totalDurationSec :: number))
	return math.clamp(progress, 0, 1)
end

function PenWorldRules.resolvePenTier(penLevel: number, explicitPrefabName: string?): PenTierVisual
	local level = math.clamp(math.floor(finiteOr(penLevel, 1)), 1, PenWorldRules.MAX_PEN_VISUAL_TIER)
	local tier = level
	if type(explicitPrefabName) == "string" then
		local trimmed = string.match(explicitPrefabName, "^%s*(.-)%s*$")
		if trimmed ~= nil and trimmed ~= "" then
			local suffix = string.match(trimmed, "_Lv(%d+)$")
			local explicitTier = if suffix ~= nil then tonumber(suffix) else nil
			return {
				tier = if explicitTier ~= nil
					then math.clamp(explicitTier, 1, PenWorldRules.MAX_PEN_VISUAL_TIER)
					else tier,
				prefabName = trimmed,
			}
		end
	end
	return { tier = tier, prefabName = "PenFence_Lv" .. tostring(tier) }
end

local function requestedPrefabName(prefix: string, level: number, prefabName: string?, dummy: boolean): (number, string)
	local visualLevel = math.max(1, math.floor(finiteOr(level, 1)))
	local maxTier = if dummy then PenWorldRules.MAX_DUMMY_VISUAL_TIER else PenWorldRules.MAX_AUTHORED_VISUAL_TIER
	local tier = math.clamp(visualLevel, 1, maxTier)
	if type(prefabName) == "string" then
		local trimmed = string.match(prefabName, "^%s*(.-)%s*$")
		if trimmed ~= nil and trimmed ~= "" then
			local suffix = string.match(trimmed, "_Lv(%d+)$")
			local explicitTier = if suffix ~= nil then tonumber(suffix) else nil
			if explicitTier ~= nil then
				tier = math.clamp(math.floor(explicitTier), 1, maxTier)
			end
			return tier, trimmed
		end
	end
	return tier, prefix .. tostring(tier)
end

local function resolveTierWithFallback(
	prefix: string,
	level: number,
	prefabName: string?,
	availablePrefabs: { [string]: boolean }?,
	dummy: boolean
): string
	local tier, requested = requestedPrefabName(prefix, level, prefabName, dummy)
	if type(availablePrefabs) ~= "table" then
		return requested
	end
	if availablePrefabs[requested] == true then
		return requested
	end
	local maxTier = if dummy then PenWorldRules.MAX_DUMMY_VISUAL_TIER else PenWorldRules.MAX_AUTHORED_VISUAL_TIER
	for fallbackTier = math.min(tier, maxTier), 1, -1 do
		local candidate = prefix .. tostring(fallbackTier)
		if availablePrefabs[candidate] == true then
			return candidate
		end
	end
	return prefix .. "1"
end

function PenWorldRules.resolvePenTierWithFallback(
	level: number,
	prefabName: string?,
	availablePrefabs: { [string]: boolean }?
): string
	return resolveTierWithFallback("PenFence_Lv", level, prefabName, availablePrefabs, false)
end

function PenWorldRules.resolveDummyTierWithFallback(
	level: number,
	prefabName: string?,
	availablePrefabs: { [string]: boolean }?
): string
	return resolveTierWithFallback("Dummy_Lv", level, prefabName, availablePrefabs, true)
end

function PenWorldRules.getPenFenceTierSpec(tier: number): PenFenceTierSpec
	local index = math.clamp(math.floor(finiteOr(tier, 1)), 1, PenWorldRules.MAX_PEN_VISUAL_TIER)
	return table.clone(FENCE_TIER_SPECS[index])
end

function PenWorldRules.computeRoamBounds(boundsMin: Vec2, boundsMax: Vec2, wallMargin: number?): RoamBounds
	local margin = math.max(0, finiteOr(wallMargin, 3.5))
	local minX, maxX = shrinkAxis(finiteOr(boundsMin.x, 0), finiteOr(boundsMax.x, 0), margin)
	local minZ, maxZ = shrinkAxis(finiteOr(boundsMin.z, 0), finiteOr(boundsMax.z, 0), margin)
	return { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ }
end

function PenWorldRules.computeAgentRoamBounds(
	boundsMin: Vec2,
	boundsMax: Vec2,
	bodyRadius: number?,
	wallClearance: number?
): RoamBounds
	local radius = math.max(0, finiteOr(bodyRadius, 1.5))
	local clearance = math.max(0, finiteOr(wallClearance, 2.0))
	local margin = radius + clearance
	local minX, maxX = shrinkAxis(finiteOr(boundsMin.x, 0), finiteOr(boundsMax.x, 0), margin)
	local minZ, maxZ = shrinkAxis(finiteOr(boundsMin.z, 0), finiteOr(boundsMax.z, 0), margin)
	return { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ }
end

function PenWorldRules.clampToBounds(pos: Vec2, bounds: RoamBounds): Vec2
	local x, z = clampPosition(pos.x, pos.z, bounds)
	return { x = x, z = z }
end

function PenWorldRules.limitClamp(x: number, z: number, bounds: RoamBounds, maxStep: number): (number, number)
	local sx = if BigNumberRules.isFinite(x) then x else 0
	local sz = if BigNumberRules.isFinite(z) then z else 0
	local tx, tz = clampPosition(sx, sz, bounds)
	local budget = if BigNumberRules.isFinite(maxStep) and maxStep > 0 then maxStep else 0
	local dx, dz = tx - sx, tz - sz
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist <= budget or dist <= 1e-8 then
		return tx, tz
	end
	local scale = budget / dist
	return sx + dx * scale, sz + dz * scale
end

function PenWorldRules.createWanderAgent(
	uid: string,
	startPos: Vec2,
	rng: () -> number,
	config: WanderConfig?
): WanderAgent
	local cfg = config or DEFAULT_WANDER
	local x, z = finiteOr(startPos.x, 0), finiteOr(startPos.z, 0)
	return {
		uid = uid,
		x = x,
		z = z,
		yaw = 0,
		state = "Idle",
		targetX = x,
		targetZ = z,
		speed = 0,
		waitRemaining = rollRange(cfg.idleSecMin, cfg.idleSecMax, rng),
		walkPhase = 0,
		bobY = 0,
	}
end

local function distance(dx: number, dz: number): number
	return math.sqrt(dx * dx + dz * dz)
end

local function chooseTarget(
	x: number,
	z: number,
	bounds: RoamBounds,
	minStepDist: number,
	rng: () -> number
): (number, number)
	local farthestX = math.max(x - bounds.minX, bounds.maxX - x)
	local farthestZ = math.max(z - bounds.minZ, bounds.maxZ - z)
	local attempts = if distance(farthestX, farthestZ) >= minStepDist then 4 else 1
	local bestX, bestZ, bestDist = x, z, -1
	for _ = 1, attempts do
		local targetX = rollRange(bounds.minX, bounds.maxX, rng)
		local targetZ = rollRange(bounds.minZ, bounds.maxZ, rng)
		local dist = distance(targetX - x, targetZ - z)
		if dist >= minStepDist then
			return targetX, targetZ
		end
		if dist > bestDist then
			bestX, bestZ, bestDist = targetX, targetZ, dist
		end
	end
	return bestX, bestZ
end

function PenWorldRules.stepWanderAgent(
	agent: WanderAgent,
	bounds: RoamBounds,
	dt: number,
	rng: () -> number,
	config: WanderConfig?
): WanderAgent
	local nextAgent = table.clone(agent)
	nextAgent.x, nextAgent.z = clampPosition(agent.x, agent.z, bounds)
	nextAgent.targetX, nextAgent.targetZ = clampPosition(agent.targetX, agent.targetZ, bounds)
	if not BigNumberRules.isFinite(dt) or dt <= 0 then
		return nextAgent
	end
	local cfg = config or DEFAULT_WANDER
	dt = math.min(dt, cfg.maxDt)

	if nextAgent.state == "Idle" then
		nextAgent.waitRemaining = math.max(0, nextAgent.waitRemaining - dt)
		nextAgent.bobY = 0
		if nextAgent.waitRemaining == 0 then
			nextAgent.targetX, nextAgent.targetZ = chooseTarget(nextAgent.x, nextAgent.z, bounds, cfg.minStepDist, rng)
			nextAgent.speed = rollRange(cfg.walkSpeedMin, cfg.walkSpeedMax, rng)
			nextAgent.state = "Walk"
		end
		return nextAgent
	end

	local dx, dz = nextAgent.targetX - nextAgent.x, nextAgent.targetZ - nextAgent.z
	local remaining = distance(dx, dz)
	nextAgent.walkPhase += dt * cfg.bobFrequency
	if remaining > cfg.arrivalRadius then
		local travel = math.min(remaining, nextAgent.speed * dt)
		local ratio = travel / remaining
		nextAgent.x, nextAgent.z = clampPosition(nextAgent.x + dx * ratio, nextAgent.z + dz * ratio, bounds)
		local desiredYaw = math.atan2(-dx, -dz)
		local turn = (desiredYaw - nextAgent.yaw + math.pi) % (2 * math.pi) - math.pi
		local maxTurn = cfg.turnRateRad * dt
		nextAgent.yaw += math.clamp(turn, -maxTurn, maxTurn)
		remaining -= travel
	end
	if remaining <= cfg.arrivalRadius then
		nextAgent.state = "Idle"
		nextAgent.waitRemaining = rollRange(cfg.idleSecMin, cfg.idleSecMax, rng)
		nextAgent.bobY = 0
	else
		nextAgent.bobY = math.abs(math.sin(nextAgent.walkPhase)) * cfg.bobAmplitude
	end
	return nextAgent
end

function PenWorldRules.selectGoldPopups(
	earners: { GoldEarner },
	reducedVfx: boolean,
	maxPopups: number?
): { GoldPopupSpec }
	local valid: { GoldEarner } = {}
	for _, entry in earners do
		if
			BigNumberRules.isFinite(entry.goldPerSec)
			and entry.goldPerSec > 0
			and BigNumberRules.isFinite(entry.x)
			and BigNumberRules.isFinite(entry.y)
			and BigNumberRules.isFinite(entry.z)
		then
			table.insert(valid, entry)
		end
	end

	local count = #valid
	if count == 0 then
		return {}
	end
	if reducedVfx then
		local x, y, z, amount = 0, 0, 0, 0
		for _, entry in valid do
			x += entry.x / count
			y += entry.y / count
			z += entry.z / count
			amount = BigNumberRules.add(amount, entry.goldPerSec)
		end
		return {
			{ uid = "pen-aggregate", x = x, y = y, z = z, amount = amount, aggregated = true },
		}
	end

	local cap = math.max(1, math.floor(finiteOr(maxPopups, 24)))
	if count > cap then
		table.sort(valid, function(a, b)
			if a.goldPerSec == b.goldPerSec then
				return a.uid < b.uid
			end
			return a.goldPerSec > b.goldPerSec
		end)
	end
	local popups: { GoldPopupSpec } = {}
	for i = 1, math.min(count, cap) do
		local entry = valid[i]
		popups[i] = {
			uid = entry.uid,
			x = entry.x,
			y = entry.y,
			z = entry.z,
			amount = entry.goldPerSec,
			aggregated = false,
			gradeId = entry.gradeId,
		}
	end
	return popups
end

function PenWorldRules.shouldStripPenBossPart(partName: string?, breakPartId: string?): boolean
	if breakPartId == "Tail" then
		return true
	end
	if type(partName) ~= "string" then
		return false
	end
	local lower = string.lower(string.match(partName, "^%s*(.-)%s*$") or "")
	if lower == "tail" or lower == "part_tail" or string.sub(lower, 1, 5) == "tail_" then
		return true
	end
	return false
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

-- Only a real upgrade hides the incoming dummy model. Initial save load (Lv.1 -> Lv.N) and vacate
-- resets swap the model without raising DummyUpgradeSeq, so they must stay visible.
function PenWorldRules.shouldConcealDummyVisual(upgradePending: boolean, nextSeq: number?, lastSeq: number): boolean
	if upgradePending == true then
		return true
	end
	if isFiniteNumber(nextSeq) and isFiniteNumber(lastSeq) then
		return (nextSeq :: number) > lastSeq
	end
	return false
end

function PenWorldRules.isRecentHatch(hatchedAt: number?, now: number, windowSec: number?): boolean
	if
		type(hatchedAt) ~= "number"
		or not BigNumberRules.isFinite(hatchedAt)
		or hatchedAt <= 0
		or type(now) ~= "number"
		or not BigNumberRules.isFinite(now)
	then
		return false
	end
	local window = if type(windowSec) == "number"
			and BigNumberRules.isFinite(windowSec)
			and windowSec > 0
		then windowSec
		else 4.0
	local age = now - hatchedAt
	return age >= -1.0 and age <= window
end

local function appendFencePoofNode(nodes: { FencePoofNode }, x: number, y: number, z: number, reduced: boolean)
	local index = #nodes
	local diameter = if reduced then 26 + (index % 6) * 2 else 22 + (index % 7) * 2
	table.insert(nodes, {
		x = x,
		y = y,
		z = z,
		diameter = diameter,
		delaySec = (index % 8) * 0.02,
		toneIndex = (index % 3) + 1,
	})
end

local function addFencePoofEmitter(origins: { { x: number, y: number, z: number } }, x: number, y: number, z: number)
	table.insert(origins, { x = x, y = y, z = z })
end

function PenWorldRules.buildFencePoofPlan(
	halfX: number,
	halfZ: number,
	wallHeight: number,
	reducedVfx: boolean
): FencePoofPlan
	local hx = math.clamp(finiteOr(halfX, 25), 8, 200)
	local hz = math.clamp(finiteOr(halfZ, 50), 8, 200)
	local wh = math.clamp(finiteOr(wallHeight, 12), 4, 40)
	local reduced = reducedVfx == true
	local nodes: { FencePoofNode } = {}
	local emitterOrigins: { { x: number, y: number, z: number } } = {}

	local function addPerimeter(y: number, zSteps: number, xSteps: number)
		for step = 1, zSteps do
			local z = -hz + (2 * hz) * (step / (zSteps + 1))
			appendFencePoofNode(nodes, -hx, y, z, reduced)
			appendFencePoofNode(nodes, hx, y, z, reduced)
		end
		for step = 1, xSteps do
			local x = -hx + (2 * hx) * (step / (xSteps + 1))
			appendFencePoofNode(nodes, x, y, -hz, reduced)
			appendFencePoofNode(nodes, x, y, hz, reduced)
		end
		appendFencePoofNode(nodes, -hx, y, -hz, reduced)
		appendFencePoofNode(nodes, hx, y, -hz, reduced)
		appendFencePoofNode(nodes, -hx, y, hz, reduced)
		appendFencePoofNode(nodes, hx, y, hz, reduced)
	end

	local function addMids(y: number)
		appendFencePoofNode(nodes, -hx, y, 0, reduced)
		appendFencePoofNode(nodes, hx, y, 0, reduced)
		appendFencePoofNode(nodes, 0, y, -hz, reduced)
		appendFencePoofNode(nodes, 0, y, hz, reduced)
	end

	local function addInterior(y: number)
		appendFencePoofNode(nodes, 0, y, hz * 0.45, reduced)
		appendFencePoofNode(nodes, 0, y, -hz * 0.45, reduced)
		appendFencePoofNode(nodes, hx * 0.35, y, 0, reduced)
		appendFencePoofNode(nodes, -hx * 0.35, y, 0, reduced)
	end

	if reduced then
		addPerimeter(wh * 0.22, 0, 0)
		addMids(wh * 0.22)
		addPerimeter(wh * 1.05, 0, 0)
		addMids(wh * 1.2)
		addInterior(wh * 0.65)
		addFencePoofEmitter(emitterOrigins, -hx, wh * 0.35, -hz)
		addFencePoofEmitter(emitterOrigins, hx, wh * 0.35, -hz)
		addFencePoofEmitter(emitterOrigins, -hx, wh * 0.35, hz)
		addFencePoofEmitter(emitterOrigins, hx, wh * 0.35, hz)
		addFencePoofEmitter(emitterOrigins, -hx, wh * 0.8, 0)
		addFencePoofEmitter(emitterOrigins, hx, wh * 0.8, 0)
		addFencePoofEmitter(emitterOrigins, 0, wh * 0.8, -hz)
		addFencePoofEmitter(emitterOrigins, 0, wh * 0.5, 0)
	else
		addPerimeter(wh * 0.22, 6, 4)
		addPerimeter(wh * 0.45, 6, 4)
		addPerimeter(wh * 0.95, 0, 0)
		addMids(wh * 1.2)
		addInterior(wh * 0.65)
		addFencePoofEmitter(emitterOrigins, -hx, wh * 0.3, -hz)
		addFencePoofEmitter(emitterOrigins, hx, wh * 0.3, -hz)
		addFencePoofEmitter(emitterOrigins, -hx, wh * 0.3, hz)
		addFencePoofEmitter(emitterOrigins, hx, wh * 0.3, hz)
		addFencePoofEmitter(emitterOrigins, -hx, wh * 0.55, 0)
		addFencePoofEmitter(emitterOrigins, hx, wh * 0.55, 0)
		addFencePoofEmitter(emitterOrigins, 0, wh * 0.55, -hz)
		addFencePoofEmitter(emitterOrigins, 0, wh * 0.55, hz)
		addFencePoofEmitter(emitterOrigins, 0, wh * 0.9, 0)
		addFencePoofEmitter(emitterOrigins, -hx * 0.35, wh * 0.7, 0)
		addFencePoofEmitter(emitterOrigins, hx * 0.35, wh * 0.7, 0)
		addFencePoofEmitter(emitterOrigins, 0, wh * 1.05, 0)
	end

	return {
		nodes = nodes,
		emitterOrigins = emitterOrigins,
		shockwaveDiameter = math.max(hx, hz) * 2.4,
	}
end

return PenWorldRules
