--!strict
-- Pure calculation for the Offline Gold Dumbbell Pile placed outside the Gym entrance.
-- No Roblox globals; all inputs are passed explicitly.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")

local OfflineGoldPileRules = {}

export type DumbbellPlacement = {
	index: number,
	x: number,
	y: number,
	z: number,
	yawRad: number,
	tiltRad: number,
	scale: number,
}

export type PileSpec = {
	visible: boolean,
	dumbbellCount: number,
	pickupRadius: number,
	placements: { DumbbellPlacement },
}

OfflineGoldPileRules.DEFAULT_PICKUP_RADIUS = 5.5
OfflineGoldPileRules.MAX_DUMBBELLS = 15

local LAYER_COUNTS = { 8, 5, 2 }
local LAYER_RADII = { 2.35, 1.35, 0.55 }
local LAYER_Y = { 0.45, 1.15, 1.8 }
local LAYER_SCALES = { 1.0, 0.96, 1.05 }

local function isPositiveFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

function OfflineGoldPileRules.computeDumbbellCount(pendingGold: number, goldPerSec: number?): number
	if not isPositiveFinite(pendingGold) then
		return 0
	end
	local countFromGold = math.floor(math.log10(math.max(1, pendingGold)) * 1.35) + 1
	local countFromDuration = 0
	if isPositiveFinite(goldPerSec) then
		local seconds = pendingGold / (goldPerSec :: number)
		if isPositiveFinite(seconds) then
			if seconds >= 3600 * 6 then
				countFromDuration = 15
			elseif seconds >= 3600 * 2 then
				countFromDuration = 12
			elseif seconds >= 1800 then
				countFromDuration = 9
			elseif seconds >= 300 then
				countFromDuration = 6
			elseif seconds >= 60 then
				countFromDuration = 3
			else
				countFromDuration = 1
			end
		end
	end
	local chosen = math.max(countFromGold, countFromDuration)
	return math.clamp(chosen, 1, OfflineGoldPileRules.MAX_DUMBBELLS)
end

function OfflineGoldPileRules.computePile(pendingGold: number, goldPerSec: number?): PileSpec
	local sanitized = if isPositiveFinite(pendingGold) then BigNumberRules.clamp(pendingGold) else 0
	local count = OfflineGoldPileRules.computeDumbbellCount(sanitized, goldPerSec)
	if count <= 0 then
		return {
			visible = false,
			dumbbellCount = 0,
			pickupRadius = OfflineGoldPileRules.DEFAULT_PICKUP_RADIUS,
			placements = {},
		}
	end

	local placements: { DumbbellPlacement } = table.create(count)
	local placed = 0
	for layer = 1, #LAYER_COUNTS do
		local slots = LAYER_COUNTS[layer]
		local radius = LAYER_RADII[layer]
		local y = LAYER_Y[layer]
		local scale = LAYER_SCALES[layer]
		for slot = 1, slots do
			if placed >= count then
				break
			end
			placed += 1
			local angle = ((slot - 1) / slots) * (math.pi * 2) + (layer - 1) * 0.52
			local r = if count == 1 then 0 else radius
			local x = math.cos(angle) * r
			local z = math.sin(angle) * r
			local yawRad = angle + (if placed % 2 == 0 then 0.65 else -0.45)
			local tiltRad = if layer == 1 then 0 else (if placed % 2 == 0 then 0.14 else -0.12)
			placements[placed] = {
				index = placed,
				x = x,
				y = y,
				z = z,
				yawRad = yawRad,
				tiltRad = tiltRad,
				scale = scale,
			}
		end
		if placed >= count then
			break
		end
	end

	return {
		visible = true,
		dumbbellCount = count,
		pickupRadius = OfflineGoldPileRules.DEFAULT_PICKUP_RADIUS,
		placements = placements,
	}
end

return OfflineGoldPileRules
