--!strict
-- Read only. Edit returns prefab bounds. Play returns counts for this DataModel only.
-- Filter by name prefix for clients with a small output buffer.
local prefix = ""
type Counts = { parts: number, meshes: number, colliders: number, lights: number, flowTextures: number }

local function count(root: Instance): Counts
	local result = { parts = 0, meshes = 0, colliders = 0, lights = 0, flowTextures = 0 }
	local function visit(item: Instance)
		if item:IsA("BasePart") then
			result.parts += 1
			if item:IsA("MeshPart") then
				result.meshes += 1
			end
			if item.CanCollide then
				result.colliders += 1
			end
		elseif item:IsA("Light") and item.Enabled then
			result.lights += 1
		elseif item:IsA("Texture") and item.Transparency < 1 and item.Name:match("^WildHunterWaterFlow") then
			result.flowTextures += 1
		end
	end
	visit(root)
	for _, item in root:GetDescendants() do
		visit(item)
	end
	return result
end

local run = game:GetService("RunService")
if run:IsRunning() then
	local roots = {}
	for _, root in workspace:GetDescendants() do
		if root.Name == "LegoEnvironment" or root.Name == "WildHunterLobbyMap" or root.Name == "WildHunterLobby" then
			table.insert(roots, {
				path = root:GetFullName(),
				originY = root:GetAttribute("EnvironmentOriginY"),
				biome = root:GetAttribute("EnvironmentBiome"),
				counts = count(root),
			})
		end
	end
	return game:GetService("HttpService"):JSONEncode({
		side = if run:IsClient() then "Client" else "Server",
		roots = roots,
		total = count(workspace),
	})
end

local environment = game:GetService("ServerStorage"):WaitForChild("Prefabs"):WaitForChild("Environment")

local function rounded(...: number): { number }
	local values = { ... }
	for i, n in values do
		values[i] = math.round(n * 10000) / 10000
	end
	return values
end

local function bounds(lo: Vector3, hi: Vector3): { number }
	return rounded(lo.X, lo.Y, lo.Z, hi.X, hi.Y, hi.Z)
end

-- A mesh's Size axes can differ from the model axes, even after normalization.
local function partBounds(cf: CFrame, size: Vector3): (Vector3, Vector3)
	local half = size * 0.5
	local extent = cf.XVector:Abs() * half.X + cf.YVector:Abs() * half.Y + cf.ZVector:Abs() * half.Z
	return cf.Position - extent, cf.Position + extent
end

local function inspect(model: Model)
	local pivot = model:GetPivot()
	local parts = {}
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local localCF = pivot:ToObjectSpace(part.CFrame)
			local a, b = partBounds(localCF, part.Size)
			lo = lo:Min(a)
			hi = hi:Max(b)
			table.insert(parts, {
				name = part.Name,
				bounds = bounds(a, b),
				rotation = rounded(select(4, localCF:GetComponents())),
			})
		end
	end
	assert(#parts > 0, model.Name .. ": no parts")
	table.sort(parts, function(a, b)
		return a.name < b.name
	end)
	return {
		name = model.Name,
		pivot = rounded(pivot:GetComponents()),
		scale = model:GetScale(),
		bounds = bounds(lo, hi),
		parts = parts,
	}
end

local rows = {}
for _, model in environment:GetChildren() do
	if model:IsA("Model") and string.sub(model.Name, 1, #prefix) == prefix then
		table.insert(rows, inspect(model))
	end
end
table.sort(rows, function(a, b)
	return a.name < b.name
end)
return game:GetService("HttpService"):JSONEncode(rows)
