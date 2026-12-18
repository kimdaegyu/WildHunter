--!strict
-- Pure Diablo HUD state: orb fill, 10-segment Hunter EXP, skill cooldown text,
-- Lobby PVP toggle, and Friend Bonus. Zero Roblox engine globals.

local DiabloHudRules = {}

export type WeaponOrbType = "Greatsword" | "Hammer" | "DualBlades" | "Staff"
export type DiabloSkillSlotId = "Special" | "Skill1" | "Skill2" | "Dodge"

export type SkillUnlockMap = {
	Skill1: boolean?,
	Skill2: boolean?,
}

export type SkillSlotSnapshot = {
	slotId: DiabloSkillSlotId,
	keycap: string,
	cooldownRemainingSec: number,
	cooldownTotalSec: number,
	cooldownRatio: number,
	cooldownText: string,
	isUnlocked: boolean,
	unlockLevel: number?,
	isReady: boolean,
	isSpecialFull: boolean,
}

export type ExpBarState = {
	hunterLevel: number,
	expRatio: number,
	segmentCount: number,
	filledSegments: number,
	partialSegmentFill: number,
}

export type LobbyPvpButtonState = {
	visible: boolean,
	enabled: boolean,
	locked: boolean,
}

export type FriendBonusDisplay = {
	visible: boolean,
	friendCount: number,
	bonusPct: number,
	text: string,
}

export type OrbMaskTransition = {
	fullyEmpty: boolean,
	fullyFull: boolean,
	solidEnd: number,
	clearStart: number,
}

export type SkillSlotInput = {
	slotId: DiabloSkillSlotId,
	cooldownRemainingSec: number?,
	cooldownTotalSec: number?,
	isUnlocked: boolean?,
	unlockLevel: number?,
	gaugeCurrent: number?,
	gaugeMax: number?,
}

local SEGMENT_COUNT = 10
local PER_FRIEND_PCT = 10
local MAX_BONUS_PCT = 30
local MIN_COOLDOWN_TEXT_SEC = 0.1

local KEYCAPS: { [string]: string } = {
	Special = "Q",
	Skill1 = "E",
	Skill2 = "R",
	Dodge = "Shift",
}

local WEAPON_ORBS: { [string]: WeaponOrbType } = {
	Greatsword = "Greatsword",
	Hammer = "Hammer",
	DualBlades = "DualBlades",
	Staff = "Staff",
}

local WEAPON_ORB_ICON_IDS: { [string]: number } = {
	Greatsword = 9017,
	Hammer = 9018,
	DualBlades = 9019,
	Staff = 9020,
}

local function isFiniteNumber(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function nonNegativeFinite(value: number?): number
	if not isFiniteNumber(value) then
		return 0
	end
	local numeric = value :: number
	if numeric < 0 then
		return 0
	end
	return numeric
end

function DiabloHudRules.computeOrbFillRatio(current: number, maxValue: number): number
	if not isFiniteNumber(current) or not isFiniteNumber(maxValue) then
		return 0
	end
	if current <= 0 or maxValue <= 0 then
		return 0
	end
	return math.clamp(current / maxValue, 0, 1)
end

function DiabloHudRules.normalizeWeaponType(weaponType: string?): WeaponOrbType
	if type(weaponType) ~= "string" then
		return "Greatsword"
	end
	local resolved = WEAPON_ORBS[weaponType]
	if resolved == nil then
		return "Greatsword"
	end
	return resolved
end

function DiabloHudRules.getWeaponOrbIconId(weaponType: string?): number
	local resolved = DiabloHudRules.normalizeWeaponType(weaponType)
	local iconId = WEAPON_ORB_ICON_IDS[resolved]
	if iconId == nil then
		return 9017
	end
	return iconId
end

function DiabloHudRules.computeOrbMaskTransition(fillRatio: number): OrbMaskTransition
	local ratio = 0
	if isFiniteNumber(fillRatio) then
		ratio = math.clamp(fillRatio, 0, 1)
	end
	if ratio <= 0.001 then
		return {
			fullyEmpty = true,
			fullyFull = false,
			solidEnd = 0,
			clearStart = 0,
		}
	end
	if ratio >= 0.999 then
		return {
			fullyEmpty = false,
			fullyFull = true,
			solidEnd = 1,
			clearStart = 1,
		}
	end
	local solidEnd = math.clamp(ratio - 0.01, 0.001, 0.985)
	local clearStart = math.clamp(ratio + 0.01, solidEnd + 0.002, 0.999)
	return {
		fullyEmpty = false,
		fullyFull = false,
		solidEnd = solidEnd,
		clearStart = clearStart,
	}
end

function DiabloHudRules.stepExpSmooth(current: number, target: number, dt: number, speed: number): number
	local from = if isFiniteNumber(current) then current else 0
	local goal = if isFiniteNumber(target) then target else from
	if not isFiniteNumber(dt) or dt <= 0 then
		return from
	end
	if math.abs(goal - from) <= 0.001 then
		return goal
	end
	local rate = if isFiniteNumber(speed) then math.max(0, speed) else 0
	local alpha = 1 - math.exp(-dt * rate)
	return from + (goal - from) * alpha
end

function DiabloHudRules.computeLiquidChordWidthRatio(fillRatio: number): number
	if not isFiniteNumber(fillRatio) then
		return 0
	end
	local ratio = math.clamp(fillRatio, 0, 1)
	if ratio <= 0.02 or ratio >= 0.98 then
		return 0
	end
	return 2 * math.sqrt(math.max(0, ratio * (1 - ratio)))
end

function DiabloHudRules.computeLiquidWaveOffset(_fillRatio: number, _timeSec: number): number
	return 0
end

function DiabloHudRules.computeSafeTopbarDesignY(
	topbarBottomScreenPx: number,
	canvasScale: number,
	minDesignY: number,
	padPx: number?
): number
	local bottom = if isFiniteNumber(topbarBottomScreenPx) then math.max(0, topbarBottomScreenPx) else 0
	local scale = if isFiniteNumber(canvasScale) and canvasScale > 0.05 then canvasScale else 1
	local pad = if padPx == nil then 10 elseif isFiniteNumber(padPx) then padPx else 10
	local floorY = if isFiniteNumber(minDesignY) then minDesignY else 0
	local computed = math.ceil((bottom + pad) / scale)
	return math.max(floorY, computed)
end

function DiabloHudRules.computeExpBar(hunterLevel: number, hunterExp: number, requiredExp: number): ExpBarState
	local level = 1
	if isFiniteNumber(hunterLevel) then
		level = math.floor(hunterLevel)
		if level < 1 then
			level = 1
		end
	end

	if isFiniteNumber(requiredExp) and requiredExp <= 0 then
		return {
			hunterLevel = level,
			expRatio = 1,
			segmentCount = SEGMENT_COUNT,
			filledSegments = SEGMENT_COUNT,
			partialSegmentFill = 0,
		}
	end

	local exp = if isFiniteNumber(hunterExp) then hunterExp else 0
	local required = if isFiniteNumber(requiredExp) then requiredExp else 0
	local expRatio = 0
	if required > 0 then
		expRatio = math.clamp(exp / required, 0, 1)
	end
	local scaled = expRatio * SEGMENT_COUNT
	local filledSegments = math.floor(scaled)
	if filledSegments >= SEGMENT_COUNT then
		return {
			hunterLevel = level,
			expRatio = expRatio,
			segmentCount = SEGMENT_COUNT,
			filledSegments = SEGMENT_COUNT,
			partialSegmentFill = 0,
		}
	end
	return {
		hunterLevel = level,
		expRatio = expRatio,
		segmentCount = SEGMENT_COUNT,
		filledSegments = filledSegments,
		partialSegmentFill = scaled - filledSegments,
	}
end

function DiabloHudRules.formatCooldownText(remainingSec: number): string
	if not isFiniteNumber(remainingSec) or remainingSec <= 0 then
		return ""
	end
	if remainingSec < 10 then
		local shown = math.ceil(remainingSec * 10) / 10
		if shown < MIN_COOLDOWN_TEXT_SEC then
			shown = MIN_COOLDOWN_TEXT_SEC
		end
		return string.format("%.1fs", shown)
	end
	return string.format("%ds", math.ceil(remainingSec))
end

function DiabloHudRules.computeSkillSlot(input: SkillSlotInput): SkillSlotSnapshot
	local slotId = input.slotId
	local remaining = nonNegativeFinite(input.cooldownRemainingSec)
	local total = nonNegativeFinite(input.cooldownTotalSec)
	local ratio = 0
	if total > 0 then
		ratio = math.clamp(remaining / total, 0, 1)
	end
	local unlocked = input.isUnlocked == true
	local gaugeCurrent = if isFiniteNumber(input.gaugeCurrent) then input.gaugeCurrent :: number else 0
	local gaugeMax = if isFiniteNumber(input.gaugeMax) then input.gaugeMax :: number else 0
	local isSpecialFull = false
	if slotId == "Special" then
		isSpecialFull = gaugeMax > 0 and gaugeCurrent >= gaugeMax - 1e-4
	end
	local cooldownDone = remaining <= 0
	local isReady = if slotId == "Special"
		then unlocked and isSpecialFull and cooldownDone
		else unlocked and cooldownDone
	local unlockLevel = if isFiniteNumber(input.unlockLevel) then input.unlockLevel else nil
	local keycap = KEYCAPS[slotId]
	return {
		slotId = slotId,
		keycap = if keycap ~= nil then keycap else "",
		cooldownRemainingSec = remaining,
		cooldownTotalSec = total,
		cooldownRatio = ratio,
		cooldownText = DiabloHudRules.formatCooldownText(remaining),
		isUnlocked = unlocked,
		unlockLevel = unlockLevel,
		isReady = isReady,
		isSpecialFull = isSpecialFull,
	}
end

function DiabloHudRules.computeLobbyPvpButton(
	activeFloor: number?,
	pvpEnabled: boolean?,
	carryingCage: boolean?,
	entryBlockReason: string?
): LobbyPvpButtonState
	local floorIsLobby = type(activeFloor) == "number" and activeFloor == activeFloor and activeFloor <= 0
	local visible = activeFloor == nil or floorIsLobby
	local locked = carryingCage == true or (type(entryBlockReason) == "string" and entryBlockReason ~= "")
	return {
		visible = visible,
		enabled = visible and not locked and pvpEnabled == true,
		locked = locked,
	}
end

function DiabloHudRules.computeFriendBonus(friendCountInServer: number?): FriendBonusDisplay
	if not isFiniteNumber(friendCountInServer) or (friendCountInServer :: number) <= 0 then
		return {
			visible = false,
			friendCount = 0,
			bonusPct = 0,
			text = "",
		}
	end
	local count = math.floor(friendCountInServer :: number)
	if count <= 0 then
		return {
			visible = false,
			friendCount = 0,
			bonusPct = 0,
			text = "",
		}
	end
	local bonusPct = math.min(count * PER_FRIEND_PCT, MAX_BONUS_PCT)
	return {
		visible = true,
		friendCount = count,
		bonusPct = bonusPct,
		text = string.format("+%d%%", bonusPct),
	}
end

function DiabloHudRules.shouldShowCenterSkillSlots(inputMode: string): boolean
	return inputMode ~= "Touch"
end

function DiabloHudRules.detectSkillUnlockTransitions(
	prev: SkillUnlockMap?,
	nextState: SkillUnlockMap
): { DiabloSkillSlotId }
	if prev == nil or type(prev) ~= "table" or type(nextState) ~= "table" then
		return {}
	end
	local unlocked: { DiabloSkillSlotId } = {}
	if prev.Skill1 == false and nextState.Skill1 == true then
		table.insert(unlocked, "Skill1")
	end
	if prev.Skill2 == false and nextState.Skill2 == true then
		table.insert(unlocked, "Skill2")
	end
	return unlocked
end

return DiabloHudRules
