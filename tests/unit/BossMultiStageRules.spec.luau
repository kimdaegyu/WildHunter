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
	end)
end
