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
		assert.near(orb.expiresAt, 18, 1e-9)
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
		assert.equal(smash.weakenDurationSec, 5.0)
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
			8.01
		)
		assert.equal(#expired.nextDumbbells, 0)
		assert.equal(#expired.hitEvents, 0)

		assert.equal(BossGimmickRules.resolveBossWeakenMult(12, 11.9), 1.20)
		assert.equal(BossGimmickRules.resolveBossWeakenMult(12, 12), 1.0)
		assert.equal(BossGimmickRules.resolveBossWeakenMult(nil, 1), 1.0)
		assert.equal(BossGimmickRules.resolveBossWeakenMult(NAN, 1), 1.0)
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
end
