--!strict
-- Use the Studio library if present. Rebuild missing silhouettes after a fresh Rojo sync.
local ROUND_COLLIDER_NAME = "Tail_Collider"
local ROUND_COLLIDER_RADIUS_SCALE = 1.35
local ROUND_COLLIDER_DROP_STUDS = 0.6

-- Adds an invisible, enlarged and lowered hit volume to a spawned Round tail so short, high tails still
-- register on melee swings. Runs after arena scaling so the drop stays 0.6 world studs.
local function attachRoundCollider(bossModel: Model): BasePart?
	local rig = bossModel:FindFirstChild("Round")
	if rig == nil or not rig:IsA("Model") then
		return nil
	end
	local existing = rig:FindFirstChild(ROUND_COLLIDER_NAME)
	if existing ~= nil and existing:IsA("BasePart") then
		return existing
	end
	local base = rig.PrimaryPart or rig:FindFirstChild("Tail")
	if base == nil or not base:IsA("BasePart") or base:GetAttribute("BreakPartId") ~= "Tail" then
		return nil
	end
	local joint = base:FindFirstChildOfClass("RigidConstraint")
	local hips = if joint ~= nil then joint.Attachment0 else nil
	local baseAtt = if joint ~= nil then joint.Attachment1 else nil
	if hips == nil or baseAtt == nil then
		return nil
	end
	local diameter = math.max(base.Size.X, base.Size.Y, base.Size.Z) * ROUND_COLLIDER_RADIUS_SCALE
	local drop = Vector3.new(0, -ROUND_COLLIDER_DROP_STUDS, 0)
	local collider = Instance.new("Part")
	collider.Name = ROUND_COLLIDER_NAME
	collider.Shape = Enum.PartType.Ball
	collider.Size = Vector3.one * diameter
	collider.CFrame = base.CFrame + drop
	collider.Transparency = 1
	collider.CastShadow = false
	collider.CanCollide = false
	collider.CanTouch = false
	collider.CanQuery = true
	collider.Massless = true
	collider.Anchored = false
	collider:SetAttribute("BreakPartId", "Tail")
	collider:SetAttribute("TailCollider", true)
	local att = Instance.new("Attachment")
	att.Name = "TailAttachment"
	att.CFrame = collider.CFrame:ToObjectSpace(base.CFrame * baseAtt.CFrame)
	att.Parent = collider
	local constraint = Instance.new("RigidConstraint")
	constraint.Attachment0 = hips
	constraint.Attachment1 = att
	constraint.Parent = collider
	collider.Parent = rig
	return collider
end

-- With no argument, ensures the library. With a spawned boss, attaches its Round tail collider.
local function ensure(spawnedBoss: Model?): number
	if spawnedBoss ~= nil then
		return if attachRoundCollider(spawnedBoss) ~= nil then 1 else 0
	end
	local prefabs = game:GetService("ServerStorage"):WaitForChild("Prefabs")
	local folder = prefabs:FindFirstChild("GymTails") or Instance.new("Folder")
	folder.Name = "GymTails"
	folder.Parent = prefabs
	local profiles = {
		Round = { { 0, 0, 2 }, { 1.28, 0.12, 0.89 } },
		Straight = {
			{ 0, 0, 1.72 },
			{ -0.1, 1.28, 1.55 },
			{ -0.16, 2.5, 1.31 },
			{ -0.22, 3.6, 1.08 },
			{ -0.26, 4.55, 0.81 },
			{ -0.3, 5.3, 0.56 },
			{ -0.33, 5.86, 0.34 },
		},
		CurlUp = {
			{ 0, 0, 1.38 },
			{ 0.38, 1.32, 1.58 },
			{ 1.25, 2.25, 1.81 },
			{ 2.7, 2.5, 1.89 },
			{ 4, 1.98, 1.56 },
			{
				4.66,
				0.9,
				1.12,
			},
			{
				4.65,
				-0.15,
				0.7,
			},
		},
		Droop = {
			{ 0, 0, 1.25 },
			{ -0.4, 1.05, 1.19 },
			{ -1.38, 1.8, 1.07 },
			{ -2.42, 2.05, 0.95 },
			{ -3.39, 2.26, 0.82 },
			{ -4.14, 2.85, 0.89 },
			{ -4.21, 3.87, 1.18 },
		},
	}
	for name, profile in profiles do
		if folder:FindFirstChild(name) then
			continue
		end
		local rig = Instance.new("Model")
		rig.Name = name
		for i, point in profile do
			local part = Instance.new("Part")
			part.Name = if i == 1 then "Tail" else "Tail_" .. i
			part.Shape = Enum.PartType.Ball
			part.Size = Vector3.one * point[3] * 2
			part.Position = Vector3.new(0, point[1], point[2])
			part.Color = if i == #profile then Color3.fromRGB(255, 241, 204) else Color3.fromRGB(206, 206, 211)
			part.Material = Enum.Material.SmoothPlastic
			part:SetAttribute("TailAccent", i == #profile)
			part:SetAttribute("BreakPartId", "Tail")
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = true
			part.Massless = true
			part.Anchored = false
			part.Parent = rig
			if i == 1 then
				rig.PrimaryPart = part
			end
		end
		rig.Parent = folder
	end
	return #folder:GetChildren()
end
return ensure
