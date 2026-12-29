--!strict

local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossGimmickRules = require("../../src/ReplicatedStorage/Shared/Rules/BossGimmickRules")

local function ctx(overrides: { [string]: any }?): any
	local value = {
		resetSeq = 1,
		castId = 9,
		originX = 0,
		originZ = 0,
		dirX = 0,
		dirZ = 1,
		floorY = 0,
		startServerTime = 0,
		baseDamage = 100,
		arenaRadius = 75,
		arenaCenterX = 0,
		arenaCenterZ = 0,
	}
	if overrides ~= nil then
		for key, child in overrides do
			value[key] = child
		end
	end
	return value
end

local function mustPlan(patternCode: string, overrides: { [string]: any }?): any
	local plan, err = BossMultiStageRules.buildCastPlan(patternCode, ctx(overrides))
	if plan == nil then
		error("expected plan, got " .. tostring(err), 2)
	end
	return plan
end

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

return function(t: any)
	local assert = t.assert

	t.test("B10F P062 redirects the V-safe slice inward and P038 keeps a reachable dome", function()
		local wall = mustPlan("P062", {
			originX = 70,
			originZ = 0,
			dirX = 1,
			dirZ = 0,
			speedMult = 1.5,
		})
		assert.truthy(wall.stages[2].stage.dirX < 0)
		local inwardDot = wall.stages[2].stage.dirX * (0 - 70) + wall.stages[2].stage.dirZ * (0 - 0)
		assert.truthy(inwardDot > 0)
		assert.falsy(wall.stages[2].stage.geometry.activeMask[1])
		local gap = wall.stages[2].stage.hitStartServerTime - wall.stages[1].stage.hitStartServerTime
		assert.truthy(gap >= 1.30 - 1e-9)

		local party = mustPlan("P062", {
			speedMult = 1.5,
			targetPositions = {
				{ userId = 1, x = 8, z = 0 },
				{ userId = 2, x = 0, z = 10 },
				{ userId = 3, x = -6, z = 4 },
			},
		})
		assert.equal(#party.stages, 2)
		assert.truthy(
			party.stages[2].stage.hitStartServerTime - party.stages[1].stage.hitStartServerTime >= 1.30 - 1e-9
		)

		local sweep = mustPlan("P038", { speedMult = 1.5 })
		local dome = sweep.safeDomeSpawn
		assert.truthy(dome ~= nil)
		assert.equal(dome.radius, 12)
		assert.truthy(dist(dome.x, dome.z, 0, 0) <= 75 + 1e-9)
		assert.truthy(
			sweep.stages[2].stage.hitStartServerTime - sweep.stages[1].stage.hitStartServerTime >= 1.30 - 1e-9
		)

		local partySweep = mustPlan("P038", {
			speedMult = 1.5,
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 6 },
				{ userId = 3, x = -8, z = 2 },
			},
		})
		assert.truthy(dist(partySweep.safeDomeSpawn.x, partySweep.safeDomeSpawn.z, 0, 0) <= 75 + 1e-9)
	end)

	t.test("B11F P028 tether modes and P032 2.0s vulnerable return stay intact", function()
		local partyPlan = mustPlan("P028", {
			targetPositions = {
				{ userId = 1, x = 0, z = 0 },
				{ userId = 2, x = 6, z = 0 },
				{ userId = 3, x = 12, z = 0 },
			},
		})
		local tether = BossGimmickRules.createChainTether(
			1,
			partyPlan.chainTetherSpawn.userIds,
			partyPlan.chainTetherSpawn.expiresAt
		)
		assert.equal(tether.mode, "BossTether")
		local players = {
			[1] = { x = 0, z = 0, alive = true },
			[2] = { x = 28, z = 0, alive = true },
		}
		local tickRes = BossGimmickRules.stepChainTether(tether, 0, 0, players, 1.0)
		assert.falsy(tickRes.dissolvedNow)
		assert.equal(#tickRes.tickPenaltyUserIds, 1)
		assert.equal(tickRes.tickPenaltyUserIds[1], 2)

		local deadAll = {
			[1] = { x = 0, z = 0, alive = false },
			[2] = { x = 6, z = 0, alive = false },
			[3] = { x = 12, z = 0, alive = false },
		}
		local death = BossGimmickRules.stepChainTether(tether, 0, 0, deadAll, 1.1)
		assert.truthy(death.dissolvedNow)
		assert.truthy(death.nextTether.brokenCleanly)
		assert.equal(#death.penaltyUserIds, 0)

		local soloPlan = mustPlan("P028", {
			targetPositions = { { userId = 1, x = 8, z = 0 } },
		})
		local solo = BossGimmickRules.createChainTether(
			2,
			soloPlan.chainTetherSpawn.userIds,
			soloPlan.chainTetherSpawn.expiresAt
		)
		assert.equal(solo.mode, "BossTether")
		local close = {
			[1] = { x = 10, z = 0, alive = true },
		}
		local passed = BossGimmickRules.stepChainTether(solo, 0, 0, close, solo.expiresAt)
		assert.truthy(passed.nextTether.brokenCleanly)
		assert.equal(#passed.penaltyUserIds, 0)

		local boom = mustPlan("P032", { speedMult = 1.5 })
		assert.equal(boom.activeDamageState, "Vulnerable")
		assert.equal(#boom.stages, 6)
		assert.equal(boom.stages[4].damageRatio, 0.30)
		assert.near(boom.stages[4].stage.hitStartServerTime - boom.stages[1].stage.hitStartServerTime, 2.0, 1e-9)
		local outKeys = 0
		local retKeys = 0
		for _, blueprint in boom.stages do
			if blueprint.dedupeGroup == "P032_Out" then
				outKeys += 1
			elseif blueprint.dedupeGroup == "P032_Ret" then
				retKeys += 1
			end
		end
		assert.equal(outKeys, 3)
		assert.equal(retKeys, 3)

		local partyBoom = mustPlan("P032", {
			speedMult = 1.5,
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 8 },
				{ userId = 3, x = -4, z = 2 },
			},
		})
		assert.equal(partyBoom.activeDamageState, "Vulnerable")
		assert.near(
			partyBoom.stages[4].stage.hitStartServerTime - partyBoom.stages[1].stage.hitStartServerTime,
			2.0,
			1e-9
		)
	end)

	t.test("B12F spear, gaze, and dome gimmicks hold under Solo, Party, and Enrage", function()
		local soloSpear = mustPlan("P034", {
			targetPositions = { { userId = 1, x = 4, z = 0 } },
		})
		assert.equal(soloSpear.spearBarrierSpawn.hitsRequired, 6)
		local partySpear = mustPlan("P034", {
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 6 },
				{ userId = 3, x = -4, z = 2 },
			},
		})
		assert.equal(partySpear.spearBarrierSpawn.hitsRequired, 18)

		local barrier = BossGimmickRules.createSpearBarrier(3, 1, soloSpear.spearBarrierSpawn.expiresAt)
		local current = barrier
		local outcome
		for _ = 1, 3 do
			outcome = BossGimmickRules.recordSpearHit(current, 2, 1.5)
			current = outcome.nextBarrier
		end
		assert.truthy(outcome.brokenNow)
		assert.truthy(outcome.cancelBlast)
		assert.equal(outcome.stunDurationSec, 3.0)
		assert.truthy(BossGimmickRules.isBackToBackDowntimeBlocked("P034", "P014"))

		local enragedSpear = mustPlan("P034", {
			speedMult = 1.5,
			targetPositions = { { userId = 1, x = 4, z = 0 } },
		})
		assert.near(enragedSpear.spearBarrierSpawn.expiresAt, 6.0, 1e-9)

		assert.truthy(BossGimmickRules.evaluateGazeCheck("LookAway", -1, 0, 0, 0, 12, 0))
		assert.falsy(BossGimmickRules.evaluateGazeCheck("LookAway", 1, 0, 0, 0, 12, 0))
		assert.truthy(BossGimmickRules.evaluateGazeCheck("LookAt", 1, 0, 0, 0, 12, 0))
		assert.falsy(BossGimmickRules.evaluateGazeCheck("LookAt", -1, 0, 0, 0, 12, 0))
		local gaze = mustPlan("P008", { speedMult = 1.5, gazeMode = "LookAt" })
		assert.equal(gaze.gazeCheck.mode, "LookAt")
		assert.near(gaze.gazeCheck.checkAtServerTime, 2.0, 1e-9)

		local domePlan = mustPlan("P014", { speedMult = 1.5 })
		assert.near(domePlan.stages[1].stage.hitStartServerTime, 4.5, 1e-9)
		assert.near(domePlan.invulnWindowEndServerTime, 4.5, 1e-9)
		local dome = domePlan.safeDomeSpawn
		assert.equal(dome.radius, 12.0)
		assert.truthy(BossGimmickRules.isInsideSafeDome(dome, dome.x, dome.z))
		assert.falsy(BossGimmickRules.isInsideSafeDome(dome, dome.x + 20, dome.z))

		local partyDome = mustPlan("P014", {
			speedMult = 1.5,
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 6 },
				{ userId = 3, x = -4, z = 2 },
			},
		})
		assert.near(partyDome.stages[1].stage.hitStartServerTime, 4.5, 1e-9)
		assert.truthy(
			BossGimmickRules.isInsideSafeDome(
				partyDome.safeDomeSpawn,
				partyDome.safeDomeSpawn.x,
				partyDome.safeDomeSpawn.z
			)
		)
	end)
end
