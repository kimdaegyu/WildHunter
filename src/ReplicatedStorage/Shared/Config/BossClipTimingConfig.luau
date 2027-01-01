--!strict
-- Pure-data SSOT of measured Roblox Studio boss animation clip durations and KeyframeMarker timestamps.
-- Measured from ReplicatedStorage.Animations.Boss via scripts/studio/export_boss_clip_timings.luau.
-- Used by both runtime (BossPoseRules / DungeonRuntimeAdapter) and Lune unit/sim tests.

local BossClipTimingConfig = {}

export type HitWindow = {
	hitStart: number,
	hitEnd: number,
}

export type ClipTimingEntry = {
	lengthSec: number,
	looped: boolean,
	hitStartSec: number?,
	hitEndSec: number?,
	hitWindows: { HitWindow }?,
}

local function entry(
	lengthSec: number,
	looped: boolean,
	hitStartSec: number?,
	hitEndSec: number?,
	hitWindows: { HitWindow }?
): ClipTimingEntry
	return table.freeze({
		lengthSec = lengthSec,
		looped = looped,
		hitStartSec = hitStartSec,
		hitEndSec = hitEndSec,
		hitWindows = if hitWindows ~= nil then table.freeze(hitWindows) else nil,
	})
end

local CLIPS: { [string]: ClipTimingEntry } = {
	Boss_102_P002_Charge = entry(4.700, false, 1.600, 1.850),
	Boss_102_P002_TailBrokenStumble = entry(5.600, false, 1.600, 1.850),
	Boss_102_P015_BurstCast = entry(2.250, false, 1.000, 1.254),
	Boss_Common_AirJump = entry(2.167, false, 0.767, 1.267),
	Boss_Common_Backstep = entry(0.867, false, 0.100, 0.433),
	Boss_Common_Basic_OneTwo = entry(1.320, false, 0.189, 0.377, {
		{ hitStart = 0.189, hitEnd = 0.377 },
		{ hitStart = 0.503, hitEnd = 0.691 },
	}),
	Boss_Common_Basic_OneTwoSlam = entry(2.840, false, 0.228, 0.456, {
		{ hitStart = 0.228, hitEnd = 0.456 },
		{ hitStart = 0.608, hitEnd = 0.836 },
		{ hitStart = 1.676, hitEnd = 1.836 },
	}),
	Boss_Common_Basic_TwoHandSlam = entry(2.080, false, 0.918, 1.049),
	Boss_Common_BodyJabCross = entry(1.367, false, 0.367, 0.467, {
		{ hitStart = 0.367, hitEnd = 0.467 },
		{ hitStart = 0.600, hitEnd = 0.700 },
	}),
	Boss_Common_Brake = entry(0.700, false, nil, nil),
	Boss_Common_Cast_Fire_2H = entry(2.700, false, 1.333, 1.433),
	Boss_Common_Cast_Release_Roar = entry(5.400, false, 1.867, 2.267),
	Boss_Common_Charge_Windup_Loop = entry(2.500, true, nil, nil),
	Boss_Common_Charge_Sprint_Loop = entry(1.067, true, nil, nil),
	Boss_Common_Charge_Tackle = entry(1.767, false, 0.333, 0.700),
	Boss_Common_Chase_Loop = entry(0.880, true, nil, nil),
	Boss_Common_Walk_Loop = entry(0.867, true, nil, nil),
	Boss_Common_Knockdown_Flail_Loop = entry(0.800, true, nil, nil),
	Boss_Common_CrescentKick_L = entry(2.667, false, 1.333, 1.433),
	Boss_Common_DropKick = entry(2.900, false, 1.400, 1.500),
	Boss_Common_Exhausted_Tired = entry(4.033, true, nil, nil),
	Boss_Common_FlyingKick_L = entry(1.500, false, 0.433, 0.533),
	Boss_Common_FlyingKneeCombo = entry(2.667, false, 0.867, 0.967, {
		{ hitStart = 0.867, hitEnd = 0.967 },
		{ hitStart = 1.167, hitEnd = 1.267 },
		{ hitStart = 1.600, hitEnd = 1.700 },
	}),
	Boss_Common_FrontFireball = entry(3.367, false, 2.267, 2.367),
	Boss_Common_HeavySlam = entry(2.250, false, 1.000, 1.254),
	Boss_Common_LeapSlam = entry(2.750, false, 1.250, 1.500),
	Boss_Common_QuadPunch = entry(3.000, false, 0.600, 0.700, {
		{ hitStart = 0.600, hitEnd = 0.700 },
		{ hitStart = 0.833, hitEnd = 0.933 },
		{ hitStart = 1.067, hitEnd = 1.167 },
		{ hitStart = 1.333, hitEnd = 1.433 },
	}),
	Boss_Common_Slam_Overhead_L = entry(1.400, false, 0.600, 0.700),
	Boss_Common_StompWave = entry(1.867, false, 0.733, 0.900),
	Boss_Common_Stun_Loop = entry(2.200, true, nil, nil),
	Boss_Common_Summon_GroundSlam = entry(2.967, false, 1.400, 1.567),
	Boss_Common_Swipe_Left = entry(2.220, false, 1.082, 1.193),
	Boss_Common_Swipe_Right = entry(2.220, false, 1.082, 1.193),
	Boss_Common_TailSpinSweep = entry(2.667, false, 1.333, 1.433),
	Boss_Common_Throw_Dumbbell = entry(2.467, false, 1.033, 1.133),
	Boss_Gym_Comedy_ProteinDrink = entry(1.800, true, nil, nil),
	Boss_Gym_Defeat_FallBack = entry(1.967, false, nil, nil),
	Boss_Gym_Exercise_KettlebellSwing = entry(1.967, true, nil, nil),
	Boss_Gym_Exercise_OverheadSquat = entry(1.867, true, nil, nil),
	Boss_Gym_Exercise_PushUp = entry(1.533, true, nil, nil),
	Boss_Gym_Intro_Flex = entry(1.967, true, nil, nil),
}

BossClipTimingConfig.CLIPS = table.freeze(CLIPS)

function BossClipTimingConfig.get(clipName: string?): ClipTimingEntry?
	if type(clipName) ~= "string" then
		return nil
	end
	return CLIPS[clipName]
end

return table.freeze(BossClipTimingConfig)
