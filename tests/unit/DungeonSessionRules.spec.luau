--!strict

local DungeonSessionRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonSessionRules")

local HP = {
	[1] = 1,
	[2] = 1.7,
	[3] = 2.4,
	[4] = 3.2,
}

local function mustState(result: any): any
	if type(result) ~= "table" then
		error("expected session state, got " .. tostring(result), 2)
	end
	return result
end

return function(t: any)
	local assert = t.assert

	t.test("stacks floors 500 studs apart", function()
		assert.equal(DungeonSessionRules.getFloorOriginY(1), -500)
		assert.equal(DungeonSessionRules.getFloorOriginY(15), -7500)
		assert.equal(DungeonSessionRules.getFloorOriginY(2, 100), -200)
	end)

	t.test("scales field HP up immediately and down only after the delay", function()
		local session = DungeonSessionRules.createSession(1, 4, 10, 1000, 4500)
		local first = mustState(DungeonSessionRules.joinDungeon(session, 1, 0, HP))
		assert.falsy(session.dungeonPlayers[1])
		assert.near(first.fieldMobScaling.maxHp, 1000)
		first.fieldMobScaling.currentHp = 400

		local second = mustState(DungeonSessionRules.joinDungeon(first, 2, 0, HP))
		assert.near(second.fieldMobScaling.maxHp, 1700)
		assert.near(second.fieldMobScaling.currentHp, 680)
		assert.equal(second.fieldMobScaling.effectivePlayerCount, 2)
		assert.equal(first.fieldMobScaling.maxHp, 1000)
		assert.equal(second.fieldMobScaling.pendingScaleDown, nil)

		local left = DungeonSessionRules.leaveDungeon(second, 2, 0, HP)
		assert.near(left.fieldMobScaling.maxHp, 1700)
		assert.near(left.fieldMobScaling.currentHp, 680)
		assert.truthy(left.fieldMobScaling.pendingScaleDown ~= nil)
		assert.equal(left.fieldMobScaling.pendingScaleDown.targetCount, 1)
		assert.equal(left.fieldMobScaling.pendingScaleDown.applyAt, 10)

		local early = DungeonSessionRules.tick(left, 9.9, HP)
		assert.near(early.fieldMobScaling.maxHp, 1700)
		assert.near(early.fieldMobScaling.currentHp, 680)
		local late = DungeonSessionRules.tick(left, 10, HP)
		assert.near(late.fieldMobScaling.maxHp, 1000)
		assert.near(late.fieldMobScaling.currentHp, 400)
		assert.equal(late.fieldMobScaling.pendingScaleDown, nil)
		assert.equal(late.fieldMobScaling.effectivePlayerCount, 1)
		assert.near(left.fieldMobScaling.maxHp, 1700)
	end)

	t.test("cancels a pending scale-down when another player joins", function()
		local session = DungeonSessionRules.createSession(3, 4, 10, 1000, 4500)
		local first = mustState(DungeonSessionRules.joinDungeon(session, 1, 0, HP))
		local second = mustState(DungeonSessionRules.joinDungeon(first, 2, 0, HP))
		local left = DungeonSessionRules.leaveDungeon(second, 2, 0, HP)
		local rejoined = mustState(DungeonSessionRules.joinDungeon(left, 3, 5, HP))
		assert.equal(rejoined.fieldMobScaling.pendingScaleDown, nil)
		assert.equal(rejoined.fieldMobScaling.effectivePlayerCount, 2)
		local later = DungeonSessionRules.tick(rejoined, 10, HP)
		assert.near(later.fieldMobScaling.maxHp, 1700)
	end)

	t.test("scales the boss only from players inside the boss zone", function()
		local session = DungeonSessionRules.createSession(1, 4, 10, 1000, 1000)
		local state = session
		for userId = 1, 4 do
			state = mustState(DungeonSessionRules.joinDungeon(state, userId, 0, HP))
		end
		assert.near(state.fieldMobScaling.maxHp, 3200)
		assert.near(state.bossScaling.maxHp, 1000)
		assert.equal(DungeonSessionRules.joinDungeon(state, 5, 0, HP), "DungeonFull")

		local oneBoss = mustState(DungeonSessionRules.enterBossZone(state, 1, 0, HP))
		assert.near(oneBoss.bossScaling.maxHp, 1000)
		assert.near(oneBoss.fieldMobScaling.maxHp, 3200)
		oneBoss.bossScaling.currentHp = 500
		local twoBoss = mustState(DungeonSessionRules.enterBossZone(oneBoss, 2, 0, HP))
		assert.near(twoBoss.bossScaling.maxHp, 1700)
		assert.near(twoBoss.bossScaling.currentHp, 850)
		assert.near(twoBoss.fieldMobScaling.maxHp, 3200)
		assert.equal(DungeonSessionRules.enterBossZone(session, 9, 0, HP), "NotInDungeon")
	end)

	t.test("locks the arena and routes death to the matching entrance", function()
		local session = DungeonSessionRules.createSession(2, 4, 10, 800, 2000)
		local emptyOk, emptyReason = DungeonSessionRules.startBossEncounter(session)
		assert.falsy(emptyOk)
		assert.equal(emptyReason, "NoPlayersInBossZone")

		local first = mustState(DungeonSessionRules.joinDungeon(session, 10, 0, HP))
		local second = mustState(DungeonSessionRules.joinDungeon(first, 11, 0, HP))
		local third = mustState(DungeonSessionRules.joinDungeon(second, 12, 0, HP))
		local zone = mustState(DungeonSessionRules.enterBossZone(third, 10, 0, HP))
		zone = mustState(DungeonSessionRules.enterBossZone(zone, 11, 0, HP))
		zone.bossScaling.currentHp = 500

		local startedOk, started = DungeonSessionRules.startBossEncounter(zone)
		assert.truthy(startedOk)
		assert.truthy(started.barrierActive)
		assert.truthy(started.bossEncounterActive)
		assert.truthy(started.encounterParticipants ~= started.bossZonePlayers)
		assert.truthy(started.encounterParticipants[10])
		assert.falsy(started.encounterParticipants[12])
		assert.equal(DungeonSessionRules.enterBossZone(started, 12, 1, HP), "BarrierLocked")
		assert.equal(DungeonSessionRules.leaveBossZone(started, 10, 1, HP), "BarrierLocked")
		assert.truthy(started.bossZonePlayers[10])

		local fieldDead, fieldDest = DungeonSessionRules.onPlayerDeath(started, 12, 1, HP)
		assert.equal(fieldDest, "DungeonEntrance")
		assert.truthy(fieldDead.dungeonPlayers[12])
		assert.truthy(fieldDead.barrierActive)
		assert.near(fieldDead.bossScaling.currentHp, 500)

		local oneDead, bossDest = DungeonSessionRules.onPlayerDeath(started, 10, 2, HP)
		assert.equal(bossDest, "BossEntrance")
		assert.falsy(oneDead.bossZonePlayers[10])
		assert.falsy(oneDead.encounterParticipants[10])
		assert.truthy(oneDead.barrierActive)
		assert.truthy(oneDead.dungeonPlayers[10])
		assert.near(oneDead.bossScaling.currentHp, 500)

		local wiped, wipedDest = DungeonSessionRules.onPlayerDeath(oneDead, 11, 2, HP)
		assert.equal(wipedDest, "BossEntrance")
		assert.falsy(wiped.barrierActive)
		assert.falsy(wiped.bossEncounterActive)
		assert.equal(wiped.bossZonePlayers[11], nil)
		assert.near(wiped.bossScaling.baseMaxHp, 2000)
		assert.near(wiped.bossScaling.maxHp, 2000)
		assert.near(wiped.bossScaling.currentHp, 2000)
		assert.equal(wiped.bossScaling.effectivePlayerCount, 1)
		assert.equal(wiped.bossScaling.pendingScaleDown, nil)

		local outsideAgain, outsideDest = DungeonSessionRules.onPlayerDeath(wiped, 10, 3, HP)
		assert.equal(outsideDest, "DungeonEntrance")
		assert.equal(outsideAgain.barrierActive, false)
	end)

	t.test("resets boss scaling to 1P immediately when the boss zone empties", function()
		local session = DungeonSessionRules.createSession(1, 4, 10, 800, 2000)
		local first = mustState(DungeonSessionRules.joinDungeon(session, 10, 0, HP))
		local second = mustState(DungeonSessionRules.joinDungeon(first, 11, 0, HP))
		local zone = mustState(DungeonSessionRules.enterBossZone(second, 10, 0, HP))
		zone = mustState(DungeonSessionRules.enterBossZone(zone, 11, 0, HP))
		zone.bossScaling.currentHp = 500
		assert.near(zone.bossScaling.maxHp, 3400)

		local oneLeft = mustState(DungeonSessionRules.leaveBossZone(zone, 10, 1, HP))
		assert.truthy(oneLeft.bossScaling.pendingScaleDown ~= nil)
		assert.equal(oneLeft.bossScaling.pendingScaleDown.targetCount, 1)
		assert.near(oneLeft.bossScaling.maxHp, 3400)
		assert.near(oneLeft.bossScaling.currentHp, 500)

		local emptied = mustState(DungeonSessionRules.leaveBossZone(oneLeft, 11, 2, HP))
		assert.falsy(emptied.barrierActive)
		assert.falsy(emptied.bossEncounterActive)
		assert.equal(next(emptied.bossZonePlayers), nil)
		assert.equal(emptied.bossScaling.pendingScaleDown, nil)
		assert.equal(emptied.bossScaling.effectivePlayerCount, 1)
		assert.near(emptied.bossScaling.baseMaxHp, 2000)
		assert.near(emptied.bossScaling.maxHp, 2000)
		assert.near(emptied.bossScaling.currentHp, 2000)
	end)

	t.test("gates dungeon floors to highestClearedFloor plus one", function()
		assert.truthy(DungeonSessionRules.canAccessFloor(1, 0))
		assert.falsy(DungeonSessionRules.canAccessFloor(2, 0))
		assert.truthy(DungeonSessionRules.canAccessFloor(2, 1))
		assert.falsy(DungeonSessionRules.canAccessFloor(6, 4))
		assert.truthy(DungeonSessionRules.canAccessFloor(15, 14))
		assert.falsy(DungeonSessionRules.canAccessFloor(16, 15))
		assert.falsy(DungeonSessionRules.canAccessFloor(0 / 0, 3))
	end)
end
