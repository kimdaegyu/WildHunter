--!strict
-- TASK-262. Run in Edit mode. AUDIT is read-only. TEST works on detached copies.
-- Change to MESH for triangle inspection or APPLY after reviewing TEST.
local mode: string = "AUDIT"
assert(not game:GetService("RunService"):IsRunning())
local prefabs = game:GetService("ServerStorage"):FindFirstChild("Prefabs") :: Folder
local report = {}
local function log(...: any)
	local row = {}
	for _, v in { ... } do
		table.insert(row, tostring(v))
	end
	table.insert(report, table.concat(row, " "))
end

local function axes(b: BasePart)
	local c = b.CFrame
	return { c.XVector, c.YVector, c.ZVector }
end
local function half(b: BasePart)
	return { b.Size.X / 2, b.Size.Y / 2, b.Size.Z / 2 }
end
local function bounds(b: BasePart)
	local h = half(b)
	local r = 0
	for i, u in axes(b) do
		r += math.abs(u.Y) * h[i]
	end
	return b.Position.Y - r, b.Position.Y + r
end

-- SAT on the two in-plane axes of each oriented rectangle. Edge contact has zero area.
local function radius(a, h, i, u)
	local r = 0
	for j, v in a do
		if j ~= i then
			r += h[j] * math.abs(v:Dot(u))
		end
	end
	return r
end
local function overlaps(a, h, i, b, k, j, d)
	for _, u in { a[i % 3 + 1], a[(i + 1) % 3 + 1], b[j % 3 + 1], b[(j + 1) % 3 + 1] } do
		if math.abs(d:Dot(u)) >= radius(a, h, i, u) + radius(b, k, j, u) - 0.00001 then
			return false
		end
	end
	return true
end
local function flat(p: BasePart, i: number)
	return p:IsA("Part") and (p.Shape == Enum.PartType.Block or (p.Shape == Enum.PartType.Cylinder and i == 1))
end
-- MESH checks exact coincident triangles even when UV seams split vertex IDs.
local checked: { [string]: number } = {}
local function duplicates(part: MeshPart)
	local key = part.MeshId
	if checked[key] then
		return checked[key]
	end
	local mesh = game:GetService("AssetService"):CreateEditableMeshAsync(part.MeshContent)
	assert(mesh)
	local positions = {}
	for _, id in mesh:GetVertices() do
		positions[id] = tostring(mesh:GetPosition(id))
	end
	local seen = {}
	local count = 0
	for _, id in mesh:GetFaces() do
		local points = {}
		for _, v in mesh:GetFaceVertices(id) do
			table.insert(points, positions[v])
		end
		table.sort(points)
		local face = table.concat(points, "|")
		if seen[face] then
			count += 1
		end
		seen[face] = true
	end
	mesh:Destroy()
	checked[key] = count
	return count
end
local function audit(parts: { BasePart })
	local counts = {}
	local function hit(key: string)
		counts[key] = (counts[key] or 0) + 1
	end
	local decals = {}
	for n, p in parts do
		if mode == "MESH" and p:IsA("MeshPart") then
			local count = duplicates(p)
			if count > 0 then
				counts["triangles:" .. p.Name] = count
			end
		end
		if p:IsA("MeshPart") and p.DoubleSided then
			hit("DoubleSided:" .. p.Name)
		end
		local layers = {}
		for _, v in p:GetChildren() do
			if v:IsA("Decal") then
				local key = v.Face.Name .. v.ZIndex
				if layers[key] then
					hit("layer:" .. p.Name .. key)
				end
				layers[key] = true
				decals[p] = decals[p] or {}
				table.insert(decals[p], p.CFrame:VectorToWorldSpace(Vector3.FromNormalId(v.Face)))
			end
		end
		local a, h = axes(p), half(p)
		for m = 1, n - 1 do
			local q = parts[m]
			local d = q.Position - p.Position
			if d.Magnitude > (p.Size.Magnitude + q.Size.Magnitude) / 2 then
				continue
			end
			if p.CFrame == q.CFrame and p.Size == q.Size then
				hit("duplicate?:" .. p.Name .. "/" .. q.Name)
			end
			local b, k = axes(q), half(q)
			for i, u in a do
				for j, v in b do
					if math.abs(u:Dot(v)) < 0.999999 or not overlaps(a, h, i, b, k, j, d) then
						continue
					end
					for _, s in { -1, 1 } do
						for _, t in { -1, 1 } do
							local gap = math.abs(d:Dot(u) + t * k[j] * u:Dot(v) - s * h[i])
							if gap > 0.012 then
								continue
							end
							local kind = if not (flat(p, i) and flat(q, j))
								then "box"
								elseif s * t * u:Dot(v) < 0 then "opposed"
								else "flat"
							hit(kind .. ":" .. p.Name .. "/" .. q.Name .. "/" .. i)
							for part, normal in { [p] = u * s, [q] = v * t } do
								for _, face in decals[part] or {} do
									if face:Dot(normal) > 0.99999 then
										hit("decal:" .. part.Name)
									end
								end
							end
						end
					end
				end
			end
		end
	end
	return game:GetService("HttpService"):JSONEncode(counts)
end

-- Only adjust the authored armor layout. Position updates the weld offset
-- without dragging the attached limb. Derive targets from unchanged landmarks.
local function repair(dummy: Model, post: BasePart, feet: number, plot: boolean)
	local primary = dummy.PrimaryPart
	assert(primary and primary.Name == "HumanoidRootPart" and feet < math.huge)
	local joints = {}
	for _, item in dummy:GetDescendants() do
		if item:IsA("Motor6D") or item:IsA("WeldConstraint") then
			joints[item] = { item.Part0, item.Part1 }
		end
	end
	local y = feet - 0.008 - post.Size.Y / 2
	if plot then
		local ring = dummy.Parent:FindFirstChild("DummyAutoRing", true) :: BasePart
		local pad = dummy.Parent:FindFirstChild("PadInterior", true) :: BasePart
		local _, surface = bounds(pad)
		assert(math.abs(surface) < 0.0001 and math.abs(ring.CFrame.XVector.Y) > 0.99999)
		-- PadInterior is outside the allowed edit set. Reserve 0.015 for the runtime dirt pad.
		ring.Size = Vector3.new(0.04, ring.Size.Y, ring.Size.Z)
		ring.Position = Vector3.new(ring.Position.X, 0.055, ring.Position.Z)
		local lift = 0.09 + post.Size.Y / 2 - y
		if math.abs(lift) > 0.00001 then
			dummy:PivotTo(dummy:GetPivot() + Vector3.yAxis * lift)
		end
		y = 0.09 + post.Size.Y / 2
		for _, name in { "LeftFoot", "RightFoot" } do
			local foot = dummy:FindFirstChild(name) :: BasePart
			if math.abs(foot.Size.X - 0.55) < 0.0001 then
				foot.Size += Vector3.xAxis * 0.04
			end
		end
	else
		local armor = dummy:FindFirstChild("Armor")
		if armor then
			for _, part in armor:GetChildren() do
				if not part:IsA("BasePart") then
					continue
				end
				local pos = part.Position
				if part.Name == "Spike" then
					local mount = part:FindFirstChild("Mount") :: WeldConstraint
					local index = math.round((math.abs(pos.X) - 1.5) / 0.22)
					assert(math.abs(index) <= 1 and mount.Part0 and mount.Part1 == part)
					local z = mount.Part0.Position.Z - 0.12 + index * 0.02
					if math.abs(pos.Z - z) > 0.00001 then
						assert(math.abs(pos.Z - z) < 0.025)
						part.Position = Vector3.new(pos.X, pos.Y, z)
					end
				elseif part.Name == "Crown" and math.abs(pos.Z + 0.45) < 0.0001 then
					part.Position -= Vector3.zAxis * 0.02
				end
			end
		end
	end
	post.Anchored = true
	post.CanCollide = false
	post.CanQuery = false
	if math.abs(post.Position.Y - y) > 0.00001 then
		post.Position = Vector3.new(post.Position.X, y, post.Position.Z)
	end
	assert(dummy.PrimaryPart == primary)
	for joint, pair in joints do
		assert(joint.Part0 == pair[1] and joint.Part1 == pair[2])
	end
end
local function bodyHeight(dummy: Model)
	local copy = dummy:Clone()
	local post = copy:FindFirstChild("Post", true) :: BasePart
	post:Destroy()
	local _, size = copy:GetBoundingBox()
	copy:Destroy()
	return size.Y
end
local function process(source: Model, plot: boolean)
	local model = if mode == "TEST" then source:Clone() else source
	local dummy = if plot then model:FindFirstChild("TrainingDummy", true) :: Model else model
	local post = dummy:FindFirstChild("Post", true) :: BasePart
	local parts = {}
	local feet = math.huge
	local function measure()
		feet = math.huge
		for _, v in parts do
			if v ~= post and v:IsDescendantOf(dummy) then
				local y = bounds(v)
				if v.Name == "LeftFoot" or v.Name == "RightFoot" then
					feet = math.min(feet, y)
				end
			end
		end
	end
	for _, v in model:GetDescendants() do
		if
			v:IsA("BasePart")
			and v.Transparency < 1
			and (
				v:IsDescendantOf(dummy)
				or v.Name == "PlotGround"
				or v.Name == "DummyAutoRing"
				or v:FindFirstAncestor("DummyDirtPad")
			)
		then
			table.insert(parts, v)
		end
	end
	measure()
	if mode == "TEST" or mode == "APPLY" then
		repair(dummy, post, feet, plot)
		measure()
	end
	local _, size = dummy:GetBoundingBox()
	local bottom, top = bounds(post)
	log(
		model.Name,
		size.X,
		size.Y,
		size.Z,
		bodyHeight(dummy),
		post.Size,
		post.Material.Name,
		post.Color:ToHex(),
		size.Y * 1.2,
		post.Size * 1.2,
		"gap",
		feet - top,
		"base",
		bottom,
		post.Anchored,
		post.CanCollide,
		post.CanQuery,
		audit(parts)
	)
	if mode == "TEST" then
		model:Destroy()
	end
end
for i = 1, 15 do
	for _, prefix in { "TrainingDummy_Lv", "Dummy_Lv" } do
		local model = prefabs:FindFirstChild(prefix .. i, true)
		if model and model:IsA("Model") then
			process(model, false)
		end
	end
end
process(prefabs:FindFirstChild("PlayerPlotTemplate") :: Model, true)
if mode == "MESH" then
	local n = 0
	for _ in checked do
		n += 1
	end
	log("unique meshes", n)
end
return table.concat(report, "\n")
