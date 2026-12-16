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
}

export type GoldPopupSpec = {
	uid: string,
	x: number,
	y: number,
	z: number,
	amount: number,
	aggregated: boolean,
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

PenWorldRules.MAX_PEN_VISUAL_TIER = 10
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
		popups[i] =
			{ uid = entry.uid, x = entry.x, y = entry.y, z = entry.z, amount = entry.goldPerSec, aggregated = false }
	end
	return popups
end

return PenWorldRules
