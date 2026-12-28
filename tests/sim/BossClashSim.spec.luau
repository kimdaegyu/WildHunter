--!strict
-- TASK-030 deterministic Boss Clash simulation: MHW precision tables, Greatsword Charge3 / Tackle,
-- Super-Armor vs AshWyvern LungingBite, Enrage tempo, Stun vs Knockdown, Tail part-break and pattern cooldowns.

local fs = require("@lune/fs")
local BossCombatFSM = require("../../src/ReplicatedStorage/Shared/Rules/BossCombatFSM")
local CombatActionFSM = require("../../src/ReplicatedStorage/Shared/Rules/CombatActionFSM")
local CombatCcRules = require("../../src/ReplicatedStorage/Shared/Rules/CombatCcRules")
local CombatSessionDomain = require("../../src/ServerScriptService/Server/Domain/CombatSessionDomain")
local CombatTableLoader = require("../../src/ReplicatedStorage/Shared/Config/CombatTableLoader")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonRuntimeDomain = require("../../src/ServerScriptService/Server/Domain/DungeonRuntimeDomain")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local FACING = { x = 0, z = 1 }

local MOVE_MHW_COLUMNS = {
	"ChargeLevel",
	"OverchargeSec",
	"OverchargeMult",
	"MoveStartSec",
	"MoveEndSec",
	"HitboxShape",
	"HitboxRange",
	"HitboxWidthDeg",
	"HitCount",
	"SuperArmorStartSec",
	"SuperArmorEndSec",
	"SuperArmorDmgMult",
	"HitstopSec",
	"CameraShakePreset",
	"ImpactType",
	"KnockbackDist",
	"LaunchHeight",
	"CancelToSlots",
}
local BOSS_MHW_COLUMNS = {
	"PatternCategory",
	"MoveDist",
	"MoveStartSec",
	"MoveEndSec",
	"TrackStopSec",
	"TelegraphShape",
	"HitboxRange",
	"HitboxWidth",
	"ImpactType",
	"KnockbackDist",
	"LaunchHeight",
	"DownDurationSec",
	"HitstopSec",
	"CameraShakePreset",
	"CooldownSec",
	"MinHpRatio",
	"MaxHpRatio",
	"EnrageWeightMult",
	"RequiredUnbrokenPart",
}
local MONSTER_MHW_COLUMNS = {
	"StunDurationSec",
	"KnockdownDurationSec",
	"EnrageHpRatio",
	"EnrageSpeedMult",
	"EnrageDamageMult",
	"HeadHitHeightStuds",
}

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function setOf(values: { string }): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, value in values do
		set[value] = true
	end
	return set
end

local function hasEvent(events: { string }, name: string): boolean
	for _, eventName in events do
		if eventName == name then
			return true
		end
	end
	return false
end

local function seededRng(seed: number): () -> number
	local state = seed
	return function(): number
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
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

	local weaponMoveRows = readRows("WeaponMoveDataSheet.txt")
	local combat = CombatTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		weapons = readRows("WeaponDataSheet.txt"),
		weaponMoves = weaponMoveRows,
	})
	local dungeon = DungeonTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	})
	local greatsword = combat.configsByType.Greatsword
	local wyvern = dungeon.monstersById[101]
	-- All live bosses (100..115) run Phase 2..5 multi-stage casts; preserve legacy 4-move FSM regression via fixture.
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
	local stage13Boss = dungeon.monstersById[113]
	local legacyDungeon = DungeonTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	})
	legacyDungeon.bossPatternsByMonsterId[113] = patterns
	local partConfigs: { [string]: any } = {}
	for _, part in dungeon.bossPartsByMonsterId[101] do
		partConfigs[part.breakPartId] = part
	end

	local function freshWyvern(): any
		return BossCombatFSM.createInitial(
			wyvern.baseHp,
			wyvern.stunThreshold,
			wyvern.knockdownThreshold,
			dungeon.bossPartsByMonsterId[101],
			{
				stunDurationSec = wyvern.stunDurationSec,
				knockdownDurationSec = wyvern.knockdownDurationSec,
				enrageHpRatio = wyvern.enrageHpRatio,
				enrageSpeedMult = wyvern.enrageSpeedMult,
				enrageDamageMult = wyvern.enrageDamageMult,
				headHitHeightStuds = wyvern.headHitHeightStuds,
			}
		)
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

	local function charging(): any
		local state = CombatActionFSM.createInitial(FACING, 0)
		return (CombatActionFSM.submitInput(state, greatsword, "ChargeStart", FACING))
	end

	t.test("MHW combat tables: 33 moves, 4 boss patterns, 4 monsters with every precision column", function()
		assert.equal(#weaponMoveRows, 33)
		local shapes = setOf({ "Arc", "Box", "Line", "Sphere" })
		local shakes = setOf({ "None", "Light", "Medium", "Heavy", "Ultra" })
		local impacts = setOf({ "Light", "Heavy", "Launch", "Knockdown" })
		local ids: { [string]: boolean } = {}
		for _, row in weaponMoveRows do
			assert.falsy(ids[row.Id], "duplicate move id " .. row.Id)
			ids[row.Id] = true
			for _, column in MOVE_MHW_COLUMNS do
				assert.truthy(row[column] ~= nil and row[column] ~= "", row.Id .. " " .. column)
			end
			assert.truthy(shapes[row.HitboxShape], row.Id .. " shape")
			assert.truthy(shakes[row.CameraShakePreset], row.Id .. " shake")
			assert.truthy(impacts[row.ImpactType], row.Id .. " impact")
			local moveStart = tonumber(row.MoveStartSec) :: number
			local moveEnd = tonumber(row.MoveEndSec) :: number
			assert.truthy(
				moveStart >= 0 and moveStart < moveEnd and moveEnd <= (tonumber(row.HitEndSec) :: number),
				row.Id
			)
		end

		for weaponType, config in combat.configsByType do
			local count = 0
			for _ in config.moves do
				count += 1
			end
			assert.equal(count, if weaponType == "Greatsword" then 9 else 8, weaponType)
		end
		assert.equal(greatsword.moves.Charge3.chargeSec, 2.05)
		assert.equal(greatsword.moves.Charge3.overchargeSec, 0.45)
		assert.equal(greatsword.moves.Charge3.overchargeMult, 0.8)
		assert.equal(greatsword.moves.Tackle, nil)
		assert.equal(greatsword.moves.Charge1.overchargeMult, 0.85)
		assert.equal(greatsword.moves.Normal1.hitstopSec, 0.06)
		assert.equal(combat.configsByType.DualBlades.moves.Normal1.hitstopSec, 0.03)
		assert.equal(greatsword.moves.Special.hitstopSec, 0.11)

		local patternRows = readRows("BossPatternDataSheet.txt")
		assert.equal(#patternRows, 82)
		for _, row in patternRows do
			for _, column in BOSS_MHW_COLUMNS do
				assert.truthy(row[column] ~= nil, row.PatternCode .. " " .. column)
			end
		end
		local lunge = patternByCode(patterns, "LungingBite")
		assert.equal(lunge.patternCategory, "Charge")
		assert.equal(lunge.moveDist, 28)
		assert.equal(lunge.impactType, "Launch")
		assert.equal(lunge.knockbackDist, 22)
		assert.equal(lunge.launchHeight, 10)
		assert.equal(lunge.cooldownSec, 6)
		assert.equal(patternByCode(patterns, "TailSweep").requiredUnbrokenPart, "Tail")
		assert.equal(patternByCode(patterns, "ClawSwipe").requiredUnbrokenPart, "")
		assert.equal(patternByCode(patterns, "ClawSwipe").cooldownSec, 0)
		assert.equal(patternByCode(patterns, "AshRoarSlam").maxHpRatio, 0.85)
		assert.equal(patternByCode(patterns, "AshRoarSlam").cameraShakePreset, "Ultra")

		local monsterRows = readRows("MonsterDataSheet.txt")
		assert.equal(#monsterRows, 78)
		for _, row in monsterRows do
			for _, column in MONSTER_MHW_COLUMNS do
				assert.truthy(row[column] ~= nil and row[column] ~= "", row.Id .. " " .. column)
			end
		end
		assert.equal(wyvern.stunDurationSec, 7.5)
		assert.equal(wyvern.knockdownDurationSec, 7)
		assert.equal(wyvern.enrageHpRatio, 0.4)
		assert.equal(wyvern.enrageSpeedMult, 1.15)
		assert.equal(wyvern.enrageDamageMult, 1.2)
		assert.equal(wyvern.headHitHeightStuds, 5)
		assert.equal(dungeon.monstersById[1].enrageHpRatio, 0)
		assert.equal(dungeon.monstersById[2].headHitHeightStuds, 2.8)
	end)

	t.test("Phase 2 and 3 bosses own their new casts and every boss floor keeps a non-empty pool", function()
		local expectedPhase2 = {
			[100] = { "P065", "P045", "P041", "P010", "P066_LeapSlam", "BasicAttack" },
			[101] = { "P065", "P001_RingDonut", "P001_Cross", "P066_LeapSlam", "BasicAttack" },
		}
		for monsterId, codes in expectedPhase2 do
			local found: { string } = {}
			for _, pattern in dungeon.bossPatternsByMonsterId[monsterId] do
				table.insert(found, pattern.patternCode)
				assert.equal(pattern.castDamageState, "HyperArmor", pattern.patternCode)
				assert.equal(pattern.activeDamageState, "HyperArmor", pattern.patternCode)
				assert.equal(pattern.recoveryDamageState, "Vulnerable", pattern.patternCode)
			end
			assert.deepEqual(found, codes)
		end
		local expectedPhase3And4 = {
			[102] = { "P065", "P002", "P015", "P066_LeapSlam", "BasicAttack" },
			[103] = { "P065", "P036", "P047", "P066_LeapSlam", "BasicAttack" },
			[104] = { "P065", "P023", "P030", "P066_LeapSlam", "BasicAttack" },
			[105] = { "P065", "P042", "P051", "P066_LeapSlam", "BasicAttack" },
			[106] = { "P065", "P056", "P048", "P066_LeapSlam", "BasicAttack" },
			[107] = { "P065", "P058", "P055", "P066_LeapSlam", "BasicAttack" },
			[108] = { "P065", "P046", "P059", "P066_LeapSlam", "BasicAttack" },
			[109] = { "P065", "P044", "P054", "P066_LeapSlam", "BasicAttack" },
			[110] = { "P065", "P062", "P038", "P066_LeapSlam", "BasicAttack" },
			[111] = { "P065", "P028", "P032", "P066_LeapSlam", "BasicAttack" },
			[112] = { "P065", "P034", "P008", "P014", "P066_LeapSlam", "BasicAttack" },
			[113] = { "P065", "P022", "P031", "P066_LeapSlam", "BasicAttack" },
			[114] = { "P065", "P006", "P025", "P066_LeapSlam", "BasicAttack" },
			[115] = { "P065", "P061", "P035", "P066_LeapSlam", "BasicAttack" },
		}
		for monsterId, codes in expectedPhase3And4 do
			local found: { string } = {}
			for _, pattern in dungeon.bossPatternsByMonsterId[monsterId] do
				table.insert(found, pattern.patternCode)
				assert.truthy(pattern.castDamageState ~= nil, pattern.patternCode)
			end
			assert.deepEqual(found, codes)
		end
		for _, floor in dungeon.floorsByNumber do
			local pool = dungeon.bossPatternsByMonsterId[floor.bossMonsterId]
			assert.truthy(pool ~= nil and #pool > 0, "floor " .. tostring(floor.floor))
		end
	end)

	t.test("Greatsword 3-stage charge flashes and Charge3 True Charged Slash", function()
		local state = charging()
		local flashes: { string } = {}
		for _, dt in { 0.64, 0.01, 0.7, 0.7 } do
			local result = CombatActionFSM.step(state, greatsword, dt)
			state = result.state
			for _, eventName in result.events do
				table.insert(flashes, eventName)
			end
		end
		assert.equal(table.concat(flashes, ","), "ChargeFlash:1,ChargeFlash:2,ChargeFlash:3")

		local released, events = CombatActionFSM.submitInput(state, greatsword, "ChargeRelease", FACING)
		assert.equal(released.activeMove, "Charge3")
		assert.falsy(released.lastReleaseOvercharged)
		assert.equal(released.lastChargeDamageMult, 1)
		assert.truthy(hasEvent(events, "MoveStarted:Charge3"))
		assert.falsy(hasEvent(events, "ChargeOvercharged"))

		local lunge = CombatActionFSM.step(released, greatsword, greatsword.moves.Charge3.recoveryEndSec)
		assert.near(lunge.displacement.z, 9.5, 1e-4)
		assert.equal(lunge.state.phase, "Idle")

		-- Releasing exactly on the Overcharge boundary is still clean.
		local boundary = CombatActionFSM.step(charging(), greatsword, 2.5).state
		local cleanEdge = CombatActionFSM.submitInput(boundary, greatsword, "ChargeRelease", FACING)
		assert.equal(cleanEdge.activeMove, "Charge3")
		assert.falsy(cleanEdge.lastReleaseOvercharged)

		-- Holding past 2.05 + 0.45 triggers the Overcharge penalty.
		local over = CombatActionFSM.step(charging(), greatsword, 2.6).state
		local penalized, overEvents = CombatActionFSM.submitInput(over, greatsword, "ChargeRelease", FACING)
		assert.equal(penalized.activeMove, "Charge3")
		assert.truthy(penalized.lastReleaseOvercharged)
		assert.equal(penalized.lastChargeDamageMult, 0.8)
		assert.truthy(hasEvent(overEvents, "ChargeOvercharged"))

		-- Lower tiers still resolve normally and are never overcharged.
		for _, case in { { 0.3, "Normal1" }, { 0.7, "Charge1" }, { 1.4, "Charge2" } } do
			local held = CombatActionFSM.step(charging(), greatsword, case[1] :: number).state
			local tier = CombatActionFSM.submitInput(held, greatsword, "ChargeRelease", FACING)
			assert.equal(tier.activeMove, case[2])
			assert.falsy(tier.lastReleaseOvercharged)
		end

		-- Overcharge multiplier flows through the authoritative hit pipeline.
		local function swing(mult: number?): any
			return CombatSessionDomain.validateAndResolveHit(CombatSessionDomain.createState("Greatsword"), combat, {
				weaponType = "Greatsword",
				moveSlot = "Charge3",
				attackerPos = { x = 0, z = 0 },
				targetPos = { x = 0, z = 6 },
				masteryPoints = 0,
				now = 1,
				critRoll = 1,
				chargeDamageMult = mult,
			})
		end
		local full = swing(nil)
		local weak = swing(penalized.lastChargeDamageMult)
		assert.truthy(full.accepted and weak.accepted)
		assert.truthy(full.damage > 0)
		assert.truthy(math.abs(weak.damage / full.damage - 0.8) < 0.01)
		assert.equal(full.impactType, "Launch")
		assert.equal(full.cameraShakePreset, "Ultra")
		assert.equal(full.hitstopSec, 0.11)
		assert.equal(full.knockbackDist, 12)
		assert.equal(full.launchHeight, 5)
		assert.equal(swing(0 / 0).damage, full.damage)
		assert.equal(swing(-2).damage, full.damage)
		assert.truthy(swing(50).damage < full.damage * 2.01)
	end)

	t.test("Greatsword Charge3 is hold-timed and LungingBite launches an unarmored hunter", function()
		local lunge = patternByCode(patterns, "LungingBite")
		local bossDamage = wyvern.baseDamage * lunge.damageMult
		assert.equal(bossDamage, 123.5)
		assert.equal(greatsword.moves.Tackle, nil)

		local chargingState =
			CombatActionFSM.submitInput(CombatActionFSM.createInitial(FACING, 0), greatsword, "ChargeStart", FACING)
		local held = CombatActionFSM.step(chargingState, greatsword, greatsword.moves.Charge3.chargeSec).state
		local slash, slashEvents = CombatActionFSM.submitInput(held, greatsword, "ChargeRelease", FACING)
		assert.equal(slash.activeMove, "Charge3")
		assert.truthy(hasEvent(slashEvents, "MoveStarted:Charge3"))
		assert.equal(slash.chargeStep, 0)

		local shortHold = CombatActionFSM.step(chargingState, greatsword, 0.7).state
		assert.equal(CombatActionFSM.submitInput(shortHold, greatsword, "ChargeRelease", FACING).activeMove, "Charge1")
		local midHold = CombatActionFSM.step(chargingState, greatsword, greatsword.moves.Charge2.chargeSec).state
		assert.equal(CombatActionFSM.submitInput(midHold, greatsword, "ChargeRelease", FACING).activeMove, "Charge2")

		local chargeHit =
			CombatSessionDomain.validateAndResolveHit(CombatSessionDomain.createState("Greatsword"), combat, {
				weaponType = "Greatsword",
				moveSlot = "Charge3",
				attackerPos = { x = 0, z = 0 },
				targetPos = { x = 0, z = 5 },
				masteryPoints = 0,
				now = 1,
				critRoll = 1,
			})
		assert.truthy(chargeHit.accepted)
		assert.equal(chargeHit.lifestealHeal, 0)

		local clash = CombatCcRules.resolveClash(CombatCcRules.createNone(), {
			playerDamage = chargeHit.damage,
			playerStunDamage = chargeHit.stunDamage,
			playerHasIFrame = false,
			playerHasSuperArmor = false,
			playerSuperArmorDmgMult = 1,
			bossRawDamage = bossDamage,
			bossImpactType = lunge.impactType,
			bossKnockbackDist = lunge.knockbackDist,
			bossLaunchHeight = lunge.launchHeight,
			bossDownDurationSec = lunge.downDurationSec,
			bossImpactDir = FACING,
		})
		assert.falsy(clash.playerHitLanded)
		assert.equal(clash.playerOutcome.state.phase, "Launched")
		assert.equal(clash.playerOutcome.appliedDamage, bossDamage)
	end)

	t.test("Boss Enrage at 40% HP scales tempo 1.15x and BossHitStart damage 1.2x", function()
		local boss = freshWyvern()
		assert.falsy(boss.isEnraged)
		local nearly = bossHit(boss, 2699, 0, 0, 0, nil)
		assert.falsy(nearly.triggeredEnrage)
		assert.falsy(nearly.state.isEnraged)

		local enrage = bossHit(nearly.state, 1, 0, 0, 0, nil)
		assert.equal(enrage.state.hp, 1800)
		assert.truthy(enrage.triggeredEnrage)
		assert.truthy(enrage.state.isEnraged)
		local again = bossHit(enrage.state, 10, 0, 0, 0, nil)
		assert.falsy(again.triggeredEnrage)
		assert.truthy(again.state.isEnraged)

		local claw = patternByCode(patterns, "ClawSwipe")
		local calm = BossCombatFSM.startPattern(boss, claw)
		local raging = BossCombatFSM.startPattern(enrage.state, claw)
		local calmStep, calmEvents = BossCombatFSM.step(calm, 0.90)
		assert.equal(calmStep.phase, "Telegraph")
		assert.falsy(hasEvent(calmEvents, "HitStart"))
		assert.truthy(hasEvent(calmEvents, "TrackStop"))
		assert.truthy(calmStep.facingLocked)
		local rageStep, rageEvents = BossCombatFSM.step(raging, 0.90)
		assert.equal(rageStep.phase, "Active")
		assert.truthy(hasEvent(rageEvents, "HitStart"))
		assert.near(rageStep.phaseElapsed, 0.90 * 1.15, 1e-9)

		-- Lunge distance follows the pattern clock (ClawSwipe: 4 studs over 0.42..0.70s).
		assert.near(BossCombatFSM.computePatternMoveDelta(claw, 0, 0.42), 0, 1e-9)
		assert.near(BossCombatFSM.computePatternMoveDelta(claw, 0.42, 0.56), 2, 1e-9)
		assert.near(BossCombatFSM.computePatternMoveDelta(claw, 0, 5), 4, 1e-9)
		local lunge = patternByCode(patterns, "LungingBite")
		assert.near(BossCombatFSM.computePatternMoveDelta(lunge, 0.6, 1.05), 28, 1e-9)
		assert.equal(BossCombatFSM.computePatternMoveDelta(lunge, 1, 0.5), 0)

		-- Full domain flow: the enraged world multiplies the BossHitStart damage by 1.2.
		local function firstHitStart(enraged: boolean): any
			local ok, entered = DungeonRuntimeDomain.enterFloor(
				DungeonRuntimeDomain.createWorld(legacyDungeon),
				legacyDungeon,
				1,
				13,
				100,
				0
			)
			assert.truthy(ok)
			local okZone, world = DungeonRuntimeDomain.enterBossZone(entered, legacyDungeon, 1, 0)
			assert.truthy(okZone)
			if enraged then
				local hit = DungeonRuntimeDomain.applyBossHit(world, legacyDungeon, {
					userId = 1,
					damage = stage13Boss.baseHp * 0.6,
					stunDamage = 0,
					knockdownDamage = 0,
					partBreakDamage = 0,
				}, 0)
				assert.truthy(hit.accepted)
				assert.truthy(hit.nextWorld.floors[1].boss.isEnraged)
				world = hit.nextWorld
			end
			local rng = seededRng(7)
			local now = 0
			for _ = 1, 400 do
				local events
				world, events = DungeonRuntimeDomain.stepFloor(
					world,
					legacyDungeon,
					1,
					now,
					0.05,
					{ { userId = 1, distance = 10 } },
					rng
				)
				now += 0.05
				for _, event in events do
					if event.kind == "BossHitStart" then
						return event
					end
				end
			end
			error("no BossHitStart observed")
		end
		for _, enraged in { false, true } do
			local event = firstHitStart(enraged)
			local pattern = patternByCode(patterns, event.patternCode)
			local expected = stage13Boss.baseDamage * pattern.damageMult * (if enraged then 1.2 else 1)
			assert.near(event.damage, expected, 1e-9, tostring(enraged))
			assert.equal(event.impactType, pattern.impactType)
			assert.equal(event.knockbackDist, pattern.knockbackDist)
			assert.equal(event.launchHeight, pattern.launchHeight)
			assert.equal(event.downDurationSec, pattern.downDurationSec)
			assert.equal(event.hitstopSec, pattern.hitstopSec)
			assert.equal(event.cameraShakePreset, pattern.cameraShakePreset)
			assert.equal(event.moveDist, pattern.moveDist)
		end
	end)

	t.test("AshWyvern Stunned lasts 7.5s while KnockedDown lasts 7.0s regardless of Enrage", function()
		local stunned = bossHit(freshWyvern(), 10, 250, 0, 0, nil)
		assert.truthy(stunned.triggeredStun)
		assert.equal(stunned.state.phase, "Stunned")
		assert.equal(stunned.state.statusDuration, 7.5)
		assert.equal(BossCombatFSM.step(stunned.state, 7.49).phase, "Stunned")
		assert.equal(BossCombatFSM.step(stunned.state, 7.5).phase, "Idle")

		local toppled = bossHit(freshWyvern(), 10, 0, 320, 0, nil)
		assert.truthy(toppled.triggeredKnockdown)
		assert.equal(toppled.state.phase, "KnockedDown")
		assert.equal(toppled.state.statusDuration, 7)
		assert.equal(BossCombatFSM.step(toppled.state, 6.99).phase, "KnockedDown")
		assert.equal(BossCombatFSM.step(toppled.state, 7).phase, "Idle")
		assert.truthy(stunned.state.statusDuration >= toppled.state.statusDuration)

		-- Enraged status windows keep their full length (1.15x would have ended both early).
		local enraged = bossHit(freshWyvern(), 2700, 0, 0, 0, nil).state
		assert.truthy(enraged.isEnraged)
		local enragedStun = bossHit(enraged, 1, 250, 0, 0, nil).state
		assert.equal(BossCombatFSM.step(enragedStun, 7.4).phase, "Stunned")
		assert.equal(BossCombatFSM.step(enragedStun, 7.5).phase, "Idle")
		local enragedDown = bossHit(enraged, 1, 0, 320, 0, nil).state
		assert.equal(BossCombatFSM.step(enragedDown, 6.9).phase, "KnockedDown")
		assert.equal(BossCombatFSM.step(enragedDown, 7).phase, "Idle")

		-- Legacy 4-arg createInitial keeps 3s / 3.5s.
		local legacy = BossCombatFSM.createInitial(1000, 100, 150, {})
		assert.equal(legacy.stunDurationSec, 3)
		assert.equal(legacy.knockdownDurationSec, 3.5)
		assert.equal(legacy.enrageHpRatio, 0)
		assert.equal(legacy.enrageSpeedMult, 1)
		assert.equal(legacy.enrageDamageMult, 1)
		assert.falsy(bossHit(legacy, 999, 0, 0, 0, nil).triggeredEnrage)
	end)

	t.test("breaking Tail removes TailSweep from the pattern pool without crashing", function()
		local boss = freshWyvern()
		assert.equal(boss.parts.Tail.threshold, 1125)
		local broken = bossHit(boss, 10, 0, 0, 1125, "Tail")
		assert.equal(broken.brokenPartId, "Tail")
		assert.truthy(broken.state.parts.Tail.broken)

		local function tallies(context: any, distance: number): { [number]: number }
			local counts: { [number]: number } = {}
			for i = 0, 399 do
				local rolled = BossCombatFSM.choosePattern(patterns, distance, function()
					return (i + 0.5) / 400
				end, context)
				assert.truthy(rolled ~= nil)
				counts[rolled.id] = (counts[rolled.id] or 0) + 1
			end
			return counts
		end

		local brokenParts = { Tail = true }
		local tailId = patternByCode(patterns, "TailSweep").id
		local roarId = patternByCode(patterns, "AshRoarSlam").id
		local clawId = patternByCode(patterns, "ClawSwipe").id
		local lungeId = patternByCode(patterns, "LungingBite").id
		local intact = tallies({ hpRatio = 1, brokenParts = {}, cooldownUntil = {}, now = 0 }, 13)
		assert.truthy((intact[tailId] or 0) > 0, "TailSweep rolls while intact")
		local legacy: { [number]: number } = {}
		for i = 0, 399 do
			local rolled = BossCombatFSM.choosePattern(patterns, 13, function()
				return (i + 0.5) / 400
			end)
			assert.truthy(rolled ~= nil)
			legacy[rolled.id] = (legacy[rolled.id] or 0) + 1
		end
		assert.deepEqual(legacy, tallies(nil, 13), "3-arg legacy call equals nil context")

		for _, distance in { 2, 13, 100 } do
			local counts = tallies({ hpRatio = 0.8, brokenParts = brokenParts, cooldownUntil = {}, now = 0 }, distance)
			assert.equal(counts[tailId], nil, "TailSweep skipped at distance " .. tostring(distance))
		end

		-- Every other pattern on cooldown: still never TailSweep, never nil.
		local locked = tallies({
			hpRatio = 1,
			brokenParts = brokenParts,
			cooldownUntil = { [clawId] = 99, [tailId] = 99, [lungeId] = 99, [roarId] = 99 },
			now = 0,
		}, 13)
		assert.equal(locked[tailId], nil)

		-- HP band: AshRoarSlam (MaxHpRatio 0.85) only unlocks once the boss is hurt.
		assert.equal(tallies({ hpRatio = 1, now = 0 }, 13)[roarId], nil)
		assert.truthy((tallies({ hpRatio = 0.8, now = 0 }, 13)[roarId] or 0) > 0)

		-- Enrage weight multipliers favor the heavy patterns.
		local calmRoar = tallies({ hpRatio = 0.8, isEnraged = false, now = 0 }, 13)[roarId] or 0
		local rageRoar = tallies({ hpRatio = 0.8, isEnraged = true, now = 0 }, 13)[roarId] or 0
		assert.truthy(rageRoar > calmRoar)
	end)

	t.test("per-pattern cooldowns create varied boss rhythm over a 120s encounter", function()
		local ok, entered = DungeonRuntimeDomain.enterFloor(
			DungeonRuntimeDomain.createWorld(legacyDungeon),
			legacyDungeon,
			1,
			13,
			100,
			0
		)
		assert.truthy(ok)
		local zoneOk, world = DungeonRuntimeDomain.enterBossZone(entered, legacyDungeon, 1, 0)
		assert.truthy(zoneOk)

		local tailId = patternByCode(patterns, "TailSweep").id
		local rng = seededRng(2026)
		local starts: { { code: string, at: number } } = {}
		local now = 0
		local hurt = false
		local cooldownRecorded = false
		for _ = 1, 2400 do
			if not hurt and now >= 30 then
				local hit = DungeonRuntimeDomain.applyBossHit(world, legacyDungeon, {
					userId = 1,
					damage = stage13Boss.baseHp * 0.3,
					stunDamage = 0,
					knockdownDamage = 0,
					partBreakDamage = 0,
				}, now)
				assert.truthy(hit.accepted)
				world = hit.nextWorld
				hurt = true
			end
			local events
			world, events = DungeonRuntimeDomain.stepFloor(
				world,
				legacyDungeon,
				1,
				now,
				0.05,
				{ { userId = 1, distance = 13 } },
				rng
			)
			for _, event in events do
				if event.kind == "PatternStarted" then
					table.insert(starts, { code = event.patternCode :: string, at = now })
					if event.patternCode == "TailSweep" and not cooldownRecorded then
						cooldownRecorded = true
						assert.near(world.floors[1].patternCooldownUntil[tailId], now + 4, 1e-9)
					end
				end
			end
			now += 0.05
		end

		local cooldowns: { [string]: number } = {}
		for _, pattern in patterns do
			cooldowns[pattern.patternCode] = pattern.cooldownSec
		end
		local lastStart: { [string]: number } = {}
		local seen: { [string]: number } = {}
		for _, start in starts do
			local previous = lastStart[start.code]
			if previous ~= nil then
				assert.truthy(
					start.at - previous >= cooldowns[start.code] - 1e-6,
					start.code .. " respected its cooldown"
				)
			end
			lastStart[start.code] = start.at
			seen[start.code] = (seen[start.code] or 0) + 1
			if start.code == "AshRoarSlam" then
				assert.truthy(start.at >= 30, "AshRoarSlam stays locked until HP <= 85%")
			end
		end
		assert.truthy(cooldownRecorded)
		assert.truthy((seen.TailSweep or 0) > 0 and (seen.LungingBite or 0) > 0 and (seen.ClawSwipe or 0) > 0)
		assert.truthy((seen.AshRoarSlam or 0) > 0)
		assert.truthy((seen.ClawSwipe or 0) < #starts, "no single-pattern spam")

		-- A wipe resets the encounter boss and clears every pattern cooldown.
		assert.truthy(next(world.floors[1].patternCooldownUntil) ~= nil)
		local afterWipe = DungeonRuntimeDomain.onPlayerDeath(world, legacyDungeon, 1, now)
		assert.equal(next(afterWipe.floors[1].patternCooldownUntil), nil)
		assert.equal(afterWipe.floors[1].boss.hp, afterWipe.floors[1].boss.maxHp)
	end)
end
