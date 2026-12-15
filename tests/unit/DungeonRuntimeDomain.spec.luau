--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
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
		assert.equal(floorState.boss.parts.Tail.threshold, 1125)
		assert.falsy(floorState.boss.parts.Tail.broken)
		assert.equal(floorState.session.fieldMobScaling.baseMaxHp, 120)

		local third = mustWorld(enter(DungeonRuntimeDomain.createWorld(data), 3, 3, 3, 0))
		assert.equal(third.floors[3].session.fieldMobScaling.baseMaxHp, 240)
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

	t.test("rejects low hunter levels, full rooms, unknown floors, and double entry", function()
		local empty = DungeonRuntimeDomain.createWorld(data)
		local before = clone(empty)
		local lowOk, lowReason = enter(empty, 1, 5, 4, 0)
		assert.falsy(lowOk)
		assert.equal(lowReason, "HunterLevelTooLow")
		local invalidOk, invalidReason = enter(empty, 1, 16, 99, 0)
		assert.falsy(invalidOk)
		assert.equal(invalidReason, "InvalidFloor")
		assert.equal(select(2, enter(empty, 1, 0, 99, 0)), "InvalidFloor")
		assertUntouched(empty, before)

		local allowed = mustWorld(enter(empty, 1, 5, 5, 0))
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
		local moved = mustWorld(enter(left, 1, 2, 2, 1))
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

	t.test("locks the arena on entry and keeps outsiders and participants inside", function()
		local entered = mustWorld(enter(DungeonRuntimeDomain.createWorld(data), 1, 1, 1, 0))
		local zoned = mustWorld(DungeonRuntimeDomain.enterBossZone(entered, data, 1, 0))
		assert.truthy(zoned.floors[1].session.barrierActive)
		assert.truthy(zoned.floors[1].session.bossEncounterActive)
		assert.truthy(zoned.floors[1].session.encounterParticipants[1])
		assert.equal(zoned.floors[1].boss.phase, "Idle")
		assert.equal(zoned.floors[1].boss.hp, 4500)

		local withSecond = mustWorld(enter(zoned, 2, 1, 1, 0))
		local blockedOk, blockedReason = DungeonRuntimeDomain.enterBossZone(withSecond, data, 2, 0)
		assert.falsy(blockedOk)
		assert.equal(blockedReason, "BarrierLocked")
		assert.falsy(withSecond.floors[1].session.bossZonePlayers[2])

		local outsideOk, outsideReason = DungeonRuntimeDomain.enterBossZone(entered, data, 9, 0)
		assert.falsy(outsideOk)
		assert.equal(outsideReason, "NotInDungeon")

		local leaveOk, leaveReason = DungeonRuntimeDomain.leaveBossZone(zoned, data, 1, 0)
		assert.falsy(leaveOk)
		assert.equal(leaveReason, "BarrierLocked")
		assert.truthy(zoned.floors[1].session.bossZonePlayers[1])
	end)

	t.test("scales boss HP up immediately and down 10 seconds after a death or leave", function()
		local fight = beginSolo(0)
		local killed = hit(fight, 1, 0, 10000000, 0, 0, 0, nil)
		assert.truthy(killed.bossKilled)
		assert.falsy(killed.nextWorld.floors[1].session.barrierActive)
		assert.truthy(killed.nextWorld.floors[1].session.bossZonePlayers[1])

		local respawned, respawnEvents = DungeonRuntimeDomain.stepFloor(killed.nextWorld, data, 1, 30, 0, {}, zeroRng)
		assert.equal(respawnEvents[1].kind, "BossRespawned")
		assert.equal(respawned.floors[1].boss.phase, "Idle")
		assert.equal(respawned.floors[1].boss.hp, 4500)
		assert.falsy(respawned.floors[1].session.bossEncounterActive)
		respawned.floors[1].boss.hp = 2250
		respawned.floors[1].session.bossScaling.currentHp = 2250

		local joined = mustWorld(enter(respawned, 2, 1, 1, 1000))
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
		assert.truthy(scaled.floors[1].session.barrierActive)
		assert.truthy(scaled.floors[1].session.encounterParticipants[1])
		assert.truthy(scaled.floors[1].session.encounterParticipants[2])

		local lockedOk, lockedReason = DungeonRuntimeDomain.enterBossZone(scaled, data, 3, 1000)
		assert.falsy(lockedOk)
		assert.equal(lockedReason, "BarrierLocked")
		local stayOk, stayReason = DungeonRuntimeDomain.leaveBossZone(scaled, data, 2, 1000)
		assert.falsy(stayOk)
		assert.equal(stayReason, "BarrierLocked")

		local dead, destination = DungeonRuntimeDomain.onPlayerDeath(scaled, data, 2, 1000)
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
		assert.equal(late.floors[1].boss.phase, "Idle")
		assert.near(dead.floors[1].boss.maxHp, 4500 * 1.7)

		local left = DungeonRuntimeDomain.leaveFloor(scaled, data, 2, 1000)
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

	t.test("applies all four damage channels, then respawns the boss on its timer", function()
		local fight = beginSolo(0)
		local before = clone(fight)
		local broken = hit(fight, 1, 1, 80, 250, 0, 1125, "Tail")
		assert.truthy(broken.accepted)
		assert.equal(broken.reason, nil)
		assert.equal(broken.appliedHpDamage, 88)
		assert.truthy(broken.triggeredStun)
		assert.falsy(broken.triggeredKnockdown)
		assert.equal(broken.brokenPartId, "Tail")
		assert.deepEqual(broken.breakRecipientUserIds, { 1 })
		assert.equal(broken.bonusDrop.itemId, 102)
		assert.equal(broken.bonusDrop.count, 2)
		assert.falsy(broken.bossKilled)
		assert.equal(broken.nextWorld.floors[1].boss.phase, "Stunned")
		assert.equal(broken.nextWorld.floors[1].boss.hp, 4412)
		assert.equal(broken.nextWorld.floors[1].session.bossScaling.currentHp, 4412)
		assert.equal(broken.nextWorld.floors[1].threatByUserId[1], 88)
		assert.truthy(broken.nextWorld.floors[1].boss.parts.Tail.broken)
		assertUntouched(fight, before)

		local toppled = hit(broken.nextWorld, 1, 2, 0, 0, 320, 0, nil)
		assert.truthy(toppled.triggeredKnockdown)
		assert.falsy(toppled.triggeredStun)
		assert.equal(toppled.nextWorld.floors[1].boss.phase, "KnockedDown")
		assert.equal(toppled.nextWorld.floors[1].threatByUserId[1], 88)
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
		assert.equal(killed.hunterExpReward, 350)
		assert.deepEqual(killed.participantUserIds, { 1, 2 })
		assert.equal(killed.nextWorld.floors[1].boss.phase, "Dead")
		assert.equal(killed.nextWorld.floors[1].boss.hp, 0)
		-- BossRespawnSec is 0 on the sheet, so the domain stamps respawn at the kill time until TASK-077.
		assert.equal(killed.nextWorld.floors[1].bossRespawnAt, 12)
		assert.falsy(killed.nextWorld.floors[1].session.barrierActive)
		assert.falsy(killed.nextWorld.floors[1].session.bossEncounterActive)
		assert.equal(next(killed.nextWorld.floors[1].session.encounterParticipants), nil)
		assert.truthy(killed.nextWorld.floors[1].session.dungeonPlayers[1])
		assert.truthy(killed.nextWorld.floors[1].session.bossZonePlayers[1])
		assert.equal(killed.nextWorld.playerFloor[1], 1)
		assert.equal(killed.nextWorld.floors[1].threatByUserId[1], 10099)

		local deadHit = hit(killed.nextWorld, 1, 13, 10, 0, 0, 0, nil)
		assert.falsy(deadHit.accepted)
		assert.equal(deadHit.reason, "BossDead")
		assert.equal(deadHit.appliedHpDamage, 0)
		local stranger = mustWorld(enter(killed.nextWorld, 4, 1, 1, 13))
		local refused = hit(stranger, 4, 13, 10, 0, 0, 0, nil)
		assert.equal(refused.reason, "BossDead")
		local missing = hit(fight, 99, 0, 10, 0, 0, 0, nil)
		assert.equal(missing.reason, "NotInDungeon")
		local bystander = mustWorld(enter(fight, 8, 1, 1, 0))
		local sidelined = hit(bystander, 8, 0, 10, 0, 0, 0, nil)
		assert.equal(sidelined.reason, "NotBossParticipant")

		local earlyWorld, earlyEvents = DungeonRuntimeDomain.stepFloor(killed.nextWorld, data, 1, 11.99, 0, {
			{ userId = 1, distance = 0, alive = true },
		}, zeroRng)
		assert.equal(#earlyEvents, 0)
		assert.equal(earlyWorld.floors[1].boss.phase, "Dead")
		assert.equal(earlyWorld.floors[1].bossRespawnAt, 12)

		local lateWorld, lateEvents = DungeonRuntimeDomain.stepFloor(killed.nextWorld, data, 1, 12, 0.5, {
			{ userId = 1, distance = 0, alive = true },
		}, zeroRng)
		assert.equal(#lateEvents, 1)
		assert.equal(lateEvents[1].kind, "BossRespawned")
		assert.equal(lateEvents[1].floor, 1)
		assert.equal(lateWorld.floors[1].boss.phase, "Idle")
		assert.equal(lateWorld.floors[1].boss.hp, 4500)
		assert.equal(lateWorld.floors[1].boss.maxHp, 4500)
		assert.falsy(lateWorld.floors[1].boss.parts.Tail.broken)
		assert.equal(lateWorld.floors[1].boss.parts.Tail.threshold, 1125)
		assert.equal(lateWorld.floors[1].boss.parts.Tail.accumulated, 0)
		assert.equal(lateWorld.floors[1].bossRespawnAt, nil)
		assert.equal(lateWorld.floors[1].session.bossScaling.currentHp, 4500)
		assert.falsy(lateWorld.floors[1].session.bossEncounterActive)

		local relocked = mustWorld(DungeonRuntimeDomain.enterBossZone(lateWorld, data, 1, 12))
		assert.truthy(relocked.floors[1].session.barrierActive)
		assert.truthy(relocked.floors[1].session.encounterParticipants[1])
	end)

	t.test("resets the boss when the last hunter dies in the zone or leaves the floor", function()
		local fight = beginSolo(0)
		local cracked = hit(fight, 1, 1, 100, 0, 0, 1125, "Tail")
		assert.equal(cracked.nextWorld.floors[1].boss.hp, 4390)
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
	end)

	t.test("picks a target and pattern, then fires hit markers on the pattern clock", function()
		local fight = beginSolo(0)
		fight.floors[1].threatByUserId[2] = 500
		local rolls = { 0.5, 0 }
		local index = 0
		local function rng(): number
			index += 1
			return rolls[index] or 0
		end
		local picked, pickedEvents = DungeonRuntimeDomain.stepFloor(fight, data, 1, 0, 0, {
			{ userId = 1, distance = 0, alive = true },
			{ userId = 2, distance = 14, alive = true },
		}, rng)
		assert.equal(#pickedEvents, 1)
		assert.equal(pickedEvents[1].kind, "PatternStarted")
		assert.equal(pickedEvents[1].patternCode, "ClawSwipe")
		assert.equal(pickedEvents[1].targetUserId, 2)
		assert.equal(picked.floors[1].bossTargetUserId, 2)
		assert.equal(picked.floors[1].boss.phase, "Telegraph")
		assert.equal(fight.floors[1].boss.phase, "Idle")

		local quiet, quietEvents = DungeonRuntimeDomain.stepFloor(beginSolo(0), data, 1, 0, 0, {
			{ userId = 1, distance = 0, alive = false },
		}, zeroRng)
		assert.equal(#quietEvents, 0)
		assert.equal(quiet.floors[1].boss.phase, "Idle")

		local started, startedEvents = DungeonRuntimeDomain.stepFloor(beginSolo(0), data, 1, 0, 0, {
			{ userId = 1, distance = 0, alive = true },
		}, zeroRng)
		assert.equal(startedEvents[1].kind, "PatternStarted")
		assert.equal(startedEvents[1].patternCode, "ClawSwipe")
		assert.equal(startedEvents[1].targetUserId, 1)
		assert.equal(started.floors[1].boss.phase, "Telegraph")
		assert.equal(started.floors[1].boss.phaseElapsed, 0)

		local holding, holdingEvents = DungeonRuntimeDomain.stepFloor(started, data, 1, 1, 0.99, {}, zeroRng)
		assert.equal(#holdingEvents, 0)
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
		fight.floors[1].session.encounterParticipants[2] = true
		local broken = hit(fight, 1, 1, 10, 0, 0, 1125, "Tail")
		assert.truthy(broken.accepted)
		assert.falsy(broken.bossKilled)
		assert.equal(broken.brokenPartId, "Tail")
		assert.deepEqual(broken.breakRecipientUserIds, { 1, 2 })
		assert.equal(broken.participantUserIds[1], nil)
		assert.truthy(broken.triggeredPartBreakStagger)
		assert.equal(broken.nextWorld.floors[1].boss.phase, "PartBreak")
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
			mustWorld(DungeonRuntimeDomain.createInstance(DungeonRuntimeDomain.createWorld(data), data, -1, 1, 2, 2, 0))
		assert.equal(created.floors[-1].originY, -500)
		assert.equal(created.floors[-1].floor, 2)
		assert.equal(created.floors[-1].entryMode, "Party")
		assert.equal(created.floors[-1].ownerUserId, -1)
		assert.equal(created.memberOwner[-1], -1)
		assert.equal(created.playerFloor[-1], 2)

		local joined = mustWorld(DungeonRuntimeDomain.joinInstance(created, data, -2, -1, 2, 0))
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
end
