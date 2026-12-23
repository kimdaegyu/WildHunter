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
