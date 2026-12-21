--!strict
-- Run in Studio Edit. Read only: never parent, clone, pivot or rescale an import.
-- Filter by name prefix for clients with a small output buffer.
local prefix = ""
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
