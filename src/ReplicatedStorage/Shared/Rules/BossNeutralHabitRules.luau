--!strict
-- Pure per-boss AI habit, distance preference, rear-counter anti-spam, and approach chase profiles
-- for Tutorial (100) and B1F..B15F (101..115) under Boss Combat Redesign v3.2.
-- Zero Roblox engine globals.

local BossNeutralHabitRules = {}

export type NeutralPatternCode = "N01" | "N02" | "N03" | "N04" | "N05" | "N06" | "N07" | "N08" | "N09" | "N10"
export type ApproachStyle = "Direct" | "LateralFlank" | "CrouchBurst"

export type ApproachConfig = {
	walkSpeed: number,
	approachSpeed: number,
	approachStyle: ApproachStyle,
	flankSign: number,
}

export type HabitContext = {
	distance: number,
	targetBehindBoss: boolean?,
	lastPatternCode: string?,
	tailBroken: boolean?,
	isEnraged: boolean?,
}

export type BossHabitProfile = {
	monsterId: number,
	walkSpeed: number,
	approachSpeed: number,
	approachStyle: ApproachStyle,
	attackSpeedMult: number,
	preferredRangeMin: number,
	preferredRangeMax: number,
	neutralCodes: { NeutralPatternCode },
	closePreferredCode: NeutralPatternCode?,
	midPreferredCode: NeutralPatternCode?,
	farPreferredCode: NeutralPatternCode?,
	followUpAfterCode: { [string]: NeutralPatternCode }?,
	followUpBoost: number?,
	rearCounterCode: NeutralPatternCode?,
	overlapDistMin: number?,
	overlapDistMax: number?,
	overlapAltA: NeutralPatternCode?,
	overlapAltB: NeutralPatternCode?,
}

local NEUTRAL_SET: { [string]: boolean } = {
	N01 = true,
	N02 = true,
	N03 = true,
	N04 = true,
	N05 = true,
	N06 = true,
	N07 = true,
	N08 = true,
	N09 = true,
	N10 = true,
}

local DEFAULT_WALK_SPEED = 16
local BULL_CHARGE_MIN = 8
local BULL_CHARGE_MAX = 42
local DEFAULT_APPROACH_SPEED = 28

local PROFILES: { [number]: BossHabitProfile } = {
	-- Tutorial: Buff Chick (neutral-only learning: N01 quick check, N02 3-hit, N03 delayed slam)
	[100] = {
		monsterId = 100,
		walkSpeed = 14,
		approachSpeed = 24, -- Tutorial exception below B1F..B15F 26..34 range
		approachStyle = "Direct",
		attackSpeedMult = 0.90,
		preferredRangeMin = 4,
		preferredRangeMax = 15,
		neutralCodes = { "N01", "N02", "N03" },
		closePreferredCode = "N03",
		midPreferredCode = "N02",
		farPreferredCode = "N02",
		followUpAfterCode = { N01 = "N03" },
		followUpBoost = 1.9,
	},
	-- B1F: Rabbit (leaps from distance N07, hops back with N08 if hunter sticks after landing)
	[101] = {
		monsterId = 101,
		walkSpeed = 18,
		approachSpeed = 30,
		approachStyle = "Direct",
		attackSpeedMult = 1.10,
		preferredRangeMin = 10,
		preferredRangeMax = 28,
		neutralCodes = { "N01", "N05", "N07", "N08" },
		closePreferredCode = "N08",
		midPreferredCode = "N07",
		farPreferredCode = "N07",
		followUpAfterCode = { N07 = "N08" },
		followUpBoost = 2.4,
		rearCounterCode = "N05",
	},
	-- B2F: Fox (N08 backstep-return pounce at close/mid, N06 dash after N08)
	[102] = {
		monsterId = 102,
		walkSpeed = 20,
		approachSpeed = 32,
		approachStyle = "Direct",
		attackSpeedMult = 1.15,
		preferredRangeMin = 8,
		preferredRangeMax = 24,
		neutralCodes = { "N01", "N05", "N06", "N08" },
		closePreferredCode = "N08",
		midPreferredCode = "N08",
		farPreferredCode = "N06",
		followUpAfterCode = { N08 = "N06", N01 = "N08" },
		followUpBoost = 2.5,
		rearCounterCode = "N05",
	},
	-- B3F: Wolf (lateral flank approach, funnels with N04 wide swipe then commits N02 finisher)
	[103] = {
		monsterId = 103,
		walkSpeed = 19,
		approachSpeed = 32,
		approachStyle = "LateralFlank",
		attackSpeedMult = 1.10,
		preferredRangeMin = 6,
		preferredRangeMax = 17,
		neutralCodes = { "N02", "N04", "N05", "N08" },
		closePreferredCode = "N04",
		midPreferredCode = "N02",
		farPreferredCode = "N08",
		followUpAfterCode = { N04 = "N02" },
		followUpBoost = 2.3,
		rearCounterCode = "N05",
	},
	-- B4F: Boar (mid-range 18..38 binary read: head-low N06 charge vs head-high N07 leap)
	[104] = {
		monsterId = 104,
		walkSpeed = 16,
		approachSpeed = 28,
		approachStyle = "Direct",
		attackSpeedMult = 0.95,
		preferredRangeMin = 14,
		preferredRangeMax = 34,
		neutralCodes = { "N03", "N05", "N06", "N07" },
		closePreferredCode = "N03",
		midPreferredCode = "N06",
		farPreferredCode = "N07",
		rearCounterCode = "N05",
		overlapDistMin = 18,
		overlapDistMax = 38,
		overlapAltA = "N06",
		overlapAltB = "N07",
	},
	-- B5F: Crocodile (N10 long toxic breath then N04 lateral scrape)
	[105] = {
		monsterId = 105,
		walkSpeed = 15,
		approachSpeed = 26,
		approachStyle = "Direct",
		attackSpeedMult = 0.95,
		preferredRangeMin = 10,
		preferredRangeMax = 28,
		neutralCodes = { "N04", "N05", "N06", "N10" },
		closePreferredCode = "N04",
		midPreferredCode = "N10",
		farPreferredCode = "N06",
		followUpAfterCode = { N10 = "N04" },
		followUpBoost = 2.4,
		rearCounterCode = "N05",
	},
	-- B6F: Gorilla (2-choice read: two hands up N03 side-step vs one foot up N09 jump wave)
	[106] = {
		monsterId = 106,
		walkSpeed = 15,
		approachSpeed = 26,
		approachStyle = "Direct",
		attackSpeedMult = 0.90,
		preferredRangeMin = 6,
		preferredRangeMax = 20,
		neutralCodes = { "N02", "N03", "N07", "N09" },
		closePreferredCode = "N03",
		midPreferredCode = "N09",
		farPreferredCode = "N07",
		overlapDistMin = 6,
		overlapDistMax = 18,
		overlapAltA = "N03",
		overlapAltB = "N09",
	},
	-- B7F: Bull (opens with N03 up close, then follows N03/N09 with an N06 charge from 8..42 studs)
	[107] = {
		monsterId = 107,
		walkSpeed = 16,
		approachSpeed = 28,
		approachStyle = "Direct",
		attackSpeedMult = 0.95,
		preferredRangeMin = 4,
		preferredRangeMax = 14,
		neutralCodes = { "N03", "N06", "N09", "N10" },
		closePreferredCode = "N03",
		midPreferredCode = "N06",
		farPreferredCode = "N10",
		followUpAfterCode = { N03 = "N06", N09 = "N06" },
		followUpBoost = 2.0,
	},
	-- B8F: Tiger (crouch burst approach; N01 quick strike -> after full 1.40s recovery prefers N08 spacing reset)
	[108] = {
		monsterId = 108,
		walkSpeed = 20,
		approachSpeed = 32,
		approachStyle = "CrouchBurst",
		attackSpeedMult = 1.15,
		preferredRangeMin = 6,
		preferredRangeMax = 16,
		neutralCodes = { "N01", "N04", "N05", "N08" },
		closePreferredCode = "N01",
		midPreferredCode = "N08",
		farPreferredCode = "N08",
		followUpAfterCode = { N01 = "N08", N08 = "N04" },
		followUpBoost = 1.55,
		rearCounterCode = "N05",
	},
	-- B9F: Lion (frontal pressure N02/N04 with N06 mid-range rush)
	[109] = {
		monsterId = 109,
		walkSpeed = 18,
		approachSpeed = 30,
		approachStyle = "Direct",
		attackSpeedMult = 1.05,
		preferredRangeMin = 8,
		preferredRangeMax = 24,
		neutralCodes = { "N02", "N04", "N05", "N06" },
		closePreferredCode = "N02",
		midPreferredCode = "N06",
		farPreferredCode = "N06",
		followUpAfterCode = { N06 = "N04" },
		followUpBoost = 2.0,
		rearCounterCode = "N05",
	},
	-- B10F: Magma Rhino (strong mid-range N06 charge preference; close <=12 pushes space with N09; contrasts B7F Bull)
	[110] = {
		monsterId = 110,
		walkSpeed = 16,
		approachSpeed = 30,
		approachStyle = "Direct",
		attackSpeedMult = 0.95,
		preferredRangeMin = 15,
		preferredRangeMax = 36,
		neutralCodes = { "N03", "N06", "N09", "N10" },
		closePreferredCode = "N09",
		midPreferredCode = "N06",
		farPreferredCode = "N06",
		followUpAfterCode = { N09 = "N06" },
		followUpBoost = 2.6,
	},
	-- B11F: Inferno Bear (N10 throw then N04 wide sweep at close targets)
	[111] = {
		monsterId = 111,
		walkSpeed = 15,
		approachSpeed = 26,
		approachStyle = "Direct",
		attackSpeedMult = 0.95,
		preferredRangeMin = 8,
		preferredRangeMax = 26,
		neutralCodes = { "N02", "N03", "N04", "N10" },
		closePreferredCode = "N04",
		midPreferredCode = "N10",
		farPreferredCode = "N10",
		followUpAfterCode = { N10 = "N04", N04 = "N02" },
		followUpBoost = 2.4,
	},
	-- B12F: Magma Dragon (early-locked N10 breath; rear lingers draw N05; long range N07 leap)
	[112] = {
		monsterId = 112,
		walkSpeed = 17,
		approachSpeed = 28,
		approachStyle = "Direct",
		attackSpeedMult = 1.00,
		preferredRangeMin = 12,
		preferredRangeMax = 34,
		neutralCodes = { "N04", "N05", "N07", "N10" },
		closePreferredCode = "N04",
		midPreferredCode = "N10",
		farPreferredCode = "N07",
		rearCounterCode = "N05",
	},
	-- B13F: Polar Bear (punishes distant brazier runners with N10; close quarters N02 finisher)
	[113] = {
		monsterId = 113,
		walkSpeed = 15,
		approachSpeed = 26,
		approachStyle = "Direct",
		attackSpeedMult = 0.95,
		preferredRangeMin = 6,
		preferredRangeMax = 24,
		neutralCodes = { "N02", "N03", "N09", "N10" },
		closePreferredCode = "N02",
		midPreferredCode = "N09",
		farPreferredCode = "N10",
		followUpAfterCode = { N09 = "N02" },
		followUpBoost = 2.0,
	},
	-- B14F: Glacier Mammoth (heavy leap N07 + jump wave N09 contrast; short-range N03)
	[114] = {
		monsterId = 114,
		walkSpeed = 14,
		approachSpeed = 26,
		approachStyle = "Direct",
		attackSpeedMult = 0.85,
		preferredRangeMin = 10,
		preferredRangeMax = 32,
		neutralCodes = { "N03", "N06", "N07", "N09" },
		closePreferredCode = "N03",
		midPreferredCode = "N07",
		farPreferredCode = "N07",
		followUpAfterCode = { N07 = "N09" },
		followUpBoost = 2.3,
	},
	-- B15F: Supreme Cute Pomeranian (close <=12 N01 quad punch; 14..18 overlap cleanly alternates N08 return vs N06 through-dropkick; contrasts B2F Fox)
	[115] = {
		monsterId = 115,
		walkSpeed = 22,
		approachSpeed = 34,
		approachStyle = "Direct",
		attackSpeedMult = 1.25,
		preferredRangeMin = 6,
		preferredRangeMax = 22,
		neutralCodes = { "N01", "N05", "N06", "N08" },
		closePreferredCode = "N01",
		midPreferredCode = "N06",
		farPreferredCode = "N06",
		followUpAfterCode = { N01 = "N06", N06 = "N08", N08 = "N01" },
		followUpBoost = 2.4,
		rearCounterCode = "N05",
		overlapDistMin = 14,
		overlapDistMax = 18,
		overlapAltA = "N06",
		overlapAltB = "N08",
	},
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

function BossNeutralHabitRules.isNeutralCode(code: any): boolean
	return type(code) == "string" and NEUTRAL_SET[code] == true
end

function BossNeutralHabitRules.getProfile(monsterId: number): BossHabitProfile?
	return PROFILES[monsterId]
end

function BossNeutralHabitRules.getApproachConfig(monsterId: number): ApproachConfig
	local profile = PROFILES[monsterId]
	if profile == nil then
		return {
			walkSpeed = DEFAULT_WALK_SPEED,
			approachSpeed = DEFAULT_APPROACH_SPEED,
			approachStyle = "Direct",
			flankSign = 1,
		}
	end
	return {
		walkSpeed = profile.walkSpeed,
		approachSpeed = profile.approachSpeed,
		approachStyle = profile.approachStyle,
		flankSign = if profile.approachStyle == "LateralFlank" then 1 else 0,
	}
end

-- Computes a deterministic weight multiplier for a candidate neutral pattern based on boss habits,
-- distance bands, rear-counter anti-spam, and overlap alternating rules.
function BossNeutralHabitRules.computeWeightMultiplier(
	monsterId: number,
	patternCode: string,
	ctx: HabitContext
): number
	local profile = PROFILES[monsterId]
	if profile == nil or not BossNeutralHabitRules.isNeutralCode(patternCode) then
		return 1
	end
	local distance = if isFinite(ctx.distance) then ctx.distance else 12
	local lastCode = ctx.lastPatternCode
	local mult = 1.0

	-- N05 anti-spam: never fire back-to-back N05 so at least one rear punish window stays open.
	if patternCode == "N05" then
		if lastCode == "N05" then
			return 0.05
		end
		if ctx.targetBehindBoss == true and profile.rearCounterCode == "N05" then
			if ctx.tailBroken == true then
				-- Tail broken converts N05 to short hip shove: keep it occasional rather than spamming.
				mult *= 1.15
			else
				mult *= 2.4
			end
		else
			mult *= 0.65
		end
	end

	-- Distance band preference: distinguishes shared-kit pairs (e.g., B7F Bull close N03 vs B10F Rhino mid N06/close N09).
	if distance <= 13 then
		if profile.closePreferredCode == patternCode then
			mult *= 2.8
		elseif profile.farPreferredCode == patternCode and profile.closePreferredCode ~= patternCode then
			mult *= 0.45
		end
	elseif distance <= 24 then
		if profile.midPreferredCode == patternCode then
			mult *= 2.4
		end
	else
		if profile.farPreferredCode == patternCode then
			mult *= 3.0
		end
	end

	-- Shared-overlap alternation (e.g. B4F Boar 18..38 N06/N07, B6F Gorilla 6..18 N03/N09, B15F Pomeranian 14..18 N06/N08).
	if
		profile.overlapDistMin ~= nil
		and profile.overlapDistMax ~= nil
		and distance >= (profile.overlapDistMin :: number)
		and distance <= (profile.overlapDistMax :: number)
	then
		local altA = profile.overlapAltA
		local altB = profile.overlapAltB
		if altA ~= nil and altB ~= nil then
			if (lastCode == altA and patternCode == altB) or (lastCode == altB and patternCode == altA) then
				mult *= 2.2
			elseif patternCode == altA or patternCode == altB then
				mult *= 1.35
			end
		end
	end

	-- Intentional sequence habit (never overrides promised recovery; influences next exchange selection only).
	if lastCode ~= nil and profile.followUpAfterCode ~= nil then
		local favored = profile.followUpAfterCode[lastCode]
		if favored ~= nil and favored == patternCode then
			mult *= (profile.followUpBoost or 2.0)
		end
	end

	-- Avoid repeating the exact same neutral move twice in a row when other moves are eligible.
	if lastCode == patternCode then
		mult *= 0.35
	end

	-- Bull vs Magma Rhino explicit separation on shared kit {N03, N06, N09, N10}:
	-- Bull favors N06 across 8..42 studs, including close range;
	-- Magma Rhino strongly suppresses N03 at mid (>=14) so mid-range commits to N06 charge.
	if monsterId == 107 then
		if patternCode == "N06" then
			if distance < BULL_CHARGE_MIN or distance > BULL_CHARGE_MAX then
				mult *= 0.25
			elseif distance <= 13 then
				mult *= 2.0
			end
		elseif patternCode == "N09" and distance <= 13 then
			mult *= 0.40
		end
	elseif monsterId == 110 then
		if patternCode == "N03" and distance >= 12 then
			mult *= 0.25
		elseif patternCode == "N10" and distance <= 28 then
			mult *= 0.35
		end
	elseif monsterId == 102 then
		-- Fox prefers N08 backstep-return at 14..18 over through-charge N06, contrasting B15F Pomeranian.
		if patternCode == "N08" and distance <= 18 then
			mult *= 1.8
		elseif patternCode == "N06" and distance <= 18 and lastCode ~= "N08" then
			mult *= 0.35
		end
	elseif monsterId == 115 then
		-- Pomeranian favors N01 quad punch up close (<=12) and N06 through-dropkick in mid-range.
		if patternCode == "N01" and distance <= 12 then
			mult *= 1.8
		elseif patternCode == "N06" and distance >= 14 and lastCode ~= "N06" then
			mult *= 1.6
		end
	end

	return mult
end

-- Computes lateral-flank or direct unit approach vector toward target while keeping arena clamp safety.
function BossNeutralHabitRules.computeApproachDirection(
	monsterId: number,
	bossX: number,
	bossZ: number,
	targetX: number,
	targetZ: number,
	flankSignOverride: number?
): (number, number)
	local dx = targetX - bossX
	local dz = targetZ - bossZ
	local distSq = dx * dx + dz * dz
	if distSq <= 1e-6 then
		return 0, 1
	end
	local dist = math.sqrt(distSq)
	local dirX = dx / dist
	local dirZ = dz / dist
	local cfg = BossNeutralHabitRules.getApproachConfig(monsterId)
	if cfg.approachStyle == "LateralFlank" and dist > 14 then
		-- Wolf angles ~25 degrees off direct line to cut off kiting Staff hunters without stalling.
		local sign = if flankSignOverride ~= nil and flankSignOverride < 0 then -1 else 1
		local perpX = -dirZ * sign
		local perpZ = dirX * sign
		local blendX = dirX * 0.90 + perpX * 0.435
		local blendZ = dirZ * 0.90 + perpZ * 0.435
		local len = math.sqrt(blendX * blendX + blendZ * blendZ)
		if len > 1e-6 then
			return blendX / len, blendZ / len
		end
	end
	return dirX, dirZ
end

return BossNeutralHabitRules
