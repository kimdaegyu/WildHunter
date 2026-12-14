--!strict
-- Studio-only R15 KeyframeSequence fallback for Humanoid-less field mobs.
-- Live games keep uploaded AnimationIds; this helper does nothing outside Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AnimationContractRules = require(ReplicatedStorage.Shared.Rules.AnimationContractRules)

local MobR15AnimFallback = {}

local CLIP_NAMES = {
	"Mob_R15_Idle",
	"Mob_R15_Move",
	"Mob_R15_Attack_Melee",
	"Mob_R15_Attack_Ranged",
}

local LOCAL_FOLDER = "LocalMonsterKFS"
local ANIM_FOLDER = "Animations"

type PoseAngles = {
	pitch: number?,
	yaw: number?,
	roll: number?,
}

local function angles(spec: PoseAngles?): CFrame
	if spec == nil then
		return CFrame.identity
	end
	return CFrame.Angles(math.rad(spec.pitch or 0), math.rad(spec.yaw or 0), math.rad(spec.roll or 0))
end

local function makePose(name: string, spec: PoseAngles?): Pose
	local pose = Instance.new("Pose")
	pose.Name = name
	pose.CFrame = angles(spec)
	pose.Weight = 1
	return pose
end

local function attach(parent: Instance, child: Instance)
	child.Parent = parent
end

-- Standard R15 pose tree: HumanoidRootPart -> LowerTorso -> UpperTorso / legs.
local function buildKeyframe(time: number, joints: { [string]: PoseAngles }): Keyframe
	local keyframe = Instance.new("Keyframe")
	keyframe.Time = time

	local root = makePose("HumanoidRootPart", joints.HumanoidRootPart)
	local lower = makePose("LowerTorso", joints.LowerTorso)
	local upper = makePose("UpperTorso", joints.UpperTorso)
	local head = makePose("Head", joints.Head)
	local leftUpperArm = makePose("LeftUpperArm", joints.LeftUpperArm)
	local leftLowerArm = makePose("LeftLowerArm", joints.LeftLowerArm)
	local rightUpperArm = makePose("RightUpperArm", joints.RightUpperArm)
	local rightLowerArm = makePose("RightLowerArm", joints.RightLowerArm)
	local leftUpperLeg = makePose("LeftUpperLeg", joints.LeftUpperLeg)
	local leftLowerLeg = makePose("LeftLowerLeg", joints.LeftLowerLeg)
	local rightUpperLeg = makePose("RightUpperLeg", joints.RightUpperLeg)
	local rightLowerLeg = makePose("RightLowerLeg", joints.RightLowerLeg)

	attach(rightUpperArm, rightLowerArm)
	attach(leftUpperArm, leftLowerArm)
	attach(upper, head)
	attach(upper, leftUpperArm)
	attach(upper, rightUpperArm)
	attach(lower, upper)
	attach(leftUpperLeg, leftLowerLeg)
	attach(rightUpperLeg, rightLowerLeg)
	attach(lower, leftUpperLeg)
	attach(lower, rightUpperLeg)
	attach(root, lower)
	attach(keyframe, root)
	return keyframe
end

local function clipExists(clipName: string): boolean
	local animations = ReplicatedStorage:FindFirstChild(ANIM_FOLDER)
	if animations ~= nil then
		local found = animations:FindFirstChild(clipName, true)
		if found ~= nil and found:IsA("Animation") and AnimationContractRules.isValidAnimationId(found.AnimationId) then
			return true
		end
	end
	local localFolder = ReplicatedStorage:FindFirstChild(LOCAL_FOLDER)
	if localFolder ~= nil then
		local kfs = localFolder:FindFirstChild(clipName, true)
		if kfs ~= nil and kfs:IsA("KeyframeSequence") then
			return true
		end
	end
	return false
end

local function ensureLocalFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(LOCAL_FOLDER)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = LOCAL_FOLDER
	folder.Parent = ReplicatedStorage
	return folder
end

local function publish(
	folder: Folder,
	clipName: string,
	looped: boolean,
	priority: Enum.AnimationPriority,
	frames: { Keyframe }
)
	local sequence = Instance.new("KeyframeSequence")
	sequence.Name = clipName
	sequence.Loop = looped
	sequence.Priority = priority
	for _, frame in frames do
		frame.Parent = sequence
	end
	sequence.Parent = folder
end

local function readyGuard(): { [string]: PoseAngles }
	return {
		UpperTorso = { pitch = 0 },
		RightUpperArm = { pitch = 18, roll = -8 },
		RightLowerArm = { pitch = 12 },
		LeftUpperArm = { pitch = 8, roll = 6 },
	}
end

local function buildIdle(folder: Folder)
	publish(folder, "Mob_R15_Idle", true, Enum.AnimationPriority.Idle, {
		buildKeyframe(0, readyGuard()),
		buildKeyframe(0.6, {
			UpperTorso = { pitch = 3 },
			RightUpperArm = { pitch = 20, roll = -8 },
			RightLowerArm = { pitch = 14 },
			LeftUpperArm = { pitch = 10, roll = 6 },
		}),
		buildKeyframe(1.2, {
			UpperTorso = { pitch = -3 },
			RightUpperArm = { pitch = 18, roll = -8 },
			RightLowerArm = { pitch = 12 },
			LeftUpperArm = { pitch = 8, roll = 6 },
		}),
	})
end

local function buildMove(folder: Folder)
	publish(folder, "Mob_R15_Move", true, Enum.AnimationPriority.Movement, {
		buildKeyframe(0, {
			UpperTorso = { pitch = -8 },
			LeftUpperLeg = { pitch = 34 },
			LeftLowerLeg = { pitch = 0 },
			RightUpperLeg = { pitch = -34 },
			RightLowerLeg = { pitch = -35 },
			LeftUpperArm = { pitch = -22 },
			RightUpperArm = { pitch = 22 },
		}),
		buildKeyframe(0.32, {
			UpperTorso = { pitch = -8 },
			LeftUpperLeg = { pitch = -34 },
			LeftLowerLeg = { pitch = -35 },
			RightUpperLeg = { pitch = 34 },
			RightLowerLeg = { pitch = 0 },
			LeftUpperArm = { pitch = 22 },
			RightUpperArm = { pitch = -22 },
		}),
		buildKeyframe(0.64, {
			UpperTorso = { pitch = -8 },
			LeftUpperLeg = { pitch = 34 },
			LeftLowerLeg = { pitch = 0 },
			RightUpperLeg = { pitch = -34 },
			RightLowerLeg = { pitch = -35 },
			LeftUpperArm = { pitch = -22 },
			RightUpperArm = { pitch = 22 },
		}),
	})
end

local function buildMelee(folder: Folder)
	publish(folder, "Mob_R15_Attack_Melee", false, Enum.AnimationPriority.Action, {
		buildKeyframe(0, readyGuard()),
		buildKeyframe(0.24, {
			UpperTorso = { yaw = -22 },
			RightUpperArm = { pitch = 145, roll = 18 },
			RightLowerArm = { pitch = 20 },
			LeftUpperArm = { pitch = 12, roll = 8 },
		}),
		buildKeyframe(0.36, {
			UpperTorso = { yaw = 26 },
			RightUpperArm = { pitch = 25, roll = -32 },
			RightLowerArm = { pitch = 8 },
			LeftUpperArm = { pitch = 6, roll = 4 },
		}),
		buildKeyframe(0.72, readyGuard()),
	})
end

local function buildRanged(folder: Folder)
	publish(folder, "Mob_R15_Attack_Ranged", false, Enum.AnimationPriority.Action, {
		buildKeyframe(0, readyGuard()),
		buildKeyframe(0.28, {
			UpperTorso = { pitch = -4 },
			RightUpperArm = { pitch = 95 },
			RightLowerArm = { pitch = 16 },
			LeftUpperArm = { pitch = 10 },
		}),
		buildKeyframe(0.4, {
			UpperTorso = { pitch = -12 },
			RightUpperArm = { pitch = 110 },
			RightLowerArm = { pitch = 4 },
			LeftUpperArm = { pitch = 6 },
		}),
		buildKeyframe(0.8, readyGuard()),
	})
end

function MobR15AnimFallback.init()
	if not RunService:IsStudio() then
		return
	end
	local folder: Folder? = nil
	for _, clipName in CLIP_NAMES do
		if not clipExists(clipName) then
			if folder == nil then
				folder = ensureLocalFolder()
			end
			local target = folder :: Folder
			if clipName == "Mob_R15_Idle" then
				buildIdle(target)
			elseif clipName == "Mob_R15_Move" then
				buildMove(target)
			elseif clipName == "Mob_R15_Attack_Melee" then
				buildMelee(target)
			elseif clipName == "Mob_R15_Attack_Ranged" then
				buildRanged(target)
			end
		end
	end
end

return MobR15AnimFallback
