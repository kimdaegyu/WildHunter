--!strict

local fs = require("@lune/fs")
local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossPatternStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPatternStageRules")

local function n08Hits(plan: any, px: number, pz: number): boolean
	local stage = plan.stages[1].stage
	return BossPatternStageRules.isPointInGeometry(
		stage.originX,
		stage.originZ,
		stage.dirX,
		stage.dirZ,
		px,
		pz,
		stage.geometry
	)
end

local function n08TargetCtx(targetX: number, targetZ: number, overrides: { [string]: any }?): any
	local extra: { [string]: any } = {
		arenaShape = "Circle",
		arenaRadius = 75,
		arenaCenterX = 0,
		arenaCenterZ = 0,
		mainTargetUserId = 7,
		targetPositions = {
			{ userId = 7, x = targetX, z = targetZ },
		},
	}
	if overrides ~= nil then
		for key, value in overrides do
			extra[key] = value
		end
	end
	return extra
end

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
		assert.truthy(BossMultiStageRules.isPhase4CPattern("P046"))
		assert.truthy(BossMultiStageRules.isPhase4CPattern("P059"))
		assert.truthy(BossMultiStageRules.isPhase4CPattern("P044"))
		assert.truthy(BossMultiStageRules.isPhase4CPattern("P054"))
		assert.falsy(BossMultiStageRules.isPhase4CPattern("P055"))
		assert.falsy(BossMultiStageRules.isPhase4BPattern("P046"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P046"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P054"))
		assert.truthy(BossMultiStageRules.isPhase4DPattern("P062"))
		assert.truthy(BossMultiStageRules.isPhase4DPattern("P038"))
		assert.truthy(BossMultiStageRules.isPhase4DPattern("P028"))
		assert.truthy(BossMultiStageRules.isPhase4DPattern("P032"))
		assert.truthy(BossMultiStageRules.isPhase4DPattern("P034"))
		assert.truthy(BossMultiStageRules.isPhase4DPattern("P008"))
		assert.truthy(BossMultiStageRules.isPhase4DPattern("P014"))
		assert.falsy(BossMultiStageRules.isPhase4DPattern("P054"))
		assert.falsy(BossMultiStageRules.isPhase4CPattern("P062"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P062"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P014"))
		assert.truthy(BossMultiStageRules.isPhase5Pattern("P022"))
		assert.truthy(BossMultiStageRules.isPhase5Pattern("P031"))
		assert.truthy(BossMultiStageRules.isPhase5Pattern("P006"))
		assert.truthy(BossMultiStageRules.isPhase5Pattern("P025"))
		assert.truthy(BossMultiStageRules.isPhase5Pattern("P061"))
		assert.truthy(BossMultiStageRules.isPhase5Pattern("P035"))
		assert.falsy(BossMultiStageRules.isPhase5Pattern("P014"))
		assert.falsy(BossMultiStageRules.isPhase4DPattern("P022"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P022"))
		assert.truthy(BossMultiStageRules.isStructuredPattern("P035"))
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
		assert.equal(plan.stages[1].impactType, "Launch")
		assert.equal(plan.stages[1].knockbackDist, 38)
		assert.equal(plan.stages[1].launchHeight, 18)
		assert.equal(plan.castDamageState, "HyperArmor")
		assert.equal(plan.activeDamageState, "HyperArmor")
		assert.equal(plan.recoveryDamageState, "GroggyExpose")
		assert.near(plan.exhaustedStartServerTime :: number, 11.85 + 0.45, 1e-9)
		assert.near(plan.exhaustedDurationSec :: number, 2.40, 1e-9)

		local enraged = mustPlan("P002", { speedMult = 1.5 })
		local grace = enraged.stages[1].stage.hitStartServerTime - enraged.stages[1].stage.lockAtServerTime
		assert.truthy(grace >= 0.80 - 1e-9)

		-- Tail-broken payoff adds +0.90s stumble punish recovery and keeps GroggyExpose + Exhausted.
		local broken = mustPlan("P002", { brokenParts = { Tail = true } })
		assert.equal(broken.resolvedVariant, "P002_TailBrokenStumble")
		assert.equal(broken.recoveryDamageState, "GroggyExpose")
		assert.near(broken.recoveryEndServerTime - plan.recoveryEndServerTime, 0.90, 1e-9)
		assert.near(broken.exhaustedStartServerTime :: number, 11.85 + 0.85, 1e-9)
		assert.near(broken.exhaustedDurationSec :: number, 2.90, 1e-9)
	end)

	t.test("N05 crescent kick aligns hit window and N08 flying kick covers backstep + close/mid range", function()
		local n05 = mustPlan("N05")
		assert.near(n05.stages[1].stage.hitStartServerTime, 10.90, 1e-9)
		assert.near(n05.stages[1].stage.hitEndServerTime, 11.15, 1e-9)
		assert.near(n05.recoveryEndServerTime, 11.15 + 1.70, 1e-9)
		assert.equal(n05.stages[1].impactType, "Launch")
		assert.equal(n05.stages[1].knockbackDist, 22)
		assert.equal(n05.stages[1].launchHeight, 10)

		local n08 = mustPlan("N08")
		assert.equal(n08.stages[1].stage.geometry.shape, "Line")
		-- Fallback (no locked target): facing-axis 34-stud pounce; hitbox equals travel (no extra +6).
		assert.near(n08.stages[1].stage.geometry.length :: number, 34, 1e-6)
		assert.near(n08.stages[1].stage.geometry.width :: number, 12, 1e-6)
		assert.near(n08.stages[1].stage.hitStartServerTime, 11.20, 1e-9)
		assert.near(n08.stages[1].stage.hitEndServerTime, 11.62, 1e-9)
		assert.equal(n08.stages[1].impactType, "Knockback")
		assert.equal(n08.stages[1].knockbackDist, 10)
		assert.equal(n08.stages[1].downDurationSec, 0)
		assert.equal(n08.stages[1].launchHeight, nil)

		local n08Broken = mustPlan("N08", { brokenParts = { Tail = true } })
		assert.near(n08Broken.stages[1].stage.geometry.length :: number, 26, 1e-6)
		assert.near(n08Broken.stages[1].stage.hitStartServerTime, 11.31, 1e-9)
		assert.near(n08Broken.recoveryEndServerTime - n08Broken.stages[1].stage.hitEndServerTime, 3.10, 1e-9)
	end)

	t.test("N08 lock-time retarget hits stationary in-range targets and misses post-lock dodges", function()
		local function planAt(dist: number, broken: boolean?, originX: number?, originZ: number?): any
			return mustPlan(
				"N08",
				n08TargetCtx(0, dist, {
					originX = originX or 0,
					originZ = originZ or 0,
					brokenParts = { Tail = broken == true },
				})
			)
		end

		for _, dist in { 0, 9, 18 } do
			local plan = planAt(dist, false)
			local stage = plan.stages[1].stage
			assert.near(stage.originZ, -16, 1e-6, "backstep origin dist " .. tostring(dist))
			assert.near(stage.geometry.width :: number, 12, 1e-6)
			assert.near(stage.geometry.length :: number, stage.originZ * -1 + (plan.lockedChargeEndZ :: number), 1e-6)
			assert.truthy(n08Hits(plan, 0, dist), "stationary open-space hit at " .. tostring(dist))
			assert.falsy(n08Hits(plan, 8, dist), "post-lock side-step miss at " .. tostring(dist))
			assert.near(plan.recoveryEndServerTime - stage.hitEndServerTime, 2.70, 1e-9)
			assert.near(stage.hitStartServerTime - stage.startServerTime, 0.65, 1e-9)
		end

		-- Initial 18: lock after backstep is 34 studs away; +6 overshoot hits the 40 cap.
		local far = planAt(18, false)
		assert.near(far.stages[1].stage.geometry.length :: number, 40, 1e-6)
		assert.near(far.lockedChargeEndZ :: number, 24, 1e-6)
		assert.falsy(n08Hits(far, 0, 34), "post-lock retreat beyond travel has no phantom reach")

		-- Tail-broken cap 26: stationary 0 and 9 still hit; 18 is outside the shortened travel.
		assert.truthy(n08Hits(planAt(0, true), 0, 0), "tail-broken stationary 0")
		assert.truthy(n08Hits(planAt(9, true), 0, 9), "tail-broken stationary 9")
		local brokenFar = planAt(18, true)
		assert.near(brokenFar.stages[1].stage.geometry.length :: number, 26, 1e-6)
		assert.falsy(n08Hits(brokenFar, 0, 18), "tail-broken out-of-range 18 has no phantom extra reach")
		assert.near(
			brokenFar.stages[1].stage.hitStartServerTime - brokenFar.stages[1].stage.startServerTime,
			0.76,
			1e-9
		)
		assert.near(brokenFar.recoveryEndServerTime - brokenFar.stages[1].stage.hitEndServerTime, 3.10, 1e-9)

		-- Overlap at the backstep origin uses fallback facing and at least 8 studs of travel.
		local overlap = BossMultiStageRules.resolveN08PounceAtLock(0, -16, 0, -16, 0, 1, false, 0, 0, 75)
		assert.near(overlap.dirX, 0, 1e-9)
		assert.near(overlap.dirZ, 1, 1e-9)
		assert.near(overlap.travelDist, 8, 1e-6)
		assert.near(overlap.hitboxLength, overlap.travelDist, 1e-9)
		local overlapPlan = mustPlan("N08", n08TargetCtx(0, -16))
		assert.near(overlapPlan.stages[1].stage.geometry.length :: number, 8, 1e-6)
		assert.truthy(n08Hits(overlapPlan, 0, -16), "overlapping lock still covers the frozen point")

		-- Degenerate fallback dir becomes +Z.
		local degenerate = BossMultiStageRules.resolveN08PounceAtLock(0, 0, 0, 0, 0, 0, false, 0, 0, 75)
		assert.near(degenerate.dirX, 0, 1e-9)
		assert.near(degenerate.dirZ, 1, 1e-9)

		-- Back-wall clamp: originZ=-65 facing +Z clamps backstep inside radius 75-8.
		local backWall = mustPlan(
			"N08",
			n08TargetCtx(0, -56, {
				originZ = -65,
			})
		)
		assert.truthy(backWall.stages[1].stage.originZ >= -67.01, "back-wall backstep stays inside arena")
		assert.truthy(n08Hits(backWall, 0, -56), "stationary target after back-wall clamp is hit")

		-- Landing-wall clamp shortens travel and hitbox together.
		local landWall = mustPlan(
			"N08",
			n08TargetCtx(0, 64, {
				originZ = 55,
			})
		)
		local landStage = landWall.stages[1].stage
		assert.truthy((landWall.lockedChargeEndZ :: number) <= 67.01, "landing stays inside arena pad")
		assert.near(
			landStage.geometry.length :: number,
			(landWall.lockedChargeEndZ :: number) - landStage.originZ,
			1e-6
		)
		assert.truthy((landStage.geometry.length :: number) < 40, "wall clamp shortens travel below the open-space cap")
		assert.falsy(n08Hits(landWall, 0, 72), "beyond-wall target has no phantom extra reach")

		-- Direct resolver: normal vs tail-broken caps on a long lock distance.
		local intactCap = BossMultiStageRules.resolveN08PounceAtLock(0, -16, 0, 40, 0, 1, false, 0, 0, 75)
		assert.near(intactCap.travelDist, 40, 1e-6)
		assert.equal(intactCap.hitboxLength, intactCap.travelDist)
		local brokenCap = BossMultiStageRules.resolveN08PounceAtLock(0, -16, 0, 40, 0, 1, true, 0, 0, 75)
		assert.near(brokenCap.travelDist, 26, 1e-6)
		assert.equal(brokenCap.hitboxLength, brokenCap.travelDist)

		-- Non-finite target falls back to facing and the overlap travel floor.
		local nanTarget = BossMultiStageRules.resolveN08PounceAtLock(0, -16, NAN, 0, 1, 0, false, 0, 0, 75)
		assert.near(nanTarget.dirX, 1, 1e-9)
		assert.near(nanTarget.dirZ, 0, 1e-9)
		assert.near(nanTarget.travelDist, 8, 1e-6)
	end)

	t.test("fox strikes cover chest contact in front but preserve rear and post-lock escapes", function()
		for _, code in { "N01", "P015" } do
			local stage = mustPlan(code, n08TargetCtx(0, 30, { monsterId = 102 })).stages[1].stage
			local function hits(x, z)
				return BossPatternStageRules.isFoxContactHit(stage, 0, 4, x, z)
			end
			assert.truthy(hits(1, 9))
			assert.falsy(hits(0, 1))
			assert.falsy(hits(9, 5))
			assert.falsy(hits(0, 16))
		end
	end)

	t.test("P015 defaults to 2 bursts with 1.15s anti-chain-hit spacing and 2.95s Charge3 punish window", function()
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
		assert.near(first.stages[3].stage.startServerTime - first.stages[1].stage.startServerTime, 1.15, 1e-9)
		assert.near(first.recoveryEndServerTime, first.stages[4].stage.hitEndServerTime + 2.95, 1e-9)

		local later = mustPlan("P015", {
			burstCount = 3,
			targetPositions = { { userId = 1, x = 0, z = 5 } },
			speedMult = 1.5,
		})
		assert.equal(#later.stages, 3)
		assert.near(later.stages[2].stage.startServerTime - later.stages[1].stage.startServerTime, 1.15, 1e-9)
		local enragedDefault = mustPlan("P015", {
			isEnraged = true,
			targetPositions = { { userId = 1, x = 0, z = 5 } },
		})
		assert.equal(#enragedDefault.stages, 3)
		assert.near(later.stages[1].stage.hitStartServerTime - later.stages[1].stage.lockAtServerTime, 1.10, 1e-9)
		assert.near(later.recoveryEndServerTime, later.stages[3].stage.hitEndServerTime + 2.95 / 1.5, 1e-9)
	end)

	t.test("P065 directional variants alternate cones and weaken FlankCheck when Tail is broken", function()
		local left = mustPlan("P065", { p065Variant = "LeftSwipe" })
		local right = mustPlan("P065", { p065Variant = "RightSwipe" })
		assert.equal(left.resolvedVariant, "P065_LeftSwipe")
		assert.equal(right.resolvedVariant, "P065_RightSwipe")
		assert.truthy(left.stages[1].stage.dirX ~= right.stages[1].stage.dirX)

		local flank = mustPlan("P065", { p065Variant = "FlankCheck" })
		local flankBroken = mustPlan("P065", { p065Variant = "FlankCheck", brokenParts = { Tail = true } })
		assert.equal(flank.resolvedVariant, "P065_FlankCheck")
		assert.equal(flankBroken.resolvedVariant, "P065_FlankCheck_TailBroken")
		assert.truthy(
			(flankBroken.stages[1].stage.geometry.radius :: number) < (flank.stages[1].stage.geometry.radius :: number)
		)
		assert.near(flankBroken.recoveryEndServerTime - flank.recoveryEndServerTime, 0.50, 1e-9)
	end)

	t.test("BasicAttack builds a non-interrupting damageOnly melee swipe with no red ground telegraph", function()
		local left = mustPlan("BasicAttack", { p065Variant = "LeftSwipe" })
		local right = mustPlan("BasicAttack", { p065Variant = "RightSwipe" })
		assert.equal(left.resolvedVariant, "BasicAttack_LeftSwipe")
		assert.equal(right.resolvedVariant, "BasicAttack_RightSwipe")
		assert.equal(#left.stages, 1)
		assert.equal(left.stages[1].damageOnly, true)
		assert.equal(left.stages[1].playHitVfx, true)
		assert.equal(left.stages[1].noInterrupt, true)
		assert.equal(left.stages[1].hideTelegraph, true)
		assert.equal(left.stages[1].knockbackDist, 0)
		assert.near(left.stages[1].damage, 65, 1e-9)
	end)

	t.test("BasicAttack 6 variants deliver 0.5-3.0s fast boxing/slam tempo with escalating impact feel", function()
		local start = 10
		local jab = mustPlan("BasicAttack", { startServerTime = start, basicAttackVariant = "Jab" })
		local cross = mustPlan("BasicAttack", { startServerTime = start, basicAttackVariant = "RightCross" })
		local hook = mustPlan("BasicAttack", { startServerTime = start, basicAttackVariant = "LeftHook" })
		local oneTwo = mustPlan("BasicAttack", { startServerTime = start, basicAttackVariant = "OneTwo" })
		local slam = mustPlan("BasicAttack", { startServerTime = start, basicAttackVariant = "TwoHandSlam" })
		local oneTwoSlam = mustPlan("BasicAttack", { startServerTime = start, basicAttackVariant = "OneTwoSlam" })

		-- All 6 variants finish strictly inside the 0.5s..3.0s tempo window.
		for _, plan in { jab, cross, hook, oneTwo, slam, oneTwoSlam } do
			local dur = plan.recoveryEndServerTime - start
			assert.truthy(dur >= 0.5 and dur <= 3.0)
		end

		assert.equal(jab.resolvedVariant, "BasicAttack_Jab")
		assert.equal(#jab.stages, 1)
		assert.equal(jab.stages[1].damageOnly, true)
		assert.equal(jab.stages[1].cameraShakePreset, "Light")
		assert.truthy((jab.stages[1].hitstopSec :: number) > 0)

		assert.equal(cross.resolvedVariant, "BasicAttack_RightCross")
		assert.equal(hook.resolvedVariant, "BasicAttack_LeftHook")
		assert.equal(hook.stages[1].cameraShakePreset, "Medium")

		-- OneTwo: fast 2-hit boxing combo within 1.55s.
		assert.equal(oneTwo.resolvedVariant, "BasicAttack_OneTwo")
		assert.equal(#oneTwo.stages, 2)
		assert.near(oneTwo.stages[1].stage.hitStartServerTime - start, 0.30, 1e-9)
		assert.near(oneTwo.stages[2].stage.hitStartServerTime - start, 0.78, 1e-9)
		assert.equal(oneTwo.stages[1].damageOnly, true)
		assert.equal(oneTwo.stages[2].damageOnly, true)

		-- TwoHandSlam: heavy overhead slam with telegraph, knockback, and Medium shake.
		assert.equal(slam.resolvedVariant, "BasicAttack_TwoHandSlam")
		assert.equal(#slam.stages, 1)
		assert.equal(slam.stages[1].damageOnly, false)
		assert.equal(slam.stages[1].hideTelegraph, false)
		assert.equal(slam.stages[1].impactType, "Knockback")
		assert.truthy(slam.stages[1].knockbackDist >= 10)
		assert.equal(slam.stages[1].stage.geometry.shape, "Circle")

		-- OneTwoSlam: 3-hit combo (fast 1-2 punches -> heavy overhead slam finish within 2.75s).
		assert.equal(oneTwoSlam.resolvedVariant, "BasicAttack_OneTwoSlam")
		assert.equal(#oneTwoSlam.stages, 3)
		assert.equal(oneTwoSlam.stages[1].damageOnly, true)
		assert.equal(oneTwoSlam.stages[2].damageOnly, true)
		assert.equal(oneTwoSlam.stages[3].damageOnly, false)
		assert.equal(oneTwoSlam.stages[3].hideTelegraph, false)
		assert.equal(oneTwoSlam.stages[3].cameraShakePreset, "Heavy")
		assert.truthy(oneTwoSlam.stages[3].knockbackDist >= 12)

		-- Rotation covers all 6 variants without repeating consecutively.
		local seen: { [string]: boolean } = {}
		local prev = ""
		for i = 0, 5 do
			local v = BossMultiStageRules.pickBasicAttackVariant(i)
			assert.truthy(v ~= prev)
			seen[v] = true
			prev = v
			local timing = BossMultiStageRules.getBasicAttackTiming(v)
			assert.truthy(timing.recoveryEndSec >= 0.5 and timing.recoveryEndSec <= 3.0)
			assert.truthy(timing.postAttackDelaySec > 0)
		end
		assert.near(BossMultiStageRules.getBasicAttackTiming("Jab").postAttackDelaySec, 0.44, 1e-6)
		assert.near(BossMultiStageRules.getBasicAttackTiming("RightCross").postAttackDelaySec, 0.52, 1e-6)
		assert.near(BossMultiStageRules.getBasicAttackTiming("LeftHook").postAttackDelaySec, 0.56, 1e-6)
		assert.near(BossMultiStageRules.getBasicAttackTiming("OneTwo").postAttackDelaySec, 0.68, 1e-6)
		assert.near(BossMultiStageRules.getBasicAttackTiming("TwoHandSlam").postAttackDelaySec, 1.00, 1e-6)
		assert.near(BossMultiStageRules.getBasicAttackTiming("OneTwoSlam").postAttackDelaySec, 1.16, 1e-6)
		assert.truthy(
			BossMultiStageRules.getBasicAttackTiming("TwoHandSlam").postAttackDelaySec
				> BossMultiStageRules.getBasicAttackTiming("LeftHook").postAttackDelaySec
		)
		assert.equal(seen.Jab, true)
		assert.equal(seen.RightCross, true)
		assert.equal(seen.LeftHook, true)
		assert.equal(seen.OneTwo, true)
		assert.equal(seen.TwoHandSlam, true)
		assert.equal(seen.OneTwoSlam, true)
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
		local mild = mustPlan("P047", { p047Threshold = 35, waveCount = 3, speedMult = 1.15 })
		assert.truthy(mild.stages[2].stage.hitStartServerTime - mild.stages[2].stage.startServerTime >= 0.90 - 1e-9)
		assert.truthy(mild.stages[3].stage.hitStartServerTime - mild.stages[3].stage.startServerTime >= 0.90 - 1e-9)
	end)

	t.test("P023 charges Blockable, clamps landing, and rotates a walkable Swept Cone", function()
		local plan = mustPlan("P023", { arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75, sweepDir = -1 })
		assert.equal(#plan.stages, 2)
		assert.equal(plan.stages[1].stage.defenseTag, "Blockable")
		assert.equal(plan.stages[1].stage.geometry.shape, "Line")
		assert.equal(plan.stages[1].stage.geometry.length, 44)
		assert.equal(plan.stages[1].stage.originRef, "BossStart")
		assert.equal(plan.castDamageState, "HyperArmor")
		assert.equal(plan.activeDamageState, "SuperArmorHard")
		assert.equal(plan.recoveryDamageState, "Vulnerable")
		assert.equal(plan.stages[2].stage.originRef, "BossLanding")
		assert.equal(plan.stages[2].stage.hitMode, "Swept")
		assert.equal(plan.stages[2].stage.geometry.shape, "Cone")
		assert.equal(plan.stages[2].stage.geometry.radius, 68)
		local hazard = plan.stages[2].spawnsHazardSpec
		assert.truthy(hazard ~= nil)
		assert.equal(hazard.sweepDir, -1)
		assert.equal(hazard.innerSafeRadius, 10)
		assert.equal(hazard.hitCooldownSec, 0.75)
		assert.near(hazard.angularSpeedRadPerSec, (2 * math.pi) / 2.40, 1e-9)
		assert.near(plan.stages[2].stage.hitEndServerTime - plan.stages[2].stage.hitStartServerTime, 2.40, 1e-9)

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
		assert.near(enraged.stages[2].stage.hitEndServerTime - enraged.stages[2].stage.hitStartServerTime, 2.40, 1e-9)
		assert.near(enraged.stages[2].spawnsHazardSpec.angularSpeedRadPerSec, (2 * math.pi) / 2.40, 1e-9)
	end)

	t.test("P030 pizza keeps Left/Right safe across 12 slices and exposes a 3.0s groggy break", function()
		local plan = mustPlan("P030", { arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75 })
		assert.equal(#plan.stages, 1)
		assert.equal(plan.stages[1].stage.originRef, "ArenaCenter")
		assert.equal(plan.stages[1].stage.geometry.shape, "Pizza")
		assert.equal(plan.stages[1].stage.geometry.sliceCount, 12)
		assert.equal(plan.stages[1].stage.geometry.radius, 75)
		assert.near(plan.stages[1].stage.geometry.angleRad, -math.pi / 12, 1e-9)
		assert.equal(plan.castDamageState, "GroggyExpose")
		assert.equal(plan.activeDamageState, "SuperArmorHard")
		assert.equal(plan.groggyBreakDurationSec, 3.0)
		assert.equal(plan.groggyBreakThreshold, 800)
		assert.truthy(plan.groggyBreakDurationSec > 2.41)
		local stage = plan.stages[1].stage
		assert.falsy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 20, 0, stage.geometry))
		assert.falsy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, -20, 0, stage.geometry))
		assert.truthy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 0, 20, stage.geometry))
		assert.truthy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 0, -20, stage.geometry))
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
		assert.near(hazard.expiresAt, 10 + 600.0, 1e-9)
		assert.near(solo.stages[1].stage.lockAtServerTime - solo.stages[1].stage.startServerTime, 2.0, 1e-9)
		assert.near(solo.stages[1].stage.hitStartServerTime - solo.stages[1].stage.lockAtServerTime, 1.5, 1e-9)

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
		assert.near(enraged.stages[1].stage.hitStartServerTime - enraged.stages[1].stage.lockAtServerTime, 1.5, 1e-9)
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
		assert.equal(plan.stages[1].stage.geometry.radius, 56)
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

	t.test("P056 places cover rocks, never compresses charge, and always opens groggy after the wave", function()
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
		assert.equal(plan.recoveryDamageState, "GroggyExpose")
		assert.equal(plan.postLandingGroggyDurationSec, 5.5)
		assert.truthy(plan.requiresCoverCheck)
		assert.equal(#plan.coverRocks, 4)
		assert.near(plan.stages[1].damage, 210, 1e-9)
		assert.equal(plan.stages[1].damageMode, "MaxHpRatio")
		assert.equal(plan.stages[1].damageRatio, 0.28)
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
		assert.equal(groggy.postLandingGroggyDurationSec, 5.5)
		assert.truthy(groggy.postLandingGroggyDurationSec > 2.41)
		assert.near(groggy.recoveryEndServerTime, groggy.stages[1].stage.hitEndServerTime + 0.50 + 5.5, 1e-9)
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
		assert.equal(plan.stages[1].stage.geometry.length, 84)
		assert.equal(plan.stages[1].stage.geometry.width, 16)
		assert.truthy(BossPatternStageRules.validateGeometry(plan.stages[1].stage.geometry))
		assert.equal(plan.stages[2].stage.geometry.shape, "Circle")
		assert.equal(plan.stages[2].stage.geometry.radius, 32)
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

	t.test("P046 is a single reserved 3.0s reflect plus 4.5s exhausted recovery", function()
		local plan = mustPlan("P046")
		assert.equal(#plan.stages, 1)
		assert.equal(plan.stages[1].stage.geometry.shape, "Circle")
		assert.equal(plan.stages[1].stage.geometry.radius, 16)
		assert.equal(plan.stages[1].stage.defenseTag, "Gimmick")
		assert.equal(plan.stages[1].damage, 0)
		assert.equal(plan.castDamageState, "HyperArmor")
		assert.equal(plan.activeDamageState, "Reflect")
		assert.equal(plan.recoveryDamageState, "GroggyExpose")
		assert.near(plan.stages[1].stage.hitStartServerTime, 10.95, 1e-9)
		assert.near(plan.stages[1].stage.hitEndServerTime, 13.95, 1e-9)
		assert.near(plan.recoveryEndServerTime, 18.45, 1e-9)
		assert.near(plan.reflectWindowStartServerTime, 10.95, 1e-9)
		assert.near(plan.reflectWindowEndServerTime - plan.reflectWindowStartServerTime, 3.0, 1e-9)
		assert.equal(plan.reflectDamageRatio, 0.40)

		local enraged = mustPlan("P046", { speedMult = 1.5 })
		assert.near(enraged.reflectWindowEndServerTime - enraged.reflectWindowStartServerTime, 3.0, 1e-9)
		assert.near(enraged.recoveryEndServerTime, 18.45, 1e-9)
	end)

	t.test("P059 keeps a fixed 0.80s airborne invuln and 1.30s inner-donut-slam gaps", function()
		local plan = mustPlan("P059")
		assert.equal(#plan.stages, 3)
		assert.equal(plan.stages[1].stage.geometry.shape, "Circle")
		assert.equal(plan.stages[1].stage.geometry.radius, 18)
		assert.equal(plan.stages[2].stage.geometry.shape, "Donut")
		assert.equal(plan.stages[2].stage.geometry.innerRadius, 18.5)
		assert.equal(plan.stages[2].stage.geometry.outerRadius, 76)
		assert.equal(plan.stages[3].stage.geometry.shape, "Circle")
		assert.equal(plan.stages[3].stage.geometry.radius, 22)
		assert.near(plan.invulnWindowEndServerTime - plan.invulnWindowStartServerTime, 0.80, 1e-9)
		assert.near(plan.stages[1].stage.hitStartServerTime, plan.invulnWindowEndServerTime + 0.15, 1e-9)
		assert.equal(plan.castDamageState, "HyperArmor")
		assert.equal(plan.activeDamageState, "HyperArmor")
		assert.equal(plan.recoveryDamageState, "Vulnerable")
		assert.near(plan.recoveryEndServerTime, plan.stages[3].stage.hitEndServerTime + 1.60, 1e-9)
		for index = 2, 3 do
			local gap = plan.stages[index].stage.hitStartServerTime - plan.stages[index - 1].stage.hitStartServerTime
			assert.truthy(gap >= 1.30 - 1e-9)
		end

		local enraged = mustPlan("P059", { speedMult = 1.5 })
		assert.near(enraged.invulnWindowEndServerTime - enraged.invulnWindowStartServerTime, 0.80, 1e-9)
		for index = 2, 3 do
			local gap = enraged.stages[index].stage.hitStartServerTime
				- enraged.stages[index - 1].stage.hitStartServerTime
			assert.truthy(gap >= 1.30 - 1e-9)
		end
	end)

	t.test("P044 clone snipe keeps 0.80s post-lock grace and excludes imprisoned farthest targets", function()
		local plan = mustPlan("P044", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			targetPositions = {
				{ userId = 1, x = 4, z = 10 },
				{ userId = 2, x = 40, z = 0 },
			},
		})
		assert.equal(#plan.stages, 1)
		assert.equal(plan.stages[1].stage.geometry.shape, "Line")
		assert.equal(plan.stages[1].stage.geometry.length, 87)
		assert.equal(plan.stages[1].stage.geometry.width, 20)
		assert.equal(plan.stages[1].stage.originRef, "BossStart")
		assert.near(plan.cloneOrigin.x, -18, 1e-9)
		assert.near(plan.cloneOrigin.z, 0, 1e-9)
		assert.equal(plan.stages[1].stage.originX, plan.cloneOrigin.x)
		assert.equal(plan.stages[1].stage.originZ, plan.cloneOrigin.z)
		assert.equal(plan.castDamageState, "HyperArmor")
		assert.equal(plan.activeDamageState, "HyperArmor")
		assert.equal(plan.recoveryDamageState, "GroggyExpose")
		assert.truthy(plan.exhaustedStartServerTime ~= nil and (plan.exhaustedDurationSec :: number) >= 1.15)
		local grace = plan.stages[1].stage.hitStartServerTime - plan.stages[1].stage.lockAtServerTime
		assert.truthy(grace >= 0.80 - 1e-9)
		assert.near(plan.recoveryEndServerTime, plan.stages[1].stage.hitEndServerTime + 1.40, 1e-9)

		local prison = {
			prisonId = 1,
			trappedUserId = 2,
			x = 40,
			z = 0,
			radius = 9,
			weakWallX = 31,
			weakWallZ = 0,
			hp = 80,
			maxHp = 80,
			broken = false,
			detonateAt = 20,
		}
		local excluded = mustPlan("P044", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			activePrisons = { prison },
			targetPositions = {
				{ userId = 1, x = 4, z = 10 },
				{ userId = 2, x = 40, z = 0 },
			},
		})
		assert.truthy(plan.stages[1].stage.dirZ < 0.05)
		assert.truthy(excluded.stages[1].stage.dirZ > 0.2)

		local enraged = mustPlan("P044", { speedMult = 1.5, arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75 })
		local enragedGrace = enraged.stages[1].stage.hitStartServerTime - enraged.stages[1].stage.lockAtServerTime
		assert.truthy(enragedGrace >= 0.80 - 1e-9)

		local edge = mustPlan("P044", {
			originX = 70,
			originZ = 0,
			dirX = 1,
			dirZ = 0,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		local cloneDist = math.sqrt(edge.cloneOrigin.x * edge.cloneOrigin.x + edge.cloneOrigin.z * edge.cloneOrigin.z)
		assert.truthy(cloneDist <= 75 - 8 + 1e-6)
	end)

	t.test("N06 and P002_Magma provide default post-charge Exhausted GroggyExpose and flag wall impacts", function()
		local n06Open = mustPlan("N06", {
			originX = 0,
			originZ = 0,
			dirX = 0,
			dirZ = 1,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.equal(n06Open.recoveryDamageState, "GroggyExpose")
		assert.truthy(n06Open.exhaustedStartServerTime ~= nil and (n06Open.exhaustedDurationSec :: number) >= 1.4)
		assert.falsy(n06Open.chargeHitsWall)

		local n06Wall = mustPlan("N06", {
			originX = 0,
			originZ = 50,
			dirX = 0,
			dirZ = 1,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.truthy(n06Wall.chargeHitsWall)

		local magmaOpen = mustPlan("P002_Magma", {
			originX = 0,
			originZ = 0,
			dirX = 0,
			dirZ = 1,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.equal(magmaOpen.recoveryDamageState, "GroggyExpose")
		assert.truthy(magmaOpen.exhaustedStartServerTime ~= nil and (magmaOpen.exhaustedDurationSec :: number) >= 1.4)
		assert.falsy(magmaOpen.chargeHitsWall)

		local magmaWall = mustPlan("P002_Magma", {
			originX = 0,
			originZ = 30,
			dirX = 0,
			dirZ = 1,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.truthy(magmaWall.chargeHitsWall)
	end)

	t.test("P054 traps one target, points the weak wall inward, and never compresses the 3.5s charge", function()
		local solo = mustPlan("P054", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			mainTargetUserId = 1,
			targetPositions = { { userId = 1, x = 20, z = 0 } },
		})
		assert.equal(#solo.stages, 1)
		assert.equal(solo.stages[1].stage.originRef, "TargetPos")
		assert.equal(solo.stages[1].stage.geometry.shape, "Circle")
		assert.equal(solo.stages[1].stage.geometry.radius, 10)
		assert.equal(solo.prisonSpawn.targetUserId, 1)
		assert.near(solo.prisonSpawn.x, 20, 1e-9)
		assert.near(solo.prisonSpawn.weakDirX, -1, 1e-9)
		assert.near(solo.prisonSpawn.weakDirZ, 0, 1e-9)
		assert.near(solo.prisonSpawn.detonateAt, 13.5, 1e-9)
		assert.near(solo.stages[1].stage.hitStartServerTime, solo.prisonSpawn.detonateAt, 1e-9)
		assert.near(solo.stages[1].stage.lockAtServerTime, 10.20, 1e-9)
		assert.equal(solo.castDamageState, "SuperArmorHard")
		assert.equal(solo.activeDamageState, "SuperArmorHard")
		assert.equal(solo.recoveryDamageState, "Vulnerable")
		assert.near(solo.prisonSpawn.wallHp, 4, 1e-9)
		assert.equal(solo.stages[1].impactType, "Stun")
		assert.equal(solo.stages[1].stunDurationSec, 5.0)
		assert.near(solo.recoveryEndServerTime, solo.stages[1].stage.hitEndServerTime + 1.50, 1e-9)

		local party = mustPlan("P054", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			mainTargetUserId = 1,
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = 0, z = 18 },
			},
		})
		assert.equal(party.prisonSpawn.targetUserId, 2)

		local enraged = mustPlan("P054", {
			speedMult = 1.5,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			targetPositions = { { userId = 1, x = 20, z = 0 } },
		})
		assert.near(enraged.prisonSpawn.detonateAt, 13.5, 1e-9)
		assert.near(enraged.stages[1].stage.hitStartServerTime, 13.5, 1e-9)

		local empty = mustPlan("P054", { arenaCenterX = 0, arenaCenterZ = 0, arenaRadius = 75 })
		assert.equal(empty.prisonSpawn.targetUserId, 0)
		assert.near(empty.prisonSpawn.x, 0, 1e-9)
		assert.near(empty.prisonSpawn.z, 14, 1e-9)
	end)

	t.test("Phase 4D plans cover V-wedge, chain, boomerang, spear, gaze, and safe dome", function()
		local rhino = mustPlan("P062", {
			originX = 70,
			originZ = 0,
			dirX = 1,
			dirZ = 0,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.equal(#rhino.stages, 2)
		assert.equal(rhino.stages[1].stage.geometry.shape, "Line")
		assert.equal(rhino.stages[1].stage.geometry.length, 68)
		assert.equal(rhino.stages[1].stage.geometry.width, 24)
		assert.equal(rhino.stages[2].stage.geometry.shape, "Pizza")
		assert.equal(rhino.stages[2].stage.geometry.sliceCount, 12)
		assert.equal(rhino.stages[2].stage.geometry.radius, 60)
		assert.falsy(rhino.stages[2].stage.geometry.activeMask[1])
		assert.falsy(rhino.stages[2].stage.geometry.activeMask[2])
		for sliceIndex = 3, 12 do
			assert.truthy(rhino.stages[2].stage.geometry.activeMask[sliceIndex])
		end
		assert.truthy(rhino.stages[2].stage.dirX < 0)
		assert.equal(rhino.castDamageState, "HyperArmor")
		assert.equal(rhino.activeDamageState, "HyperArmor")
		local enragedRhino = mustPlan("P062", {
			speedMult = 1.5,
			originX = 70,
			dirX = 1,
			dirZ = 0,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.truthy(
			enragedRhino.stages[2].stage.hitStartServerTime - enragedRhino.stages[1].stage.hitStartServerTime
				>= 1.30 - 1e-9
		)

		local sweep = mustPlan("P038", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.equal(#sweep.stages, 2)
		assert.equal(sweep.stages[1].stage.geometry.shape, "Cone")
		assert.equal(sweep.stages[1].stage.geometry.radius, 46)
		assert.equal(sweep.stages[1].stage.geometry.halfAngleDeg, 135)
		assert.near(sweep.stages[2].stage.dirX, 0, 1e-9)
		assert.near(sweep.stages[2].stage.dirZ, -1, 1e-9)
		assert.truthy(sweep.safeDomeSpawn ~= nil)
		assert.equal(sweep.safeDomeSpawn.radius, 12)
		assert.near(sweep.safeDomeSpawn.expiresAt, 14.4, 1e-9)
		assert.equal(sweep.activeDamageState, "SuperArmorHard")
		local enragedSweep = mustPlan("P038", { speedMult = 1.5, arenaRadius = 75, arenaCenterX = 0, arenaCenterZ = 0 })
		assert.truthy(
			enragedSweep.stages[2].stage.hitStartServerTime - enragedSweep.stages[1].stage.hitStartServerTime
				>= 1.30 - 1e-9
		)

		local chain = mustPlan("P028", {
			targetPositions = {
				{ userId = 3, x = 4, z = 0 },
				{ userId = 1, x = 8, z = 0 },
				{ userId = 2, x = 12, z = 0 },
			},
		})
		assert.equal(chain.stages[1].damage, 0)
		assert.equal(chain.stages[1].stage.defenseTag, "Gimmick")
		assert.equal(chain.stages[1].stage.geometry.radius, 16)
		assert.equal(chain.chainTetherSpawn.userIds[1], 1)
		assert.equal(chain.chainTetherSpawn.userIds[2], 2)
		assert.equal(#chain.chainTetherSpawn.userIds, 3)
		assert.near(chain.chainTetherSpawn.expiresAt, 23.5, 1e-9)
		local enragedChain = mustPlan("P028", { speedMult = 1.5, targetPositions = { { userId = 1, x = 0, z = 0 } } })
		assert.near(enragedChain.chainTetherSpawn.expiresAt, 23.5, 1e-9)
		assert.equal(#enragedChain.chainTetherSpawn.userIds, 1)

		local boom = mustPlan("P032")
		assert.equal(#boom.stages, 6)
		assert.equal(boom.stages[1].dedupeGroup, "P032_Out")
		assert.equal(boom.stages[4].dedupeGroup, "P032_Ret")
		assert.equal(boom.stages[4].damageRatio, 0.30)
		assert.equal(boom.activeDamageState, "Vulnerable")
		assert.near(boom.stages[4].stage.hitStartServerTime - boom.stages[1].stage.hitStartServerTime, 2.0, 1e-9)
		local enragedBoom = mustPlan("P032", { speedMult = 1.5 })
		assert.near(
			enragedBoom.stages[4].stage.hitStartServerTime - enragedBoom.stages[1].stage.hitStartServerTime,
			2.0,
			1e-9
		)

		local spear = mustPlan("P034", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			targetPositions = {
				{ userId = 1, x = 0, z = 0 },
				{ userId = 2, x = 4, z = 0 },
				{ userId = 3, x = 8, z = 0 },
			},
		})
		assert.equal(spear.spearBarrierSpawn.hitsRequired, 18)
		assert.near(spear.spearBarrierSpawn.expiresAt, 16, 1e-9)
		assert.equal(spear.stages[1].stage.originRef, "ArenaCenter")
		assert.equal(spear.activeDamageState, "Invulnerable")
		assert.near(spear.invulnWindowEndServerTime, 16, 1e-9)
		local soloSpear = mustPlan("P034", { targetPositions = { { userId = 1, x = 0, z = 0 } } })
		assert.equal(soloSpear.spearBarrierSpawn.hitsRequired, 6)
		local enragedSpear = mustPlan("P034", { speedMult = 1.5, targetPositions = { { userId = 1, x = 0, z = 0 } } })
		assert.near(enragedSpear.spearBarrierSpawn.expiresAt, 16, 1e-9)

		local gaze = mustPlan("P008")
		assert.equal(gaze.gazeCheck.mode, "LookAway")
		assert.near(gaze.gazeCheck.checkAtServerTime, 12, 1e-9)
		assert.equal(gaze.stages[1].stage.defenseTag, "Gimmick")
		local lookAt = mustPlan("P008", { gazeMode = "LookAt", speedMult = 1.5 })
		assert.equal(lookAt.gazeCheck.mode, "LookAt")
		assert.near(lookAt.gazeCheck.checkAtServerTime, 12, 1e-9)

		local dome = mustPlan("P014", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.equal(dome.safeDomeSpawn.radius, 12)
		assert.near(dome.stages[1].stage.hitStartServerTime, 14.5, 1e-9)
		assert.equal(dome.stages[1].stage.originRef, "ArenaCenter")
		assert.equal(dome.activeDamageState, "Invulnerable")
		local enragedDome = mustPlan("P014", { speedMult = 1.5, arenaRadius = 75, arenaCenterX = 0, arenaCenterZ = 0 })
		assert.near(enragedDome.stages[1].stage.hitStartServerTime, 14.5, 1e-9)
		assert.near(enragedDome.invulnWindowEndServerTime, 14.5, 1e-9)
	end)

	t.test("Phase 5 plans cover braziers, boomerangs, leap slam, shrink, clones, and climax", function()
		local frost = mustPlan("P022", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.equal(#frost.stages, 1)
		assert.equal(frost.stages[1].stage.geometry.shape, "Circle")
		assert.equal(frost.stages[1].stage.geometry.radius, 22)
		assert.equal(frost.stages[1].stage.defenseTag, "Unblockable")
		assert.equal(#frost.brazierSpawns, 3)
		assert.equal(frost.brazierSpawns[1].radius, 12)
		assert.truthy(frost.brazierSpawns[1].lit)
		assert.equal(frost.castDamageState, "HyperArmor")
		assert.equal(frost.activeDamageState, "HyperArmor")
		assert.near(frost.stages[1].damage, 115, 1e-9)
		local enragedFrost = mustPlan("P022", { speedMult = 1.5, arenaRadius = 75, arenaCenterX = 0, arenaCenterZ = 0 })
		assert.equal(#enragedFrost.brazierSpawns, 3)

		local partyBoom = mustPlan("P031", {
			targetPositions = {
				{ userId = 3, x = 4, z = 0 },
				{ userId = 1, x = 8, z = 0 },
				{ userId = 2, x = 12, z = 0 },
			},
		})
		assert.equal(#partyBoom.crossBoomerangSpawns, 2)
		assert.equal(partyBoom.crossBoomerangSpawns[1].targetUserId, 1)
		assert.equal(partyBoom.crossBoomerangSpawns[2].targetUserId, 2)
		assert.near(partyBoom.crossBoomerangSpawns[1].expiresAt, 26, 1e-9)
		assert.equal(partyBoom.stages[1].stage.geometry.radius, 14)
		assert.near(partyBoom.stages[1].damage, 90, 1e-9)
		local soloBoom = mustPlan("P031", {
			targetPositions = { { userId = 7, x = 6, z = 0 } },
		})
		assert.equal(#soloBoom.crossBoomerangSpawns, 1)
		assert.equal(soloBoom.crossBoomerangSpawns[1].targetUserId, 7)

		local leap = mustPlan("P006", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.equal(#leap.stages, 2)
		assert.equal(leap.stages[1].stage.defenseTag, "Blockable")
		assert.equal(leap.stages[1].stage.geometry.shape, "Circle")
		assert.equal(leap.stages[1].stage.geometry.radius, 44)
		assert.equal(leap.stages[2].stage.defenseTag, "Jump")
		assert.equal(leap.stages[2].stage.geometry.shape, "ExpandingJumpRing")
		assert.equal(leap.stages[2].stage.geometry.radius, 5)
		assert.near(leap.invulnWindowEndServerTime - leap.invulnWindowStartServerTime, 0.70, 1e-9)
		assert.near(leap.stages[1].stage.hitStartServerTime, leap.invulnWindowEndServerTime + 0.20, 1e-9)
		assert.near(leap.stages[2].stage.hitStartServerTime - leap.stages[1].stage.hitStartServerTime, 1.35, 1e-9)
		assert.equal(leap.stages[2].spawnsHazardSpec.ringSpeed, 48)
		local enragedLeap = mustPlan("P006", { speedMult = 1.5, arenaRadius = 75, arenaCenterX = 0, arenaCenterZ = 0 })
		assert.near(enragedLeap.invulnWindowEndServerTime - enragedLeap.invulnWindowStartServerTime, 0.70, 1e-9)
		assert.truthy(
			enragedLeap.stages[2].stage.hitStartServerTime - enragedLeap.stages[1].stage.hitStartServerTime
				>= 1.35 - 1e-9
		)

		local shrink = mustPlan("P025", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.equal(shrink.stages[1].stage.geometry.shape, "Circle")
		assert.equal(shrink.stages[1].stage.geometry.radius, 22)
		assert.equal(shrink.stages[1].damage, 0)
		assert.equal(shrink.stages[1].stage.originRef, "ArenaCenter")
		assert.near(shrink.frostShrinkStartServerTime, 11.4, 1e-9)
		assert.equal(shrink.castDamageState, "SuperArmorHard")
		assert.equal(shrink.activeDamageState, "SuperArmorHard")
		local enragedShrink =
			mustPlan("P025", { speedMult = 1.5, arenaRadius = 75, arenaCenterX = 0, arenaCenterZ = 0 })
		assert.near(enragedShrink.frostShrinkStartServerTime, 11.4, 1e-9)
		assert.near(enragedShrink.stages[1].stage.hitStartServerTime, 11.4, 1e-9)

		local clones = mustPlan("P061", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.equal(clones.p061CloneCount, 3)
		assert.equal(#clones.stages, 3)
		assert.equal(clones.stages[1].stage.originRef, "ArenaCenter")
		assert.equal(clones.stages[3].impactType, "Knockdown")
		assert.truthy(clones.movingSafeRing ~= nil)
		assert.equal(clones.movingSafeRing.ringRadius, 13)
		assert.near(clones.movingSafeRing.expiresAt, 15.8, 1e-9)
		assert.equal(clones.castDamageState, "SuperArmorHard")
		assert.equal(clones.activeDamageState, "HyperArmor")
		for index = 2, 3 do
			local gap = clones.stages[index].stage.hitStartServerTime
				- clones.stages[index - 1].stage.hitStartServerTime
			assert.truthy(gap >= 1.30 - 1e-9)
		end
		local tailBroken = mustPlan("P061", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			brokenParts = { Tail = true },
		})
		assert.equal(tailBroken.p061CloneCount, 1)
		assert.equal(#tailBroken.stages, 1)
		assert.equal(tailBroken.stages[1].impactType, "Knockdown")
		local enragedClones = mustPlan("P061", {
			speedMult = 1.5,
			arenaRadius = 75,
			arenaCenterX = 0,
			arenaCenterZ = 0,
		})
		assert.equal(#enragedClones.stages, 3)
		assert.truthy(
			enragedClones.stages[2].stage.hitStartServerTime - enragedClones.stages[1].stage.hitStartServerTime
				>= 1.30 - 1e-9
		)

		local climax = mustPlan("P035", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
		})
		assert.equal(#climax.stages, 2)
		assert.equal(climax.stages[1].stage.geometry.shape, "Line")
		assert.equal(climax.stages[1].stage.geometry.length, 68)
		assert.equal(climax.stages[1].stage.geometry.width, 24)
		assert.equal(climax.stages[1].stage.hitMode, "Periodic")
		assert.equal(climax.stages[1].damageMode, "MaxHpRatio")
		assert.equal(climax.stages[1].damageRatio, 0.10)
		assert.equal(climax.stages[1].damage, 0)
		assert.equal(climax.stages[1].spawnsHazardSpec.damage, 0)
		assert.equal(climax.stages[2].stage.geometry.shape, "ExpandingJumpRing")
		assert.equal(climax.stages[2].stage.defenseTag, "Jump")
		assert.equal(climax.stages[2].spawnsHazardSpec.ringSpeed, 64)
		assert.equal(climax.stages[2].damageMode, "MaxHpRatio")
		assert.equal(climax.stages[2].damageRatio, 0.35)
		assert.truthy(
			climax.stages[1].stage.hitStartServerTime - climax.stages[1].stage.lockAtServerTime >= 0.80 - 1e-9
		)
		assert.truthy(
			climax.stages[1].stage.hitEndServerTime <= climax.stages[2].stage.hitStartServerTime - 0.15 + 1e-9
		)
		assert.truthy(
			climax.stages[2].stage.hitStartServerTime - climax.stages[1].stage.hitStartServerTime >= 1.30 - 1e-9
		)
		assert.equal(climax.recoveryDamageState, "GroggyExpose")
		assert.equal(climax.postLandingGroggyDurationSec, 3.0)
		assert.near(climax.postLandingGroggyStartServerTime, climax.stages[2].stage.hitEndServerTime + 0.85, 1e-9)
		assert.near(climax.recoveryEndServerTime, climax.postLandingGroggyStartServerTime + 3.0, 1e-9)
		local enragedClimax =
			mustPlan("P035", { speedMult = 1.5, arenaRadius = 75, arenaCenterX = 0, arenaCenterZ = 0 })
		assert.truthy(
			enragedClimax.stages[2].stage.hitStartServerTime - enragedClimax.stages[1].stage.hitStartServerTime
				>= 1.30 - 1e-9
		)
		assert.equal(enragedClimax.postLandingGroggyDurationSec, 3.0)
		assert.equal(enragedClimax.recoveryDamageState, "GroggyExpose")
		local gapSlam = mustPlan("P066_LeapSlam", {
			leapSlamRadius = 18,
			mainTargetUserId = 1,
			targetPositions = { { userId = 1, x = 0, z = 26 } },
		})
		assert.equal(#gapSlam.stages, 1)
		assert.equal(gapSlam.stages[1].stage.originRef, "TargetPos")
		assert.equal(gapSlam.stages[1].stage.geometry.shape, "Circle")
		assert.equal(gapSlam.stages[1].stage.geometry.radius, 18)
		assert.near(gapSlam.leapArcEndServerTime - gapSlam.leapArcStartServerTime, 0.70, 1e-9)
		assert.equal(gapSlam.leapPeakHeight, 14)
	end)

	t.test("BasicAttack variants never attach P036 3D sequenceIndex badges", function()
		for _, variant in BossMultiStageRules.BASIC_ATTACK_ROTATION do
			local plan = BossMultiStageRules.buildCastPlan("BasicAttack", {
				resetSeq = 1,
				castId = 1,
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				startServerTime = 10,
				baseDamage = 100,
				speedMult = 1,
				basicAttackVariant = variant,
			})
			assert.truthy(plan ~= nil, variant)
			for _, stageBp in (plan :: any).stages do
				assert.equal(stageBp.sequenceIndex, nil, variant .. " stage " .. tostring(stageBp.stageId))
			end
		end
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
	t.test("neutral melee and heavy stages broadcast their telegraphs", function()
		for _, code in { "N01", "N02", "N03", "N04", "N05", "N08" } do
			local plan = mustPlan(code)
			assert.truthy(#plan.stages > 0)
			for _, blueprint in plan.stages do
				assert.truthy(blueprint.hideTelegraph ~= true, code)
			end
		end
	end)

	t.test("B6-B8 neutral attacks use Small and Medium burst recovery windows", function()
		local function recovery(code: string, monsterId: number, broken: boolean?): number
			local plan = mustPlan(code, { monsterId = monsterId, brokenParts = { Tail = broken == true } })
			return plan.recoveryEndServerTime - plan.stages[#plan.stages].stage.hitEndServerTime
		end
		assert.near(recovery("N01", 108), 1.40, 1e-9)
		assert.near(recovery("N04", 108), 1.50, 1e-9)
		for _, case in
			{
				{ "N03", 106, 2.80, 3.30 },
				{ "N03", 107, 2.80, 3.30 },
				{ "N06", 107, 2.70, 3.20 },
				{ "N07", 106, 2.70, 3.20 },
				{ "N08", 108, 2.70, 3.10 },
			}
		do
			local intact = recovery(case[1], case[2])
			assert.truthy(intact >= 2.6 and intact <= 3.2, case[1])
			assert.near(intact, case[3], 1e-9)
			assert.near(recovery(case[1], case[2], true), case[4], 1e-9)
			assert.truthy(mustPlan(case[1], { monsterId = case[2] }).syncFsmTiming)
		end
		-- Other floors keep their own tuning.
		assert.near(recovery("N03", 104), 2.10, 1e-9)
		assert.near(recovery("N04", 103), 1.60, 1e-9)
	end)

	t.test("P058 spawns dumbbells behind the boss and arms them after 1.5s", function()
		local plan = mustPlan("P058", {
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			mainTargetUserId = 1,
			targetPositions = {
				{ userId = 1, x = 0, z = 6 },
				{ userId = 2, x = 2, z = 6 },
				{ userId = 3, x = -2, z = 6 },
			},
		})
		assert.equal(#plan.dumbbellSpawns, 2)
		assert.near(plan.dumbbellSpawns[1].z, -6, 1e-9)
		for _, spawn in plan.dumbbellSpawns do
			assert.truthy(spawn.z < 0)
			assert.near(math.sqrt(spawn.x * spawn.x + spawn.z * spawn.z), 6, 1e-9)
			assert.near(spawn.armedAt, 11.5, 1e-9)
		end
		local copied = BossMultiStageRules.filterStagesForBrokenParts(plan, {}) :: any
		assert.near(copied.dumbbellSpawns[1].armedAt, 11.5, 1e-9)
	end)

	t.test("P046 opens a 4.5s GroggyExpose window when reflect ends", function()
		local plan = BossMultiStageRules.filterStagesForBrokenParts(mustPlan("P046"), {}) :: any
		assert.equal(plan.damageStateOverride, "GroggyExpose")
		assert.near(plan.exhaustedStartServerTime, plan.reflectWindowEndServerTime, 1e-9)
		assert.equal(plan.exhaustedDurationSec, 4.5)
	end)

	t.test("identity or invalid multipliers keep baseline N06 and P044_Hyper timings", function()
		local function snapshot(plan: any): { number }
			local stage = plan.stages[1].stage
			return {
				stage.hitStartServerTime,
				stage.hitEndServerTime,
				plan.recoveryEndServerTime,
				stage.geometry.width or 0,
				stage.geometry.length or 0,
			}
		end
		local baseline = snapshot(mustPlan("N06", { arenaRadius = 75, arenaCenterX = 0, arenaCenterZ = 0 }))
		for _, bad in { 1, 0, -2, NAN, HUGE, -HUGE } do
			local plan = mustPlan("N06", {
				arenaRadius = 75,
				arenaCenterX = 0,
				arenaCenterZ = 0,
				neutralSpeedMult = bad,
				patternCastSpeedMult = bad,
				chargeWidthMult = bad,
				chargeSpeedMult = bad,
				recoveryMult = bad,
			})
			local got = snapshot(plan)
			for i = 1, #baseline do
				assert.near(got[i], baseline[i], 1e-9)
			end
		end
		local hyper = mustPlan("P044_Hyper", { monsterId = 115 })
		assert.near(hyper.stages[2].stage.hitStartServerTime - hyper.stages[1].stage.hitStartServerTime, 1.35, 1e-9)
		assert.equal(hyper.exhaustedDurationSec, 2.50)
		local hyperBad = mustPlan("P044_Hyper", {
			monsterId = 115,
			patternCastSpeedMult = NAN,
			recoveryMult = 0,
			chargeWidthMult = 2,
			chargeSpeedMult = 2,
		})
		assert.near(
			hyperBad.stages[2].stage.hitStartServerTime - hyperBad.stages[1].stage.hitStartServerTime,
			1.35,
			1e-9
		)
		assert.equal(hyperBad.exhaustedDurationSec, 2.50)
		assert.equal(hyperBad.stages[1].stage.geometry.width, 20.0)
	end)

	t.test("isolated multipliers change only their intended N06 or cast segment and honor floors", function()
		local n03 = mustPlan("N03")
		local n03Fast = mustPlan("N03", { neutralSpeedMult = 2 })
		assert.near(n03Fast.stages[1].stage.hitStartServerTime - 10, 0.65, 1e-9)
		assert.near(
			n03Fast.recoveryEndServerTime - n03Fast.stages[1].stage.hitEndServerTime,
			n03.recoveryEndServerTime - n03.stages[1].stage.hitEndServerTime,
			1e-9
		)
		local n03Cast = mustPlan("N03", { patternCastSpeedMult = 2 })
		assert.near(n03Cast.stages[1].stage.hitStartServerTime, n03.stages[1].stage.hitStartServerTime, 1e-9)

		local n06 = mustPlan("N06", { arenaRadius = 75, arenaCenterX = 0, arenaCenterZ = 0 })
		local wide = mustPlan("N06", {
			arenaRadius = 75,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			chargeWidthMult = 1.3,
		})
		assert.near(wide.stages[1].stage.geometry.width, 14.3, 1e-9)
		assert.near(wide.stages[1].stage.hitEndServerTime, n06.stages[1].stage.hitEndServerTime, 1e-9)
		assert.near(wide.recoveryEndServerTime - wide.stages[1].stage.hitEndServerTime, 1.80, 1e-9)

		local fastCharge = mustPlan("N06", {
			arenaRadius = 75,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			chargeSpeedMult = 2,
		})
		assert.near(fastCharge.stages[1].stage.hitStartServerTime, n06.stages[1].stage.hitStartServerTime, 1e-9)
		assert.near(
			fastCharge.stages[1].stage.hitEndServerTime - fastCharge.stages[1].stage.hitStartServerTime,
			0.275,
			1e-9
		)
		assert.near(
			fastCharge.recoveryEndServerTime - fastCharge.stages[1].stage.hitEndServerTime,
			n06.recoveryEndServerTime - n06.stages[1].stage.hitEndServerTime,
			1e-9
		)
		assert.truthy((fastCharge.exhaustedDurationSec :: number) >= 1.40 - 1e-9)

		local longRecover = mustPlan("N06", {
			arenaRadius = 75,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			recoveryMult = 2,
		})
		assert.near(longRecover.stages[1].stage.hitStartServerTime, n06.stages[1].stage.hitStartServerTime, 1e-9)
		assert.near(longRecover.recoveryEndServerTime - longRecover.stages[1].stage.hitEndServerTime, 3.60, 1e-9)

		local shortRecover = mustPlan("N01", { recoveryMult = 0.5 })
		local n01 = mustPlan("N01")
		assert.near(
			shortRecover.recoveryEndServerTime - shortRecover.stages[2].stage.hitEndServerTime,
			n01.recoveryEndServerTime - n01.stages[2].stage.hitEndServerTime,
			1e-9
		)
		assert.truthy(shortRecover.recoveryEndServerTime - shortRecover.stages[2].stage.hitEndServerTime >= 1.40 - 1e-9)

		local p065 = mustPlan("P065")
		local p065Fast = mustPlan("P065", { patternCastSpeedMult = 2 })
		assert.truthy(p065Fast.stages[1].stage.hitStartServerTime < p065.stages[1].stage.hitStartServerTime)
		assert.truthy(p065Fast.stages[1].stage.hitStartServerTime - 10 >= 0.45 - 1e-9)
		assert.near(
			p065Fast.recoveryEndServerTime - p065Fast.stages[1].stage.hitEndServerTime,
			p065.recoveryEndServerTime - p065.stages[1].stage.hitEndServerTime,
			1e-9
		)
		local p065Neutral = mustPlan("P065", { neutralSpeedMult = 2 })
		assert.near(p065Neutral.stages[1].stage.hitStartServerTime, p065.stages[1].stage.hitStartServerTime, 1e-9)

		local n09 = mustPlan("N09", { arenaRadius = 75, arenaCenterX = 0, arenaCenterZ = 0 })
		local n09Fast = mustPlan("N09", {
			arenaRadius = 75,
			arenaCenterX = 0,
			arenaCenterZ = 0,
			neutralSpeedMult = 2,
		})
		assert.near(n09Fast.stages[1].stage.hitStartServerTime - 10, 0.90, 1e-9)
		assert.equal(n09Fast.stages[1].spawnsHazardSpec.ringSpeed, n09.stages[1].spawnsHazardSpec.ringSpeed)

		local n08 = mustPlan("N08")
		assert.truthy(n08.stages[1].stage.hitStartServerTime - n08.stages[1].stage.startServerTime >= 0.65 - 1e-9)
		local n08Fast = mustPlan("N08", { neutralSpeedMult = 2 })
		assert.truthy(
			n08Fast.stages[1].stage.hitStartServerTime - n08Fast.stages[1].stage.startServerTime >= 0.65 - 1e-9
		)

		local hyperFast = mustPlan("P044_Hyper", { monsterId = 115, patternCastSpeedMult = 2, recoveryMult = 0.5 })
		assert.truthy(
			hyperFast.stages[2].stage.hitStartServerTime - hyperFast.stages[1].stage.hitStartServerTime >= 1.35 - 1e-9
		)
		assert.equal(hyperFast.exhaustedDurationSec, 2.50)
	end)
end
