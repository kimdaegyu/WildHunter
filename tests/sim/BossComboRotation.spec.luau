--!strict
-- Repeated N11-N15/N19 exchanges: eligibility, step cooldowns, recovery, signatures, and cleanup.

local fs = require("@lune/fs")
local BossNeutralComboRules = require("../../src/ReplicatedStorage/Shared/Rules/BossNeutralComboRules")
local BossSignatureBudgetRules = require("../../src/ReplicatedStorage/Shared/Rules/BossSignatureBudgetRules")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonRuntimeDomain = require("../../src/ServerScriptService/Server/Domain/DungeonRuntimeDomain")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	return CsvParser.parseRows(fs.readFile(TABLE_ROOT .. fileName) :: string)
end

local function continueRng(): number
	return 0.1
end

return function(t: any)
	local assert = t.assert
	local loaded = DungeonTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	})

	local function startFloorEncounter(
		floorNumber: number,
		clearSignatures: boolean
	): DungeonRuntimeDomain.DungeonWorldState
		local world = DungeonRuntimeDomain.createWorld(loaded)
		local ok1, w1 = DungeonRuntimeDomain.enterFloor(world, loaded, 1, floorNumber, 10, 0, nil, floorNumber)
		assert.equal(ok1, true)
		local ok2, w2 = DungeonRuntimeDomain.enterBossZone(w1 :: DungeonRuntimeDomain.DungeonWorldState, loaded, 1, 0)
		assert.equal(ok2, true)
		local w = w2 :: DungeonRuntimeDomain.DungeonWorldState
		local floor = w.floors[1]
		floor.bossIntroFreezeUntil = nil
		floor.signatureBudget = BossSignatureBudgetRules.onEncounterStart(floor.signatureBudget)
		if clearSignatures then
			floor.signatureBudget = BossSignatureBudgetRules.clearPending(floor.signatureBudget)
		end
		floor.session.bossEncounterActive = true
		floor.session.barrierActive = true
		floor.session.encounterParticipants[1] = true
		return w
	end

	local function stepOnce(
		world: DungeonRuntimeDomain.DungeonWorldState,
		now: number,
		distance: number,
		alive: boolean?
	): (DungeonRuntimeDomain.DungeonWorldState, { any })
		return DungeonRuntimeDomain.stepFloor(world, loaded, 1, now, 0.05, {
			{ userId = 1, distance = distance, alive = alive ~= false },
		}, continueRng)
	end

	local function patternByCode(monsterId: number, code: string): any
		for _, pattern in loaded.bossPatternsByMonsterId[monsterId] or {} do
			if pattern.patternCode == code then
				return pattern
			end
		end
		error("missing pattern " .. tostring(monsterId) .. " " .. code, 2)
	end

	local function finishToIdle(
		world: DungeonRuntimeDomain.DungeonWorldState,
		now: number,
		distance: number
	): (DungeonRuntimeDomain.DungeonWorldState, number)
		local current = world
		local clock = now
		local sawRecovery = false
		for _ = 1, 800 do
			clock += 0.05
			local nextWorld, events = stepOnce(current, clock, distance, true)
			for _, ev in events do
				assert.truthy(ev.kind ~= "PatternStarted", "no new attack through recovery")
			end
			current = nextWorld
			local floor = current.floors[1]
			if floor.boss.phase == "Recovery" then
				sawRecovery = true
			end
			if floor.boss.phase == "Idle" and floor.boss.activePattern == nil then
				assert.truthy(sawRecovery, "must actually enter recovery")
				assert.equal(floor.activeComboSteps, nil)
				assert.equal(floor.activeComboRecoverySec, nil)
				return current, clock
			end
		end
		error("combo did not return to Idle", 2)
	end

	t.test("sheet-driven floors select or deny the six added combos at the specified ranges", function()
		local cases = {
			{ floor = 4, dist = 16, enraged = false, broken = false, want = nil, label = "B4 calm" },
			{ floor = 4, dist = 16, enraged = true, broken = false, want = "N12", label = "B4 enraged" },
			{ floor = 4, dist = 16, enraged = true, broken = true, want = nil, label = "B4 broken tail" },
			{ floor = 9, dist = 10, enraged = false, broken = false, want = "N14", label = "B9 close" },
			{ floor = 9, dist = 16, enraged = false, broken = false, want = "N12", label = "B9 mid" },
			{ floor = 6, dist = 10, enraged = false, broken = false, want = "N11", label = "B6 close" },
			{ floor = 6, dist = 23, enraged = false, broken = false, want = "N15", label = "B6 far" },
			{ floor = 14, dist = 10, enraged = false, broken = false, want = "N19", label = "B14 close" },
			{ floor = 14, dist = 23, enraged = false, broken = false, want = "N15", label = "B14 far" },
			{ floor = 1, dist = 10, enraged = false, broken = false, want = "N13", label = "B1" },
			{ floor = 11, dist = 10, enraged = false, broken = false, want = "N11", label = "B11" },
			{ floor = 13, dist = 10, enraged = false, broken = false, want = "N19", label = "B13" },
		}
		for _, case in cases do
			local world = startFloorEncounter(case.floor, true)
			local floor = world.floors[1]
			floor.boss.isEnraged = case.enraged
			if case.broken then
				floor.boss.parts.Tail.broken = true
				floor.boss.parts.Tail.accumulated = floor.boss.parts.Tail.threshold
			end
			local beforeConsumed = if floor.signatureBudget ~= nil then floor.signatureBudget.consumedCount else 0
			local stepped = select(1, stepOnce(world, 1.0, case.dist, true))
			local live = stepped.floors[1]
			if case.want == nil then
				assert.equal(live.activeComboCode, nil, case.label .. " blocked")
				if case.floor == 4 then
					assert.truthy(live.activeComboCode ~= "N12", case.label .. " denies N12")
				end
			else
				assert.equal(live.activeComboCode, case.want, case.label)
				assert.truthy(live.activeComboSteps ~= nil and #live.activeComboSteps >= 2, case.label .. " steps")
				local definition = BossNeutralComboRules.getDefinition(case.want)
				assert.truthy(definition ~= nil, case.want)
				assert.deepEqual(live.activeComboSteps, (definition :: any).steps, case.label .. " sheet steps")
			end
			local afterConsumed = if live.signatureBudget ~= nil then live.signatureBudget.consumedCount else 0
			assert.equal(afterConsumed, beforeConsumed, case.label .. " signature budget unchanged")
		end
	end)

	t.test("combo step cooldowns exclude the exchange until expiry and recovery blocks a second start", function()
		local cases = {
			{ floor = 1, dist = 10, combo = "N13", enraged = false },
			{ floor = 4, dist = 16, combo = "N12", enraged = true },
			{ floor = 6, dist = 10, combo = "N11", enraged = false },
			{ floor = 6, dist = 23, combo = "N15", enraged = false },
			{ floor = 9, dist = 10, combo = "N14", enraged = false },
			{ floor = 9, dist = 16, combo = "N12", enraged = false },
			{ floor = 11, dist = 10, combo = "N11", enraged = false },
			{ floor = 13, dist = 10, combo = "N19", enraged = false },
			{ floor = 14, dist = 10, combo = "N19", enraged = false },
			{ floor = 14, dist = 23, combo = "N15", enraged = false },
		}
		for _, case in cases do
			local monsterId = loaded.floorsByNumber[case.floor].bossMonsterId
			local definition = BossNeutralComboRules.getDefinition(case.combo)
			assert.truthy(definition ~= nil, case.combo)
			-- Probe each step independently from the same fresh snapshot, including exact expiry.
			for _, stepCode in (definition :: any).steps do
				local coolingWorld = startFloorEncounter(case.floor, true)
				coolingWorld.floors[1].boss.isEnraged = case.enraged
				local stepPat = patternByCode(monsterId, stepCode)
				local seededUntil = 5
				coolingWorld.floors[1].patternCooldownUntil[stepPat.id] = seededUntil
				local deniedSeed = stepOnce(coolingWorld, seededUntil - 0.01, case.dist)
				assert.truthy(
					deniedSeed.floors[1].activeComboCode ~= case.combo,
					case.combo .. " blocked by " .. stepCode
				)
				local afterSeed = stepOnce(coolingWorld, seededUntil, case.dist)
				assert.equal(
					afterSeed.floors[1].activeComboCode,
					case.combo,
					case.combo .. " at expiry of " .. stepCode
				)
			end

			local world = startFloorEncounter(case.floor, true)
			world.floors[1].boss.isEnraged = case.enraged
			local started, startEvents = stepOnce(world, 1.0, case.dist, true)
			local floor = started.floors[1]
			assert.equal(floor.activeComboCode, case.combo, case.combo .. " starts")
			local startCount = 0
			for _, ev in startEvents do
				if ev.kind == "PatternStarted" then
					startCount += 1
				end
			end
			assert.equal(startCount, 1, case.combo .. " starts once")

			local latestCooldown = 1.0
			for _, stepCode in floor.activeComboSteps :: { string } do
				local stepPat = patternByCode(monsterId, stepCode)
				if stepPat.cooldownSec ~= nil and stepPat.cooldownSec > 0 then
					local untilTime = floor.patternCooldownUntil[stepPat.id]
					assert.truthy(
						untilTime ~= nil and math.abs(untilTime - (1.0 + stepPat.cooldownSec)) < 1e-8,
						case.combo .. " " .. stepCode .. " cooldown armed"
					)
					if untilTime > latestCooldown then
						latestCooldown = untilTime
					end
				end
			end

			local idleWorld, idleAt = finishToIdle(started, 1.0, case.dist)
			local idleFloor = idleWorld.floors[1]
			assert.equal(idleFloor.activeComboCode, nil, case.combo .. " clears after recovery")
			local readyAt = idleFloor.nextPatternAllowedAt
			assert.truthy(readyAt ~= nil and readyAt > idleAt, case.combo .. " post-recovery wait")
			local blockedWorld = stepOnce(idleWorld, (readyAt :: number) - 0.01, case.dist)
			assert.equal(blockedWorld.floors[1].boss.activePattern, nil, case.combo .. " waits through idle interval")
			assert.equal(blockedWorld.floors[1].activeComboCode, nil)
			-- Resume the actual world at the next eligible decision. Never rewind or erase a timer.
			local resumeAt = math.max(readyAt :: number, latestCooldown)
			local resumed, events = stepOnce(blockedWorld, resumeAt, case.dist)
			assert.equal(resumed.floors[1].activeComboCode, case.combo, case.combo .. " recurs after both timers")
			assert.equal(resumed.floors[1].signatureBudget.consumedCount, 0)
			local starts = 0
			for _, ev in events do
				if ev.kind == "PatternStarted" and ev.patternCode == case.combo then
					starts += 1
				end
			end
			assert.equal(starts, 1, case.combo .. " repeats once")
		end
	end)

	t.test("a ready HP signature takes the exchange and combos do not spend signature slots", function()
		local world = startFloorEncounter(1, false)
		local started = select(1, stepOnce(world, 1.0, 10, true))
		assert.equal(started.floors[1].activeComboCode, "N13")
		assert.equal(started.floors[1].signatureBudget.consumedCount, 0, "combo does not consume a signature slot")

		local idleWorld, idleAt = finishToIdle(started, 1.0, 10)
		local hpDrop = DungeonRuntimeDomain.applyBossHit(idleWorld, loaded, {
			userId = 1,
			damage = idleWorld.floors[1].boss.maxHp * 0.45,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, idleAt + 0.01)
		assert.equal(hpDrop.accepted, true)
		local pending = hpDrop.nextWorld.floors[1].signatureBudget.pendingSlot
		assert.truthy(pending ~= nil and pending.patternCode == "P010", "B1 signature arms at 60% HP")
		-- The HP drop also causes flinch. Advance the FSM instead of overwriting its phase.
		local current = hpDrop.nextWorld
		local clock = idleAt + 0.01
		local readyAt = current.floors[1].nextPatternAllowedAt :: number
		assert.equal(current.floors[1].boss.phase, "Flinch")
		local fired = 0
		for _ = 1, 80 do
			local before = current.floors[1]
			local canAct = before.boss.phase == "Idle" and clock + 0.05 >= readyAt
			clock += 0.05
			local nextWorld, events = stepOnce(current, clock, 10, true)
			local live = nextWorld.floors[1]
			assert.equal(live.activeComboCode, nil, "signature boundary blocks N13")
			for _, ev in events do
				if ev.kind == "PatternStarted" then
					assert.equal(ev.patternCode, "P010", "first attack after flinch")
					assert.truthy(clock >= readyAt and live.boss.phase ~= "Flinch")
					fired += 1
				end
			end
			if fired > 0 then
				assert.equal(live.signatureBudget.consumedCount, 1)
				assert.equal(live.signatureBudget.pendingSlot, nil)
				break
			end
			assert.truthy(not canAct, "P010 must fire at the first ready boundary")
			assert.equal(live.signatureBudget.consumedCount, 0)
			assert.equal(live.signatureBudget.pendingSlot.patternCode, "P010")
			current = nextWorld
		end
		assert.equal(fired, 1, "P010 fires once")
	end)

	t.test("target loss and encounter reset clear active combo steps", function()
		local world = startFloorEncounter(1, true)
		local started = select(
			1,
			DungeonRuntimeDomain.stepFloor(world, loaded, 1, 1.0, 0.02, {
				{ userId = 1, distance = 10, alive = true },
			}, continueRng)
		)
		assert.equal(started.floors[1].activeComboCode, "N13")
		assert.truthy(started.floors[1].activeComboSteps ~= nil)

		local lost, lostEvents = DungeonRuntimeDomain.stepFloor(started, loaded, 1, 1.03, 0.02, {
			{ userId = 1, distance = 10, alive = false },
			{ userId = 2, distance = 20, alive = true },
		}, continueRng)
		assert.equal(lost.floors[1].activeComboCode, nil, "target loss clears combo code")
		assert.equal(lost.floors[1].activeComboSteps, nil, "target loss clears combo steps")
		local sawCancel = false
		for _, ev in lostEvents do
			if ev.kind == "PatternCancelled" and ev.comboCancelReason == "TargetLost" then
				sawCancel = true
			end
		end
		assert.truthy(started.floors[1].boss.facingLocked ~= true, "N13 pre-lock fixture")
		assert.truthy(sawCancel, "pre-lock target loss cancels N13")

		local resetWorld = startFloorEncounter(6, true)
		local comboWorld = select(1, stepOnce(resetWorld, 1.0, 10, true))
		assert.equal(comboWorld.floors[1].activeComboCode, "N11")
		assert.truthy(comboWorld.floors[1].activeComboSteps ~= nil)
		comboWorld.floors[1].bossTimerExpiresAt = 1.5
		local reset, resetEvents = stepOnce(comboWorld, 2.0, 10, true)
		local sawReset = false
		for _, ev in resetEvents do
			if ev.kind == "BossReset" then
				sawReset = true
			end
		end
		assert.truthy(sawReset)
		assert.equal(reset.floors[1].activeComboCode, nil, "reset clears combo code")
		assert.equal(reset.floors[1].activeComboSteps, nil, "reset leaves no stale combo steps")
	end)
end
