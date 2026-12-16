--!strict

local DummyReactionRules = require("../../src/ReplicatedStorage/Shared/Rules/DummyReactionRules")

local function angleSum(pose: DummyReactionRules.DummyPoseSample): number
	local total = 0
	for _, joint in { pose.lowerTorso, pose.upperTorso, pose.head, pose.leftUpperArm, pose.rightUpperArm } do
		total += math.abs(joint.pitch) + math.abs(joint.yaw) + math.abs(joint.roll)
		assert(joint.pitch == joint.pitch and joint.yaw == joint.yaw and joint.roll == joint.roll)
	end
	return total
end

return function(t: any)
	local assert = t.assert

	local function near(actual: number, expected: number)
		assert.near(actual, expected, 1e-4)
	end

	t.test("cycles hit reactions 1 to 2 to 3 and back to 1", function()
		local idle = DummyReactionRules.createState()
		assert.equal(idle.nextStage, 1)
		assert.equal(idle.activeStage, nil)

		local first = DummyReactionRules.triggerHit(idle)
		assert.equal(first.activeStage, 1)
		assert.equal(first.nextStage, 2)
		assert.equal(first.elapsedSec, 0)
		assert.equal(first.durationSec, 0.55)
		assert.equal(idle.nextStage, 1)
		assert.equal(idle.activeStage, nil)

		local second = DummyReactionRules.triggerHit(first)
		assert.equal(second.activeStage, 2)
		assert.equal(second.nextStage, 3)
		assert.equal(second.durationSec, 0.55)

		local third = DummyReactionRules.triggerHit(second)
		assert.equal(third.activeStage, 3)
		assert.equal(third.nextStage, 1)
		assert.equal(third.durationSec, 0.65)

		local fourth = DummyReactionRules.triggerHit(third)
		assert.equal(fourth.activeStage, 1)
		assert.equal(fourth.nextStage, 2)
		assert.equal(first.activeStage, 1)
	end)

	t.test("peaks each spin then returns every joint to zero", function()
		local stage1Time = 0.55 * DummyReactionRules.SPIN_PEAK_FRACTION
		local stage1, pose1 =
			DummyReactionRules.step(DummyReactionRules.triggerHit(DummyReactionRules.createState()), stage1Time)
		assert.equal(stage1.activeStage, 1)
		near(pose1.lowerTorso.yaw, 360)
		near(pose1.upperTorso.yaw, 360)
		assert.truthy(pose1.leftUpperArm.roll > 20)
		assert.truthy(pose1.rightUpperArm.roll < -20)

		local done1, rest1 = DummyReactionRules.step(stage1, 0.55 - stage1Time)
		assert.equal(done1.activeStage, nil)
		assert.equal(done1.elapsedSec, 0)
		assert.equal(angleSum(rest1), 0)

		local stage2Time = 0.55 * DummyReactionRules.SPIN_PEAK_FRACTION
		local stage2, pose2 = DummyReactionRules.step(
			DummyReactionRules.triggerHit(DummyReactionRules.triggerHit(DummyReactionRules.createState())),
			stage2Time
		)
		assert.equal(stage2.activeStage, 2)
		near(pose2.lowerTorso.yaw, -360)
		near(pose2.upperTorso.yaw, -360)
		assert.truthy(math.abs(pose2.head.yaw) < math.abs(pose2.upperTorso.yaw) - 40)
		assert.truthy(pose2.leftUpperArm.roll < -20)
		assert.truthy(pose2.rightUpperArm.roll > 20)

		local done2, rest2 = DummyReactionRules.step(stage2, 0.55)
		assert.equal(done2.activeStage, nil)
		assert.equal(angleSum(rest2), 0)

		local stage3Time = 0.65 * DummyReactionRules.STAGGER_PEAK_FRACTION
		local armed3 = DummyReactionRules.triggerHit(
			DummyReactionRules.triggerHit(DummyReactionRules.triggerHit(DummyReactionRules.createState()))
		)
		local stage3, pose3 = DummyReactionRules.step(armed3, stage3Time)
		assert.equal(stage3.activeStage, 3)
		near(pose3.lowerTorso.pitch, 0)
		near(pose3.lowerTorso.yaw, 180)
		near(pose3.upperTorso.pitch, 0)
		near(pose3.upperTorso.yaw, 360)
		near(pose3.head.pitch, 0)
		near(pose3.head.yaw, 120)
		assert.truthy(pose3.leftUpperArm.pitch < -60)
		assert.truthy(pose3.rightUpperArm.pitch < -60)

		local done3, rest3 = DummyReactionRules.step(stage3, 0.65 - stage3Time)
		assert.equal(done3.activeStage, nil)
		assert.equal(done3.nextStage, 1)
		assert.equal(angleSum(rest3), 0)
	end)

	t.test("keeps poses finite for NaN, infinite, and negative dt", function()
		local armed = DummyReactionRules.triggerHit(DummyReactionRules.createState())
		local nanState, nanPose = DummyReactionRules.step(armed, 0 / 0)
		assert.equal(nanState.activeStage, 1)
		assert.equal(nanState.elapsedSec, 0)
		assert.equal(angleSum(nanPose), 0)

		local negativeState, negativePose = DummyReactionRules.step(armed, -4)
		assert.equal(negativeState.elapsedSec, 0)
		assert.equal(negativeState.activeStage, 1)
		assert.equal(angleSum(negativePose), 0)

		local midTime = 0.1
		local mid, midPose = DummyReactionRules.step(armed, midTime)
		assert.equal(mid.elapsedSec, midTime)
		assert.truthy(angleSum(midPose) > 0)
		local stuck, stuckPose = DummyReactionRules.step(mid, math.huge)
		assert.equal(stuck.elapsedSec, mid.elapsedSec)
		assert.equal(stuck.activeStage, 1)
		near(stuckPose.upperTorso.yaw, midPose.upperTorso.yaw)
		assert.truthy(math.abs(stuckPose.upperTorso.yaw) <= 720)

		local finished, finishedPose = DummyReactionRules.step(armed, 0.55)
		assert.equal(finished.activeStage, nil)
		assert.equal(angleSum(finishedPose), 0)
		local idleStep, idlePose = DummyReactionRules.step(finished, 0 / 0)
		assert.equal(idleStep.activeStage, nil)
		assert.equal(angleSum(idlePose), 0)
	end)

	t.test("spins upright through every stage and settles to a zero pose", function()
		local function assertUpright(pose: DummyReactionRules.DummyPoseSample)
			for _, joint in { pose.lowerTorso, pose.upperTorso, pose.head } do
				assert.equal(joint.pitch, 0)
				assert.equal(joint.roll, 0)
				assert.truthy(joint.yaw == joint.yaw and math.abs(joint.yaw) <= 720)
			end
		end

		local function armStage(stageIndex: number)
			local state = DummyReactionRules.createState()
			for _ = 1, stageIndex do
				state = DummyReactionRules.triggerHit(state)
			end
			return state
		end

		local fractions = { 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9 }
		for stageIndex = 1, 3 do
			local armed = armStage(stageIndex)
			local peakFraction = if stageIndex == 3
				then DummyReactionRules.STAGGER_PEAK_FRACTION
				else DummyReactionRules.SPIN_PEAK_FRACTION
			local samples = table.clone(fractions)
			table.insert(samples, peakFraction)
			for _, fraction in samples do
				local _, pose = DummyReactionRules.step(armed, armed.durationSec * fraction)
				assertUpright(pose)
			end
			local _, settled = DummyReactionRules.step(armed, armed.durationSec)
			assert.equal(angleSum(settled), 0)
			assertUpright(settled)
		end

		local peak = select(2, DummyReactionRules.step(armStage(3), 0.65 * DummyReactionRules.STAGGER_PEAK_FRACTION))
		near(peak.lowerTorso.yaw, 180)
		near(peak.upperTorso.yaw, 360)
		assert.truthy(peak.leftUpperArm.pitch < -60)
		assert.truthy(peak.rightUpperArm.pitch < -60)

		local badArmed = armStage(1)
		local _, nanPose = DummyReactionRules.step(badArmed, 0 / 0)
		assertUpright(nanPose)
		local _, hugePose = DummyReactionRules.step(badArmed, math.huge)
		assertUpright(hugePose)
		local _, negHugePose = DummyReactionRules.step(badArmed, -math.huge)
		assertUpright(negHugePose)
		local _, negativePose = DummyReactionRules.step(badArmed, -1)
		assertUpright(negativePose)
	end)
end
