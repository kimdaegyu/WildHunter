--!strict
-- Studio Edit utility: normalize Workspace.boss<N> imports into ServerStorage.Prefabs.Stage<N>/Boss.
-- Matches Tutorial.Boss / Stage1.Boss contract:
--   1) Height = 20.0 studs, upright -Z facing, bottom-center PivotOffset, PrimaryPart = skinned MeshPart
--   2) AnimationController + Animator
--   3) HumanoidRigDescription with all 19 mixamorig:* bone refs bound + per-rig T-pose adjustments computed from rest bones
--   4) Rear Tail socket Part (4x4x4 Ball) raycast-fitted to the hips back surface + RigidConstraint to mixamorig:Hips

local ServerStorage = game:GetService("ServerStorage")
local HttpService = game:GetService("HttpService")

local RIG_BONE_MAP: { [string]: string } = {
	Root = "mixamorig:Hips",
	Waist = "mixamorig:Spine",
	Chest = "mixamorig:Spine2",
	Neck = "mixamorig:Neck",
	HeadBase = "mixamorig:Head",
	LeftClavicle = "mixamorig:LeftShoulder",
	LeftShoulder = "mixamorig:LeftArm",
	LeftElbow = "mixamorig:LeftForeArm",
	LeftWrist = "mixamorig:LeftHand",
	RightClavicle = "mixamorig:RightShoulder",
	RightShoulder = "mixamorig:RightArm",
	RightElbow = "mixamorig:RightForeArm",
	RightWrist = "mixamorig:RightHand",
	LeftHip = "mixamorig:LeftUpLeg",
	LeftKnee = "mixamorig:LeftLeg",
	LeftAnkle = "mixamorig:LeftFoot",
	RightHip = "mixamorig:RightUpLeg",
	RightKnee = "mixamorig:RightLeg",
	RightAnkle = "mixamorig:RightFoot",
}

type TposeJointSpec = {
	prop: string,
	boneProp: string,
	childProp: string,
}

type TposeChainSpec = {
	target: Vector3,
	joints: { TposeJointSpec },
}

local TPOSE_CHAINS: { TposeChainSpec } = {
	{
		target = Vector3.new(-1, 0, 0),
		joints = {
			{ prop = "LeftShoulderTposeAdjustment", boneProp = "LeftShoulder", childProp = "LeftElbow" },
			{ prop = "LeftElbowTposeAdjustment", boneProp = "LeftElbow", childProp = "LeftWrist" },
		},
	},
	{
		target = Vector3.new(1, 0, 0),
		joints = {
			{ prop = "RightShoulderTposeAdjustment", boneProp = "RightShoulder", childProp = "RightElbow" },
			{ prop = "RightElbowTposeAdjustment", boneProp = "RightElbow", childProp = "RightWrist" },
		},
	},
	{
		target = Vector3.new(0, -1, 0),
		joints = {
			{ prop = "LeftHipTposeAdjustment", boneProp = "LeftHip", childProp = "LeftKnee" },
			{ prop = "LeftKneeTposeAdjustment", boneProp = "LeftKnee", childProp = "LeftAnkle" },
		},
	},
	{
		target = Vector3.new(0, -1, 0),
		joints = {
			{ prop = "RightHipTposeAdjustment", boneProp = "RightHip", childProp = "RightKnee" },
			{ prop = "RightKneeTposeAdjustment", boneProp = "RightKnee", childProp = "RightAnkle" },
		},
	},
}

local TARGET_HEIGHT = 20.0
local TAIL_SOCKET_DIAMETER = 4.0

local function fromToRotation(a: Vector3, b: Vector3): CFrame
	local unitA = a.Unit
	local unitB = b.Unit
	local dot = math.clamp(unitA:Dot(unitB), -1, 1)
	if dot > 0.999999 then
		return CFrame.identity
	end
	if dot < -0.999999 then
		local ortho = if math.abs(unitA.X) < 0.9 then Vector3.new(1, 0, 0) else Vector3.new(0, 1, 0)
		return CFrame.fromAxisAngle(unitA:Cross(ortho).Unit, math.pi)
	end
	return CFrame.fromAxisAngle(unitA:Cross(unitB).Unit, math.acos(dot))
end

-- Computes exact bone-local *TposeAdjustment CFrames that align each A-pose limb chain
-- onto the canonical Roblox T-pose axes (-X left arm, +X right arm, -Y legs).
local function applyTposeAdjustments(rd: HumanoidRigDescription, referencePart: BasePart): number
	local refCF = referencePart.CFrame
	local adjustedCount = 0
	for _, chain in TPOSE_CHAINS do
		local prevDeltaWorld = CFrame.identity
		for _, joint in chain.joints do
			local parentBone = (rd :: any)[joint.boneProp]
			local childBone = (rd :: any)[joint.childProp]
			if
				typeof(parentBone) == "Instance"
				and parentBone:IsA("Bone")
				and typeof(childBone) == "Instance"
				and childBone:IsA("Bone")
			then
				local p0 = refCF:ToObjectSpace(parentBone.WorldCFrame)
				local c0 = refCF:ToObjectSpace(childBone.WorldCFrame)
				local deltaPos = c0.Position - p0.Position
				if deltaPos.Magnitude > 1e-4 then
					local localDir = p0:VectorToObjectSpace(deltaPos).Unit
					local curBoneRot = prevDeltaWorld * p0.Rotation
					local curDir = curBoneRot:VectorToWorldSpace(localDir)
					local worldDelta = fromToRotation(curDir, chain.target)
					local adj = curBoneRot:Inverse() * worldDelta * curBoneRot;
					(rd :: any)[joint.prop] = adj
					prevDeltaWorld = worldDelta * prevDeltaWorld
					adjustedCount += 1
				end
			end
		end
	end
	return adjustedCount
end

local function normalizeStageBosses(minStage: number, maxStage: number, removeWorkspaceSource: boolean)
	local prefabs = ServerStorage:WaitForChild("Prefabs")
	local stage1Folder = prefabs:FindFirstChild("Stage1")
	local stage1Boss = stage1Folder and stage1Folder:FindFirstChild("Boss")
	local tutorialFolder = prefabs:FindFirstChild("Tutorial")
	local tutorialBoss = tutorialFolder and tutorialFolder:FindFirstChild("Boss")
	local templateRd = (stage1Boss and stage1Boss:FindFirstChildWhichIsA("HumanoidRigDescription", true))
		or (tutorialBoss and tutorialBoss:FindFirstChildWhichIsA("HumanoidRigDescription", true))
	assert(templateRd ~= nil, "Missing ServerStorage.Prefabs.Stage1/Tutorial Boss HumanoidRigDescription template")

	local report = {}
	for stage = minStage, maxStage do
		local source = workspace:FindFirstChild("boss" .. tostring(stage))
			or workspace:FindFirstChild("Boss" .. tostring(stage))
			or workspace:FindFirstChild("stage" .. tostring(stage) .. "boss")
			or workspace:FindFirstChild("Stage" .. tostring(stage) .. "Boss")
		if not source or not source:IsA("Model") then
			table.insert(report, { stage = stage, status = "missing" })
			continue
		end

		local boss = source:Clone()
		boss.Name = "Boss"

		-- Remove any embedded scripts or legacy Humanoid
		for _, desc in boss:GetDescendants() do
			if desc:IsA("LuaSourceContainer") or desc:IsA("Humanoid") then
				desc:Destroy()
			end
		end

		-- Resolve primary skinned MeshPart
		local primary = boss.PrimaryPart
		if not primary or not primary:IsA("MeshPart") then
			for _, desc in boss:GetDescendants() do
				if desc:IsA("MeshPart") and desc:FindFirstChildWhichIsA("Bone", true) then
					primary = desc
					break
				end
			end
		end
		assert(primary ~= nil and primary:IsA("MeshPart"), "Stage" .. stage .. " missing skinned MeshPart")
		boss.PrimaryPart = primary

		-- Scale model so height is exact 20.0 studs and align upright at origin facing -Z
		primary.PivotOffset = CFrame.identity
		local _, rawSize = boss:GetBoundingBox()
		assert(rawSize.Y > 0.1, "Stage" .. stage .. " invalid bounding height")
		boss:ScaleTo(boss:GetScale() * (TARGET_HEIGHT / rawSize.Y))

		local _, scaledSize = boss:GetBoundingBox()
		primary.PivotOffset = CFrame.new(0, -primary.Size.Y * 0.5, 0)
		boss:PivotTo(CFrame.new(0, 0, 0))
		primary.Anchored = false
		primary.CanCollide = true
		primary.CanQuery = true
		primary.Massless = false

		-- Ensure AnimationController + Animator
		local animCtrl = boss:FindFirstChildWhichIsA("AnimationController", true)
		if not animCtrl then
			animCtrl = Instance.new("AnimationController")
			animCtrl.Name = "AnimationController"
			animCtrl.Parent = boss
		end
		if not animCtrl:FindFirstChildWhichIsA("Animator") then
			local animator = Instance.new("Animator")
			animator.Parent = animCtrl
		end

		-- Index Mixamo bones
		local bonesByName: { [string]: Bone } = {}
		for _, desc in boss:GetDescendants() do
			if desc:IsA("Bone") then
				bonesByName[desc.Name] = desc
			end
		end

		-- Rebuild HumanoidRigDescription with all 19 bone links pointing inside this boss
		for _, oldRd in boss:GetDescendants() do
			if oldRd:IsA("HumanoidRigDescription") then
				oldRd:Destroy()
			end
		end
		local rd = templateRd:Clone()
		rd:ClearAllChildren()
		local boundCount = 0
		for prop, boneName in RIG_BONE_MAP do
			local bone = bonesByName[boneName]
			if bone then
				(rd :: any)[prop] = bone
				boundCount += 1
			end
		end
		rd.Parent = boss

		-- Attach rear Tail socket Part (4x4x4 Ball) raycast-fitted to the pelvis back surface
		local hips = bonesByName["mixamorig:Hips"] or bonesByName["Hips"]
		assert(hips ~= nil, "Stage" .. stage .. " missing mixamorig:Hips bone")
		for _, oldTail in boss:GetDescendants() do
			if
				oldTail:IsA("BasePart") and (oldTail.Name == "Tail" or oldTail:GetAttribute("BreakPartId") == "Tail")
			then
				oldTail:Destroy()
			end
		end

		-- Temporarily place in Workspace so Bone.WorldCFrame is live for T-pose calibration and rear skin raycast
		boss.Parent = workspace
		local tposeAdjusted = applyTposeAdjustments(rd, primary)
		local hipsPos = hips.WorldPosition
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Include
		rayParams.FilterDescendantsInstances = { primary }
		local probeOrigin = Vector3.new(hipsPos.X, hipsPos.Y - 1.2, hipsPos.Z + 16)
		local hit = workspace:Raycast(probeOrigin, Vector3.new(0, 0, -24), rayParams)
		local tailPos: Vector3
		if hit then
			tailPos = hit.Position + Vector3.new(0, 0, 0.35)
		else
			-- Fallback to rear face of primary mesh bounding box at hips height
			local rearZ = primary.Position.Z + primary.Size.Z * 0.46
			tailPos = Vector3.new(hipsPos.X, hipsPos.Y - 1.2, rearZ)
		end

		local tail = Instance.new("Part")
		tail.Name = "Tail"
		tail.Shape = Enum.PartType.Ball
		tail.Size = Vector3.new(TAIL_SOCKET_DIAMETER, TAIL_SOCKET_DIAMETER, TAIL_SOCKET_DIAMETER)
		tail.CFrame = CFrame.new(tailPos)
		tail.Material = Enum.Material.SmoothPlastic
		tail.Color = Color3.fromRGB(206, 206, 211)
		tail.Anchored = false
		tail.CanCollide = false
		tail.CanTouch = false
		tail.CanQuery = true
		tail.Massless = true
		tail:SetAttribute("BreakPartId", "Tail")
		tail:SetAttribute("HitZone", "Normal")
		tail:SetAttribute("HitZoneMult", 1.1)
		tail:SetAttribute("BreakThresholdRatio", 0.25)

		local att = Instance.new("Attachment")
		att.Name = "TailAttachment"
		att.CFrame = tail.CFrame:ToObjectSpace(hips.WorldCFrame)
		att.Parent = tail

		local joint = Instance.new("RigidConstraint")
		joint.Attachment0 = hips
		joint.Attachment1 = att
		joint.Parent = tail

		tail.Parent = primary

		-- Place into ServerStorage.Prefabs.Stage<N>/Boss
		local stageName = "Stage" .. tostring(stage)
		local stageFolder = prefabs:FindFirstChild(stageName)
		if not stageFolder then
			stageFolder = Instance.new("Folder")
			stageFolder.Name = stageName
			stageFolder.Parent = prefabs
		end
		local oldBoss = stageFolder:FindFirstChild("Boss")
		if oldBoss then
			oldBoss:Destroy()
		end
		boss.Parent = stageFolder

		if removeWorkspaceSource then
			source:Destroy()
		end

		table.insert(report, {
			stage = stage,
			status = "ok",
			scaledSize = {
				math.floor(scaledSize.X * 100) / 100,
				math.floor(scaledSize.Y * 100) / 100,
				math.floor(scaledSize.Z * 100) / 100,
			},
			boundRigBones = boundCount,
			tposeAdjusted = tposeAdjusted,
			tailHit = hit ~= nil,
			tailPos = {
				math.floor(tailPos.X * 100) / 100,
				math.floor(tailPos.Y * 100) / 100,
				math.floor(tailPos.Z * 100) / 100,
			},
			hipsY = math.floor(hipsPos.Y * 100) / 100,
		})
	end

	return HttpService:JSONEncode(report)
end

return normalizeStageBosses
