--!strict
-- Training-dummy auto-attack zone. Transitions return new state and do not mutate caller tables.

local DummyAutoTrainRules = {}

DummyAutoTrainRules.DEFAULT_ATTACK_ANIM_SPEED_MULT = 2

export type Vec3 = { x: number, y: number, z: number }
export type Vec2 = { x: number, z: number }

export type DummyAutoConfig = {
	autoRadiusStuds: number,
	exitOffsetRightStuds: number,
	attackIntervalSec: number, -- legacy / fallback mastery tick interval
	reentryCooldownSec: number,
	orbitSpeedDegPerSec: number?, -- default 45 (clockwise when viewed from +Y)
	orbitRadiusStuds: number?, -- default 4.5 (clamped <= autoRadiusStuds - 0.5)
	masteryTickSec: number?, -- default 1.0 when attackIntervalSec is also unusable
	lockPositionWhileTraining: boolean?,
}

export type DummyAutoState = {
	isTraining: boolean,
	attackTimerSec: number,
	cooldownUntilSec: number,
	hitsTriggered: number,
	orbitAngleRad: number,
}

export type StepResult = {
	state: DummyAutoState,
	entered: boolean,
	hitCount: number,
}

export type ExitResult = {
	state: DummyAutoState,
	exited: boolean,
	exitPosition: Vec3?,
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finiteOrZero(value: any): number
	if isFiniteNumber(value) then
		return value
	end
	return 0
end

local function nonNegativeFinite(value: any): number
	local numberValue = finiteOrZero(value)
	if numberValue < 0 then
		return 0
	end
	return numberValue
end

local function clampDt(dt: any): number
	if not isFiniteNumber(dt) or dt < 0 then
		return 0
	end
	return dt
end

local function cloneState(state: DummyAutoState): DummyAutoState
	return {
		isTraining = state.isTraining == true,
		attackTimerSec = nonNegativeFinite(state.attackTimerSec),
		cooldownUntilSec = finiteOrZero(state.cooldownUntilSec),
		hitsTriggered = nonNegativeFinite(state.hitsTriggered),
		orbitAngleRad = finiteOrZero(state.orbitAngleRad),
	}
end

function DummyAutoTrainRules.defaultConfig(): DummyAutoConfig
	return {
		autoRadiusStuds = 5,
		exitOffsetRightStuds = 5,
		attackIntervalSec = 0.85,
		reentryCooldownSec = 1.0,
		orbitSpeedDegPerSec = 45,
		orbitRadiusStuds = 4.5,
	}
end

function DummyAutoTrainRules.createState(): DummyAutoState
	return {
		isTraining = false,
		attackTimerSec = 0,
		cooldownUntilSec = 0,
		hitsTriggered = 0,
		orbitAngleRad = 0,
	}
end

function DummyAutoTrainRules.resolveAttackAnimSpeedMult(value: number?, fallback: number?): number
	local defaultMult = if isFiniteNumber(fallback) and (fallback :: number) > 0
		then math.clamp(fallback :: number, 0.25, 6.0)
		else DummyAutoTrainRules.DEFAULT_ATTACK_ANIM_SPEED_MULT
	if isFiniteNumber(value) and (value :: number) > 0 then
		return math.clamp(value :: number, 0.25, 6.0)
	end
	return defaultMult
end

function DummyAutoTrainRules.resolveMasteryTickSec(config: DummyAutoConfig): number
	if config ~= nil and isFiniteNumber(config.masteryTickSec) and (config.masteryTickSec :: number) > 0 then
		return config.masteryTickSec :: number
	end
	if config ~= nil and isFiniteNumber(config.attackIntervalSec) and config.attackIntervalSec > 0 then
		return config.attackIntervalSec
	end
	return 1
end

function DummyAutoTrainRules.resolveOrbitRadius(config: DummyAutoConfig): number
	local autoRadius = 5
	if config ~= nil and isFiniteNumber(config.autoRadiusStuds) and config.autoRadiusStuds > 0 then
		autoRadius = config.autoRadiusStuds
	end
	local requested = 4.5
	if config ~= nil and isFiniteNumber(config.orbitRadiusStuds) and (config.orbitRadiusStuds :: number) > 0 then
		requested = config.orbitRadiusStuds :: number
	end
	local cap = math.max(1.5, autoRadius - 0.5)
	return math.min(requested, cap)
end

function DummyAutoTrainRules.stepOrbitAngle(angleRad: number, dt: number, orbitSpeedDegPerSec: number?): number
	local angle = if isFiniteNumber(angleRad) then angleRad else 0
	local speed = 45
	if isFiniteNumber(orbitSpeedDegPerSec) then
		speed = orbitSpeedDegPerSec :: number
	end
	local nextAngle = angle + math.rad(speed) * clampDt(dt)
	if not isFiniteNumber(nextAngle) then
		return angle
	end
	return nextAngle
end

function DummyAutoTrainRules.computeOrbitPosition(dummyPos: Vec3, angleRad: number, radius: number): Vec3
	local x = 0
	local y = 0
	local z = 0
	if type(dummyPos) == "table" then
		x = finiteOrZero(dummyPos.x)
		y = finiteOrZero(dummyPos.y)
		z = finiteOrZero(dummyPos.z)
	end
	local angle = if isFiniteNumber(angleRad) then angleRad else 0
	local orbitRadius = if isFiniteNumber(radius) then radius else 0
	return {
		x = x + math.cos(angle) * orbitRadius,
		y = y,
		z = z + math.sin(angle) * orbitRadius,
	}
end

local function entryOrbitAngle(playerPos: Vec3, dummyPos: Vec3): number
	if type(playerPos) ~= "table" or type(dummyPos) ~= "table" then
		return 0
	end
	local dx = finiteOrZero(playerPos.x) - finiteOrZero(dummyPos.x)
	local dz = finiteOrZero(playerPos.z) - finiteOrZero(dummyPos.z)
	local angle = math.atan2(dz, dx)
	if not isFiniteNumber(angle) then
		return 0
	end
	return angle
end

function DummyAutoTrainRules.isInsideZone(playerPos: Vec3, dummyPos: Vec3, radiusStuds: number): boolean
	if type(playerPos) ~= "table" or type(dummyPos) ~= "table" then
		return false
	end
	if not isFiniteNumber(radiusStuds) or radiusStuds <= 0 then
		return false
	end
	if not isFiniteNumber(playerPos.x) or not isFiniteNumber(playerPos.y) or not isFiniteNumber(playerPos.z) then
		return false
	end
	if not isFiniteNumber(dummyPos.x) or not isFiniteNumber(dummyPos.y) or not isFiniteNumber(dummyPos.z) then
		return false
	end
	local dx = playerPos.x - dummyPos.x
	local dz = playerPos.z - dummyPos.z
	local distSq = dx * dx + dz * dz
	local radiusSq = radiusStuds * radiusStuds
	if not isFiniteNumber(distSq) or not isFiniteNumber(radiusSq) then
		return false
	end
	return distSq < radiusSq
end

function DummyAutoTrainRules.computeRightVector(dummyFacing: Vec2): Vec2
	if type(dummyFacing) ~= "table" or not isFiniteNumber(dummyFacing.x) or not isFiniteNumber(dummyFacing.z) then
		return { x = 1, z = 0 }
	end
	local lenSq = dummyFacing.x * dummyFacing.x + dummyFacing.z * dummyFacing.z
	if not isFiniteNumber(lenSq) or lenSq <= 1e-12 then
		return { x = 1, z = 0 }
	end
	local len = math.sqrt(lenSq)
	if len <= 1e-6 then
		return { x = 1, z = 0 }
	end
	return {
		x = -dummyFacing.z / len,
		z = dummyFacing.x / len,
	}
end

function DummyAutoTrainRules.computeExitPosition(dummyPos: Vec3, dummyFacing: Vec2, offsetRightStuds: number): Vec3
	local right = DummyAutoTrainRules.computeRightVector(dummyFacing)
	local offset = finiteOrZero(offsetRightStuds)
	local x = 0
	local y = 0
	local z = 0
	if type(dummyPos) == "table" then
		x = finiteOrZero(dummyPos.x)
		y = finiteOrZero(dummyPos.y)
		z = finiteOrZero(dummyPos.z)
	end
	return {
		x = x + right.x * offset,
		y = y,
		z = z + right.z * offset,
	}
end

function DummyAutoTrainRules.computeMasteryPerSec(masteryPerHit: number, attackIntervalSec: number): number
	if not isFiniteNumber(masteryPerHit) or masteryPerHit <= 0 then
		return 0
	end
	if not isFiniteNumber(attackIntervalSec) or attackIntervalSec <= 0 then
		return 0
	end
	local rate = masteryPerHit / attackIntervalSec
	if not isFiniteNumber(rate) or rate < 0 then
		return 0
	end
	return rate
end

function DummyAutoTrainRules.step(
	state: DummyAutoState,
	playerPos: Vec3,
	dummyPos: Vec3,
	dt: number,
	nowSec: number,
	config: DummyAutoConfig
): StepResult
	local nextState = cloneState(state)
	if nextState.isTraining ~= true then
		local cooldownUntil = nextState.cooldownUntilSec
		local inside = DummyAutoTrainRules.isInsideZone(playerPos, dummyPos, config.autoRadiusStuds)
		if isFiniteNumber(nowSec) and nowSec >= cooldownUntil and inside then
			nextState.isTraining = true
			nextState.attackTimerSec = 0
			nextState.orbitAngleRad = entryOrbitAngle(playerPos, dummyPos)
			return {
				state = nextState,
				entered = true,
				hitCount = 0,
			}
		end
		return {
			state = nextState,
			entered = false,
			hitCount = 0,
		}
	end

	local locked = config.lockPositionWhileTraining == true
	if not locked and not DummyAutoTrainRules.isInsideZone(playerPos, dummyPos, config.autoRadiusStuds) then
		nextState.isTraining = false
		nextState.attackTimerSec = 0
		return {
			state = nextState,
			entered = false,
			hitCount = 0,
		}
	end

	if locked then
		nextState.orbitAngleRad =
			DummyAutoTrainRules.stepOrbitAngle(nextState.orbitAngleRad, dt, config.orbitSpeedDegPerSec)
	end

	local timer = nextState.attackTimerSec + clampDt(dt)
	local interval = DummyAutoTrainRules.resolveMasteryTickSec(config)
	local hitCount = 0
	if isFiniteNumber(interval) and interval > 0 and isFiniteNumber(timer) then
		local rawHits = math.floor(timer / interval)
		if isFiniteNumber(rawHits) and rawHits > 0 then
			hitCount = rawHits
			timer -= hitCount * interval
			if not isFiniteNumber(timer) or timer < 0 then
				timer = 0
			end
		end
	end
	nextState.attackTimerSec = timer
	nextState.hitsTriggered += hitCount
	return {
		state = nextState,
		entered = false,
		hitCount = hitCount,
	}
end

function DummyAutoTrainRules.exitByJump(
	state: DummyAutoState,
	dummyPos: Vec3,
	dummyFacing: Vec2,
	nowSec: number,
	config: DummyAutoConfig
): ExitResult
	local nextState = cloneState(state)
	if nextState.isTraining ~= true then
		return {
			state = nextState,
			exited = false,
			exitPosition = nil,
		}
	end
	nextState.isTraining = false
	nextState.attackTimerSec = 0
	local now = finiteOrZero(nowSec)
	local cooldown = finiteOrZero(config.reentryCooldownSec)
	if cooldown < 0 then
		cooldown = 0
	end
	nextState.cooldownUntilSec = now + cooldown
	return {
		state = nextState,
		exited = true,
		exitPosition = DummyAutoTrainRules.computeExitPosition(dummyPos, dummyFacing, config.exitOffsetRightStuds),
	}
end

return DummyAutoTrainRules
