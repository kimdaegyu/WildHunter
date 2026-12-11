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
local ASSET_ID_PREFIX = "rbxassetid://"

local STANDARD_MARKER_SET: { [string]: boolean } = {}
for _, name in ipairs(AnimationContractRules.STANDARD_MARKERS) do
	STANDARD_MARKER_SET[name] = true
end

local DUMMY_WEAPONS: { [string]: boolean } = {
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
	if type(weaponType) == "string" and DUMMY_WEAPONS[weaponType] == true then
		return "Player_" .. weaponType .. "_DummyAuto"
	end
	return "Player_" .. DEFAULT_DUMMY_WEAPON .. "_DummyAuto"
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
	return clips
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
