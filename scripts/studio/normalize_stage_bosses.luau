--!strict
-- Studio Edit utility: normalize Workspace.boss<N> imports into ServerStorage.Prefabs.Stage<N>/Boss.
-- Matches Tutorial.Boss / Stage1.Boss contract:
--   1) Height = 20.0 studs, upright -Z facing, bottom-center PivotOffset, PrimaryPart = skinned MeshPart
--   2) AnimationController + Animator
--   3) HumanoidRigDescription cloned from Tutorial.Boss with all 19 mixamorig:* bone refs rebound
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

local TARGET_HEIGHT = 20.0
local TAIL_SOCKET_DIAMETER = 4.0

local function normalizeStageBosses(minStage: number, maxStage: number, removeWorkspaceSource: boolean)
	local prefabs = ServerStorage:WaitForChild("Prefabs")
	local tutorialFolder = prefabs:FindFirstChild("Tutorial")
	local tutorialBoss = tutorialFolder and tutorialFolder:FindFirstChild("Boss")
	local templateRd = tutorialBoss and tutorialBoss:FindFirstChildWhichIsA("HumanoidRigDescription", true)
	assert(templateRd ~= nil, "Missing ServerStorage.Prefabs.Tutorial.Boss.HumanoidRigDescription template")

	local report = {}
	for stage = minStage, maxStage do
		local source = workspace:FindFirstChild("boss" .. tostring(stage))
			or workspace:FindFirstChild("Boss" .. tostring(stage))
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

		-- Temporarily place in Workspace to raycast exact rear skin surface at hips height
		boss.Parent = workspace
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
