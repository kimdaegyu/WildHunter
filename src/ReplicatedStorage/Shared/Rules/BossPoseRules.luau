--!strict
-- Pure boss presentation rules: whitebox pose per phase, arena-clamped lunge, and MHW telegraph shapes.
-- No engine globals. Adapters apply the returned transforms/specs to Instances.

local loadModule = require :: any
local BossNeutralComboRules = if script
	then require((script.Parent :: any).BossNeutralComboRules)
	else loadModule("./BossNeutralComboRules")
local DungeonLayoutRules = if script
	then require((script.Parent :: any).DungeonLayoutRules)
	else loadModule("./DungeonLayoutRules")

local BossPoseRules = {}

export type BossPoseId =
	"Dead"
	| "KnockedDown"
	| "Stunned"
	| "PartBreak"
	| "Flinch"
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

export type BossRenderTransform = {
	x: number,
	y: number,
	z: number,
	yaw: number,
	pitchDeg: number,
	rollDeg: number,
}

export type BossSmoothingConfig = {
	posRate: number?, -- default 18 (1/s exponential damping)
	yRate: number?, -- default 14
	yawRate: number?, -- default 12
	tiltRate: number?, -- default 14
	snapDistance: number?, -- default 35 studs; immediate snap on respawn/reset
}

-- Minimal pattern view (structurally compatible with BossCombatFSM.BossPatternConfig).
export type TelegraphPatternInput = {
	patternCode: string,
	telegraphShape: string?,
	hitboxRange: number?,
	hitboxWidth: number?,
}

export type ConeFanSegment = {
	angleRad: number, -- center angle of this slice relative to forward (+Z) in [-halfAngleRad, +halfAngleRad]
	halfChord: number, -- radius * sin(sliceHalfAngle)
	apothem: number, -- radius * cos(sliceHalfAngle)
}

export type PushCircle = {
	x: number,
	z: number,
	radius: number,
}

export type CameraFadeSphere = {
	x: number,
	y: number,
	z: number,
	innerRadius: number,
	outerRadius: number,
}

export type AntiSinkGroundInput = {
	phase: string,
	standingFootOffset: number,
	lowestBodyBoneDepth: number?,
	lowestCoreBoneDepth: number?,
	surfaceThickness: number?,
	isAerialJump: boolean?,
	hasAuthoredPhaseClip: boolean?,
	lyingHalfHeight: number?,
}

export type BossClipSelectInput = {
	monsterId: number?,
	phase: string,
	patternCode: string?,
	patternCategory: string?,
	resolvedVariant: string?,
	tailBroken: boolean?,
	phaseElapsed: number?,
	statusDuration: number?,
	approachMoved: boolean?,
	stageIndex: number?,
	comboStage: {
		stage: { patternCode: string, hitStartServerTime: number },
		comboStepVariant: string?,
		backstepStartServerTime: number?,
		backstepEndServerTime: number?,
	}?,
	serverTime: number?,
	isExhausted: boolean?,
	defaultClip: string,
}

export type BossAttackPlaybackInput = {
	clipLengthSec: number,
	clipHitStartSec: number?,
	clipHitEndSec: number?,
	targetHitStartSec: number?,
	targetHitEndSec: number?,
	elapsedInClipSec: number,
	enrageSpeedMult: number?,
}

local DEFAULT_PREFIX = "Boss_AshWyvern"
local DEFAULT_BOSS_MARGIN = 6
local GROUND_DROP_THRESHOLD_STUDS = 0.35
local DEFAULT_LYING_HEIGHT_RATIO = 0.42
local MIN_GROUND_HALF_HEIGHT = 0.5
local TORSO_COLLAPSED_UP_Y_THRESHOLD = 0.7
local CORE_SURFACE_FILL = 0.75

local DEFAULT_CORE_RADIUS = 4.5
local MIN_CORE_RADIUS = 2.5
local MAX_CORE_RADIUS = 6.0
local MAX_CAMERA_FADE = 1.0
local MIN_TORSO_BARRIER_RADIUS = 3.0
local MAX_TORSO_BARRIER_RADIUS = 6.2
local MAX_PUSH_CIRCLES = 4
local MULTI_CIRCLE_PASSES = 2
local MAX_SMOOTHING_DT = 0.25
local SMOOTHING_EPSILON = 1e-4
local DEFAULT_POS_RATE = 18
local DEFAULT_Y_RATE = 14
local DEFAULT_YAW_RATE = 12
local DEFAULT_TILT_RATE = 14
local DEFAULT_SNAP_DISTANCE = 35

BossPoseRules.MAX_CAMERA_FADE = MAX_CAMERA_FADE
BossPoseRules.DEFAULT_CORE_RADIUS = DEFAULT_CORE_RADIUS
BossPoseRules.MIN_TORSO_BARRIER_RADIUS = MIN_TORSO_BARRIER_RADIUS
BossPoseRules.MAX_TORSO_BARRIER_RADIUS = MAX_TORSO_BARRIER_RADIUS
BossPoseRules.TORSO_COLLAPSED_UP_Y_THRESHOLD = TORSO_COLLAPSED_UP_Y_THRESHOLD
BossPoseRules.CORE_SURFACE_FILL = CORE_SURFACE_FILL

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function positiveOr(value: number?, fallback: number): number
	if value ~= nil and isFinite(value) and value > 0 then
		return value
	end
	return fallback
end

local function appendCandidate(list: { string }, seen: { [string]: boolean }, name: string?)
	if type(name) ~= "string" then
		return
	end
	local trimmed = string.match(name, "^%s*(.-)%s*$")
	if trimmed == nil or trimmed == "" or trimmed == "HumanoidRootPart" or seen[trimmed] then
		return
	end
	seen[trimmed] = true
	table.insert(list, trimmed)
end

-- Resolves ordered host limb names for a breakable hitbox part so it follows animated limbs instead of freezing on
-- HumanoidRootPart when WeldConstraint references are dropped or overridden.
function BossPoseRules.resolveBreakPartHostCandidates(
	breakPartId: string?,
	partName: string?,
	parentPartName: string?
): { string }
	local candidates: { string } = {}
	local seen: { [string]: boolean } = {}
	appendCandidate(candidates, seen, parentPartName)

	local id = if type(breakPartId) == "string" then breakPartId else ""
	local nameLower = if type(partName) == "string" then string.lower(partName) else ""
	if id == "Head" then
		appendCandidate(candidates, seen, "Head")
	elseif id == "Back" then
		appendCandidate(candidates, seen, "UpperTorso")
		appendCandidate(candidates, seen, "Torso")
	elseif id == "Tail" then
		appendCandidate(candidates, seen, "LowerTorso")
		appendCandidate(candidates, seen, "Torso")
	elseif id == "Leg" then
		local isLeft = string.sub(nameLower, -1) == "l" or string.find(nameLower, "left", 1, true) ~= nil
		local isRight = string.sub(nameLower, -1) == "r" or string.find(nameLower, "right", 1, true) ~= nil
		if isLeft and not isRight then
			appendCandidate(candidates, seen, "LeftLowerLeg")
			appendCandidate(candidates, seen, "LeftUpperLeg")
			appendCandidate(candidates, seen, "Left Leg")
		elseif isRight and not isLeft then
			appendCandidate(candidates, seen, "RightLowerLeg")
			appendCandidate(candidates, seen, "RightUpperLeg")
			appendCandidate(candidates, seen, "Right Leg")
		else
			appendCandidate(candidates, seen, "LeftLowerLeg")
			appendCandidate(candidates, seen, "RightLowerLeg")
			appendCandidate(candidates, seen, "LowerTorso")
		end
	end
	return candidates
end

-- Returns true when the boss's pelvis/torso has tilted far enough from vertical (~45 deg+) to be lying/collapsed.
function BossPoseRules.isTorsoCollapsed(absTorsoUpY: number?): boolean
	if absTorsoUpY == nil or not isFinite(absTorsoUpY) then
		return false
	end
	return math.abs(absTorsoUpY) <= TORSO_COLLAPSED_UP_Y_THRESHOLD
end

-- Computes the vertical half-extent of an oriented ellipsoid inscribed in a part's bounding box.
-- Avoids the 1.4x-1.7x corner inflation of box-AABB projection when rounded boss meshes tilt sideways.
function BossPoseRules.computeEllipsoidHalfY(
	rightY: number,
	upY: number,
	lookY: number,
	halfX: number,
	halfY: number,
	halfZ: number,
	surfaceFill: number?
): number
	if
		not isFinite(rightY)
		or not isFinite(upY)
		or not isFinite(lookY)
		or not isFinite(halfX)
		or not isFinite(halfY)
		or not isFinite(halfZ)
	then
		return 0
	end
	local fill = if surfaceFill ~= nil and isFinite(surfaceFill) and surfaceFill > 0 then surfaceFill else 1
	local rx = rightY * math.max(0, halfX)
	local uy = upY * math.max(0, halfY)
	local lz = lookY * math.max(0, halfZ)
	return math.sqrt(rx * rx + uy * uy + lz * lz) * fill
end

-- Computes the root Y offset (<= 0) that keeps an animated boss flush on the arena floor during grounded CC phases.
-- When the torso is collapsed/lying (KnockedDown, Dead, or a collapsed Stunned clip), grounds to the torso core
-- (coreBottomOffset) so dangling arms/hands/legs never prop the boss up in mid-air, and allows negative core offsets
-- in case an animation lifts the pelvis above HumanoidRootPart. Standing Stunned stays at 0; kneeling Stunned drops
-- to liveBottomOffset.
function BossPoseRules.resolveAnimatedGroundOffsetY(
	phase: string,
	standingFootOffset: number,
	lyingHalfHeight: number?,
	liveBottomOffset: number?,
	coreBottomOffset: number?,
	isTorsoCollapsed: boolean?
): number
	if not isFinite(standingFootOffset) or standingFootOffset <= 0 then
		return 0
	end
	local isLyingPhase = phase == "KnockedDown" or phase == "Dead"
	local isStunPhase = phase == "Stunned"
	if not isLyingPhase and not isStunPhase then
		return 0
	end
	local fallbackBottom = positiveOr(lyingHalfHeight, standingFootOffset * DEFAULT_LYING_HEIGHT_RATIO)
	local minBottom = math.min(standingFootOffset, math.max(MIN_GROUND_HALF_HEIGHT, fallbackBottom * 0.5))
	local clampedFallback = math.clamp(fallbackBottom, minBottom, standingFootOffset)
	local collapsed = isTorsoCollapsed == true

	if collapsed then
		if coreBottomOffset ~= nil and isFinite(coreBottomOffset) then
			local effectiveCore = math.clamp(coreBottomOffset, -standingFootOffset, standingFootOffset)
			return effectiveCore - standingFootOffset
		end
		return clampedFallback - standingFootOffset
	end

	-- Rigged boss in a lying phase before the animation has tilted the torso (blend-in / frame 0): drop immediately
	-- to the torso lying height instead of letting dangling limbs hold the boss aloft.
	if isLyingPhase and coreBottomOffset ~= nil then
		return clampedFallback - standingFootOffset
	end

	if
		liveBottomOffset ~= nil
		and isFinite(liveBottomOffset)
		and liveBottomOffset < standingFootOffset - GROUND_DROP_THRESHOLD_STUDS
	then
		local effectiveBottom = math.clamp(liveBottomOffset, minBottom, standingFootOffset)
		return effectiveBottom - standingFootOffset
	end
	if isLyingPhase then
		return clampedFallback - standingFootOffset
	end
	return 0
end

-- Root Y correction for an authored Dead fall-back clip.
-- nil or non-finite bone depth returns 0 so frame 0 never blind-drops underground.
-- A sinking back/limb lifts up (clamped to standingFootOffset). A body floating
-- more than 0.20 studs above the soles lowers gently, never past the back surface.
function BossPoseRules.resolveDeadFallBackGroundOffsetY(
	standingFootOffset: number,
	lowestBoneDepth: number?,
	surfaceThickness: number?
): number
	if not isFinite(standingFootOffset) or standingFootOffset <= 0 then
		return 0
	end
	if lowestBoneDepth == nil or not isFinite(lowestBoneDepth) then
		return 0
	end
	local thickness = 0
	if surfaceThickness ~= nil and isFinite(surfaceThickness) and surfaceThickness > 0 then
		thickness = surfaceThickness
	end
	local delta = (lowestBoneDepth + thickness) - standingFootOffset
	if delta > 0 then
		return math.clamp(delta, 0, standingFootOffset)
	end
	if delta < -0.20 then
		local maxDrop = math.max(0, standingFootOffset - math.max(0.6, thickness))
		return math.clamp(delta, -maxDrop, 0)
	end
	return 0
end

-- Returns a vertical Y correction during standing/combat phases:
--   * Sinking below floor (liveBottomOffset > standingFootOffset + 0.25): lifts UP in [0, standingFootOffset].
--   * Floating above floor when crouched (liveBottomOffset < standingFootOffset - 0.25) AND maxDropStuds > 0:
--     lowers DOWN in [-clampedMaxDrop, 0] so hunched/crouched rigs stay flush above the floor.
-- When maxDropStuds is omitted (nil) or <= 0, keeps legacy upward-only behavior.
function BossPoseRules.resolveStandingGroundCorrectionY(
	phase: string,
	standingFootOffset: number,
	liveBottomOffset: number?,
	maxDropStuds: number?
): number
	if phase == "KnockedDown" or phase == "Stunned" or phase == "Dead" then
		return 0
	end
	if not isFinite(standingFootOffset) or standingFootOffset <= 0 then
		return 0
	end
	if liveBottomOffset == nil or not isFinite(liveBottomOffset) then
		return 0
	end
	local delta = liveBottomOffset - standingFootOffset
	if delta > 0.25 then
		return math.clamp(delta, 0, standingFootOffset)
	end
	if delta < -0.25 and maxDropStuds ~= nil and isFinite(maxDropStuds) and maxDropStuds > 0 then
		local cap = math.min(maxDropStuds, standingFootOffset * 0.75)
		return math.clamp(delta, -cap, 0)
	end
	return 0
end

-- Full-body anti-sink root Y correction for skinned HumanoidRigDescription bosses.
-- Guarantees no sampled body/head/hand/elbow/shoulder/knee/ankle bone sinks below the arena floor,
-- while exempting airborne LeapSlam arcs and allowing controlled lowering only for kneeling/lying phases.
function BossPoseRules.resolveAntiSinkGroundOffsetY(input: AntiSinkGroundInput): number
	if type(input) ~= "table" then
		return 0
	end
	local standingFootOffset = input.standingFootOffset
	if not isFinite(standingFootOffset) or standingFootOffset <= 0 then
		return 0
	end
	if input.isAerialJump == true then
		return 0
	end
	local lowestDepth = input.lowestBodyBoneDepth
	if lowestDepth == nil or not isFinite(lowestDepth) then
		return 0
	end
	local thickness = 0.45
	if input.surfaceThickness ~= nil and isFinite(input.surfaceThickness) and input.surfaceThickness >= 0 then
		thickness = input.surfaceThickness
	end
	local sinkDepth = (lowestDepth + thickness) - standingFootOffset
	if sinkDepth > 0.05 then
		return math.clamp(sinkDepth, 0, standingFootOffset)
	end
	local phase = input.phase
	local isGroundedCc = phase == "KnockedDown" or phase == "Stunned" or phase == "Dead"
	if isGroundedCc then
		if sinkDepth < -0.20 then
			local maxDrop = math.max(0, standingFootOffset - math.max(0.60, thickness))
			return math.clamp(sinkDepth, -maxDrop, 0)
		end
		return 0
	end
	-- Standing / combat phases: never drop underground; allow only gentle crouch settle bounded by lowest bone.
	if sinkDepth < -0.35 then
		local maxDrop = math.max(0, standingFootOffset - (lowestDepth + thickness))
		local cap = math.min(maxDrop, standingFootOffset * 0.35)
		return math.clamp(sinkDepth, -cap, 0)
	end
	return 0
end

local WIGGLE_FREQUENCY = 3.675
local WIGGLE_AMPLITUDE_DEG = 11.0
local WIGGLE_MAX_DEG = 12
local WIGGLE_RAMP_IN_SEC = 0.35
local WIGGLE_RAMP_OUT_SEC = 0.45
local WIGGLE_MIN_RAMP_OUT_DURATION = 0.8

local function smoothstep01(value: number): number
	local t = math.clamp(value, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Comical side-to-side roll while a boss lies knocked down, eased in at the start and out before getup.
function BossPoseRules.computeKnockdownWiggleRollDeg(elapsedSec: number, durationSec: number?): number
	if not isFinite(elapsedSec) or elapsedSec <= 0 then
		return 0
	end
	local envelope = smoothstep01(elapsedSec / WIGGLE_RAMP_IN_SEC)
	if durationSec ~= nil then
		if not isFinite(durationSec) or durationSec < 0 then
			return 0
		end
		if durationSec > WIGGLE_MIN_RAMP_OUT_DURATION then
			envelope *= smoothstep01((durationSec - elapsedSec) / WIGGLE_RAMP_OUT_SEC)
		end
	end
	local roll = math.sin(elapsedSec * WIGGLE_FREQUENCY) * WIGGLE_AMPLITUDE_DEG * envelope
	if not isFinite(roll) then
		return 0
	end
	return math.clamp(roll, -WIGGLE_MAX_DEG, WIGGLE_MAX_DEG)
end

-- Returns (useFaceDownOverride, pitchDeg, rollDeg, rootOffsetY) for skinned HumanoidRigDescription bosses.
-- KnockedDown always uses the grounded face-down wiggle; hasAuthoredKnockdownClip is accepted and ignored.
function BossPoseRules.resolveSkinnedKnockdownPose(
	phase: string,
	standingFootOffset: number,
	lyingHalfHeight: number?,
	_hasAuthoredKnockdownClip: boolean?,
	elapsedSec: number?,
	statusDurationSec: number?
): (boolean, number, number, number)
	if phase ~= "KnockedDown" then
		return false, 0, 0, 0
	end
	local rollDeg = BossPoseRules.computeKnockdownWiggleRollDeg(elapsedSec or 0, statusDurationSec)
	if not isFinite(standingFootOffset) or standingFootOffset <= 0 then
		return true, 90, rollDeg, 0
	end
	local rawLying = positiveOr(lyingHalfHeight, standingFootOffset * DEFAULT_LYING_HEIGHT_RATIO)
	local minSurface = math.min(standingFootOffset, math.max(MIN_GROUND_HALF_HEIGHT, 1.35))
	local maxSurface = math.max(standingFootOffset * 2.5, minSurface)
	local clampedLying = math.clamp(rawLying, minSurface, maxSurface)
	local rootOffsetY = clampedLying - standingFootOffset
	return true, 90, rollDeg, rootOffsetY
end

-- Comedic backward starfish KO fall-back pose for Dead phase (elapsedSec since death).
-- applyBossRenderTransform applies CFrame.Angles(-math.rad(pitchDeg), 0, 0), so pitchDeg = -88 tilts +Y (head)
-- backward onto +Z while -Z (face/chest) faces +Y (sky), resting cleanly on top of the floor without burying.
function BossPoseRules.resolveSkinnedDeadFallBackPose(
	elapsedSec: number,
	standingFootOffset: number,
	lyingHalfHeight: number?
): (number, number)
	local elapsed = if isFinite(elapsedSec) and elapsedSec > 0 then elapsedSec else 0
	local hasFoot = isFinite(standingFootOffset) and standingFootOffset > 0
	local targetLyingOffset = 0
	if hasFoot then
		local rawLying = positiveOr(lyingHalfHeight, standingFootOffset * DEFAULT_LYING_HEIGHT_RATIO)
		local minBack = math.min(standingFootOffset, math.max(MIN_GROUND_HALF_HEIGHT, 1.35))
		local clampedLying = math.clamp(rawLying, minBack, standingFootOffset)
		targetLyingOffset = clampedLying - standingFootOffset
	end

	local FALL_START = 0.15
	local FALL_END = 0.85
	local BOUNCE_END = 1.05
	if elapsed < FALL_START then
		return 0, 0
	end
	if elapsed < FALL_END then
		local t = math.clamp((elapsed - FALL_START) / (FALL_END - FALL_START), 0, 1)
		local eased = t * t
		return -88 * eased, targetLyingOffset * eased
	end
	if elapsed < BOUNCE_END then
		local bt = math.clamp((elapsed - FALL_END) / (BOUNCE_END - FALL_END), 0, 1)
		local bounce = math.sin(bt * math.pi) * 0.7
		return -88, targetLyingOffset + bounce
	end
	return -88, targetLyingOffset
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
	elseif phase == "Flinch" then
		return pose("Flinch", -0.18, -14, 0, prefix .. "_HitFlinch", "Amber")
	elseif phase == "Approach" then
		return pose(if enraged then "Enraged" else "Neutral", 0, 6, 0, prefix .. "_Walk", enragedTint)
	elseif phase == "Telegraph" then
		return pose("Telegraph", 0, -8, 0, attackClip, enragedTint)
	elseif phase == "Active" or phase == "Recovery" then
		return pose("Attacking", 0, 10, 0, attackClip, enragedTint)
	end
	return pose(if enraged then "Enraged" else "Neutral", 0, 0, 0, prefix .. "_Idle", enragedTint)
end

-- Resolves per-boss dynamic combat idle clip (all 16 bosses use active, non-static loops).
function BossPoseRules.resolveBossIdleClip(monsterId: number?): (string, { string })
	if monsterId == 100 or monsterId == 101 then
		return "Boss_Idle_CrossJump", { "Boss_AshWyvern_Idle", "Boss_Pen_Idle" }
	elseif monsterId == 115 then
		return "Boss_Idle_SwingDance", { "Boss_AshWyvern_Idle", "Boss_Pen_Idle" }
	end
	return "Boss_AshWyvern_Idle", { "Boss_Pen_Idle" }
end

-- Resolves the resting animation during Recovery after a one-shot attack clip finishes.
-- Heavy/charge/leap/signature moves show Boss_Common_Exhausted_Tired so the punish window is unmistakable;
-- lighter melee moves use the boss's dynamic combat idle.
local HEAVY_RECOVERY_PATTERNS: { [string]: boolean } = {
	N03 = true,
	N06 = true,
	N07 = true,
	N08 = true,
	P002 = true,
	P002_Magma = true,
	P044 = true,
	P044_Hyper = true,
	P046 = true,
	P056 = true,
	P014 = true,
	P023 = true,
	P035 = true,
}

function BossPoseRules.resolveBossRecoveryRestClip(monsterId: number?, patternCode: string?): (string, { string })
	if type(patternCode) == "string" and HEAVY_RECOVERY_PATTERNS[patternCode] == true then
		return "Boss_Common_Exhausted_Tired", { "Boss_AshWyvern_Idle", "Boss_Pen_Idle" }
	end
	return BossPoseRules.resolveBossIdleClip(monsterId)
end

-- Resolves approach walk clip: prefers the dedicated Mixamo walk.fbx loop (Boss_Common_Walk_Loop)
-- with safe fallback to Boss_Common_Chase_Loop until published.
function BossPoseRules.resolveBossApproachClip(_monsterId: number?): (string, { string })
	return "Boss_Common_Walk_Loop", { "Boss_Common_Chase_Loop", "Boss_AshWyvern_Walk", "Boss_Pen_Walk" }
end

-- Returns an Approach movement speed multiplier in [0, 1] based on how closely the boss is facing the move target.
-- Prevents backwards moonwalk sliding while the boss is still turning (or turn-locked after recovery):
--   * turnLocked == true or |yawErrorRad| >= 75 deg -> 0 (pivot in place before walking)
--   * 35 deg < |yawErrorRad| < 75 deg -> smooth ramp 0..1
--   * |yawErrorRad| <= 35 deg -> 1 (full walk speed)
local APPROACH_FULL_WALK_RAD = math.rad(35)
local APPROACH_PIVOT_ONLY_RAD = math.rad(75)

function BossPoseRules.computeApproachMoveScale(yawErrorRad: number, turnLocked: boolean?): number
	if turnLocked == true then
		return 0
	end
	if not isFinite(yawErrorRad) then
		return 1
	end
	local absErr = math.abs(yawErrorRad)
	if absErr <= APPROACH_FULL_WALK_RAD then
		return 1
	end
	if absErr >= APPROACH_PIVOT_ONLY_RAD then
		return 0
	end
	return 1 - (absErr - APPROACH_FULL_WALK_RAD) / (APPROACH_PIVOT_ONLY_RAD - APPROACH_FULL_WALK_RAD)
end

-- Computes the per-tick lunge/backstep delta along a pattern while guaranteeing that
-- pattern-end resets (movedDistInPattern -> 0) or cast transitions NEVER emit a reverse slide.
-- Returns (delta, nextLastCastSeq, nextLastMovedDist).
function BossPoseRules.computePatternMoveDeltaStep(
	hasActivePattern: boolean,
	phase: string,
	currentCastSeq: number,
	lastCastSeq: number,
	movedDist: number,
	lastMovedDist: number
): (number, number, number)
	local safeMoved = if isFinite(movedDist) then movedDist else 0
	local safeLast = if isFinite(lastMovedDist) then lastMovedDist else 0
	if not hasActivePattern or phase == "Idle" or phase == "Approach" or phase == "Dead" then
		return 0, currentCastSeq, 0
	end
	if currentCastSeq ~= lastCastSeq then
		return safeMoved, currentCastSeq, safeMoved
	end
	return safeMoved - safeLast, currentCastSeq, safeMoved
end

function BossPoseRules.resolveBossApproachSpeed(monsterId: number?, isEnraged: boolean?): number
	local heavy = monsterId == 105 or monsterId == 106 or monsterId == 111 or monsterId == 113 or monsterId == 114
	if heavy then
		return if isEnraged == true then 0.98 else 0.80
	end
	return if isEnraged == true then 1.15 else 0.95
end

-- Resolves the active stageId for clip routing and one-shot tracking.
-- Once every stage in a multi-stage plan has ended, pins to the final stageId instead of dropping to nil/0
-- so patterns like N04 (stage 1 Left -> stage 2 Right) never revert to stage 1 and replay a ghost swipe.
function BossPoseRules.resolveClipStageId(
	stageIds: { number }?,
	endedStageIds: { [number]: boolean }?
): (number?, boolean)
	if type(stageIds) ~= "table" or #stageIds == 0 then
		return nil, false
	end
	local ended = endedStageIds or {}
	local lastId: number? = nil
	for _, stageId in stageIds do
		lastId = stageId
		if not ended[stageId] then
			return stageId, false
		end
	end
	return lastId, lastId ~= nil
end

-- Routes boss combat phases, v3.2 3-stage casting transitions (Windup/Cast_Loop -> Fire/Breath -> Exhausted_Tired),
-- N01..N10 Mixamo clips, B2F Fox overrides, alternating P065 swipes, LeapSlam,
-- Chase/Brake, and Knockdown/Stun Enter->Loop->Exit transitions to the authored clip catalog.
function BossPoseRules.resolveBossCombatClip(input: BossClipSelectInput): (string, { string }?)
	local phase = input.phase
	local elapsed = if isFinite(input.phaseElapsed) and (input.phaseElapsed :: number) >= 0
		then input.phaseElapsed :: number
		else 0
	local statusDur = if isFinite(input.statusDuration) and (input.statusDuration :: number) > 0
		then input.statusDuration :: number
		else 0

	if phase == "Idle" then
		if input.monsterId ~= nil then
			return BossPoseRules.resolveBossIdleClip(input.monsterId)
		end
		return input.defaultClip, nil
	elseif phase == "KnockedDown" then
		if elapsed < 0.45 then
			return "Boss_Common_Knockdown_Enter", { "Boss_Common_Knockdown_Loop", "Boss_AshWyvern_Knockdown_Loop" }
		elseif statusDur > 1.2 and elapsed >= statusDur - 0.55 then
			return "Boss_Common_Knockdown_Exit", { "Boss_Common_Knockdown_Loop", "Boss_AshWyvern_Knockdown_Loop" }
		end
		return "Boss_Common_Knockdown_Loop", { "Boss_AshWyvern_Knockdown_Loop" }
	elseif phase == "Stunned" then
		if elapsed < 0.40 then
			return "Boss_Common_Stun_Enter", { "Boss_Common_Stun_Loop", "Boss_AshWyvern_Stun_Loop" }
		elseif statusDur > 1.1 and elapsed >= statusDur - 0.50 then
			return "Boss_Common_Stun_Exit", { "Boss_Common_Stun_Loop", "Boss_AshWyvern_Stun_Loop" }
		end
		return "Boss_Common_Stun_Loop", { "Boss_AshWyvern_Stun_Loop" }
	elseif phase == "PartBreak" then
		return "Boss_Common_PartBreak", { "Boss_AshWyvern_PartBreak" }
	elseif phase == "Flinch" then
		return "Boss_Common_HitFlinch", { "Boss_AshWyvern_HitFlinch" }
	elseif phase == "Approach" then
		if input.approachMoved == true then
			return BossPoseRules.resolveBossApproachClip(input.monsterId)
		end
		return "Boss_Common_Brake", { "Boss_AshWyvern_Idle", "Boss_Pen_Idle" }
	elseif phase == "Telegraph" or phase == "Active" or phase == "Recovery" then
		local code = input.patternCode
		local variant = input.resolvedVariant
		local mid = input.monsterId
		local bp = input.comboStage
		local now = input.serverTime
		if bp ~= nil and now ~= nil then
			-- The parent stays Active across steps. Each charge has its own windup,
			-- and a retreat belongs to the upcoming leap or kick, not the previous hit.
			if
				bp.backstepStartServerTime
				and bp.backstepEndServerTime
				and now >= bp.backstepStartServerTime
				and now < bp.backstepEndServerTime
			then
				return "Boss_Common_Backstep", { "Boss_Common_Brake", "Boss_AshWyvern_Idle" }
			end
			if code == "N11" and bp.stage.patternCode == "N02" then
				return "Boss_Common_Basic_Jab", { "Boss_Common_Swipe_Left", "Boss_AshWyvern_ClawSwipe_01" }
			end
			code = bp.stage.patternCode
			variant = bp.comboStepVariant or code
			phase = if code == "N06" and now < bp.stage.hitStartServerTime then "Telegraph" else "Active"
		elseif code ~= nil and BossNeutralComboRules.getDefinition(code) ~= nil then
			-- No live stage remains after the final marker, even before the next FSM tick.
			if input.isExhausted == true then
				return "Boss_Common_Exhausted_Tired", { "Boss_AshWyvern_Idle", "Boss_Pen_Idle" }
			end
			return BossPoseRules.resolveBossRecoveryRestClip(mid, code)
		end

		-- B2F Fox signature routing (v3.2 3-stage sprint charge + exhaustion + per-burst overhead slam).
		if mid == 102 then
			if code == "P002" then
				if phase == "Telegraph" then
					return "Boss_Common_Charge_Windup_Loop",
						{ "Boss_Common_Charge_Sprint_Loop", "Boss_Common_Chase_Loop" }
				elseif phase == "Recovery" then
					if input.isExhausted == true then
						return "Boss_Common_Exhausted_Tired", { "Boss_Common_Brake", "Boss_AshWyvern_Idle" }
					elseif variant == "P002_TailBrokenStumble" or input.tailBroken == true then
						return "Boss_102_P002_TailBrokenStumble", { "Boss_Common_Exhausted_Tired", "Boss_Common_Brake" }
					end
					return "Boss_Common_Brake", { "Boss_Common_Exhausted_Tired", "Boss_AshWyvern_Idle" }
				end
				return "Boss_Common_Charge_Sprint_Loop",
					{ "Boss_Common_Charge_Tackle", "Boss_Common_Chase_Loop", "Boss_102_P002_Charge" }
			elseif code == "P015" then
				if phase == "Recovery" then
					return "Boss_Common_Brake", { "Boss_AshWyvern_Idle" }
				end
				-- shouldRestartClipPerStage("P015") replays this slam once per ground burst.
				return "Boss_Common_Slam_Overhead_L",
					{ "Boss_Common_HeavySlam", "Boss_102_P015_BurstCast", "Boss_AshWyvern_AshRoarSlam_01" }
			end
		end

		-- v3.2 3-Stage Signature Casting State Machine (Windup/Cast_Loop -> Fire/Breath -> Exhausted_Tired)
		-- Structure-summon / area-gimmick patterns use mixamo_boss_selfmagic (hands raised to sky).
		if code == "P046" then
			if phase == "Recovery" then
				return "Boss_Common_Exhausted_Tired", { "Boss_Common_Brake", "Boss_AshWyvern_Idle" }
			end
			return "Boss_Common_Reflect_Guard_Loop",
				{ "Boss_Gym_Intro_Flex", "Boss_Common_SkillCast", "Boss_AshWyvern_AshRoarSlam_01" }
		elseif code == "P056" or code == "P025" or code == "P034" then
			if phase == "Telegraph" then
				return "Boss_Common_Summon_GroundSlam",
					{ "Boss_Common_Reflect_Guard_Loop", "Boss_Common_Cast_Charge_Loop", "Boss_Common_SkillCast" }
			elseif phase == "Active" then
				return "Boss_Common_Cast_Release_Roar", { "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
			end
			return "Boss_Common_Exhausted_Tired", { "Boss_Common_Brake", "Boss_AshWyvern_Idle" }
		elseif code == "P014" then
			if phase == "Telegraph" then
				return "Boss_Common_Cast_Charge_Loop", { "Boss_Common_SkillCast", "Boss_AshWyvern_AshRoarSlam_01" }
			elseif phase == "Active" then
				return "Boss_Common_Breath_Fire_Loop", { "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
			end
			return "Boss_Common_Exhausted_Tired", { "Boss_Common_Brake", "Boss_AshWyvern_Idle" }
		elseif code == "P042" or code == "P022" or code == "P028" or code == "P058" then
			if phase == "Telegraph" then
				return "Boss_Common_Reflect_Guard_Loop",
					{ "Boss_Common_Summon_GroundSlam", "Boss_Common_Cast_Charge_Loop", "Boss_Common_SkillCast" }
			elseif phase == "Active" then
				return "Boss_Common_Summon_GroundSlam",
					{ "Boss_Common_Throw_Dumbbell", "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
			end
			return "Boss_Common_Brake", { "Boss_AshWyvern_Idle" }
		elseif code == "P023" or code == "P035" then
			if phase == "Telegraph" then
				return "Boss_Common_Cast_Charge_Loop", { "Boss_Common_SkillCast", "Boss_AshWyvern_AshRoarSlam_01" }
			elseif phase == "Active" then
				return "Boss_Common_Breath_Fire_Loop", { "Boss_Common_SkillCast", "Boss_AshWyvern_AshRoarSlam_01" }
			end
			return "Boss_Common_Exhausted_Tired", { "Boss_Common_Brake", "Boss_AshWyvern_Idle" }
		elseif code == "P054" then
			return "Boss_Common_Summon_GroundSlam", { "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
		elseif code == "P032" or code == "P031" then
			return "Boss_Common_Throw_Dumbbell", { "Boss_Common_Swipe_Right", "Boss_AshWyvern_TailSweep_01" }
		elseif code == "P010" or code == "P047" then
			return "Boss_Common_StompWave", { "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
		elseif code == "P006" or code == "P059" then
			if phase == "Telegraph" then
				return "Boss_Common_AirJump", { "Boss_Common_LeapSlam", "Boss_Common_HeavySlam" }
			elseif code == "P006" and phase == "Recovery" then
				return "Boss_Common_StompWave", { "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
			end
			return "Boss_Common_LeapSlam", { "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
		elseif code == "P002_Magma" or code == "P044" or code == "P044_Hyper" then
			if phase == "Telegraph" then
				return "Boss_Common_Charge_Windup_Loop", { "Boss_Common_Charge_Sprint_Loop", "Boss_Common_Chase_Loop" }
			elseif phase == "Recovery" then
				if code == "P044_Hyper" or input.isExhausted == true then
					return "Boss_Common_Exhausted_Tired", { "Boss_Common_Brake", "Boss_AshWyvern_Idle" }
				elseif input.tailBroken == true and code == "P002_Magma" then
					return "Boss_102_P002_TailBrokenStumble", { "Boss_Common_Exhausted_Tired", "Boss_Common_Brake" }
				end
				return "Boss_Common_Brake", { "Boss_Common_Exhausted_Tired", "Boss_AshWyvern_Idle" }
			end
			return "Boss_Common_Charge_Sprint_Loop",
				{ "Boss_Common_Charge_Tackle", "Boss_Common_Chase_Loop", "Boss_102_P002_Charge" }
		end

		-- v3.2 Neutral Pool N01..N10 with Mixamo clips + published fallbacks.
		if code == "N01" then
			if mid == 115 then
				return "Boss_Common_QuadPunch", { "Boss_Common_Basic_OneTwo", "Boss_AshWyvern_ClawSwipe_01" }
			end
			return "Boss_Common_BodyJabCross",
				{ "Boss_Common_Basic_OneTwo", "Boss_Common_Swipe_Right", "Boss_AshWyvern_ClawSwipe_01" }
		elseif code == "N02" then
			if mid == 103 or mid == 109 then
				return "Boss_Common_FlyingKneeCombo",
					{ "Boss_Common_Basic_OneTwoSlam", "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
			end
			return "Boss_Common_Basic_OneTwoSlam",
				{ "Boss_Common_HeavySlam", "Boss_Common_Swipe_Right", "Boss_AshWyvern_AshRoarSlam_01" }
		elseif code == "N03" then
			return "Boss_Common_Slam_Overhead_L",
				{ "Boss_Common_Basic_TwoHandSlam", "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
		elseif code == "N04" then
			if mid == 108 then
				return "Boss_Common_CrescentKick_L",
					{ "Boss_Common_Swipe_Left", "Boss_Common_Swipe_Right", "Boss_AshWyvern_ClawSwipe_01" }
			end
			if input.stageIndex == 2 then
				return "Boss_Common_Swipe_Right", { "Boss_Common_Swipe_Left", "Boss_AshWyvern_ClawSwipe_01" }
			end
			return "Boss_Common_Swipe_Left", { "Boss_Common_Swipe_Right", "Boss_AshWyvern_ClawSwipe_01" }
		elseif code == "N05" then
			if input.tailBroken == true then
				return "Boss_Common_Swipe_Right", { "Boss_Common_Swipe_Left", "Boss_AshWyvern_ClawSwipe_01" }
			end
			return "Boss_Common_TailSpinSweep", { "Boss_Common_SkillCast", "Boss_AshWyvern_TailSweep_01" }
		elseif code == "N06" then
			if phase == "Telegraph" then
				return "Boss_Common_Charge_Windup_Loop", { "Boss_Common_Charge_Sprint_Loop", "Boss_Common_Chase_Loop" }
			elseif phase == "Recovery" then
				if input.isExhausted == true then
					return "Boss_Common_Exhausted_Tired", { "Boss_Common_Brake", "Boss_AshWyvern_Idle" }
				elseif input.tailBroken == true then
					return "Boss_102_P002_TailBrokenStumble", { "Boss_Common_Exhausted_Tired", "Boss_Common_Brake" }
				end
				return "Boss_Common_Brake", { "Boss_Common_Exhausted_Tired", "Boss_AshWyvern_Idle" }
			end
			if mid == 115 then
				return "Boss_Common_DropKick",
					{ "Boss_Common_Charge_Tackle", "Boss_Common_Charge_Sprint_Loop", "Boss_Common_Chase_Loop" }
			end
			return "Boss_Common_Charge_Sprint_Loop",
				{ "Boss_Common_Charge_Tackle", "Boss_Common_Chase_Loop", "Boss_Common_Walk_Loop" }
		elseif code == "N07" then
			return "Boss_Common_LeapSlam", { "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
		elseif code == "N08" then
			if phase == "Telegraph" and elapsed < 0.55 then
				return "Boss_Common_Backstep", { "Boss_Common_Brake", "Boss_AshWyvern_Idle" }
			end
			return "Boss_Common_FlyingKick_L",
				{ "Boss_102_P002_Charge", "Boss_Common_LeapSlam", "Boss_Common_Swipe_Left" }
		elseif code == "N09" then
			return "Boss_Common_StompWave", { "Boss_Common_SkillCast", "Boss_AshWyvern_AshRoarSlam_01" }
		elseif code == "N10" then
			if mid == 107 or mid == 111 or mid == 113 then
				return "Boss_Common_Throw_Dumbbell", { "Boss_Common_SkillCast", "Boss_AshWyvern_AshRoarSlam_01" }
			end
			return "Boss_Common_FrontFireball", { "Boss_Common_SkillCast", "Boss_AshWyvern_AshRoarSlam_01" }
		end
		if code == "BasicAttack" then
			if variant == "BasicAttack_Jab" then
				return "Boss_Common_Basic_Jab", { "Boss_Common_Swipe_Left", "Boss_AshWyvern_ClawSwipe_01" }
			elseif variant == "BasicAttack_RightCross" then
				return "Boss_Common_Basic_RightCross",
					{ "Boss_Common_Swipe_Right", "Boss_Common_Swipe_Left", "Boss_AshWyvern_ClawSwipe_01" }
			elseif variant == "BasicAttack_LeftHook" then
				return "Boss_Common_Basic_LeftHook", { "Boss_Common_Swipe_Left", "Boss_AshWyvern_ClawSwipe_01" }
			elseif variant == "BasicAttack_OneTwo" then
				return "Boss_Common_Basic_OneTwo",
					{ "Boss_Common_Swipe_Right", "Boss_Common_Swipe_Left", "Boss_AshWyvern_ClawSwipe_01" }
			elseif variant == "BasicAttack_TwoHandSlam" then
				return "Boss_Common_Basic_TwoHandSlam", { "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
			elseif variant == "BasicAttack_OneTwoSlam" then
				return "Boss_Common_Basic_OneTwoSlam",
					{ "Boss_Common_HeavySlam", "Boss_Common_Swipe_Right", "Boss_AshWyvern_AshRoarSlam_01" }
			elseif variant == "BasicAttack_RightSwipe" then
				return "Boss_Common_Swipe_Right", { "Boss_Common_Swipe_Left", "Boss_AshWyvern_ClawSwipe_01" }
			end
			return "Boss_Common_Swipe_Left", { "Boss_AshWyvern_ClawSwipe_01" }
		end
		if code == "P065" then
			if variant == "P065_RightSwipe" then
				return "Boss_Common_Swipe_Right", { "Boss_Common_Swipe_Left", "Boss_AshWyvern_ClawSwipe_01" }
			end
			return "Boss_Common_Swipe_Left", { "Boss_AshWyvern_ClawSwipe_01" }
		end
		if code == "P066_LeapSlam" or input.patternCategory == "LeapSlam" then
			return "Boss_Common_LeapSlam", { "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
		end
		if
			input.patternCategory == "AoE"
			or input.patternCategory == "Combo"
			or input.defaultClip == "Boss_AshWyvern_TailSweep_01"
			or input.defaultClip == "Boss_AshWyvern_AshRoarSlam_01"
		then
			return "Boss_Common_SkillCast", { "Boss_Common_HeavySlam", "Boss_AshWyvern_AshRoarSlam_01" }
		end
		if input.defaultClip == "Boss_AshWyvern_ClawSwipe_01" then
			return "Boss_Common_Swipe_Left", { "Boss_AshWyvern_ClawSwipe_01" }
		end
	end

	return input.defaultClip, nil
end

local WALL_CRASH_CHARGE_CODES: { [string]: boolean } = {
	N06 = true,
	P002 = true,
	P002_Magma = true,
	P044 = true,
	P044_Hyper = true,
}

function BossPoseRules.isWallCrashChargePattern(patternCode: string?): boolean
	return type(patternCode) == "string" and WALL_CRASH_CHARGE_CODES[patternCode] == true
end

-- Advances the boss along (dirX, dirZ) by moveDelta studs, clamped inside the arena (minus margin),
-- and reports whether the charge meaningfully slammed into the outer arena wall.
-- impactTravelDist overrides moveDelta for incremental per-tick charges (e.g. N06 movedDistInPattern).
function BossPoseRules.computeArenaClampedLungeWithWallHit(
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	moveDelta: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossMargin: number?,
	impactTravelDist: number?
): (number, number, boolean)
	if
		not isFinite(originX)
		or not isFinite(originZ)
		or not isFinite(moveDelta)
		or moveDelta <= 0
		or not isFinite(arenaCenterX)
		or not isFinite(arenaCenterZ)
		or not isFinite(arenaRadius)
	then
		return originX, originZ, false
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
			return arenaCenterX, arenaCenterZ, false
		end
		local scale = maxRadius / dist
		local clampedX = arenaCenterX + offsetX * scale
		local clampedZ = arenaCenterZ + offsetZ * scale
		local travel = if impactTravelDist ~= nil and isFinite(impactTravelDist)
			then impactTravelDist :: number
			else moveDelta
		local outwardCos = (dx * offsetX + dz * offsetZ) / dist
		local hitWall = (dist - maxRadius) > 0.25 and travel >= 4 and outwardCos >= 0.35
		return clampedX, clampedZ, hitWall
	end
	return nextX, nextZ, false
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
	local nextX, nextZ = BossPoseRules.computeArenaClampedLungeWithWallHit(
		originX,
		originZ,
		dirX,
		dirZ,
		moveDelta,
		arenaCenterX,
		arenaCenterZ,
		arenaRadius,
		bossMargin,
		nil
	)
	return nextX, nextZ
end

-- Computes horizontal torso half-extent for a single-MeshPart HumanoidRigDescription boss.
-- Uses min(sizeX, sizeZ) * 0.65 (avoiding T-pose arm span inflation on X), clamped to [1.8, 5.0].
-- Returns nil if sizeX or sizeZ is non-finite or <= 0.
function BossPoseRules.computeSkinnedBossTorsoHalfExtent(sizeX: number, sizeZ: number): number?
	if not isFinite(sizeX) or not isFinite(sizeZ) or sizeX <= 0 or sizeZ <= 0 then
		return nil
	end
	return math.clamp(math.min(sizeX, sizeZ) * 0.65, 1.8, 5.0)
end

-- Derives the soft-body horizontal push-out radius from the boss's standing footOffset (clamped [2.5, 6.0]).
-- 1-arg call keeps existing behavior. 2-arg call with a positive finite torsoHalfExtent uses a 3.0..6.2 torso barrier.
function BossPoseRules.computeBossCoreRadius(standingFootOffset: number?, torsoHalfExtent: number?): number
	if torsoHalfExtent ~= nil and isFinite(torsoHalfExtent) and torsoHalfExtent > 0 then
		local footEstimate = 0
		if standingFootOffset ~= nil and isFinite(standingFootOffset) and standingFootOffset > 0 then
			footEstimate = standingFootOffset * 0.45
		end
		return math.clamp(
			math.max(footEstimate, torsoHalfExtent + 1.1),
			MIN_TORSO_BARRIER_RADIUS,
			MAX_TORSO_BARRIER_RADIUS
		)
	end
	if standingFootOffset == nil or not isFinite(standingFootOffset) or standingFootOffset <= 0 then
		return DEFAULT_CORE_RADIUS
	end
	return math.clamp(standingFootOffset * 0.45, MIN_CORE_RADIUS, MAX_CORE_RADIUS)
end

local function allFinite(...: number): boolean
	for _, value in { ... } do
		if not isFinite(value) then
			return false
		end
	end
	return true
end

local function copyTransform(source: BossRenderTransform): BossRenderTransform
	return {
		x = source.x,
		y = source.y,
		z = source.z,
		yaw = source.yaw,
		pitchDeg = source.pitchDeg,
		rollDeg = source.rollDeg,
	}
end

local function transformIsFinite(value: BossRenderTransform): boolean
	return allFinite(value.x, value.y, value.z, value.yaw, value.pitchDeg, value.rollDeg)
end

local function dampChannel(current: number, target: number, rate: number, dt: number): number
	local alpha = 1 - math.exp(-rate * dt)
	local nextValue = current + (target - current) * alpha
	if math.abs(target - nextValue) < SMOOTHING_EPSILON then
		return target
	end
	return nextValue
end

-- Framerate-independent exponential damping from `current` toward `target`. Never mutates its inputs.
function BossPoseRules.stepSmoothedBossTransform(
	current: BossRenderTransform,
	target: BossRenderTransform,
	dt: number,
	config: BossSmoothingConfig?
): BossRenderTransform
	if not transformIsFinite(current) then
		return copyTransform(target)
	end
	if not isFinite(dt) or dt <= 0 then
		return copyTransform(current)
	end
	if not transformIsFinite(target) then
		return copyTransform(current)
	end
	local step = math.clamp(dt, 0, MAX_SMOOTHING_DT)
	local cfg: BossSmoothingConfig = config or {}
	local posRate = positiveOr(cfg.posRate, DEFAULT_POS_RATE)
	local yRate = positiveOr(cfg.yRate, DEFAULT_Y_RATE)
	local yawRate = positiveOr(cfg.yawRate, DEFAULT_YAW_RATE)
	local tiltRate = positiveOr(cfg.tiltRate, DEFAULT_TILT_RATE)
	local snapDistance = positiveOr(cfg.snapDistance, DEFAULT_SNAP_DISTANCE)

	local dx = target.x - current.x
	local dy = target.y - current.y
	local dz = target.z - current.z
	if math.sqrt(dx * dx + dy * dy + dz * dz) >= snapDistance then
		return copyTransform(target)
	end

	local twoPi = math.pi * 2
	local yawDelta = ((target.yaw - current.yaw + math.pi) % twoPi) - math.pi
	local yawAlpha = 1 - math.exp(-yawRate * step)
	local nextYaw = current.yaw + yawDelta * yawAlpha
	if math.abs(yawDelta * (1 - yawAlpha)) < SMOOTHING_EPSILON then
		nextYaw = target.yaw
	end

	return {
		x = dampChannel(current.x, target.x, posRate, step),
		y = dampChannel(current.y, target.y, yRate, step),
		z = dampChannel(current.z, target.z, posRate, step),
		yaw = nextYaw,
		pitchDeg = dampChannel(current.pitchDeg, target.pitchDeg, tiltRate, step),
		rollDeg = dampChannel(current.rollDeg, target.rollDeg, tiltRate, step),
	}
end

-- Pushes a player horizontally out of the boss's core cylinder. Returns (nextX, nextZ, wasPushed).
function BossPoseRules.computeSoftBodyPushout(
	playerX: number,
	playerZ: number,
	bossX: number,
	bossZ: number,
	minRadius: number,
	allowPassThrough: boolean?
): (number, number, boolean)
	if allowPassThrough == true or not allFinite(playerX, playerZ, bossX, bossZ, minRadius) or minRadius <= 0 then
		return playerX, playerZ, false
	end
	local dx = playerX - bossX
	local dz = playerZ - bossZ
	local distSq = dx * dx + dz * dz
	if distSq >= minRadius * minRadius then
		return playerX, playerZ, false
	end
	if distSq < 1e-8 then
		return bossX, bossZ + minRadius, true
	end
	local dist = math.sqrt(distSq)
	return bossX + (dx / dist) * minRadius, bossZ + (dz / dist) * minRadius, true
end

local function isValidPushCircle(circle: PushCircle?): boolean
	if type(circle) ~= "table" then
		return false
	end
	return isFinite(circle.x) and isFinite(circle.z) and isFinite(circle.radius) and circle.radius > 0
end

-- Runs 2 passes over up to 4 valid circles, projecting the player radially outside every violated circle.
function BossPoseRules.computeMultiCirclePushout(
	playerX: number,
	playerZ: number,
	circles: { PushCircle },
	allowPassThrough: boolean?
): (number, number, boolean)
	if allowPassThrough == true or not allFinite(playerX, playerZ) or type(circles) ~= "table" then
		return playerX, playerZ, false
	end
	local nextX = playerX
	local nextZ = playerZ
	local wasPushed = false
	for _ = 1, MULTI_CIRCLE_PASSES do
		local used = 0
		for _, circle in circles do
			if used >= MAX_PUSH_CIRCLES then
				break
			end
			if isValidPushCircle(circle) then
				used += 1
				local pushedX, pushedZ, pushed =
					BossPoseRules.computeSoftBodyPushout(nextX, nextZ, circle.x, circle.z, circle.radius, false)
				if pushed then
					nextX = pushedX
					nextZ = pushedZ
					wasPushed = true
				end
			end
		end
	end
	return nextX, nextZ, wasPushed
end

-- Removes only the inward XZ velocity component toward (centerX, centerZ), preserving tangential slide.
function BossPoseRules.stripInwardVelocity(
	vx: number,
	vz: number,
	playerX: number,
	playerZ: number,
	centerX: number,
	centerZ: number
): (number, number)
	if not allFinite(vx, vz, playerX, playerZ, centerX, centerZ) then
		return vx, vz
	end
	local dx = playerX - centerX
	local dz = playerZ - centerZ
	local distSq = dx * dx + dz * dz
	if distSq < 1e-8 then
		return vx, vz
	end
	local dist = math.sqrt(distSq)
	local nx = dx / dist
	local nz = dz / dist
	local dot = vx * nx + vz * nz
	if dot < 0 then
		return vx - dot * nx, vz - dot * nz
	end
	return vx, vz
end

-- LocalTransparencyModifier alpha in [0, MAX_CAMERA_FADE] as the camera approaches/enters the boss torso core.
function BossPoseRules.resolveCameraCoreFadeAlpha(
	camX: number,
	camY: number,
	camZ: number,
	bossX: number,
	bossY: number,
	bossZ: number,
	innerRadius: number,
	outerRadius: number
): number
	if not allFinite(camX, camY, camZ, bossX, bossY, bossZ, innerRadius, outerRadius) or outerRadius <= 0 then
		return 0
	end
	local inner = math.clamp(innerRadius, 0, outerRadius)
	local dx = camX - bossX
	local dy = camY - bossY
	local dz = camZ - bossZ
	local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
	if dist >= outerRadius then
		return 0
	end
	if dist <= inner or outerRadius - inner < 1e-6 then
		return MAX_CAMERA_FADE
	end
	return ((outerRadius - dist) / (outerRadius - inner)) * MAX_CAMERA_FADE
end

-- Returns the maximum camera-core fade alpha across valid spheres, or 0 when inputs are invalid/empty.
function BossPoseRules.resolveMultiPointCameraFadeAlpha(
	camX: number,
	camY: number,
	camZ: number,
	spheres: { CameraFadeSphere }
): number
	if not allFinite(camX, camY, camZ) or type(spheres) ~= "table" then
		return 0
	end
	local best = 0
	for _, sphere in spheres do
		if type(sphere) == "table" then
			local alpha = BossPoseRules.resolveCameraCoreFadeAlpha(
				camX,
				camY,
				camZ,
				sphere.x,
				sphere.y,
				sphere.z,
				sphere.innerRadius,
				sphere.outerRadius
			)
			if alpha > best then
				best = alpha
			end
		end
	end
	return math.clamp(best, 0, MAX_CAMERA_FADE)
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

-- Rotate a telegraph fill direction from its spawn aim to the current aim.
-- atan2(x, z) increases opposite the (x*cos - z*sin, x*sin + z*cos) rotate(), so the delta is negated
-- to keep fill.dir aligned with CFrame.lookAt / recordBasisCFrame.
function BossPoseRules.rotateTelegraphFillDir(
	baseDirX: number,
	baseDirZ: number,
	baseAimX: number,
	baseAimZ: number,
	curAimX: number,
	curAimZ: number
): (number, number)
	local function normalize(x: number, z: number): (number, number)
		if not isFinite(x) or not isFinite(z) then
			return 0, 1
		end
		local len = math.sqrt(x * x + z * z)
		if len <= 1e-6 then
			return 0, 1
		end
		return x / len, z / len
	end
	local bx, bz = normalize(baseDirX, baseDirZ)
	local ax, az = normalize(baseAimX, baseAimZ)
	local cx, cz = normalize(curAimX, curAimZ)
	local deltaAngle = math.atan2(cx, cz) - math.atan2(ax, az)
	local c = math.cos(-deltaAngle)
	local s = math.sin(-deltaAngle)
	return bx * c - bz * s, bx * s + bz * c
end

BossPoseRules.BOSS_DASH_LERP_SEC = 0.45
BossPoseRules.BOSS_DASH_ATTR_SEC = 0.50

function BossPoseRules.computeBossDashEaseOutQuad(now: number, startAt: number, durationSec: number?): number
	local duration = if isFinite(durationSec) and (durationSec :: number) > 0
		then durationSec :: number
		else BossPoseRules.BOSS_DASH_LERP_SEC
	if not isFinite(now) or not isFinite(startAt) then
		return 1
	end
	local u = math.clamp((now - startAt) / duration, 0, 1)
	return 1 - (1 - u) * (1 - u)
end

function BossPoseRules.lerpBossDash(
	startX: number,
	startZ: number,
	endX: number,
	endZ: number,
	alpha: number
): (number, number)
	local t = if isFinite(alpha) then math.clamp(alpha, 0, 1) else 1
	local sx = if isFinite(startX) then startX else 0
	local sz = if isFinite(startZ) then startZ else 0
	local ex = if isFinite(endX) then endX else sx
	local ez = if isFinite(endZ) then endZ else sz
	return sx + (ex - sx) * t, sz + (ez - sz) * t
end

-- Linear fill progress in [0, 1] from elapsedSec / durationSec.
-- Returns 1 if durationSec <= 0 (or non-finite) and elapsedSec >= 0; returns 0 if elapsedSec is non-finite or <= 0.
function BossPoseRules.computeTelegraphFillProgress(elapsedSec: number, durationSec: number): number
	if not isFinite(elapsedSec) or elapsedSec <= 0 then
		return 0
	end
	if not isFinite(durationSec) or durationSec <= 0 then
		return 1
	end
	return math.clamp(elapsedSec / durationSec, 0, 1)
end

-- Splits a circular sector (radius, halfAngleDeg in (0, 180]) into N equal slices for gap-free WedgePart pairs.
-- Default N = math.clamp(math.ceil((halfAngleDeg * 2) / 18), 3, 12).
-- Returns empty table {} if radius <= 0, halfAngleDeg <= 0, or any required input is non-finite.
function BossPoseRules.computeConeFanSegments(
	radius: number,
	halfAngleDeg: number,
	segmentCount: number?
): { ConeFanSegment }
	if not isFinite(radius) or radius <= 0 or not isFinite(halfAngleDeg) or halfAngleDeg <= 0 then
		return {}
	end
	if segmentCount ~= nil and (not isFinite(segmentCount) or segmentCount < 1) then
		return {}
	end
	local halfAngle = math.min(halfAngleDeg, 180)
	local count: number
	if segmentCount ~= nil then
		count = math.max(1, math.floor(segmentCount))
	else
		count = math.clamp(math.ceil((halfAngle * 2) / 18), 3, 12)
	end
	local halfAngleRad = math.rad(halfAngle)
	local sliceAngle = (halfAngleRad * 2) / count
	local sliceHalf = sliceAngle * 0.5
	local halfChord = radius * math.sin(sliceHalf)
	local apothem = radius * math.cos(sliceHalf)
	local segments: { ConeFanSegment } = {}
	for index = 1, count do
		table.insert(segments, {
			angleRad = -halfAngleRad + sliceHalf + (index - 1) * sliceAngle,
			halfChord = halfChord,
			apothem = apothem,
		})
	end
	return segments
end

-- Returns true ONLY when breakPartId == "Tail" and isBroken == true.
-- Head, Back, and Leg meshes stay visible on the rig when broken (only their seal VFX hides).
function BossPoseRules.shouldHideBrokenPartMesh(breakPartId: string?, isBroken: boolean?): boolean
	return breakPartId == "Tail" and isBroken == true
end

-- Computes deterministic initial launch velocity (vx, vy, vz) in studs/sec for a severed tail debris mesh.
-- Pushes outward along (tail - boss) XZ (falling back to boss backward vector from bossYaw if coincident)
-- at horizontal speed 12 studs/s and upward speed 14 studs/s.
function BossPoseRules.computeSeveredTailImpulse(
	bossYaw: number,
	tailX: number,
	tailZ: number,
	bossX: number,
	bossZ: number
): (number, number, number)
	local yaw = if isFinite(bossYaw) then bossYaw else 0
	local dx = 0
	local dz = 0
	local coincident = true
	if isFinite(tailX) and isFinite(tailZ) and isFinite(bossX) and isFinite(bossZ) then
		dx = tailX - bossX
		dz = tailZ - bossZ
		local len = math.sqrt(dx * dx + dz * dz)
		if len >= 1e-4 then
			dx /= len
			dz /= len
			coincident = false
		end
	end
	if coincident then
		-- Boss forward is (-sin(yaw), -cos(yaw)); backward is the opposite.
		dx = math.sin(yaw)
		dz = math.cos(yaw)
	end
	return dx * 12, 14, dz * 12
end

-- Patterns whose single action clip must replay cleanly on each stage advance (e.g. P047 3-wave stomp,
-- P015 multi-burst, P044_Hyper 3 dashes, P059 multi-slam, N04 2-hit swipe).
local PER_STAGE_RESTART_PATTERNS: { [string]: boolean } = {
	P047 = true,
	P015 = true,
	P044_Hyper = true,
	P059 = true,
	N04 = true,
}

function BossPoseRules.shouldRestartClipPerStage(patternCode: string?): boolean
	return type(patternCode) == "string" and PER_STAGE_RESTART_PATTERNS[patternCode] == true
end

-- Steady playback speed for single-clip multi-hit combos (N01, N02) so all hits stay in natural mocap
-- proportion and the clip never outruns or lags behind the final combo stage.
function BossPoseRules.computeMultiHitComboSpeed(
	clipLastHitSec: number?,
	planLastHitSec: number?,
	enrageSpeedMult: number?
): number
	local enrage = if isFinite(enrageSpeedMult) and (enrageSpeedMult :: number) > 0
		then math.clamp(enrageSpeedMult :: number, 0.75, 1.5)
		else 1
	if
		clipLastHitSec == nil
		or not isFinite(clipLastHitSec)
		or (clipLastHitSec :: number) <= 0.05
		or planLastHitSec == nil
		or not isFinite(planLastHitSec)
		or (planLastHitSec :: number) <= 0.05
	then
		return math.clamp(enrage, 0.8, 1.45)
	end
	return math.clamp(((clipLastHitSec :: number) / (planLastHitSec :: number)) * enrage, 0.8, 1.45)
end

-- Option C (Action Pacing Curve): decouples attack clip playback from recoveryEndSec so boss attacks never
-- slow-motion stretch across multi-second punish windows.
--   * Windup (elapsed < targetHitStart): scales smoothly so clip's mocap HitStart peak lands on targetHitStart.
--   * Active strike (targetHitStart <= elapsed <= targetHitEnd): explosive 1.25x snap for weighty impact.
--   * Follow-through (elapsed > targetHitEnd): crisp natural speed (1.0x * enrage) before blending to Recovery/Idle.
function BossPoseRules.computeBossAttackPlaybackSpeed(input: BossAttackPlaybackInput): number
	if type(input) ~= "table" then
		return 1
	end
	local enrage = if isFinite(input.enrageSpeedMult) and (input.enrageSpeedMult :: number) > 0
		then math.clamp(input.enrageSpeedMult :: number, 0.75, 1.5)
		else 1
	local clipHitStart = input.clipHitStartSec
	local targetHitStart = input.targetHitStartSec
	local targetHitEnd = input.targetHitEndSec
	local elapsed = if isFinite(input.elapsedInClipSec) and input.elapsedInClipSec >= 0
		then input.elapsedInClipSec
		else 0

	if
		clipHitStart == nil
		or not isFinite(clipHitStart)
		or (clipHitStart :: number) <= 0.02
		or targetHitStart == nil
		or not isFinite(targetHitStart)
		or (targetHitStart :: number) <= 0.02
	then
		return math.clamp(enrage, 0.75, 1.6)
	end

	local windupSpeed = math.clamp(((clipHitStart :: number) / (targetHitStart :: number)) * enrage, 0.55, 2.2)
	local hitEnd = if targetHitEnd ~= nil
			and isFinite(targetHitEnd)
			and (targetHitEnd :: number) > (targetHitStart :: number)
		then targetHitEnd :: number
		else (targetHitStart :: number) + 0.22

	if elapsed < (targetHitStart :: number) then
		return windupSpeed
	elseif elapsed <= hitEnd then
		return math.clamp(math.max(windupSpeed, 1.0) * 1.25, 1.05, 2.4)
	end
	return math.clamp(1.05 * enrage, 0.85, 1.6)
end

return BossPoseRules
