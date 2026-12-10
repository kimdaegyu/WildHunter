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

return SignboardUiRules
