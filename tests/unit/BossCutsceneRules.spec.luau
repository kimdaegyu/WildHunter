--!strict

local AnimationContractRules = require("../../src/ReplicatedStorage/Shared/Rules/AnimationContractRules")
local BossCutsceneRules = require("../../src/ReplicatedStorage/Shared/Rules/BossCutsceneRules")

return function(t: any)
	local assert = t.assert

	t.test("weighted variants skip previous when possible and ignore invalid rows", function()
		local scenes = { { Situation = "BossEnter", AnimationGroup = "lift" } }
		local clips = {
			{ AnimationGroup = "lift", Weight = "1", AnimClip = "A" },
			{ AnimationGroup = "lift", Weight = "3", AnimClip = "B" },
			{ AnimationGroup = "lift", Weight = "0", AnimClip = "C" },
		}
		local pick = BossCutsceneRules.select
		assert.equal(pick(scenes, clips, "BossEnter", 0, nil).AnimClip, "A")
		assert.equal(pick(scenes, clips, "BossEnter", 0.25, nil).AnimClip, "B")
		assert.equal(pick(scenes, clips, "BossEnter", 0.9, "B").AnimClip, "A")
		assert.equal(pick(scenes, clips, "Other", 0, nil), nil)
	end)

	local function smoothstep(value: number): number
		local x = math.clamp(value, 0, 1)
		return x * x * (3 - 2 * x)
	end

	t.test("all floors use the same dual dumbbells", function()
		assert.equal(BossCutsceneRules.resolveGymWorkoutRoutine(1), "DumbbellCurl")
		assert.equal(BossCutsceneRules.resolveGymWorkoutRoutine(15), "DumbbellCurl")
		assert.equal(BossCutsceneRules.resolveGymWorkoutRoutine(2), "DumbbellCurl")
		assert.equal(BossCutsceneRules.resolveGymWorkoutRoutine(4), "DumbbellCurl")
		assert.equal(BossCutsceneRules.resolveGymWorkoutRoutine(0), "DumbbellCurl")
		assert.equal(BossCutsceneRules.resolveGymWorkoutRoutine(-4), "DumbbellCurl")
		assert.equal(BossCutsceneRules.resolveGymWorkoutRoutine(0 / 0), "DumbbellCurl")
		assert.equal(BossCutsceneRules.resolveGymWorkoutRoutine(math.huge), "DumbbellCurl")

		assert.equal(BossCutsceneRules.resolveGymWorkoutClipName("DumbbellCurl"), "Boss_Gym_Idle_DumbbellCurl")
		assert.equal(BossCutsceneRules.resolveCutsceneClipName("Intro"), "Boss_Gym_Intro_Flex")
		assert.equal(BossCutsceneRules.resolveCutsceneClipName("Defeat"), "Boss_Gym_Defeat_FallBack")
		assert.equal(AnimationContractRules.GYM_BOSS_CLIPS.DumbbellCurl, "Boss_Gym_Idle_DumbbellCurl")
		assert.equal(AnimationContractRules.GYM_BOSS_CLIPS.Squat, "Boss_Gym_Idle_Squat")
		assert.equal(AnimationContractRules.GYM_BOSS_CLIPS.IntroFlex, "Boss_Gym_Intro_Flex")
		assert.equal(AnimationContractRules.GYM_BOSS_CLIPS.DefeatFallBack, "Boss_Gym_Defeat_FallBack")
		assert.equal(AnimationContractRules.shouldLoopClip("Boss_Gym_Idle_DumbbellCurl"), true)
		assert.equal(AnimationContractRules.shouldLoopClip("Boss_Gym_Idle_Squat"), true)
		assert.equal(AnimationContractRules.shouldLoopClip("Boss_Gym_Intro_Flex"), false)
		assert.equal(AnimationContractRules.shouldLoopClip("Boss_Gym_Defeat_FallBack"), false)
		assert.near(BossCutsceneRules.INTRO_DURATION_SEC, 3.2, 1e-9)
		assert.near(BossCutsceneRules.DEFEAT_DURATION_SEC, 2.6, 1e-9)
		assert.near(BossCutsceneRules.INTRO_FREEZE_SEC, 3.4, 1e-9)
		assert.near(BossCutsceneRules.DIZZY_VFX_LIFETIME_SEC, 4.2, 1e-9)
	end)

	t.test("intro plays once per reset sequence on the false to true zone edge", function()
		assert.truthy(BossCutsceneRules.shouldPlayIntroCutscene(false, true, true, nil, 0))
		assert.falsy(BossCutsceneRules.shouldPlayIntroCutscene(true, true, true, nil, 0))
		assert.falsy(BossCutsceneRules.shouldPlayIntroCutscene(false, false, true, nil, 0))
		assert.falsy(BossCutsceneRules.shouldPlayIntroCutscene(false, true, false, nil, 0))
		assert.falsy(BossCutsceneRules.shouldPlayIntroCutscene(false, true, true, 0, 0))
		assert.truthy(BossCutsceneRules.shouldPlayIntroCutscene(false, true, true, 0, 1))
		assert.falsy(BossCutsceneRules.shouldPlayIntroCutscene(false, true, true, 1, 1))
		assert.falsy(BossCutsceneRules.shouldPlayIntroCutscene(false, true, true, nil, 0 / 0))
		assert.falsy(BossCutsceneRules.shouldPlayIntroCutscene(false, true, true, nil, math.huge))
	end)

	t.test("defeat plays only when a living boss drops inside the zone", function()
		assert.truthy(BossCutsceneRules.shouldPlayDefeatCutscene(true, true, false))
		assert.falsy(BossCutsceneRules.shouldPlayDefeatCutscene(false, true, false))
		assert.falsy(BossCutsceneRules.shouldPlayDefeatCutscene(true, false, false))
		assert.falsy(BossCutsceneRules.shouldPlayDefeatCutscene(true, true, true))
	end)

	t.test("intro shot holds the face close-up across push, arc, hold, and return", function()
		local start = BossCutsceneRules.evaluateIntroShot(0)
		assert.equal(start.beat, "PushIn")
		assert.near(start.progress, 0, 1e-6)
		assert.near(start.cameraDistance, 22, 1e-6)
		assert.near(start.cameraHeightOffset, 1.2, 1e-6)
		assert.near(start.arcAngleDeg, -12, 1e-6)
		assert.near(start.fov, 70, 1e-6)
		assert.near(start.letterboxAlpha, 0, 1e-6)
		assert.near(start.bannerAlpha, 0, 1e-6)
		assert.near(start.returnBlend, 0, 1e-6)
		assert.falsy(start.shouldTriggerRoar)
		assert.falsy(start.shouldTriggerShake)
		assert.falsy(start.finished)

		local pushMid = BossCutsceneRules.evaluateIntroShot(0.225)
		assert.equal(pushMid.beat, "PushIn")
		assert.near(pushMid.cameraDistance, 22 + (11.5 - 22) * 0.5, 1e-4)
		assert.near(pushMid.cameraHeightOffset, 1.2 + (-0.25 - 1.2) * 0.5, 1e-4)
		assert.near(pushMid.fov, 70 + (46 - 70) * 0.5, 1e-4)
		assert.near(pushMid.letterboxAlpha, 0.5, 1e-4)
		assert.near(pushMid.arcAngleDeg, -12, 1e-6)
		assert.near(pushMid.bannerAlpha, 0, 1e-6)

		local hero = BossCutsceneRules.evaluateIntroShot(0.45)
		assert.equal(hero.beat, "HeroArc")
		assert.near(hero.cameraDistance, 11.5, 1e-6)
		assert.near(hero.cameraHeightOffset, -0.25, 1e-6)
		assert.near(hero.fov, 46, 1e-6)
		assert.near(hero.arcAngleDeg, -12, 1e-6)
		assert.near(hero.letterboxAlpha, 1, 1e-6)
		assert.near(hero.bannerAlpha, 0, 1e-6)
		assert.near(hero.returnBlend, 0, 1e-6)
		assert.falsy(hero.shouldTriggerRoar)
		assert.falsy(hero.shouldTriggerShake)

		local banner = BossCutsceneRules.evaluateIntroShot(0.575)
		local arcT = (0.575 - 0.45) / 0.90
		assert.equal(banner.beat, "HeroArc")
		assert.near(banner.cameraDistance, 11.5, 1e-6)
		assert.near(banner.cameraHeightOffset, -0.25, 1e-6)
		assert.near(banner.fov, 46, 1e-6)
		assert.near(banner.letterboxAlpha, 1, 1e-6)
		assert.near(banner.bannerAlpha, smoothstep(0.5), 1e-4)
		assert.near(banner.arcAngleDeg, -12 + 18 * smoothstep(arcT), 1e-4)
		assert.truthy(banner.shouldTriggerRoar)
		assert.falsy(banner.shouldTriggerShake)
		assert.falsy(banner.finished)

		local roared = BossCutsceneRules.evaluateIntroShot(0.71)
		assert.equal(roared.beat, "HeroArc")
		assert.near(roared.bannerAlpha, 1, 1e-6)
		assert.truthy(roared.shouldTriggerRoar)
		assert.truthy(roared.shouldTriggerShake)

		local hold = BossCutsceneRules.evaluateIntroShot(1.35)
		assert.equal(hold.beat, "FaceHold")
		assert.near(hold.progress, 0, 1e-6)
		assert.near(hold.cameraDistance, 11.5, 1e-6)
		assert.near(hold.cameraHeightOffset, -0.25, 1e-6)
		assert.near(hold.arcAngleDeg, 6, 1e-6)
		assert.near(hold.fov, 46, 1e-6)
		assert.near(hold.letterboxAlpha, 1, 1e-6)
		assert.near(hold.bannerAlpha, 1, 1e-6)
		assert.near(hold.returnBlend, 0, 1e-6)
		assert.falsy(hold.finished)

		local holdMid = BossCutsceneRules.evaluateIntroShot(1.95)
		assert.equal(holdMid.beat, "FaceHold")
		assert.near(holdMid.cameraDistance, 11.5 + (10 - 11.5) * 0.5, 1e-4)
		assert.near(holdMid.cameraHeightOffset, -0.125, 1e-4)
		assert.near(holdMid.arcAngleDeg, 8, 1e-4)
		assert.near(holdMid.fov, 44, 1e-4)
		assert.truthy(holdMid.cameraDistance < 11.5 and holdMid.cameraDistance > 10)
		assert.truthy(holdMid.fov < 46 and holdMid.fov > 42)

		local holdLate = BossCutsceneRules.evaluateIntroShot(2.54)
		assert.equal(holdLate.beat, "FaceHold")
		assert.truthy(holdLate.cameraDistance < holdMid.cameraDistance)
		assert.truthy(holdLate.cameraDistance > 10)
		assert.truthy(holdLate.fov < holdMid.fov)
		assert.truthy(holdLate.fov > 42)
		assert.near(holdLate.bannerAlpha, 1, 1e-6)
		assert.near(holdLate.returnBlend, 0, 1e-6)

		local whip = BossCutsceneRules.evaluateIntroShot(2.55)
		assert.equal(whip.beat, "Return")
		assert.near(whip.returnBlend, 0, 1e-6)
		assert.near(whip.cameraDistance, 10, 1e-6)
		assert.near(whip.cameraHeightOffset, 0, 1e-6)
		assert.near(whip.arcAngleDeg, 10, 1e-6)
		assert.near(whip.fov, 42, 1e-6)
		assert.near(whip.letterboxAlpha, 1, 1e-6)
		assert.near(whip.bannerAlpha, 1, 1e-6)
		assert.falsy(whip.finished)

		local done = BossCutsceneRules.evaluateIntroShot(3.2)
		assert.equal(done.beat, "Return")
		assert.truthy(done.finished)
		assert.near(done.returnBlend, 1, 1e-6)
		assert.near(done.fov, 70, 1e-6)
		assert.near(done.letterboxAlpha, 0, 1e-6)
		assert.near(done.bannerAlpha, 0, 1e-6)
		assert.near(done.cameraDistance, 10, 1e-6)

		local negative = BossCutsceneRules.evaluateIntroShot(-4)
		assert.equal(negative.beat, "PushIn")
		assert.near(negative.cameraDistance, 22, 1e-6)
		assert.falsy(negative.finished)
		local poisoned = BossCutsceneRules.evaluateIntroShot(0 / 0, 0 / 0)
		assert.equal(poisoned.beat, start.beat)
		assert.near(poisoned.cameraDistance, start.cameraDistance, 1e-6)
		local overrun = BossCutsceneRules.evaluateIntroShot(9, -1)
		assert.truthy(overrun.finished)
		assert.near(overrun.returnBlend, 1, 1e-6)
	end)

	t.test("face close-up framing scales with boss height and rejects bad heights", function()
		local function expectFrame(height: number, lookY: number, baseDist: number, holdDist: number, eyeY: number)
			local frame = BossCutsceneRules.computeFaceCloseUpFraming(height)
			assert.near(frame.lookOffsetY, lookY, 1e-6)
			assert.near(frame.baseDistance, baseDist, 1e-6)
			assert.near(frame.holdDistance, holdDist, 1e-6)
			assert.near(frame.eyeHeightOffset, eyeY, 1e-6)
		end

		expectFrame(5, -0.25, 8.5, 7.5, -0.125)
		expectFrame(11, -0.55, 10.12, 8.8, -0.275)
		expectFrame(22, -1.1, 16, 14, -0.45)
		expectFrame(4, -0.2, 8.5, 7.5, -0.1)
		expectFrame(28, -1.4, 16, 14, -0.45)

		local fallback = BossCutsceneRules.computeFaceCloseUpFraming(10)
		expectFrame(0, fallback.lookOffsetY, fallback.baseDistance, fallback.holdDistance, fallback.eyeHeightOffset)
		expectFrame(-5, fallback.lookOffsetY, fallback.baseDistance, fallback.holdDistance, fallback.eyeHeightOffset)
		expectFrame(0 / 0, fallback.lookOffsetY, fallback.baseDistance, fallback.holdDistance, fallback.eyeHeightOffset)
		expectFrame(
			math.huge,
			fallback.lookOffsetY,
			fallback.baseDistance,
			fallback.holdDistance,
			fallback.eyeHeightOffset
		)
		assert.near(fallback.lookOffsetY, -0.5, 1e-6)
		assert.near(fallback.baseDistance, 9.2, 1e-6)
		assert.near(fallback.holdDistance, 8, 1e-6)
		assert.near(fallback.eyeHeightOffset, -0.25, 1e-6)
	end)

	t.test("defeat shot falls back, bounces, then spins dizzy stars", function()
		local cut = BossCutsceneRules.evaluateDefeatShot(0)
		assert.equal(cut.beat, "CutIn")
		assert.near(cut.cameraDistance, 15, 1e-6)
		assert.near(cut.cameraHeightOffset, 1.5, 1e-6)
		assert.near(cut.orbitAngleDeg, 32, 1e-6)
		assert.near(cut.fov, 54, 1e-6)
		assert.near(cut.fallPitchDeg, 0, 1e-6)
		assert.near(cut.bounceOffsetY, 0, 1e-6)
		assert.near(cut.letterboxAlpha, 0, 1e-6)
		assert.falsy(cut.dizzyActive)
		assert.falsy(cut.shouldTriggerCrash)
		assert.falsy(cut.shouldTriggerDizzySfx)
		assert.falsy(cut.finished)

		local falling = BossCutsceneRules.evaluateDefeatShot(0.5)
		local pitchT = (0.5 - 0.2) / 0.65
		assert.equal(falling.beat, "FallBack")
		assert.near(falling.fallPitchDeg, -88 * pitchT * pitchT, 1e-4)
		assert.near(falling.bounceOffsetY, 0, 1e-6)
		assert.truthy(falling.cameraHeightOffset > 1.5 and falling.cameraHeightOffset < 5)
		assert.truthy(falling.fov < 54 and falling.fov > 48)
		assert.truthy(falling.orbitAngleDeg < 32 and falling.orbitAngleDeg > 18)
		assert.falsy(falling.shouldTriggerCrash)
		assert.falsy(falling.dizzyActive)

		local crash = BossCutsceneRules.evaluateDefeatShot(0.85)
		assert.equal(crash.beat, "FallBack")
		assert.near(crash.fallPitchDeg, -88, 1e-6)
		assert.near(crash.bounceOffsetY, 0, 1e-6)
		assert.truthy(crash.shouldTriggerCrash)
		assert.falsy(crash.dizzyActive)
		assert.falsy(crash.shouldTriggerDizzySfx)

		local bounce = BossCutsceneRules.evaluateDefeatShot(0.9)
		local bounceWave = math.sin(((0.9 - 0.85) / 0.13) * math.pi) * 0.9
		assert.equal(bounce.beat, "FallBack")
		assert.near(bounce.fallPitchDeg, -88, 1e-6)
		assert.near(bounce.bounceOffsetY, bounceWave, 1e-4)
		assert.truthy(bounce.bounceOffsetY > 0)
		assert.truthy(bounce.shouldTriggerCrash)
		assert.falsy(bounce.dizzyActive)

		local dizzy = BossCutsceneRules.evaluateDefeatShot(1.2)
		assert.equal(dizzy.beat, "DizzyCloseUp")
		assert.near(dizzy.fallPitchDeg, -88, 1e-6)
		assert.near(dizzy.bounceOffsetY, 0, 1e-6)
		assert.near(dizzy.cameraHeightOffset, 4.6, 1e-6)
		assert.near(dizzy.bannerAlpha, 1, 1e-6)
		assert.near(dizzy.letterboxAlpha, 1, 1e-6)
		assert.truthy(dizzy.cameraDistance < 15 and dizzy.cameraDistance > 11)
		assert.truthy(dizzy.fov < 48 and dizzy.fov > 44)
		assert.truthy(dizzy.dizzyActive)
		assert.truthy(dizzy.shouldTriggerCrash)
		assert.truthy(dizzy.shouldTriggerDizzySfx)
		assert.falsy(dizzy.finished)

		local done = BossCutsceneRules.evaluateDefeatShot(2.6)
		assert.equal(done.beat, "Return")
		assert.truthy(done.finished)
		assert.near(done.returnBlend, 1, 1e-6)
		assert.near(done.letterboxAlpha, 0, 1e-6)
		assert.near(done.bannerAlpha, 0, 1e-6)
		assert.near(done.fallPitchDeg, -88, 1e-6)
		assert.truthy(done.dizzyActive)

		local negative = BossCutsceneRules.evaluateDefeatShot(-3, 0)
		assert.equal(negative.beat, "CutIn")
		assert.near(negative.fallPitchDeg, 0, 1e-6)
		assert.falsy(negative.finished)
		local overrun = BossCutsceneRules.evaluateDefeatShot(math.huge)
		assert.truthy(overrun.finished)
		assert.near(overrun.returnBlend, 1, 1e-6)
		assert.near(overrun.fallPitchDeg, -88, 1e-6)
	end)

	t.test("dizzy stars stay finite and evenly spaced on the orbit", function()
		local first = BossCutsceneRules.computeDizzyStarOffset(0, 1, 4, nil)
		local second = BossCutsceneRules.computeDizzyStarOffset(0, 2, 4, nil)
		assert.near(first.x, 2.4, 1e-6)
		assert.near(first.z, 0, 1e-6)
		assert.near(second.x, 0, 1e-4)
		assert.near(second.z, 2.4, 1e-4)
		assert.near(first.spinDeg, 72, 1e-6)
		assert.truthy(first.y >= -0.35 and first.y <= 0.35)

		local stars = {}
		for index = 1, 5 do
			local point = BossCutsceneRules.computeDizzyStarOffset(1.25, index, 5, 2.4)
			assert.truthy(point.x == point.x and point.y == point.y and point.z == point.z)
			assert.truthy(point.spinDeg >= 0 and point.spinDeg < 360)
			assert.near(point.x * point.x + point.z * point.z, 2.4 * 2.4, 1e-4)
			table.insert(stars, point)
		end
		local expectedDot = 2.4 * 2.4 * math.cos((math.pi * 2) / 5)
		assert.near(stars[1].x * stars[2].x + stars[1].z * stars[2].z, expectedDot, 1e-4)

		local guarded = BossCutsceneRules.computeDizzyStarOffset(0 / 0, 0 / 0, 0, -5)
		assert.truthy(guarded.x == guarded.x and guarded.z == guarded.z)
		assert.near(guarded.x * guarded.x + guarded.z * guarded.z, 2.4 * 2.4, 1e-4)
		assert.truthy(guarded.spinDeg >= 0 and guarded.spinDeg < 360)
	end)

	t.test("barbell floor clamp lifts props only when their lowest point dips below floor", function()
		assert.near(BossCutsceneRules.computeFloorClampLift(1.5, 2.0, 0.02), 0.52, 1e-6)
		assert.near(BossCutsceneRules.computeFloorClampLift(2.02, 2.0, 0.02), 0, 1e-6)
		assert.near(BossCutsceneRules.computeFloorClampLift(3.5, 2.0, 0.02), 0, 1e-6)
		assert.near(BossCutsceneRules.computeFloorClampLift(-0.8, 0.0, nil), 0.8, 1e-6)
		assert.near(BossCutsceneRules.computeFloorClampLift(1.0, 2.0, -5), 1.0, 1e-6)
		assert.near(BossCutsceneRules.computeFloorClampLift(0 / 0, 2.0, 0.02), 0, 1e-6)
		assert.near(BossCutsceneRules.computeFloorClampLift(1.0, math.huge, 0.02), 0, 1e-6)
	end)

	t.test("prop ground rest Y seats model bottom flush on floor plus margin", function()
		-- Pivot at Y=5.0, bottom at Y=3.8 (halfHeight=1.2), floor at Y=4.0 -> target pivot Y=5.22
		assert.near(BossCutsceneRules.computePropGroundRestY(5.0, 3.8, 4.0, 0.02), 5.22, 1e-6)
		-- Floating prop above floor lowers flush onto floor
		assert.near(BossCutsceneRules.computePropGroundRestY(8.0, 6.8, 4.0, 0.0), 5.2, 1e-6)
		-- Non-finite inputs return safe fallback
		assert.near(BossCutsceneRules.computePropGroundRestY(5.0, 0 / 0, 4.0, 0.02), 5.0, 1e-6)
		assert.near(BossCutsceneRules.computePropGroundRestY(0 / 0, 3.8, 4.0, 0.02), 0, 1e-6)
	end)

	t.test("hand palm frame derives inward normal and curl axis for left and right T-pose hands", function()
		-- Standard T-pose facing -Z: Right hand points +X, index is toward -Z (pinky -> index = -Z)
		local rightFrame = BossCutsceneRules.computeHandPalmFrame(
			"Right",
			{ x = 1, y = 0, z = 0 },
			{ x = 0, y = 0, z = -1 }
		)
		assert.truthy(rightFrame ~= nil)
		-- Palm faces down (-Y); positive rotation around curlAxis (-Z) rotates +X toward -Y
		assert.near(rightFrame.palmInward.x, 0, 1e-6)
		assert.near(rightFrame.palmInward.y, -1, 1e-6)
		assert.near(rightFrame.palmInward.z, 0, 1e-6)
		assert.near(rightFrame.curlAxis.x, 0, 1e-6)
		assert.near(rightFrame.curlAxis.y, 0, 1e-6)
		assert.near(rightFrame.curlAxis.z, -1, 1e-6)

		-- Mirror Left hand points -X, index is toward -Z -> palm still faces down (-Y), curlAxis = +Z
		local leftFrame = BossCutsceneRules.computeHandPalmFrame(
			"Left",
			{ x = -1, y = 0, z = 0 },
			{ x = 0, y = 0, z = -1 }
		)
		assert.truthy(leftFrame ~= nil)
		assert.near(leftFrame.palmInward.x, 0, 1e-6)
		assert.near(leftFrame.palmInward.y, -1, 1e-6)
		assert.near(leftFrame.palmInward.z, 0, 1e-6)
		assert.near(leftFrame.curlAxis.x, 0, 1e-6)
		assert.near(leftFrame.curlAxis.y, 0, 1e-6)
		assert.near(leftFrame.curlAxis.z, 1, 1e-6)

		-- Degenerate or invalid inputs safely return nil
		assert.equal(
			BossCutsceneRules.computeHandPalmFrame("Right", { x = 1, y = 0, z = 0 }, { x = 2, y = 0, z = 0 }),
			nil
		)
		assert.equal(
			BossCutsceneRules.computeHandPalmFrame("Left", { x = 0 / 0, y = 0, z = 0 }, { x = 0, y = 0, z = -1 }),
			nil
		)
	end)

	t.test("fist curl angles, barbell open-palm wrist extension, and grip offsets stay finite", function()
		local barbell = BossCutsceneRules.computeFistCurlAngles("Barbell")
		-- Barbell uses extended wrist (negative pitch) and nearly flat open palm
		assert.truthy(barbell.wristPitchRad < -1.0 and barbell.wristPitchRad > -1.4)
		assert.truthy(barbell.mcpRad > 0 and barbell.mcpRad < 0.25)
		assert.truthy(barbell.pipRad > 0 and barbell.pipRad < 0.25)
		assert.truthy(barbell.dipRad > 0 and barbell.dipRad < 0.25)
		assert.truthy(barbell.thumb1Rad > 0 and barbell.thumb1Rad < 0.25)

		-- Dumbbell/Kettlebell keep closed fist with zero wrist override
		local dumbbell = BossCutsceneRules.computeFistCurlAngles("DualDumbbell")
		assert.equal(dumbbell.wristPitchRad, 0)
		assert.truthy(dumbbell.mcpRad > 1.0 and dumbbell.pipRad > 1.2 and dumbbell.dipRad > 0.8)

		local none = BossCutsceneRules.computeFistCurlAngles("None")
		assert.equal(none.wristPitchRad, 0)
		assert.equal(none.mcpRad, 0)
		assert.equal(none.thumb1Rad, 0)

		-- Closed-fist grip offset shifts from knuckle forward along fingerDir and inward along palmInward
		local grip = BossCutsceneRules.computeFistGripOffset(
			{ x = 0.5, y = 0, z = 0 },
			{ x = 1, y = 0, z = 0 },
			{ x = 0, y = -1, z = 0 },
			0.4
		)
		assert.near(grip.x, 0.5 + 0.4 * 0.32, 1e-6)
		assert.near(grip.y, -0.4 * 0.50, 1e-6)
		assert.near(grip.z, 0, 1e-6)

		-- Open-palm bar seat rests centered on the palm surface (62% knuckle + 175% segLen lift)
		local openPalm = BossCutsceneRules.computeOpenPalmBarOffset(
			{ x = 1.0, y = 0, z = 0 },
			{ x = 0, y = -1, z = 0 },
			0.5
		)
		assert.near(openPalm.x, 0.62, 1e-6)
		assert.near(openPalm.y, -0.5 * 1.75, 1e-6)
		assert.near(openPalm.z, 0, 1e-6)

		-- Symmetric overhead palm targets for character facing -Z (barAxis = +X -> charBack = +Z)
		local targets = BossCutsceneRules.computeOverheadPalmTargets({ x = 1, y = 0, z = 0 }, 0)
		assert.truthy(targets ~= nil)
		assert.near(targets.fingerDir.x, 0, 1e-6)
		assert.near(targets.fingerDir.y, 0, 1e-6)
		assert.near(targets.fingerDir.z, 1, 1e-6)
		assert.near(targets.palmInward.x, 0, 1e-6)
		assert.near(targets.palmInward.y, 1, 1e-6)
		assert.near(targets.palmInward.z, 0, 1e-6)
		-- Right-handed curlAxis = fingerDir (+Z) x palmInward (+Y) = -X
		assert.near(targets.curlAxis.x, -1, 1e-6)
		assert.near(targets.curlAxis.y, 0, 1e-6)
		assert.near(targets.curlAxis.z, 0, 1e-6)

		-- Default 8 deg back tilt raises fingerDir slightly above horizontal while keeping palm facing up
		local tilted = BossCutsceneRules.computeOverheadPalmTargets({ x = 1, y = 0, z = 0 }, nil)
		assert.truthy(tilted ~= nil)
		assert.truthy(tilted.fingerDir.z > 0.98 and tilted.fingerDir.y > 0.1)
		assert.truthy(tilted.palmInward.y > 0.98 and tilted.palmInward.z < -0.1)
		assert.equal(BossCutsceneRules.computeOverheadPalmTargets({ x = 0, y = 1, z = 0 }, 8), nil)

		-- Non-finite segLen falls back safely to 0.25
		local fallbackGrip = BossCutsceneRules.computeFistGripOffset(
			{ x = 0, y = 0, z = 0 },
			{ x = 0, y = 1, z = 0 },
			{ x = 0, y = 0, z = 1 },
			0 / 0
		)
		assert.near(fallbackGrip.y, 0.25 * 0.32, 1e-6)
		assert.near(fallbackGrip.z, 0.25 * 0.50, 1e-6)
	end)

	t.test("barbell workout base scale, level axis, and length-capped auto-fit stay compact", function()
		-- Base workout scale scales proportionally with bossScale up to 2.2 for large bosses
		assert.near(BossCutsceneRules.computeWorkoutBarbellBaseScale(1.0), 1.0, 1e-6)
		assert.near(BossCutsceneRules.computeWorkoutBarbellBaseScale(0.675), 0.75, 1e-6)
		assert.near(BossCutsceneRules.computeWorkoutBarbellBaseScale(2.5), 2.2, 1e-6)
		assert.near(BossCutsceneRules.computeWorkoutBarbellBaseScale(0 / 0), 1.0, 1e-6)

		-- Level barbell axis removes vertical hand-height tilt (Y = 0)
		local level = BossCutsceneRules.computeLevelBarbellAxis(
			{ x = 0, y = 8.0, z = 0 },
			{ x = 4.0, y = 9.2, z = 3.0 },
			nil
		)
		assert.near(level.x, 0.8, 1e-6)
		assert.near(level.y, 0, 1e-6)
		assert.near(level.z, 0.6, 1e-6)

		-- Vertical-only span falls back safely to horizontal fallbackAxis
		local fallbackLevel = BossCutsceneRules.computeLevelBarbellAxis(
			{ x = 1, y = 5, z = 2 },
			{ x = 1, y = 7, z = 2 },
			{ x = 0, y = 0.5, z = -1 }
		)
		assert.near(fallbackLevel.x, 0, 1e-6)
		assert.near(fallbackLevel.y, 0, 1e-6)
		assert.near(fallbackLevel.z, -1, 1e-6)

		-- Hand-span fit with 1.24 outer-hand margin: requiredInnerSpan = 5.0 * 1.24 = 6.2 -> scale = 1.0 * (6.2 / 4.5)
		assert.near(BossCutsceneRules.computeBarbellFitScale(1.0, 4.5, 5.0, 1.0, 2.8, 6.25, 15.8), 6.2 / 4.5, 1e-5)

		-- Large monster (e.g. Gorilla) scales cleanly up to 15.8 stud pen cap without clipping plates into palms
		-- currentTotalLength = 10.0 at scale 1.0 -> lengthCapScale = 1.58 even if handSpan asks for more
		assert.near(BossCutsceneRules.computeBarbellFitScale(1.0, 7.2, 11.0, 1.0, 2.8, 10.0, 15.8), 1.58, 1e-6)

		-- Narrow grip that already fits inside current innerSpan keeps minScale without shrinking
		assert.near(BossCutsceneRules.computeBarbellFitScale(1.0, 6.0, 3.0, 1.0, 2.8, 8.3, 15.8), 1.0, 1e-6)

		-- Non-finite or degenerate inputs safely keep minScale
		assert.near(BossCutsceneRules.computeBarbellFitScale(1.0, 0, 5.0, 1.0, 2.8, 8.0, 15.8), 1.0, 1e-6)
		assert.near(BossCutsceneRules.computeBarbellFitScale(1.0, 4.0, 0 / 0, 1.0, 2.8, 8.0, 15.8), 1.0, 1e-6)
	end)

	t.test("kettlebell scales stay compact and swing frame aligns radially with gravity bias", function()
		-- Compact pen & dungeon boss kettlebell scales
		assert.near(BossCutsceneRules.computePenKettlebellScale(1.0), 0.62, 1e-6)
		assert.near(BossCutsceneRules.computePenKettlebellScale(0.5), 0.45, 1e-6)
		assert.near(BossCutsceneRules.computePenKettlebellScale(3.0), 1.05, 1e-6)
		assert.near(BossCutsceneRules.computePenKettlebellScale(0 / 0), 0.62, 1e-6)

		assert.near(BossCutsceneRules.computeBossKettlebellScale(1.0), 0.58, 1e-6)
		assert.near(BossCutsceneRules.computeBossKettlebellScale(0.5), 0.50, 1e-6)
		assert.near(BossCutsceneRules.computeBossKettlebellScale(3.0), 1.30, 1e-6)
		assert.near(BossCutsceneRules.computeBossKettlebellScale(0 / 0), 0.58, 1e-6)

		-- Bottom of swing: arms hang straight down (-Y) -> iron bell hangs straight down (-upAxis = -Y)
		local bottomFrame = BossCutsceneRules.computeKettlebellSwingFrame(
			{ x = -0.3, y = 2.0, z = 0 },
			{ x = 0.3, y = 2.0, z = 0 },
			{ x = 0, y = 2.0, z = 0 },
			{ x = 0, y = 6.0, z = 0 },
			{ x = 1, y = 0, z = 0 }
		)
		assert.near(bottomFrame.rightAxis.x, 1, 1e-6)
		assert.near(bottomFrame.upAxis.x, 0, 1e-6)
		assert.near(bottomFrame.upAxis.y, 1, 1e-6)
		assert.near(bottomFrame.upAxis.z, 0, 1e-6)

		-- Top of swing: arms extend forward (-Z) -> bell swings outward toward -Z with slight downward gravity tilt
		local topFrame = BossCutsceneRules.computeKettlebellSwingFrame(
			{ x = -0.05, y = 6.0, z = -3.0 },
			{ x = 0.05, y = 6.0, z = -3.0 },
			{ x = 0, y = 6.0, z = -3.0 },
			{ x = 0, y = 6.0, z = 0 },
			{ x = 1, y = 0, z = 0 }
		)
		-- Narrow hands (< 0.25) safely fall back to shoulder rightAxis (+X)
		assert.near(topFrame.rightAxis.x, 1, 1e-6)
		assert.near(topFrame.rightAxis.y, 0, 1e-6)
		assert.near(topFrame.rightAxis.z, 0, 1e-6)
		-- Bell hangs along -upAxis, so -upAxis.z < -0.9 (outward forward) and -upAxis.y < -0.2 (gravity weight)
		assert.truthy(topFrame.upAxis.z > 0.9 and topFrame.upAxis.y > 0.2)
		assert.near(topFrame.upAxis.x, 0, 1e-6)
	end)

	t.test("per-monster barbell grip profile resolves Boar override and preserves default for other rigs", function()
		assert.equal(BossCutsceneRules.normalizePrefabKey("Stage4/Boss"), "Stage4/Boss")
		assert.equal(BossCutsceneRules.normalizePrefabKey("Stage4_Boss"), "Stage4/Boss")
		assert.equal(BossCutsceneRules.normalizePrefabKey("  Tutorial_Boss "), "Tutorial/Boss")
		assert.equal(BossCutsceneRules.normalizePrefabKey(nil), "")

		-- Standard rigs keep default profile (0.62, 1.75, 8 deg)
		local defaultProfile = BossCutsceneRules.resolveBarbellGripProfile("Stage1/Boss")
		assert.near(defaultProfile.knuckleRatio, 0.62, 1e-6)
		assert.near(defaultProfile.liftMult, 1.75, 1e-6)
		assert.near(defaultProfile.wristTiltDeg, 8, 1e-6)

		-- Stage4/Boss (MireTusk War Boar) resolves identically from slash or underscore name
		local boarSlash = BossCutsceneRules.resolveBarbellGripProfile("Stage4/Boss")
		local boarUnder = BossCutsceneRules.resolveBarbellGripProfile("Stage4_Boss")
		assert.near(boarSlash.knuckleRatio, 0.38, 1e-6)
		assert.near(boarSlash.liftMult, 2.15, 1e-6)
		assert.near(boarSlash.wristTiltDeg, 4, 1e-6)
		assert.near(boarUnder.knuckleRatio, boarSlash.knuckleRatio, 1e-6)
		assert.near(boarUnder.liftMult, boarSlash.liftMult, 1e-6)

		-- Passing profile into computeOpenPalmBarOffset applies species-specific forward/lift shift
		local boarSeat = BossCutsceneRules.computeOpenPalmBarOffset(
			{ x = 1.0, y = 0, z = 0 },
			{ x = 0, y = -1, z = 0 },
			0.5,
			boarSlash
		)
		assert.near(boarSeat.x, 0.38, 1e-6)
		assert.near(boarSeat.y, -0.5 * 2.15, 1e-6)
		assert.near(boarSeat.z, 0, 1e-6)
	end)
end
