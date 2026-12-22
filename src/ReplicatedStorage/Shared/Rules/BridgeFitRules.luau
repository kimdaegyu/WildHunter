--!strict
-- How many prefab spans fit a bridge rect. Travel axis comes from the full id.
-- A miss returns an empty list so the caller can drop in a low connector plate.

local loadModule = require :: any
local LegoTerrainRules = if script
	then require((script.Parent :: any).LegoTerrainRules)
	else loadModule("./LegoTerrainRules")
local EnvironmentProfiles = if script
	then require((script.Parent :: any).Parent.Config.EnvironmentProfiles)
	else loadModule("../Config/EnvironmentProfiles")

local BridgeFitRules = {}

export type Fit = {
	id: string,
	axis: "X" | "Z",
	x: number,
	z: number,
	y: number,
	yaw: number,
	scale: number,
	gapA: number,
	gapB: number,
}

local AXES: { [string]: "X" | "Z" } = {
	RearBridge = "X",
	StartWestBridge = "X",
	StartEastBridge = "X",
	BossWestBridge = "X",
	BossEastBridge = "X",
	CenterNorthBridge = "Z",
	CenterSouthBridge = "Z",
	LeftNorthBridge = "Z",
	LeftSouthBridge = "Z",
	RightNorthBridge = "Z",
	RightSouthBridge = "Z",
}

local MAX_SCALE = 1.5
local MIN_SCALE = 0.75
local MIN_DECK_WIDTH = 12

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function meets(value: number, limit: number): boolean
	return value >= limit - 1e-9
end

function BridgeFitRules.fit(
	b: LegoTerrainRules.Rect2D,
	profile: EnvironmentProfiles.Profile,
	deckY: number,
	trimA: number,
	trimB: number
): { Fit }
	if type(b) ~= "table" or type(profile) ~= "table" or b.kind ~= "Bridge" then
		return {}
	end
	local axis = AXES[b.id]
	if axis == nil then
		return {}
	end
	if not isFinite(deckY) or not isFinite(trimA) or not isFinite(trimB) or trimA < 0 or trimB < 0 then
		return {}
	end
	local span = profile.span
	local deckWidth = profile.deckWidth
	local pivotDeckY = profile.deckY
	local yawFix = profile.yawFix
	if not isFinite(span) or (span :: number) <= 0 then
		return {}
	end
	if not isFinite(deckWidth) or (deckWidth :: number) <= 0 then
		return {}
	end
	if not isFinite(pivotDeckY) or not isFinite(yawFix) then
		return {}
	end
	if not isFinite(b.minX) or not isFinite(b.maxX) or not isFinite(b.minZ) or not isFinite(b.maxZ) then
		return {}
	end

	local travelMin: number
	local travelMax: number
	local cross: number
	local width: number
	if axis == "X" then
		travelMin = b.minX
		travelMax = b.maxX
		cross = (b.minZ + b.maxZ) * 0.5
		width = b.maxZ - b.minZ
	else
		travelMin = b.minZ
		travelMax = b.maxZ
		cross = (b.minX + b.maxX) * 0.5
		width = b.maxX - b.minX
	end
	local travel = travelMax - travelMin
	if travel <= 0 or width <= 0 then
		return {}
	end
	local length = travel - trimA - trimB
	if length <= 0 then
		return {}
	end

	local sMax = math.min(MAX_SCALE, width / (deckWidth :: number))
	if sMax <= 0 then
		return {}
	end
	local count = math.max(1, math.ceil(length / ((span :: number) * sMax)))
	local scale = length / ((span :: number) * count)
	if not meets(scale, MIN_SCALE) or not meets((deckWidth :: number) * scale, MIN_DECK_WIDTH) then
		return {}
	end

	local piece = (span :: number) * scale
	local y = deckY - (pivotDeckY :: number) * scale
	local yaw = (yawFix :: number) + (if axis == "X" then math.pi * 0.5 else 0)
	local runStart = travelMin + trimA
	local runEnd = runStart + count * piece
	local gapA = runStart - travelMin
	local gapB = travelMax - runEnd
	local fits: { Fit } = {}
	for index = 1, count do
		local center = runStart + (index - 0.5) * piece
		local x = if axis == "X" then center else cross
		local z = if axis == "X" then cross else center
		table.insert(fits, {
			id = b.id,
			axis = axis,
			x = x,
			z = z,
			y = y,
			yaw = yaw,
			scale = scale,
			gapA = gapA,
			gapB = gapB,
		})
	end
	return fits
end

return BridgeFitRules
