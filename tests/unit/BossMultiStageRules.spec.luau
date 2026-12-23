--!strict

local fs = require("@lune/fs")
local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossPatternStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPatternStageRules")

local NAN = 0 / 0
local HUGE = math.huge

local function ctx(overrides: { [string]: any }?): any
	local value = {
		resetSeq = 1,
		castId = 3,
		originX = 0,
		originZ = 0,
		dirX = 0,
		dirZ = 1,
		floorY = 0,
		startServerTime = 10,
		baseDamage = 100,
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

local function assertHyperArmor(plan: any, assert: any)
	assert.equal(plan.castDamageState, "HyperArmor")
	assert.equal(plan.activeDamageState, "HyperArmor")
	assert.equal(plan.recoveryDamageState, "Vulnerable")
	for _, blueprint in plan.stages do
		local ok = BossPatternStageRules.validateGeometry(blueprint.stage.geometry)
		assert.truthy(ok)
		assert.equal(blueprint.stage.originRef, "BossStart")
	end
end

return function(t: any)
	local assert = t.assert

	t.test("isPhase2Pattern accepts only the Phase 2 codes", function()
		for _, code in ipairs({ "P065", "P045", "P041", "P010", "P001", "P001_RingDonut", "P001_Cross" }) do
			assert.truthy(BossMultiStageRules.isPhase2Pattern(code), code)
		end
		assert.falsy(BossMultiStageRules.isPhase2Pattern("P002"))
		assert.falsy(BossMultiStageRules.isPhase2Pattern(""))
		assert.falsy(BossMultiStageRules.isPhase2Pattern(nil :: any))
		assert.truthy(BossMultiStageRules.isPhase3Pattern("P002"))
		assert.truthy(BossMultiStageRules.isPhase3Pattern("P015"))
		assert.truthy(BossMultiStageRules.isPhase3Pattern("P036"))
		assert.truthy(BossMultiStageRules.isPhase3Pattern("P047"))
		assert.falsy(BossMultiStageRules.isPhase3Pattern("P065"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P001"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P047"))
		assert.falsy(BossMultiStageRules.isStructuredPattern("P099"))
		assert.truthy(BossMultiStageRules.isPhase4APattern("P023"))
		assert.truthy(BossMultiStageRules.isPhase4APattern("P030"))
		assert.truthy(BossMultiStageRules.isPhase4APattern("P042"))
		assert.truthy(BossMultiStageRules.isPhase4APattern("P051"))
		assert.falsy(BossMultiStageRules.isPhase4APattern("P047"))
		assert.falsy(BossMultiStageRules.isPhase2Pattern("P023"))
		assert.falsy(BossMultiStageRules.isPhase3Pattern("P023"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P023"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P051"))
		assert.truthy(BossMultiStageRules.isPhase4BPattern("P056"))
		assert.truthy(BossMultiStageRules.isPhase4BPattern("P048"))
		assert.truthy(BossMultiStageRules.isPhase4BPattern("P058"))
		assert.truthy(BossMultiStageRules.isPhase4BPattern("P055"))
		assert.falsy(BossMultiStageRules.isPhase4BPattern("P051"))
		assert.falsy(BossMultiStageRules.isPhase4APattern("P056"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P056"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P055"))
	end)

	t.test("computeMaxArenaReach uses SquareCourt diagonal plus eccentricity and margin", function()
		local circle = BossMultiStageRules.computeMaxArenaReach("Circle", 75, 0, 0, 0, 0)
		assert.near(circle, 75 + 4, 1e-9)
		local square = BossMultiStageRules.computeMaxArenaReach("SquareCourt", 75, -20, -20, 0, 0)
		local expected = 75 * math.sqrt(2) + math.sqrt(800) + 4
		assert.near(square, expected, 1e-9)
		assert.truthy(square > 135)
		assert.equal(BossMultiStageRules.PLAYER_WALK_SPEED, 16)
		assert.equal(BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC, 1.30)
	end)

	t.test("computeWalkEscapeMargin follows the lock/reaction formula and rejects NaN", function()
		assert.near(BossMultiStageRules.computeWalkEscapeMargin(16, 1.15, 0.55), 16 * 0.30, 1e-9)
		assert.equal(BossMultiStageRules.computeWalkEscapeMargin(16, 0.2, 0.1), 0)
		assert.equal(BossMultiStageRules.computeWalkEscapeMargin(NAN, 1, 0), 0)
		assert.equal(BossMultiStageRules.computeWalkEscapeMargin(16, HUGE, 0), 0)
		assert.equal(BossMultiStageRules.computeWalkEscapeMargin(-4, 2, 0.5, 0.3), 0)
	end)

	t.test("enforceMinDodgeGap shifts later hits forward without shrinking earlier ones", function()
		local shifted = BossMultiStageRules.enforceMinDodgeGap({ 1.0, 1.4, 2.0 }, 1.30)
		assert.near(shifted[1], 1.0, 1e-9)
		assert.near(shifted[2], 2.3, 1e-9)
		assert.near(shifted[3], 3.6, 1e-9)
		local already = BossMultiStageRules.enforceMinDodgeGap({ 0, 1.5, 3.1 })
		assert.near(already[2], 1.5, 1e-9)
		assert.near(already[3], 3.1, 1e-9)
	end)

	t.test("P065 builds a single Unblockable front cone", function()
		local plan = mustPlan("P065")
		assertHyperArmor(plan, assert)
		assert.equal(plan.resolvedVariant, "P065")
		assert.equal(#plan.stages, 1)
		local stage = plan.stages[1]
		assert.equal(stage.stage.geometry.shape, "Cone")
		assert.equal(stage.stage.geometry.radius, 15)
		assert.equal(stage.stage.geometry.halfAngleDeg, 55)
		assert.equal(stage.stage.defenseTag, "Unblockable")
		assert.equal(stage.stage.hitMode, "Instant")
		assert.near(stage.stage.lockAtServerTime, 10.55, 1e-9)
		assert.near(stage.stage.hitStartServerTime, 11.15, 1e-9)
		assert.near(stage.stage.hitEndServerTime, 11.35, 1e-9)
		assert.near(stage.damage, 115, 1e-9)
		assert.equal(stage.impactType, "Knockback")
		assert.equal(stage.knockbackDist, 10)
		assert.near(plan.recoveryEndServerTime, 12.55, 1e-9)
	end)

	t.test("P045 tutorial first cast drops residual and knockdown", function()
		local tutorial = mustPlan("P045", { isTutorialFirstCast = true })
		assert.equal(tutorial.stages[1].impactType, "Knockback")
		assert.equal(tutorial.stages[1].knockbackDist, 10)
		assert.equal(tutorial.stages[1].downDurationSec, 0)
		assert.equal(tutorial.stages[1].spawnsHazardSpec, nil)
		assert.equal(tutorial.stages[1].stage.defenseTag, "Blockable")
		assert.equal(tutorial.stages[1].stage.geometry.radius, 18)

		local normal = mustPlan("P045")
		assert.equal(normal.stages[1].impactType, "Knockdown")
		assert.equal(normal.stages[1].knockbackDist, 14)
		assert.equal(normal.stages[1].downDurationSec, 1.2)
		local hazard = normal.stages[1].spawnsHazardSpec
		assert.truthy(hazard ~= nil)
		assert.equal(hazard.hitMode, "Periodic")
		assert.equal(hazard.geometry.shape, "Circle")
		assert.equal(hazard.geometry.radius, 16)
		assert.equal(hazard.defenseTag, "Unblockable")
		assert.equal(hazard.tickIntervalSec, 0.5)
		assert.equal(hazard.persistOnCancel, true)
		assert.equal(hazard.dedupeGroup, "P045_Residual")
		assert.near(hazard.damage, 25, 1e-9)
		assert.near(hazard.hitStartTime, normal.stages[1].stage.hitStartServerTime, 1e-9)
		assert.near(hazard.expiresAt, normal.stages[1].stage.hitStartServerTime + 6.0, 1e-9)
		assert.near(normal.recoveryEndServerTime, 12.85, 1e-9)
	end)

	t.test("P041 keeps a 1.30s hit gap under extreme enrage and only the third hit knockdowns", function()
		local plan = mustPlan("P041")
		assert.equal(#plan.stages, 3)
		assert.equal(plan.stages[1].impactType, "Knockback")
		assert.equal(plan.stages[2].impactType, "Knockback")
		assert.equal(plan.stages[3].impactType, "Knockdown")
		assert.equal(plan.stages[3].downDurationSec, 1.3)
		assert.near(plan.stages[2].stage.hitStartServerTime - plan.stages[1].stage.hitStartServerTime, 1.45, 1e-9)

		local enraged = mustPlan("P041", { speedMult = 1.5 })
		local gap12 = enraged.stages[2].stage.hitStartServerTime - enraged.stages[1].stage.hitStartServerTime
		local gap23 = enraged.stages[3].stage.hitStartServerTime - enraged.stages[2].stage.hitStartServerTime
		assert.truthy(gap12 >= 1.30 - 1e-9)
		assert.truthy(gap23 >= 1.30 - 1e-9)
		local lockOffset = enraged.stages[2].stage.lockAtServerTime - enraged.stages[2].stage.startServerTime
		assert.near(lockOffset, 0.45 / 1.5, 1e-9)
		assert.near(enraged.recoveryEndServerTime, enraged.stages[3].stage.hitEndServerTime + 1.45 / 1.5, 1e-9)
	end)

	t.test("P010 uses dynamic arena reach and keeps a 1.50s two-wave gap under enrage", function()
		local one = mustPlan("P010")
		assert.equal(#one.stages, 1)
		assert.equal(one.stages[1].stage.geometry.shape, "ExpandingJumpRing")
		assert.equal(one.stages[1].stage.defenseTag, "Jump")
		assert.equal(one.stages[1].stage.hitMode, "Swept")
		local hazard = one.stages[1].spawnsHazardSpec
		assert.truthy(hazard ~= nil)
		assert.equal(hazard.ringSpeed, 32)
		assert.equal(hazard.ringStartR, 4.0)
		assert.near(hazard.ringMaxR, 79, 1e-9)
		assert.equal(hazard.dedupeGroup, "P010_Wave_1")
		assert.equal(hazard.persistOnCancel, false)

		local two = mustPlan("P010", {
			isEnraged = true,
			speedMult = 1.5,
			arenaShape = "SquareCourt",
			arenaRadius = 75,
			originX = -20,
			originZ = -20,
		})
		assert.equal(#two.stages, 2)
		local gap = two.stages[2].stage.hitStartServerTime - two.stages[1].stage.hitStartServerTime
		assert.truthy(gap >= 1.50 - 1e-9)
		assert.truthy((two.stages[1].spawnsHazardSpec :: any).ringMaxR > 135)
		assert.near(two.recoveryEndServerTime, two.stages[2].stage.hitStartServerTime + 1.65 / 1.5, 1e-9)
	end)

	t.test("P001 RingDonut has no r=21 overlap and Tail break cancels Stage 2", function()
		local plan = mustPlan("P001")
		assert.equal(plan.resolvedVariant, "P001_RingDonut")
		assert.equal(#plan.stages, 2)
		assert.equal(plan.stages[1].stage.geometry.radius, 22)
		assert.equal(plan.stages[2].stage.geometry.innerRadius, 22.5)
		assert.equal(plan.stages[2].stage.geometry.outerRadius, 38)
		assert.equal(plan.stages[2].requiresUnbrokenPart, "Tail")

		local originX, originZ = 0, 0
		local dirX, dirZ = 0, 1
		local inGap = BossPatternStageRules.isPointInGeometry(
			originX,
			originZ,
			dirX,
			dirZ,
			0,
			22.25,
			plan.stages[1].stage.geometry
		)
		local inGapDonut = BossPatternStageRules.isPointInGeometry(
			originX,
			originZ,
			dirX,
			dirZ,
			0,
			22.25,
			plan.stages[2].stage.geometry
		)
		assert.falsy(inGap)
		assert.falsy(inGapDonut)
		assert.truthy(
			BossPatternStageRules.isPointInGeometry(originX, originZ, dirX, dirZ, 0, 20, plan.stages[1].stage.geometry)
		)
		assert.falsy(
			BossPatternStageRules.isPointInGeometry(originX, originZ, dirX, dirZ, 0, 20, plan.stages[2].stage.geometry)
		)

		local broken = mustPlan("P001", { brokenParts = { Tail = true } })
		assert.equal(#broken.stages, 1)

		local filtered, removed = BossMultiStageRules.filterStagesForBrokenParts(plan, { Tail = true }, 11.35)
		assert.equal(#filtered.stages, 1)
		assert.equal(#removed, 1)
		assert.equal(removed[1], 2)

		local enraged = mustPlan("P001_RingDonut", { speedMult = 1.5 })
		local gap = enraged.stages[2].stage.hitStartServerTime - enraged.stages[1].stage.hitStartServerTime
		assert.truthy(gap >= 1.30 - 1e-9)
	end)

	t.test("P001 Cross is a single knockdown cross and invalid context is rejected", function()
		local plan = mustPlan("P001", { useCrossVariant = true })
		assert.equal(plan.resolvedVariant, "P001_Cross")
		assert.equal(#plan.stages, 1)
		assert.equal(plan.stages[1].stage.geometry.shape, "Cross")
		assert.equal(plan.stages[1].stage.geometry.length, 32)
		assert.equal(plan.stages[1].stage.geometry.width, 10)
		assert.equal(plan.stages[1].impactType, "Knockdown")
		assert.near(plan.recoveryEndServerTime, 12.90, 1e-9)

		local named = mustPlan("P001_Cross")
		assert.equal(named.resolvedVariant, "P001_Cross")

		local bad, err = BossMultiStageRules.buildCastPlan("P065", ctx({ originX = NAN }))
		assert.equal(bad, nil)
		assert.equal(err, "InvalidContext")
		local unknown, unknownErr = BossMultiStageRules.buildCastPlan("P099", ctx())
		assert.equal(unknown, nil)
		assert.equal(unknownErr, "UnknownPattern")
	end)

	t.test("P002 keeps 0.80s post-lock grace even under enrage", function()
		local plan = mustPlan("P002")
		assert.equal(#plan.stages, 1)
		assert.equal(plan.stages[1].stage.geometry.shape, "Line")
		assert.equal(plan.stages[1].stage.geometry.length, 68)
		assert.equal(plan.stages[1].stage.geometry.width, 12)
		assert.equal(plan.stages[1].stage.defenseTag, "Unblockable")
		assert.equal(plan.stages[1].stage.originRef, "BossStart")
		assert.near(plan.stages[1].stage.lockAtServerTime, 10.75, 1e-9)
		assert.near(plan.stages[1].stage.hitStartServerTime, 11.60, 1e-9)
		assert.near(plan.stages[1].damage, 145, 1e-9)
		assert.equal(plan.stages[1].impactType, "Knockdown")
		assert.equal(plan.castDamageState, "HyperArmor")
		assert.equal(plan.activeDamageState, "HyperArmor")
		assert.equal(plan.recoveryDamageState, "Vulnerable")

		local enraged = mustPlan("P002", { speedMult = 1.5 })
		local grace = enraged.stages[1].stage.hitStartServerTime - enraged.stages[1].stage.lockAtServerTime
		assert.truthy(grace >= 0.80 - 1e-9)
	end)

	t.test("P015 first cast uses 2 bursts, later casts use 5, and grace stays uncompressed", function()
		local first = mustPlan("P015", {
			isFirstCast = true,
			targetPositions = {
				{ userId = 4, x = 8, z = 1 },
				{ userId = 1, x = -3, z = 2 },
			},
		})
		assert.equal(#first.stages, 4)
		assert.equal(first.stages[1].stage.originRef, "TargetPos")
		assert.equal(first.stages[1].stage.originX, -3)
		assert.equal(first.stages[1].dedupeGroup, "P015_Burst_1")
		assert.equal(first.castDamageState, "HyperArmor")
		assert.equal(first.activeDamageState, "Vulnerable")
		assert.equal(first.recoveryDamageState, "Vulnerable")
		assert.near(first.stages[1].stage.lockAtServerTime - first.stages[1].stage.startServerTime, 0.20, 1e-9)
		assert.near(first.stages[1].stage.hitStartServerTime - first.stages[1].stage.lockAtServerTime, 1.10, 1e-9)
		assert.near(first.stages[3].stage.startServerTime - first.stages[1].stage.startServerTime, 0.90, 1e-9)

		local later = mustPlan("P015", {
			targetPositions = { { userId = 1, x = 0, z = 5 } },
			speedMult = 1.5,
		})
		assert.equal(#later.stages, 5)
		assert.near(later.stages[2].stage.startServerTime - later.stages[1].stage.startServerTime, 0.90, 1e-9)
		assert.near(later.stages[1].stage.hitStartServerTime - later.stages[1].stage.lockAtServerTime, 1.10, 1e-9)
		assert.near(later.recoveryEndServerTime, later.stages[5].stage.hitEndServerTime + 1.50 / 1.5, 1e-9)
	end)

	t.test("P036 places three non-overlapping inverted safe circles across 150-stud arena with >=1.60s gaps", function()
		local plan = mustPlan("P036", { arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75 })
		assert.equal(#plan.stages, 3)
		assert.equal(plan.stages[1].sequenceIndex, 1)
		assert.equal(plan.stages[2].sequenceIndex, 2)
		assert.equal(plan.stages[3].sequenceIndex, 3)
		assert.equal(plan.stages[1].stage.originRef, "ArenaCenter")
		assert.equal(plan.stages[1].stage.geometry.radius, 16)
		assert.equal(plan.stages[1].stage.geometry.isSafeArea, true)
		assert.equal(plan.stages[1].stage.geometry.invertHit, true)
		assert.equal(plan.stages[1].stage.geometry.dangerRadius, 75)
		assert.equal(plan.stages[3].impactType, "Knockdown")
		local function pairDist(a: any, b: any): number
			local dx = a.stage.originX - b.stage.originX
			local dz = a.stage.originZ - b.stage.originZ
			return math.sqrt(dx * dx + dz * dz)
		end
		assert.truthy(pairDist(plan.stages[1], plan.stages[2]) > 32)
		assert.truthy(pairDist(plan.stages[2], plan.stages[3]) > 32)
		assert.truthy(pairDist(plan.stages[3], plan.stages[1]) > 32)

		-- Standing inside Circle 1 is SAFE on Wave 1, HIT on Wave 2; arena center outside Circle 1 is HIT on Wave 1.
		local s1 = plan.stages[1].stage
		local s2 = plan.stages[2].stage
		assert.falsy(
			BossPatternStageRules.isPointInGeometry(
				s1.originX,
				s1.originZ,
				s1.dirX,
				s1.dirZ,
				s1.originX,
				s1.originZ,
				s1.geometry
			)
		)
		assert.truthy(
			BossPatternStageRules.isPointInGeometry(s1.originX, s1.originZ, s1.dirX, s1.dirZ, 0, 0, s1.geometry)
		)
		assert.truthy(
			BossPatternStageRules.isPointInGeometry(
				s2.originX,
				s2.originZ,
				s2.dirX,
				s2.dirZ,
				s1.originX,
				s1.originZ,
				s2.geometry
			)
		)

		local enraged = mustPlan("P036", { speedMult = 1.5, arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75 })
		local gap12 = enraged.stages[2].stage.hitStartServerTime - enraged.stages[1].stage.hitStartServerTime
		local gap23 = enraged.stages[3].stage.hitStartServerTime - enraged.stages[2].stage.hitStartServerTime
		assert.truthy(gap12 >= 1.60 - 1e-9)
		assert.truthy(gap23 >= 1.60 - 1e-9)
	end)

	t.test("P047 queues only the 35 percent 3-wave trigger and opens groggy after landing", function()
		local waves, t70, t35 = BossMultiStageRules.resolveP047Threshold(0.30, false, false)
		assert.equal(waves, 3)
		assert.truthy(t70)
		assert.truthy(t35)
		local skipped = BossMultiStageRules.resolveP047Threshold(0.30, t70, t35)
		assert.equal(skipped, nil)
		local first, first70, first35 = BossMultiStageRules.resolveP047Threshold(0.70, false, false)
		assert.equal(first, 1)
		assert.truthy(first70)
		assert.falsy(first35)

		local plan = mustPlan("P047", { p047Threshold = 35, waveCount = 3 })
		assert.equal(#plan.stages, 3)
		assert.equal(plan.castDamageState, "SuperArmorHard")
		assert.equal(plan.activeDamageState, "SuperArmorHard")
		assert.equal(plan.recoveryDamageState, "GroggyExpose")
		assert.equal(plan.stages[1].stage.defenseTag, "Jump")
		assert.equal(plan.stages[1].stage.hitMode, "Swept")
		assert.equal(plan.stages[1].spawnsHazardSpec.dedupeGroup, "P047_Wave_1")
		assert.equal(plan.stages[1].spawnsHazardSpec.persistOnCancel, false)
		local lastHit = plan.stages[3].stage.hitStartServerTime
		assert.near(plan.postLandingGroggyStartServerTime, lastHit + 0.85, 1e-9)
		assert.equal(plan.postLandingGroggyDurationSec, 3.0)
		assert.near(plan.recoveryEndServerTime, plan.postLandingGroggyStartServerTime + 3.0, 1e-9)
		assert.truthy(plan.postLandingGroggyDurationSec > 2.41)

		local enraged = mustPlan("P047", { p047Threshold = 35, speedMult = 1.5 })
		assert.equal(#enraged.stages, 3)
		local gap = enraged.stages[2].stage.hitStartServerTime - enraged.stages[1].stage.hitStartServerTime
		assert.truthy(gap >= 1.50 - 1e-9)
	end)

	t.test("P023 charges Blockable, clamps landing, and rotates a walkable Swept Cone", function()
		local plan = mustPlan("P023", { arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75, sweepDir = -1 })
		assert.equal(#plan.stages, 2)
		assert.equal(plan.stages[1].stage.defenseTag, "Blockable")
		assert.equal(plan.stages[1].stage.geometry.shape, "Line")
		assert.equal(plan.stages[1].stage.geometry.length, 22)
		assert.equal(plan.stages[1].stage.originRef, "BossStart")
		assert.equal(plan.castDamageState, "HyperArmor")
		assert.equal(plan.activeDamageState, "SuperArmorHard")
		assert.equal(plan.recoveryDamageState, "Vulnerable")
		assert.equal(plan.stages[2].stage.originRef, "BossLanding")
		assert.equal(plan.stages[2].stage.hitMode, "Swept")
		assert.equal(plan.stages[2].stage.geometry.shape, "Cone")
		assert.equal(plan.stages[2].stage.geometry.radius, 34)
		local hazard = plan.stages[2].spawnsHazardSpec
		assert.truthy(hazard ~= nil)
		assert.equal(hazard.sweepDir, -1)
		assert.equal(hazard.innerSafeRadius, 10)
		assert.equal(hazard.hitCooldownSec, 0.75)
		assert.near(hazard.angularSpeedRadPerSec, (2 * math.pi) / 4.80, 1e-9)
		assert.near(plan.stages[2].stage.hitEndServerTime - plan.stages[2].stage.hitStartServerTime, 4.80, 1e-9)
		assert.truthy(12 * hazard.angularSpeedRadPerSec < 16)

		local nearWall = mustPlan("P023", {
			originX = 0,
			originZ = 60,
			dirX = 0,
			dirZ = 1,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		local land = nearWall.stages[2].stage
		local dist = math.sqrt(land.originX * land.originX + land.originZ * land.originZ)
		assert.truthy(dist <= 55 + 1e-9)

		local enraged = mustPlan("P023", { speedMult = 1.5, arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75 })
		local gap = enraged.stages[2].stage.hitStartServerTime - enraged.stages[1].stage.hitStartServerTime
		assert.truthy(gap >= 1.30 - 1e-9)
		assert.near(enraged.stages[2].stage.hitEndServerTime - enraged.stages[2].stage.hitStartServerTime, 4.80, 1e-9)
		assert.near(enraged.stages[2].spawnsHazardSpec.angularSpeedRadPerSec, (2 * math.pi) / 4.80, 1e-9)
	end)

	t.test("P030 pizza keeps Head/Tail safe and exposes a 3.0s groggy break", function()
		local plan = mustPlan("P030", { arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75 })
		assert.equal(#plan.stages, 1)
		assert.equal(plan.stages[1].stage.originRef, "ArenaCenter")
		assert.equal(plan.stages[1].stage.geometry.shape, "Pizza")
		assert.equal(plan.stages[1].stage.geometry.sliceCount, 6)
		assert.near(plan.stages[1].stage.geometry.angleRad, -math.pi / 6, 1e-9)
		assert.equal(plan.castDamageState, "GroggyExpose")
		assert.equal(plan.activeDamageState, "SuperArmorHard")
		assert.equal(plan.groggyBreakDurationSec, 3.0)
		assert.equal(plan.groggyBreakThreshold, 800)
		assert.truthy(plan.groggyBreakDurationSec > 2.41)
		local stage = plan.stages[1].stage
		assert.falsy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 0, 20, stage.geometry))
		assert.falsy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 0, -20, stage.geometry))
		assert.truthy(
			BossPatternStageRules.isPointInGeometry(
				0,
				0,
				0,
				1,
				20 * math.sin(math.rad(60)),
				20 * math.cos(math.rad(60)),
				stage.geometry
			)
		)
	end)

	t.test("P042 drops at most two poison puddles and keeps 0.80s post-lock grace", function()
		local solo = mustPlan("P042", {
			targetPositions = { { userId = 7, x = 4, z = 5 } },
		})
		assert.equal(#solo.stages, 1)
		assert.equal(solo.stages[1].stage.originRef, "TargetPos")
		assert.equal(solo.stages[1].stage.originX, 4)
		assert.equal(solo.stages[1].dedupeGroup, "P042_Drop")
		local hazard = solo.stages[1].spawnsHazardSpec
		assert.equal(hazard.hitMode, "Periodic")
		assert.equal(hazard.groupId, "P042_Poison")
		assert.equal(hazard.dedupeGroup, "P042_PoisonTick")
		assert.equal(hazard.tickIntervalSec, 0.50)
		assert.equal(hazard.persistOnCancel, true)
		assert.near(hazard.expiresAt, hazard.hitStartTime + 12.0, 1e-9)
		assert.near(solo.stages[1].stage.hitStartServerTime - solo.stages[1].stage.lockAtServerTime, 0.80, 1e-9)

		local party = mustPlan("P042", {
			targetPositions = {
				{ userId = 4, x = 1, z = 1 },
				{ userId = 1, x = 2, z = 2 },
				{ userId = 3, x = 3, z = 3 },
				{ userId = 2, x = 8, z = 8 },
			},
		})
		assert.equal(#party.stages, 2)
		assert.equal(party.stages[1].stage.originX, 2)
		assert.equal(party.stages[2].stage.originX, 8)

		local enraged = mustPlan("P042", { speedMult = 1.5, targetPositions = { { userId = 1, x = 0, z = 4 } } })
		assert.near(enraged.stages[1].stage.hitStartServerTime - enraged.stages[1].stage.lockAtServerTime, 0.80, 1e-9)
	end)

	t.test("P051 spawns a flower and four clockwise cones with dodge gaps", function()
		local plan = mustPlan("P051", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			poisonZones = { { x = 0, z = 28, radius = 12 } },
		})
		assert.truthy(plan.flowerSpawns ~= nil)
		assert.equal(#plan.flowerSpawns, 1)
		assert.equal(#plan.stages, 4)
		assert.equal(plan.stages[1].stage.geometry.shape, "Cone")
		assert.equal(plan.stages[1].stage.geometry.radius, 28)
		assert.equal(plan.stages[4].impactType, "Knockdown")
		assert.near(plan.stages[1].stage.hitStartServerTime, 12.60, 1e-9)
		assert.near(plan.stages[2].stage.dirX, -1, 1e-9)
		assert.near(plan.stages[2].stage.dirZ, 0, 1e-9)

		local enraged = mustPlan("P051", { speedMult = 1.5, arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75 })
		assert.truthy(enraged.stages[1].stage.hitStartServerTime - 10 >= 1.73 - 1e-9)
		for index = 2, 4 do
			local gap = enraged.stages[index].stage.hitStartServerTime
				- enraged.stages[index - 1].stage.hitStartServerTime
			assert.truthy(gap >= 1.30 - 1e-9)
		end
	end)

	t.test("P056 places cover rocks, never compresses charge, and opens 50 percent groggy after the wave", function()
		local plan = mustPlan("P056", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			targetPositions = { { userId = 1, x = 0, z = 70 } },
		})
		assert.equal(#plan.stages, 1)
		assert.equal(plan.stages[1].stage.originRef, "ArenaCenter")
		assert.equal(plan.stages[1].stage.geometry.shape, "Circle")
		assert.equal(plan.stages[1].stage.geometry.radius, 75)
		assert.equal(plan.stages[1].stage.defenseTag, "Unblockable")
		assert.equal(plan.castDamageState, "SuperArmorHard")
		assert.equal(plan.activeDamageState, "SuperArmorHard")
		assert.equal(plan.recoveryDamageState, "Vulnerable")
		assert.truthy(plan.requiresCoverCheck)
		assert.equal(#plan.coverRocks, 4)
		assert.near(plan.stages[1].damage, 210, 1e-9)
		assert.equal(plan.stages[1].impactType, "Knockdown")
		local charge = plan.stages[1].stage.hitStartServerTime - 10
		assert.truthy(charge >= 4.5 - 1e-9)

		local enraged = mustPlan("P056", {
			speedMult = 1.5,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			targetPositions = { { userId = 1, x = 0, z = 70 } },
		})
		assert.near(enraged.stages[1].stage.hitStartServerTime - 10, plan.stages[1].stage.hitStartServerTime - 10, 1e-9)

		local groggy = mustPlan("P056", {
			hpRatio = 0.48,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.equal(groggy.castDamageState, "SuperArmorHard")
		assert.equal(groggy.recoveryDamageState, "GroggyExpose")
		assert.truthy(groggy.postLandingGroggyStartServerTime >= groggy.stages[1].stage.hitEndServerTime + 0.50 - 1e-9)
		assert.equal(groggy.postLandingGroggyDurationSec, 3.0)
		assert.truthy(groggy.postLandingGroggyDurationSec > 2.41)
		assert.near(groggy.recoveryEndServerTime, groggy.stages[1].stage.hitEndServerTime + 0.50 + 3.0, 1e-9)
	end)

	t.test("P048 is a jump-only two-wave ExpandingJumpRing with 1.50s gaps and no Reflect", function()
		local plan = mustPlan("P048", { arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75 })
		assert.equal(#plan.stages, 2)
		assert.equal(plan.stages[1].stage.defenseTag, "Jump")
		assert.equal(plan.stages[1].stage.hitMode, "Swept")
		assert.equal(plan.stages[1].stage.geometry.shape, "ExpandingJumpRing")
		assert.equal(plan.stages[1].spawnsHazardSpec.dedupeGroup, "P048_Wave_1")
		assert.equal(plan.stages[2].spawnsHazardSpec.dedupeGroup, "P048_Wave_2")
		assert.equal(plan.stages[1].spawnsHazardSpec.persistOnCancel, false)
		assert.equal(plan.stages[1].spawnsHazardSpec.ringSpeed, 30)
		assert.equal(plan.castDamageState, "HyperArmor")
		assert.equal(plan.activeDamageState, "HyperArmor")
		assert.equal(plan.recoveryDamageState, "Vulnerable")
		assert.truthy(plan.castDamageState ~= "Reflect")
		assert.truthy(plan.activeDamageState ~= "Reflect")
		local gap = plan.stages[2].stage.hitStartServerTime - plan.stages[1].stage.hitStartServerTime
		assert.truthy(gap >= 1.50 - 1e-9)

		local enraged = mustPlan("P048", { speedMult = 1.5, arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75 })
		local enragedGap = enraged.stages[2].stage.hitStartServerTime - enraged.stages[1].stage.hitStartServerTime
		assert.truthy(enragedGap >= 1.50 - 1e-9)
		assert.equal(enraged.activeDamageState, "HyperArmor")
	end)

	t.test("P058 tosses tracking dumbbells at non-MainTarget players and places three pillars", function()
		local solo = mustPlan("P058", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			mainTargetUserId = 1,
			targetPositions = { { userId = 1, x = 4, z = 4 } },
		})
		assert.equal(#solo.arenaPillars, 3)
		assert.equal(#solo.dumbbellSpawns, 1)
		assert.equal(solo.dumbbellSpawns[1].targetUserId, 1)
		assert.near(solo.dumbbellSpawns[1].damage, 130, 1e-9)
		assert.equal(solo.stages[1].stage.geometry.shape, "Circle")
		assert.equal(solo.stages[1].stage.geometry.radius, 12)
		assert.near(solo.stages[1].damage, 90, 1e-9)
		assert.equal(solo.stages[1].impactType, "Knockback")

		local party = mustPlan("P058", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			mainTargetUserId = 1,
			targetPositions = {
				{ userId = 1, x = 2, z = 0 },
				{ userId = 2, x = 4, z = 0 },
				{ userId = 3, x = 6, z = 0 },
			},
		})
		assert.equal(#party.dumbbellSpawns, 2)
		assert.equal(party.dumbbellSpawns[1].targetUserId, 2)
		assert.equal(party.dumbbellSpawns[2].targetUserId, 3)
	end)

	t.test("P055 star burst then whirlwind spin delays under pillar weaken and keeps dodge gaps", function()
		local plan = mustPlan("P055")
		assert.equal(#plan.stages, 2)
		assert.equal(plan.stages[1].stage.geometry.shape, "Star")
		assert.equal(plan.stages[1].stage.geometry.rayCount, 5)
		assert.equal(plan.stages[1].stage.geometry.length, 42)
		assert.equal(plan.stages[1].stage.geometry.width, 8)
		assert.truthy(BossPatternStageRules.validateGeometry(plan.stages[1].stage.geometry))
		assert.equal(plan.stages[2].stage.geometry.shape, "Circle")
		assert.equal(plan.stages[2].stage.geometry.radius, 16)
		assert.equal(plan.stages[2].stage.hitMode, "Periodic")
		assert.equal(plan.stages[2].spawnsHazardSpec.tickIntervalSec, 0.50)
		assert.equal(plan.stages[2].spawnsHazardSpec.persistOnCancel, false)
		assert.equal(plan.stages[2].spawnsHazardSpec.dedupeGroup, "P055_Spin")
		assert.equal(plan.castDamageState, "HyperArmor")
		assert.equal(plan.activeDamageState, "SuperArmorHard")
		assert.equal(plan.recoveryDamageState, "Vulnerable")

		local weakened = mustPlan("P055", { pillarWeakened = true })
		local delay = weakened.stages[2].stage.startServerTime - plan.stages[2].stage.startServerTime
		assert.near(delay, 1.80, 1e-9)

		local enraged = mustPlan("P055", { speedMult = 1.5 })
		local gap = enraged.stages[2].stage.hitStartServerTime - enraged.stages[1].stage.hitStartServerTime
		assert.truthy(gap >= 1.30 - 1e-9)
	end)

	t.test("rules module stays pure Luau with strict mode and dual-imports siblings", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau") :: string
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
		assert.truthy(string.find(code, 'loadModule("./BossPatternStageRules")', 1, true) ~= nil)
		assert.truthy(string.find(code, 'loadModule("./BossHazardRules")', 1, true) ~= nil)
		assert.truthy(string.find(code, 'loadModule("./BossCombatFSM")', 1, true) ~= nil)
		assert.truthy(string.find(code, 'loadModule("./BossGimmickRules")', 1, true) ~= nil)
	end)
end
