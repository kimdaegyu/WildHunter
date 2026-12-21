--!strict
-- Solid scenery footprints. Pose yaw matches CFrame.Angles(0, yaw, 0):
-- offset = (u * cos + v * sin, -u * sin + v * cos), with (u, v) = (x, z) * scale.
-- Passage checks are XZ only. One hit rejects the whole decoration.

local loadModule = require :: any
local EnvironmentProfiles = if script
	then require((script.Parent :: any).Parent.Config.EnvironmentProfiles)
	else loadModule("../Config/EnvironmentProfiles")

local SceneryBoxRules = {}

export type Pose = {
	x: number,
	y: number,
	z: number,
	yaw: number,
	scale: number,
}

export type Box = EnvironmentProfiles.Box

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isPositive(value: any): boolean
	return isFinite(value) and (value :: number) > 0
end

local function validPose(pose: any): boolean
	return type(pose) == "table"
		and isFinite(pose.x)
		and isFinite(pose.y)
		and isFinite(pose.z)
		and isFinite(pose.yaw)
		and isPositive(pose.scale)
end

local function validBox(box: any): boolean
	return type(box) == "table"
		and isFinite(box.x)
		and isFinite(box.y)
		and isFinite(box.z)
		and isPositive(box.w)
		and isPositive(box.h)
		and isPositive(box.d)
		and isFinite(box.yaw)
end

local function validClearance(clearance: any): boolean
	return isFinite(clearance) and (clearance :: number) >= 0
end

local function axisOf(yaw: number, alongZ: boolean): (number, number)
	local cosine = math.cos(yaw)
	local sine = math.sin(yaw)
	if alongZ then
		return sine, cosine
	end
	return cosine, -sine
end

local function projectedHalf(box: Box, axisX: number, axisZ: number): number
	local yaw = box.yaw
	local xAxisX, xAxisZ = axisOf(yaw, false)
	local zAxisX, zAxisZ = axisOf(yaw, true)
	return box.w * 0.5 * math.abs(axisX * xAxisX + axisZ * xAxisZ)
		+ box.d * 0.5 * math.abs(axisX * zAxisX + axisZ * zAxisZ)
end

local function separated(a: Box, b: Box, axisX: number, axisZ: number, clearance: number): boolean
	local distance = math.abs((b.x - a.x) * axisX + (b.z - a.z) * axisZ)
	return distance >= projectedHalf(a, axisX, axisZ) + projectedHalf(b, axisX, axisZ) + clearance
end

function SceneryBoxRules.worldBoxes(profile: EnvironmentProfiles.Profile?, pose: Pose): { Box }
	if type(profile) ~= "table" or type(profile.boxes) ~= "table" or not validPose(pose) then
		return {}
	end
	local scale = pose.scale
	local cosine = math.cos(pose.yaw)
	local sine = math.sin(pose.yaw)
	local world: { Box } = {}
	for _, box in profile.boxes do
		if not validBox(box) then
			return {}
		end
		local alongX = box.x * scale
		local alongZ = box.z * scale
		table.insert(world, {
			x = pose.x + alongX * cosine + alongZ * sine,
			y = pose.y + box.y * scale,
			z = pose.z - alongX * sine + alongZ * cosine,
			w = box.w * scale,
			h = box.h * scale,
			d = box.d * scale,
			yaw = pose.yaw + box.yaw,
		})
	end
	return world
end

function SceneryBoxRules.overlaps(a: Box, b: Box, clearance: number): boolean
	if not validClearance(clearance) or not validBox(a) or not validBox(b) then
		return true
	end
	local aRightX, aRightZ = axisOf(a.yaw, false)
	local aForwardX, aForwardZ = axisOf(a.yaw, true)
	local bRightX, bRightZ = axisOf(b.yaw, false)
	local bForwardX, bForwardZ = axisOf(b.yaw, true)
	if separated(a, b, aRightX, aRightZ, clearance) or separated(a, b, aForwardX, aForwardZ, clearance) then
		return false
	end
	if separated(a, b, bRightX, bRightZ, clearance) or separated(a, b, bForwardX, bForwardZ, clearance) then
		return false
	end
	return true
end

function SceneryBoxRules.allowed(boxes: { Box }, reserved: { Box }, clearance: number): boolean
	if type(boxes) ~= "table" or #boxes == 0 or type(reserved) ~= "table" or not validClearance(clearance) then
		return false
	end
	for _, box in boxes do
		if not validBox(box) then
			return false
		end
	end
	for _, box in boxes do
		for _, spot in reserved do
			if SceneryBoxRules.overlaps(box, spot, clearance) then
				return false
			end
		end
	end
	return true
end

-- Drop skip[index] boxes. Indices stay aligned with the source profile list.
function SceneryBoxRules.keptBoxes(boxes: { Box }, skip: { [number]: boolean }?): { Box }
	if type(boxes) ~= "table" then
		return {}
	end
	local kept: { Box } = {}
	for index, box in boxes do
		if type(skip) == "table" and skip[index] == true then
			continue
		end
		if validBox(box) then
			table.insert(kept, box)
		end
	end
	return kept
end

return SceneryBoxRules
