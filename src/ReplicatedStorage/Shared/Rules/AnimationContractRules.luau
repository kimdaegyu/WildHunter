--!strict
-- Pure animation contract: standard Keyframe Marker names, clip-name resolvers, and the Zone 1 clip manifest.
-- No engine globals. AnimationDriver (adapter) applies these decisions to Animator/AnimationTrack instances.

local AnimationContractRules = {}

export type MarkerKind =
	"Telegraph"
	| "HitStart"
	| "HitEnd"
	| "IFrameStart"
	| "IFrameEnd"
	| "ComboWindow"
	| "DodgeCancel"
	| "SuperArmorStart"
	| "SuperArmorEnd"
	| "ChargeFlash"
	| "MoveStart"
	| "MoveEnd"
	| "Footstep"
	| "SFX"

export type MarkerEvent = {
	kind: MarkerKind,
	param: string,
	stage: number?,
	soundCue: string?,
}

export type ClipAuditResult = {
	valid: boolean,
	missing: { string },
	invalidIds: { string },
}

AnimationContractRules.STANDARD_MARKERS = {
	"Telegraph",
	"HitStart",
	"HitEnd",
	"IFrameStart",
	"IFrameEnd",
	"ComboWindow",
	"DodgeCancel",
	"SuperArmorStart",
	"SuperArmorEnd",
	"ChargeFlash",
	"MoveStart",
	"MoveEnd",
	"Footstep",
	"SFX",
} :: { string }

local DEFAULT_MOB_PREFIX = "Mob_MossSlime"
local DEFAULT_BOSS_PREFIX = "Boss_AshWyvern"
local DEFAULT_DUMMY_WEAPON = "Greatsword"
local DEFAULT_DODGE_CLIP = "Player_Common_Dodge"
local ASSET_ID_PREFIX = "rbxassetid://"

local STANDARD_MARKER_SET: { [string]: boolean } = {}
for _, name in ipairs(AnimationContractRules.STANDARD_MARKERS) do
	STANDARD_MARKER_SET[name] = true
end

local KNOWN_WEAPONS: { [string]: boolean } = {
	Greatsword = true,
	Hammer = true,
	DualBlades = true,
	Staff = true,
}

local function trim(value: string): string
	return (string.gsub(value, "^%s*(.-)%s*$", "%1"))
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function trimmedOrEmpty(value: any): string
	if type(value) ~= "string" then
		return ""
	end
	return trim(value)
end

local function prefixOrDefault(prefabName: string?, fallback: string): string
	local trimmed = trimmedOrEmpty(prefabName)
	if trimmed == "" then
		return fallback
	end
	return trimmed
end

function AnimationContractRules.isStandardMarker(name: string): boolean
	return type(name) == "string" and STANDARD_MARKER_SET[name] == true
end

function AnimationContractRules.parseMarkerEvent(markerName: string, param: string?): MarkerEvent?
	if not AnimationContractRules.isStandardMarker(markerName) then
		return nil
	end
	local trimmedParam = trimmedOrEmpty(param)
	local event: MarkerEvent = {
		kind = markerName :: MarkerKind,
		param = trimmedParam,
	}
	if markerName == "ChargeFlash" then
		local parsed = tonumber(trimmedParam)
		local stage = 1
		if parsed ~= nil and isFinite(parsed) then
			stage = math.floor(parsed)
		end
		event.stage = math.clamp(stage, 1, 3)
	elseif markerName == "SFX" then
		event.soundCue = if trimmedParam ~= "" then trimmedParam else nil
	elseif markerName == "Footstep" then
		event.soundCue = if trimmedParam ~= "" then trimmedParam else "Footstep"
	end
	return event
end

function AnimationContractRules.isValidAnimationId(assetId: string?): boolean
	if type(assetId) ~= "string" then
		return false
	end
	local digits = trim(assetId)
	if string.sub(digits, 1, #ASSET_ID_PREFIX) == ASSET_ID_PREFIX then
		digits = string.sub(digits, #ASSET_ID_PREFIX + 1)
	end
	if string.match(digits, "^%d+$") == nil then
		return false
	end
	local value = tonumber(digits)
	return value ~= nil and isFinite(value) and value > 0
end

function AnimationContractRules.resolveCarryClip(isCarrying: boolean, isMoving: boolean): string?
	if isCarrying ~= true then
		return nil
	end
	if isMoving == true then
		return "Player_CarryCage_Walk"
	end
	return "Player_CarryCage_Idle"
end

function AnimationContractRules.resolveDummyAutoClip(weaponType: string): string
	if type(weaponType) == "string" and KNOWN_WEAPONS[weaponType] == true then
		return "Player_" .. weaponType .. "_DummyAuto"
	end
	return "Player_" .. DEFAULT_DUMMY_WEAPON .. "_DummyAuto"
end

function AnimationContractRules.resolveDodgeClips(weaponType: string?): { string }
	if type(weaponType) == "string" and KNOWN_WEAPONS[weaponType] == true then
		return { "Player_" .. weaponType .. "_Dodge_Forward", DEFAULT_DODGE_CLIP }
	end
	return { DEFAULT_DODGE_CLIP }
end

function AnimationContractRules.resolveWeaponStanceClips(
	weaponType: string?,
	isWeaponDrawn: boolean,
	isMoving: boolean,
	isCharging: boolean
): { string }
	if isCharging == true then
		if type(weaponType) == "string" and KNOWN_WEAPONS[weaponType] == true then
			return { "Player_" .. weaponType .. "_ChargeHold" }
		end
		return {}
	end
	if isWeaponDrawn ~= true then
		return {}
	end
	local suffix = if isMoving == true then "_Run" else "_Idle"
	local fallback = if isMoving == true then "Player_Common_Run" else "Player_Common_Idle"
	if type(weaponType) == "string" and KNOWN_WEAPONS[weaponType] == true then
		return { "Player_" .. weaponType .. suffix, fallback }
	end
	return { fallback }
end

function AnimationContractRules.resolveMobClip(prefabName: string, state: string, isMoving: boolean): string
	local prefix = prefixOrDefault(prefabName, DEFAULT_MOB_PREFIX)
	if state == "Dead" or state == "Death" then
		return prefix .. "_Death"
	elseif state == "Attack" or state == "Attacking" then
		return prefix .. "_Attack_01"
	elseif state == "Hit" or state == "Hitstun" then
		return prefix .. "_Hit"
	elseif state == "Chase" or state == "Return" or state == "Walk" or isMoving == true then
		return prefix .. "_Walk"
	end
	return prefix .. "_Idle"
end

function AnimationContractRules.resolveBossClip(
	phase: string,
	activePatternClip: string?,
	_isEnraged: boolean?, -- reserved: enraged variants share the base clips today
	bossPrefix: string?
): string
	local prefix = prefixOrDefault(bossPrefix, DEFAULT_BOSS_PREFIX)
	if phase == "Dead" then
		return prefix .. "_Death"
	elseif phase == "KnockedDown" then
		return prefix .. "_Knockdown_Loop"
	elseif phase == "Stunned" then
		return prefix .. "_Stun_Loop"
	elseif phase == "PartBreak" then
		return prefix .. "_PartBreak"
	elseif phase == "Flinch" then
		return prefix .. "_HitFlinch"
	elseif phase == "Approach" then
		return prefix .. "_Walk"
	elseif phase == "Telegraph" or phase == "Active" or phase == "Recovery" then
		local clip = trimmedOrEmpty(activePatternClip)
		if clip ~= "" then
			return clip
		end
	end
	return prefix .. "_Idle"
end

function AnimationContractRules.shouldUseWhiteboxTilt(hasActiveAnimTrack: boolean): boolean
	return not (hasActiveAnimTrack == true)
end

local LOOP_CLIP_SUFFIXES = {
	"_Idle",
	"_Run",
	"_Walk",
	"_Move",
	"_Loop",
	"_Knockdown",
	"_ChargeHold",
	"_DumbbellCurl",
	"_Squat",
	"_BicepCurl",
	"_AirSquat",
	"_AirSquatBentArms",
	"_PushUp",
	"_Burpee",
	"_OverheadSquat",
	"_BackSquat",
	"_KettlebellSwing",
}

AnimationContractRules.GYM_BOSS_CLIPS = table.freeze({
	DumbbellCurl = "Boss_Gym_Idle_DumbbellCurl",
	Squat = "Boss_Gym_Idle_Squat",
	IntroFlex = "Boss_Gym_Intro_Flex",
	DefeatFallBack = "Boss_Gym_Defeat_FallBack",
	BicepCurl = "Boss_Gym_Exercise_BicepCurl",
	AirSquat = "Boss_Gym_Exercise_AirSquat",
	AirSquatBentArms = "Boss_Gym_Exercise_AirSquatBentArms",
	PushUp = "Boss_Gym_Exercise_PushUp",
	Burpee = "Boss_Gym_Exercise_Burpee",
	OverheadSquat = "Boss_Gym_Exercise_OverheadSquat",
	BackSquat = "Boss_Gym_Exercise_BackSquat",
	KettlebellSwing = "Boss_Gym_Exercise_KettlebellSwing",
	PullUpEnter = "Boss_Gym_PullUp_Enter",
	PullUpLoop = "Boss_Gym_PullUp_Loop",
	PullUpExit = "Boss_Gym_PullUp_Exit",
})

export type MobAnimOverrides = {
	idleAnimClip: string?,
	moveAnimClip: string?,
	attackAnimClip: string?,
}

local function pushUnique(list: { string }, seen: { [string]: boolean }, clipName: string?)
	local trimmed = trimmedOrEmpty(clipName)
	if trimmed == "" or seen[trimmed] then
		return
	end
	seen[trimmed] = true
	table.insert(list, trimmed)
end

-- Returns priority-ordered unique clip names for a field mob.
function AnimationContractRules.resolveMobClipCandidates(
	prefabName: string,
	state: string,
	isMoving: boolean,
	overrides: MobAnimOverrides?,
	attackMode: string?
): { string }
	local prefix = prefixOrDefault(prefabName, DEFAULT_MOB_PREFIX)
	local clips: { string } = {}
	local seen: { [string]: boolean } = {}
	local idleOverride = if overrides ~= nil then overrides.idleAnimClip else nil
	local moveOverride = if overrides ~= nil then overrides.moveAnimClip else nil
	local attackOverride = if overrides ~= nil then overrides.attackAnimClip else nil

	if state == "Attack" or state == "Attacking" then
		pushUnique(clips, seen, attackOverride)
		pushUnique(clips, seen, prefix .. "_Attack_01")
		if attackMode == "Projectile" or attackMode == "Lob" then
			pushUnique(clips, seen, "Mob_R15_Attack_Ranged")
		else
			pushUnique(clips, seen, "Mob_R15_Attack_Melee")
		end
	elseif state == "Dead" or state == "Death" then
		pushUnique(clips, seen, prefix .. "_Death")
	elseif state == "Hit" or state == "Hitstun" then
		pushUnique(clips, seen, prefix .. "_Hit")
	elseif state == "Chase" or state == "Return" or state == "Walk" or isMoving == true then
		pushUnique(clips, seen, moveOverride)
		pushUnique(clips, seen, prefix .. "_Walk")
		pushUnique(clips, seen, "Mob_R15_Move")
	else
		pushUnique(clips, seen, idleOverride)
		pushUnique(clips, seen, prefix .. "_Idle")
		pushUnique(clips, seen, "Mob_R15_Idle")
	end
	return clips
end

function AnimationContractRules.resolvePenCompanionClips(
	_prefabName: string,
	isBoss: boolean,
	isMoving: boolean
): { string }
	if isBoss == true then
		if isMoving == true then
			return { "Boss_Pen_Walk", "Mob_R15_Move" }
		end
		return { "Boss_Pen_Idle", "Mob_R15_Idle" }
	end
	local state = if isMoving == true then "Walk" else "Idle"
	return AnimationContractRules.resolveMobClipCandidates(_prefabName, state, isMoving, nil, nil)
end

function AnimationContractRules.shouldLoopClip(clipName: string?): boolean
	if type(clipName) ~= "string" or clipName == "" then
		return false
	end
	for _, suffix in ipairs(LOOP_CLIP_SUFFIXES) do
		if #clipName >= #suffix and string.sub(clipName, -#suffix) == suffix then
			return true
		end
	end
	return false
end

function AnimationContractRules.computePlaybackSpeed(
	trackLengthSec: number?,
	targetDurationSec: number?,
	speedMult: number?,
	maxSpeed: number?
): number
	local mult = 1
	if type(speedMult) == "number" and isFinite(speedMult) and speedMult > 0 then
		mult = speedMult
	end
	local cap = 4.0
	if type(maxSpeed) == "number" and isFinite(maxSpeed) and maxSpeed >= 0.25 then
		cap = maxSpeed
	end
	local speed = mult
	if
		type(trackLengthSec) == "number"
		and isFinite(trackLengthSec)
		and trackLengthSec > 0
		and type(targetDurationSec) == "number"
		and isFinite(targetDurationSec)
		and targetDurationSec > 0
	then
		speed = (trackLengthSec / targetDurationSec) * mult
	end
	return math.clamp(speed, 0.25, cap)
end

-- MHW-style anticipation -> explosive cleave -> weighty recovery speed curve multiplier.
-- Heavy weapons (Greatsword/Hammer) emphasize windup drag and fast impact without re-authoring clips.
function AnimationContractRules.computeAttackSpeedCurveMult(
	weaponType: string?,
	elapsedSec: number,
	hitStartSec: number,
	hitEndSec: number,
	recoveryEndSec: number
): number
	if
		not isFinite(elapsedSec)
		or not isFinite(hitStartSec)
		or not isFinite(hitEndSec)
		or not isFinite(recoveryEndSec)
		or recoveryEndSec <= 0
		or hitEndSec <= hitStartSec
	then
		return 1
	end
	local windupMult = 1
	local cleaveMult = 1
	local recoveryMult = 1
	if weaponType == "Greatsword" then
		windupMult = 0.78
		cleaveMult = 1.45
		recoveryMult = 0.88
	elseif weaponType == "Hammer" then
		windupMult = 0.85
		cleaveMult = 1.3
		recoveryMult = 0.92
	else
		return 1
	end
	local t = math.clamp(elapsedSec, 0, recoveryEndSec)
	if t < hitStartSec then
		return windupMult
	elseif t <= hitEndSec then
		return cleaveMult
	end
	return recoveryMult
end

local PLAYER_COMMON_CLIPS = {
	"Player_Common_Idle",
	"Player_Common_Run",
	"Player_Common_Dodge",
	"Player_Common_Hit",
	"Player_Common_Launch",
	"Player_Common_Knockdown",
	"Player_Common_Getup",
	"Player_CarryCage_Idle",
	"Player_CarryCage_Walk",
}

local WEAPON_MOVE_CLIPS = {
	"Player_Greatsword_Run",
	"Player_Greatsword_Idle",
	"Player_Greatsword_Attack_01",
	"Player_Greatsword_Attack_02",
	"Player_Greatsword_Attack_03",
	"Player_Greatsword_Charge_01",
	"Player_Greatsword_Charge_02",
	"Player_Greatsword_Charge_03",
	"Player_Greatsword_Tackle_01",
	"Player_Greatsword_Special_01",
	"Player_Greatsword_Skill1_01",
	"Player_Greatsword_Skill2_01",
	"Player_Hammer_Attack_01",
	"Player_Hammer_Attack_02",
	"Player_Hammer_Attack_03",
	"Player_Hammer_Charge_01",
	"Player_Hammer_Charge_02",
	"Player_Hammer_Special_01",
	"Player_Hammer_Skill1_01",
	"Player_Hammer_Skill2_01",
	"Player_DualBlades_Attack_01",
	"Player_DualBlades_Attack_02",
	"Player_DualBlades_Attack_03",
	"Player_DualBlades_Charge_01",
	"Player_DualBlades_Charge_02",
	"Player_DualBlades_Special_01",
	"Player_DualBlades_Skill1_01",
	"Player_DualBlades_Skill2_01",
	"Player_Staff_Cast_01",
	"Player_Staff_Cast_02",
	"Player_Staff_Cast_03",
	"Player_Staff_Charge_01",
	"Player_Staff_Charge_02",
	"Player_Staff_Special_01",
	"Player_Staff_Skill1_01",
	"Player_Staff_Skill2_01",
}

local DUMMY_AUTO_WEAPONS = { "Greatsword", "Hammer", "DualBlades", "Staff" }
local ZONE1_MOBS = { "Mob_MossSlime", "Mob_FangBoar", "Mob_CaveStalker" }
local MOB_CLIP_SUFFIXES = { "_Idle", "_Walk", "_Attack_01", "_Hit", "_Death" }
local BOSS_CLIP_SUFFIXES = {
	"_Idle",
	"_Walk",
	"_ClawSwipe_01",
	"_TailSweep_01",
	"_LungingBite_01",
	"_AshRoarSlam_01",
	"_HitFlinch",
	"_PartBreak",
	"_Stun_Loop",
	"_Knockdown_Loop",
	"_Death",
}

-- Returns a fresh list each call so callers may mutate it freely.
function AnimationContractRules.defaultZone1Clips(): { string }
	local clips: { string } = {}
	for _, clip in ipairs(PLAYER_COMMON_CLIPS) do
		table.insert(clips, clip)
	end
	for _, clip in ipairs(WEAPON_MOVE_CLIPS) do
		table.insert(clips, clip)
	end
	for _, weapon in ipairs(DUMMY_AUTO_WEAPONS) do
		table.insert(clips, "Player_" .. weapon .. "_DummyAuto")
	end
	for _, mob in ipairs(ZONE1_MOBS) do
		for _, suffix in ipairs(MOB_CLIP_SUFFIXES) do
			table.insert(clips, mob .. suffix)
		end
	end
	for _, suffix in ipairs(BOSS_CLIP_SUFFIXES) do
		table.insert(clips, DEFAULT_BOSS_PREFIX .. suffix)
	end
	table.insert(clips, "Boss_Pen_Idle")
	table.insert(clips, "Boss_Pen_Walk")
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.DumbbellCurl)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.Squat)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.IntroFlex)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.DefeatFallBack)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.BicepCurl)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.AirSquat)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.AirSquatBentArms)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.PushUp)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.Burpee)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.OverheadSquat)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.BackSquat)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.KettlebellSwing)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.PullUpEnter)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.PullUpLoop)
	table.insert(clips, AnimationContractRules.GYM_BOSS_CLIPS.PullUpExit)
	table.insert(clips, "Mob_R15_Idle")
	table.insert(clips, "Mob_R15_Move")
	table.insert(clips, "Mob_R15_Attack_Melee")
	table.insert(clips, "Mob_R15_Attack_Ranged")
	return clips
end

export type FieldAttackMarkers = {
	clipName: string,
	telegraphSec: number,
	hitStartSec: number,
	hitEndSec: number,
	durationSec: number,
}

-- Authored TASK-332 Keyframe Marker times. Live IDs stay unpublished; runtime falls back.
AnimationContractRules.FIELD_ATTACK_MARKERS = {
	Slam = {
		clipName = "Mob_R15_Attack_Slam",
		telegraphSec = 0.16,
		hitStartSec = 0.46,
		hitEndSec = 0.55,
		durationSec = 0.90,
	},
	Throw = {
		clipName = "Mob_R15_Attack_Throw",
		telegraphSec = 0.18,
		hitStartSec = 0.60,
		hitEndSec = 0.70,
		durationSec = 1.10,
	},
	Shoot = {
		clipName = "Mob_R15_Attack_Shoot",
		telegraphSec = 0.14,
		hitStartSec = 0.40,
		hitEndSec = 0.48,
		durationSec = 0.95,
	},
	Thrust = {
		clipName = "Mob_R15_Attack_Thrust",
		telegraphSec = 0.14,
		hitStartSec = 0.43,
		hitEndSec = 0.52,
		durationSec = 0.84,
	},
	Charge = {
		clipName = "Mob_R15_Attack_Charge",
		telegraphSec = 0.20,
		hitStartSec = 0.60,
		hitEndSec = 0.84,
		durationSec = 1.24,
	},
}

function AnimationContractRules.fieldAttackMarkers(suffix: string?): FieldAttackMarkers?
	if type(suffix) ~= "string" or suffix == "" then
		return nil
	end
	return AnimationContractRules.FIELD_ATTACK_MARKERS[suffix]
end

-- registeredClipIds maps clipName -> animation asset id. Never mutates its inputs.
function AnimationContractRules.validateClipRegistry(
	registeredClipIds: { [string]: string },
	requiredClips: { string }
): ClipAuditResult
	local missing: { string } = {}
	local invalidIds: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, clip in ipairs(requiredClips) do
		if not seen[clip] then
			seen[clip] = true
			local assetId = registeredClipIds[clip]
			if assetId == nil then
				table.insert(missing, clip)
			elseif not AnimationContractRules.isValidAnimationId(assetId) then
				table.insert(invalidIds, clip)
			end
		end
	end
	return {
		valid = #missing == 0 and #invalidIds == 0,
		missing = missing,
		invalidIds = invalidIds,
	}
end

return AnimationContractRules
