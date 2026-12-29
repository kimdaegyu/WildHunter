--!strict
-- Invisible anchored boxes for solid scenery. Visual meshes stay non-colliding.
-- Floor probes distinguish these parts with query filters; CanQuery stays on so
-- walk collision and dodge raycasts both see the same solids.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EnvironmentProfiles = require(ReplicatedStorage.Shared.Config.EnvironmentProfiles)
local SceneryBoxRules = require(ReplicatedStorage.Shared.Rules.SceneryBoxRules)

local SceneryCollider = {}

local FOLDER_NAME = "SceneryColliders"
local MAX_BOXES = 12
local diagnosed: { [string]: boolean } = {}

local function clearFolder(model: Model)
	local existing = model:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
end

local function keepVisualsOpen(model: Model, folder: Folder?)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and (folder == nil or not descendant:IsDescendantOf(folder)) then
			descendant.CanCollide = false
			descendant.CanTouch = false
		end
	end
end

local function diagnoseMissing(name: string)
	if diagnosed[name] == true then
		return
	end
	diagnosed[name] = true
	if RunService:IsStudio() then
		warn("[SceneryCollider] missing profile: " .. name)
	end
end

function SceneryCollider.attach(
	model: Model,
	name: string,
	pose: SceneryBoxRules.Pose,
	skip: { [number]: boolean }?
): number
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return 0
	end
	clearFolder(model)
	if type(name) ~= "string" or name == "" then
		return 0
	end

	local profile = EnvironmentProfiles.get(name)
	if profile == nil then
		diagnoseMissing(name)
		return 0
	end

	local kept = SceneryBoxRules.keptBoxes(SceneryBoxRules.worldBoxes(profile, pose), skip)
	local count = math.min(#kept, MAX_BOXES)
	if count == 0 then
		keepVisualsOpen(model, nil)
		return 0
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for index = 1, count do
		local box = kept[index]
		local part = Instance.new("Part")
		part.Name = "Box_" .. tostring(index)
		part.Anchored = true
		part.CanCollide = true
		part.CanTouch = false
		part.CanQuery = true
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(box.w, box.h, box.d)
		part.CFrame = CFrame.new(box.x, box.y, box.z) * CFrame.Angles(0, box.yaw, 0)
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = folder
	end
	folder.Parent = model
	keepVisualsOpen(model, folder)
	return count
end

return SceneryCollider
