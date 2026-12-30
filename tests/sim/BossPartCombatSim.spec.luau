--!strict
-- B1F Ash Wyvern 4-part combat: conditional stun/knockdown, seal breaks, and multi-hit ticks.

local fs = require("@lune/fs")
local BossCombatFSM = require("../../src/ReplicatedStorage/Shared/Rules/BossCombatFSM")
local BossHitboxRules = require("../../src/ReplicatedStorage/Shared/Rules/BossHitboxRules")
local CombatSessionDomain = require("../../src/ServerScriptService/Server/Domain/CombatSessionDomain")
local CombatTableLoader = require("../../src/ReplicatedStorage/Shared/Config/CombatTableLoader")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DamageRules = require("../../src/ReplicatedStorage/Shared/Rules/DamageRules")
local DungeonRuntimeDomain = require("../../src/ServerScriptService/Server/Domain/DungeonRuntimeDomain")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function patternByCode(patterns: { any }, code: string): any
	for _, pattern in patterns do
		if pattern.patternCode == code then
			return pattern
		end
	end
	error("missing pattern " .. code, 2)
end

return function(t: any)
	local assert = t.assert
	local dungeon = DungeonTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	})
	local combat = CombatTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		weapons = readRows("WeaponDataSheet.txt"),
		weaponMoves = readRows("WeaponMoveDataSheet.txt"),
	})
	local wyvern = dungeon.monstersById[101]
	-- All live bosses (100..115) run Phase 2..5 casts; inject legacy 4-move fixture onto local floor-13 copy for FSM regression.
	local patterns = DungeonTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = {
			{
				Id = "53",
				MonsterId = "113",
				PatternCode = "ClawSwipe",
				Weight = "35",
				MinRange = "0",
				MaxRange = "14",
				TelegraphSec = "1",
				HitStartSec = "1",
				HitEndSec = "1.22",
				RecoveryEndSec = "4",
				DamageMult = "1.2",
				TargetThreatWeight = "1.2",
				TargetDistWeight = "1.5",
				AnimClipName = "Boss_AshWyvern_ClawSwipe_01",
				PatternCategory = "Melee",
				MoveDist = "4",
				MoveStartSec = "0.42",
				MoveEndSec = "0.7",
				TrackStopSec = "0.38",
				TelegraphShape = "Cone",
				HitboxRange = "14",
				HitboxWidth = "110",
				ImpactType = "Knockback",
				KnockbackDist = "10",
				LaunchHeight = "0",
				DownDurationSec = "0",
				HitstopSec = "0.04",
				CameraShakePreset = "Medium",
				CooldownSec = "0",
				MinHpRatio = "0",
				MaxHpRatio = "1",
				EnrageWeightMult = "1",
				BrokenDamageMult = "1",
				BrokenRangeMult = "1",
			},
			{
				Id = "54",
				MonsterId = "113",
				PatternCode = "TailSweep",
				Weight = "30",
				MinRange = "4",
				MaxRange = "22",
				TelegraphSec = "0.65",
				HitStartSec = "0.65",
				HitEndSec = "0.92",
				RecoveryEndSec = "3",
				DamageMult = "1.6",
				TargetThreatWeight = "1.5",
				TargetDistWeight = "1",
				AnimClipName = "Boss_AshWyvern_TailSweep_01",
				PatternCategory = "Melee",
				MoveDist = "0",
				MoveStartSec = "0.65",
				MoveEndSec = "0.92",
				TrackStopSec = "0.5",
				TelegraphShape = "Cone",
				HitboxRange = "22",
				HitboxWidth = "180",
				ImpactType = "Knockdown",
				KnockbackDist = "16",
				LaunchHeight = "0",
				DownDurationSec = "1.2",
				HitstopSec = "0.06",
				CameraShakePreset = "Heavy",
				CooldownSec = "4",
				MinHpRatio = "0",
				MaxHpRatio = "1",
				EnrageWeightMult = "1.2",
				RequiredUnbrokenPart = "Tail",
				BrokenDamageMult = "1",
				BrokenRangeMult = "1",
			},
			{
				Id = "55",
				MonsterId = "113",
				PatternCode = "LungingBite",
				Weight = "20",
				MinRange = "12",
				MaxRange = "36",
				TelegraphSec = "0.75",
				HitStartSec = "0.75",
				HitEndSec = "1.05",
				RecoveryEndSec = "2.5",
				DamageMult = "1.9",
				TargetThreatWeight = "1.8",
				TargetDistWeight = "0.6",
				AnimClipName = "Boss_AshWyvern_LungingBite_01",
				PatternCategory = "Charge",
				MoveDist = "28",
				MoveStartSec = "0.6",
				MoveEndSec = "1.05",
				TrackStopSec = "0.5",
				TelegraphShape = "Line",
				HitboxRange = "34",
				HitboxWidth = "12",
				ImpactType = "Launch",
				KnockbackDist = "22",
				LaunchHeight = "10",
				DownDurationSec = "1.4",
				HitstopSec = "0.08",
				CameraShakePreset = "Heavy",
				CooldownSec = "6",
				MinHpRatio = "0",
				MaxHpRatio = "1",
				EnrageWeightMult = "1.5",
				BrokenDamageMult = "1",
				BrokenRangeMult = "1",
			},
			{
				Id = "56",
				MonsterId = "113",
				PatternCode = "AshRoarSlam",
				Weight = "15",
				MinRange = "0",
				MaxRange = "26",
				TelegraphSec = "0.9",
				HitStartSec = "0.9",
				HitEndSec = "1.25",
				RecoveryEndSec = "2.1",
				DamageMult = "2.4",
				TargetThreatWeight = "2",
				TargetDistWeight = "1",
				AnimClipName = "Boss_AshWyvern_AshRoarSlam_01",
				PatternCategory = "LeapSlam",
				MoveDist = "14",
				MoveStartSec = "0.55",
				MoveEndSec = "0.95",
				TrackStopSec = "0.6",
				TelegraphShape = "Circle",
				HitboxRange = "26",
				HitboxWidth = "26",
				ImpactType = "Launch",
				KnockbackDist = "24",
				LaunchHeight = "12",
				DownDurationSec = "1.6",
				HitstopSec = "0.09",
				CameraShakePreset = "Ultra",
				CooldownSec = "8",
				MinHpRatio = "0",
				MaxHpRatio = "0.85",
				EnrageWeightMult = "1.8",
				BrokenDamageMult = "1",
				BrokenRangeMult = "1",
			},
		},
	}).bossPatternsByMonsterId[113]
	dungeon.bossPatternsByMonsterId[113] = patterns
	local stage13Boss = dungeon.monstersById[113]
	local partList = dungeon.bossPartsByMonsterId[101]
	local partConfigs: { [string]: any } = {}
	for _, part in partList do
		partConfigs[part.breakPartId] = part
	end

	local function freshBoss(): any
		return BossCombatFSM.createInitial(wyvern.baseHp, wyvern.stunThreshold, wyvern.knockdownThreshold, partList, {
			stunDurationSec = wyvern.stunDurationSec,
			knockdownDurationSec = wyvern.knockdownDurationSec,
			enrageHpRatio = wyvern.enrageHpRatio,
			enrageSpeedMult = wyvern.enrageSpeedMult,
			enrageDamageMult = wyvern.enrageDamageMult,
		})
	end

	local function bossHit(
		state: any,
		damage: number,
		stun: number,
		knockdown: number,
		partBreak: number,
		partId: string?
	): any
		return BossCombatFSM.applyHit(state, {
			damage = damage,
			stunDamage = stun,
			knockdownDamage = knockdown,
			partBreakDamage = partBreak,
			partId = partId,
		}, partConfigs)
	end

	local SYNTHETIC_PARTS = {
		{
			breakPartId = "Head",
			hitZone = "Weak",
			hitZoneMult = 1.5,
			breakThresholdRatio = 0.22,
			breakRewardItemId = 105,
			breakRewardCount = 1,
			brokenHitZoneMult = 1.5,
			stunMult = 1,
			knockdownMult = 0,
			partBreakFlinchSec = 2.8,
		},
		{
			breakPartId = "Tail",
			hitZone = "Normal",
			hitZoneMult = 1.1,
			breakThresholdRatio = 0.25,
			breakRewardItemId = 102,
			breakRewardCount = 2,
			brokenHitZoneMult = 1.1,
			stunMult = 0,
			knockdownMult = 0,
			partBreakFlinchSec = 2.5,
		},
		{
			breakPartId = "Back",
			hitZone = "Armored",
			hitZoneMult = 0.75,
			breakThresholdRatio = 0.28,
			breakRewardItemId = 101,
			breakRewardCount = 4,
			brokenHitZoneMult = 1.25,
			stunMult = 0,
			knockdownMult = 0,
			partBreakFlinchSec = 2.8,
		},
		{
			breakPartId = "Leg",
			hitZone = "Normal",
			hitZoneMult = 1,
			breakThresholdRatio = 0,
			breakRewardItemId = 0,
			breakRewardCount = 0,
			brokenHitZoneMult = 1,
			stunMult = 0,
			knockdownMult = 1,
			partBreakFlinchSec = 0,
		},
	}
	local syntheticConfigs: { [string]: any } = {}
	for _, part in SYNTHETIC_PARTS do
		syntheticConfigs[part.breakPartId] = part
	end

	local function freshSynthetic(): any
		return BossCombatFSM.createInitial(
			wyvern.baseHp,
			wyvern.stunThreshold,
			wyvern.knockdownThreshold,
			SYNTHETIC_PARTS,
			{
				stunDurationSec = wyvern.stunDurationSec,
				knockdownDurationSec = wyvern.knockdownDurationSec,
				enrageHpRatio = wyvern.enrageHpRatio,
				enrageSpeedMult = wyvern.enrageSpeedMult,
				enrageDamageMult = wyvern.enrageDamageMult,
			}
		)
	end

	local function syntheticHit(
		state: any,
		damage: number,
		stun: number,
		knockdown: number,
		partBreak: number,
		partId: string?
	): any
		return BossCombatFSM.applyHit(state, {
			damage = damage,
			stunDamage = stun,
			knockdownDamage = knockdown,
			partBreakDamage = partBreak,
			partId = partId,
		}, syntheticConfigs)
	end

	t.test("Tail and plain body hits accumulate Stun and Knockdown", function()
		local tail = bossHit(freshBoss(), 10, 20, 20, 0, "Tail")
		assert.equal(tail.state.stunAccum, 20)
		assert.equal(tail.state.knockdownAccum, 20)
		assert.near(tail.appliedHpDamage, 14.5, 1e-9)

		local body = bossHit(freshBoss(), 10, 20, 20, 0, nil)
		assert.equal(body.state.stunAccum, 20)
		assert.equal(body.state.knockdownAccum, 20)
		assert.near(body.appliedHpDamage, 10, 1e-9)
		assert.falsy(body.triggeredStun)
		assert.falsy(body.triggeredKnockdown)
	end)

	t.test("synthetic 4-part FSM still routes Head stun and Leg knockdown", function()
		local tail = syntheticHit(freshSynthetic(), 10, 20, 20, 0, "Tail")
		assert.equal(tail.state.stunAccum, 0)
		assert.equal(tail.state.knockdownAccum, 0)
		assert.near(tail.appliedHpDamage, 11, 1e-9)

		local back = syntheticHit(freshSynthetic(), 10, 20, 20, 0, "Back")
		assert.equal(back.state.stunAccum, 0)
		assert.equal(back.state.knockdownAccum, 0)
		assert.near(back.appliedHpDamage, 7.5, 1e-9)

		local head = syntheticHit(freshSynthetic(), 10, 20, 20, 0, "Head")
		assert.equal(head.state.stunAccum, 20)
		assert.equal(head.state.knockdownAccum, 0)
		assert.near(head.appliedHpDamage, 15, 1e-9)

		local leg = syntheticHit(freshSynthetic(), 10, 20, 20, 0, "Leg")
		assert.equal(leg.state.stunAccum, 0)
		assert.equal(leg.state.knockdownAccum, 20)
		assert.near(leg.appliedHpDamage, 10, 1e-9)
	end)

	t.test("status windows do not chain-stack more stun or knockdown", function()
		local stunned = bossHit(freshBoss(), 10, 250, 0, 0, nil)
		assert.equal(stunned.state.phase, "Stunned")
		assert.equal(stunned.state.stunAccum, 0)
		local duringStun = bossHit(stunned.state, 20, 85, 0, 0, nil)
		assert.equal(duringStun.state.phase, "Stunned")
		assert.near(duringStun.appliedHpDamage, 20, 1e-9)

		local toppled = bossHit(freshBoss(), 10, 0, 320, 0, nil)
		assert.equal(toppled.state.phase, "KnockedDown")
		assert.equal(toppled.state.knockdownAccum, 0)
		local duringDown = bossHit(toppled.state, 20, 0, 75, 0, nil)
		assert.equal(duringDown.state.phase, "KnockedDown")
		assert.near(duringDown.appliedHpDamage, 20, 1e-9)
	end)

	t.test("Tail breaks, knockdown cancels the swing, and broken Tail stays softened", function()
		local boss = freshBoss()
		assert.equal(boss.parts.Tail.threshold, 765)

		local hurt = bossHit(boss, 2700, 0, 0, 0, nil)
		assert.truthy(hurt.state.isEnraged)
		local started = BossCombatFSM.startPattern(hurt.state, patternByCode(patterns, "ClawSwipe"))
		assert.equal(started.phase, "Telegraph")
		local broke = bossHit(started, 100, 0, 0, 1125, "Tail")
		assert.equal(broke.brokenPartId, "Tail")
		assert.truthy(broke.triggeredPartBreakStagger)
		assert.equal(broke.state.phase, "KnockedDown")
		assert.equal(broke.state.activePattern, nil)
		assert.equal(broke.state.statusDuration, 5.5)
		assert.near(broke.appliedHpDamage, 145, 1e-9)
		assert.truthy(broke.state.isEnraged)
		assert.equal(BossCombatFSM.step(broke.state, 5.4).phase, "KnockedDown")
		local recovered = BossCombatFSM.step(broke.state, 5.5)
		assert.equal(recovered.phase, "Idle")

		local burst = bossHit(broke.state, 100, 0, 0, 0, "Tail")
		assert.near(burst.appliedHpDamage, 165, 1e-9)
		local softened = bossHit(recovered, 100, 0, 0, 0, "Tail")
		assert.near(softened.appliedHpDamage, 110, 1e-9)
		assert.equal(softened.brokenPartId, nil)
	end)

	t.test("broken parts weaken or seal the matching patterns", function()
		local bite = patternByCode(patterns, "LungingBite")
		local roar = patternByCode(patterns, "AshRoarSlam")
		local intactBite = BossCombatFSM.resolvePatternEffectiveStats(bite, {})
		assert.equal(intactBite.damageMult, bite.damageMult)
		assert.equal(intactBite.hitboxRange, bite.hitboxRange)
		assert.equal(intactBite.moveDist, bite.moveDist)
		local unbrokenBite = BossCombatFSM.resolvePatternEffectiveStats(bite, { Tail = true })
		assert.equal(unbrokenBite.damageMult, bite.damageMult)
		assert.equal(unbrokenBite.hitboxRange, bite.hitboxRange)
		assert.equal(unbrokenBite.moveDist, bite.moveDist)
		local unbrokenRoar = BossCombatFSM.resolvePatternEffectiveStats(roar, { Tail = true })
		assert.equal(unbrokenRoar.damageMult, roar.damageMult)
		assert.equal(unbrokenRoar.hitboxRange, roar.hitboxRange)
		assert.equal(unbrokenRoar.moveDist, roar.moveDist)

		local function countTail(brokenTail: boolean): number
			local total = 0
			for i = 0, 199 do
				local rolled = BossCombatFSM.choosePattern(patterns, 13, function()
					return (i + 0.5) / 200
				end, {
					hpRatio = 1,
					brokenParts = if brokenTail then { Tail = true } else {},
					now = 0,
				})
				if rolled ~= nil and rolled.patternCode == "TailSweep" then
					total += 1
				end
			end
			return total
		end
		assert.truthy(countTail(false) > 0)
		assert.equal(countTail(true), 0)

		local enragedTail = {
			id = 99,
			patternCode = "TailFlail",
			weight = 500,
			minRange = 40,
			maxRange = 60,
			telegraphSec = 0.5,
			hitStartSec = 0.5,
			hitEndSec = 0.8,
			recoveryEndSec = 1.2,
			damageMult = 1,
			targetThreatWeight = 1,
			targetDistWeight = 1,
			animClipName = "Boss_AshWyvern_TailSweep_01",
			requiredBrokenPart = "Tail",
			requiredUnbrokenPart = "",
		}
		local pool = { patterns[1], patterns[2], patterns[3], patterns[4], enragedTail }
		local before = BossCombatFSM.choosePattern(pool, 50, function()
			return 0
		end, { hpRatio = 1, brokenParts = {}, now = 0 })
		assert.truthy(before ~= nil)
		assert.truthy(before.patternCode ~= "TailFlail")
		local after = BossCombatFSM.choosePattern(pool, 50, function()
			return 0
		end, { hpRatio = 1, brokenParts = { Tail = true }, now = 0 })
		assert.equal(after.patternCode, "TailFlail")
	end)

	t.test("a Tail break pays every hunter in the arena without weakening the next lunge", function()
		local function enterSolo(): any
			local world = DungeonRuntimeDomain.createWorld(dungeon)
			local ok, entered = DungeonRuntimeDomain.enterFloor(world, dungeon, 1, 13, 100, 0)
			assert.truthy(ok)
			local zoneOk, zoned = DungeonRuntimeDomain.enterBossZone(entered, dungeon, 1, 0)
			assert.truthy(zoneOk)
			return zoned
		end

		local fight = enterSolo()
		fight.floors[1].session.bossEncounterActive = true
		fight.floors[1].session.barrierActive = true
		fight.floors[1].session.encounterParticipants[1] = true
		fight.floors[1].session.encounterParticipants[2] = true
		local broken = DungeonRuntimeDomain.applyBossHit(fight, dungeon, {
			userId = 1,
			damage = 10,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = stage13Boss.baseHp * 0.25,
			partId = "Tail",
		}, 1)
		assert.falsy(broken.bossKilled)
		assert.equal(broken.brokenPartId, "Tail")
		assert.deepEqual(broken.breakRecipientUserIds, { 1, 2 })
		assert.equal(broken.participantUserIds[1], nil)
		assert.equal(broken.nextWorld.floors[1].boss.phase, "KnockedDown")

		local function firstLunge(world: any): any
			local idle = DungeonRuntimeDomain.stepFloor(world, dungeon, 1, 2, 5.8, {}, function()
				return 0
			end)
			local _next, events = DungeonRuntimeDomain.stepFloor(idle, dungeon, 1, 4, 0.75, {
				{ userId = 1, distance = 30, alive = true },
			}, function()
				return 0
			end)
			for _, event in events do
				if event.kind == "BossHitStart" then
					return event
				end
			end
			error("missing BossHitStart")
		end

		local afterBreak = firstLunge(broken.nextWorld)
		local bite = patternByCode(patterns, "LungingBite")
		assert.equal(afterBreak.patternCode, "LungingBite")
		assert.near(afterBreak.damage, stage13Boss.baseDamage * bite.damageMult, 1e-6)
		assert.near(afterBreak.moveDist, bite.moveDist, 1e-6)
		assert.near(afterBreak.effectiveHitboxRange, bite.hitboxRange, 1e-6)

		local intact = firstLunge(enterSolo())
		assert.equal(intact.patternCode, "LungingBite")
		assert.near(intact.damage, stage13Boss.baseDamage * bite.damageMult, 1e-6)
		assert.near(intact.moveDist, bite.moveDist, 1e-6)
		assert.near(intact.effectiveHitboxRange, bite.hitboxRange, 1e-6)
	end)

	t.test("a 3-hit whirlwind lands one part per tick and spends gauge once", function()
		local attacker = { x = 0, y = 0, z = 0 }
		local facing = { x = 0, y = 0, z = 1 }
		local function candidates(): { BossHitboxRules.PartHitCandidate }
			return {
				{
					partId = "Head",
					partPos = { x = 0, y = 2, z = 2 },
					hitZone = "Weak",
					isBreakable = true,
					isBroken = false,
				},
				{
					partId = "Back",
					partPos = { x = 0, y = 2, z = 6 },
					hitZone = "Armored",
					isBreakable = true,
					isBroken = false,
				},
				{
					partId = "Tail",
					partPos = { x = 0, y = 2, z = 10 },
					hitZone = "Normal",
					isBreakable = true,
					isBroken = false,
				},
			}
		end
		local centers = {
			{ x = 0, y = 2, z = 2 },
			{ x = 0, y = 2, z = 6 },
			{ x = 0, y = 2, z = 10 },
		}
		local expected = { "Head", "Back", "Tail" }
		for index, center in centers do
			local picked = BossHitboxRules.selectBestPart(candidates(), attacker, facing, center)
			assert.equal(picked.partId, expected[index])
		end

		local move = combat.configsByType.DualBlades.moves.Skill2
		assert.equal(move.hitCount, 3)
		local ticks = BossHitboxRules.computeHitTickTimes(move.hitStartSec, move.hitEndSec, move.hitCount)
		assert.equal(#ticks, 3)
		assert.near(ticks[1], move.hitStartSec, 1e-9)
		assert.near(ticks[3], move.hitStartSec + (2 / 3) * (move.hitEndSec - move.hitStartSec), 1e-9)

		local stats = combat.weaponsByType.DualBlades
		local config = combat.configsByType.DualBlades
		local function swing(state: any, hitIndex: number?, serial: number?, now: number): any
			return CombatSessionDomain.validateAndResolveHit(state, combat, {
				weaponType = "DualBlades",
				moveSlot = "Skill2",
				attackerPos = { x = 0, z = 0 },
				targetPos = { x = 0, z = 4 },
				masteryPoints = 0,
				now = now,
				critRoll = 1,
				attackSerial = serial,
				hitIndex = hitIndex,
			})
		end
		local legacy = swing(CombatSessionDomain.createState("DualBlades"), nil, nil, 1)
		assert.truthy(legacy.accepted)
		assert.equal(legacy.knockdownDamage, move.knockdownDamage)
		local perTick = DamageRules.calculateHit({
			baseAttack = stats.baseDamage,
			motionValue = move.motionValue / move.hitCount,
			idlePowerMultiplier = 1,
			isCritical = false,
		})

		local state = CombatSessionDomain.createState("DualBlades")
		local damageSum = 0
		local knockdownSum = 0
		for index = 1, 3 do
			local result = swing(state, index, 10, 5 + (index - 1) * 0.2)
			assert.truthy(result.accepted, "tick " .. tostring(index))
			assert.equal(result.damage, perTick.damage)
			damageSum += result.damage
			knockdownSum += result.knockdownDamage
			state = result.nextState
		end
		assert.equal(damageSum, perTick.damage * 3)
		assert.near(knockdownSum, move.knockdownDamage, 1e-6)
		assert.equal(state.combatGauge, move.gaugeDelta * config.modifiers.gaugeGainMult)
		assert.equal(state.skill2CooldownEnd, 5 + move.cooldownSec)

		local duplicate = swing(state, 2, 10, 5.4)
		assert.equal(duplicate.reason, "DuplicateHitTick")
		assert.equal(duplicate.nextState.combatGauge, state.combatGauge)
		local invalid = swing(state, 4, 10, 5.4)
		assert.equal(invalid.reason, "InvalidHitTick")
		assert.equal(invalid.nextState.skill2CooldownEnd, state.skill2CooldownEnd)
	end)

	t.test("six BossDamageState modes keep Tail rewards, Reflect serials, and pending Stun", function()
		local idle = freshBoss()
		assert.equal(BossCombatFSM.resolveDamageState(idle), "Vulnerable")
		local vulnerable = bossHit(idle, 10, 0, 0, 0, "Tail")
		assert.equal(vulnerable.damageState, "Vulnerable")
		assert.truthy(vulnerable.grantHitRewards)

		local hyper = freshBoss()
		hyper.damageStateOverride = "HyperArmor"
		local hyperHit = BossCombatFSM.applyHit(hyper, {
			damage = 10,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			partId = "Tail",
		}, partConfigs)
		assert.equal(hyperHit.damageState, "HyperArmor")
		assert.near(hyperHit.appliedHpDamage, 14.5, 1e-9)
		assert.truthy(hyperHit.grantHitRewards)

		local hard = freshBoss()
		local swipe = patternByCode(patterns, "ClawSwipe")
		swipe.activeDamageState = "SuperArmorHard"
		local started = BossCombatFSM.startPattern(hard, swipe)
		local active = BossCombatFSM.step(started, swipe.hitStartSec)
		local held = BossCombatFSM.applyHit(active, {
			damage = 10,
			stunDamage = wyvern.stunThreshold,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, partConfigs)
		assert.equal(held.damageState, "SuperArmorHard")
		assert.falsy(held.triggeredStun)
		assert.equal(held.state.pendingStatusBreak, "Stun")
		assert.equal(held.state.phase, "Active")
		local recovery = BossCombatFSM.step(held.state, swipe.hitEndSec - swipe.hitStartSec)
		local released = BossCombatFSM.applyHit(recovery, {
			damage = 1,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, partConfigs)
		assert.truthy(released.triggeredStun)
		assert.equal(released.state.phase, "Stunned")

		local immune = freshBoss()
		immune.damageStateOverride = "Invulnerable"
		local blocked = bossHit(immune, 50, 20, 20, 1125, "Tail")
		assert.equal(blocked.appliedHpDamage, 0)
		assert.falsy(blocked.grantHitRewards)
		assert.equal(blocked.brokenPartId, nil)

		local reflecting = freshBoss()
		reflecting.damageStateOverride = "Reflect"
		reflecting.reflectStartedAt = 2
		local reflectHit = BossCombatFSM.applyHit(reflecting, {
			damage = 40,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			attackSerial = 7,
			attackStartedAt = 2.1,
		}, partConfigs)
		assert.equal(reflectHit.appliedHpDamage, 0)
		assert.falsy(reflectHit.grantHitRewards)
		assert.near(reflectHit.reflectedDamage, 14, 1e-9)
		local reflectAgain = BossCombatFSM.applyHit(reflectHit.state, {
			damage = 40,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			attackSerial = 7,
			attackStartedAt = 2.1,
		}, partConfigs)
		assert.equal(reflectAgain.reflectedDamage, 0)
		local preReflect = BossCombatFSM.applyHit(reflecting, {
			damage = 40,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			attackSerial = 9,
			attackStartedAt = 1.5,
		}, partConfigs)
		assert.equal(preReflect.reflectedDamage, 0)

		local groggy = freshBoss()
		groggy.damageStateOverride = "GroggyExpose"
		local groggyHit = bossHit(groggy, 10, 0, 0, 0, nil)
		assert.equal(groggyHit.damageState, "GroggyExpose")
		assert.near(groggyHit.appliedHpDamage, 15, 1e-9)

		local dying = BossCombatFSM.createInitial(20, wyvern.stunThreshold, wyvern.knockdownThreshold, partList)
		local killBreak = BossCombatFSM.applyHit(dying, {
			damage = 100,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = dying.parts.Tail.threshold,
			partId = "Tail",
		}, partConfigs)
		assert.truthy(killBreak.bossKilled)
		assert.equal(killBreak.brokenPartId, "Tail")
		assert.truthy(killBreak.bonusDrop ~= nil)
		assert.truthy(killBreak.grantHitRewards)
		local afterDead = bossHit(killBreak.state, 10, 0, 0, 0, nil)
		assert.falsy(afterDead.grantHitRewards)
	end)
end
