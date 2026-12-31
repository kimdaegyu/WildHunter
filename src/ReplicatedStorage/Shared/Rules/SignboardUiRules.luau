--!strict
-- Pure signboard upgrade button evaluation and avatar headshot URI formatting.

local SignboardUiRules = {}

export type UpgradeButtonState = "Affordable" | "Unaffordable" | "MaxLevel"
export type UpgradeButtonVariant = "Primary" | "Danger" | "Neutral"

export type SignboardUpgradeView = {
	state: UpgradeButtonState,
	currentLevel: number,
	nextLevel: number?,
	cost: number?,
	buttonVariant: UpgradeButtonVariant,
	canClick: boolean,
}

export type RgbColor = {
	r: number,
	g: number,
	b: number,
}

export type SignboardFrame3DMaterial = "SmoothPlastic" | "Wood" | "Metal" | "Neon"

export type SignboardBorderStyle = {
	tier: number,
	outerColor: RgbColor,
	innerColor: RgbColor,
	gradientAccentColor: RgbColor,
	outerThickness: number,
	innerThickness: number,
	hasDoubleRim: boolean,
	hasCornerAccents: boolean,
	hasGradient: boolean,
	animateShimmer: boolean,
	shimmerSpeedDegPerSec: number,
	frame3DColor: RgbColor,
	frame3DMaterial: SignboardFrame3DMaterial,
}

local function rgb(r: number, g: number, b: number): RgbColor
	return { r = r, g = g, b = b }
end

local function copyRgb(color: RgbColor): RgbColor
	return { r = color.r, g = color.g, b = color.b }
end

local BORDER_TIERS: { SignboardBorderStyle } = {
	{
		tier = 1,
		outerColor = rgb(120, 96, 72),
		innerColor = rgb(71, 85, 105),
		gradientAccentColor = rgb(148, 122, 92),
		outerThickness = 3,
		innerThickness = 1.5,
		hasDoubleRim = false,
		hasCornerAccents = false,
		hasGradient = false,
		animateShimmer = false,
		shimmerSpeedDegPerSec = 0,
		frame3DColor = rgb(118, 90, 62),
		frame3DMaterial = "Wood",
	},
	{
		tier = 2,
		outerColor = rgb(168, 126, 78),
		innerColor = rgb(120, 94, 68),
		gradientAccentColor = rgb(214, 174, 118),
		outerThickness = 3.5,
		innerThickness = 2,
		hasDoubleRim = false,
		hasCornerAccents = false,
		hasGradient = false,
		animateShimmer = false,
		shimmerSpeedDegPerSec = 0,
		frame3DColor = rgb(156, 114, 68),
		frame3DMaterial = "Wood",
	},
	{
		tier = 3,
		outerColor = rgb(148, 163, 184),
		innerColor = rgb(203, 213, 225),
		gradientAccentColor = rgb(226, 232, 240),
		outerThickness = 4,
		innerThickness = 2,
		hasDoubleRim = true,
		hasCornerAccents = false,
		hasGradient = false,
		animateShimmer = false,
		shimmerSpeedDegPerSec = 0,
		frame3DColor = rgb(134, 148, 168),
		frame3DMaterial = "Metal",
	},
	{
		tier = 4,
		outerColor = rgb(56, 189, 248),
		innerColor = rgb(125, 211, 252),
		gradientAccentColor = rgb(186, 230, 253),
		outerThickness = 4.5,
		innerThickness = 2.5,
		hasDoubleRim = true,
		hasCornerAccents = true,
		hasGradient = false,
		animateShimmer = false,
		shimmerSpeedDegPerSec = 0,
		frame3DColor = rgb(56, 166, 220),
		frame3DMaterial = "Metal",
	},
	{
		tier = 5,
		outerColor = rgb(239, 68, 68),
		innerColor = rgb(252, 165, 165),
		gradientAccentColor = rgb(249, 115, 22),
		outerThickness = 5,
		innerThickness = 2.5,
		hasDoubleRim = true,
		hasCornerAccents = true,
		hasGradient = true,
		animateShimmer = false,
		shimmerSpeedDegPerSec = 0,
		frame3DColor = rgb(210, 48, 56),
		frame3DMaterial = "Metal",
	},
	{
		tier = 6,
		outerColor = rgb(34, 211, 238),
		innerColor = rgb(165, 243, 252),
		gradientAccentColor = rgb(59, 130, 246),
		outerThickness = 5.5,
		innerThickness = 3,
		hasDoubleRim = true,
		hasCornerAccents = true,
		hasGradient = true,
		animateShimmer = false,
		shimmerSpeedDegPerSec = 0,
		frame3DColor = rgb(34, 198, 224),
		frame3DMaterial = "Metal",
	},
	{
		tier = 7,
		outerColor = rgb(245, 158, 11),
		innerColor = rgb(254, 240, 138),
		gradientAccentColor = rgb(239, 68, 68),
		outerThickness = 6,
		innerThickness = 3,
		hasDoubleRim = true,
		hasCornerAccents = true,
		hasGradient = true,
		animateShimmer = true,
		shimmerSpeedDegPerSec = 42,
		frame3DColor = rgb(245, 158, 11),
		frame3DMaterial = "Neon",
	},
	{
		tier = 8,
		outerColor = rgb(16, 185, 129),
		innerColor = rgb(167, 243, 208),
		gradientAccentColor = rgb(168, 85, 247),
		outerThickness = 6.5,
		innerThickness = 3.5,
		hasDoubleRim = true,
		hasCornerAccents = true,
		hasGradient = true,
		animateShimmer = true,
		shimmerSpeedDegPerSec = 64,
		frame3DColor = rgb(34, 211, 153),
		frame3DMaterial = "Neon",
	},
	{
		tier = 9,
		outerColor = rgb(217, 70, 239),
		innerColor = rgb(251, 113, 133),
		gradientAccentColor = rgb(239, 68, 68),
		outerThickness = 7,
		innerThickness = 3.5,
		hasDoubleRim = true,
		hasCornerAccents = true,
		hasGradient = true,
		animateShimmer = true,
		shimmerSpeedDegPerSec = 88,
		frame3DColor = rgb(232, 62, 168),
		frame3DMaterial = "Neon",
	},
	{
		tier = 10,
		outerColor = rgb(250, 204, 21),
		innerColor = rgb(255, 251, 235),
		gradientAccentColor = rgb(249, 115, 22),
		outerThickness = 8,
		innerThickness = 4,
		hasDoubleRim = true,
		hasCornerAccents = true,
		hasGradient = true,
		animateShimmer = true,
		shimmerSpeedDegPerSec = 120,
		frame3DColor = rgb(250, 204, 21),
		frame3DMaterial = "Neon",
	},
}

local ALLOWED_SIZES = { 100, 150, 180, 352, 420 }

local function normalizeLevel(currentLevel: number): number
	if
		type(currentLevel) ~= "number"
		or currentLevel ~= currentLevel
		or currentLevel >= math.huge
		or currentLevel <= -math.huge
	then
		return 1
	end
	local intLevel = math.floor(currentLevel)
	if intLevel < 1 then
		return 1
	end
	return intLevel
end

local function normalizeGold(gold: number): number
	if type(gold) ~= "number" or gold ~= gold or gold >= math.huge or gold <= -math.huge then
		return 0
	end
	if gold < 0 then
		return 0
	end
	return gold
end

local function isValidCost(nextCost: number?): boolean
	if nextCost == nil or type(nextCost) ~= "number" then
		return false
	end
	if nextCost ~= nextCost or nextCost >= math.huge or nextCost <= -math.huge then
		return false
	end
	if nextCost < 0 then
		return false
	end
	return true
end

function SignboardUiRules.evaluateUpgrade(currentLevel: number, gold: number, nextCost: number?): SignboardUpgradeView
	local lv = normalizeLevel(currentLevel)
	local safeGold = normalizeGold(gold)

	if not isValidCost(nextCost) then
		return {
			state = "MaxLevel",
			currentLevel = lv,
			nextLevel = nil,
			cost = nil,
			buttonVariant = "Neutral",
			canClick = false,
		}
	end

	local cost = nextCost :: number
	if safeGold >= cost then
		return {
			state = "Affordable",
			currentLevel = lv,
			nextLevel = lv + 1,
			cost = cost,
			buttonVariant = "Primary",
			canClick = true,
		}
	end

	return {
		state = "Unaffordable",
		currentLevel = lv,
		nextLevel = lv + 1,
		cost = cost,
		buttonVariant = "Danger",
		canClick = false,
	}
end

local function isFinitePositive(value: number?): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

-- Base Training Dummy EXP per second before any multiplier; 0 when the rate is unusable.
function SignboardUiRules.computeBaseDummyExpPerSec(dummyExpPerHit: number?, tickSec: number?): number
	if not isFinitePositive(dummyExpPerHit) then
		return 0
	end
	local safeTick = if isFinitePositive(tickSec) then tickSec :: number else 1
	local rate = (dummyExpPerHit :: number) / safeTick
	if not isFinitePositive(rate) then
		return 0
	end
	return rate
end

function SignboardUiRules.formatAvatarHeadshotUri(userId: number, sizePx: number?): string
	if type(userId) ~= "number" or userId ~= userId or userId >= math.huge or userId <= -math.huge then
		return ""
	end
	if userId ~= math.floor(userId) or userId < 1 then
		return ""
	end

	local resolvedSize = 180
	if type(sizePx) == "number" and sizePx == sizePx and sizePx > 0 and sizePx < math.huge then
		local best = ALLOWED_SIZES[1]
		local bestDiff = math.abs(sizePx - best)
		for _, allowed in ALLOWED_SIZES do
			local diff = math.abs(sizePx - allowed)
			if diff < bestDiff then
				best = allowed
				bestDiff = diff
			end
		end
		resolvedSize = best
	end

	return string.format(
		"rbxthumb://type=AvatarHeadShot&id=%d&w=%d&h=%d",
		math.floor(userId),
		resolvedSize,
		resolvedSize
	)
end

function SignboardUiRules.resolveBorderStyle(level: number, reducedVfx: boolean?): SignboardBorderStyle
	local tier = math.clamp(normalizeLevel(level), 1, #BORDER_TIERS)
	local base = BORDER_TIERS[tier]
	local animate = base.animateShimmer and reducedVfx ~= true
	return {
		tier = base.tier,
		outerColor = copyRgb(base.outerColor),
		innerColor = copyRgb(base.innerColor),
		gradientAccentColor = copyRgb(base.gradientAccentColor),
		outerThickness = base.outerThickness,
		innerThickness = base.innerThickness,
		hasDoubleRim = base.hasDoubleRim,
		hasCornerAccents = base.hasCornerAccents,
		hasGradient = base.hasGradient,
		animateShimmer = animate,
		shimmerSpeedDegPerSec = if animate then base.shimmerSpeedDegPerSec else 0,
		frame3DColor = copyRgb(base.frame3DColor),
		frame3DMaterial = base.frame3DMaterial,
	}
end

return SignboardUiRules
