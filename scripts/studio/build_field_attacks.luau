--!strict
-- Original R15 key poses. Times are authored here on the asset, never scheduled by the client.
assert(not game:GetService("RunService"):IsRunning(), "Edit only")
local folder = game:GetService("ReplicatedStorage"):WaitForChild("LocalMonsterKFS")
local function joint(parent: Instance, name: string, pitch: number, yaw: number?, roll: number?): Pose
	local pose = Instance.new("Pose")
	pose.Name = name
	pose.CFrame = CFrame.Angles(math.rad(pitch), math.rad(yaw or 0), math.rad(roll or 0))
	pose.EasingStyle = Enum.PoseEasingStyle.Cubic
	pose.EasingDirection = Enum.PoseEasingDirection.InOut
	pose.Parent = parent
	return pose
end

local function marker(k: Keyframe, name: string)
	local m = Instance.new("KeyframeMarker")
	m.Name = name
	k:AddMarker(m)
end
-- Time, torso pitch/yaw, right shoulder pitch/roll, elbow, wrist,
-- left shoulder pitch/roll, elbow, leg compression.
local function guard(t: number): { number }
	return { t, -4, -6, 18, 10, 18, -12, 20, -12, 25, 5 }
end
local clips: { KeyframeSequence } = {}
local function clip(name: string, keys: { { number } })
	local seq = Instance.new("KeyframeSequence")
	seq.Name = "Mob_R15_Attack_" .. name
	seq.Loop = false
	seq.Priority = Enum.AnimationPriority.Action
	seq:SetAttribute("FieldAttackVersion", 1)
	local previous = -1
	for i, k in keys do
		assert(k[1] > previous and #k == 11)
		previous = k[1]
		local key = Instance.new("Keyframe")
		key.Time = k[1]
		key.Name = ({ "Guard", "Windup", "Lock", "Contact", "FollowThrough", "Recover", "Guard" })[i]
		local root = joint(key, "HumanoidRootPart", 0)
		local hips = joint(root, "LowerTorso", 0, k[3] * 0.2)
		local chest = joint(hips, "UpperTorso", k[2], k[3])
		joint(chest, "Head", -k[2] * 0.6, -k[3] * 0.72)
		local arm = joint(chest, "RightUpperArm", k[4], 0, k[5])
		joint(joint(arm, "RightLowerArm", k[6]), "RightHand", k[7])
		local other = joint(chest, "LeftUpperArm", k[8], 0, k[9])
		joint(joint(other, "LeftLowerArm", k[10]), "LeftHand", 0)
		for _, side in { "Left", "Right" } do
			local bend = k[11] * (if side == "Left" then 1 else 0.65)
			local thigh = joint(hips, side .. "UpperLeg", bend)
			joint(joint(thigh, side .. "LowerLeg", -2 * bend), side .. "Foot", bend)
		end
		if i == 2 then
			marker(key, "Telegraph")
		end
		if i == 4 then
			marker(key, "HitStart")
			marker(key, "SFX")
		end
		if i == 5 then
			marker(key, "HitEnd")
		end
		seq:AddKeyframe(key)
	end
	local markers: { [string]: number } = {}
	for _, k in seq:GetKeyframes() do
		assert(k:FindFirstChild("RightHand", true) and k:FindFirstChild("LeftFoot", true))
		for _, m in k:GetMarkers() do
			assert(not markers[m.Name])
			markers[m.Name] = k.Time
		end
	end
	assert(
		markers.Telegraph < markers.HitStart and markers.HitStart < markers.HitEnd and markers.SFX == markers.HitStart
	)
	table.insert(clips, seq)
end
clip("Slam", {
	guard(0),
	{ 0.16, 5, -18, 108, 28, 30, -16, 50, -23, 18, 12 },
	{ 0.34, 12, -23, 159, 16, 15, -28, 93, -18, 9, 6 },
	{ 0.46, -28, 8, 44, -8, 5, -34, -12, -32, 23, 27 },
	{ 0.55, -32, 12, 39, -10, 7, -36, -17, -30, 23, 29 },
	{ 0.72, -14, 6, 29, 2, 15, -25, 12, -18, 29, 14 },
	guard(0.9),
})
clip("Throw", {
	guard(0),
	{ 0.18, 2, -26, -26, 25, 22, 8, 56, -26, 15, 16 },
	{ 0.42, 11, -34, 139, 38, 45, 12, 81, -14, 8, 9 },
	{ 0.6, -13, 14, 117, 8, 5, -10, -11, -35, 22, 18 },
	{ 0.7, -18, 26, 58, -16, 8, -23, -23, -32, 19, 21 },
	{ 0.88, -8, 8, 25, 0, 16, -9, 0, -20, 21, 12 },
	guard(1.1),
})
clip("Shoot", {
	guard(0),
	{ 0.14, -4, -12, 71, 4, 24, 0, 57, -5, 41, 10 },
	{ 0.32, -7, -4, 93, 0, 4, 0, 66, 5, 35, 12 },
	{ 0.4, -7, -4, 93, 0, 4, 0, 66, 5, 35, 12 },
	{ 0.48, 0, -9, 97, 4, 17, 2, 62, 1, 45, 8 },
	{ 0.7, -8, 7, 46, 6, 29, -8, 32, 7, 57, 12 },
	guard(0.95),
})
clip("Thrust", {
	guard(0),
	{ 0.14, -6, -22, -13, 21, 41, -24, 53, -24, 15, 14 },
	{ 0.31, 4, -31, -33, 13, 43, -20, 65, -18, 12, 16 },
	{ 0.43, -16, 15, 66, -9, 4, -54, -14, -33, 22, 20 },
	{ 0.52, -17, 17, 70, -8, 3, -55, -19, -32, 19, 21 },
	{ 0.67, -7, -9, 9, 10, 28, -18, 23, -18, 24, 13 },
	guard(0.84),
})
clip("Charge", {
	guard(0),
	{ 0.2, -8, -18, -12, 13, 24, -8, 46, -10, 18, 20 },
	{ 0.48, -21, -25, 44, 10, 17, -34, 60, -7, 22, 28 },
	{ 0.6, -24, 7, 68, 0, 6, -52, -21, -26, 18, 15 },
	{ 0.84, -18, 12, 67, 1, 6, -52, -24, -21, 21, 20 },
	{ 1.02, -12, 4, 37, 8, 12, -24, 19, -14, 20, 11 },
	guard(1.24),
})
local added = 0
for _, seq in clips do
	local old = folder:FindFirstChild(seq.Name)
	assert(not old or old:GetAttribute("FieldAttackVersion") == 1, "Occupied clip " .. seq.Name)
end
for _, seq in clips do
	if folder:FindFirstChild(seq.Name) then
		seq:Destroy()
	else
		seq.Parent = folder
		added += 1
	end
end
return "Added " .. added .. " of " .. #clips .. " field clips"
