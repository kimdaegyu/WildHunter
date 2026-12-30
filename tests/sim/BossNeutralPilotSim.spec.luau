--!strict

local BossCombatFSM = require("../../src/ReplicatedStorage/Shared/Rules/BossCombatFSM")
local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")

local function baseCtx(overrides: { [string]: any }?): BossMultiStageRules.CastPlanContext
	local ctx: { [string]: any } = {
		resetSeq = 1,
		castId = 1,
		originX = 0,
		originZ = 0,
		dirX = 0,
		dirZ = 1,
		floorY = 0,
		startServerTime = 10,
		baseDamage = 100,
		speedMult = 1.25,
		arenaShape = "Circle",
		arenaRadius = 75,
		arenaCenterX = 0,
		arenaCenterZ = 0,
	}
	if overrides ~= nil then
		for k, v in overrides do
			ctx[k] = v
		end
	end
	return ctx :: any
end

return function(t: any)
	local assert = t.assert

	t.test(
		"all 10 neutral patterns N01..N10 forbid face-tanking and preserve invariant windup/recovery floors",
		function()
			local codes = { "N01", "N02", "N03", "N04", "N05", "N06", "N07", "N08", "N09", "N10" }
			for _, code in codes do
				local plan, err =
					BossMultiStageRules.buildCastPlan(code, baseCtx({ speedMult = 1.25, isEnraged = true }))
				assert.equal(err, nil, code)
				assert.truthy(plan ~= nil, code)
				local p = plan :: BossMultiStageRules.CastPlan
				assert.truthy(#p.stages >= 1, code)
				for _, bp in p.stages do
					assert.equal(bp.damageOnly, false, code .. " stage " .. tostring(bp.stageId))
					assert.equal(bp.noInterrupt, false, code .. " stage " .. tostring(bp.stageId))
				end
				local firstWindup = p.stages[1].stage.hitStartServerTime - p.stages[1].stage.startServerTime
				assert.truthy(firstWindup >= 0.449, code .. " windup floor: " .. tostring(firstWindup))
				local lastEnd = p.stages[#p.stages].stage.hitEndServerTime
				if code == "N09" then
					-- N09 recovery is anchored to the stomp impact window, not wave travel end.
					assert.truthy(p.recoveryEndServerTime - (p.stages[1].stage.hitStartServerTime + 0.22) >= 1.74)
				else
					assert.truthy(p.recoveryEndServerTime - lastEnd >= 1.399, code .. " recovery floor")
				end
			end
		end
	)

	t.test("N02 finisher >=0.65s windup, N04 1st hit light flinch, N05 270deg -> tail-broken 10-stud shove", function()
		local n02 = BossMultiStageRules.buildCastPlan("N02", baseCtx()) :: BossMultiStageRules.CastPlan
		assert.equal(#n02.stages, 3)
		assert.truthy(n02.stages[3].stage.hitStartServerTime - n02.stages[2].stage.hitEndServerTime >= 0.649)
		assert.equal(n02.stages[1].knockbackDist, 0)
		assert.equal(n02.stages[3].impactType, "Knockdown")

		local n04 = BossMultiStageRules.buildCastPlan("N04", baseCtx()) :: BossMultiStageRules.CastPlan
		assert.equal(#n04.stages, 2)
		assert.equal(n04.stages[1].impactType, "Flinch")
		assert.equal(n04.stages[1].knockbackDist, 0)
		assert.equal(n04.stages[2].impactType, "Knockback")
		assert.equal(n04.stages[2].knockbackDist, 12)

		local n05Intact = BossMultiStageRules.buildCastPlan("N05", baseCtx()) :: BossMultiStageRules.CastPlan
		assert.equal(n05Intact.stages[1].stage.geometry.shape, "Cone")
		assert.equal(n05Intact.stages[1].stage.geometry.halfAngleDeg, 135) -- 270 deg open opposite shoulder

		local n05Broken =
			BossMultiStageRules.buildCastPlan("N05", baseCtx({ brokenParts = { Tail = true } })) :: BossMultiStageRules.CastPlan
		assert.equal(n05Broken.resolvedVariant, "N05_TailBrokenHipShove")
		assert.equal(n05Broken.stages[1].stage.geometry.shape, "Circle")
		assert.equal(n05Broken.stages[1].stage.geometry.radius, 13.5) -- shortened body/arm reach, zero phantom tail reach
	end)

	t.test(
		"N06 tail-broken stumble gives 2.20s GroggyExpose and N08 clamps backstep with >=0.65s pounce telegraph",
		function()
			local n06Broken =
				BossMultiStageRules.buildCastPlan("N06", baseCtx({ brokenParts = { Tail = true } })) :: BossMultiStageRules.CastPlan
			assert.equal(n06Broken.recoveryDamageState, "GroggyExpose")
			assert.truthy(
				math.abs((n06Broken.recoveryEndServerTime - n06Broken.stages[1].stage.hitEndServerTime) - 2.20) < 0.01
			)

			-- Near back wall (originZ = -65, dirZ = 1 -> backstep toward -Z clamps inside radius 75-8 = 67).
			local n08Wall =
				BossMultiStageRules.buildCastPlan("N08", baseCtx({ originZ = -65, dirZ = 1 })) :: BossMultiStageRules.CastPlan
			local s1 = n08Wall.stages[1].stage
			assert.truthy(s1.originZ >= -67.01, "backstep origin clamped inside arena")
			assert.truthy(
				s1.hitStartServerTime - s1.startServerTime >= 0.649,
				"pounce telegraph >= 0.65s after wall clamp"
			)
		end
	)

	t.test(
		"BossCombatFSM preserves timing floors when preserveTimingFloors=true and handles 2-segment N08 movement",
		function()
			local pattern: BossCombatFSM.BossPatternConfig = {
				id = 200,
				patternCode = "N08",
				weight = 30,
				minRange = 0,
				maxRange = 18,
				telegraphSec = 1.20,
				hitStartSec = 1.20,
				hitEndSec = 1.42,
				recoveryEndSec = 3.27,
				damageMult = 1.25,
				targetThreatWeight = 1.3,
				targetDistWeight = 1.3,
				animClipName = "Boss_102_P002_Charge",
				moveDist = -16,
				moveStartSec = 0,
				moveEndSec = 0.55,
				moveDist2 = 24,
				moveStartSec2 = 1.20,
				moveEndSec2 = 1.42,
				preserveTimingFloors = true,
			}
			local backDelta = BossCombatFSM.computePatternMoveDelta(pattern, 0, 0.55)
			local pounceDelta = BossCombatFSM.computePatternMoveDelta(pattern, 1.20, 1.42)
			assert.truthy(math.abs(backDelta - -16) < 0.01)
			assert.truthy(math.abs(pounceDelta - 24) < 0.01)

			local boss = BossCombatFSM.createInitial(5000, 300, 300, {}, {
				enrageHpRatio = 0.4,
				enrageSpeedMult = 1.25,
			})
			boss.isEnraged = true
			boss = BossCombatFSM.startPattern(boss, pattern)
			local stepped, _ = BossCombatFSM.step(boss, 1.0)
			assert.truthy(
				math.abs(stepped.phaseElapsed - 1.0) < 0.001,
				"enrage does not shrink preserved neutral timings"
			)
		end
	)

	t.test("B10F P002_Magma locks charge endpoint + small r=9 magma trail stopping before endpoint", function()
		local plan =
			BossMultiStageRules.buildCastPlan("P002_Magma", baseCtx({ originZ = 0, dirZ = 1 })) :: BossMultiStageRules.CastPlan
		assert.truthy(plan.lockedChargeEndZ ~= nil and (plan.lockedChargeEndZ :: number) > 40)
		assert.truthy(plan.magmaTrailDrops ~= nil and #(plan.magmaTrailDrops :: any) >= 3)
		for _, drop in plan.magmaTrailDrops :: any do
			assert.equal(drop.radius, 9.0)
			assert.truthy(drop.z <= (plan.lockedChargeEndZ :: number) - 9.9, "stops before endpoint punish area")
		end
	end)

	t.test(
		"B15F P044_Hyper fires 3 dashes with >=1.30s gaps, reduces clones on tail break, and opens 2.5s Tired",
		function()
			local intact =
				BossMultiStageRules.buildCastPlan("P044_Hyper", baseCtx({ monsterId = 115 })) :: BossMultiStageRules.CastPlan
			assert.equal(#intact.stages, 3)
			assert.equal(intact.p044HyperCloneCount, 2)
			assert.equal(intact.exhaustedDurationSec, 2.50)
			assert.equal(intact.recoveryDamageState, "GroggyExpose")
			assert.truthy(intact.stages[2].stage.hitStartServerTime - intact.stages[1].stage.hitStartServerTime >= 1.30)
			assert.truthy(intact.stages[3].stage.hitStartServerTime - intact.stages[2].stage.hitStartServerTime >= 1.30)

			local broken = BossMultiStageRules.buildCastPlan(
				"P044_Hyper",
				baseCtx({ monsterId = 115, brokenParts = { Tail = true } })
			) :: BossMultiStageRules.CastPlan
			assert.equal(broken.p044HyperCloneCount, 1)
		end
	)
end
