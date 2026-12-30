--!strict

local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossPatternStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPatternStageRules")
local BossGimmickRules = require("../../src/ReplicatedStorage/Shared/Rules/BossGimmickRules")

local function ctx(overrides: { [string]: any }?): any
	local value = {
		resetSeq = 1,
		castId = 6,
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

	t.test("P056 cover rocks shadow registered rocks and keep far-rim players reachable", function()
		local plan = mustPlan("P056", {
			targetPositions = {
				{ userId = 1, x = 75 * math.cos(math.pi / 4), z = 75 * math.sin(math.pi / 4) },
			},
		})
		local rocks = plan.coverRocks
		assert.equal(#rocks, 4)
		local rock = rocks[1]
		local rockDist = math.sqrt(rock.x * rock.x + rock.z * rock.z)
		local ux = rock.x / rockDist
		local uz = rock.z / rockDist
		local behindX = rock.x + ux * 8
		local behindZ = rock.z + uz * 8
		assert.truthy(BossGimmickRules.isCoveredByRock(0, 0, behindX, behindZ, rocks))
		assert.falsy(BossGimmickRules.isCoveredByRock(0, 0, rock.x - ux * 3, rock.z - uz * 3, rocks))
		assert.falsy(BossGimmickRules.isCoveredByRock(0, 0, behindX + -uz * 12, behindZ + ux * 12, rocks))
		assert.falsy(BossGimmickRules.isCoveredByRock(0, 0, behindX, behindZ, {}))
		assert.falsy(BossGimmickRules.isCoveredByRock(0, 0, 20, 20, rocks))

		local cover = BossGimmickRules.buildCoverRocks(0, 0, 75, math.atan2(1, 0), {
			{ x = 75 * math.cos(math.pi / 4), z = 75 * math.sin(math.pi / 4) },
		}, 4.5)
		assert.truthy(cover.allReachable)
		assert.truthy(plan.stages[1].stage.hitStartServerTime >= cover.chargeDurationSec - 1e-9)
		assert.equal(plan.stages[1].damageMode, "MaxHpRatio")
		assert.equal(plan.stages[1].damageRatio, 0.28)

		local enraged = mustPlan("P056", {
			speedMult = 1.5,
			targetPositions = {
				{ userId = 1, x = 75 * math.cos(math.pi / 4), z = 75 * math.sin(math.pi / 4) },
			},
		})
		assert.near(enraged.stages[1].stage.hitStartServerTime, plan.stages[1].stage.hitStartServerTime, 1e-9)

		local groggy = mustPlan("P056", { hpRatio = 0.48 })
		assert.equal(groggy.castDamageState, "SuperArmorHard")
		assert.truthy(groggy.postLandingGroggyStartServerTime >= groggy.stages[1].stage.hitEndServerTime + 0.50 - 1e-9)
		assert.equal(groggy.postLandingGroggyDurationSec, 5.5)
		assert.truthy(groggy.postLandingGroggyDurationSec > 2.41)
	end)

	t.test("P048 B6F jump-only variant keeps 1.50s gaps under Enrage and never Reflects", function()
		local plan = mustPlan("P048")
		assert.equal(#plan.stages, 2)
		for _, blueprint in plan.stages do
			assert.equal(blueprint.stage.defenseTag, "Jump")
			assert.equal(blueprint.stage.hitMode, "Swept")
			assert.equal(blueprint.stage.geometry.shape, "ExpandingJumpRing")
			assert.equal(blueprint.spawnsHazardSpec.persistOnCancel, false)
		end
		assert.equal(plan.castDamageState, "HyperArmor")
		assert.equal(plan.activeDamageState, "HyperArmor")
		assert.equal(plan.recoveryDamageState, "Vulnerable")

		local enraged = mustPlan("P048", { speedMult = 1.5 })
		local gap = enraged.stages[2].stage.hitStartServerTime - enraged.stages[1].stage.hitStartServerTime
		assert.truthy(gap >= 1.50 - 1e-9)
		assert.equal(enraged.activeDamageState, "HyperArmor")
	end)

	t.test("P058 tracking dumbbells stay solo/party safe and smash pillars into P055 delay", function()
		local soloTargets = BossGimmickRules.selectDumbbellTargets({ { userId = 1 } }, 1)
		assert.deepEqual(soloTargets, { 1 })
		local partyTargets = BossGimmickRules.selectDumbbellTargets({
			{ userId = 1 },
			{ userId = 2 },
			{ userId = 3 },
		}, 1)
		assert.deepEqual(partyTargets, { 2, 3 })
		assert.truthy(partyTargets[1] ~= 1)
		assert.truthy(partyTargets[2] ~= 1)

		local partyPlan = mustPlan("P058", {
			mainTargetUserId = 1,
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 8, z = 0 },
				{ userId = 3, x = 12, z = 0 },
			},
		})
		assert.equal(#partyPlan.dumbbellSpawns, 2)
		assert.equal(partyPlan.dumbbellSpawns[1].targetUserId, 2)
		assert.equal(partyPlan.dumbbellSpawns[2].targetUserId, 3)

		local pillars = partyPlan.arenaPillars
		assert.equal(#pillars, 3)
		local pillar = pillars[1]
		local orb = BossGimmickRules.createTrackingDumbbell(1, 2, pillar.x - 12, pillar.z, 130, 0)
		assert.equal(orb.speed, 11.5)
		assert.truthy(orb.speed < 16)

		local now = 0
		local live = { orb }
		local smashed = false
		local weakenUntil = 0
		for _ = 1, 40 do
			now += 0.10
			local step = BossGimmickRules.stepTrackingDumbbells(live, pillars, {
				{ userId = 2, x = pillar.x + 18, z = pillar.z },
			}, 0.10, now)
			live = step.nextDumbbells
			if #step.pillarCollisions == 1 then
				smashed = true
				assert.equal(step.weakenDurationSec, 10.0)
				weakenUntil = now + step.weakenDurationSec
				break
			end
		end
		assert.truthy(smashed)
		assert.equal(#live, 0)
		assert.equal(BossGimmickRules.resolveBossWeakenMult(weakenUntil, now + 0.1), 1.50)
		assert.equal(BossGimmickRules.resolveBossWeakenMult(weakenUntil, weakenUntil), 1.0)

		local normalSpin = mustPlan("P055")
		local delayedSpin = mustPlan("P055", { pillarWeakened = true })
		assert.near(
			delayedSpin.stages[2].stage.startServerTime - normalSpin.stages[2].stage.startServerTime,
			1.80,
			1e-9
		)

		local hunter = BossGimmickRules.createTrackingDumbbell(2, 7, 0, 0, 130, 0)
		local hit = BossGimmickRules.stepTrackingDumbbells({ hunter }, {}, {
			{ userId = 7, x = 4, z = 0 },
		}, 0.20, 0.20)
		assert.equal(#hit.hitEvents, 1)
		assert.equal(hit.hitEvents[1].userId, 7)
		assert.equal(#hit.nextDumbbells, 0)

		local expired = BossGimmickRules.stepTrackingDumbbells({
			BossGimmickRules.createTrackingDumbbell(3, 7, 0, 0, 130, 0),
		}, {}, {
			{ userId = 7, x = 40, z = 0 },
		}, 0.10, 16.01)
		assert.equal(#expired.nextDumbbells, 0)
		assert.equal(#expired.hitEvents, 0)
	end)

	t.test("P055 star plus spin validates geometry, Enrage gaps, and periodic hazard", function()
		local plan = mustPlan("P055")
		local star = plan.stages[1].stage.geometry
		assert.equal(star.shape, "Star")
		assert.equal(star.rayCount, 5)
		assert.equal(star.length, 84)
		assert.equal(star.width, 16)
		assert.truthy(BossPatternStageRules.validateGeometry(star))
		local hazard = plan.stages[2].spawnsHazardSpec
		assert.equal(hazard.hitMode, "Periodic")
		assert.equal(hazard.tickIntervalSec, 0.50)
		assert.equal(hazard.persistOnCancel, false)
		assert.equal(hazard.dedupeGroup, "P055_Spin")

		local enraged = mustPlan("P055", { speedMult = 1.5 })
		local gap = enraged.stages[2].stage.hitStartServerTime - enraged.stages[1].stage.hitStartServerTime
		assert.truthy(gap >= 1.30 - 1e-9)
	end)
end
