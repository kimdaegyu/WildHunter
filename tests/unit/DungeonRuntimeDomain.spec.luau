--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local BossCutsceneRules = require("../../src/ReplicatedStorage/Shared/Rules/BossCutsceneRules")
local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossSignatureBudgetRules = require("../../src/ReplicatedStorage/Shared/Rules/BossSignatureBudgetRules")
local DungeonRuntimeDomain = require("../../src/ServerScriptService/Server/Domain/DungeonRuntimeDomain")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadData()
	return DungeonTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	})
end

local function clone(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[clone(key)] = clone(child)
	end
	return copy
end

local function flagCount(flags): number
	local total = 0
	for _, present in flags do
		if present then
			total += 1
		end
	end
	return total
end

local function zeroRng(): number
	return 0
end

return function(t: any)
	local assert = t.assert
	local data = loadData()
	-- The sheet's B1 row is Solo. These cases exercise a shared room, so the fixture promotes that row.
	data.floorsByNumber[1].entryMode = "Party"
	data.floorList[1].entryMode = "Party"
	-- These cases pin the single-hit FSM clock, so B1F uses the legacy 4-move fixture instead of Phase 2..5 casts.
	data.bossPatternsByMonsterId[101] = DungeonTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = {
			{
				Id = "53",
				MonsterId = "101",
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
				MonsterId = "101",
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
				MonsterId = "101",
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
				MonsterId = "101",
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
	}).bossPatternsByMonsterId[101]

	local function findEvent(events: { any }, kind: string): any
		for _, event in events do
			if event.kind == kind then
				return event
			end
		end
		return nil
	end

	local function mustWorld(ok: boolean, value: any): any
		if not ok or type(value) ~= "table" then
			error("expected world, got " .. tostring(value), 2)
		end
		return value
	end

	local function enter(world, userId: number, floorNumber: number, hunterLevel: number, now: number)
		return DungeonRuntimeDomain.enterFloor(world, data, userId, floorNumber, hunterLevel, now)
	end

	local function hit(
		world,
		userId: number,
		now: number,
		damage: number,
		stun: number,
		knockdown: number,
		partBreak: number,
		partId: string?
	)
		return DungeonRuntimeDomain.applyBossHit(world, data, {
			userId = userId,
			damage = damage,
			stunDamage = stun,
			knockdownDamage = knockdown,
			partBreakDamage = partBreak,
			partId = partId,
		}, now)
	end

	local function beginSolo(now: number?)
		local stamp = if now ~= nil then now else 0
		local entered = mustWorld(enter(DungeonRuntimeDomain.createWorld(data), 1, 1, 1, stamp))
		return mustWorld(DungeonRuntimeDomain.enterBossZone(entered, data, 1, stamp))
	end

	local function assertUntouched(world, before)
		assert.deepEqual(world, before)
	end

	t.test("builds a floor instance from the first mob and the boss base HP", function()
		local world = DungeonRuntimeDomain.createWorld(data)
		assert.equal(next(world.floors), nil)
		assert.equal(next(world.playerFloor), nil)
		assert.equal(next(world.memberOwner), nil)

		local entered = mustWorld(enter(world, 1, 1, 1, 0))
		local floorState = entered.floors[1]
		assert.equal(floorState.floor, 1)
		assert.equal(floorState.ownerUserId, 1)
		assert.equal(floorState.originY, -500)
		assert.equal(floorState.entryMode, "Party")
		assert.equal(floorState.boss.phase, "Idle")
		assert.equal(floorState.boss.hp, 4500)
		assert.equal(floorState.boss.maxHp, 4500)
		assert.equal(floorState.session.bossScaling.baseMaxHp, 4500)
		assert.equal(floorState.bossRespawnAt, nil)
		assert.equal(floorState.bossCleared, false)
		assert.equal(floorState.clearReturnAt, nil)
		assert.equal(floorState.bossResetSeq, 0)
		assert.equal(floorState.boss.parts.Tail.threshold, 765)
		assert.falsy(floorState.boss.parts.Tail.broken)
		assert.equal(floorState.session.fieldMobScaling.baseMaxHp, 113)

		local third = mustWorld(enter(DungeonRuntimeDomain.createWorld(data), 3, 3, 14, 0))
		assert.equal(third.floors[3].session.fieldMobScaling.baseMaxHp, 800)
		assert.equal(third.floors[3].floor, 3)

		local bareFloor = {
			floor = 1,
			nameKey = "Dungeon.Floor1.Name",
			unlockHunterLv = 1,
			originY = 0,
			entryMode = "Party",
			bossArenaDiameter = 200,
			portalToBossDist = 180,
			maxPlayers = 4,
			mobPool = {},
			mobRespawnSec = 5,
			bossMonsterId = 101,
			bossRespawnSec = 30,
			hpMults = { [1] = 1, [2] = 1.7, [3] = 2.4, [4] = 3.2 },
		}
		local bareData = {
			scaleDownDelaySec = 10,
			dungeonSizeStuds = 500,
			floorsByNumber = { [1] = bareFloor },
			floorList = { bareFloor },
			monstersById = data.monstersById,
			bossPartsByMonsterId = data.bossPartsByMonsterId,
			bossPatternsByMonsterId = data.bossPatternsByMonsterId,
			mobWeaponsById = {},
			useTempCombatPrefabs = false,
			tempSwarmTestCount = 0,
		}
		local bareWorld = DungeonRuntimeDomain.createWorld(bareData)
		local bare = mustWorld(DungeonRuntimeDomain.enterFloor(bareWorld, bareData, 1, 1, 1, 0))
		assert.equal(bare.floors[1].session.fieldMobScaling.maxHp, 100)
		assert.equal(bare.floors[1].boss.maxHp, 4500)
	end)

	t.test("rejects locked floors, full rooms, unknown floors, and double entry", function()
		local empty = DungeonRuntimeDomain.createWorld(data)
		local before = clone(empty)
		local lowOk, lowReason = DungeonRuntimeDomain.enterFloor(empty, data, 1, 5, 99, 0, nil, 0)
		assert.falsy(lowOk)
		assert.equal(lowReason, "FloorLocked")
		local invalidOk, invalidReason = enter(empty, 1, 16, 99, 0)
		assert.falsy(invalidOk)
		assert.equal(invalidReason, "InvalidFloor")
		assert.equal(select(2, enter(empty, 1, 0, 99, 0)), "InvalidFloor")
		assertUntouched(empty, before)

		local allowed = mustWorld(DungeonRuntimeDomain.enterFloor(empty, data, 1, 5, 1, 0, nil, 4))
		assert.equal(allowed.playerFloor[1], 5)
		assert.equal(allowed.floors[1].floor, 5)
		assert.equal(flagCount(allowed.floors[1].session.dungeonPlayers), 1)
		assertUntouched(empty, before)

		local again = mustWorld(enter(allowed, 1, 5, 1, 10))
		assert.equal(again.playerFloor[1], 5)
		assert.equal(flagCount(again.floors[1].session.dungeonPlayers), 1)
		local busyOk, busyReason = enter(allowed, 1, 2, 99, 0)
		assert.falsy(busyOk)
		assert.equal(busyReason, "AlreadyInDungeon")
		assert.equal(allowed.playerFloor[1], 5)

		local left = DungeonRuntimeDomain.leaveFloor(allowed, data, 1, 0)
		assert.equal(left.playerFloor[1], nil)
		assert.equal(left.floors[1], nil)
		local moved = mustWorld(enter(left, 1, 2, 8, 1))
		assert.equal(moved.playerFloor[1], 2)

		local world = DungeonRuntimeDomain.createWorld(data)
		for userId = 1, 4 do
			world = mustWorld(enter(world, userId, 1, 1, 0))
		end
		assert.equal(flagCount(world.floors[1].session.dungeonPlayers), 4)
		local fullBefore = clone(world)
		local fullOk, fullReason = enter(world, 5, 1, 1, 0)
		assert.falsy(fullOk)
		assert.equal(fullReason, "DungeonFull")
		assert.equal(world.playerFloor[5], nil)
		assertUntouched(world, fullBefore)
	end)

	t.test("keeps the arena open on entry and seals it only when the boss aggros", function()
		local entered = mustWorld(enter(DungeonRuntimeDomain.createWorld(data), 1, 1, 1, 0))
		local zoned = mustWorld(DungeonRuntimeDomain.enterBossZone(entered, data, 1, 0))
		assert.truthy(zoned.floors[1].session.bossZonePlayers[1])
		assert.falsy(zoned.floors[1].session.barrierActive)
		assert.falsy(zoned.floors[1].session.bossEncounterActive)
		assert.equal(next(zoned.floors[1].session.encounterParticipants), nil)
		assert.equal(zoned.floors[1].boss.phase, "Idle")
		assert.equal(zoned.floors[1].boss.hp, 4500)

		local withSecond = mustWorld(enter(zoned, 2, 1, 1, 0))
		local secondZoned = mustWorld(DungeonRuntimeDomain.enterBossZone(withSecond, data, 2, 0))
		assert.falsy(secondZoned.floors[1].session.barrierActive)
		assert.truthy(secondZoned.floors[1].session.bossZonePlayers[2])
		local leftOk, left = DungeonRuntimeDomain.leaveBossZone(secondZoned, data, 2, 0)
		assert.truthy(leftOk)
		assert.falsy(left.floors[1].session.bossZonePlayers[2])
		assert.truthy(left.floors[1].session.bossZonePlayers[1])
		assert.falsy(left.floors[1].session.barrierActive)

		local outsideOk, outsideReason = DungeonRuntimeDomain.enterBossZone(entered, data, 9, 0)
		assert.falsy(outsideOk)
		assert.equal(outsideReason, "NotInDungeon")

		local decoy, decoyEvents = DungeonRuntimeDomain.stepFloor(left, data, 1, 1, 0, {
			{ userId = 99, distance = 10, alive = true },
		}, zeroRng)
		assert.equal(#decoyEvents, 0)
		assert.falsy(decoy.floors[1].session.bossEncounterActive)

		local far, farEvents = DungeonRuntimeDomain.stepFloor(decoy, data, 1, 2, 0, {
			{ userId = 1, distance = 60, alive = true },
		}, zeroRng)
		assert.equal(#farEvents, 0)
		assert.falsy(far.floors[1].session.barrierActive)
		assert.falsy(far.floors[1].session.bossEncounterActive)

		local nearAt = BossCutsceneRules.INTRO_FREEZE_SEC
		local near, nearEvents = DungeonRuntimeDomain.stepFloor(far, data, 1, nearAt, 0, {
			{ userId = 1, distance = 14, alive = true },
		}, zeroRng)
		assert.truthy(findEvent(nearEvents, "PatternStarted") ~= nil)
		assert.truthy(near.floors[1].session.barrierActive)
		assert.truthy(near.floors[1].session.bossEncounterActive)
		assert.truthy(near.floors[1].session.encounterParticipants[1])
		assert.falsy(near.floors[1].session.encounterParticipants[2])

		local blockedOk, blockedReason = DungeonRuntimeDomain.enterBossZone(near, data, 2, nearAt)
		assert.falsy(blockedOk)
		assert.equal(blockedReason, "BarrierLocked")
		local stayOk, stayReason = DungeonRuntimeDomain.leaveBossZone(near, data, 1, nearAt)
		assert.falsy(stayOk)
		assert.equal(stayReason, "BarrierLocked")
		assert.truthy(near.floors[1].session.bossZonePlayers[1])
	end)

	t.test("seals the arena on a first strike inside the zone and rejects outside hits", function()
		local entered = mustWorld(enter(DungeonRuntimeDomain.createWorld(data), 1, 1, 1, 0))
		local zoned = mustWorld(DungeonRuntimeDomain.enterBossZone(entered, data, 1, 0))
		local withSecond = mustWorld(enter(zoned, 2, 1, 1, 0))
		local outsideHit = hit(withSecond, 2, 1, 80, 0, 0, 0, nil)
		assert.falsy(outsideHit.accepted)
		assert.equal(outsideHit.reason, "NotBossParticipant")
		assert.equal(outsideHit.appliedHpDamage, 0)
		assert.equal(withSecond.floors[1].boss.hp, 4500)
		assert.falsy(withSecond.floors[1].session.barrierActive)

		local landed = hit(withSecond, 1, 1, 80, 0, 0, 0, nil)
		assert.truthy(landed.accepted)
		assert.truthy(landed.appliedHpDamage > 0)
		assert.truthy(landed.nextWorld.floors[1].session.barrierActive)
		assert.truthy(landed.nextWorld.floors[1].session.bossEncounterActive)
		assert.truthy(landed.nextWorld.floors[1].session.encounterParticipants[1])
		assert.equal(landed.nextWorld.floors[1].boss.hp, 4500 - landed.appliedHpDamage)
	end)

	t.test("scales boss HP up immediately and down 10 seconds after a death or leave", function()
		local fight = beginSolo(0)
		fight.floors[1].boss.hp = 2250
		fight.floors[1].session.bossScaling.currentHp = 2250

		local joined = mustWorld(enter(fight, 2, 1, 1, 1000))
		joined = mustWorld(enter(joined, 3, 1, 1, 1000))
		local beforeScale = clone(joined)
		local scaled = mustWorld(DungeonRuntimeDomain.enterBossZone(joined, data, 2, 1000))
		assertUntouched(joined, beforeScale)
		local boss = scaled.floors[1].boss
		local scaling = scaled.floors[1].session.bossScaling
		assert.near(boss.maxHp, 4500 * 1.7)
		assert.near(boss.hp, 4500 * 1.7 * 0.5)
		assert.near(scaling.maxHp, boss.maxHp)
		assert.near(scaling.currentHp, boss.hp)
		assert.equal(scaling.effectivePlayerCount, 2)
		assert.equal(scaling.pendingScaleDown, nil)
		assert.falsy(scaled.floors[1].session.barrierActive)
		assert.falsy(scaled.floors[1].session.bossEncounterActive)

		local sealed, sealedEvents = DungeonRuntimeDomain.stepFloor(scaled, data, 1, 1000, 0, {
			{ userId = 1, distance = 14, alive = true },
			{ userId = 2, distance = 14, alive = true },
		}, zeroRng)
		assert.truthy(findEvent(sealedEvents, "PatternStarted") ~= nil)
		assert.truthy(sealed.floors[1].session.barrierActive)
		assert.truthy(sealed.floors[1].session.encounterParticipants[1])
		assert.truthy(sealed.floors[1].session.encounterParticipants[2])
		assert.near(sealed.floors[1].boss.hp, 4500 * 1.7 * 0.5)

		local lockedOk, lockedReason = DungeonRuntimeDomain.enterBossZone(sealed, data, 3, 1000)
		assert.falsy(lockedOk)
		assert.equal(lockedReason, "BarrierLocked")
		local stayOk, stayReason = DungeonRuntimeDomain.leaveBossZone(sealed, data, 2, 1000)
		assert.falsy(stayOk)
		assert.equal(stayReason, "BarrierLocked")

		local dead, destination = DungeonRuntimeDomain.onPlayerDeath(sealed, data, 2, 1000)
		assert.equal(destination, "BossEntrance")
		assert.equal(dead.playerFloor[2], 1)
		assert.truthy(dead.floors[1].session.dungeonPlayers[2])
		assert.falsy(dead.floors[1].session.bossZonePlayers[2])
		assert.falsy(dead.floors[1].session.encounterParticipants[2])
		assert.truthy(dead.floors[1].session.barrierActive)
		assert.truthy(dead.floors[1].session.bossZonePlayers[1])
		local pending = dead.floors[1].session.bossScaling.pendingScaleDown
		assert.truthy(pending ~= nil)
		assert.equal(pending.targetCount, 1)
		assert.equal(pending.applyAt, 1010)
		assert.near(dead.floors[1].boss.maxHp, 4500 * 1.7)
		assert.near(dead.floors[1].boss.hp, 4500 * 1.7 * 0.5)

		local early = DungeonRuntimeDomain.stepFloor(dead, data, 1, 1009.9, 0, {}, zeroRng)
		assert.near(early.floors[1].boss.maxHp, 4500 * 1.7)
		assert.near(early.floors[1].boss.hp, 4500 * 1.7 * 0.5)
		assert.equal(early.floors[1].session.bossScaling.effectivePlayerCount, 2)
		local late = DungeonRuntimeDomain.stepFloor(dead, data, 1, 1010, 0, {}, zeroRng)
		assert.near(late.floors[1].boss.maxHp, 4500)
		assert.near(late.floors[1].boss.hp, 2250)
		assert.equal(late.floors[1].session.bossScaling.pendingScaleDown, nil)
		assert.equal(late.floors[1].session.bossScaling.effectivePlayerCount, 1)
		assert.near(dead.floors[1].boss.maxHp, 4500 * 1.7)

		local left = DungeonRuntimeDomain.leaveFloor(sealed, data, 2, 1000)
		assert.equal(left.playerFloor[2], nil)
		assert.falsy(left.floors[1].session.dungeonPlayers[2])
		assert.equal(left.floors[1].threatByUserId[2], nil)
		assert.equal(left.floors[1].session.bossScaling.pendingScaleDown.applyAt, 1010)
		assert.near(left.floors[1].boss.hp, 4500 * 1.7 * 0.5)
		local leftEarly = DungeonRuntimeDomain.stepFloor(left, data, 1, 1009.9, 0, {}, zeroRng)
		assert.near(leftEarly.floors[1].boss.maxHp, 4500 * 1.7)
		local leftLate = DungeonRuntimeDomain.stepFloor(left, data, 1, 1010, 0, {}, zeroRng)
		assert.near(leftLate.floors[1].boss.maxHp, 4500)
		assert.near(leftLate.floors[1].boss.hp, 2250)
	end)

	t.test("applies all four damage channels, then clears the boss without respawning", function()
		local fight = beginSolo(0)
		local before = clone(fight)
		local broken = hit(fight, 1, 1, 80, 250, 0, 1125, "Tail")
		assert.truthy(broken.accepted)
		assert.equal(broken.reason, nil)
		assert.near(broken.appliedHpDamage, 116, 1e-9)
		assert.truthy(broken.triggeredStun)
		assert.falsy(broken.triggeredKnockdown)
		assert.equal(broken.brokenPartId, "Tail")
		assert.deepEqual(broken.breakRecipientUserIds, { 1 })
		assert.equal(broken.bonusDrop.itemId, 102)
		assert.equal(broken.bonusDrop.count, 2)
		assert.falsy(broken.bossKilled)
		assert.equal(broken.nextWorld.floors[1].boss.phase, "Stunned")
		assert.near(broken.nextWorld.floors[1].boss.hp, 4384, 1e-9)
		assert.near(broken.nextWorld.floors[1].session.bossScaling.currentHp, 4384, 1e-9)
		-- BossAggroRules: 116 * 0.90 (Tail) = 104.4 + 15% top-threat stun/break bonus = 120.06.
		assert.near(broken.nextWorld.floors[1].threatByUserId[1], 120.06, 1e-6)
		assert.truthy(broken.nextWorld.floors[1].boss.parts.Tail.broken)
		assertUntouched(fight, before)

		local toppled = hit(broken.nextWorld, 1, 2, 0, 0, 320, 0, nil)
		assert.truthy(toppled.triggeredKnockdown)
		assert.falsy(toppled.triggeredStun)
		assert.equal(toppled.nextWorld.floors[1].boss.phase, "KnockedDown")
		assert.near(toppled.nextWorld.floors[1].threatByUserId[1], 120.06, 1e-6)
		assert.equal(toppled.participantUserIds[1], nil)
		assert.equal(toppled.hunterExpReward, 0)

		local repeatBreak = hit(toppled.nextWorld, 1, 3, 10, 0, 0, 500, "Tail")
		assert.equal(repeatBreak.brokenPartId, nil)
		assert.equal(repeatBreak.bonusDrop, nil)
		assert.equal(repeatBreak.appliedHpDamage, 11)

		local armed = repeatBreak.nextWorld
		armed.floors[1].session.encounterParticipants[2] = true
		local killed = hit(armed, 1, 12, 10000, 250, 320, 0, nil)
		assert.truthy(killed.bossKilled)
		assert.falsy(killed.triggeredStun)
		assert.falsy(killed.triggeredKnockdown)
		assert.equal(killed.appliedHpDamage, 10000)
		assert.equal(killed.hunterExpReward, 450)
		assert.deepEqual(killed.participantUserIds, { 1, 2 })
		assert.equal(killed.nextWorld.floors[1].boss.phase, "Dead")
		assert.equal(killed.nextWorld.floors[1].boss.hp, 0)
		assert.equal(killed.nextWorld.floors[1].bossCleared, true)
		assert.equal(killed.nextWorld.floors[1].bossRespawnAt, nil)
		assert.equal(killed.nextWorld.floors[1].clearReturnAt, 22)
		assert.falsy(killed.nextWorld.floors[1].session.barrierActive)
		assert.falsy(killed.nextWorld.floors[1].session.bossEncounterActive)
		assert.equal(next(killed.nextWorld.floors[1].session.encounterParticipants), nil)
		assert.truthy(killed.nextWorld.floors[1].session.dungeonPlayers[1])
		assert.truthy(killed.nextWorld.floors[1].session.bossZonePlayers[1])
		assert.equal(killed.nextWorld.playerFloor[1], 1)
		-- 120.06 + 11*0.90 (repeat tail hit) + 10000*1.00 (body kill) = 10129.96
		assert.near(killed.nextWorld.floors[1].threatByUserId[1], 10129.96, 1e-6)

		local deadHit = hit(killed.nextWorld, 1, 13, 10, 0, 0, 0, nil)
		assert.falsy(deadHit.accepted)
		assert.equal(deadHit.reason, "BossDead")
		assert.equal(deadHit.appliedHpDamage, 0)
		local joinOk, joinReason = DungeonRuntimeDomain.joinInstance(killed.nextWorld, data, 4, 1, 1, 13)
		assert.falsy(joinOk)
		assert.equal(joinReason, "BossAlreadyCleared")
		local created = mustWorld(enter(killed.nextWorld, 4, 1, 1, 13))
		assert.equal(created.memberOwner[4], 4)
		assert.falsy(created.floors[1].session.dungeonPlayers[4])
		assert.equal(created.floors[1].boss.phase, "Dead")
		assert.equal(created.floors[4].boss.phase, "Idle")
		local missing = hit(fight, 99, 0, 10, 0, 0, 0, nil)
		assert.equal(missing.reason, "NotInDungeon")
		local bystander = mustWorld(enter(fight, 8, 1, 1, 0))
		local sidelined = hit(bystander, 8, 0, 10, 0, 0, 0, nil)
		assert.equal(sidelined.reason, "NotBossParticipant")

		local earlyWorld, earlyEvents = DungeonRuntimeDomain.stepFloor(killed.nextWorld, data, 1, 21.99, 0, {
			{ userId = 1, distance = 0, alive = true },
		}, zeroRng)
		assert.equal(#earlyEvents, 0)
		assert.equal(earlyWorld.floors[1].boss.phase, "Dead")
		assert.equal(earlyWorld.floors[1].boss.hp, 0)
		assert.equal(earlyWorld.floors[1].clearReturnAt, 22)
		assert.equal(earlyWorld.floors[1].bossRespawnAt, nil)

		local lateWorld, lateEvents = DungeonRuntimeDomain.stepFloor(killed.nextWorld, data, 1, 22, 0.5, {
			{ userId = 1, distance = 0, alive = true },
		}, zeroRng)
		assert.equal(#lateEvents, 1)
		assert.equal(lateEvents[1].kind, "ClearReturnExpired")
		assert.equal(lateEvents[1].floor, 1)
		assert.equal(lateWorld.floors[1].boss.phase, "Dead")
		assert.equal(lateWorld.floors[1].boss.hp, 0)
		assert.equal(lateWorld.floors[1].clearReturnAt, nil)
		assert.equal(lateWorld.floors[1].bossRespawnAt, nil)
		assert.truthy(lateWorld.floors[1].boss.parts.Tail.broken)

		local again, againEvents = DungeonRuntimeDomain.stepFloor(lateWorld, data, 1, 42, 30, {}, zeroRng)
		assert.equal(#againEvents, 0)
		assert.equal(again.floors[1].boss.phase, "Dead")
		assert.equal(again.floors[1].boss.hp, 0)
	end)

	t.test("resets the boss when the last hunter dies in the zone or leaves the floor", function()
		local fight = beginSolo(0)
		local cracked = hit(fight, 1, 1, 100, 0, 0, 1125, "Tail")
		assert.near(cracked.nextWorld.floors[1].boss.hp, 4355, 1e-9)
		assert.truthy(cracked.nextWorld.floors[1].boss.parts.Tail.broken)
		local dead, destination = DungeonRuntimeDomain.onPlayerDeath(cracked.nextWorld, data, 1, 2)
		assert.equal(destination, "BossEntrance")
		assert.falsy(dead.floors[1].session.barrierActive)
		assert.falsy(dead.floors[1].session.bossEncounterActive)
		assert.equal(dead.floors[1].boss.phase, "Idle")
		assert.equal(dead.floors[1].boss.hp, 4500)
		assert.equal(dead.floors[1].boss.maxHp, 4500)
		assert.falsy(dead.floors[1].boss.parts.Tail.broken)
		assert.equal(dead.floors[1].boss.parts.Tail.accumulated, 0)
		assert.equal(dead.floors[1].threatByUserId[1], nil)
		assert.equal(dead.floors[1].bossTargetUserId, nil)
		assert.equal(dead.floors[1].bossRespawnAt, nil)
		assert.equal(dead.floors[1].bossResetSeq, 1)
		assert.equal(dead.floors[1].session.bossScaling.effectivePlayerCount, 1)
		assert.equal(dead.floors[1].session.bossScaling.pendingScaleDown, nil)
		assert.equal(dead.floors[1].session.bossScaling.maxHp, 4500)
		assert.equal(dead.floors[1].session.bossScaling.currentHp, 4500)
		assert.equal(next(dead.floors[1].patternCooldownUntil), nil)
		assert.equal(dead.playerFloor[1], 1)
		assert.truthy(dead.floors[1].session.dungeonPlayers[1])
		assert.falsy(dead.floors[1].session.bossZonePlayers[1])

		local field, fieldDestination = DungeonRuntimeDomain.onPlayerDeath(dead, data, 1, 3)
		assert.equal(fieldDestination, "DungeonEntrance")
		assert.truthy(field.floors[1].session.dungeonPlayers[1])
		assert.equal(field.floors[1].boss.phase, "Idle")

		local absent, absentDestination = DungeonRuntimeDomain.onPlayerDeath(field, data, 44, 3)
		assert.equal(absentDestination, nil)
		assert.equal(absent.playerFloor[44], nil)

		local left = DungeonRuntimeDomain.leaveFloor(cracked.nextWorld, data, 1, 4)
		assert.equal(left.playerFloor[1], nil)
		assert.equal(left.memberOwner[1], nil)
		assert.equal(left.floors[1], nil)

		local partnered = mustWorld(enter(cracked.nextWorld, 2, 1, 1, 4))
		local departed = DungeonRuntimeDomain.leaveFloor(partnered, data, 1, 5)
		assert.equal(departed.playerFloor[1], nil)
		assert.equal(departed.playerFloor[2], 1)
		assert.equal(departed.floors[1].bossResetSeq, 1)
		assert.equal(departed.floors[1].boss.phase, "Idle")
		assert.equal(departed.floors[1].boss.hp, 4500)
		assert.equal(departed.floors[1].boss.maxHp, 4500)
		assert.falsy(departed.floors[1].boss.parts.Tail.broken)
		assert.falsy(departed.floors[1].session.barrierActive)
		assert.equal(departed.floors[1].session.bossScaling.pendingScaleDown, nil)
		assert.equal(departed.floors[1].threatByUserId[1], nil)
	end)

	t.test("picks a target and pattern, then fires hit markers on the pattern clock", function()
		local fight = beginSolo(0)
		fight.floors[1].bossIntroFreezeUntil = nil
		fight.floors[1].threatByUserId[2] = 500
		local picked, pickedEvents = DungeonRuntimeDomain.stepFloor(fight, data, 1, 0, 0, {
			{ userId = 1, distance = 0, alive = true },
			{ userId = 2, distance = 14, alive = true },
		}, zeroRng)
		local pickedCast = findEvent(pickedEvents, "PatternStarted")
		assert.truthy(pickedCast ~= nil)
		assert.equal(pickedCast.patternCode, "ClawSwipe")
		assert.equal(pickedCast.targetUserId, 2)
		assert.equal(picked.floors[1].bossTargetUserId, 2)
		assert.equal(picked.floors[1].bossMainTargetUserId, 2)
		assert.equal(picked.floors[1].boss.phase, "Telegraph")
		assert.equal(fight.floors[1].boss.phase, "Idle")

		local quiet, quietEvents = DungeonRuntimeDomain.stepFloor(beginSolo(0), data, 1, 0, 0, {
			{ userId = 1, distance = 0, alive = false },
		}, zeroRng)
		assert.equal(#quietEvents, 0)
		assert.equal(quiet.floors[1].boss.phase, "Idle")

		local armed = beginSolo(0)
		armed.floors[1].bossIntroFreezeUntil = nil
		local started, startedEvents = DungeonRuntimeDomain.stepFloor(armed, data, 1, 0, 0, {
			{ userId = 1, distance = 0, alive = true },
		}, zeroRng)
		local startCast = findEvent(startedEvents, "PatternStarted")
		assert.truthy(startCast ~= nil)
		assert.equal(startCast.patternCode, "ClawSwipe")
		assert.equal(startCast.targetUserId, 1)
		assert.equal(started.floors[1].boss.phase, "Telegraph")
		assert.equal(started.floors[1].boss.phaseElapsed, 0)

		local holding, holdingEvents = DungeonRuntimeDomain.stepFloor(started, data, 1, 1, 0.99, {}, zeroRng)
		assert.equal(#holdingEvents, 1)
		assert.equal(holdingEvents[1].kind, "BossTrackStop")
		assert.equal(holding.floors[1].boss.phase, "Telegraph")
		assert.near(holding.floors[1].boss.phaseElapsed, 0.99)

		local striking, strikingEvents = DungeonRuntimeDomain.stepFloor(holding, data, 1, 2, 0.01, {}, zeroRng)
		assert.equal(#strikingEvents, 1)
		assert.equal(strikingEvents[1].kind, "BossHitStart")
		assert.equal(strikingEvents[1].patternCode, "ClawSwipe")
		assert.equal(strikingEvents[1].targetUserId, 1)
		assert.near(strikingEvents[1].damage, 78)
		assert.equal(striking.floors[1].boss.phase, "Active")
		assert.near(striking.floors[1].boss.phaseElapsed, 1)

		local ending, endingEvents = DungeonRuntimeDomain.stepFloor(striking, data, 1, 3, 0.22, {}, zeroRng)
		assert.equal(#endingEvents, 1)
		assert.equal(endingEvents[1].kind, "BossHitEnd")
		assert.equal(endingEvents[1].patternCode, "ClawSwipe")
		assert.equal(endingEvents[1].targetUserId, 1)
		assert.equal(ending.floors[1].boss.phase, "Recovery")
		assert.near(ending.floors[1].boss.phaseElapsed, 1.22)

		local recovered, recoveredEvents = DungeonRuntimeDomain.stepFloor(ending, data, 1, 4, 3, {}, zeroRng)
		assert.equal(#recoveredEvents, 0)
		assert.equal(recovered.floors[1].boss.phase, "Idle")
		assert.equal(recovered.floors[1].boss.activePattern, nil)

		local emptyWorld, emptyEvents = DungeonRuntimeDomain.stepFloor(fight, data, 99, 0, 1, {}, zeroRng)
		assert.equal(#emptyEvents, 0)
		assert.equal(emptyWorld.floors[1].boss.phase, "Idle")
	end)

	t.test("does not mutate the caller's world", function()
		local world = beginSolo(0)
		local before = clone(world)
		local zoned = mustWorld(DungeonRuntimeDomain.enterBossZone(world, data, 1, 1))
		zoned.floors[1].boss.hp = -50
		zoned.floors[1].session.barrierActive = false
		zoned.floors[1].threatByUserId[7] = 99
		zoned.playerFloor[7] = 1
		local struck = hit(world, 1, 1, 25, 0, 0, 0, nil)
		struck.nextWorld.floors[1].boss.hp = -1
		struck.nextWorld.floors[1].threatByUserId[1] = 0
		local _dead = DungeonRuntimeDomain.onPlayerDeath(world, data, 1, 2)
		local _stepped = DungeonRuntimeDomain.stepFloor(world, data, 1, 3, 0.5, {
			{ userId = 1, distance = 1, alive = true },
		}, zeroRng)
		local _left = DungeonRuntimeDomain.leaveFloor(world, data, 1, 4)
		assertUntouched(world, before)
	end)

	t.test("part breaks reward every encounter participant without counting as a kill", function()
		local fight = beginSolo(0)
		fight.floors[1].session.bossEncounterActive = true
		fight.floors[1].session.barrierActive = true
		fight.floors[1].session.encounterParticipants[1] = true
		fight.floors[1].session.encounterParticipants[2] = true
		local broken = hit(fight, 1, 1, 10, 0, 0, 1125, "Tail")
		assert.truthy(broken.accepted)
		assert.falsy(broken.bossKilled)
		assert.equal(broken.brokenPartId, "Tail")
		assert.deepEqual(broken.breakRecipientUserIds, { 1, 2 })
		assert.equal(broken.participantUserIds[1], nil)
		assert.truthy(broken.triggeredPartBreakStagger)
		assert.equal(broken.nextWorld.floors[1].boss.phase, "KnockedDown")
		assert.equal(broken.hunterExpReward, 0)
	end)

	t.test("places a dungeon on the creator slot and keeps solo rooms private", function()
		local slotOne =
			mustWorld(DungeonRuntimeDomain.createInstance(DungeonRuntimeDomain.createWorld(data), data, 11, 1, 1, 1, 0))
		assert.equal(slotOne.floors[11].originY, -500)
		assert.equal(slotOne.memberOwner[11], 11)
		local slotThree =
			mustWorld(DungeonRuntimeDomain.createInstance(DungeonRuntimeDomain.createWorld(data), data, 13, 3, 1, 1, 0))
		assert.equal(slotThree.floors[13].originY, -1500)
		assert.equal(slotThree.floors[13].floor, 1)

		local joined = mustWorld(DungeonRuntimeDomain.joinInstance(slotOne, data, 12, 11, 1, 1))
		assert.equal(joined.memberOwner[12], 11)
		assert.equal(joined.playerFloor[12], 1)
		assert.equal(flagCount(joined.floors[11].session.dungeonPlayers), 2)

		local soloFloor = {
			floor = 1,
			nameKey = "Dungeon.Floor1.Name",
			unlockHunterLv = 1,
			originY = 0,
			entryMode = "Solo",
			bossArenaDiameter = 200,
			portalToBossDist = 180,
			maxPlayers = 4,
			mobPool = data.floorList[1].mobPool,
			mobRespawnSec = 5,
			bossMonsterId = 101,
			bossRespawnSec = 30,
			hpMults = data.floorList[1].hpMults,
		}
		local soloData = {
			scaleDownDelaySec = data.scaleDownDelaySec,
			dungeonSizeStuds = data.dungeonSizeStuds,
			floorsByNumber = { [1] = soloFloor },
			floorList = { soloFloor },
			monstersById = data.monstersById,
			bossPartsByMonsterId = data.bossPartsByMonsterId,
			bossPatternsByMonsterId = data.bossPatternsByMonsterId,
			mobWeaponsById = data.mobWeaponsById,
			useTempCombatPrefabs = data.useTempCombatPrefabs,
			tempSwarmTestCount = data.tempSwarmTestCount,
		}
		local solo = mustWorld(
			DungeonRuntimeDomain.createInstance(DungeonRuntimeDomain.createWorld(soloData), soloData, 4, 2, 1, 1, 0)
		)
		assert.equal(solo.floors[4].originY, -1000)
		assert.equal(solo.floors[4].session.maxPlayers, 1)
		local rejectedOk, rejected = DungeonRuntimeDomain.joinInstance(solo, soloData, 5, 4, 1, 1)
		assert.falsy(rejectedOk)
		assert.equal(rejected, "SoloInstance")
		local invalidOk, invalidSlot = DungeonRuntimeDomain.createInstance(solo, soloData, 6, 0, 1, 1, 0)
		assert.falsy(invalidOk)
		assert.equal(invalidSlot, "InvalidSlot")
	end)

	t.test("joins and dissolves a party slot when Studio UserIds are negative", function()
		local created =
			mustWorld(DungeonRuntimeDomain.createInstance(DungeonRuntimeDomain.createWorld(data), data, -1, 1, 2, 8, 0))
		assert.equal(created.floors[-1].originY, -500)
		assert.equal(created.floors[-1].floor, 2)
		assert.equal(created.floors[-1].entryMode, "Party")
		assert.equal(created.floors[-1].ownerUserId, -1)
		assert.equal(created.memberOwner[-1], -1)
		assert.equal(created.playerFloor[-1], 2)

		local joined = mustWorld(DungeonRuntimeDomain.joinInstance(created, data, -2, -1, 8, 0))
		assert.equal(joined.memberOwner[-2], -1)
		assert.equal(joined.playerFloor[-2], 2)
		assert.equal(joined.memberOwner[-1], -1)
		assert.equal(flagCount(joined.floors[-1].session.dungeonPlayers), 2)

		local zoned = mustWorld(DungeonRuntimeDomain.enterBossZone(joined, data, -1, 1))
		local beforeHp = zoned.floors[-1].boss.hp
		local struck = hit(zoned, -1, 1, 25, 0, 0, 0, nil)
		assert.truthy(struck.accepted)
		assert.truthy(struck.appliedHpDamage > 0)
		assert.near(struck.nextWorld.floors[-1].boss.hp, beforeHp - struck.appliedHpDamage)
		assert.equal(struck.nextWorld.memberOwner[-2], -1)
		assert.equal(struck.nextWorld.playerFloor[-2], 2)

		local dissolved, ejected = DungeonRuntimeDomain.dissolveInstance(struck.nextWorld, -1)
		table.sort(ejected)
		assert.deepEqual(ejected, { -2, -1 })
		assert.equal(dissolved.floors[-1], nil)
		assert.equal(dissolved.memberOwner[-1], nil)
		assert.equal(dissolved.memberOwner[-2], nil)
		assert.equal(dissolved.playerFloor[-1], nil)
		assert.equal(dissolved.playerFloor[-2], nil)
	end)

	t.test("rescales unbroken part thresholds with party size and keeps break progress", function()
		local fight = beginSolo(0)
		fight.floors[1].boss.parts.Tail.accumulated = 500
		local joined = mustWorld(enter(fight, 2, 1, 1, 1))
		local scaled = mustWorld(DungeonRuntimeDomain.enterBossZone(joined, data, 2, 1))
		local part = scaled.floors[1].boss.parts.Tail
		local expected = math.max(1, math.floor(scaled.floors[1].boss.maxHp * 0.17 + 0.5))
		assert.near(scaled.floors[1].boss.maxHp, 4500 * 1.7)
		assert.equal(part.threshold, expected)
		assert.falsy(part.broken)
		assert.near(part.accumulated / part.threshold, 500 / 765, 1e-6)

		local brokenFight = beginSolo(0)
		brokenFight.floors[1].boss.parts.Tail.accumulated = 765
		brokenFight.floors[1].boss.parts.Tail.broken = true
		local brokenJoined = mustWorld(enter(brokenFight, 2, 1, 1, 1))
		local brokenScaled = mustWorld(DungeonRuntimeDomain.enterBossZone(brokenJoined, data, 2, 1))
		assert.equal(brokenScaled.floors[1].boss.parts.Tail.threshold, 765)
		assert.equal(brokenScaled.floors[1].boss.parts.Tail.accumulated, 765)
		assert.truthy(brokenScaled.floors[1].boss.parts.Tail.broken)
	end)

	t.test("respawns only a boss that was not cleared when a legacy timer elapses", function()
		local fight = beginSolo(0)
		fight.floors[1].boss.phase = "Dead"
		fight.floors[1].boss.hp = 0
		fight.floors[1].bossCleared = false
		fight.floors[1].bossRespawnAt = 5
		local early, earlyEvents = DungeonRuntimeDomain.stepFloor(fight, data, 1, 4.9, 0, {}, zeroRng)
		assert.equal(#earlyEvents, 0)
		assert.equal(early.floors[1].boss.phase, "Dead")

		local late, lateEvents = DungeonRuntimeDomain.stepFloor(fight, data, 1, 5, 0, {}, zeroRng)
		assert.equal(lateEvents[1].kind, "BossRespawned")
		assert.equal(late.floors[1].boss.phase, "Idle")
		assert.equal(late.floors[1].boss.hp, 4500)
		assert.equal(late.floors[1].bossRespawnAt, nil)

		local cleared = beginSolo(0)
		cleared.floors[1].boss.phase = "Dead"
		cleared.floors[1].boss.hp = 0
		cleared.floors[1].bossCleared = true
		cleared.floors[1].bossRespawnAt = 5
		cleared.floors[1].clearReturnAt = 30
		local held, heldEvents = DungeonRuntimeDomain.stepFloor(cleared, data, 1, 5, 0, {}, zeroRng)
		assert.equal(#heldEvents, 0)
		assert.equal(held.floors[1].boss.phase, "Dead")
		assert.equal(held.floors[1].bossRespawnAt, 5)
	end)

	t.test("starts a party floor as solo and opens it during a boss barrier", function()
		local solo = mustWorld(
			DungeonRuntimeDomain.createInstance(DungeonRuntimeDomain.createWorld(data), data, 21, 1, 2, 8, 0, "Solo")
		)
		assert.equal(solo.floors[21].entryMode, "Solo")
		assert.equal(solo.floors[21].session.maxPlayers, 1)
		local rejectedOk, rejected = DungeonRuntimeDomain.joinInstance(solo, data, 22, 21, 8, 1)
		assert.falsy(rejectedOk)
		assert.equal(rejected, "SoloInstance")

		local explicit = mustWorld(
			DungeonRuntimeDomain.createInstance(DungeonRuntimeDomain.createWorld(data), data, 31, 1, 2, 8, 0, "Party")
		)
		assert.equal(explicit.floors[31].entryMode, "Party")
		assert.equal(explicit.floors[31].session.maxPlayers, 4)

		solo.floors[21].session.barrierActive = true
		local opened = mustWorld(DungeonRuntimeDomain.openInstanceToParty(solo, data, 21))
		assert.equal(solo.floors[21].entryMode, "Solo")
		assert.equal(solo.floors[21].session.maxPlayers, 1)
		assert.truthy(solo.floors[21].session.barrierActive)
		assert.equal(opened.floors[21].entryMode, "Party")
		assert.equal(opened.floors[21].session.maxPlayers, 4)
		assert.truthy(opened.floors[21].session.barrierActive)

		local joined = mustWorld(DungeonRuntimeDomain.joinInstance(opened, data, 22, 21, 8, 1))
		assert.equal(joined.memberOwner[22], 21)
		assert.equal(joined.playerFloor[22], 2)
		assert.equal(flagCount(joined.floors[21].session.dungeonPlayers), 2)

		local again = mustWorld(DungeonRuntimeDomain.openInstanceToParty(opened, data, 21))
		assert.equal(again.floors[21].entryMode, "Party")
		assert.equal(again.floors[21].session.maxPlayers, 4)
		again.floors[21].session.maxPlayers = 1
		assert.equal(opened.floors[21].session.maxPlayers, 4)
	end)

	t.test("rejects opening a solo floor, a non-owner, or a cleared boss to party", function()
		local soloSheet = clone(data)
		soloSheet.floorsByNumber[1].entryMode = "Solo"
		soloSheet.floorList[1].entryMode = "Solo"
		local b1 = mustWorld(
			DungeonRuntimeDomain.createInstance(
				DungeonRuntimeDomain.createWorld(soloSheet),
				soloSheet,
				4,
				1,
				1,
				1,
				0,
				"Party"
			)
		)
		assert.equal(b1.floors[4].entryMode, "Solo")
		assert.equal(b1.floors[4].session.maxPlayers, 1)
		local floorOk, floorReason = DungeonRuntimeDomain.openInstanceToParty(b1, soloSheet, 4)
		assert.falsy(floorOk)
		assert.equal(floorReason, "PartyNotSupported")
		assert.equal(b1.floors[4].entryMode, "Solo")

		local strangerOk, strangerReason = DungeonRuntimeDomain.openInstanceToParty(b1, soloSheet, 5)
		assert.falsy(strangerOk)
		assert.equal(strangerReason, "NotInstanceOwner")

		local party = mustWorld(
			DungeonRuntimeDomain.createInstance(DungeonRuntimeDomain.createWorld(data), data, 21, 1, 2, 8, 0, "Solo")
		)
		local opened = mustWorld(DungeonRuntimeDomain.openInstanceToParty(party, data, 21))
		local joined = mustWorld(DungeonRuntimeDomain.joinInstance(opened, data, 22, 21, 8, 1))
		local memberOk, memberReason = DungeonRuntimeDomain.openInstanceToParty(joined, data, 22)
		assert.falsy(memberOk)
		assert.equal(memberReason, "NotInstanceOwner")
		assert.equal(joined.floors[21].entryMode, "Party")

		local cleared = mustWorld(
			DungeonRuntimeDomain.createInstance(DungeonRuntimeDomain.createWorld(data), data, 41, 2, 2, 8, 0, "Solo")
		)
		cleared.floors[41].bossCleared = true
		local clearedOk, clearedReason = DungeonRuntimeDomain.openInstanceToParty(cleared, data, 41)
		assert.falsy(clearedOk)
		assert.equal(clearedReason, "BossAlreadyCleared")
		assert.equal(cleared.floors[41].entryMode, "Solo")
		assert.equal(cleared.floors[41].session.maxPlayers, 1)
	end)

	t.test("freezes boss attacks for 3.4s on the first idle boss-zone entry", function()
		local function patternStarted(events): boolean
			for _, event in events do
				if event.kind == "PatternStarted" then
					return true
				end
			end
			return false
		end

		local zoned = beginSolo(0)
		local freezeUntil = zoned.floors[1].bossIntroFreezeUntil
		assert.near(freezeUntil, BossCutsceneRules.INTRO_FREEZE_SEC, 1e-6)
		local before = clone(zoned)
		local candidate = { { userId = 1, distance = 0, alive = true } }

		local frozen, frozenEvents = DungeonRuntimeDomain.stepFloor(zoned, data, 1, 0, 0, candidate, zeroRng)
		assert.falsy(patternStarted(frozenEvents))
		assert.equal(frozen.floors[1].boss.phase, "Idle")
		assert.near(frozen.floors[1].bossIntroFreezeUntil, freezeUntil, 1e-6)
		assertUntouched(zoned, before)

		local held, heldEvents =
			DungeonRuntimeDomain.stepFloor(frozen, data, 1, freezeUntil - 0.01, 0, candidate, zeroRng)
		assert.falsy(patternStarted(heldEvents))
		assert.equal(held.floors[1].boss.phase, "Idle")
		assert.near(held.floors[1].bossIntroFreezeUntil, freezeUntil, 1e-6)

		local released, releasedEvents =
			DungeonRuntimeDomain.stepFloor(held, data, 1, freezeUntil, 0, candidate, zeroRng)
		assert.truthy(patternStarted(releasedEvents))
		assert.truthy(findEvent(releasedEvents, "PatternStarted") ~= nil)
		assert.equal(released.floors[1].boss.phase, "Telegraph")
		assert.equal(released.floors[1].bossIntroFreezeUntil, nil)

		local withSecond = mustWorld(enter(zoned, 2, 1, 1, 0.4))
		local second = mustWorld(DungeonRuntimeDomain.enterBossZone(withSecond, data, 2, 0.4))
		assert.near(second.floors[1].bossIntroFreezeUntil, freezeUntil, 1e-6)

		local deadEntered = mustWorld(enter(DungeonRuntimeDomain.createWorld(data), 1, 1, 1, 5))
		deadEntered.floors[1].boss.hp = 0
		local deadZone = mustWorld(DungeonRuntimeDomain.enterBossZone(deadEntered, data, 1, 5))
		assert.equal(deadZone.floors[1].bossIntroFreezeUntil, nil)

		local resetting = beginSolo(4)
		resetting.floors[1].session.bossEncounterActive = true
		resetting.floors[1].session.barrierActive = false
		resetting.floors[1].bossIntroFreezeUntil = 50
		local leftOk, left = DungeonRuntimeDomain.leaveBossZone(resetting, data, 1, 4)
		assert.truthy(leftOk)
		assert.equal(left.floors[1].bossResetSeq, 1)
		assert.equal(left.floors[1].bossIntroFreezeUntil, nil)

		local respawn = beginSolo(0)
		respawn.floors[1].boss.phase = "Dead"
		respawn.floors[1].boss.hp = 0
		respawn.floors[1].bossCleared = false
		respawn.floors[1].bossRespawnAt = 5
		respawn.floors[1].bossIntroFreezeUntil = 99
		local late, lateEvents = DungeonRuntimeDomain.stepFloor(respawn, data, 1, 5, 0, {}, zeroRng)
		assert.equal(lateEvents[1].kind, "BossRespawned")
		assert.equal(late.floors[1].bossIntroFreezeUntil, nil)
		assert.equal(late.floors[1].boss.phase, "Idle")
	end)

	t.test("createTutorialInstance is a solo scaled boss that leaveFloor removes", function()
		local source = DungeonRuntimeDomain.createWorld(data)
		local before = clone(source)
		local ok, created = DungeonRuntimeDomain.createTutorialInstance(source, data, 9, 3, 0)
		assert.equal(source.floors[9], nil)
		assert.deepEqual(source, before)
		local world = mustWorld(ok, created)
		local runtime = world.floors[9]
		assert.equal(runtime.floor, 1)
		assert.equal(runtime.ownerUserId, 9)
		assert.equal(runtime.originY, -1500)
		assert.equal(runtime.entryMode, "Solo")
		assert.equal(runtime.session.maxPlayers, 1)
		assert.equal(runtime.isTutorial, true)
		assert.equal(runtime.boss.phase, "Idle")
		assert.equal(runtime.boss.maxHp, 1575)
		assert.equal(runtime.boss.hp, 1575)
		assert.equal(runtime.session.bossScaling.maxHp, 1575)
		assert.equal(runtime.session.bossScaling.currentHp, 1575)
		assert.equal(runtime.session.bossScaling.baseMaxHp, 1575)
		assert.equal(runtime.session.fieldMobScaling.maxHp, 0)
		assert.equal(runtime.session.dungeonPlayers[9], true)
		assert.equal(world.playerFloor[9], 1)
		assert.equal(world.memberOwner[9], 9)

		local zoned = mustWorld(DungeonRuntimeDomain.enterBossZone(world, data, 9, 1))
		assert.equal(zoned.floors[9].isTutorial, true)
		assert.equal(zoned.floors[9].boss.maxHp, 1575)
		assert.equal(zoned.floors[9].boss.hp, 1575)

		local left = DungeonRuntimeDomain.leaveFloor(zoned, data, 9, 2)
		assert.equal(left.floors[9], nil)
		assert.equal(left.playerFloor[9], nil)
		assert.equal(left.memberOwner[9], nil)

		local badSlot, reason = DungeonRuntimeDomain.createTutorialInstance(source, data, 9, 0, 0)
		assert.equal(badSlot, false)
		assert.equal(reason, "InvalidSlot")
	end)

	local function startCast(world, now: number)
		world.floors[1].bossIntroFreezeUntil = nil
		return DungeonRuntimeDomain.stepFloor(world, data, 1, now, 0, {
			{ userId = 1, distance = 0, alive = true },
		}, zeroRng)
	end

	t.test("telegraph events carry a cast identity that survives a boss reset", function()
		local started, startedEvents = startCast(beginSolo(0), 0)
		local firstCast = findEvent(startedEvents, "PatternStarted")
		assert.truthy(firstCast ~= nil)
		assert.equal(firstCast.castId, 1)
		assert.equal(firstCast.stageId, 1)
		assert.equal(firstCast.resetSeq, 0)

		local tracked, trackedEvents = DungeonRuntimeDomain.stepFloor(started, data, 1, 1, 0.99, {}, zeroRng)
		assert.equal(#trackedEvents, 1)
		assert.equal(trackedEvents[1].kind, "BossTrackStop")
		assert.equal(trackedEvents[1].patternCode, "ClawSwipe")
		assert.equal(trackedEvents[1].targetUserId, 1)
		assert.equal(trackedEvents[1].castId, 1)
		assert.equal(trackedEvents[1].resetSeq, 0)

		local _struck, strikeEvents = DungeonRuntimeDomain.stepFloor(tracked, data, 1, 2, 0.01, {}, zeroRng)
		assert.equal(strikeEvents[1].kind, "BossHitStart")
		assert.equal(strikeEvents[1].castId, 1)
		assert.equal(strikeEvents[1].stageId, 1)

		local dead = DungeonRuntimeDomain.onPlayerDeath(tracked, data, 1, 3)
		assert.equal(dead.floors[1].bossResetSeq, 1)
		local rezoned = mustWorld(DungeonRuntimeDomain.enterBossZone(dead, data, 1, 20))
		local _again, againEvents = startCast(rezoned, 20)
		local secondCast = findEvent(againEvents, "PatternStarted")
		assert.truthy(secondCast ~= nil)
		assert.equal(secondCast.castId, 2)
		assert.equal(secondCast.resetSeq, 1)
	end)

	t.test("an invulnerable boss grants no hit rewards or threat", function()
		local fight = beginSolo(0)
		local open = hit(fight, 1, 1, 25, 0, 0, 0, nil)
		assert.truthy(open.accepted)
		assert.truthy(open.grantHitRewards)
		assert.equal(open.damageState, "Vulnerable")
		assert.equal(open.reflectedDamage, 0)

		fight.floors[1].boss.damageStateOverride = "Invulnerable"
		local blocked = hit(fight, 1, 1, 25, 10, 10, 10, "Tail")
		assert.truthy(blocked.accepted)
		assert.falsy(blocked.grantHitRewards)
		assert.equal(blocked.damageState, "Invulnerable")
		assert.equal(blocked.appliedHpDamage, 0)
		assert.equal(blocked.nextWorld.floors[1].boss.hp, fight.floors[1].boss.hp)
		assert.equal(blocked.nextWorld.floors[1].threatByUserId[1], fight.floors[1].threatByUserId[1])
	end)

	t.test("reflect damage propagates once per attack and survives a world copy", function()
		local fight = beginSolo(0)
		fight.floors[1].boss.damageStateOverride = "Reflect"
		fight.floors[1].boss.reflectStartedAt = 10

		local function swing(world, attackSerial: number, attackStartedAt: number)
			return DungeonRuntimeDomain.applyBossHit(world, data, {
				userId = 1,
				damage = 100,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = nil,
				attackSerial = attackSerial,
				attackStartedAt = attackStartedAt,
			}, 12)
		end

		local early = swing(fight, 1, 9)
		assert.falsy(early.grantHitRewards)
		assert.equal(early.reflectedDamage, 0)

		local first = swing(fight, 2, 11)
		assert.falsy(first.grantHitRewards)
		assert.equal(first.damageState, "Reflect")
		assert.truthy(first.reflectedDamage > 0)
		assert.equal(first.appliedHpDamage, 0)

		local stepped = DungeonRuntimeDomain.stepFloor(first.nextWorld, data, 1, 12, 0, {}, zeroRng)
		assert.equal(stepped.floors[1].boss.damageStateOverride, "Reflect")
		local repeated = swing(stepped, 2, 11)
		assert.equal(repeated.reflectedDamage, 0)
	end)

	t.test("two players reflecting the same attackSerial each reflect once across world copies", function()
		local fight = beginSolo(0)
		local joined = mustWorld(enter(fight, 2, 1, 1, 0))
		joined = mustWorld(DungeonRuntimeDomain.enterBossZone(joined, data, 2, 0))
		joined.floors[1].boss.damageStateOverride = "Reflect"
		joined.floors[1].boss.reflectStartedAt = 10

		local function swing(world, userId: number, attackSerial: number)
			return DungeonRuntimeDomain.applyBossHit(world, data, {
				userId = userId,
				damage = 100,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				partId = nil,
				attackSerial = attackSerial,
				attackStartedAt = 11,
			}, 12)
		end

		local firstA = swing(joined, 1, 5)
		assert.truthy(firstA.accepted)
		assert.truthy(firstA.reflectedDamage > 0)
		local firstB = swing(firstA.nextWorld, 2, 5)
		assert.truthy(firstB.accepted)
		assert.truthy(firstB.reflectedDamage > 0)
		local stepped = DungeonRuntimeDomain.stepFloor(firstB.nextWorld, data, 1, 12, 0, {}, zeroRng)
		assert.equal((stepped.floors[1].boss.reflectedAttackSerials :: any)["1:5"], true)
		assert.equal((stepped.floors[1].boss.reflectedAttackSerials :: any)["2:5"], true)
		local repeatA = swing(stepped, 1, 5)
		assert.equal(repeatA.reflectedDamage, 0)
		local repeatB = swing(repeatA.nextWorld, 2, 5)
		assert.equal(repeatB.reflectedDamage, 0)
	end)

	t.test("PatternStarted resolves live combos without a parent sheet row and builds every hit", function()
		local sheets = loadData()
		for _, case in
			{
				{ 1, 10, "N13", "N07" },
				{ 2, 10, "N17", "N01,N01,N08" },
				{ 4, 16, "N12", "N06,N05" },
				{ 6, 10, "N11", "N02,N03" },
				{ 6, 23, "N15", "N09,N07" },
				{ 9, 10, "N14", "N04,N04,N06" },
				{ 9, 16, "N12", "N06,N05" },
				{ 11, 10, "N11", "N02,N03" },
				{ 13, 10, "N19", "N03,N09" },
				{ 14, 10, "N19", "N03,N09" },
				{ 14, 23, "N15", "N09,N07" },
			}
		do
			local number, distance, code, sequence = table.unpack(case)
			local w = mustWorld(
				DungeonRuntimeDomain.enterFloor(
					DungeonRuntimeDomain.createWorld(sheets),
					sheets,
					1,
					number,
					10,
					0,
					nil,
					number
				)
			)
			w = mustWorld(DungeonRuntimeDomain.enterBossZone(w, sheets, 1, 0))
			local floor = w.floors[1]
			floor.bossIntroFreezeUntil = nil
			floor.signatureBudget =
				BossSignatureBudgetRules.clearPending(BossSignatureBudgetRules.onEncounterStart(floor.signatureBudget))
			floor.session.bossEncounterActive = true
			floor.session.barrierActive = true
			floor.session.encounterParticipants[1] = true
			floor.boss.isEnraged = number == 4
			local nextWorld, events = DungeonRuntimeDomain.stepFloor(
				w,
				sheets,
				1,
				1,
				0.1,
				{ { userId = 1, distance = distance, alive = true } },
				function()
					return 0.1
				end
			)
			local runtime = nextWorld.floors[1]
			local event = findEvent(events, "PatternStarted")
			assert.truthy(event and event.patternCode == code, code)
			local id = sheets.floorsByNumber[number].bossMonsterId
			local rows = sheets.bossPatternsByMonsterId[id]
			local pattern = DungeonRuntimeDomain.resolveStartedPattern(runtime, event, rows)
			assert.truthy(pattern and pattern == runtime.boss.activePattern, code)
			local plan = BossMultiStageRules.buildCastPlan(pattern.patternCode, {
				resetSeq = event.resetSeq,
				castId = event.castId,
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				startServerTime = 1,
				baseDamage = 100,
				monsterId = id,
				comboSteps = event.comboSteps,
				comboRecoverySec = event.comboRecoverySec,
				leapSlamRadius = pattern.hitboxRange,
			})
			local codes = {}
			for _, bp in plan.stages do
				table.insert(codes, bp.stage.patternCode)
				assert.truthy(bp.damage > 0)
				if bp.stage.patternCode == "N07" then
					assert.equal(bp.stage.geometry.radius, 16)
				end
			end
			assert.equal(table.concat(codes, ","), sequence)
			local stale = table.clone(event)
			stale.castId -= 1
			assert.equal(DungeonRuntimeDomain.resolveStartedPattern(runtime, stale, rows), nil)
		end
	end)

	t.test("post-pattern wait holds position until selection can choose an attack or a real chase", function()
		for _, distance in { 20, 45 } do
			local fight = beginSolo(0)
			local floor = fight.floors[1]
			floor.bossIntroFreezeUntil = nil
			floor.session.bossEncounterActive = true
			floor.session.barrierActive = true
			floor.session.encounterParticipants[1] = true
			floor.nextPatternAllowedAt = 2
			local players = { { userId = 1, distance = distance, alive = true } }
			for i = 1, 9 do
				local held, events = DungeonRuntimeDomain.stepFloor(fight, data, 1, 1 + i / 10, 0.1, players, zeroRng)
				assert.equal(held.floors[1].boss.phase, "Idle")
				assert.equal(findEvent(events, "ApproachStarted"), nil)
				fight = held
			end
			local ready = DungeonRuntimeDomain.stepFloor(fight, data, 1, 2, 0.1, players, zeroRng)
			assert.equal(ready.floors[1].boss.phase, if distance == 45 then "Approach" else "Telegraph")
		end
	end)

	t.test("Phase 3: out-of-range enters Approach without whiffing and exits once close", function()
		local fight = beginSolo(0)
		fight.floors[1].bossIntroFreezeUntil = nil
		fight.floors[1].session.bossEncounterActive = true
		fight.floors[1].session.barrierActive = true
		fight.floors[1].session.encounterParticipants[1] = true

		-- Distance 45 exceeds every legacy pattern maxRange (36): boss MUST enter Approach instead of whiffing.
		local chasing, chaseEvents = DungeonRuntimeDomain.stepFloor(fight, data, 1, 1, 0.1, {
			{ userId = 1, distance = 45, alive = true },
		}, zeroRng)
		assert.equal(chasing.floors[1].boss.phase, "Approach")
		assert.truthy(findEvent(chaseEvents, "ApproachStarted") ~= nil)
		assert.equal(findEvent(chaseEvents, "PatternStarted"), nil)

		-- Closing to 14 studs exits Approach and immediately starts an in-range pattern.
		local closed, closedEvents = DungeonRuntimeDomain.stepFloor(chasing, data, 1, 1.5, 0.1, {
			{ userId = 1, distance = 14, alive = true },
		}, zeroRng)
		assert.truthy(findEvent(closedEvents, "ApproachEnded") ~= nil)
		assert.truthy(findEvent(closedEvents, "PatternStarted") ~= nil)
		assert.equal(closed.floors[1].boss.phase, "Telegraph")
	end)

	t.test("Phase 3: Approach closes continuously through 20..13 studs into P065 without Idle stutter", function()
		local rawData = loadData()
		local function startB1F()
			local w = mustWorld(
				DungeonRuntimeDomain.enterFloor(DungeonRuntimeDomain.createWorld(rawData), rawData, 1, 1, 10, 0)
			)
			w = mustWorld(DungeonRuntimeDomain.enterBossZone(w, rawData, 1, 0))
			w.floors[1].bossIntroFreezeUntil = nil
			w.floors[1].session.bossEncounterActive = true
			w.floors[1].session.barrierActive = true
			w.floors[1].session.encounterParticipants[1] = true
			return w
		end

		local fight = startB1F()
		local floorCfg = rawData.floorsByNumber[1]
		local bossPatterns = rawData.bossPatternsByMonsterId[floorCfg.bossMonsterId] or {}
		assert.truthy(#bossPatterns >= 2)
		for _, p in bossPatterns do
			if p.patternCode ~= "N01" then
				fight.floors[1].patternCooldownUntil[p.id] = 100
			end
		end

		-- Distance 20 (former 16..26 dead zone) enters Approach immediately.
		local step1, ev1 = DungeonRuntimeDomain.stepFloor(fight, rawData, 1, 1.0, 0.1, {
			{ userId = 1, distance = 20, alive = true },
		}, zeroRng)
		assert.equal(step1.floors[1].boss.phase, "Approach")
		assert.truthy(findEvent(ev1, "ApproachStarted") ~= nil)

		-- At 15 studs (still outside APPROACH_EXIT_DIST=13, no mid-range ready), stays in Approach without stalling.
		local step2, ev2 = DungeonRuntimeDomain.stepFloor(step1, rawData, 1, 1.1, 0.1, {
			{ userId = 1, distance = 15, alive = true },
		}, zeroRng)
		assert.equal(step2.floors[1].boss.phase, "Approach")
		assert.equal(findEvent(ev2, "ApproachEnded"), nil)

		-- Reaching <= 13 studs exits Approach and immediately chains into a close-range neutral (N01/N05/N08).
		local step3, ev3 = DungeonRuntimeDomain.stepFloor(step2, rawData, 1, 1.2, 0.1, {
			{ userId = 1, distance = 13, alive = true },
		}, zeroRng)
		assert.truthy(findEvent(ev3, "ApproachEnded") ~= nil)
		local started = findEvent(ev3, "PatternStarted")
		assert.truthy(started ~= nil)
		assert.truthy(
			(started :: any).patternCode == "N01"
				or (started :: any).patternCode == "N05"
				or (started :: any).patternCode == "N08"
		)
		assert.equal(step3.floors[1].boss.phase, "Telegraph")

		-- Even when a mid-range pattern (N07: 18..38) is off cooldown and close patterns are on cooldown,
		-- distance 17 (below minRange=18) must NOT prematurely cancel Approach into Idle; once in 18..32 it exits directly into N07.
		local leapFight = startB1F()
		for _, p in bossPatterns do
			if p.patternCode ~= "N07" then
				leapFight.floors[1].patternCooldownUntil[p.id] = 100
			end
		end
		local leapChasing = DungeonRuntimeDomain.stepFloor(leapFight, rawData, 1, 1.0, 0.1, {
			{ userId = 1, distance = 40, alive = true },
		}, zeroRng)
		assert.equal(leapChasing.floors[1].boss.phase, "Approach")
		local belowLeapMin, belowEv = DungeonRuntimeDomain.stepFloor(leapChasing, rawData, 1, 1.1, 0.1, {
			{ userId = 1, distance = 17, alive = true },
		}, zeroRng)
		assert.equal(belowLeapMin.floors[1].boss.phase, "Approach")
		assert.equal(findEvent(belowEv, "ApproachEnded"), nil)

		-- After 3.0s ApproachTimeout with still no eligible pattern at 17 studs, stays chasing without an Idle frame.
		local timedOut = DungeonRuntimeDomain.stepFloor(belowLeapMin, rawData, 1, 4.1, 3.0, {
			{ userId = 1, distance = 17, alive = true },
		}, zeroRng)
		assert.equal(timedOut.floors[1].boss.phase, "Approach")

		-- Stepping into 24 studs (inside N07 18..38) exits Approach directly into N07.
		local inLeapRange, leapEv = DungeonRuntimeDomain.stepFloor(timedOut, rawData, 1, 4.2, 0.1, {
			{ userId = 1, distance = 24, alive = true },
		}, zeroRng)
		assert.truthy(findEvent(leapEv, "ApproachEnded") ~= nil)
		local leapStarted = findEvent(leapEv, "PatternStarted")
		assert.truthy(leapStarted ~= nil)
		assert.equal((leapStarted :: any).patternCode, "N07")
		assert.equal(inLeapRange.floors[1].boss.phase, "Telegraph")
	end)

	t.test(
		"Phase 3: B2F Fox separates MainTarget from Farthest P002 PatternTarget and cancels pre-lock loss",
		function()
			local rawData = loadData()
			local world = mustWorld(
				DungeonRuntimeDomain.enterFloor(DungeonRuntimeDomain.createWorld(rawData), rawData, 1, 2, 10, 0)
			)
			world = mustWorld(DungeonRuntimeDomain.enterFloor(world, rawData, 2, 2, 10, 0))
			world = mustWorld(DungeonRuntimeDomain.enterBossZone(world, rawData, 1, 0))
			world = mustWorld(DungeonRuntimeDomain.enterBossZone(world, rawData, 2, 0))
			world.floors[1].bossIntroFreezeUntil = nil
			world.floors[1].session.bossEncounterActive = true
			world.floors[1].session.barrierActive = true
			world.floors[1].session.encounterParticipants[1] = true
			world.floors[1].session.encounterParticipants[2] = true

			-- Player 1 builds high Hammer threat up close; Player 2 stands far at 55 studs.
			local hitRes = DungeonRuntimeDomain.applyBossHit(world, rawData, {
				userId = 1,
				damage = 500,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
				weaponType = "Hammer",
				isMaxChargeOrSpecial = true,
			}, 1)
			assert.truthy(hitRes.accepted)
			-- 500 * 1.20 (Hammer) * 1.25 (MaxCharge) = 750.
			assert.near(hitRes.nextWorld.floors[1].threatByUserId[1], 750, 1e-6)

			-- Put P065 and P015 on cooldown so P002 (Farthest) is selected cleanly.
			local foxWorld = hitRes.nextWorld
			foxWorld.floors[1].patternCooldownUntil[9] = 999
			foxWorld.floors[1].patternCooldownUntil[11] = 999

			local castWorld, castEvents = DungeonRuntimeDomain.stepFloor(foxWorld, rawData, 1, 2, 0.05, {
				{ userId = 1, distance = 12, alive = true },
				{ userId = 2, distance = 55, alive = true },
			}, zeroRng)
			local started = findEvent(castEvents, "PatternStarted")
			assert.truthy(started ~= nil)
			assert.equal(started.patternCode, "P002")
			assert.equal(castWorld.floors[1].bossMainTargetUserId, 1)
			assert.equal(castWorld.floors[1].bossPatternTargetUserId, 2)
			assert.equal(started.mainTargetUserId, 1)
			assert.equal(started.patternTargetUserId, 2)

			-- Pre-lock target loss (Player 2 dies before TrackStop): cancels the cast cleanly!
			local cancelled, cancelEvents = DungeonRuntimeDomain.stepFloor(castWorld, rawData, 1, 2.2, 0.05, {
				{ userId = 1, distance = 12, alive = true },
				{ userId = 2, distance = 55, alive = false },
			}, zeroRng)
			assert.truthy(findEvent(cancelEvents, "PatternCancelled") ~= nil)
			assert.equal(cancelled.floors[1].bossMainTargetUserId, 1)
		end
	)

	t.test("Phase 3: B3F Wolf queues P047 on 70% (1 wave) and 35% (3 waves), collapsing simultaneous drops", function()
		local rawData = loadData()
		local world =
			mustWorld(DungeonRuntimeDomain.enterFloor(DungeonRuntimeDomain.createWorld(rawData), rawData, 1, 3, 20, 0))
		world = mustWorld(DungeonRuntimeDomain.enterBossZone(world, rawData, 1, 0))
		world.floors[1].bossIntroFreezeUntil = nil
		world.floors[1].session.bossEncounterActive = true
		world.floors[1].session.barrierActive = true
		world.floors[1].session.encounterParticipants[1] = true
		local maxHp = world.floors[1].boss.maxHp

		-- Drop directly from 100% -> 30%: must queue ONLY 3 waves (35%) once, marking both thresholds spent.
		local burst = DungeonRuntimeDomain.applyBossHit(world, rawData, {
			userId = 1,
			damage = maxHp * 0.70,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, 1)
		assert.truthy(burst.accepted)
		assert.equal(burst.nextWorld.floors[1].p047Triggered70, true)
		assert.equal(burst.nextWorld.floors[1].p047Triggered35, true)
		assert.equal(burst.nextWorld.floors[1].pendingP047WaveCount, 3)

		-- Stepping the Idle boss consumes pendingP047WaveCount immediately and emits P047 with 3 waves.
		local afterFlinch = burst.nextWorld
		afterFlinch.floors[1].boss.phase = "Idle"
		local fired, fireEvents = DungeonRuntimeDomain.stepFloor(afterFlinch, rawData, 1, 2, 0.05, {
			{ userId = 1, distance = 20, alive = true },
		}, zeroRng)
		local p047 = findEvent(fireEvents, "PatternStarted")
		assert.truthy(p047 ~= nil)
		assert.equal(p047.patternCode, "P047")
		assert.equal(p047.p047WaveCount, 3)
		assert.equal(fired.floors[1].pendingP047WaveCount, nil)
	end)

	t.test("Phase 4C: B8F Tiger blocks back-to-back P046 -> P059 downtime and unlocks P059 after P065", function()
		local rawData = loadData()
		local world =
			mustWorld(DungeonRuntimeDomain.enterFloor(DungeonRuntimeDomain.createWorld(rawData), rawData, 1, 8, 60, 0))
		world = mustWorld(DungeonRuntimeDomain.enterBossZone(world, rawData, 1, 0))
		world.floors[1].bossIntroFreezeUntil = nil
		world.floors[1].session.bossEncounterActive = true
		world.floors[1].session.barrierActive = true
		world.floors[1].session.encounterParticipants[1] = true
		world.floors[1].lastMajorPatternCode = "P046"
		world.floors[1].lastPatternCode = "P046"
		local _, events = DungeonRuntimeDomain.stepFloor(world, rawData, 1, 5, 0.05, {
			{ userId = 1, distance = 20, alive = true },
		}, function()
			return 0.99
		end)
		local started = findEvent(events, "PatternStarted")
		if started ~= nil then
			assert.truthy(started.patternCode ~= "P059", "P059 must never follow P046 back-to-back")
		end
		-- After an intervening neutral cast (lastPatternCode = "N01", lastMajorPatternCode still "P046"),
		-- a queued P059 must unlock and fire normally instead of staying permanently blocked.
		world.floors[1].lastPatternCode = "N01"
		world.floors[1].signatureBudget = {
			monsterId = 108,
			triggeredSlots = { [1] = true, [2] = true },
			pendingSlot = { slotIndex = 2, patternCode = "P059", hpThreshold = 0.35 },
			queuedSlots = {},
			consumedCount = 1,
			needsNeutralExchange = false,
			encounterStarted = true,
		}
		local _, afterBasicEvents = DungeonRuntimeDomain.stepFloor(world, rawData, 1, 6, 0.05, {
			{ userId = 1, distance = 20, alive = true },
		}, function()
			return 0.99
		end)
		local unlocked = findEvent(afterBasicEvents, "PatternStarted")
		assert.truthy(unlocked ~= nil)
		assert.equal(unlocked.patternCode, "P059")
	end)

	t.test("P046 cannot recast while reflect is active or during the 3s post-reflect cooldown", function()
		local rawData = loadData()
		local world =
			mustWorld(DungeonRuntimeDomain.enterFloor(DungeonRuntimeDomain.createWorld(rawData), rawData, 1, 8, 60, 0))
		world = mustWorld(DungeonRuntimeDomain.enterBossZone(world, rawData, 1, 0))
		world.floors[1].bossIntroFreezeUntil = nil
		world.floors[1].session.bossEncounterActive = true
		world.floors[1].session.barrierActive = true
		world.floors[1].session.encounterParticipants[1] = true
		assert.equal(world.floors[1].reflectCooldownUntil, 0)

		local floorCfg = rawData.floorsByNumber[8]
		local patterns = rawData.bossPatternsByMonsterId[floorCfg.bossMonsterId]
		local p046Id = nil
		for _, pattern in patterns do
			if pattern.patternCode == "P046" then
				p046Id = pattern.id
			else
				world.floors[1].patternCooldownUntil[pattern.id] = 999
			end
		end
		assert.truthy(p046Id ~= nil)
		-- Trigger B8F Tiger's 70% HP signature milestone so P046 is queued in the signature budget.
		local tigerMaxHp = world.floors[1].boss.maxHp
		local chipRes = DungeonRuntimeDomain.applyBossHit(world, rawData, {
			userId = 1,
			damage = tigerMaxHp * 0.31,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, 1)
		assert.truthy(chipRes.accepted)
		world = chipRes.nextWorld
		world.floors[1].boss.phase = "Idle"

		world.floors[1].boss.reflectActive = true
		local blockedActive, activeEvents = DungeonRuntimeDomain.stepFloor(world, rawData, 1, 5, 0.05, {
			{ userId = 1, distance = 20, alive = true },
		}, function()
			return 0.99
		end)
		local activeStarted = findEvent(activeEvents, "PatternStarted")
		assert.truthy(activeStarted == nil or activeStarted.patternCode ~= "P046")
		assert.equal(blockedActive.floors[1].boss.phase, "Approach")

		blockedActive.floors[1].boss.reflectActive = false
		blockedActive.floors[1].reflectCooldownUntil = 8
		local blockedCooldown, cooldownEvents = DungeonRuntimeDomain.stepFloor(blockedActive, rawData, 1, 7.9, 0.05, {
			{ userId = 1, distance = 20, alive = true },
		}, function()
			return 0.99
		end)
		local cooldownStarted = findEvent(cooldownEvents, "PatternStarted")
		assert.truthy(cooldownStarted == nil or cooldownStarted.patternCode ~= "P046")
		assert.equal(blockedCooldown.floors[1].boss.phase, "Approach")

		local readyWorld, readyEvents = DungeonRuntimeDomain.stepFloor(blockedCooldown, rawData, 1, 8, 0.05, {
			{ userId = 1, distance = 20, alive = true },
		}, function()
			return 0.99
		end)
		local readyStarted = findEvent(readyEvents, "PatternStarted")
		assert.truthy(readyStarted ~= nil)
		assert.equal(readyStarted.patternCode, "P046")
		assert.near(readyWorld.floors[1].reflectCooldownUntil, 11, 1e-9)

		readyWorld.floors[1].boss.phase = "Idle"
		readyWorld.floors[1].boss.activePattern = nil
		readyWorld.floors[1].boss.reflectActive = false
		readyWorld.floors[1].patternCooldownUntil[p046Id] = 0
		readyWorld.floors[1].reflectCooldownUntil = 0 / 0
		readyWorld.floors[1].signatureBudget = {
			monsterId = floorCfg.bossMonsterId,
			triggeredSlots = {},
			pendingSlot = { slotIndex = 1, patternCode = "P046", hpThreshold = 0.75 },
			consumedCount = 0,
			needsNeutralExchange = false,
			encounterStarted = true,
		}
		local nanWorld, nanEvents = DungeonRuntimeDomain.stepFloor(readyWorld, rawData, 1, 12, 0.05, {
			{ userId = 1, distance = 20, alive = true },
		}, function()
			return 0.99
		end)
		local nanStarted = findEvent(nanEvents, "PatternStarted")
		assert.truthy(nanStarted ~= nil)
		assert.equal(nanStarted.patternCode, "P046")
		assert.near(nanWorld.floors[1].reflectCooldownUntil, 15, 1e-9)
	end)

	t.test(
		"TASK-206: B2F Fox fires at most 3 signature casts across an encounter with no back-to-back signatures",
		function()
			local rawData = loadData()
			local world = mustWorld(
				DungeonRuntimeDomain.enterFloor(DungeonRuntimeDomain.createWorld(rawData), rawData, 1, 2, 20, 0)
			)
			world = mustWorld(DungeonRuntimeDomain.enterBossZone(world, rawData, 1, 0))
			world.floors[1].bossIntroFreezeUntil = nil
			world.floors[1].session.bossEncounterActive = true
			world.floors[1].session.barrierActive = true
			world.floors[1].session.encounterParticipants[1] = true

			-- 1) Opening signature: P002.
			local w1, ev1 = DungeonRuntimeDomain.stepFloor(world, rawData, 1, 1, 0.05, {
				{ userId = 1, distance = 12, alive = true },
			}, zeroRng)
			local s1 = findEvent(ev1, "PatternStarted")
			assert.truthy(s1 ~= nil)
			assert.equal(s1.patternCode, "P002")
			assert.equal(w1.floors[1].signatureBudget.consumedCount, 1)

			-- 2) Drop HP below 65% -> P015 is queued, but neutral exchange gate forces P065 first.
			local maxHp = w1.floors[1].boss.maxHp
			local hit1 = DungeonRuntimeDomain.applyBossHit(w1, rawData, {
				userId = 1,
				damage = maxHp * 0.40,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
			}, 2)
			assert.truthy(hit1.accepted)
			local w2 = hit1.nextWorld
			w2.floors[1].boss.phase = "Idle"
			w2.floors[1].boss.activePattern = nil
			local w3, ev3 = DungeonRuntimeDomain.stepFloor(w2, rawData, 1, 3, 0.05, {
				{ userId = 1, distance = 12, alive = true },
			}, zeroRng)
			local sNeutral = findEvent(ev3, "PatternStarted")
			assert.truthy(sNeutral ~= nil)
			assert.truthy(
				sNeutral.patternCode == "N01" or sNeutral.patternCode == "N05" or sNeutral.patternCode == "N08"
			)

			-- 3) After neutral exchange, P015 fires as signature #2.
			w3.floors[1].boss.phase = "Idle"
			w3.floors[1].boss.activePattern = nil
			local w4, ev4 = DungeonRuntimeDomain.stepFloor(w3, rawData, 1, 6, 0.05, {
				{ userId = 1, distance = 12, alive = true },
			}, zeroRng)
			local s2 = findEvent(ev4, "PatternStarted")
			assert.truthy(s2 ~= nil)
			assert.equal(s2.patternCode, "P015")
			assert.equal(w4.floors[1].signatureBudget.consumedCount, 2)

			-- 4) Drop HP below 35% -> after 1 neutral exchange, P002 fires as signature #3.
			local hit2 = DungeonRuntimeDomain.applyBossHit(w4, rawData, {
				userId = 1,
				damage = maxHp * 0.35,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
			}, 7)
			assert.truthy(hit2.accepted)
			local w5 = hit2.nextWorld
			w5.floors[1].boss.phase = "Idle"
			w5.floors[1].boss.activePattern = nil
			local w6, _ = DungeonRuntimeDomain.stepFloor(w5, rawData, 1, 10, 0.05, {
				{ userId = 1, distance = 12, alive = true },
			}, zeroRng)
			w6.floors[1].boss.phase = "Idle"
			w6.floors[1].boss.activePattern = nil
			local w7, ev7 = DungeonRuntimeDomain.stepFloor(w6, rawData, 1, 14, 0.05, {
				{ userId = 1, distance = 12, alive = true },
			}, zeroRng)
			local s3 = findEvent(ev7, "PatternStarted")
			assert.truthy(s3 ~= nil)
			assert.equal(s3.patternCode, "P002")
			assert.equal(w7.floors[1].signatureBudget.consumedCount, 3)

			-- 5) Further Idle rolls never cast P002/P015 again.
			w7.floors[1].boss.phase = "Idle"
			w7.floors[1].boss.activePattern = nil
			local _, ev8 = DungeonRuntimeDomain.stepFloor(w7, rawData, 1, 30, 0.05, {
				{ userId = 1, distance = 12, alive = true },
			}, zeroRng)
			local sAfter = findEvent(ev8, "PatternStarted")
			assert.truthy(sAfter ~= nil)
			assert.truthy(sAfter.patternCode ~= "P002" and sAfter.patternCode ~= "P015")
		end
	)

	t.test("Create and Join require floor <= highestClearedFloor + 1", function()
		local empty = DungeonRuntimeDomain.createWorld(data)
		local createLocked, createReason = DungeonRuntimeDomain.createInstance(empty, data, 1, 1, 2, 99, 0, nil, 0)
		assert.falsy(createLocked)
		assert.equal(createReason, "FloorLocked")
		local created = mustWorld(DungeonRuntimeDomain.createInstance(empty, data, 1, 1, 2, 1, 0, "Party", 1))
		local joinLocked, joinReason = DungeonRuntimeDomain.joinInstance(created, data, 2, 1, 99, 1, 0)
		assert.falsy(joinLocked)
		assert.equal(joinReason, "FloorLocked")
		local joined = mustWorld(DungeonRuntimeDomain.joinInstance(created, data, 2, 1, 1, 1, 1))
		assert.equal(joined.playerFloor[2], 2)
	end)

	t.test(
		"Boss revive flow: downed holds solo reset, 2 free revives, Monthly unlimited, immediate outside reset",
		function()
			local empty = DungeonRuntimeDomain.createWorld(data)
			local w0 = mustWorld(DungeonRuntimeDomain.createInstance(empty, data, 1, 1, 1, 10, 0))
			local w1 = mustWorld(DungeonRuntimeDomain.enterBossZone(w0, data, 1, 1))
			-- Advance past intro freeze and trigger first aggro + 3-minute timer.
			local w2, ev2 = DungeonRuntimeDomain.stepFloor(w1, data, 1, 10, 0.05, {
				{ userId = 1, distance = 12, alive = true },
			}, zeroRng)
			assert.truthy(w2.floors[1].session.bossEncounterActive)
			assert.truthy(findEvent(ev2, "BossTimerStarted") ~= nil)
			assert.equal(w2.floors[1].bossTimerExpiresAt, 190)

			-- Downed in solo: boss must NOT reset and downed attacks are rejected.
			local downOk, downRes = DungeonRuntimeDomain.markPlayerDownedInBoss(w2, data, 1, 20)
			assert.truthy(downOk)
			local wDown = downRes :: DungeonRuntimeDomain.DungeonWorldState
			assert.truthy(wDown.floors[1].session.bossEncounterActive)
			assert.equal(wDown.floors[1].bossResetSeq, 0)
			local badHit = DungeonRuntimeDomain.applyBossHit(wDown, data, {
				userId = 1,
				damage = 50,
				stunDamage = 0,
				knockdownDamage = 0,
				partBreakDamage = 0,
			}, 21)
			assert.falsy(badHit.accepted)
			assert.equal(badHit.reason, "PlayerDowned")

			-- Boss stops targeting downed solo player without resetting.
			local wWait, _ = DungeonRuntimeDomain.stepFloor(wDown, data, 1, 25, 0.05, {
				{ userId = 1, distance = 12, alive = true },
			}, zeroRng)
			assert.equal(wWait.floors[1].bossMainTargetUserId, nil)
			assert.equal(wWait.floors[1].bossResetSeq, 0)

			-- Cannot revive before 10s cooldown
			local earlyOk, earlyReason = DungeonRuntimeDomain.revivePlayerInDungeon(wWait, data, 1, false, 29.9)
			assert.falsy(earlyOk)
			assert.equal(earlyReason, "Cooldown")

			-- Revive #1 succeeds at +10s
			local rev1Ok, rev1Res = DungeonRuntimeDomain.revivePlayerInDungeon(wWait, data, 1, false, 30)
			assert.truthy(rev1Ok)
			local wRev1 = rev1Res :: DungeonRuntimeDomain.DungeonWorldState
			assert.equal((wRev1.floors[1].revivesUsedByUserId or {})[1], 1)

			-- Down #2 & Revive #2
			local wDown2 = mustWorld(DungeonRuntimeDomain.markPlayerDownedInBoss(wRev1, data, 1, 40))
			local wRev2 = mustWorld(DungeonRuntimeDomain.revivePlayerInDungeon(wDown2, data, 1, false, 50))
			assert.equal((wRev2.floors[1].revivesUsedByUserId or {})[1], 2)

			-- Down #3: blocked without Monthly Boost, succeeds immediately after cooldown with Monthly Boost
			local wDown3 = mustWorld(DungeonRuntimeDomain.markPlayerDownedInBoss(wRev2, data, 1, 60))
			local noFreeOk, noFreeReason = DungeonRuntimeDomain.revivePlayerInDungeon(wDown3, data, 1, false, 70)
			assert.falsy(noFreeOk)
			assert.equal(noFreeReason, "NoRevivesLeft")
			local monthlyOk, monthlyRes = DungeonRuntimeDomain.revivePlayerInDungeon(wDown3, data, 1, true, 70)
			assert.truthy(monthlyOk)
			local wRev3 = monthlyRes :: DungeonRuntimeDomain.DungeonWorldState
			assert.equal((wRev3.floors[1].revivesUsedByUserId or {})[1], 3)

			-- Down #4: immediate Revive Outside before 10s cooldown resets boss and clears revive counter
			local wDown4 = mustWorld(DungeonRuntimeDomain.markPlayerDownedInBoss(wRev3, data, 1, 80))
			local outOk, outRes = DungeonRuntimeDomain.revivePlayerOutside(wDown4, data, 1, 81)
			assert.truthy(outOk)
			local wOut = outRes :: DungeonRuntimeDomain.DungeonWorldState
			assert.falsy(wOut.floors[1].session.bossEncounterActive)
			assert.equal(wOut.floors[1].bossResetSeq, 1)
			assert.equal((wOut.floors[1].revivesUsedByUserId or {})[1], nil)
			assert.equal(wOut.floors[1].bossTimerExpiresAt, nil)
		end
	)

	t.test("AFK downed player auto-exits after cooldown+timeout and resets empty boss", function()
		local empty = DungeonRuntimeDomain.createWorld(data)
		local w0 = mustWorld(DungeonRuntimeDomain.createInstance(empty, data, 1, 1, 1, 10, 0))
		local w1 = mustWorld(DungeonRuntimeDomain.enterBossZone(w0, data, 1, 1))
		local w2, _ = DungeonRuntimeDomain.stepFloor(w1, data, 1, 10, 0.05, {
			{ userId = 1, distance = 12, alive = true },
		}, zeroRng)
		local wDown = mustWorld(DungeonRuntimeDomain.markPlayerDownedInBoss(w2, data, 1, 20))
		-- At t=59 (20 + 10 + 29): still downed
		local wStill, evStill = DungeonRuntimeDomain.stepFloor(wDown, data, 1, 59, 0.05, {
			{ userId = 1, distance = 12, alive = true },
		}, zeroRng)
		assert.equal(findEvent(evStill, "PlayerAutoRevivedOutside"), nil)
		assert.truthy(wStill.floors[1].session.bossEncounterActive)

		-- At t=60 (20 + 10 + 30): auto outside + boss reset
		local wAuto, evAuto = DungeonRuntimeDomain.stepFloor(wStill, data, 1, 60, 0.05, {
			{ userId = 1, distance = 12, alive = true },
		}, zeroRng)
		local autoEv = findEvent(evAuto, "PlayerAutoRevivedOutside")
		assert.truthy(autoEv ~= nil)
		assert.equal(autoEv.targetUserId, 1)
		assert.truthy(findEvent(evAuto, "BossReset") ~= nil)
		assert.falsy(wAuto.floors[1].session.bossEncounterActive)
	end)

	t.test("Boss 3-minute timer expires, ejects all arena players, resets boss, and skips Tutorial", function()
		-- 1) Standard B1F timer expiry
		local empty = DungeonRuntimeDomain.createWorld(data)
		local w0 = mustWorld(DungeonRuntimeDomain.createInstance(empty, data, 1, 1, 2, 10, 0, "Party", 5))
		local w1 = mustWorld(DungeonRuntimeDomain.joinInstance(w0, data, 2, 1, 10, 1, 5))
		local w2 = mustWorld(DungeonRuntimeDomain.enterBossZone(w1, data, 1, 2))
		local w3 = mustWorld(DungeonRuntimeDomain.enterBossZone(w2, data, 2, 2))
		local w4, ev4 = DungeonRuntimeDomain.stepFloor(w3, data, 1, 10, 0.05, {
			{ userId = 1, distance = 12, alive = true },
			{ userId = 2, distance = 15, alive = true },
		}, zeroRng)
		assert.truthy(findEvent(ev4, "BossTimerStarted") ~= nil)
		assert.equal(w4.floors[1].bossTimerExpiresAt, 190)

		-- Down player 2 shortly before timer expiry -> both 1 (alive) and 2 (downed) ejected & boss reset
		local w5 = mustWorld(DungeonRuntimeDomain.markPlayerDownedInBoss(w4, data, 2, 175))
		local wExp, evExp = DungeonRuntimeDomain.stepFloor(w5, data, 1, 190, 0.05, {
			{ userId = 1, distance = 12, alive = true },
			{ userId = 2, distance = 15, alive = true },
		}, zeroRng)
		local expEv = findEvent(evExp, "BossTimerExpired")
		assert.truthy(expEv ~= nil)
		assert.equal(#(expEv.ejectedUserIds or {}), 2)
		assert.falsy(wExp.floors[1].session.bossEncounterActive)
		assert.falsy(wExp.floors[1].session.barrierActive)
		assert.equal(wExp.floors[1].bossTimerExpiresAt, nil)
		assert.equal(wExp.floors[1].bossResetSeq, 1)

		-- 2) Downed participant still receives Boss Clear rewards
		local p0 = mustWorld(DungeonRuntimeDomain.enterBossZone(wExp, data, 1, 200))
		local p1 = mustWorld(DungeonRuntimeDomain.enterBossZone(p0, data, 2, 200))
		local p2, _ = DungeonRuntimeDomain.stepFloor(p1, data, 1, 210, 0.05, {
			{ userId = 1, distance = 12, alive = true },
			{ userId = 2, distance = 15, alive = true },
		}, zeroRng)
		local p3 = mustWorld(DungeonRuntimeDomain.markPlayerDownedInBoss(p2, data, 2, 215))
		local killOutcome = DungeonRuntimeDomain.applyBossHit(p3, data, {
			userId = 1,
			damage = 9999999,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, 216)
		assert.truthy(killOutcome.bossKilled)
		assert.equal(#killOutcome.participantUserIds, 2)
		assert.equal((killOutcome.nextWorld.floors[1].downedPlayers or {})[2], nil)

		-- 3) Tutorial excludes both revive and 3-minute timer
		local tut = mustWorld(DungeonRuntimeDomain.createTutorialInstance(empty, data, 99, 1, 0))
		local tutIn = mustWorld(DungeonRuntimeDomain.enterBossZone(tut, data, 99, 1))
		local tutStep, tutEv = DungeonRuntimeDomain.stepFloor(tutIn, data, 99, 10, 0.05, {
			{ userId = 99, distance = 12, alive = true },
		}, zeroRng)
		assert.equal(findEvent(tutEv, "BossTimerStarted"), nil)
		assert.equal(tutStep.floors[99].bossTimerExpiresAt, nil)
		local tutDownOk, tutDownReason = DungeonRuntimeDomain.markPlayerDownedInBoss(tutStep, data, 99, 12)
		assert.falsy(tutDownOk)
		assert.equal(tutDownReason, "TutorialExcluded")
	end)
end
