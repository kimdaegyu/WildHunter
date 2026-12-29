--!strict

local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossGimmickRules = require("../../src/ReplicatedStorage/Shared/Rules/BossGimmickRules")

local function ctx(overrides: { [string]: any }?): any
	local value = {
		resetSeq = 1,
		castId = 10,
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

	t.test("B13F P022 braziers and P031 cross boomerangs hold for Solo and Party", function()
		local frost = mustPlan("P022")
		assert.equal(#frost.brazierSpawns, 3)
		for _, brazier in frost.brazierSpawns do
			assert.truthy(brazier.lit)
			assert.equal(brazier.radius, 12.0)
		end

		local chill: { [number]: number } = { [1] = 0 }
		local outside = {
			{ userId = 1, x = 0, z = 0, alive = true },
		}
		for step = 1, 16 do
			local result = BossGimmickRules.stepFrostbite(chill, frost.brazierSpawns, outside, 1.0, step, nil)
			chill = result.nextChillByUser
			if step < 16 then
				assert.equal(#result.frozenUserIds, 0)
			else
				assert.equal(result.frozenUserIds[1], 1)
				assert.equal(chill[1], 0)
			end
		end

		local warmChill: { [number]: number } = { [1] = 70 }
		local inside = {
			{ userId = 1, x = frost.brazierSpawns[1].x, z = frost.brazierSpawns[1].z, alive = true },
		}
		local cooled = BossGimmickRules.stepFrostbite(warmChill, frost.brazierSpawns, inside, 1.0, 1.0, nil)
		assert.equal(cooled.nextChillByUser[1], 35)
		assert.equal(#cooled.frozenUserIds, 0)

		local lastLit = {
			{ brazierId = 1, x = 0, z = 20, radius = 12, lit = true },
			{ brazierId = 2, x = 20, z = 0, radius = 12, lit = false },
			{ brazierId = 3, x = -20, z = 0, radius = 12, lit = false },
		}
		assert.falsy(BossGimmickRules.canExtinguishBrazier(lastLit))
		assert.truthy(BossGimmickRules.canExtinguishBrazier(frost.brazierSpawns))

		local partyPlan = mustPlan("P031", {
			targetPositions = {
				{ userId = 1, x = 20, z = 0 },
				{ userId = 2, x = -20, z = 0 },
				{ userId = 3, x = 0, z = 24 },
			},
		})
		assert.equal(#partyPlan.crossBoomerangSpawns, 2)
		local partyBooms = partyPlan.crossBoomerangSpawns
		local partyPlayers = {
			{ userId = 1, x = 20, z = 0, alive = true },
			{ userId = 2, x = -20, z = 0, alive = true },
			{ userId = 3, x = 0, z = 24, alive = true },
		}
		local shattered = false
		local pauseSec = 0
		local now = 0
		for _ = 1, 40 do
			now += 0.1
			local stepped = BossGimmickRules.stepCrossBoomerangs(partyBooms, 0, 0, false, partyPlayers, 0.1, now)
			partyBooms = stepped.nextBoomerangs
			if stepped.shatteredByCrossOrBoss then
				shattered = true
				pauseSec = stepped.frostPauseSec
				break
			end
		end
		assert.truthy(shattered)
		assert.equal(pauseSec, 5.0)

		local soloPlan = mustPlan("P031", {
			targetPositions = { { userId = 1, x = 0, z = -20 } },
		})
		assert.equal(#soloPlan.crossBoomerangSpawns, 1)
		local soloBooms = soloPlan.crossBoomerangSpawns
		local soloPlayers = {
			{ userId = 1, x = 0, z = -20, alive = true },
		}
		local soloShatter = false
		local soloPause = 0
		now = 0
		for _ = 1, 40 do
			now += 0.1
			local stepped = BossGimmickRules.stepCrossBoomerangs(soloBooms, 0, 0, true, soloPlayers, 0.1, now)
			soloBooms = stepped.nextBoomerangs
			if stepped.shatteredByCrossOrBoss then
				soloShatter = true
				soloPause = stepped.frostPauseSec
				break
			end
		end
		assert.truthy(soloShatter)
		assert.equal(soloPause, 5.0)

		local pausedChill: { [number]: number } = { [1] = 40 }
		local paused = BossGimmickRules.stepFrostbite(pausedChill, frost.brazierSpawns, outside, 1.0, 2.0, 7.0)
		assert.equal(paused.nextChillByUser[1], 40)

		local partyFrost = mustPlan("P022", {
			speedMult = 1.5,
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 6 },
				{ userId = 3, x = -4, z = 2 },
			},
		})
		assert.equal(#partyFrost.brazierSpawns, 3)
		local enragedBoom = mustPlan("P031", {
			speedMult = 1.5,
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 6 },
			},
		})
		assert.equal(#enragedBoom.crossBoomerangSpawns, 2)
		assert.near(enragedBoom.crossBoomerangSpawns[1].expiresAt, 16.0, 1e-9)
	end)

	t.test("B14F P006 leap gap and P025 shrink stay valid under Enrage", function()
		local leap = mustPlan("P006")
		assert.near(leap.invulnWindowEndServerTime - leap.invulnWindowStartServerTime, 0.70, 1e-9)
		assert.equal(leap.stages[1].stage.defenseTag, "Blockable")
		assert.equal(leap.stages[2].stage.defenseTag, "Jump")
		assert.truthy(leap.stages[2].stage.hitStartServerTime - leap.stages[1].stage.hitStartServerTime >= 1.35 - 1e-9)

		local enragedLeap = mustPlan("P006", { speedMult = 1.5 })
		assert.near(enragedLeap.invulnWindowEndServerTime - enragedLeap.invulnWindowStartServerTime, 0.70, 1e-9)
		assert.truthy(
			enragedLeap.stages[2].stage.hitStartServerTime - enragedLeap.stages[1].stage.hitStartServerTime
				>= 1.35 - 1e-9
		)

		local partyLeap = mustPlan("P006", {
			speedMult = 1.5,
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 6 },
				{ userId = 3, x = -4, z = 2 },
			},
		})
		assert.truthy(
			partyLeap.stages[2].stage.hitStartServerTime - partyLeap.stages[1].stage.hitStartServerTime >= 1.35 - 1e-9
		)

		local shrink = mustPlan("P025")
		assert.near(shrink.frostShrinkStartServerTime, 1.40, 1e-9)
		assert.equal(shrink.stages[1].stage.geometry.radius, 22)
		assert.equal(shrink.stages[1].damage, 0)
		local startAt = shrink.frostShrinkStartServerTime
		assert.near(BossGimmickRules.computeShrinkSafeRadius(75, startAt, startAt), 75, 1e-9)
		local mid = BossGimmickRules.computeShrinkSafeRadius(75, startAt, startAt + 4.5)
		assert.truthy(mid < 75 and mid > 22)
		local done = BossGimmickRules.computeShrinkSafeRadius(75, startAt, startAt + 9)
		assert.near(done, 22, 1e-9)
		assert.truthy(done >= 22)
		assert.near(BossGimmickRules.computeShrinkSafeRadius(75, startAt, startAt + 30), 22, 1e-9)

		local enragedShrink = mustPlan("P025", { speedMult = 1.5 })
		assert.near(enragedShrink.frostShrinkStartServerTime, 1.40, 1e-9)
		assert.near(enragedShrink.stages[1].stage.hitStartServerTime, 1.40, 1e-9)
		local partyShrink = mustPlan("P025", {
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 6 },
				{ userId = 3, x = -4, z = 2 },
			},
		})
		assert.equal(partyShrink.stages[1].stage.originRef, "ArenaCenter")
	end)

	t.test("B15F P061 moving ring and P035 climax groggy hold for Solo, Party, Tail break, and Enrage", function()
		local clones = mustPlan("P061")
		assert.equal(clones.p061CloneCount, 3)
		assert.equal(#clones.stages, 3)
		local ring = clones.movingSafeRing
		assert.equal(ring.ringRadius, 13.0)
		assert.near(ring.angularSpeedRad * ring.orbitRadius, 10.0, 1e-9)
		local rx0, rz0 = BossGimmickRules.sampleMovingSafeRing(ring, 0)
		assert.truthy(BossGimmickRules.isInsideMovingSafeRing(ring, rx0, rz0, 0))
		local rx1, rz1 = BossGimmickRules.sampleMovingSafeRing(ring, 1.0)
		assert.near(dist(rx0, rz0, rx1, rz1), 10.0, 0.15)
		assert.truthy(BossGimmickRules.isInsideMovingSafeRing(ring, rx1, rz1, 1.0))
		assert.falsy(BossGimmickRules.isInsideMovingSafeRing(ring, 0, 0, 1.0))

		local broken = mustPlan("P061", { brokenParts = { Tail = true } })
		assert.equal(broken.p061CloneCount, 1)
		assert.equal(#broken.stages, 1)

		local partyClones = mustPlan("P061", {
			speedMult = 1.5,
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 6 },
				{ userId = 3, x = -4, z = 2 },
			},
		})
		assert.equal(partyClones.p061CloneCount, 3)
		assert.truthy(
			partyClones.stages[2].stage.hitStartServerTime - partyClones.stages[1].stage.hitStartServerTime
				>= 1.30 - 1e-9
		)
		local partyBroken = mustPlan("P061", {
			speedMult = 1.5,
			brokenParts = { Tail = true },
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 6 },
				{ userId = 3, x = -4, z = 2 },
			},
		})
		assert.equal(partyBroken.p061CloneCount, 1)

		local climax = mustPlan("P035")
		assert.equal(climax.stages[1].stage.geometry.shape, "Line")
		assert.equal(climax.stages[2].stage.geometry.shape, "ExpandingJumpRing")
		assert.truthy(
			climax.stages[2].stage.hitStartServerTime - climax.stages[1].stage.hitStartServerTime >= 1.30 - 1e-9
		)
		assert.equal(climax.recoveryDamageState, "GroggyExpose")
		assert.equal(climax.postLandingGroggyDurationSec, 3.0)
		assert.truthy(climax.postLandingGroggyDurationSec >= 2.41)

		local enragedClimax = mustPlan("P035", { speedMult = 1.5 })
		assert.truthy(
			enragedClimax.stages[2].stage.hitStartServerTime - enragedClimax.stages[1].stage.hitStartServerTime
				>= 1.30 - 1e-9
		)
		assert.equal(enragedClimax.postLandingGroggyDurationSec, 3.0)
		assert.equal(enragedClimax.recoveryDamageState, "GroggyExpose")

		local partyClimax = mustPlan("P035", {
			speedMult = 1.5,
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 6 },
				{ userId = 3, x = -4, z = 2 },
			},
		})
		assert.truthy(
			partyClimax.stages[2].stage.hitStartServerTime - partyClimax.stages[1].stage.hitStartServerTime
				>= 1.30 - 1e-9
		)
		assert.equal(partyClimax.postLandingGroggyDurationSec, 3.0)
	end)
end
