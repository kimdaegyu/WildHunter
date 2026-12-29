--!strict
-- Pure calculation for the Offline Gold Dumbbell Pile placed outside the Gym entrance.
-- Stacks vertically into a tall golden dumbbell tower matching the gym gate arch height (~22 studs at 100% cap).
-- No Roblox globals; all inputs are passed explicitly.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")

local OfflineGoldPileRules = {}

export type DumbbellPlacement = {
	index: number,
	layer: number,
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
	layerCount: number,
	fillRatio: number,
	topY: number,
	pickupRadius: number,
	placements: { DumbbellPlacement },
}

OfflineGoldPileRules.DEFAULT_PICKUP_RADIUS = 5.5
OfflineGoldPileRules.DEFAULT_CAP_HOURS = 12
OfflineGoldPileRules.DEFAULT_CAP_SEC = 12 * 3600
OfflineGoldPileRules.MAX_TOWER_HEIGHT_STUDS = 22.0
OfflineGoldPileRules.BASE_Y = 0.65
OfflineGoldPileRules.LAYER_STEP_Y = 1.22
OfflineGoldPileRules.DUMBBELL_HALF_HEIGHT = 0.62

-- 18 stacked layers reaching ~22 studs (aligned with the 22.5-stud Gym gate arch jambs):
-- Layers 1..3: 5 dumbbells (sturdy base), Layers 4..17: 4 dumbbells (tower body), Layer 18: 2 dumbbells (crown).
local LAYER_COUNTS = { 5, 5, 5, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 2 }
local MAX_LAYERS = #LAYER_COUNTS
local TOTAL_SLOTS = 0
for _, count in ipairs(LAYER_COUNTS) do
	TOTAL_SLOTS += count
end

OfflineGoldPileRules.MAX_LAYERS = MAX_LAYERS
OfflineGoldPileRules.MAX_DUMBBELLS = TOTAL_SLOTS

local function isPositiveFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

-- Computes normalized tower fill ratio (0..1) from offline elapsed time vs cap, with goldPerSec & log-gold fallbacks.
function OfflineGoldPileRules.computeFillRatio(
	pendingGold: number,
	goldPerSec: number?,
	elapsedSec: number?,
	capSec: number?
): number
	if not isPositiveFinite(pendingGold) then
		return 0
	end
	local resolvedCap = if isPositiveFinite(capSec) then capSec :: number else OfflineGoldPileRules.DEFAULT_CAP_SEC

	-- Primary: explicit offline elapsed seconds relative to OfflineGoldCapHours (12h -> 1.0 full arch height).
	if isPositiveFinite(elapsedSec) then
		return math.clamp((elapsedSec :: number) / resolvedCap, 0.02, 1)
	end

	-- Secondary: derive elapsed seconds from pendingGold / goldPerSec when goldPerSec is supplied.
	local ratioFromDuration = 0
	if isPositiveFinite(goldPerSec) then
		local inferredSeconds = pendingGold / (goldPerSec :: number)
		if isPositiveFinite(inferredSeconds) then
			ratioFromDuration = math.clamp(inferredSeconds / resolvedCap, 0.02, 1)
		end
	end

	-- Fallback: monotonic log-scale ratio from pendingGold (covers huge values up to 1e200 and tests without elapsedSec).
	local ratioFromGold = math.clamp((math.log10(math.max(1, pendingGold)) + 0.5) / 12.5, 0.02, 1)

	return math.clamp(math.max(ratioFromDuration, ratioFromGold), 0.02, 1)
end

function OfflineGoldPileRules.computeDumbbellCount(
	pendingGold: number,
	goldPerSec: number?,
	elapsedSec: number?,
	capSec: number?
): number
	if not isPositiveFinite(pendingGold) then
		return 0
	end
	local ratio = OfflineGoldPileRules.computeFillRatio(pendingGold, goldPerSec, elapsedSec, capSec)
	if ratio >= 0.9999 then
		return OfflineGoldPileRules.MAX_DUMBBELLS
	end
	-- Scale monotonically from 1 dumbbell at tiny amounts up to MAX_DUMBBELLS at 100% cap.
	local count = math.floor(ratio * (OfflineGoldPileRules.MAX_DUMBBELLS - 1) + 0.5) + 1
	return math.clamp(count, 1, OfflineGoldPileRules.MAX_DUMBBELLS)
end

function OfflineGoldPileRules.computePile(
	pendingGold: number,
	goldPerSec: number?,
	elapsedSec: number?,
	capSec: number?
): PileSpec
	local sanitized = if isPositiveFinite(pendingGold) then BigNumberRules.clamp(pendingGold) else 0
	local count = OfflineGoldPileRules.computeDumbbellCount(sanitized, goldPerSec, elapsedSec, capSec)
	if count <= 0 then
		return {
			visible = false,
			dumbbellCount = 0,
			layerCount = 0,
			fillRatio = 0,
			topY = 0,
			pickupRadius = OfflineGoldPileRules.DEFAULT_PICKUP_RADIUS,
			placements = {},
		}
	end

	local ratio = OfflineGoldPileRules.computeFillRatio(sanitized, goldPerSec, elapsedSec, capSec)
	local placements: { DumbbellPlacement } = table.create(count)
	local placed = 0
	local highestLayer = 0
	local maxCenterY = 0

	for layer = 1, MAX_LAYERS do
		local slots = LAYER_COUNTS[layer]
		local layerAlpha = (layer - 1) / math.max(1, MAX_LAYERS - 1)
		-- Keep footprint neatly inside the red rectangle width (~5.5 studs diameter), gently tapering toward the crown.
		local radius = if layer == MAX_LAYERS then 0.85 else 2.25 - 0.55 * layerAlpha
		local y = OfflineGoldPileRules.BASE_Y + (layer - 1) * OfflineGoldPileRules.LAYER_STEP_Y
		local scale = 1.26 - 0.08 * layerAlpha

		for slot = 1, slots do
			if placed >= count then
				break
			end
			placed += 1
			highestLayer = layer
			if y > maxCenterY then
				maxCenterY = y
			end
			local angle = ((slot - 1) / slots) * (math.pi * 2) + (layer - 1) * 0.78539816339
			local r = if count == 1 then 0 else radius
			local x = math.cos(angle) * r
			local z = math.sin(angle) * r
			-- Tangential criss-cross yaw + slight organic tilt so stacked dumbbells interlock visually like a real pile.
			local yawRad = angle + math.pi * 0.5 + (if placed % 2 == 0 then 0.22 else -0.18)
			local tiltRad = if layer == 1 then 0 else (if placed % 2 == 0 then 0.09 else -0.08)
			placements[placed] = {
				index = placed,
				layer = layer,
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

	local topY = maxCenterY + OfflineGoldPileRules.DUMBBELL_HALF_HEIGHT
	return {
		visible = true,
		dumbbellCount = count,
		layerCount = highestLayer,
		fillRatio = ratio,
		topY = topY,
		pickupRadius = OfflineGoldPileRules.DEFAULT_PICKUP_RADIUS,
		placements = placements,
	}
end

return OfflineGoldPileRules
