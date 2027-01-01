--!strict
-- Pure currency & EXP gain presentation rules:
-- 1) Training Dummy 1/10s visual sub-tick EXP split & character-around random popup offsets
-- 2) Bottom-left HUD fast scale punch tween curve
-- 3) Active EXP multiplier calculation & compact "(xN)" badge formatting
-- 4) Offline gold curved-arc coin flights (quadratic Bezier) & rolling gold counter interpolation
-- 100% pure Luau (zero Roblox engine globals).

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")
local MonetizationRules = if script
	then require((script.Parent :: any).MonetizationRules)
	else loadModule("./MonetizationRules")

local CurrencyFeedbackRules = {}

CurrencyFeedbackRules.DUMMY_SUB_TICK_COUNT = 10
CurrencyFeedbackRules.DUMMY_VISUAL_TICK_SEC = 1 / 10
CurrencyFeedbackRules.HUD_PUNCH_PEAK_SCALE = 1.24
CurrencyFeedbackRules.HUD_PUNCH_UP_SEC = 0.055
CurrencyFeedbackRules.HUD_PUNCH_DOWN_SEC = 0.145
-- Micro-pulse (0.09s total) finishes inside one 1/10s dummy visual tick.
CurrencyFeedbackRules.DUMMY_EXP_PUNCH_PEAK_SCALE = 1.12
CurrencyFeedbackRules.DUMMY_EXP_PUNCH_UP_SEC = 0.025
CurrencyFeedbackRules.DUMMY_EXP_PUNCH_DOWN_SEC = 0.065
CurrencyFeedbackRules.GOLD_ROLL_DURATION_SEC = 0.72
CurrencyFeedbackRules.COIN_FLIGHT_ICON_SIZE = 115
CurrencyFeedbackRules.MIN_COIN_FLIGHT_COUNT = 14
CurrencyFeedbackRules.MAX_COIN_FLIGHT_COUNT = 22
CurrencyFeedbackRules.REDUCED_VFX_COIN_COUNT = 6
-- Offline gold flights scaled by the dumbbell pile size.
CurrencyFeedbackRules.PILE_MIN_COIN_FLIGHT_COUNT = 7
CurrencyFeedbackRules.PILE_MAX_COIN_FLIGHT_COUNT = 58
CurrencyFeedbackRules.REDUCED_VFX_MAX_COIN_COUNT = 12
CurrencyFeedbackRules.COIN_STAGGER_MIN_SEC = 0.16
CurrencyFeedbackRules.COIN_STAGGER_MAX_SEC = 1.45

local REDUCED_VFX_MIN_COIN_COUNT = 4
local PILE_DUMBBELL_SPAN = 72 -- OfflineGoldPileRules.MAX_DUMBBELLS (73) - 1
local LEGACY_COIN_STAGGER_SEC = 0.28

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type CoinFlightSpec = {
	index: number,
	delaySec: number,
	durationSec: number,
	startX: number,
	startY: number,
	ctrlX: number,
	ctrlY: number,
	targetX: number,
	targetY: number,
	startScale: number,
	endScale: number,
	spinDeg: number,
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isPositiveFinite(value: any): boolean
	return isFinite(value) and (value :: number) > 0
end

local function makeDeterministicRng(seedOffset: number): () -> number
	local state = math.abs(math.floor(seedOffset)) % 2147483647
	if state == 0 then
		state = 1234567
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local function nextUnit(rngNext: (() -> number)?, fallback: () -> number): number
	local raw = if rngNext ~= nil then rngNext() else fallback()
	if not isFinite(raw) then
		return 0.5
	end
	return math.clamp(raw, 0, 1)
end

-- Divides per-second dummy EXP into equal sub-ticks (default 1/10 second).
function CurrencyFeedbackRules.computeDummySubTickExp(expPerSec: number, subTickCount: number?): number
	if not isPositiveFinite(expPerSec) then
		return 0
	end
	local divisor = CurrencyFeedbackRules.DUMMY_SUB_TICK_COUNT
	if isPositiveFinite(subTickCount) then
		divisor = math.max(1, math.floor(subTickCount :: number))
	end
	local perTick = expPerSec / divisor
	if not isPositiveFinite(perTick) then
		return 0
	end
	return BigNumberRules.clamp(perTick)
end

-- Random 3D offset around the player's character for floating "+EXP" popups (treadmill reference style).
function CurrencyFeedbackRules.computeFloatingPopupOffset(
	index: number,
	rngNext: (() -> number)?,
	minRadius: number?,
	maxRadius: number?,
	minY: number?,
	maxY: number?
): Vec3
	local idx = if isFinite(index) then math.max(1, math.floor(index)) else 1
	local fallback = makeDeterministicRng(idx * 9173 + 37)
	local rMin = if isPositiveFinite(minRadius) then minRadius :: number else 1.5
	local rMax = if isPositiveFinite(maxRadius) and (maxRadius :: number) >= rMin then maxRadius :: number else 3.3
	local yLo = if isFinite(minY) then minY :: number else 0.7
	local yHi = if isFinite(maxY) and (maxY :: number) >= yLo then maxY :: number else 3.5

	-- Golden-angle base keeps consecutive popups spread around the character even with fast 1/10s cadence.
	local jitterAngle = (nextUnit(rngNext, fallback) - 0.5) * 1.15
	local angle = idx * 2.39996323 + jitterAngle
	local radius = rMin + (rMax - rMin) * nextUnit(rngNext, fallback)
	local y = yLo + (yHi - yLo) * nextUnit(rngNext, fallback)
	return {
		x = math.cos(angle) * radius,
		y = y,
		z = math.sin(angle) * radius,
	}
end

-- Fast scale punch curve (1.0 -> peakScale -> 1.0) for bottom-left HUD readouts.
-- Optional upSec/downSec override the default HUD punch timing.
function CurrencyFeedbackRules.computePunchScale(
	elapsedSec: number,
	peakScale: number?,
	upSec: number?,
	downSec: number?
): number
	local peak = if isFinite(peakScale) and (peakScale :: number) >= 1
		then math.clamp(peakScale :: number, 1, 2.0)
		else CurrencyFeedbackRules.HUD_PUNCH_PEAK_SCALE
	if not isFinite(elapsedSec) or elapsedSec <= 0 then
		return 1
	end
	local up = if isPositiveFinite(upSec) then upSec :: number else CurrencyFeedbackRules.HUD_PUNCH_UP_SEC
	local down = if isPositiveFinite(downSec) then downSec :: number else CurrencyFeedbackRules.HUD_PUNCH_DOWN_SEC
	local totalSec = up + down
	if elapsedSec >= totalSec then
		return 1
	end
	if elapsedSec < up then
		local t = elapsedSec / up
		local eased = 1 - (1 - t) * (1 - t)
		return 1 + (peak - 1) * eased
	end
	local t = (elapsedSec - up) / down
	local eased = 1 - (1 - t) * (1 - t) * (1 - t)
	return peak - (peak - 1) * eased
end

-- Combines permanent Step-Up EXP pass, active Monthly Boost, and optional gameplay/equipment bonus multiplier.
function CurrencyFeedbackRules.computeDisplayedExpMultiplier(
	stepUpTier: number,
	monthlyExpiresAt: number,
	nowSec: number,
	bonusMult: number?
): number
	local paidMult = MonetizationRules.getTotalExpMultiplier(stepUpTier, monthlyExpiresAt, nowSec)
	local extra = 1
	if isPositiveFinite(bonusMult) and (bonusMult :: number) > 1 then
		extra = bonusMult :: number
	end
	local total = paidMult * extra
	if not isPositiveFinite(total) then
		return 1
	end
	return total
end

-- Formats "(xN)" badge text for bottom-left EXP HUD; returns nil at baseline 1x.
function CurrencyFeedbackRules.formatExpMultiplierBadge(totalMult: number): string?
	if not isPositiveFinite(totalMult) or totalMult <= 1.0001 then
		return nil
	end
	local roundedInt = math.floor(totalMult + 0.5)
	if math.abs(totalMult - roundedInt) < 0.01 then
		return string.format("(x%d)", roundedInt)
	end
	local oneDecimal = math.floor(totalMult * 10 + 0.5) / 10
	if math.abs(oneDecimal - math.floor(oneDecimal + 0.5)) < 0.001 then
		return string.format("(x%d)", math.floor(oneDecimal + 0.5))
	end
	return string.format("(x%.1f)", oneDecimal)
end

-- Chooses how many gold coin icons fly to the bottom-left HUD on offline gold claim.
-- Scales with the dumbbell pile when pile args are given; otherwise keeps the legacy gold-based count.
function CurrencyFeedbackRules.computeCoinFlightCount(
	gainedGold: number,
	reducedVfx: boolean,
	pileFillRatio: number?,
	dumbbellCount: number?
): number
	if not isPositiveFinite(gainedGold) then
		return 0
	end
	local ratio: number? = nil
	if isPositiveFinite(pileFillRatio) then
		ratio = math.clamp(pileFillRatio :: number, 0, 1)
	elseif isPositiveFinite(dumbbellCount) then
		ratio = math.clamp(((dumbbellCount :: number) - 1) / PILE_DUMBBELL_SPAN, 0, 1)
	end
	if ratio ~= nil then
		if reducedVfx == true then
			local reducedMax = CurrencyFeedbackRules.REDUCED_VFX_MAX_COIN_COUNT
			local reduced = REDUCED_VFX_MIN_COIN_COUNT + ratio * (reducedMax - REDUCED_VFX_MIN_COIN_COUNT)
			return math.clamp(math.floor(reduced + 0.5), REDUCED_VFX_MIN_COIN_COUNT, reducedMax)
		end
		local minCount = CurrencyFeedbackRules.PILE_MIN_COIN_FLIGHT_COUNT
		local maxCount = CurrencyFeedbackRules.PILE_MAX_COIN_FLIGHT_COUNT
		local scaled = minCount + (ratio ^ 0.85) * (maxCount - minCount)
		return math.clamp(math.floor(scaled + 0.5), minCount, maxCount)
	end
	if reducedVfx == true then
		return CurrencyFeedbackRules.REDUCED_VFX_COIN_COUNT
	end
	local extra = math.floor(math.log10(math.max(1, gainedGold)) * 0.65)
	return math.clamp(
		CurrencyFeedbackRules.MIN_COIN_FLIGHT_COUNT + extra,
		CurrencyFeedbackRules.MIN_COIN_FLIGHT_COUNT,
		CurrencyFeedbackRules.MAX_COIN_FLIGHT_COUNT
	)
end

-- Time span over which coin launches are staggered: a quick burst for small piles, a shower for full towers.
function CurrencyFeedbackRules.computeCoinFlightStaggerSec(count: number, pileFillRatio: number?): number
	local ratio: number
	if isPositiveFinite(pileFillRatio) then
		ratio = math.clamp(pileFillRatio :: number, 0, 1)
	else
		local minCount = CurrencyFeedbackRules.PILE_MIN_COIN_FLIGHT_COUNT
		local span = math.max(1, CurrencyFeedbackRules.PILE_MAX_COIN_FLIGHT_COUNT - minCount)
		local safeCount = if isFinite(count) then math.max(1, count) else 1
		ratio = math.clamp((safeCount - minCount) / span, 0, 1)
	end
	local minSec = CurrencyFeedbackRules.COIN_STAGGER_MIN_SEC
	return minSec + (CurrencyFeedbackRules.COIN_STAGGER_MAX_SEC - minSec) * ratio
end

-- Generates randomized curved quadratic-Bezier coin trajectories from world-projected origin to HUD target.
function CurrencyFeedbackRules.computeCoinFlightSpecs(
	startX: number,
	startY: number,
	targetX: number,
	targetY: number,
	count: number,
	rngNext: (() -> number)?,
	pileFillRatio: number?
): { CoinFlightSpec }
	local specs: { CoinFlightSpec } = {}
	if not isFinite(startX) or not isFinite(startY) or not isFinite(targetX) or not isFinite(targetY) then
		return specs
	end
	if not isPositiveFinite(count) then
		return specs
	end
	local total = math.clamp(math.floor(count), 1, CurrencyFeedbackRules.PILE_MAX_COIN_FLIGHT_COUNT)
	local staggerSpan = if pileFillRatio ~= nil or total > CurrencyFeedbackRules.MAX_COIN_FLIGHT_COUNT
		then CurrencyFeedbackRules.computeCoinFlightStaggerSec(total, pileFillRatio)
		else LEGACY_COIN_STAGGER_SEC
	local pileDurationBonus = if isPositiveFinite(pileFillRatio)
		then math.clamp(pileFillRatio :: number, 0, 1) * 0.24
		else 0
	local fallback = makeDeterministicRng(total * 131 + math.floor(math.abs(startX + startY)))
	local dx = targetX - startX
	local dy = targetY - startY
	local dist = math.sqrt(dx * dx + dy * dy)
	local perpX = 0
	local perpY = -1
	if dist > 1e-3 then
		perpX = -dy / dist
		perpY = dx / dist
	end
	local arcMagnitude = math.clamp(dist * 0.42, 110, 420)

	for i = 1, total do
		local uDelay = nextUnit(rngNext, fallback)
		local uDur = nextUnit(rngNext, fallback)
		local uSpreadX = nextUnit(rngNext, fallback)
		local uSpreadY = nextUnit(rngNext, fallback)
		local uArc = nextUnit(rngNext, fallback)
		local uSide = if i % 2 == 0 then 1 else -1
		local uAlong = 0.25 + 0.45 * nextUnit(rngNext, fallback)
		local uSpin = nextUnit(rngNext, fallback)

		local spawnX = startX + (uSpreadX - 0.5) * 140
		local spawnY = startY + (uSpreadY - 0.5) * 110
		local midX = spawnX + (targetX - spawnX) * uAlong
		local midY = spawnY + (targetY - spawnY) * uAlong
		local bend = uSide * (0.45 + 0.85 * uArc) * arcMagnitude
		-- Bias upward arc slightly so coins burst outward before curving down into bottom-left HUD.
		local liftY = -(40 + 130 * uArc)

		specs[i] = {
			index = i,
			delaySec = ((i - 1) / math.max(1, total - 1)) * staggerSpan + uDelay * 0.05,
			durationSec = 0.48 + pileDurationBonus + uDur * 0.22,
			startX = spawnX,
			startY = spawnY,
			ctrlX = midX + perpX * bend,
			ctrlY = midY + perpY * bend + liftY,
			targetX = targetX,
			targetY = targetY,
			startScale = 0.82 + 0.36 * uArc,
			endScale = 0.72,
			spinDeg = (if uSide > 0 then 1 else -1) * (160 + 260 * uSpin),
		}
	end
	return specs
end

-- Evaluates quadratic Bezier curve with smooth ease-in-out progress.
function CurrencyFeedbackRules.sampleQuadraticBezier(
	p0x: number,
	p0y: number,
	cpx: number,
	cpy: number,
	p1x: number,
	p1y: number,
	alpha: number
): (number, number)
	if not isFinite(alpha) then
		return p0x, p0y
	end
	local t = math.clamp(alpha, 0, 1)
	-- Slight ease-in acceleration toward the HUD icon feels snappy like coin magnets.
	local eased = t * t * (2.2 - 1.2 * t)
	if eased < 0 then
		eased = 0
	elseif eased > 1 then
		eased = 1
	end
	local inv = 1 - eased
	local x = inv * inv * p0x + 2 * inv * eased * cpx + eased * eased * p1x
	local y = inv * inv * p0y + 2 * inv * eased * cpy + eased * eased * p1y
	return x, y
end

-- Smoothly interpolates bottom-left gold readout from fromGold -> toGold ("rolling" count-up effect).
function CurrencyFeedbackRules.computeGoldRollValue(fromGold: number, toGold: number, progress01: number): number
	local target = BigNumberRules.clamp(toGold)
	local start = BigNumberRules.clamp(fromGold)
	if not isFinite(progress01) or progress01 <= 0 then
		return start
	end
	if progress01 >= 1 then
		return target
	end
	local t = math.clamp(progress01, 0, 1)
	local eased = 1 - (1 - t) * (1 - t) * (1 - t)
	-- Compute without overflow even near BigNumberRules.MAX_CAP (1e200): start*(1-e) + target*e
	local blended = start * (1 - eased) + target * eased
	if not isFinite(blended) then
		return target
	end
	return BigNumberRules.clamp(blended)
end

return CurrencyFeedbackRules
