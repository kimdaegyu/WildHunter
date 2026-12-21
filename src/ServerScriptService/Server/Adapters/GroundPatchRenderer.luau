--!strict
-- Opaque ground detail layer. One direct child model per call, no services or remotes,
-- so the lobby builder can use the same entry. Scenery teardown removes the model with its parent.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LegoMaterialUtil = require(ReplicatedStorage.Core.LegoMaterialUtil)
local GroundPatchRules = require(ReplicatedStorage.Shared.Rules.GroundPatchRules)
local LegoTerrainRules = require(ReplicatedStorage.Shared.Rules.LegoTerrainRules)

local GroundPatchRenderer = {}

local MODEL_NAME = "GroundDetails"

local function finite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function colorFor(colors: { [string]: Color3 }, role: string): Color3
	local chosen = (colors :: any)[role]
	if typeof(chosen) == "Color3" then
		return chosen
	end
	local fallback = (colors :: any).Path
	if typeof(fallback) == "Color3" then
		return fallback
	end
	return Color3.fromRGB(199, 155, 104)
end

local function surfaceRole(role: string): LegoTerrainRules.SurfaceRole
	if role == "Path" then
		return "Path"
	end
	return "Ground"
end

local function usable(patch: any): boolean
	if type(patch) ~= "table" then
		return false
	end
	local shape = patch.shape
	if shape ~= "Disc" and shape ~= "Strip" and shape ~= "Wedge" then
		return false
	end
	local role = patch.role
	if role ~= "Path" and role ~= "Rim" and role ~= "Patch" then
		return false
	end
	return finite(patch.x)
		and finite(patch.z)
		and finite(patch.w)
		and finite(patch.d)
		and finite(patch.yaw)
		and finite(patch.topY)
		and finite(patch.thickness)
		and patch.w > 0
		and patch.d > 0
		and patch.thickness > 0
end

local function finish(part: BasePart, role: string, color: Color3, variant: string, model: Model)
	part.Name = role
	part.Anchored = true
	part.CastShadow = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Color = color
	part.Transparency = 0
	LegoMaterialUtil.applyBiomeSurface(part, LegoTerrainRules.resolveSurfaceMaterial(variant, surfaceRole(role)))
	part.Parent = model
end

-- Disc thickness is the cylinder X axis, stood up so that axis is world Y.
-- Wedge right angle lands on local (-w/2, -d/2) after the flat roll: thin apex at -Z, thick chord at +Z.
local function place(model: Model, patch: GroundPatchRules.Patch, variant: string, colors: { [string]: Color3 })
	local centerY = patch.topY - patch.thickness * 0.5
	local pivot = CFrame.new(patch.x, centerY, patch.z) * CFrame.Angles(0, patch.yaw, 0)
	local color = colorFor(colors, patch.role)
	if patch.shape == "Disc" then
		local part = Instance.new("Part")
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(patch.thickness, patch.w, patch.w)
		part.CFrame = pivot * CFrame.Angles(0, 0, math.rad(90))
		finish(part, patch.role, color, variant, model)
	elseif patch.shape == "Strip" then
		local part = Instance.new("Part")
		part.Size = Vector3.new(patch.w, patch.thickness, patch.d)
		part.CFrame = pivot
		finish(part, patch.role, color, variant, model)
	else
		local part = Instance.new("WedgePart")
		part.Size = Vector3.new(patch.thickness, patch.w, patch.d)
		part.CFrame = pivot * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(0, 0, math.pi * 0.5)
		finish(part, patch.role, color, variant, model)
	end
end

function GroundPatchRenderer.render(
	parent: Instance,
	patches: { GroundPatchRules.Patch },
	variant: string,
	colors: { [string]: Color3 }
): Model
	local existing = parent:FindFirstChild(MODEL_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	local variantName = if type(variant) == "string" then variant else ""
	local palette = if type(colors) == "table" then colors else {} :: { [string]: Color3 }
	if type(patches) == "table" then
		for _, patch in patches do
			if usable(patch) then
				place(model, patch, variantName, palette)
			end
		end
	end
	model.Parent = parent
	return model
end

return GroundPatchRenderer
