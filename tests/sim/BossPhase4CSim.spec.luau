--!strict

local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossGimmickRules = require("../../src/ReplicatedStorage/Shared/Rules/BossGimmickRules")

local function ctx(overrides: { [string]: any }?): any
	local value = {
		resetSeq = 1,
		castId = 8,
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

return function(t: any)
	local assert = t.assert

	t.test("P046 reflect is a single 3.0s reserved sequence plus 4.5s exhausted recovery", function()
		local plan = mustPlan("P046")
		assert.near(plan.reflectWindowEndServerTime - plan.reflectWindowStartServerTime, 3.0, 1e-9)
		assert.equal(plan.activeDamageState, "Reflect")
		assert.equal(plan.recoveryDamageState, "GroggyExpose")
		assert.equal(plan.stages[1].damage, 0)
		assert.near(plan.stages[1].stage.hitStartServerTime, 0.95, 1e-9)
		assert.near(plan.stages[1].stage.hitEndServerTime, 3.95, 1e-9)
		assert.near(plan.recoveryEndServerTime, 8.45, 1e-9)
		assert.falsy(BossGimmickRules.isBackToBackDowntimeBlocked("P046", "P059"))
		assert.falsy(BossGimmickRules.isBackToBackDowntimeBlocked("P065", "P059"))

		local enraged = mustPlan("P046", { speedMult = 1.5 })
		assert.near(enraged.reflectWindowEndServerTime - enraged.reflectWindowStartServerTime, 3.0, 1e-9)
		assert.near(enraged.recoveryEndServerTime, 8.45, 1e-9)
	end)

	t.test("P059 airborne invuln stays 0.80s and inner-donut-slam gaps stay >= 1.30s", function()
		local plan = mustPlan("P059")
		assert.near(plan.invulnWindowEndServerTime - plan.invulnWindowStartServerTime, 0.80, 1e-9)
		assert.equal(plan.stages[1].stage.geometry.shape, "Circle")
		assert.equal(plan.stages[1].stage.geometry.radius, 18)
		assert.equal(plan.stages[2].stage.geometry.shape, "Donut")
		assert.equal(plan.stages[2].stage.geometry.innerRadius, 18.5)
		assert.equal(plan.stages[2].stage.geometry.outerRadius, 76)
		assert.truthy(plan.stages[2].stage.geometry.innerRadius > plan.stages[1].stage.geometry.radius)
		assert.equal(plan.stages[3].stage.geometry.shape, "Circle")
		assert.equal(plan.stages[3].stage.geometry.radius, 22)

		local enraged = mustPlan("P059", { speedMult = 1.5 })
		assert.near(enraged.invulnWindowEndServerTime - enraged.invulnWindowStartServerTime, 0.80, 1e-9)
		for index = 2, 3 do
			local gap = enraged.stages[index].stage.hitStartServerTime
				- enraged.stages[index - 1].stage.hitStartServerTime
			assert.truthy(gap >= 1.30 - 1e-9)
		end
	end)

	t.test("P054 solo weak-wall escape frees P044 snipes and keeps clone grace under Enrage", function()
		local solo = mustPlan("P054", {
			mainTargetUserId = 1,
			targetPositions = { { userId = 1, x = 24, z = 0 } },
		})
		assert.near(solo.prisonSpawn.detonateAt, 3.5, 1e-9)
		assert.truthy(solo.prisonSpawn.weakDirX < 0)
		assert.near(solo.prisonSpawn.weakDirZ, 0, 1e-9)

		local enragedPrison = mustPlan("P054", {
			speedMult = 1.5,
			mainTargetUserId = 1,
			targetPositions = { { userId = 1, x = 24, z = 0 } },
		})
		assert.near(enragedPrison.prisonSpawn.detonateAt, 3.5, 1e-9)

		local party = mustPlan("P054", {
			mainTargetUserId = 1,
			targetPositions = {
				{ userId = 1, x = 6, z = 0 },
				{ userId = 2, x = 0, z = 22 },
				{ userId = 3, x = -18, z = 8 },
			},
		})
		assert.truthy(party.prisonSpawn.targetUserId ~= 1)

		local prison = BossGimmickRules.createStonePrison(
			1,
			1,
			solo.prisonSpawn.x,
			solo.prisonSpawn.z,
			solo.prisonSpawn.weakDirX,
			solo.prisonSpawn.weakDirZ,
			solo.prisonSpawn.wallHp,
			solo.prisonSpawn.detonateAt
		)
		assert.truthy(prison.weakWallX < prison.x)
		local candidates = {
			{ userId = 1, distance = 24, alive = true },
			{ userId = 2, distance = 40, alive = true },
		}
		local trapped = BossGimmickRules.filterEligibleSnipeTargets(candidates, { prison }, 1.0)
		assert.equal(#trapped, 1)
		assert.equal(trapped[1].userId, 2)

		local escaped = BossGimmickRules.damagePrisonWall(prison, prison.hp, 1.5)
		assert.truthy(escaped.escapedNow)
		assert.truthy(escaped.cancelDetonation)
		assert.equal(escaped.bossHeadBowDurationSec, 2.6)
		local freed = BossGimmickRules.filterEligibleSnipeTargets(candidates, { escaped.nextPrison }, 1.6)
		assert.equal(#freed, 2)
		assert.equal(freed[1].userId, 1)

		local snipe = mustPlan("P044", {
			speedMult = 1.5,
			activePrisons = { prison },
			targetPositions = {
				{ userId = 1, x = 24, z = 0 },
				{ userId = 2, x = 40, z = 0 },
			},
		})
		local grace = snipe.stages[1].stage.hitStartServerTime - snipe.stages[1].stage.lockAtServerTime
		assert.truthy(grace >= 0.80 - 1e-9)
		local cloneDist =
			math.sqrt(snipe.cloneOrigin.x * snipe.cloneOrigin.x + snipe.cloneOrigin.z * snipe.cloneOrigin.z)
		assert.truthy(cloneDist <= 75 - 8 + 1e-6)

		local edge = mustPlan("P044", {
			originX = 70,
			originZ = 0,
			dirX = 1,
			dirZ = 0,
			speedMult = 1.5,
		})
		local edgeDist = math.sqrt(edge.cloneOrigin.x * edge.cloneOrigin.x + edge.cloneOrigin.z * edge.cloneOrigin.z)
		assert.truthy(edgeDist <= 75 - 8 + 1e-6)
		local edgeGrace = edge.stages[1].stage.hitStartServerTime - edge.stages[1].stage.lockAtServerTime
		assert.truthy(edgeGrace >= 0.80 - 1e-9)
	end)
end
