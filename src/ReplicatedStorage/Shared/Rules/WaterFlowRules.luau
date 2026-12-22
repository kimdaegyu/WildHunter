--!strict
-- Biome water-flow layers and tile-seam UV offsets. Zero Roblox engine globals.
-- Texture Top-face axis conversion belongs to the adapter; startU/startV are common UV-axis distances.

local WaterFlowRules = {}

export type Layer = {
	period: number,
	periodV: number?,
	u: number,
	v: number,
	alpha: number,
}

local WATER_A: Layer = { period = 24, u = 0.8, v = 0.32, alpha = 0.74 }
local WATER_B: Layer = { period = 36, u = -0.27, v = 0.48, alpha = 0.86 }
-- Unequal, non-harmonic wave lengths break the square grid on large canals.
local RIPPLE: Layer = { period = 34, periodV = 19, u = 0.8, v = 0.32, alpha = 0.84 }
local SWELL: Layer = { period = 57, periodV = 31, u = -0.27, v = 0.48, alpha = 0.91 }
local LAVA: Layer = { period = 36, u = 0.12, v = 0.06, alpha = 0.9 }

local WATER_SPEED: { [string]: number } = {
	Lobby = 0.6,
	ForestCavern = 1,
	MossyMire = 0.55,
	SunlitCanyon = 1.2,
	FrostAbyss = 0.35,
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function copyLayer(source: Layer, speed: number): Layer
	return {
		period = source.period,
		periodV = source.periodV,
		u = source.u * speed,
		v = source.v * speed,
		alpha = source.alpha,
	}
end

function WaterFlowRules.layers(biome: string, reduced: boolean): { Layer }
	if reduced == true or type(biome) ~= "string" then
		return {}
	end
	if biome == "VolcanicDepths" then
		return { copyLayer(LAVA, 1) }
	end
	local speed = WATER_SPEED[biome]
	if speed == nil then
		return {}
	end
	if biome == "Lobby" then
		return { copyLayer(WATER_A, speed), copyLayer(WATER_B, speed) }
	end
	return { copyLayer(RIPPLE, speed), copyLayer(SWELL, speed) }
end

function WaterFlowRules.offset(layer: Layer, timeSec: number, startU: number, startV: number): (number, number)
	if type(layer) ~= "table" then
		return 0, 0
	end
	local period = (layer :: any).period
	local periodV = if layer.periodV == nil then period else layer.periodV
	local u = (layer :: any).u
	local v = (layer :: any).v
	if not isFinite(period) or period <= 0 or not isFinite(periodV) or periodV <= 0 then
		return 0, 0
	end
	if not isFinite(u) or not isFinite(v) or not isFinite(timeSec) or not isFinite(startU) or not isFinite(startV) then
		return 0, 0
	end
	if timeSec < 0 then
		return 0, 0
	end
	return (u * timeSec - startU) % period, (v * timeSec - startV) % periodV
end

return WaterFlowRules
