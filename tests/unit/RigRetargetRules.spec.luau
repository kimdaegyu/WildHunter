--!strict

local RigRetargetRules = require("../../src/ReplicatedStorage/Shared/Rules/RigRetargetRules")

local NAN = 0 / 0
local HUGE = math.huge

local function identity(): RigRetargetRules.Mat3
	return {
		r00 = 1,
		r01 = 0,
		r02 = 0,
		r10 = 0,
		r11 = 1,
		r12 = 0,
		r20 = 0,
		r21 = 0,
		r22 = 1,
	}
end

local function mul(a: RigRetargetRules.Mat3, b: RigRetargetRules.Mat3): RigRetargetRules.Mat3
	return {
		r00 = a.r00 * b.r00 + a.r01 * b.r10 + a.r02 * b.r20,
		r01 = a.r00 * b.r01 + a.r01 * b.r11 + a.r02 * b.r21,
		r02 = a.r00 * b.r02 + a.r01 * b.r12 + a.r02 * b.r22,
		r10 = a.r10 * b.r00 + a.r11 * b.r10 + a.r12 * b.r20,
		r11 = a.r10 * b.r01 + a.r11 * b.r11 + a.r12 * b.r21,
		r12 = a.r10 * b.r02 + a.r11 * b.r12 + a.r12 * b.r22,
		r20 = a.r20 * b.r00 + a.r21 * b.r10 + a.r22 * b.r20,
		r21 = a.r20 * b.r01 + a.r21 * b.r11 + a.r22 * b.r21,
		r22 = a.r20 * b.r02 + a.r21 * b.r12 + a.r22 * b.r22,
	}
end

local function rotX(deg: number): RigRetargetRules.Mat3
	local rad = math.rad(deg)
	local c = math.cos(rad)
	local s = math.sin(rad)
	return {
		r00 = 1,
		r01 = 0,
		r02 = 0,
		r10 = 0,
		r11 = c,
		r12 = -s,
		r20 = 0,
		r21 = s,
		r22 = c,
	}
end

local function rotY(deg: number): RigRetargetRules.Mat3
	local rad = math.rad(deg)
	local c = math.cos(rad)
	local s = math.sin(rad)
	return {
		r00 = c,
		r01 = 0,
		r02 = s,
		r10 = 0,
		r11 = 1,
		r12 = 0,
		r20 = -s,
		r21 = 0,
		r22 = c,
	}
end

local function rotZ(deg: number): RigRetargetRules.Mat3
	local rad = math.rad(deg)
	local c = math.cos(rad)
	local s = math.sin(rad)
	return {
		r00 = c,
		r01 = -s,
		r02 = 0,
		r10 = s,
		r11 = c,
		r12 = 0,
		r20 = 0,
		r21 = 0,
		r22 = 1,
	}
end

local function expectMatNear(
	actual: RigRetargetRules.Mat3,
	expected: RigRetargetRules.Mat3,
	epsilon: number,
	label: string
)
	local keys = { "r00", "r01", "r02", "r10", "r11", "r12", "r20", "r21", "r22" }
	for _, key in ipairs(keys) do
		local delta = math.abs((actual :: any)[key] - (expected :: any)[key])
		if delta > epsilon then
			error(label .. " " .. key .. " delta " .. tostring(delta), 2)
		end
	end
end

return function(t: any)
	local assert = t.assert

	t.test("resolveHrdJointCandidates maps all 15 R15 poses and rejects unmapped names", function()
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("LowerTorso"), { "Root" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("UpperTorso"), { "Waist", "Spine", "Chest" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("Head"), { "HeadBase", "Neck" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("LeftUpperArm"), { "LeftShoulder" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("LeftLowerArm"), { "LeftElbow" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("LeftHand"), { "LeftWrist" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("RightUpperArm"), { "RightShoulder" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("RightLowerArm"), { "RightElbow" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("RightHand"), { "RightWrist" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("LeftUpperLeg"), { "LeftHip" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("LeftLowerLeg"), { "LeftKnee" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("LeftFoot"), { "LeftAnkle" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("RightUpperLeg"), { "RightHip" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("RightLowerLeg"), { "RightKnee" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("RightFoot"), { "RightAnkle" })
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("HumanoidRootPart"), {})
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates("boss1_tail"), {})
		assert.deepEqual(RigRetargetRules.resolveHrdJointCandidates(""), {})
		assert.equal(RigRetargetRules.isRootPoseName("LowerTorso"), true)
		assert.equal(RigRetargetRules.isRootPoseName("UpperTorso"), false)
		assert.equal(RigRetargetRules.isRootPoseName("HumanoidRootPart"), false)
	end)

	t.test("shouldRetargetPoseNames detects R15 clips against Mixamo bones", function()
		local mixamo = {
			["mixamorig:Hips"] = true,
			["mixamorig:Spine"] = true,
			["mixamorig:LeftArm"] = true,
		}
		assert.equal(
			RigRetargetRules.shouldRetargetPoseNames({ "LowerTorso", "UpperTorso", "LeftUpperArm" }, mixamo),
			true
		)
		assert.equal(RigRetargetRules.shouldRetargetPoseNames({ "mixamorig:Hips", "mixamorig:Spine" }, mixamo), false)
		assert.equal(RigRetargetRules.shouldRetargetPoseNames({}, mixamo), false)
		assert.equal(RigRetargetRules.shouldRetargetPoseNames({ "LowerTorso" }, {}), false)
		assert.equal(RigRetargetRules.shouldRetargetPoseNames({ "HumanoidRootPart" }, mixamo), false)
	end)

	t.test("computeBoneDeltaTransform keeps identity R15 rotation as identity bone rotation", function()
		local rests = {
			rotY(-90),
			mul(rotZ(90), rotX(45)),
		}
		for _, rest in ipairs(rests) do
			local boneRot, translation =
				RigRetargetRules.computeBoneDeltaTransform(rest, identity(), { x = 0, y = 1, z = -2 }, false)
			expectMatNear(boneRot, identity(), 1e-9, "identity")
			assert.equal(translation.x, 0)
			assert.equal(translation.y, 0)
			assert.equal(translation.z, 0)
		end
	end)

	t.test("computeBoneDeltaTransform matches world-space R15 pitch on Mixamo hips", function()
		local hips = {
			r00 = 0,
			r01 = 0,
			r02 = -1,
			r10 = 0,
			r11 = 1,
			r12 = 0,
			r20 = 1,
			r21 = 0,
			r22 = 0,
		}
		local pitch = rotX(30)
		local boneRot = RigRetargetRules.computeBoneDeltaTransform(hips, pitch, nil, false)
		expectMatNear(mul(hips, boneRot), mul(pitch, hips), 1e-5, "hips world")
	end)

	t.test("computeBoneDeltaTransform preserves a multi-bone chain through an unmapped spine", function()
		local hips = rotY(-90)
		local arm = mul(mul(hips, rotZ(90)), rotX(45))
		local rHips = rotX(20)
		local rArm = rotZ(-15)
		local boneHips = RigRetargetRules.computeBoneDeltaTransform(hips, rHips, nil, false)
		local boneArm = RigRetargetRules.computeBoneDeltaTransform(arm, rArm, nil, false)
		local localArm = mul({
			r00 = hips.r00,
			r01 = hips.r10,
			r02 = hips.r20,
			r10 = hips.r01,
			r11 = hips.r11,
			r12 = hips.r21,
			r20 = hips.r02,
			r21 = hips.r12,
			r22 = hips.r22,
		}, arm)
		local world = mul(mul(mul(mul(hips, boneHips), identity()), localArm), boneArm)
		expectMatNear(world, mul(mul(rHips, rArm), arm), 1e-5, "chain world")
	end)

	t.test("computeBoneDeltaTransform applies translation only for the root pose", function()
		local hips = rotY(-90)
		local pos = { x = 0, y = 1, z = -2 }
		local _, translated = RigRetargetRules.computeBoneDeltaTransform(hips, identity(), pos, true)
		assert.near(translated.x, -2, 1e-9)
		assert.near(translated.y, 1, 1e-9)
		assert.near(translated.z, 0, 1e-9)
		local _, skipped = RigRetargetRules.computeBoneDeltaTransform(hips, identity(), pos, false)
		assert.equal(skipped.x, 0)
		assert.equal(skipped.y, 0)
		assert.equal(skipped.z, 0)
	end)

	t.test("computeBoneDeltaTransform falls back on non-finite inputs", function()
		local bad = identity()
		bad.r00 = NAN
		local boneRot, translation =
			RigRetargetRules.computeBoneDeltaTransform(bad, identity(), { x = 1, y = 2, z = 3 }, true)
		expectMatNear(boneRot, identity(), 0, "nan rest")
		assert.equal(translation.x, 0)
		assert.equal(translation.y, 0)
		assert.equal(translation.z, 0)

		local pose = identity()
		pose.r12 = HUGE
		local hugeRot, hugePos =
			RigRetargetRules.computeBoneDeltaTransform(identity(), pose, { x = NAN, y = 0, z = 0 }, true)
		expectMatNear(hugeRot, identity(), 0, "inf pose")
		assert.equal(hugePos.x, 0)
		assert.equal(hugePos.y, 0)
		assert.equal(hugePos.z, 0)
	end)

	t.test("shouldNeutralizeRootRotation zeros LowerTorso only on knockdown clips", function()
		assert.equal(RigRetargetRules.shouldNeutralizeRootRotation("Boss_AshWyvern_Knockdown_Loop", "LowerTorso"), true)
		assert.equal(RigRetargetRules.shouldNeutralizeRootRotation("Stage1_Boss_Knockdown_Enter", "LowerTorso"), true)
		assert.equal(
			RigRetargetRules.shouldNeutralizeRootRotation("Boss_AshWyvern_Knockdown_Loop", "UpperTorso"),
			false
		)
		assert.equal(RigRetargetRules.shouldNeutralizeRootRotation("Boss_AshWyvern_Knockdown_Loop", "Head"), false)
		assert.equal(
			RigRetargetRules.shouldNeutralizeRootRotation("Boss_AshWyvern_Knockdown_Loop", "LeftUpperArm"),
			false
		)
		assert.equal(RigRetargetRules.shouldNeutralizeRootRotation("Boss_AshWyvern_Idle", "LowerTorso"), false)
		assert.equal(RigRetargetRules.shouldNeutralizeRootRotation("Boss_AshWyvern_Stun_Loop", "LowerTorso"), false)
		assert.equal(RigRetargetRules.shouldNeutralizeRootRotation("Boss_AshWyvern_Death", "LowerTorso"), false)
		assert.equal(RigRetargetRules.shouldNeutralizeRootRotation("", "LowerTorso"), false)
		assert.equal(RigRetargetRules.shouldNeutralizeRootRotation("Boss_AshWyvern_Knockdown_Loop", ""), false)
	end)
end
