--!strict
-- 8-byte Luau number currency helpers. Caps at 1e250 and formats up to 10^200 (100^100).

local MAX_CAP = 1e250
local SHORT_SUFFIXES = { "K", "M", "B", "T" }

local BigNumberRules = {
	MAX_CAP = MAX_CAP,
}

export type BigNumberConfig = {
	maxCap: number?,
}

local function resolveCap(maxCap: number?): number
	if type(maxCap) ~= "number" or maxCap ~= maxCap or maxCap < 0 or maxCap == math.huge then
		return MAX_CAP
	end
	return maxCap
end

function BigNumberRules.isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function BigNumberRules.clamp(value: number, maxCap: number?): number
	local cap = resolveCap(maxCap)
	if type(value) ~= "number" or value ~= value or value < 0 or value == -math.huge then
		return 0
	end
	if value == math.huge or value > cap then
		return cap
	end
	return value
end

function BigNumberRules.add(a: number, b: number, maxCap: number?): number
	local cap = resolveCap(maxCap)
	return BigNumberRules.clamp(BigNumberRules.clamp(a, cap) + BigNumberRules.clamp(b, cap), cap)
end

function BigNumberRules.sub(a: number, b: number): number
	return BigNumberRules.clamp(BigNumberRules.clamp(a) - BigNumberRules.clamp(b))
end

function BigNumberRules.mul(a: number, b: number, maxCap: number?): number
	local cap = resolveCap(maxCap)
	return BigNumberRules.clamp(BigNumberRules.clamp(a, cap) * BigNumberRules.clamp(b, cap), cap)
end

local function floorLog10(value: number): number
	local approx = math.floor(math.log10(value) + 1e-9)
	local power = 10 ^ approx
	if value < power then
		return approx - 1
	end
	if value >= power * 10 then
		return approx + 1
	end
	return approx
end

local function suffixForTier(tier: number): string
	if tier <= #SHORT_SUFFIXES then
		return SHORT_SUFFIXES[tier]
	end
	local index = tier - (#SHORT_SUFFIXES + 1)
	local first = math.floor(index / 26)
	local second = index % 26
	return string.char(97 + first) .. string.char(97 + second)
end

local function formatCoefficient(scaled: number, decimals: number): (string, boolean)
	local factor = 10 ^ decimals
	local roundedUnits = math.floor(scaled * factor + 0.5)
	if roundedUnits >= 1000 * factor then
		return "1", true
	end
	if decimals <= 0 then
		return tostring(roundedUnits), false
	end
	local whole = math.floor(roundedUnits / factor)
	local fraction = roundedUnits % factor
	if fraction == 0 then
		return tostring(whole), false
	end
	local fractionText = tostring(fraction)
	if #fractionText < decimals then
		fractionText = string.rep("0", decimals - #fractionText) .. fractionText
	end
	fractionText = string.gsub(fractionText, "0+$", "")
	return tostring(whole) .. "." .. fractionText, false
end

function BigNumberRules.format(value: number, decimals: number?): string
	if type(value) ~= "number" or value ~= value or value < 0 then
		return "0"
	end
	if value == math.huge then
		value = MAX_CAP
	end

	local places = decimals or 2
	if places ~= places or places < 0 or places == math.huge then
		places = 2
	end
	places = math.floor(places)

	if value < 1000 then
		local rounded = math.floor(value + 0.5)
		if rounded < 1000 then
			return tostring(rounded)
		end
		value = rounded
	end

	local exponent = floorLog10(value)
	local tier = math.floor(exponent / 3)
	local scaled = value / (10 ^ (tier * 3))
	local text, bumped = formatCoefficient(scaled, places)
	if bumped then
		tier += 1
		text = "1"
	end
	return text .. suffixForTier(tier)
end

return BigNumberRules
