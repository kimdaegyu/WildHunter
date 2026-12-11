--!strict
-- Pure boss presentation rules: whitebox pose per phase, arena-clamped lunge, and MHW telegraph shapes.
-- No engine globals. Adapters apply the returned transforms/specs to Instances.

local loadModule = require :: any
local DungeonLayoutRules = if script
	then require((script.Parent :: any).DungeonLayoutRules)
	else loadModule("./DungeonLayoutRules")

local BossPoseRules = {}

export type BossPoseId =
	"Dead"
	| "KnockedDown"
	| "Stunned"
	| "PartBreak"
	| "Telegraph"
	| "Attacking"
	| "Enraged"
	| "Neutral"
export type StatusTint = "None" | "Crimson" | "Cyan" | "Amber"

export type BossPoseTransform = {
	poseId: BossPoseId,
	rootOffsetY: number,
	pitchDeg: number,
	rollDeg: number,
	animClipName: string,
	statusTint: StatusTint,
}

-- Minimal pattern view (structurally compatible with BossCombatFSM.BossPatternConfig).
export type TelegraphPatternInput = {
	patternCode: string,
	telegraphShape: string?,
	hitboxRange: number?,
	hitboxWidth: number?,
}

local DEFAULT_PREFIX = "Boss_AshWyvern"
local DEFAULT_BOSS_MARGIN = 6

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function positiveOr(value: number?, fallback: number): number
	if value ~= nil and isFinite(value) and value > 0 then
		return value
	end
	return fallback
end

local function pose(
	poseId: BossPoseId,
	rootOffsetY: number,
	pitchDeg: number,
	rollDeg: number,
	animClipName: string,
	statusTint: StatusTint
): BossPoseTransform
	return {
		poseId = poseId,
		rootOffsetY = rootOffsetY,
		pitchDeg = pitchDeg,
		rollDeg = rollDeg,
		animClipName = animClipName,
		statusTint = statusTint,
	}
end

-- activePatternClip (optional) overrides the Idle clip while a pattern is Telegraph/Active/Recovery.
function BossPoseRules.resolveBossPose(
	phase: string,
	isEnraged: boolean?,
	bossPrefix: string?,
	activePatternClip: string?
): BossPoseTransform
	local prefix = if type(bossPrefix) == "string" and bossPrefix ~= "" then bossPrefix else DEFAULT_PREFIX
	local enraged = isEnraged == true
	local patternClip = if type(activePatternClip) == "string"
		then string.match(activePatternClip, "^%s*(.-)%s*$")
		else nil
	local attackClip = if patternClip ~= nil and patternClip ~= "" then patternClip else prefix .. "_Idle"
	local enragedTint: StatusTint = if enraged then "Crimson" else "None"
	if phase == "Dead" then
		return pose("Dead", 0, 0, 0, prefix .. "_Death", "None")
	elseif phase == "KnockedDown" then
		return pose("KnockedDown", -1.7, 0, 85, prefix .. "_Knockdown_Loop", "Cyan")
	elseif phase == "Stunned" then
		return pose("Stunned", -0.35, 22, 0, prefix .. "_Stun_Loop", "Amber")
	elseif phase == "PartBreak" then
		return pose("PartBreak", -0.25, -18, 0, prefix .. "_PartBreak", "Amber")
	elseif phase == "Telegraph" then
		return pose("Telegraph", 0, -8, 0, attackClip, enragedTint)
	elseif phase == "Active" or phase == "Recovery" then
		return pose("Attacking", 0, 10, 0, attackClip, enragedTint)
	end
	return pose(if enraged then "Enraged" else "Neutral", 0, 0, 0, prefix .. "_Idle", enragedTint)
end

-- Advances the boss along (dirX, dirZ) by moveDelta studs and keeps it inside the arena (minus margin).
function BossPoseRules.computeArenaClampedLunge(
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	moveDelta: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossMargin: number?
): (number, number)
	if
		not isFinite(originX)
		or not isFinite(originZ)
		or not isFinite(moveDelta)
		or moveDelta <= 0
		or not isFinite(arenaCenterX)
		or not isFinite(arenaCenterZ)
		or not isFinite(arenaRadius)
	then
		return originX, originZ
	end
	local dx = if isFinite(dirX) then dirX else 0
	local dz = if isFinite(dirZ) then dirZ else 0
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 1e-6 then
		dx = 0
		dz = 1
	else
		dx /= length
		dz /= length
	end
	local nextX = originX + dx * moveDelta
	local nextZ = originZ + dz * moveDelta

	local margin = if isFinite(bossMargin) then math.max(0, bossMargin :: number) else DEFAULT_BOSS_MARGIN
	local maxRadius = math.max(0, arenaRadius - margin)
	local offsetX = nextX - arenaCenterX
	local offsetZ = nextZ - arenaCenterZ
	local dist = math.sqrt(offsetX * offsetX + offsetZ * offsetZ)
	if dist > maxRadius then
		if dist < 1e-6 then
			return arenaCenterX, arenaCenterZ
		end
		local scale = maxRadius / dist
		return arenaCenterX + offsetX * scale, arenaCenterZ + offsetZ * scale
	end
	return nextX, nextZ
end

-- Converts an MHW pattern row (shape + range + width) into the adapter's telegraph spec.
function BossPoseRules.telegraphSpecForPattern(pattern: TelegraphPatternInput): DungeonLayoutRules.TelegraphSpec
	local fallback = DungeonLayoutRules.getTelegraphSpec(pattern.patternCode)
	local shape = pattern.telegraphShape
	local range = pattern.hitboxRange
	if shape == nil or range == nil or not isFinite(range) or range <= 0 then
		return fallback
	end
	if shape == "Circle" or shape == "Ring" then
		return {
			patternCode = fallback.patternCode,
			shape = "Circle",
			radius = range,
			length = range,
			width = range,
			halfAngleDeg = 180,
		}
	elseif shape == "Line" then
		return {
			patternCode = fallback.patternCode,
			shape = "Rect",
			radius = range,
			length = range,
			width = positiveOr(pattern.hitboxWidth, fallback.width),
			halfAngleDeg = 20,
		}
	elseif shape == "Cone" then
		local fullAngle = positiveOr(pattern.hitboxWidth, fallback.halfAngleDeg * 2)
		return {
			patternCode = fallback.patternCode,
			shape = "Cone",
			radius = range,
			length = range,
			width = fallback.width,
			halfAngleDeg = math.clamp(fullAngle * 0.5, 5, 180),
		}
	end
	return fallback
end

return BossPoseRules
