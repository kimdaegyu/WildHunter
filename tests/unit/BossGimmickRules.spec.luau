--!strict

local fs = require("@lune/fs")
local BossGimmickRules = require("../../src/ReplicatedStorage/Shared/Rules/BossGimmickRules")
local BossHazardRules = require("../../src/ReplicatedStorage/Shared/Rules/BossHazardRules")

local NAN = 0 / 0

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

return function(t: any)
	local assert = t.assert

	t.test("P030 groggy break is a single trigger with stun multiplier and NaN guards", function()
		assert.equal(BossGimmickRules.P030_GROGGY_DURATION_SEC, 3.0)
		assert.equal(BossGimmickRules.P030_STUN_CONTRIBUTION_MULT, 2.0)
		local clamped = BossGimmickRules.createGroggyBreakState(9, NAN, NAN)
		assert.equal(clamped.threshold, 1)
		assert.equal(clamped.groggyDurationSec, 3.0)
		local state = BossGimmickRules.createGroggyBreakState(9, 100, 3.0)
		assert.equal(state.accumulated, 0)
		assert.falsy(state.broken)

		local first = BossGimmickRules.recordGroggyDamage(state, 40, 10)
		assert.equal(state.accumulated, 0)
		assert.falsy(first.triggeredBreak)
		assert.near(first.nextState.accumulated, 60, 1e-9)

		local broken = BossGimmickRules.recordGroggyDamage(first.nextState, -5, 20)
		assert.truthy(broken.triggeredBreak)
		assert.truthy(broken.cancelRemainingStages)
		assert.equal(broken.groggyDurationSec, 3.0)
		assert.truthy(broken.nextState.broken)
		assert.near(broken.nextState.accumulated, 100, 1e-9)

		local again = BossGimmickRules.recordGroggyDamage(broken.nextState, 999, 999)
		assert.falsy(again.triggeredBreak)
		assert.falsy(again.cancelRemainingStages)
		assert.equal(again.groggyDurationSec, 0)
		assert.truthy(again.nextState.broken)
		assert.near(again.nextState.accumulated, 100, 1e-9)

		local nanHit = BossGimmickRules.recordGroggyDamage(state, NAN, NAN)
		assert.equal(nanHit.nextState.accumulated, 0)
		assert.falsy(nanHit.triggeredBreak)
	end)

	t.test("P042 poison pools outlast any boss encounter", function()
		assert.truthy(BossGimmickRules.P042_POISON_DURATION_SEC >= 600)
	end)

	t.test("P051 flower placement avoids boss/poison, clamps walls, and never returns empty", function()
		assert.equal(BossGimmickRules.P051_FLOWER_SAFE_RADIUS, 16.0)
		assert.equal(BossGimmickRules.POISON_GROUP_ID, "P042_Poison")
		local placed = BossGimmickRules.resolveFlowerPositions({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossBodyRadius = 6,
			poisonZones = {
				{ x = 0, z = 28, radius = 12 },
				{ x = 28, z = 0, radius = 12 },
			},
			count = 1,
			baseAngleRad = 0,
		})
		assert.equal(#placed, 1)
		local flower = placed[1]
		assert.truthy(dist(flower.x, flower.z, 0, 0) >= 6 + 8 - 1e-9)
		assert.truthy(dist(flower.x, flower.z, 0, 28) >= 12 + 6 - 1e-9)
		assert.truthy(dist(flower.x, flower.z, 28, 0) >= 12 + 6 - 1e-9)
		assert.truthy(dist(flower.x, flower.z, 0, 0) <= 75 - 12 + 1e-6)

		local stacked = BossGimmickRules.resolveFlowerPositions({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			count = 3,
			baseAngleRad = 0,
		})
		assert.equal(#stacked, 3)
		assert.truthy(dist(stacked[1].x, stacked[1].z, stacked[2].x, stacked[2].z) >= 18 - 1e-9)

		local blanketed = BossGimmickRules.resolveFlowerPositions({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 40,
			bossX = 0,
			bossZ = 0,
			bossBodyRadius = 6,
			poisonZones = {
				{ x = 0, z = 0, radius = 80 },
			},
			count = 1,
		})
		assert.equal(#blanketed, 1)
		assert.truthy(dist(blanketed[1].x, blanketed[1].z, 0, 0) >= 6 + 8 - 1e-9)
	end)

	t.test("destroying a cleanse flower yields a P042 SafeArea hazard spec", function()
		local flower = BossGimmickRules.createCleanseFlower(3, 10, -4, NAN, 20)
		assert.equal(flower.maxHp, 100)
		assert.equal(flower.hp, 100)
		local chipped = BossGimmickRules.damageCleanseFlower(flower, 40, 5, 1, 8, 0)
		assert.falsy(chipped.destroyedNow)
		assert.equal(chipped.nextFlower.hp, 60)
		assert.equal(flower.hp, 100)
		assert.equal(chipped.cleanseHazardSpec, nil)

		local broken = BossGimmickRules.damageCleanseFlower(chipped.nextFlower, 80, 6, 1, 8, 2)
		assert.truthy(broken.destroyedNow)
		assert.truthy(broken.nextFlower.destroyed)
		assert.equal(broken.nextFlower.hp, 0)
		local spec = broken.cleanseHazardSpec
		assert.truthy(spec ~= nil)
		assert.equal(spec.geometry.shape, "Circle")
		assert.equal(spec.geometry.radius, 16)
		assert.equal(spec.isSafeArea, true)
		assert.equal(spec.groupId, "P042_Poison")
		assert.equal(spec.hitMode, "Periodic")
		assert.equal(spec.defenseTag, "Gimmick")
		assert.equal(spec.damage, 0)
		assert.equal(spec.originX, 10)
		assert.equal(spec.originZ, -4)
		assert.equal(spec.floorY, 2)
		assert.equal(spec.persistOnCancel, true)
		assert.near(spec.expiresAt, 16, 1e-9)

		local expired = BossGimmickRules.damageCleanseFlower(flower, 200, 21, 1, 8, 0)
		assert.falsy(expired.destroyedNow)
		assert.equal(expired.cleanseHazardSpec, nil)

		local ok = BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { spec })
		assert.truthy(ok)
	end)

	t.test("P056 cover rocks place four shadows and extend charge for far players", function()
		assert.equal(BossGimmickRules.P056_COVER_ROCK_COUNT, 4)
		assert.equal(BossGimmickRules.P056_COVER_ROCK_OFFSET, 32.0)
		assert.equal(BossGimmickRules.P056_COVER_ROCK_RADIUS, 5.0)
		assert.equal(BossGimmickRules.P056_BASE_CHARGE_SEC, 4.5)
		assert.equal(BossGimmickRules.PLAYER_WALK_SPEED, 16.0)
		local plan = BossGimmickRules.buildCoverRocks(0, 0, 75, 0, nil, 4.5)
		assert.equal(#plan.rocks, 4)
		assert.equal(plan.rocks[1].rockId, 1)
		assert.near(plan.rocks[1].x, 32, 1e-9)
		assert.near(plan.rocks[1].z, 0, 1e-9)
		assert.equal(plan.rocks[1].radius, 5.0)
		assert.near(plan.rocks[2].x, 0, 1e-9)
		assert.near(plan.rocks[2].z, 32, 1e-9)
		assert.near(plan.chargeDurationSec, 4.5, 1e-9)
		assert.truthy(plan.allReachable)

		local far = BossGimmickRules.buildCoverRocks(0, 0, 75, 0, {
			{ x = 75 * math.cos(math.pi / 4), z = 75 * math.sin(math.pi / 4) },
		}, 4.5)
		assert.truthy(far.allReachable)
		assert.truthy(far.chargeDurationSec >= 4.5 - 1e-9)

		local tiny = BossGimmickRules.buildCoverRocks(0, 0, 20, 0, nil, nil)
		assert.near(tiny.rocks[1].x, 12, 1e-9)
	end)

	t.test("P056 isCoveredByRock only protects registered shadow volumes", function()
		assert.equal(BossGimmickRules.P056_COVER_SHADOW_DEPTH, 26.0)
		assert.equal(BossGimmickRules.P056_COVER_SHADOW_HALF_PAD, 1.2)
		local rocks = BossGimmickRules.buildCoverRocks(0, 0, 75, 0, nil, 4.5).rocks
		local rock = rocks[1]
		assert.truthy(BossGimmickRules.isCoveredByRock(0, 0, rock.x + 8, 0, rocks))
		assert.falsy(BossGimmickRules.isCoveredByRock(0, 0, rock.x - 2, 0, rocks))
		assert.falsy(BossGimmickRules.isCoveredByRock(0, 0, rock.x + 8, 12, rocks))
		assert.falsy(BossGimmickRules.isCoveredByRock(0, 0, rock.x + 8, 0, {}))
		assert.falsy(BossGimmickRules.isCoveredByRock(NAN, 0, rock.x + 8, 0, rocks))
		assert.falsy(BossGimmickRules.isCoveredByRock(0, 0, 20, 20, rocks))
	end)

	t.test("P058 dumbbell targeting never double-pressures MainTarget when N >= 2", function()
		assert.deepEqual(BossGimmickRules.selectDumbbellTargets({}, 1), {})
		assert.deepEqual(BossGimmickRules.selectDumbbellTargets({ { userId = 7 } }, 7), { 7 })
		assert.deepEqual(
			BossGimmickRules.selectDumbbellTargets({
				{ userId = 3 },
				{ userId = 1 },
				{ userId = 2 },
			}, 1),
			{ 2, 3 }
		)
		assert.deepEqual(
			BossGimmickRules.selectDumbbellTargets({
				{ userId = 1, alive = false },
				{ userId = 2 },
				{ userId = 2 },
				{ userId = NAN },
			}, 2),
			{ 2 }
		)
		local pillars = BossGimmickRules.buildArenaPillars(0, 0, 75, 0)
		assert.equal(#pillars, 3)
		assert.equal(pillars[1].pillarId, 1)
		assert.near(pillars[1].x, 34, 1e-9)
		assert.equal(pillars[1].radius, 5.5)
	end)

	t.test("P058 tracking dumbbells smash pillars, hit once, and expire cleanly", function()
		assert.equal(BossGimmickRules.P058_DUMBBELL_SPEED, 11.5)
		assert.truthy(BossGimmickRules.P058_DUMBBELL_SPEED < 16)
		local orb = BossGimmickRules.createTrackingDumbbell(1, 9, 0, 0, 130, 10)
		assert.equal(orb.radius, 4.5)
		assert.equal(orb.speed, 11.5)
		assert.near(orb.expiresAt, 26, 1e-9)
		assert.falsy(orb.destroyed)
		assert.falsy(orb.hitTarget)

		local chased = BossGimmickRules.stepTrackingDumbbells({ orb }, {}, { { userId = 9, x = 20, z = 0 } }, 1.0, 10.5)
		assert.equal(#chased.nextDumbbells, 1)
		assert.near(chased.nextDumbbells[1].x, 11.5, 1e-9)
		assert.equal(orb.x, 0)

		local smash = BossGimmickRules.stepTrackingDumbbells(
			{ BossGimmickRules.createTrackingDumbbell(2, 9, 30, 0, 130, 0) },
			{ { pillarId = 1, x = 34, z = 0, radius = 5.5 } },
			{ { userId = 9, x = 50, z = 0 } },
			0.5,
			0.5
		)
		assert.equal(#smash.pillarCollisions, 1)
		assert.equal(smash.weakenDurationSec, 10.0)
		assert.equal(#smash.nextDumbbells, 0)
		assert.equal(#smash.hitEvents, 0)

		local hit = BossGimmickRules.stepTrackingDumbbells(
			{ BossGimmickRules.createTrackingDumbbell(3, 4, 0, 0, 130, 0) },
			{},
			{ { userId = 4, x = 5, z = 0 } },
			0.2,
			0.2
		)
		assert.equal(#hit.hitEvents, 1)
		assert.equal(hit.hitEvents[1].userId, 4)
		assert.equal(hit.hitEvents[1].damage, 130)
		assert.equal(#hit.nextDumbbells, 0)

		local expired = BossGimmickRules.stepTrackingDumbbells(
			{ BossGimmickRules.createTrackingDumbbell(4, 4, 0, 0, 130, 0) },
			{},
			{ { userId = 4, x = 40, z = 0 } },
			0.1,
			16.01
		)
		assert.equal(#expired.nextDumbbells, 0)
		assert.equal(#expired.hitEvents, 0)

		assert.equal(BossGimmickRules.resolveBossWeakenMult(12, 11.9), 1.50)
		assert.equal(BossGimmickRules.resolveBossWeakenMult(12, 11.9, 1.20), 1.20)
		assert.equal(BossGimmickRules.resolveBossWeakenMult(12, 12), 1.0)
		assert.equal(BossGimmickRules.resolveBossWeakenMult(nil, 1), 1.0)
		assert.equal(BossGimmickRules.resolveBossWeakenMult(NAN, 1), 1.0)
	end)

	t.test("P046/P059 downtime guard and P054 prison wall escape exclude trapped snipes", function()
		assert.equal(BossGimmickRules.P046_REFLECT_DURATION_SEC, 3.0)
		assert.equal(BossGimmickRules.P046_POST_REFLECT_COOLDOWN_SEC, 3.0)
		assert.equal(BossGimmickRules.P046_REFLECT_DAMAGE_RATIO, 0.40)
		assert.equal(BossGimmickRules.P059_AIRBORNE_DURATION_SEC, 0.80)
		assert.equal(BossGimmickRules.P054_PRISON_RADIUS, 9.0)
		assert.equal(BossGimmickRules.P054_CHARGE_DURATION_SEC, 3.5)
		assert.equal(BossGimmickRules.P054_WALL_SCORE_REQUIRED, 4)
		assert.equal(BossGimmickRules.P054_HEAD_BOW_DURATION_SEC, 2.6)
		assert.equal(BossGimmickRules.P044_CLONE_LATERAL_OFFSET, 18.0)

		assert.falsy(BossGimmickRules.isBackToBackDowntimeBlocked("P046", "P059"))
		assert.truthy(BossGimmickRules.isBackToBackDowntimeBlocked("P034", "P014"))
		assert.falsy(BossGimmickRules.isBackToBackDowntimeBlocked("P065", "P059"))
		assert.falsy(BossGimmickRules.isBackToBackDowntimeBlocked("P059", "P046"))
		assert.falsy(BossGimmickRules.isBackToBackDowntimeBlocked(nil, "P059"))
		assert.falsy(BossGimmickRules.isBackToBackDowntimeBlocked("P046", nil))
		assert.falsy(BossGimmickRules.isBackToBackDowntimeBlocked(nil, nil))

		local prison = BossGimmickRules.createStonePrison(3, 7, 10, 20, 0, 2, NAN, 4)
		assert.equal(prison.radius, 9.0)
		assert.equal(prison.maxHp, 100)
		assert.equal(prison.hp, 100)
		assert.falsy(prison.broken)
		assert.near(prison.weakWallX, 10, 1e-9)
		assert.near(prison.weakWallZ, 29, 1e-9)
		local fallbackDir = BossGimmickRules.createStonePrison(4, 8, 0, 0, 0, 0, 0, 5)
		assert.equal(fallbackDir.maxHp, 1)
		assert.near(fallbackDir.weakWallX, 0, 1e-9)
		assert.near(fallbackDir.weakWallZ, 9, 1e-9)

		local chipped = BossGimmickRules.damagePrisonWall(prison, 40, 1)
		assert.equal(prison.hp, 100)
		assert.falsy(chipped.escapedNow)
		assert.falsy(chipped.cancelDetonation)
		assert.equal(chipped.bossHeadBowDurationSec, 0)
		assert.near(chipped.nextPrison.hp, 60, 1e-9)
		assert.falsy(chipped.nextPrison.broken)

		local broken = BossGimmickRules.damagePrisonWall(chipped.nextPrison, 80, 2)
		assert.truthy(broken.escapedNow)
		assert.truthy(broken.cancelDetonation)
		assert.equal(broken.bossHeadBowDurationSec, 2.6)
		assert.truthy(broken.nextPrison.broken)
		assert.equal(broken.nextPrison.hp, 0)

		local again = BossGimmickRules.damagePrisonWall(broken.nextPrison, 999, 2.1)
		assert.falsy(again.escapedNow)
		assert.falsy(again.cancelDetonation)
		assert.equal(again.bossHeadBowDurationSec, 0)
		assert.truthy(again.nextPrison.broken)

		local expired = BossGimmickRules.damagePrisonWall(prison, 999, 4.01)
		assert.falsy(expired.escapedNow)
		assert.equal(expired.nextPrison.hp, 100)
		assert.falsy(expired.nextPrison.broken)

		assert.truthy(BossGimmickRules.isPlayerTrappedInPrison({ prison }, 7, 4))
		assert.falsy(BossGimmickRules.isPlayerTrappedInPrison({ prison }, 7, 4.01))
		assert.falsy(BossGimmickRules.isPlayerTrappedInPrison({ broken.nextPrison }, 7, 2))
		assert.falsy(BossGimmickRules.isPlayerTrappedInPrison(nil, 7, 1))
		assert.falsy(BossGimmickRules.isPlayerTrappedInPrison({ prison }, 8, 1))

		local candidates = {
			{ userId = 7, distance = 40, alive = true },
			{ userId = 8, distance = 12, alive = true },
			{ userId = 9, distance = 55, alive = false },
		}
		local filtered = BossGimmickRules.filterEligibleSnipeTargets(candidates, { prison }, 1)
		assert.equal(#candidates, 3)
		assert.equal(#filtered, 1)
		assert.equal(filtered[1].userId, 8)
		local afterBreak = BossGimmickRules.filterEligibleSnipeTargets(candidates, { broken.nextPrison }, 2)
		assert.equal(#afterBreak, 2)
		assert.equal(afterBreak[1].userId, 7)
		assert.equal(afterBreak[2].userId, 8)
	end)

	t.test("Phase 4D V-angle, chain tether, spear barrier, gaze, and safe dome stay deterministic", function()
		assert.equal(BossGimmickRules.P028_DURATION_SEC, 13.5)
		assert.equal(BossGimmickRules.P028_PLAYER_BREAK_DIST, 28.0)
		assert.equal(BossGimmickRules.P028_BOSS_MAX_DIST, 16.0)
		assert.equal(BossGimmickRules.P028_TICK_MAX_HP_RATIO, 0.03)
		assert.equal(BossGimmickRules.P032_RETURN_DELAY_SEC, 2.0)
		assert.equal(BossGimmickRules.P034_HITS_PER_PLAYER, 6)
		assert.equal(BossGimmickRules.P034_DURATION_SEC, 6.0)
		assert.equal(BossGimmickRules.P034_BREAK_STUN_SEC, 3.0)
		assert.equal(BossGimmickRules.P008_GAZE_DOT_THRESHOLD, 0.25)
		assert.equal(BossGimmickRules.P014_CHARGE_DURATION_SEC, 4.5)
		assert.equal(BossGimmickRules.P014_DOME_RADIUS, 12.0)

		local inward = BossGimmickRules.resolveSafeVAngle(0, 0, 0, 0, 75, 0.4)
		assert.near(inward, 0.4, 1e-9)
		local redirected = BossGimmickRules.resolveSafeVAngle(70, 0, 0, 0, 75, 0)
		assert.near(redirected, math.pi, 1e-9)
		assert.near(BossGimmickRules.resolveSafeVAngle(NAN, 0, 0, 0, 75, NAN), 0, 1e-9)

		local party = BossGimmickRules.createChainTether(4, { 11, 22, 33 }, 13.5)
		assert.equal(party.mode, "BossTether")
		assert.equal(party.userIdA, 11)
		assert.equal(party.userIdB, nil)
		assert.equal(#party.userIds, 3)
		assert.falsy(party.resolved)
		local solo = BossGimmickRules.createChainTether(5, { 9 }, 13.5)
		assert.equal(solo.mode, "BossTether")
		assert.equal(solo.userIdA, 9)
		assert.equal(solo.userIdB, nil)
		local empty = BossGimmickRules.createChainTether(6, {}, 13.5)
		assert.equal(empty.mode, "BossTether")
		assert.equal(empty.userIdA, 0)

		local linked = {
			[11] = { x = 0, z = 0, alive = true },
			[22] = { x = 10, z = 0, alive = true },
			[33] = { x = 25, z = 0, alive = true },
		}
		local holding = BossGimmickRules.stepChainTether(party, 0, 0, linked, 1.0)
		assert.equal(party.resolved, false)
		assert.falsy(holding.dissolvedNow)
		assert.equal(#holding.tickPenaltyUserIds, 1)
		assert.equal(holding.tickPenaltyUserIds[1], 33)

		local deadPlayers = {
			[11] = { x = 0, z = 0, alive = false },
			[22] = { x = 8, z = 0, alive = false },
			[33] = { x = 8, z = 0, alive = false },
		}
		local dissolved = BossGimmickRules.stepChainTether(party, 0, 0, deadPlayers, 1.0)
		assert.truthy(dissolved.dissolvedNow)
		assert.truthy(dissolved.nextTether.brokenCleanly)
		assert.equal(#dissolved.penaltyUserIds, 0)

		local closeSolo = {
			[9] = { x = 10, z = 0, alive = true },
		}
		local soloPass = BossGimmickRules.stepChainTether(solo, 0, 0, closeSolo, 13.5)
		assert.truthy(soloPass.dissolvedNow)
		assert.truthy(soloPass.nextTether.brokenCleanly)
		assert.equal(#soloPass.tickPenaltyUserIds, 0)
		local farSolo = {
			[9] = { x = 20, z = 0, alive = true },
		}
		local soloFail = BossGimmickRules.stepChainTether(solo, 0, 0, farSolo, 13.5)
		assert.truthy(soloFail.dissolvedNow)
		assert.falsy(soloFail.nextTether.brokenCleanly)
		assert.equal(soloFail.tickPenaltyUserIds[1], 9)

		local barrier = BossGimmickRules.createSpearBarrier(8, 3, 6)
		assert.equal(barrier.hitsRequired, 18)
		assert.equal(BossGimmickRules.createSpearBarrier(8, 1, 6).hitsRequired, 6)
		assert.equal(BossGimmickRules.createSpearBarrier(8, 9, 6).hitsRequired, 24)
		assert.equal(BossGimmickRules.createSpearBarrier(8, NAN, 6).hitsRequired, 6)
		local firstHit = BossGimmickRules.recordSpearHit(barrier, 2, 1)
		assert.equal(barrier.hitsLanded, 0)
		assert.equal(firstHit.nextBarrier.hitsLanded, 2)
		assert.falsy(firstHit.brokenNow)
		local light = BossGimmickRules.recordSpearHit(firstHit.nextBarrier, 0, 1.1)
		assert.equal(light.nextBarrier.hitsLanded, 3)
		local expiredHit = BossGimmickRules.recordSpearHit(barrier, 9, 6.01)
		assert.equal(expiredHit.nextBarrier.hitsLanded, 0)
		assert.falsy(expiredHit.brokenNow)

		local soloBarrier = BossGimmickRules.createSpearBarrier(1, 1, 6)
		local smash = soloBarrier
		local outcome
		for _ = 1, 3 do
			outcome = BossGimmickRules.recordSpearHit(smash, 2, 2)
			smash = outcome.nextBarrier
		end
		assert.truthy(outcome.brokenNow)
		assert.truthy(outcome.cancelBlast)
		assert.equal(outcome.stunDurationSec, 3.0)
		local afterBreak = BossGimmickRules.recordSpearHit(smash, 2, 2.1)
		assert.falsy(afterBreak.brokenNow)
		assert.equal(afterBreak.stunDurationSec, 0)

		assert.truthy(BossGimmickRules.evaluateGazeCheck("LookAway", -1, 0, 0, 0, 10, 0))
		assert.falsy(BossGimmickRules.evaluateGazeCheck("LookAway", 1, 0, 0, 0, 10, 0))
		assert.truthy(BossGimmickRules.evaluateGazeCheck("LookAt", 1, 0, 0, 0, 10, 0))
		assert.falsy(BossGimmickRules.evaluateGazeCheck("LookAt", -1, 0, 0, 0, 10, 0))
		assert.truthy(BossGimmickRules.evaluateGazeCheck("LookAway", 0, 1, 0, 0, 10, 0))

		local dome = BossGimmickRules.createSafeDome(20, 0, 0, 0, 75, 5.1)
		assert.equal(dome.radius, 12.0)
		assert.near(dome.expiresAt, 5.1, 1e-9)
		assert.truthy(dist(dome.x, dome.z, 0, 0) <= math.max(8, 75 - 12 - 6) + 1e-9)
		assert.truthy(BossGimmickRules.isInsideSafeDome(dome, dome.x, dome.z))
		assert.falsy(BossGimmickRules.isInsideSafeDome(dome, dome.x + 12.1, dome.z))
		assert.falsy(BossGimmickRules.isInsideSafeDome(nil, 0, 0))
		assert.truthy(BossGimmickRules.isInsideSafeDome(dome, dome.x + 12.0, dome.z))
	end)

	t.test("Phase 5 braziers, frostbite, boomerangs, shrink, and moving safe ring stay deterministic", function()
		assert.equal(BossGimmickRules.P022_BRAZIER_COUNT, 3)
		assert.equal(BossGimmickRules.P022_WARMTH_RADIUS, 12.0)
		assert.equal(BossGimmickRules.P022_CHILL_RATE_PER_SEC, 6.5)
		assert.equal(BossGimmickRules.P022_WARM_RATE_PER_SEC, 35.0)
		assert.equal(BossGimmickRules.P022_FREEZE_THRESHOLD, 100.0)
		assert.equal(BossGimmickRules.P031_BOOMERANG_SPEED, 14.0)
		assert.equal(BossGimmickRules.P031_PAIR_COLLIDE_RADIUS, 6.0)
		assert.equal(BossGimmickRules.P031_BOSS_COLLIDE_RADIUS, 9.0)
		assert.equal(BossGimmickRules.P031_FROST_PAUSE_SEC, 5.0)
		assert.equal(BossGimmickRules.P006_AIRBORNE_DURATION_SEC, 0.70)
		assert.equal(BossGimmickRules.P006_POST_LAND_JUMP_DELAY_SEC, 1.35)
		assert.equal(BossGimmickRules.P025_HP_THRESHOLD, 0.20)
		assert.equal(BossGimmickRules.P025_MIN_SAFE_RADIUS, 22.0)
		assert.equal(BossGimmickRules.P025_SHRINK_DURATION_SEC, 9.0)
		assert.equal(BossGimmickRules.P061_SAFE_RING_RADIUS, 13.0)
		assert.equal(BossGimmickRules.P061_SAFE_RING_SPEED, 10.0)
		assert.equal(BossGimmickRules.P035_HP_THRESHOLD, 0.30)
		assert.equal(BossGimmickRules.P035_CLIMAX_GROGGY_SEC, 3.0)

		local braziers = BossGimmickRules.createBraziers(0, 0, 75, 0)
		assert.equal(#braziers, 3)
		assert.equal(braziers[1].radius, 12.0)
		assert.truthy(braziers[1].lit)
		assert.truthy(braziers[2].lit)
		assert.truthy(braziers[3].lit)
		assert.near(dist(braziers[1].x, braziers[1].z, 0, 0), 37.5, 1e-9)
		assert.near(
			dist(braziers[1].x, braziers[1].z, braziers[2].x, braziers[2].z),
			dist(braziers[2].x, braziers[2].z, braziers[3].x, braziers[3].z),
			1e-6
		)
		local smallArena = BossGimmickRules.createBraziers(0, 0, 20, 0)
		assert.near(dist(smallArena[1].x, smallArena[1].z, 0, 0), 22, 1e-9)
		local largeArena = BossGimmickRules.createBraziers(0, 0, 120, 0)
		assert.near(dist(largeArena[1].x, largeArena[1].z, 0, 0), 42, 1e-9)

		local chill = { [1] = 0, [2] = 40 }
		local outside = {
			{ userId = 1, x = 0, z = 0, alive = true },
			{ userId = 2, x = 0, z = 0, alive = true },
		}
		local warmed = BossGimmickRules.stepFrostbite(chill, braziers, {
			{ userId = 1, x = braziers[1].x, z = braziers[1].z, alive = true },
			{ userId = 2, x = braziers[1].x, z = braziers[1].z, alive = true },
		}, 1.0, 1.0, nil)
		assert.equal(chill[1], 0)
		assert.equal(warmed.nextChillByUser[1], 0)
		assert.equal(warmed.nextChillByUser[2], 5)
		assert.equal(#warmed.frozenUserIds, 0)

		local chilled = BossGimmickRules.stepFrostbite({ [1] = 0 }, braziers, outside, 1.0, 1.0, nil)
		assert.equal(chilled.nextChillByUser[1], 6.5)
		local paused = BossGimmickRules.stepFrostbite({ [1] = 20 }, braziers, outside, 1.0, 1.0, 6.0)
		assert.equal(paused.nextChillByUser[1], 20)
		local frozen = BossGimmickRules.stepFrostbite({ [1] = 95 }, braziers, outside, 1.0, 2.0, nil)
		assert.equal(frozen.frozenUserIds[1], 1)
		assert.equal(frozen.nextChillByUser[1], 0)
		local deadSkip = BossGimmickRules.stepFrostbite({ [1] = 50 }, braziers, {
			{ userId = 1, x = 0, z = 0, alive = false },
		}, 1.0, 3.0, nil)
		assert.equal(deadSkip.nextChillByUser[1], 50)

		assert.truthy(BossGimmickRules.canExtinguishBrazier(braziers))
		local oneLit = {
			{ brazierId = 1, x = 0, z = 0, radius = 12, lit = true },
			{ brazierId = 2, x = 10, z = 0, radius = 12, lit = false },
			{ brazierId = 3, x = 0, z = 10, radius = 12, lit = false },
		}
		assert.falsy(BossGimmickRules.canExtinguishBrazier(oneLit))
		assert.falsy(BossGimmickRules.canExtinguishBrazier({}))

		local partyBooms = BossGimmickRules.createCrossBoomerangs(1, { 11, 22 }, 0, 0, 0, 135, 8)
		assert.equal(#partyBooms, 2)
		assert.equal(partyBooms[1].targetUserId, 11)
		assert.equal(partyBooms[2].targetUserId, 22)
		assert.near(partyBooms[1].x, 0, 1e-9)
		assert.near(math.abs(partyBooms[1].z), 10, 1e-9)
		assert.near(partyBooms[2].x, 0, 1e-9)
		assert.near(partyBooms[1].z, -partyBooms[2].z, 1e-9)
		local soloBooms = BossGimmickRules.createCrossBoomerangs(4, { 9 }, 0, 0, 0, 135, 8)
		assert.equal(#soloBooms, 1)
		assert.equal(soloBooms[1].targetUserId, 9)
		assert.near(soloBooms[1].x, 10, 1e-9)
		assert.near(soloBooms[1].z, 0, 1e-9)
		local emptyBooms = BossGimmickRules.createCrossBoomerangs(1, {}, 0, 0, 0, 10, 8)
		assert.equal(emptyBooms[1].targetUserId, 0)

		local colliding = {
			{
				boomId = 1,
				targetUserId = 1,
				x = -2,
				z = 0,
				damage = 135,
				expiresAt = 8,
				destroyed = false,
			},
			{
				boomId = 2,
				targetUserId = 2,
				x = 2,
				z = 0,
				damage = 135,
				expiresAt = 8,
				destroyed = false,
			},
		}
		local partyPlayers = {
			{ userId = 1, x = -40, z = 0, alive = true },
			{ userId = 2, x = 40, z = 0, alive = true },
		}
		local pairHit = BossGimmickRules.stepCrossBoomerangs(colliding, 0, 0, false, partyPlayers, 0, 1.0)
		assert.falsy(colliding[1].destroyed)
		assert.truthy(pairHit.shatteredByCrossOrBoss)
		assert.equal(pairHit.frostPauseSec, 5.0)
		assert.truthy(pairHit.nextBoomerangs[1].destroyed)
		assert.truthy(pairHit.nextBoomerangs[2].destroyed)

		local soloNearBoss = {
			{
				boomId = 1,
				targetUserId = 1,
				x = 8,
				z = 0,
				damage = 135,
				expiresAt = 16,
				destroyed = false,
			},
		}
		local soloPlayers = {
			{ userId = 1, x = 30, z = 0, alive = true },
		}
		local tooSoon = BossGimmickRules.stepCrossBoomerangs(soloNearBoss, 0, 0, true, soloPlayers, 0, 0.2)
		assert.falsy(tooSoon.shatteredByCrossOrBoss)
		local soloShatter = BossGimmickRules.stepCrossBoomerangs(soloNearBoss, 0, 0, true, soloPlayers, 0, 1.0)
		assert.truthy(soloShatter.shatteredByCrossOrBoss)
		assert.equal(soloShatter.frostPauseSec, 5.0)
		assert.equal(soloShatter.weakenDurationSec, 8.0)
		assert.truthy(soloShatter.nextBoomerangs[1].destroyed)

		local homing = BossGimmickRules.createCrossBoomerangs(1, { 1 }, 0, 0, 0, 90, 16)
		local chase = BossGimmickRules.stepCrossBoomerangs(homing, 0, 40, false, {
			{ userId = 1, x = 10, z = 0, alive = true },
		}, 0.1, 0.1)
		assert.equal(#chase.hitEvents, 1)
		assert.equal(chase.hitEvents[1].userId, 1)
		assert.equal(chase.hitEvents[1].damage, 90)

		assert.near(BossGimmickRules.computeShrinkSafeRadius(75, 0, 0), 75, 1e-9)
		assert.near(BossGimmickRules.computeShrinkSafeRadius(75, 0, 4.5), 48.5, 1e-9)
		assert.near(BossGimmickRules.computeShrinkSafeRadius(75, 0, 9), 22, 1e-9)
		assert.near(BossGimmickRules.computeShrinkSafeRadius(75, 0, 40), 22, 1e-9)
		assert.truthy(BossGimmickRules.computeShrinkSafeRadius(75, 0, 9) >= 22)

		local ring = BossGimmickRules.createMovingSafeRing(0, 0, 75, 0, 0, 5.8)
		assert.near(ring.orbitRadius, 26, 1e-9)
		assert.equal(ring.ringRadius, 13.0)
		assert.near(ring.angularSpeedRad, 10.0 / 26, 1e-9)
		assert.near(ring.expiresAt, 5.8, 1e-9)
		local rx0, rz0 = BossGimmickRules.sampleMovingSafeRing(ring, 0)
		assert.near(rx0, 26, 1e-9)
		assert.near(rz0, 0, 1e-9)
		local rx1, rz1 = BossGimmickRules.sampleMovingSafeRing(ring, 1)
		assert.near(dist(rx0, rz0, rx1, rz1), 10.0, 0.15)
		assert.truthy(BossGimmickRules.isInsideMovingSafeRing(ring, rx1, rz1, 1))
		assert.falsy(BossGimmickRules.isInsideMovingSafeRing(ring, 0, 0, 1))
		assert.falsy(BossGimmickRules.isInsideMovingSafeRing(nil, 0, 0, 0))
		local smallRing = BossGimmickRules.createMovingSafeRing(0, 0, 20, 0, 0, 0.2)
		assert.near(smallRing.orbitRadius, 16, 1e-9)
		assert.near(smallRing.expiresAt, 1, 1e-9)
	end)

	t.test("spear hit weight, melee attack arc, and clone ready pose stay deterministic", function()
		assert.equal(BossGimmickRules.MELEE_GIMMICK_HALF_ANGLE_DEG, 80.0)
		assert.equal(BossGimmickRules.MELEE_GIMMICK_CLOSE_RADIUS, 4.5)

		assert.equal(BossGimmickRules.resolveSpearHitWeight("DualBlades", nil), 1)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Staff", "Light"), 2)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Hammer", "Light1"), 2)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Greatsword", "Slash"), 2)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("DualBlades", "Charge1"), 2)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Staff", "Charge1"), 2)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Hammer", "Charge1"), 2)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Greatsword", "Charge1"), 2)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("DualBlades", "Charge2"), 2)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Staff", "Charge2"), 3)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Hammer", "Charge2"), 3)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Greatsword", "Heavy"), 3)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("DualBlades", "Finisher"), 2)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("DualBlades", "Charge3"), 3)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Greatsword", "Charge3"), 4)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Hammer", "Overdrive"), 4)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Staff", "Special"), 4)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("DualBlades", "Special"), 3)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("DualBlades", "special"), 3)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Greatsword", "gs_charge3_finisher"), 4)
		assert.equal(BossGimmickRules.resolveSpearHitWeight(nil, nil), 1)
		assert.equal(BossGimmickRules.resolveSpearHitWeight("Bow", "Charge3"), 3)
		assert.equal(BossGimmickRules.resolveSpearHitWeight(nil, "Heavy"), 2)
		local invalidWeight = BossGimmickRules.resolveSpearHitWeight("Unknown", "Nope")
		assert.equal(invalidWeight, 1)
		assert.truthy(invalidWeight >= 1 and invalidWeight <= 4)
		assert.equal(invalidWeight, math.floor(invalidWeight))

		local lookX, lookZ = 0, 1
		assert.truthy(BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, 0, 10, 16))
		local inside = math.rad(79)
		assert.truthy(
			BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, math.sin(inside) * 10, math.cos(inside) * 10, 16)
		)
		local outside = math.rad(81)
		assert.falsy(
			BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, math.sin(outside) * 10, math.cos(outside) * 10, 16)
		)
		assert.falsy(
			BossGimmickRules.isTargetInAttackArc(
				0,
				0,
				lookX,
				lookZ,
				-math.sin(outside) * 10,
				math.cos(outside) * 10,
				16
			)
		)
		assert.falsy(BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, 0, -10, 16))
		assert.truthy(BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, 0, -4.0, 16))
		assert.truthy(BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, 0, -4.5, 16))
		assert.falsy(BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, 0, 20, 10))
		assert.falsy(BossGimmickRules.isTargetInAttackArc(0, 0, 0, 0, 0, 10, 16))
		assert.falsy(BossGimmickRules.isTargetInAttackArc(NAN, 0, lookX, lookZ, 0, 10, 16))
		assert.falsy(BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, 0, 10, NAN))
		assert.falsy(BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, 0, 10, math.huge))
		assert.falsy(BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, 0, 10, 0))
		assert.falsy(BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, 0, 10, -4))
		assert.falsy(BossGimmickRules.isTargetInAttackArc(0, NAN, lookX, lookZ, 0, 10, 16))
		assert.truthy(BossGimmickRules.isTargetInAttackArc(0, 0, lookX, lookZ, 0, 10, 16, NAN))

		local pose0 = BossGimmickRules.computeCloneReadyPose(0)
		assert.truthy(pose0.pitchRad < 0)
		assert.near(pose0.pitchRad, -0.28, 1e-9)
		assert.near(pose0.rollRad, 0, 1e-9)
		assert.near(pose0.bobY, 0, 1e-9)
		local poseA = BossGimmickRules.computeCloneReadyPose(math.pi / 13)
		local poseB = BossGimmickRules.computeCloneReadyPose(3 * math.pi / 13)
		assert.truthy(poseA.pitchRad < 0)
		assert.truthy(poseB.pitchRad < 0)
		assert.truthy(poseA.rollRad > 0)
		assert.truthy(poseB.rollRad < 0)
		assert.truthy(math.abs(poseA.rollRad) <= 0.15)
		assert.truthy(math.abs(poseB.rollRad) <= 0.15)
		assert.truthy(poseA.bobY >= 0)
		assert.truthy(poseB.bobY >= 0)
		assert.truthy(poseA.bobY > 0)
		local poseNeg = BossGimmickRules.computeCloneReadyPose(-4)
		assert.near(poseNeg.pitchRad, pose0.pitchRad, 1e-9)
		assert.near(poseNeg.rollRad, pose0.rollRad, 1e-9)
		assert.near(poseNeg.bobY, pose0.bobY, 1e-9)
		local poseNan = BossGimmickRules.computeCloneReadyPose(NAN)
		assert.near(poseNan.pitchRad, pose0.pitchRad, 1e-9)
		assert.truthy(poseNan.pitchRad == poseNan.pitchRad)
		assert.truthy(poseNan.rollRad == poseNan.rollRad)
		assert.truthy(poseNan.bobY == poseNan.bobY)
		assert.truthy(poseNan.bobY >= 0)
	end)

	t.test("TASK-185 melee-only gimmick contracts and 4-weapon solo spear clear", function()
		-- All 4 weapons clear solo P034 White Spear (6 hits) with weighted melee hits.
		local plans = {
			{ weapon = "Greatsword", moves = { "Normal1", "Charge3" } }, -- 2 + 4 = 6
			{ weapon = "Hammer", moves = { "Normal1", "Charge2", "Normal2" } }, -- 2 + 3 + 2 = 7 >= 6
			{ weapon = "Staff", moves = { "Normal1", "Special" } }, -- 2 + 4 = 6
			{ weapon = "DualBlades", moves = { "Normal1", "Normal2", "Normal3", "Special" } }, -- 1+1+1+3 = 6
		}
		for _, plan in ipairs(plans) do
			local barrier = BossGimmickRules.createSpearBarrier(1, 1, 6.0)
			local broken = false
			for i, moveKey in ipairs(plan.moves) do
				local w = BossGimmickRules.resolveSpearHitWeight(plan.weapon, moveKey)
				local out = BossGimmickRules.recordSpearHit(barrier, w, i * 0.5)
				barrier = out.nextBarrier
				if out.brokenNow then
					broken = true
				end
			end
			assert.truthy(broken, plan.weapon .. " failed to break solo spear")
		end

		-- P054 stone prison weak wall: facing the weak wall hits, facing opposite wall misses.
		local prison = BossGimmickRules.createStonePrison(1, 10, 0, 0, 1, 0, 100, 10)
		assert.truthy(BossGimmickRules.isTargetInAttackArc(0, 0, 1, 0, prison.weakWallX, prison.weakWallZ, 12))
		assert.falsy(BossGimmickRules.isTargetInAttackArc(0, 0, -1, 0, prison.weakWallX, prison.weakWallZ, 12))

		-- Guard adapter source: melee-only gimmick tags + Package A 60 FPS motion tags present.
		local adapter = fs.readFile("src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau") :: string
		assert.truthy(string.find(adapter, 'AddTag(model, "BossGimmickTarget")', 1, true) ~= nil)
		assert.truthy(string.find(adapter, 'AddTag(model, "BossSmoothMover")', 1, true) ~= nil)
		assert.truthy(string.find(adapter, 'AddTag(anchor, "BossFrostShrinkRing")', 1, true) ~= nil)
		assert.truthy(string.find(adapter, 'AddTag(beam, "BossChainTether")', 1, true) ~= nil)
		assert.truthy(string.find(adapter, "CloneDashTrail", 1, true) ~= nil)
		assert.truthy(string.find(adapter, "resolveSpearHitWeight", 1, true) ~= nil)
		assert.truthy(string.find(adapter, "isTargetInAttackArc", 1, true) ~= nil)
		assert.falsy(
			string.find(
				adapter,
				"prompt.ActionText = Localization.getText(LocalizationKeys.Boss_Gimmick_CleanseFlower)",
				1,
				true
			) ~= nil
		)
		assert.falsy(
			string.find(
				adapter,
				"prompt.ActionText = Localization.getText(LocalizationKeys.Boss_Gimmick_PrisonWeakWall)",
				1,
				true
			) ~= nil
		)
		assert.falsy(
			string.find(
				adapter,
				"prompt.ActionText = Localization.getText(LocalizationKeys.Boss_Gimmick_WhiteSpear)",
				1,
				true
			) ~= nil
		)
	end)

	t.test("rules module stays pure Luau with strict mode and dual-imports siblings", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/BossGimmickRules.luau") :: string
		assert.equal(string.sub(source, 1, 9), "--!strict")
		local code = string.gsub(source, "%-%-[^\n]*", "")
		for _, banned in ipairs({
			"game",
			"workspace",
			"RunService",
			"Players",
			"Instance",
			"task",
			"tick",
			"os",
			"Random",
			"Enum",
			"Vector3",
			"CFrame",
		}) do
			assert.falsy(string.find(code, "%f[%w_]" .. banned .. "%f[^%w_]"), "forbidden global " .. banned)
		end
		assert.truthy(string.find(code, 'loadModule("./BossHazardRules")', 1, true) ~= nil)
	end)

	t.test("P056 grants a 5.5s groggy at any HP and shares its cover test with the client", function()
		assert.equal(BossGimmickRules.P056_GROGGY_HP_THRESHOLD, 1.0)
		assert.equal(BossGimmickRules.resolveP056GroggySec(0.6), 5.5)
		assert.equal(BossGimmickRules.resolveP056GroggySec(1.0), 5.5)
		local rocks = { { rockId = 1, x = 30, z = 0, radius = 5 } }
		assert.truthy(BossGimmickRules.isPlayerCovered(0, 0, 40, 0, rocks))
		assert.falsy(BossGimmickRules.isPlayerCovered(0, 0, 20, 0, rocks))
		assert.falsy(BossGimmickRules.isPlayerCovered(0, 0, 40, 10, rocks))
		assert.falsy(BossGimmickRules.isPlayerCovered(NAN, 0, 40, 0, rocks))
	end)

	t.test("P058 dumbbell holds still and harmless while arming, then chases into a pillar crash", function()
		assert.equal(BossGimmickRules.P058_ARM_DELAY_SEC, 1.5)
		assert.equal(BossGimmickRules.P058_SPAWN_BACK_OFFSET, 6.0)
		assert.equal(BossGimmickRules.createTrackingDumbbell(1, 9, 0, 0, 130, 10).armedAt, 0)
		local orb = BossGimmickRules.createTrackingDumbbell(1, 9, 0, 0, 130, 10, 11.5)
		local overlapping = { { userId = 9, x = 3, z = 0 } }
		local live = { orb }
		for _, at in { 10.1, 10.8, 11.49 } do
			local held = BossGimmickRules.stepTrackingDumbbells(live, {}, overlapping, 0.5, at)
			assert.equal(#held.hitEvents, 0)
			assert.equal(#held.nextDumbbells, 1)
			assert.equal(held.nextDumbbells[1].x, 0)
			assert.equal(held.nextDumbbells[1].z, 0)
			assert.equal(held.nextDumbbells[1].armedAt, 11.5)
			assert.equal(held.bossKnockdownSec, 0)
			live = held.nextDumbbells
		end

		local pillars = { { pillarId = 1, x = 34, z = 0, radius = 5.5 } }
		local bait = { { userId = 9, x = 50, z = 0 } }
		local chased = BossGimmickRules.stepTrackingDumbbells(live, pillars, bait, 1.0, 11.5)
		assert.near(chased.nextDumbbells[1].x, 11.5, 1e-9)
		local crash = BossGimmickRules.stepTrackingDumbbells(chased.nextDumbbells, pillars, bait, 1.2, 12.7)
		assert.equal(#crash.pillarCollisions, 1)
		assert.equal(crash.weakenDurationSec, 10.0)
		assert.equal(crash.weakenDamageMult, 1.5)
		assert.equal(crash.bossKnockdownSec, 6.0)
		assert.equal(crash.bossDamageState, "GroggyExpose")
		-- Weaken and the FSM's 1.5x groggy resolve to 1.5x total.
		assert.near(BossGimmickRules.resolveWeakenShare(1.25, 1.5, true, 1.25), 1.0, 1e-9)
		assert.near(BossGimmickRules.resolveWeakenShare(1.0, 1.5, false, 1.25), 1.5, 1e-9)

		local ring = BossGimmickRules.buildArenaPillars(0, 0, 75, 0)
		local nearest = BossGimmickRules.findNearestPillar(20, 2, ring)
		assert.equal((nearest :: any).pillarId, 1)
		assert.equal(BossGimmickRules.findNearestPillar(0, 0, {}), nil)
	end)

	t.test("P046 reflects for 3.0s, warns 0.7s early, then opens 4.5s of GroggyExpose", function()
		local timeline = BossGimmickRules.buildP046Timeline(10)
		assert.near(timeline.reflectEndAt - timeline.reflectStartAt, 3.0, 1e-9)
		assert.near(timeline.reflectEndAt - timeline.crackWarnAt, 0.7, 1e-9)
		assert.near(timeline.exhaustedEndAt - timeline.reflectEndAt, 4.5, 1e-9)
		assert.equal(timeline.damageStateOverride, "GroggyExpose")
		assert.falsy(BossGimmickRules.isP046CrackWarning(13, 12.2))
		assert.truthy(BossGimmickRules.isP046CrackWarning(13, 12.4))
		assert.falsy(BossGimmickRules.isP046CrackWarning(13, 13))
		assert.falsy(BossGimmickRules.isP046CrackWarning(nil, 12))
	end)

	t.test("timeout notice latches the remaining HP for 5.0s once per expiry", function()
		assert.equal(BossGimmickRules.computeTimeoutHpPct(383, 1000), 39)
		assert.equal(BossGimmickRules.computeTimeoutHpPct(0, 0), 0)
		assert.equal(BossGimmickRules.computeTimeoutHpPct(NAN, 100), 0)
		local notice = BossGimmickRules.latchTimeoutNotice(0, 1, nil, 383, 1000, 50) :: any
		assert.equal(notice.hpPct, 39)
		assert.truthy(BossGimmickRules.isTimeoutNoticeLocked(notice, 54.9))
		assert.falsy(BossGimmickRules.isTimeoutNoticeLocked(notice, 55))
		assert.falsy(BossGimmickRules.isTimeoutNoticeLocked(nil, 50))
		assert.equal(BossGimmickRules.latchTimeoutNotice(1, 1, 39, 1000, 1000, 51), nil)
		assert.equal((BossGimmickRules.latchTimeoutNotice(1, 2, 39, 1000, 1000, 60) :: any).hpPct, 39)
	end)
end
