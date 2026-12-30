--!strict

local BossPoseRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPoseRules")

return function(t: any)
	local assert = t.assert

	t.test("dead fall-back returns 0 when bone depth is missing so frame 0 never drops underground", function()
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, nil, 1.2), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, nil, nil), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, 0 / 0, 1.2), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, math.huge, 1.2), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, -math.huge, 1.2), 0)
	end)

	t.test("dead fall-back lifts a sinking back and clamps the lift to the standing foot offset", function()
		-- lowest surface 8.4 is 1.2 below the 7.2 standing soles.
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, 7.2, 1.2), 1.2, 1e-6)
		assert.truthy(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, 8.0, 1.2) > 0)
		-- Huge sink still cannot lift more than the standing offset.
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, 40, 4), 7.2, 1e-6)
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 6, 1.2), 2.2, 1e-6)
	end)

	t.test("dead fall-back lowers a floating body without sinking past the back surface", function()
		-- Surface depth 1.5 is 3.5 above the 5-stud soles. maxDrop = 5 - 0.6 = 4.4.
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 1, 0.5), -3.5, 1e-6)
		local extreme = BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 0, 0)
		assert.truthy(extreme <= 0)
		assert.near(extreme, -4.4, 1e-6)
		assert.truthy(extreme >= -(5 - math.max(0.6, 0)))
		-- Thicker back shortens the allowed drop: maxDrop = 7.2 - 1.5 = 5.7.
		local padded = BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, 0, 1.5)
		assert.truthy(padded <= 0)
		assert.near(padded, -(7.2 - 1.5), 1e-6)
	end)

	t.test("dead fall-back ignores a small float and rejects bad standing or thickness input", function()
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 4.9, 0), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 4.85, 0), 0)
		assert.truthy(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 4.5, 0) < 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(0, 4, 1), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(-2, 4, 1), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(0 / 0, 4, 1), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(math.huge, 4, 1), 0)
		-- Negative / non-finite thickness is treated as 0, so this still lifts.
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 6, -3), 1, 1e-6)
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 6, 0 / 0), 1, 1e-6)
	end)

	t.test("skinned dead fall-back pose tilts backward to -88 deg on top of floor with bounce", function()
		local p0, y0 = BossPoseRules.resolveSkinnedDeadFallBackPose(0, 6.0, 2.2)
		assert.near(p0, 0, 1e-6)
		assert.near(y0, 0, 1e-6)

		local pMid, yMid = BossPoseRules.resolveSkinnedDeadFallBackPose(0.50, 6.0, 2.2)
		assert.truthy(pMid < 0 and pMid > -88)
		assert.truthy(yMid < 0 and yMid > (2.2 - 6.0))

		local pBounce, yBounce = BossPoseRules.resolveSkinnedDeadFallBackPose(0.95, 6.0, 2.2)
		assert.near(pBounce, -88, 1e-6)
		assert.truthy(yBounce > (2.2 - 6.0))

		local pRest, yRest = BossPoseRules.resolveSkinnedDeadFallBackPose(2.5, 6.0, 2.2)
		assert.near(pRest, -88, 1e-6)
		assert.near(yRest, 2.2 - 6.0, 1e-6)
	end)

	t.test("telegraph fill rotation delta sign matches look-at aim, not the mirrored XZ turn", function()
		-- Facing +Z then turning to +X: look-at / basis CFrame yaw moves toward +X.
		local fillX, fillZ = BossPoseRules.rotateTelegraphFillDir(0, 1, 0, 1, 1, 0)
		assert.near(fillX, 1, 1e-6)
		assert.near(fillZ, 0, 1e-6)
		-- The uncorrected +delta rotate would land on -X, opposite CFrame.lookAt.
		local mirroredX = 0 * math.cos(math.pi * 0.5) - 1 * math.sin(math.pi * 0.5)
		assert.near(mirroredX, -1, 1e-6)
		assert.truthy(math.abs(fillX - mirroredX) > 1)

		local backX, backZ = BossPoseRules.rotateTelegraphFillDir(1, 0, 1, 0, 0, 1)
		assert.near(backX, 0, 1e-6)
		assert.near(backZ, 1, 1e-6)
	end)

	t.test("boss dash EaseOutQuad reaches the destination in 0.28s without overshoot", function()
		assert.near(BossPoseRules.computeBossDashEaseOutQuad(10, 10), 0, 1e-6)
		assert.near(BossPoseRules.computeBossDashEaseOutQuad(10.14, 10), 0.75, 1e-6)
		assert.near(BossPoseRules.computeBossDashEaseOutQuad(10.28, 10), 1, 1e-6)
		assert.near(BossPoseRules.computeBossDashEaseOutQuad(10.40, 10), 1, 1e-6)
		local midX, midZ = BossPoseRules.lerpBossDash(0, 0, 20, 0, 0.75)
		assert.near(midX, 15, 1e-6)
		assert.near(midZ, 0, 1e-6)
		local endX, endZ = BossPoseRules.lerpBossDash(0, 0, 20, 8, 1)
		assert.near(endX, 20, 1e-6)
		assert.near(endZ, 8, 1e-6)
	end)

	t.test("resolveAntiSinkGroundOffsetY lifts sinking limbs across Fox, Mammoth, and Pomeranian scales", function()
		-- Fox (1.0x, footOffset 6.0): leaning P002 drops head/hand to depth 6.8 + 0.5 thickness -> lifts +1.3.
		local foxLift = BossPoseRules.resolveAntiSinkGroundOffsetY({
			phase = "Active",
			standingFootOffset = 6.0,
			lowestBodyBoneDepth = 6.8,
			surfaceThickness = 0.5,
		})
		assert.near(foxLift, 1.3, 1e-6)

		-- Mammoth (1.5x, footOffset 9.5): heavy slam fist dips to 10.4 + 0.6 -> lifts +1.5.
		local mammothLift = BossPoseRules.resolveAntiSinkGroundOffsetY({
			phase = "Active",
			standingFootOffset = 9.5,
			lowestBodyBoneDepth = 10.4,
			surfaceThickness = 0.6,
		})
		assert.near(mammothLift, 1.5, 1e-6)

		-- Pomeranian (0.85x, footOffset 3.6): stunned kneeling floats at depth 2.0 + 0.45 -> lowers -1.15 cleanly.
		local pomDrop = BossPoseRules.resolveAntiSinkGroundOffsetY({
			phase = "Stunned",
			standingFootOffset = 3.6,
			lowestBodyBoneDepth = 2.0,
			surfaceThickness = 0.45,
		})
		assert.near(pomDrop, -1.15, 1e-6)

		-- Airborne LeapSlam is strictly exempted from ground clamping.
		assert.equal(
			BossPoseRules.resolveAntiSinkGroundOffsetY({
				phase = "Active",
				standingFootOffset = 6.0,
				lowestBodyBoneDepth = 1.0,
				surfaceThickness = 0.5,
				isAerialJump = true,
			}),
			0
		)

		-- Frame 0 nil / NaN bone depth returns 0 (never blind-plunges underground).
		assert.equal(
			BossPoseRules.resolveAntiSinkGroundOffsetY({
				phase = "KnockedDown",
				standingFootOffset = 6.0,
				lowestBodyBoneDepth = nil,
			}),
			0
		)
		assert.equal(
			BossPoseRules.resolveAntiSinkGroundOffsetY({
				phase = "KnockedDown",
				standingFootOffset = 6.0,
				lowestBodyBoneDepth = 0 / 0,
			}),
			0
		)
	end)

	t.test("resolveSkinnedKnockdownPose always lies flat and wiggles, even with an authored clip", function()
		local elapsed = (math.pi * 2.5) / 7.5
		local useAuth, pAuth, rAuth, yAuth =
			BossPoseRules.resolveSkinnedKnockdownPose("KnockedDown", 6.0, 2.2, true, elapsed, 5.5)
		assert.truthy(useAuth)
		assert.equal(pAuth, 90)
		assert.near(rAuth, 11, 1e-6)
		assert.near(rAuth, BossPoseRules.computeKnockdownWiggleRollDeg(elapsed, 5.5), 1e-9)
		assert.near(yAuth, 2.2 - 6.0, 1e-6)

		-- Thin bodies still keep 1.35 studs of surface thickness above the floor.
		local useFb, pFb, rFb, yFb = BossPoseRules.resolveSkinnedKnockdownPose("KnockedDown", 6.0, 0.8, false)
		assert.truthy(useFb)
		assert.equal(pFb, 90)
		assert.equal(rFb, 0)
		assert.near(yFb, 1.35 - 6.0, 1e-6)

		for _, phase in { "Stunned", "Idle", "Dead", "Recovery" } do
			local use, p, r, y = BossPoseRules.resolveSkinnedKnockdownPose(phase, 6.0, 2.2, true, elapsed, 5.5)
			assert.falsy(use)
			assert.equal(p, 0)
			assert.equal(r, 0)
			assert.equal(y, 0)
		end
	end)

	t.test("computeKnockdownWiggleRollDeg stays bounded, eases at both edges, and rejects bad input", function()
		local wiggle = BossPoseRules.computeKnockdownWiggleRollDeg
		local peak = 0
		for i = 0, 600 do
			local roll = wiggle(i * 0.01, 5.5)
			assert.truthy(roll >= -12 and roll <= 12)
			peak = math.max(peak, math.abs(roll))
		end
		assert.truthy(peak > 10)

		-- Ramp-in: the first crest is damped; the same crest mid-window is full.
		local firstCrest = (math.pi * 0.5) / 7.5
		local midCrest = (math.pi * 2.5) / 7.5
		assert.truthy(wiggle(firstCrest, 5.5) > 0 and wiggle(firstCrest, 5.5) < 10)
		assert.near(wiggle(midCrest, 5.5), 11, 1e-6)
		assert.near(wiggle((math.pi * 3.5) / 7.5, 5.5), -11, 1e-6)

		-- Ramp-out over the final 0.45s.
		local fading = wiggle(midCrest, midCrest + 0.2)
		assert.truthy(fading > 0 and fading < 10)
		assert.equal(wiggle(5.5, 5.5), 0)
		assert.equal(wiggle(6, 5.5), 0)
		-- Short windows and missing durations skip the ramp-out.
		assert.near(wiggle(0.6, 0.7), math.sin(0.6 * 7.5) * 11, 1e-6)
		assert.near(wiggle(midCrest, nil), 11, 1e-6)

		assert.equal(wiggle(0, 5.5), 0)
		assert.equal(wiggle(-1, 5.5), 0)
		assert.equal(wiggle(0 / 0, 5.5), 0)
		assert.equal(wiggle(math.huge, 5.5), 0)
		assert.equal(wiggle(1, 0 / 0), 0)
		assert.equal(wiggle(1, math.huge), 0)
		assert.equal(wiggle(1, -2), 0)
	end)

	t.test(
		"resolveBossCombatClip routes Fox 102 overrides, common swipes/leap/brake, and CC enter/loop/exit",
		function()
			-- B2F Fox (102) 3-stage signature routing (Windup -> Charge -> Brake/Stumble -> Exhausted_Tired)
			local foxWindup = BossPoseRules.resolveBossCombatClip({
				monsterId = 102,
				phase = "Telegraph",
				patternCode = "P002",
				resolvedVariant = "P002",
				defaultClip = "Boss_AshWyvern_LungingBite_01",
			})
			assert.equal(foxWindup, "Boss_Common_Charge_Windup_Loop")

			local foxCharge = BossPoseRules.resolveBossCombatClip({
				monsterId = 102,
				phase = "Active",
				patternCode = "P002",
				resolvedVariant = "P002",
				defaultClip = "Boss_AshWyvern_LungingBite_01",
			})
			assert.equal(foxCharge, "Boss_102_P002_Charge")

			local foxBrake = BossPoseRules.resolveBossCombatClip({
				monsterId = 102,
				phase = "Recovery",
				patternCode = "P002",
				resolvedVariant = "P002",
				isExhausted = false,
				defaultClip = "Boss_AshWyvern_LungingBite_01",
			})
			assert.equal(foxBrake, "Boss_Common_Brake")

			local foxExhausted = BossPoseRules.resolveBossCombatClip({
				monsterId = 102,
				phase = "Recovery",
				patternCode = "P002",
				resolvedVariant = "P002",
				isExhausted = true,
				defaultClip = "Boss_AshWyvern_LungingBite_01",
			})
			assert.equal(foxExhausted, "Boss_Common_Exhausted_Tired")

			local foxStumble = BossPoseRules.resolveBossCombatClip({
				monsterId = 102,
				phase = "Recovery",
				patternCode = "P002",
				resolvedVariant = "P002_TailBrokenStumble",
				tailBroken = true,
				isExhausted = false,
				defaultClip = "Boss_AshWyvern_LungingBite_01",
			})
			assert.equal(foxStumble, "Boss_102_P002_TailBrokenStumble")

			local foxBurst = BossPoseRules.resolveBossCombatClip({
				monsterId = 102,
				phase = "Active",
				patternCode = "P015",
				defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
			})
			assert.equal(foxBurst, "Boss_102_P015_BurstCast")

			-- N04 alternates Left (stage 1) -> Right (stage 2)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 103,
					phase = "Active",
					patternCode = "N04",
					stageIndex = 1,
					defaultClip = "Boss_AshWyvern_ClawSwipe_01",
				}),
				"Boss_Common_Swipe_Left"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 103,
					phase = "Active",
					patternCode = "N04",
					stageIndex = 2,
					defaultClip = "Boss_AshWyvern_ClawSwipe_01",
				}),
				"Boss_Common_Swipe_Right"
			)

			-- Option C attack playback speed curve: aligns clip HitStart to targetHitStart, snaps during strike, natural follow-through
			local windupSpd = BossPoseRules.computeBossAttackPlaybackSpeed({
				clipLengthSec = 2.667,
				clipHitStartSec = 1.333,
				clipHitEndSec = 1.433,
				targetHitStartSec = 0.90,
				targetHitEndSec = 1.15,
				elapsedInClipSec = 0.20,
				enrageSpeedMult = 1.0,
			})
			assert.near(windupSpd, 1.333 / 0.90, 1e-6)
			local snapSpd = BossPoseRules.computeBossAttackPlaybackSpeed({
				clipLengthSec = 2.667,
				clipHitStartSec = 1.333,
				clipHitEndSec = 1.433,
				targetHitStartSec = 0.90,
				targetHitEndSec = 1.15,
				elapsedInClipSec = 0.95,
				enrageSpeedMult = 1.0,
			})
			assert.truthy(snapSpd > windupSpd)
			local followSpd = BossPoseRules.computeBossAttackPlaybackSpeed({
				clipLengthSec = 2.667,
				clipHitStartSec = 1.333,
				clipHitEndSec = 1.433,
				targetHitStartSec = 0.90,
				targetHitEndSec = 1.15,
				elapsedInClipSec = 1.30,
				enrageSpeedMult = 1.0,
			})
			assert.near(followSpd, 1.05, 1e-6)
			-- Recovery rest clip: heavy moves use Exhausted_Tired; Warrior bosses use AshWyvern_Idle on light recovery
			assert.equal(BossPoseRules.resolveBossRecoveryRestClip(102, "N06"), "Boss_Common_Exhausted_Tired")
			assert.equal(BossPoseRules.resolveBossRecoveryRestClip(102, "N08"), "Boss_Common_Exhausted_Tired")
			assert.equal(BossPoseRules.resolveBossRecoveryRestClip(102, "N01"), "Boss_AshWyvern_Idle")
			assert.equal(BossPoseRules.resolveBossRecoveryRestClip(101, "N01"), "Boss_Idle_CrossJump")

			-- Multi-stage repeated actions restart per stage; single-clip multi-hit combos keep one steady speed
			assert.equal(BossPoseRules.shouldRestartClipPerStage("P047"), true)
			assert.equal(BossPoseRules.shouldRestartClipPerStage("P015"), true)
			assert.equal(BossPoseRules.shouldRestartClipPerStage("P044_Hyper"), true)
			assert.equal(BossPoseRules.shouldRestartClipPerStage("N04"), true)
			assert.equal(BossPoseRules.shouldRestartClipPerStage("N02"), false)
			assert.near(BossPoseRules.computeMultiHitComboSpeed(1.60, 1.76, 1.0), 1.60 / 1.76, 1e-6)
			assert.equal(BossPoseRules.computeMultiHitComboSpeed(nil, 1.76, 1.0), 1.0)

			-- Pinning resolveClipStageId to the final stage prevents N04 from reverting to Swipe_Left (ghost 3rd swipe)
			local s1, done1 = BossPoseRules.resolveClipStageId({ 1, 2 }, {})
			assert.equal(s1, 1)
			assert.equal(done1, false)
			local s2, done2 = BossPoseRules.resolveClipStageId({ 1, 2 }, { [1] = true })
			assert.equal(s2, 2)
			assert.equal(done2, false)
			local sAfter, doneAfter = BossPoseRules.resolveClipStageId({ 1, 2 }, { [1] = true, [2] = true })
			assert.equal(sAfter, 2)
			assert.equal(doneAfter, true)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 105,
					phase = "Recovery",
					patternCode = "N04",
					stageIndex = sAfter,
					defaultClip = "Boss_AshWyvern_ClawSwipe_01",
				}),
				"Boss_Common_Swipe_Right"
			)

			-- Dynamic idle & crisp chase walk across all 16 bosses (heavy bosses differentiate via stomp cadence)
			for mid = 100, 115 do
				local idleClip = BossPoseRules.resolveBossIdleClip(mid)
				assert.truthy(idleClip ~= "Boss_Idle_Warrior" and idleClip ~= "Boss_Idle_Orc")
				assert.equal(BossPoseRules.resolveBossApproachClip(mid), "Boss_Common_Chase_Loop")
			end
			assert.near(BossPoseRules.resolveBossApproachSpeed(105, false), 0.80, 1e-6)
			assert.near(BossPoseRules.resolveBossApproachSpeed(105, true), 0.98, 1e-6)
			assert.near(BossPoseRules.resolveBossApproachSpeed(102, false), 0.95, 1e-6)
			assert.near(BossPoseRules.resolveBossApproachSpeed(102, true), 1.15, 1e-6)

			-- Hybrid charge punish: all charge patterns route to Exhausted_Tired during exhausted recovery
			for _, chargeCode in { "N06", "P002", "P002_Magma", "P044", "P044_Hyper" } do
				assert.truthy(BossPoseRules.isWallCrashChargePattern(chargeCode))
				assert.equal(
					BossPoseRules.resolveBossCombatClip({
						monsterId = if chargeCode == "P002" then 102 else 110,
						phase = "Recovery",
						patternCode = chargeCode,
						isExhausted = true,
						defaultClip = "Boss_AshWyvern_LungingBite_01",
					}),
					"Boss_Common_Exhausted_Tired"
				)
			end
			assert.falsy(BossPoseRules.isWallCrashChargePattern("N01"))

			-- Wall-crash detection: head-on impact triggers true, open floor or short/tangential slide returns false
			local _, _, openHit = BossPoseRules.computeArenaClampedLungeWithWallHit(0, 0, 0, 1, 32, 0, 0, 75, 6)
			assert.falsy(openHit)
			local wallX, wallZ, wallHit =
				BossPoseRules.computeArenaClampedLungeWithWallHit(0, 50, 0, 1, 32, 0, 0, 75, 6)
			assert.truthy(wallHit)
			assert.near(wallX, 0, 1e-6)
			assert.near(wallZ, 69, 1e-6)
			local _, _, shortHit = BossPoseRules.computeArenaClampedLungeWithWallHit(0, 68, 0, 1, 2, 0, 0, 75, 6)
			assert.falsy(shortHit)
			local _, _, incrementalHit =
				BossPoseRules.computeArenaClampedLungeWithWallHit(0, 68, 0, 1, 1.8, 0, 0, 75, 6, 20)
			assert.truthy(incrementalHit)
			local _, _, tangentHit = BossPoseRules.computeArenaClampedLungeWithWallHit(68.9, 0, 0, 1, 12, 0, 0, 75, 6)
			assert.falsy(tangentHit)

			-- Guards bad/nil inputs cleanly
			assert.equal(
				BossPoseRules.computeBossAttackPlaybackSpeed({
					clipLengthSec = 0,
					elapsedInClipSec = 0 / 0,
				}),
				1
			)

			-- Alternating P065 Left/Right, LeapSlam, Chase/Brake
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 102,
					phase = "Active",
					patternCode = "P065",
					resolvedVariant = "P065_RightSwipe",
					defaultClip = "Boss_AshWyvern_ClawSwipe_01",
				}),
				"Boss_Common_Swipe_Right"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 101,
					phase = "Telegraph",
					patternCode = "P001_RingDonut",
					patternCategory = "Combo",
					defaultClip = "Boss_AshWyvern_TailSweep_01",
				}),
				"Boss_Common_SkillCast"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 101,
					phase = "Telegraph",
					patternCode = "P001_Cross",
					patternCategory = "AoE",
					defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
				}),
				"Boss_Common_SkillCast"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					monsterId = 101,
					phase = "Active",
					patternCode = "P066_LeapSlam",
					patternCategory = "LeapSlam",
					defaultClip = "Boss_AshWyvern_AshRoarSlam_01",
				}),
				"Boss_Common_LeapSlam"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					phase = "Approach",
					approachMoved = true,
					defaultClip = "Boss_AshWyvern_Walk",
				}),
				"Boss_Common_Chase_Loop"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					phase = "Approach",
					approachMoved = false,
					defaultClip = "Boss_AshWyvern_Idle",
				}),
				"Boss_Common_Brake"
			)

			-- Knockdown & Stun Enter -> Loop -> Exit transitions + PartBreak / Flinch
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					phase = "KnockedDown",
					phaseElapsed = 0.1,
					statusDuration = 3.5,
					defaultClip = "Boss_AshWyvern_Knockdown_Loop",
				}),
				"Boss_Common_Knockdown_Enter"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					phase = "KnockedDown",
					phaseElapsed = 1.5,
					statusDuration = 3.5,
					defaultClip = "Boss_AshWyvern_Knockdown_Loop",
				}),
				"Boss_Common_Knockdown_Loop"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					phase = "KnockedDown",
					phaseElapsed = 3.2,
					statusDuration = 3.5,
					defaultClip = "Boss_AshWyvern_Knockdown_Loop",
				}),
				"Boss_Common_Knockdown_Exit"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					phase = "Stunned",
					phaseElapsed = 0.1,
					statusDuration = 3.0,
					defaultClip = "Boss_AshWyvern_Stun_Loop",
				}),
				"Boss_Common_Stun_Enter"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					phase = "Stunned",
					phaseElapsed = 1.5,
					statusDuration = 3.0,
					defaultClip = "Boss_AshWyvern_Stun_Loop",
				}),
				"Boss_Common_Stun_Loop"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({
					phase = "Stunned",
					phaseElapsed = 2.7,
					statusDuration = 3.0,
					defaultClip = "Boss_AshWyvern_Stun_Loop",
				}),
				"Boss_Common_Stun_Exit"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({ phase = "PartBreak", defaultClip = "Boss_AshWyvern_PartBreak" }),
				"Boss_Common_PartBreak"
			)
			assert.equal(
				BossPoseRules.resolveBossCombatClip({ phase = "Flinch", defaultClip = "Boss_AshWyvern_HitFlinch" }),
				"Boss_Common_HitFlinch"
			)
		end
	)

	t.test("resolveBossCombatClip routes all 6 BasicAttack variants to dedicated clips with safe fallbacks", function()
		local cases = {
			{ variant = "BasicAttack_Jab", expected = "Boss_Common_Basic_Jab", fallback = "Boss_Common_Swipe_Left" },
			{
				variant = "BasicAttack_RightCross",
				expected = "Boss_Common_Basic_RightCross",
				fallback = "Boss_Common_Swipe_Right",
			},
			{
				variant = "BasicAttack_LeftHook",
				expected = "Boss_Common_Basic_LeftHook",
				fallback = "Boss_Common_Swipe_Left",
			},
			{
				variant = "BasicAttack_OneTwo",
				expected = "Boss_Common_Basic_OneTwo",
				fallback = "Boss_Common_Swipe_Right",
			},
			{
				variant = "BasicAttack_TwoHandSlam",
				expected = "Boss_Common_Basic_TwoHandSlam",
				fallback = "Boss_Common_HeavySlam",
			},
			{
				variant = "BasicAttack_OneTwoSlam",
				expected = "Boss_Common_Basic_OneTwoSlam",
				fallback = "Boss_Common_HeavySlam",
			},
		}
		for _, c in cases do
			local clip, fallbacks = BossPoseRules.resolveBossCombatClip({
				phase = "Active",
				patternCode = "BasicAttack",
				resolvedVariant = c.variant,
				defaultClip = "Boss_AshWyvern_ClawSwipe_01",
			})
			assert.equal(clip, c.expected)
			assert.truthy(fallbacks ~= nil and fallbacks[1] == c.fallback)
		end
	end)
end
