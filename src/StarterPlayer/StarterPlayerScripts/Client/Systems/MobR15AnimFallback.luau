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
	"Player_CarryCage_Idle",
	"Player_CarryCage_Walk",
	"Boss_AshWyvern_Idle",
	"Boss_AshWyvern_Walk",
	"Boss_Pen_Idle",
	"Boss_Pen_Walk",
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
	local leftHand = makePose("LeftHand", joints.LeftHand)
	local rightHand = makePose("RightHand", joints.RightHand)
	local leftUpperLeg = makePose("LeftUpperLeg", joints.LeftUpperLeg)
	local leftLowerLeg = makePose("LeftLowerLeg", joints.LeftLowerLeg)
	local leftFoot = makePose("LeftFoot", joints.LeftFoot)
	local rightUpperLeg = makePose("RightUpperLeg", joints.RightUpperLeg)
	local rightLowerLeg = makePose("RightLowerLeg", joints.RightLowerLeg)
	local rightFoot = makePose("RightFoot", joints.RightFoot)

	attach(leftLowerArm, leftHand)
	attach(rightLowerArm, rightHand)
	attach(rightUpperArm, rightLowerArm)
	attach(leftUpperArm, leftLowerArm)
	attach(upper, head)
	attach(upper, leftUpperArm)
	attach(upper, rightUpperArm)
	attach(lower, upper)
	attach(leftLowerLeg, leftFoot)
	attach(rightLowerLeg, rightFoot)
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
	local TableData = require(ReplicatedStorage.Core.TableData)
	for _, row in TableData.rows("MobWeaponDataSheet") do
		if row.Code ~= "Wand_Bolt" then
			continue
		end
		local release = tonumber(row.HitTimingSec)
		local duration = tonumber(row.AttackDurationSec)
		if not release or not duration or not (release > 0 and release < duration) then
			return
		end
		local strike = buildKeyframe(release, {
			UpperTorso = { pitch = -12 },
			RightUpperArm = { pitch = 88 },
			RightLowerArm = { pitch = 4 },
			LeftUpperArm = { pitch = 6 },
		})
		local marker = Instance.new("KeyframeMarker")
		marker.Name = "HitStart"
		strike:AddMarker(marker)
		publish(folder, "Mob_R15_Attack_Ranged", false, Enum.AnimationPriority.Action, {
			buildKeyframe(0, readyGuard()),
			buildKeyframe(release * 0.58, {
				UpperTorso = { pitch = 6 },
				RightUpperArm = { pitch = 145 },
				RightLowerArm = { pitch = 16 },
				LeftUpperArm = { pitch = 10 },
			}),
			strike,
			buildKeyframe(duration, readyGuard()),
		})
		return
	end
end

local CARRY_UPPER: { [string]: PoseAngles } = {
	HumanoidRootPart = {},
	LowerTorso = {},
	UpperTorso = {},
	Head = {},
	LeftUpperArm = { pitch = 178, roll = 6 },
	LeftLowerArm = { pitch = 2 },
	LeftHand = { pitch = -85 },
	RightUpperArm = { pitch = 178, roll = -6 },
	RightLowerArm = { pitch = 2 },
	RightHand = { pitch = -85 },
}

local function carryPose(time: number, legs: { [string]: PoseAngles }): Keyframe
	local joints: { [string]: PoseAngles } = {}
	for name, spec in CARRY_UPPER do
		joints[name] = spec
	end
	for name, spec in legs do
		joints[name] = spec
	end
	return buildKeyframe(time, joints)
end

local function buildCarryIdle(folder: Folder)
	local still = carryPose(0, {})
	local hold = carryPose(1, {})
	publish(folder, "Player_CarryCage_Idle", true, Enum.AnimationPriority.Action, { still, hold })
end

local function buildCarryWalk(folder: Folder)
	local leftForward = {
		LeftUpperLeg = { pitch = 30 },
		LeftLowerLeg = {},
		LeftFoot = { pitch = -20 },
		RightUpperLeg = { pitch = -30 },
		RightLowerLeg = { pitch = -32 },
		RightFoot = { pitch = 18 },
	}
	local rightForward = {
		LeftUpperLeg = { pitch = -30 },
		LeftLowerLeg = { pitch = -32 },
		LeftFoot = { pitch = 18 },
		RightUpperLeg = { pitch = 30 },
		RightLowerLeg = {},
		RightFoot = { pitch = -20 },
	}
	publish(folder, "Player_CarryCage_Walk", true, Enum.AnimationPriority.Action, {
		carryPose(0, leftForward),
		carryPose(0.34, rightForward),
		carryPose(0.68, leftForward),
	})
end

local function buildPenBossIdle(folder: Folder)
	local calm = {
		LowerTorso = {},
		UpperTorso = { pitch = 2, roll = 0 },
		Head = { pitch = 0, yaw = -6 },
		LeftUpperArm = { pitch = 0, roll = -12 },
		RightUpperArm = { pitch = 0, roll = 12 },
		LeftLowerArm = { pitch = 8 },
		RightLowerArm = { pitch = 8 },
	}
	local glance = {
		LowerTorso = {},
		UpperTorso = { pitch = 4, roll = 0 },
		Head = { pitch = 0, yaw = 6 },
		LeftUpperArm = { pitch = 0, roll = -12 },
		RightUpperArm = { pitch = 0, roll = 12 },
		LeftLowerArm = { pitch = 8 },
		RightLowerArm = { pitch = 8 },
	}
	publish(folder, "Boss_Pen_Idle", true, Enum.AnimationPriority.Idle, {
		buildKeyframe(0, calm),
		buildKeyframe(0.9, glance),
		buildKeyframe(1.8, calm),
	})
end

local function buildPenBossWalk(folder: Folder)
	local leftStep = {
		LowerTorso = {},
		UpperTorso = { pitch = 2, roll = 0 },
		Head = { pitch = 0 },
		LeftUpperLeg = { pitch = 22 },
		LeftLowerLeg = {},
		LeftFoot = { pitch = -8 },
		RightUpperLeg = { pitch = -22 },
		RightLowerLeg = { pitch = -24 },
		RightFoot = { pitch = 6 },
		LeftUpperArm = { pitch = -14, roll = -10 },
		RightUpperArm = { pitch = 14, roll = 10 },
		LeftLowerArm = { pitch = 10 },
		RightLowerArm = { pitch = 10 },
	}
	local rightStep = {
		LowerTorso = {},
		UpperTorso = { pitch = 2, roll = 0 },
		Head = { pitch = 0 },
		LeftUpperLeg = { pitch = -22 },
		LeftLowerLeg = { pitch = -24 },
		LeftFoot = { pitch = 6 },
		RightUpperLeg = { pitch = 22 },
		RightLowerLeg = {},
		RightFoot = { pitch = -8 },
		LeftUpperArm = { pitch = 14, roll = -10 },
		RightUpperArm = { pitch = -14, roll = 10 },
		LeftLowerArm = { pitch = 10 },
		RightLowerArm = { pitch = 10 },
	}
	publish(folder, "Boss_Pen_Walk", true, Enum.AnimationPriority.Movement, {
		buildKeyframe(0, leftStep),
		buildKeyframe(0.5, rightStep),
		buildKeyframe(1.0, leftStep),
	})
end

local function buildBossIdle(folder: Folder)
	publish(folder, "Boss_AshWyvern_Idle", true, Enum.AnimationPriority.Idle, {
		buildKeyframe(0, {
			LowerTorso = {},
			UpperTorso = {},
			Head = {},
			LeftUpperArm = { pitch = 14, roll = 10 },
			RightUpperArm = { pitch = 14, roll = -10 },
			LeftLowerArm = { pitch = 8 },
			RightLowerArm = { pitch = 8 },
		}),
		buildKeyframe(0.8, {
			LowerTorso = { pitch = 2 },
			UpperTorso = { pitch = 4 },
			Head = { yaw = 8 },
			LeftUpperArm = { pitch = 16, roll = 10 },
			RightUpperArm = { pitch = 16, roll = -10 },
			LeftLowerArm = { pitch = 10 },
			RightLowerArm = { pitch = 10 },
		}),
		buildKeyframe(1.6, {
			LowerTorso = {},
			UpperTorso = {},
			Head = {},
			LeftUpperArm = { pitch = 14, roll = 10 },
			RightUpperArm = { pitch = 14, roll = -10 },
			LeftLowerArm = { pitch = 8 },
			RightLowerArm = { pitch = 8 },
		}),
	})
end

local function buildBossWalk(folder: Folder)
	publish(folder, "Boss_AshWyvern_Walk", true, Enum.AnimationPriority.Movement, {
		buildKeyframe(0, {
			UpperTorso = { pitch = -4, roll = 5 },
			LeftUpperLeg = { pitch = 26 },
			LeftLowerLeg = {},
			RightUpperLeg = { pitch = -26 },
			RightLowerLeg = { pitch = -28 },
			LeftUpperArm = { pitch = -18 },
			RightUpperArm = { pitch = 18 },
		}),
		buildKeyframe(0.5, {
			UpperTorso = { pitch = -4, roll = -5 },
			LeftUpperLeg = { pitch = -26 },
			LeftLowerLeg = { pitch = -28 },
			RightUpperLeg = { pitch = 26 },
			RightLowerLeg = {},
			LeftUpperArm = { pitch = 18 },
			RightUpperArm = { pitch = -18 },
		}),
		buildKeyframe(1.0, {
			UpperTorso = { pitch = -4, roll = 5 },
			LeftUpperLeg = { pitch = 26 },
			LeftLowerLeg = {},
			RightUpperLeg = { pitch = -26 },
			RightLowerLeg = { pitch = -28 },
			LeftUpperArm = { pitch = -18 },
			RightUpperArm = { pitch = 18 },
		}),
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
			elseif clipName == "Player_CarryCage_Idle" then
				buildCarryIdle(target)
			elseif clipName == "Player_CarryCage_Walk" then
				buildCarryWalk(target)
			elseif clipName == "Boss_AshWyvern_Idle" then
				buildBossIdle(target)
			elseif clipName == "Boss_AshWyvern_Walk" then
				buildBossWalk(target)
			elseif clipName == "Boss_Pen_Idle" then
				buildPenBossIdle(target)
			elseif clipName == "Boss_Pen_Walk" then
				buildPenBossWalk(target)
			end
		end
	end
end

return MobR15AnimFallback
