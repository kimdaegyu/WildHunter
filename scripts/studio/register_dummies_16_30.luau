--!strict
-- TASK-263, Edit mode. Insert each approved GLB model inside its own folder
-- Workspace.TASK263_Imports.Lv16 .. Lv30. REGISTER validates all before parenting.
-- AUDIT is read-only. PREVIEW takes firstLevel and view. CLEANUP restores the camera.
local mode: string = "AUDIT"
local firstLevel = 16
local view = 1 -- front, elevated left, low right
local prefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs") :: Folder
local history = game:GetService("ChangeHistoryService")
assert(not game:GetService("RunService"):IsRunning())
local height = 6.72
local postSize = Vector3.new(3.60, 0.42, 2.82)
local wood = Color3.fromRGB(153, 96, 56)
local gap = 0.008
local rootY = height * 0.48
-- Roblox's GLB importer reverses the normalized front in mesh-local space.
-- Keep the root facing -Z and bake the compensating yaw into the Waist rest pose.
local bodyFrame = CFrame.new(0, height / 2, 0) * CFrame.Angles(0, math.pi, 0)
local sizes: { [number]: Vector3 } = {
	[16] = Vector3.new(5.076703, height, 2.351607),
	[17] = Vector3.new(5.602357, height, 3.098588),
	[18] = Vector3.new(5.104369, height, 2.157945),
	[19] = Vector3.new(5.331414, height, 2.7277),
	[20] = Vector3.new(4.352877, height, 2.064658),
	[21] = Vector3.new(5.055889, height, 2.521056),
	[22] = Vector3.new(5.046914, height, 2.24),
	[23] = Vector3.new(6.378083, height, 3.169316),
	[24] = Vector3.new(4.642192, height, 2.774795),
	[25] = Vector3.new(4.652138, height, 2.222534),
	[26] = Vector3.new(5.259538, height, 2.015466),
	[27] = Vector3.new(5.906682, height, 2.005782),
	[28] = Vector3.new(4.734965, height, 1.766984),
	[29] = Vector3.new(5.878357, height, 2.143562),
	[30] = Vector3.new(5.773151, height, 2.695891),
}
local function name(level: number)
	return "TrainingDummy_Lv" .. level
end
local function texture(body: MeshPart)
	local sa = body:FindFirstChildOfClass("SurfaceAppearance")
	return if sa and sa.ColorMap ~= "" then sa.ColorMap else body.TextureID
end
local function configure(part: BasePart, cf: CFrame, anchored: boolean)
	part.CFrame = cf
	part.Anchored = anchored
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
end
local function assemble(level: number, source: MeshPart)
	local model = Instance.new("Model")
	model.Name = name(level)
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	configure(root, CFrame.new(0, rootY, 0), true)
	root.Parent = model
	model.PrimaryPart = root
	for key, pos in
		{ VFX_Origin = Vector3.new(0, height * 0.12, -0.5), UI_Overhead = Vector3.new(0, height - rootY + 1, 0) }
	do
		local a = Instance.new("Attachment")
		a.Name = key
		a.Position = pos
		a.Parent = root
	end
	local body = source:Clone()
	for _, child in body:GetChildren() do
		if not child:IsA("SurfaceAppearance") then
			child:Destroy()
		end
	end
	body.Name = "Body"
	body.PivotOffset = CFrame.identity
	body.Size = sizes[level]
	body.Massless = true
	if body.DoubleSided then
		body.DoubleSided = false
	end
	configure(body, bodyFrame, false)
	body.Parent = model
	local waist = Instance.new("Motor6D")
	waist.Name = "Waist"
	waist.Part0 = root
	waist.Part1 = body
	waist.C0 = root.CFrame:ToObjectSpace(body.CFrame)
	waist.C1 = CFrame.identity
	waist.Parent = root
	local post = Instance.new("Part")
	post.Name = "Post"
	post.Size = postSize
	post.Material = Enum.Material.Wood
	post.Color = wood
	post.TopSurface = Enum.SurfaceType.Smooth
	post.BottomSurface = Enum.SurfaceType.Smooth
	configure(post, CFrame.new(0, -gap - postSize.Y / 2, 0), true)
	post.Parent = model
	local controller = Instance.new("AnimationController")
	Instance.new("Animator").Parent = controller
	controller.Parent = model
	model:SetAttribute("FrontYawDeg", 0)
	return model
end
local function audit(model: Model, level: number)
	local m: any = model
	local b: MeshPart = m.Body
	local root = m.HumanoidRootPart
	local post = m.Post
	local motor = root.Waist
	assert(model.Name == name(level) and model.PrimaryPart == root and model:GetAttribute("FrontYawDeg") == 0)
	assert(
		root.Anchored
			and root.Size == Vector3.new(2, 2, 1)
			and root.Transparency == 1
			and root.CFrame == CFrame.new(0, rootY, 0)
	)
	assert(root.VFX_Origin:IsA("Attachment") and root.UI_Overhead:IsA("Attachment"))
	assert(m.AnimationController.Animator:IsA("Animator"))
	assert(motor:IsA("Motor6D") and motor.Part0 == root and motor.Part1 == b and motor.C1 == CFrame.identity)
	assert(motor.C0 == root.CFrame:ToObjectSpace(b.CFrame))
	assert(b:IsA("MeshPart") and not b.DoubleSided and not b.Anchored and b.Massless and b.Transparency == 0)
	assert(b.MeshId ~= "" and texture(b) ~= "" and b.CFrame == bodyFrame)
	assert((b.Size - sizes[level]).Magnitude < 0.0001 and b.Size.X <= 6.70)
	assert(post.Anchored and post.Size == postSize and post.Material == Enum.Material.Wood and post.Color == wood)
	local parts, motors = 0, 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			assert(not d.CanCollide and not d.CanTouch and not d.CanQuery)
		elseif d:IsA("Motor6D") then
			motors += 1
		else
			assert(
				d:IsA("Attachment") or d:IsA("AnimationController") or d:IsA("Animator") or d:IsA("SurfaceAppearance"),
				d.ClassName
			)
		end
	end
	-- Exactly two visible solids, separated in Y. No separate trim or decal layers.
	assert(parts == 3 and motors == 1)
	local clearance = b.Position.Y - b.Size.Y / 2 - post.Position.Y - post.Size.Y / 2
	assert(math.abs(clearance - gap) < 0.00001 and post.Position.X == 0 and post.Position.Z == 0)
	local _, size = model:GetBoundingBox()
	-- Studio may quantize aggregate mesh bounds. Check the actual part gap separately above.
	assert(math.abs(size.Y - 7.148) < 0.001)
	return string.format("%d %.6f %.6f %.6f %.6f %s %s", level, size.X, size.Y, size.Z, clearance, b.MeshId, texture(b))
end
local previewName = "TASK263_Preview"
local camera = workspace.CurrentCamera :: Camera
local function cleanup()
	local folder = workspace:FindFirstChild(previewName)
	if folder then
		assert(folder:GetAttribute("Task") == 263)
		camera.CFrame = folder:GetAttribute("SavedCamera") :: CFrame
		camera.Focus = folder:GetAttribute("SavedFocus") :: CFrame
		camera.FieldOfView = folder:GetAttribute("SavedFov") :: number
		folder:Destroy()
	end
end
local function preview()
	cleanup()
	assert(firstLevel >= 16 and firstLevel <= 28 and view >= 1 and view <= 3)
	local folder = Instance.new("Folder")
	folder.Name = previewName
	folder:SetAttribute("Task", 263)
	folder:SetAttribute("SavedCamera", camera.CFrame)
	folder:SetAttribute("SavedFocus", camera.Focus)
	folder:SetAttribute("SavedFov", camera.FieldOfView)
	folder.Parent = workspace
	local center = Vector3.new(0, 550, 0)
	for i, level in { 15, firstLevel, firstLevel + 1, firstLevel + 2 } do
		local copy = (prefabs:FindFirstChild(name(level)) :: Model):Clone()
		local pos = center + Vector3.xAxis * ((2.5 - i) * 7.4)
		local frame = CFrame.new(pos) * CFrame.Angles(0, math.rad(({ 0, 38, -38 })[view]), 0)
		copy:PivotTo(frame)
		local base = copy:FindFirstChild("Post", true) :: BasePart
		copy:PivotTo(frame + (pos - base.Position + Vector3.yAxis * (base.Size.Y / 2)))
		copy.Parent = folder
	end
	local pad = Instance.new("Part")
	pad.Size = Vector3.new(32, 0.25, 9)
	configure(pad, CFrame.new(center - Vector3.yAxis * 0.125), true)
	pad.Material = Enum.Material.SmoothPlastic
	pad.Color = Color3.fromRGB(105, 115, 134)
	pad.Parent = folder
	local target = center + Vector3.yAxis * 3.4
	camera.FieldOfView = 23
	camera.CFrame = CFrame.lookAt(target + Vector3.new(0, ({ 0, 12, -3 })[view], -35), target)
	camera.Focus = CFrame.new(target)
end
local report = {}
if mode == "CLEANUP" then
	cleanup()
elseif mode == "PREVIEW" then
	preview()
else
	assert(mode == "AUDIT" or mode == "REGISTER")
	local staged = {}
	for level = 16, 30 do
		local model = prefabs:FindFirstChild(name(level)) :: Model?
		if mode == "REGISTER" then
			assert(not model, "Existing prefab: " .. name(level))
			local slot = (workspace:FindFirstChild("TASK263_Imports") :: Folder):FindFirstChild("Lv" .. level) :: Folder
			local mesh: MeshPart? = nil
			for _, item in slot:GetDescendants() do
				if item:IsA("MeshPart") then
					assert(not mesh, "Multiple meshes")
					mesh = item
				end
			end
			assert(mesh and mesh.MeshSize.Y > 0, "Missing mesh " .. level)
			assert(
				(mesh.MeshSize * (height / mesh.MeshSize.Y) - sizes[level]).Magnitude < 0.02,
				"Unexpected mesh bounds " .. level
			)
			model = assemble(level, mesh)
			table.insert(staged, model)
		end
		assert(model, "Missing " .. name(level))
		table.insert(report, audit(model, level))
	end
	for _, model in staged do
		model.Parent = prefabs
	end
end
if mode ~= "AUDIT" then
	history:SetWaypoint("TASK-263 " .. mode)
end
return table.concat(report, "\n")
