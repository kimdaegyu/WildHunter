--!strict
-- Pure R15-to-HumanoidRigDescription retarget math. No Roblox engine globals.

local RigRetargetRules = {}

export type Mat3 = {
	r00: number,
	r01: number,
	r02: number,
	r10: number,
	r11: number,
	r12: number,
	r20: number,
	r21: number,
	r22: number,
}

export type Vec3 = { x: number, y: number, z: number }

local HRD_JOINT_CANDIDATES: { [string]: { string } } = {
	LowerTorso = { "Root" },
	UpperTorso = { "Waist", "Spine", "Chest" },
	Head = { "HeadBase", "Neck" },
	LeftUpperArm = { "LeftShoulder" },
	LeftLowerArm = { "LeftElbow" },
	LeftHand = { "LeftWrist" },
	RightUpperArm = { "RightShoulder" },
	RightLowerArm = { "RightElbow" },
	RightHand = { "RightWrist" },
	LeftUpperLeg = { "LeftHip" },
	LeftLowerLeg = { "LeftKnee" },
	LeftFoot = { "LeftAnkle" },
	RightUpperLeg = { "RightHip" },
	RightLowerLeg = { "RightKnee" },
	RightFoot = { "RightAnkle" },
}

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function identityMat3(): Mat3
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

local function zeroVec3(): Vec3
	return { x = 0, y = 0, z = 0 }
end

local function mat3Finite(matrix: Mat3): boolean
	return isFinite(matrix.r00)
		and isFinite(matrix.r01)
		and isFinite(matrix.r02)
		and isFinite(matrix.r10)
		and isFinite(matrix.r11)
		and isFinite(matrix.r12)
		and isFinite(matrix.r20)
		and isFinite(matrix.r21)
		and isFinite(matrix.r22)
end

local function transpose(matrix: Mat3): Mat3
	return {
		r00 = matrix.r00,
		r01 = matrix.r10,
		r02 = matrix.r20,
		r10 = matrix.r01,
		r11 = matrix.r11,
		r12 = matrix.r21,
		r20 = matrix.r02,
		r21 = matrix.r12,
		r22 = matrix.r22,
	}
end

local function mul(a: Mat3, b: Mat3): Mat3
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

local function mulVec(matrix: Mat3, vector: Vec3): Vec3
	return {
		x = matrix.r00 * vector.x + matrix.r01 * vector.y + matrix.r02 * vector.z,
		y = matrix.r10 * vector.x + matrix.r11 * vector.y + matrix.r12 * vector.z,
		z = matrix.r20 * vector.x + matrix.r21 * vector.y + matrix.r22 * vector.z,
	}
end

function RigRetargetRules.resolveHrdJointCandidates(r15PoseName: string): { string }
	if type(r15PoseName) ~= "string" then
		return {}
	end
	local mapped = HRD_JOINT_CANDIDATES[r15PoseName]
	if mapped == nil then
		return {}
	end
	local copy: { string } = {}
	for _, name in ipairs(mapped) do
		table.insert(copy, name)
	end
	return copy
end

function RigRetargetRules.isRootPoseName(r15PoseName: string): boolean
	return r15PoseName == "LowerTorso"
end

-- Returns true when a retargeted R15 clip should zero out LowerTorso rotation because the runtime adapter
-- drives root pitch/roll directly (prevents double-rotation or upside-down flips on Knockdown clips).
function RigRetargetRules.shouldNeutralizeRootRotation(clipName: string, r15PoseName: string): boolean
	if r15PoseName ~= "LowerTorso" or type(clipName) ~= "string" then
		return false
	end
	return string.find(string.lower(clipName), "knockdown", 1, true) ~= nil
end

function RigRetargetRules.shouldRetargetPoseNames(
	kfsPoseNames: { string },
	modelBoneNames: { [string]: boolean }
): boolean
	if type(kfsPoseNames) ~= "table" or type(modelBoneNames) ~= "table" then
		return false
	end
	if #kfsPoseNames == 0 then
		return false
	end
	local hasBone = false
	for _ in pairs(modelBoneNames) do
		hasBone = true
		break
	end
	if not hasBone then
		return false
	end
	local hasR15 = false
	for _, name in ipairs(kfsPoseNames) do
		if type(name) == "string" and modelBoneNames[name] == true then
			return false
		end
		if type(name) == "string" and #RigRetargetRules.resolveHrdJointCandidates(name) > 0 then
			hasR15 = true
		end
	end
	return hasR15
end

function RigRetargetRules.computeBoneDeltaTransform(
	boneRestRot: Mat3,
	r15PoseRot: Mat3,
	r15PosePos: Vec3?,
	applyTranslation: boolean?
): (Mat3, Vec3)
	if
		type(boneRestRot) ~= "table"
		or type(r15PoseRot) ~= "table"
		or not mat3Finite(boneRestRot)
		or not mat3Finite(r15PoseRot)
	then
		return identityMat3(), zeroVec3()
	end
	local boneRot = mul(mul(transpose(boneRestRot), r15PoseRot), boneRestRot)
	local translation = zeroVec3()
	if applyTranslation == true and type(r15PosePos) == "table" then
		local pos = r15PosePos :: Vec3
		if isFinite(pos.x) and isFinite(pos.y) and isFinite(pos.z) then
			translation = mulVec(transpose(boneRestRot), pos)
		end
	end
	return boneRot, translation
end

return RigRetargetRules
