--!strict

local fs = require("@lune/fs")
local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local DummyAutoTrainRules = require("../../src/ReplicatedStorage/Shared/Rules/DummyAutoTrainRules")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadTables()
	return {
		consts = readRows("ConstDataSheet.txt"),
		grades = readRows("GradeDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		eggs = readRows("EggDataSheet.txt"),
		facilities = readRows("FacilityUpgradeDataSheet.txt"),
	}
end

local function constOrFallback(rows: { { [string]: string } }, key: string, fallback: number): number
	for _, row in rows do
		if row.Key == key then
			return tonumber(row.Value) :: number
		end
	end
	return fallback
end

return function(t: any)
	local assert = t.assert
	local tables = loadTables()
	local config = IdleSessionDomain.buildConfig(tables)
	local autoConfig = DummyAutoTrainRules.defaultConfig()
	local dummyPos = { x = 10, y = 4, z = -6 }

	local function insidePos(): { x: number, y: number, z: number }
		return { x = dummyPos.x, y = dummyPos.y, z = dummyPos.z + 4.9 }
	end

	local function profile()
		return IdleSessionDomain.cloneProfile(DataConfig.default)
	end

	local function assertValid(value: any)
		local valid = DataConfig.check(value)
		assert.truthy(valid, "DataConfig.check")
	end

	local function near(actual: number, expected: number)
		assert.near(actual, expected, math.max(1e-6, math.abs(expected) * 1e-9))
	end

	local function refundGold(idleConfig, monsterId: number, gradeId: number): number
		local raw = idleConfig.pen.monsters[monsterId].penGoldPerSec
			* idleConfig.pen.grades[gradeId].penGoldMult
			* idleConfig.monsterDismantleGoldSec
		return BigNumberRules.clamp(raw)
	end

	local function uidsOf(list): { string }
		local uids: { string } = {}
		for _, entry in list do
			table.insert(uids, entry.uid)
		end
		return uids
	end

	local function fillEggQueue(source)
		local current = source
		for index = 1, config.pen.maxEggQueue do
			local placedOk, placed =
				IdleSessionDomain.placeEgg(current, config, config.starterEggId, "queue-" .. index, 1000)
			assert.truthy(placedOk)
			current = placed
		end
		return current
	end

	t.test("detects a strict 5-stud zone and rejects invalid coordinates", function()
		local origin = { x = 0, y = 2, z = 0 }
		assert.equal(DummyAutoTrainRules.isInsideZone({ x = 0, y = 2, z = 0 }, origin, 5), true)
		assert.equal(DummyAutoTrainRules.isInsideZone({ x = 4.999, y = 9, z = 0 }, origin, 5), true)
		assert.equal(DummyAutoTrainRules.isInsideZone({ x = 5, y = 2, z = 0 }, origin, 5), false)
		assert.equal(DummyAutoTrainRules.isInsideZone({ x = 3, y = 2, z = 4 }, origin, 5), false)
		assert.equal(DummyAutoTrainRules.isInsideZone({ x = 3, y = 80, z = 3.9 }, origin, 5), true)
		assert.equal(DummyAutoTrainRules.isInsideZone({ x = 0, y = math.huge, z = 0 }, origin, 5), false)
		assert.equal(DummyAutoTrainRules.isInsideZone({ x = 0 / 0, y = 0, z = 0 }, origin, 5), false)
		assert.equal(DummyAutoTrainRules.isInsideZone(origin, { x = math.huge, y = 0, z = 0 }, 5), false)
		assert.equal(DummyAutoTrainRules.isInsideZone(origin, origin, 0), false)
		assert.equal(DummyAutoTrainRules.isInsideZone(origin, origin, -1), false)
		assert.equal(DummyAutoTrainRules.isInsideZone(origin, origin, 0 / 0), false)
		assert.equal(DummyAutoTrainRules.isInsideZone(origin, origin, math.huge), false)
	end)

	t.test("places the Space exit 5 studs to the dummy's right at plot angles", function()
		local plots = {
			{ facing = { x = -1, z = 0 }, x = dummyPos.x, z = dummyPos.z - 5 },
			{ facing = { x = 0, z = -1 }, x = dummyPos.x + 5, z = dummyPos.z },
			{ facing = { x = 1, z = 0 }, x = dummyPos.x, z = dummyPos.z + 5 },
			{ facing = { x = 0, z = 1 }, x = dummyPos.x - 5, z = dummyPos.z },
		}
		for _, plot in plots do
			local right = DummyAutoTrainRules.computeRightVector(plot.facing)
			local exitPos = DummyAutoTrainRules.computeExitPosition(dummyPos, plot.facing, 5)
			assert.equal(exitPos.x, plot.x)
			assert.equal(exitPos.y, dummyPos.y)
			assert.equal(exitPos.z, plot.z)
			assert.equal(DummyAutoTrainRules.isInsideZone(exitPos, dummyPos, 5), false)
			local dx = exitPos.x - dummyPos.x
			local dz = exitPos.z - dummyPos.z
			near(dx, right.x * 5)
			near(dz, right.z * 5)
		end

		local specFacing = { x = 0, z = -1 }
		local specExit = DummyAutoTrainRules.computeExitPosition(dummyPos, specFacing, 5)
		assert.equal(specExit.x, dummyPos.x + 5)
		assert.equal(specExit.y, dummyPos.y)
		assert.equal(specExit.z, dummyPos.z)

		local scaled = DummyAutoTrainRules.computeRightVector({ x = 0, z = -4 })
		assert.equal(scaled.x, 1)
		assert.equal(scaled.z, 0)

		local diagonal = DummyAutoTrainRules.computeRightVector({ x = 3, z = 4 })
		near(diagonal.x, -0.8)
		near(diagonal.z, 0.6)
		near(diagonal.x * 3 + diagonal.z * 4, 0)

		local fallback = DummyAutoTrainRules.computeRightVector({ x = 0, z = 0 })
		assert.equal(fallback.x, 1)
		assert.equal(fallback.z, 0)
		local tiny = DummyAutoTrainRules.computeRightVector({ x = 1e-6, z = 0 })
		assert.equal(tiny.x, 1)
		assert.equal(tiny.z, 0)
		local justOver = DummyAutoTrainRules.computeRightVector({ x = 2e-6, z = 0 })
		near(justOver.x, 0)
		near(justOver.z, 1)
		local nanFacing = DummyAutoTrainRules.computeRightVector({ x = 0 / 0, z = 1 })
		assert.equal(nanFacing.x, 1)
		assert.equal(nanFacing.z, 0)

		local zeroExit = DummyAutoTrainRules.computeExitPosition(dummyPos, { x = 0, z = 0 }, 5)
		assert.equal(zeroExit.x, dummyPos.x + 5)
		assert.equal(zeroExit.z, dummyPos.z)
	end)

	t.test("blocks re-entry during the Space cooldown and emits hit ticks with remainder", function()
		local idle = DummyAutoTrainRules.createState()
		assert.equal(idle.isTraining, false)
		assert.equal(idle.hitsTriggered, 0)

		local entered = DummyAutoTrainRules.step(idle, insidePos(), dummyPos, 10, 0, autoConfig)
		assert.equal(entered.entered, true)
		assert.equal(entered.hitCount, 0)
		assert.equal(entered.state.isTraining, true)
		assert.equal(entered.state.attackTimerSec, 0)
		assert.equal(entered.state.hitsTriggered, 0)
		assert.equal(idle.isTraining, false)
		assert.truthy(entered.state ~= idle)

		local burst = DummyAutoTrainRules.step(entered.state, insidePos(), dummyPos, 2, 1, autoConfig)
		assert.equal(burst.entered, false)
		assert.equal(burst.hitCount, 2)
		assert.equal(burst.state.hitsTriggered, 2)
		near(burst.state.attackTimerSec, 2 - (2 * 0.85))
		assert.equal(entered.state.hitsTriggered, 0)
		assert.equal(entered.state.attackTimerSec, 0)

		local follow = DummyAutoTrainRules.step(burst.state, insidePos(), dummyPos, 0.6, 2, autoConfig)
		assert.equal(follow.hitCount, 1)
		assert.equal(follow.state.hitsTriggered, 3)
		near(follow.state.attackTimerSec, (2 - (2 * 0.85) + 0.6) - 0.85)

		local exactConfig = {
			autoRadiusStuds = 5,
			exitOffsetRightStuds = 5,
			attackIntervalSec = 1,
			reentryCooldownSec = 0.6,
		}
		local exact = DummyAutoTrainRules.step(entered.state, insidePos(), dummyPos, 2.5, 3, exactConfig)
		assert.equal(exact.hitCount, 2)
		assert.equal(exact.state.attackTimerSec, 0.5)
		assert.equal(exact.state.hitsTriggered, 2)
		local held = DummyAutoTrainRules.step(exact.state, insidePos(), dummyPos, 0, 3, exactConfig)
		assert.equal(held.hitCount, 0)
		assert.equal(held.state.attackTimerSec, 0.5)

		local negative = DummyAutoTrainRules.step(exact.state, insidePos(), dummyPos, -4, 3, exactConfig)
		assert.equal(negative.hitCount, 0)
		assert.equal(negative.state.attackTimerSec, 0.5)
		local nanDt = DummyAutoTrainRules.step(exact.state, insidePos(), dummyPos, 0 / 0, 3, exactConfig)
		assert.equal(nanDt.hitCount, 0)
		assert.equal(nanDt.state.hitsTriggered, 2)

		local outside = { x = dummyPos.x + 5, y = dummyPos.y, z = dummyPos.z }
		local left = DummyAutoTrainRules.step(burst.state, outside, dummyPos, 5, 4, autoConfig)
		assert.equal(left.hitCount, 0)
		assert.equal(left.state.isTraining, false)
		assert.equal(left.state.attackTimerSec, 0)
		assert.equal(left.state.hitsTriggered, 2)
		assert.equal(left.state.cooldownUntilSec, 0)
		assert.equal(burst.state.isTraining, true)
		local reentered = DummyAutoTrainRules.step(left.state, insidePos(), dummyPos, 0, 4, autoConfig)
		assert.equal(reentered.entered, true)

		local jumped = DummyAutoTrainRules.exitByJump(burst.state, dummyPos, { x = 0, z = -1 }, 10, autoConfig)
		assert.equal(autoConfig.reentryCooldownSec, 1)
		assert.equal(jumped.exited, true)
		assert.equal(jumped.state.isTraining, false)
		assert.equal(jumped.state.attackTimerSec, 0)
		assert.equal(jumped.state.hitsTriggered, 2)
		assert.equal(jumped.state.cooldownUntilSec, 10 + autoConfig.reentryCooldownSec)
		assert.equal(jumped.exitPosition.x, dummyPos.x + 5)
		assert.equal(jumped.exitPosition.y, dummyPos.y)
		assert.equal(jumped.exitPosition.z, dummyPos.z)
		assert.equal(DummyAutoTrainRules.isInsideZone(jumped.exitPosition, dummyPos, autoConfig.autoRadiusStuds), false)
		assert.equal(burst.state.isTraining, true)

		local idleJump = DummyAutoTrainRules.exitByJump(idle, dummyPos, { x = 0, z = -1 }, 10, autoConfig)
		assert.equal(idleJump.exited, false)
		assert.equal(idleJump.exitPosition, nil)
		assert.equal(idleJump.state.isTraining, false)

		local blocked = DummyAutoTrainRules.step(jumped.state, insidePos(), dummyPos, 0.2, 10, autoConfig)
		assert.equal(blocked.entered, false)
		assert.equal(blocked.state.isTraining, false)
		assert.equal(blocked.hitCount, 0)
		local stillBlocked = DummyAutoTrainRules.step(
			jumped.state,
			insidePos(),
			dummyPos,
			0.2,
			jumped.state.cooldownUntilSec - 0.01,
			autoConfig
		)
		assert.equal(stillBlocked.entered, false)
		local resumed = DummyAutoTrainRules.step(
			jumped.state,
			insidePos(),
			dummyPos,
			0.2,
			jumped.state.cooldownUntilSec,
			autoConfig
		)
		assert.equal(resumed.entered, true)
		assert.equal(resumed.hitCount, 0)
		assert.equal(resumed.state.attackTimerSec, 0)
	end)

	t.test("returns mastery per second and zero for invalid rates", function()
		near(DummyAutoTrainRules.computeMasteryPerSec(10, 0.85), 10 / 0.85)
		assert.equal(DummyAutoTrainRules.computeMasteryPerSec(8, 2), 4)
		assert.equal(DummyAutoTrainRules.computeMasteryPerSec(0, 0.85), 0)
		assert.equal(DummyAutoTrainRules.computeMasteryPerSec(-3, 0.85), 0)
		assert.equal(DummyAutoTrainRules.computeMasteryPerSec(0 / 0, 0.85), 0)
		assert.equal(DummyAutoTrainRules.computeMasteryPerSec(math.huge, 0.85), 0)
		assert.equal(DummyAutoTrainRules.computeMasteryPerSec(10, 0), 0)
		assert.equal(DummyAutoTrainRules.computeMasteryPerSec(10, -1), 0)
		assert.equal(DummyAutoTrainRules.computeMasteryPerSec(10, 0 / 0), 0)
		assert.equal(DummyAutoTrainRules.computeMasteryPerSec(10, math.huge), 0)
	end)

	t.test("reads V1 consts with fallback defaults and reports snapshot mastery", function()
		assert.equal(config.cageInventoryMaxSlots, constOrFallback(tables.consts, "CageInventoryMaxSlots", 100))
		assert.equal(config.monsterDismantleGoldSec, constOrFallback(tables.consts, "MonsterDismantleGoldSec", 120))
		assert.equal(config.dummyAuto.autoRadiusStuds, constOrFallback(tables.consts, "DummyAutoRadiusStuds", 5))
		assert.equal(
			config.dummyAuto.exitOffsetRightStuds,
			constOrFallback(tables.consts, "DummyExitOffsetRightStuds", 5)
		)
		assert.equal(
			config.dummyAuto.attackIntervalSec,
			constOrFallback(tables.consts, "DummyAutoAttackIntervalSec", 0.85)
		)
		assert.equal(config.dummyAuto.reentryCooldownSec, 1)
		assert.equal(
			config.dummyAuto.orbitSpeedDegPerSec,
			constOrFallback(tables.consts, "DummyAutoOrbitSpeedDegPerSec", 45)
		)
		assert.equal(
			config.dummyAuto.orbitRadiusStuds,
			constOrFallback(tables.consts, "DummyAutoOrbitRadiusStuds", 4.5)
		)
		assert.equal(config.dummyAuto.masteryTickSec, constOrFallback(tables.consts, "DummyAutoMasteryTickSec", 1))
		assert.equal(config.dummyAuto.masteryTickSec, 1)
		assert.equal(config.cageInventoryMaxSlots, 100)
		assert.equal(config.monsterDismantleGoldSec, 120)

		local perHit = config.mastery.dummyLevels[1].masteryPerHit
		local masteryTick = DummyAutoTrainRules.resolveMasteryTickSec(config.dummyAuto)
		local snapshot = IdleSessionDomain.buildSnapshot(DataConfig.default, config, 0, false, "Greatsword", nil)
		near(snapshot.dummyMasteryPerSec, perHit / masteryTick)
		local hitOk, _, actualExp = IdleSessionDomain.hitDummy(DataConfig.default, config, "Greatsword", nil)
		assert.truthy(hitOk)
		near(snapshot.dummyExpPerHit, actualExp :: number)
		local boostedOpts = { dummyExpBonusMult = 1.5, expPassMult = 2, monthlyBoostMult = 2 }
		local boostedSnap =
			IdleSessionDomain.buildSnapshot(DataConfig.default, config, 0, false, "Greatsword", nil, boostedOpts)
		local boostOk, _, boostedExp = IdleSessionDomain.hitDummy(DataConfig.default, config, "Greatsword", boostedOpts)
		assert.truthy(boostOk)
		near(boostedSnap.dummyExpPerHit, boostedExp :: number)
		for _, weaponName in { "Hammer", "DualBlades", "Staff" } do
			local weaponSnap = IdleSessionDomain.buildSnapshot(DataConfig.default, config, 0, false, weaponName, nil)
			near(weaponSnap.dummyMasteryPerSec, snapshot.dummyMasteryPerSec)
		end
		assert.equal(snapshot.carryingCage, nil)
		assert.equal(#snapshot.cageInventory, 0)
		assert.equal(snapshot.cageInventoryMaxSlots, config.cageInventoryMaxSlots)
		assert.equal(snapshot.entryBlockReason, nil)
		assert.equal(DataConfig.default.gold, 0)
		assert.equal(DataConfig.default.carryingCage, nil)

		local consts = {
			{ Key = "CageInventoryMaxSlots", Value = "3" },
			{ Key = "MonsterDismantleGoldSec", Value = "10" },
			{ Key = "DummyAutoRadiusStuds", Value = "8" },
			{ Key = "DummyExitOffsetRightStuds", Value = "6" },
			{ Key = "DummyAutoAttackIntervalSec", Value = "2" },
		}
		for _, row in tables.consts do
			table.insert(consts, row)
		end
		local tuned = IdleSessionDomain.buildConfig({
			consts = consts,
			grades = tables.grades,
			monsters = tables.monsters,
			eggs = tables.eggs,
			facilities = tables.facilities,
		})
		assert.equal(tuned.cageInventoryMaxSlots, 3)
		assert.equal(tuned.monsterDismantleGoldSec, 10)
		assert.equal(tuned.dummyAuto.autoRadiusStuds, 8)
		assert.equal(tuned.dummyAuto.exitOffsetRightStuds, 6)
		assert.equal(tuned.dummyAuto.attackIntervalSec, 2)
		assert.equal(tuned.dummyAuto.reentryCooldownSec, 1)
		assert.equal(tuned.dummyAuto.masteryTickSec, 1)
		local tunedSnap = IdleSessionDomain.buildSnapshot(DataConfig.default, tuned, 0, false, "Staff", nil)
		near(tunedSnap.dummyMasteryPerSec, perHit / DummyAutoTrainRules.resolveMasteryTickSec(tuned.dummyAuto))
		local tunedSword = IdleSessionDomain.buildSnapshot(DataConfig.default, tuned, 0, false, "Greatsword", nil)
		near(tunedSword.dummyMasteryPerSec, tunedSnap.dummyMasteryPerSec)

		local hunter = profile()
		hunter.gold = 15
		hunter.monsterInventory = {
			{ uid = "refund", monsterId = 1, gradeId = 1 },
		}
		local gained = refundGold(tuned, 1, 1)
		local dismantledOk, dismantled, dismantleResult =
			IdleSessionDomain.dismantleMonsters(hunter, tuned, { "refund" })
		assert.truthy(dismantledOk)
		near(dismantleResult.goldGained, gained)
		near(dismantled.gold, BigNumberRules.add(15, gained))
		assert.equal(hunter.gold, 15)
		assert.equal(#hunter.monsterInventory, 1)
	end)

	t.test("orbits clockwise inside the auto radius and leaves only on Space", function()
		local origin = { x = 0, y = 3, z = 0 }
		local radius = 4.5
		local east = DummyAutoTrainRules.computeOrbitPosition(origin, 0, radius)
		local south = DummyAutoTrainRules.computeOrbitPosition(origin, math.pi / 2, radius)
		local west = DummyAutoTrainRules.computeOrbitPosition(origin, math.pi, radius)
		local north = DummyAutoTrainRules.computeOrbitPosition(origin, math.pi * 1.5, radius)
		near(east.x, radius)
		near(east.z, 0)
		near(south.x, 0)
		near(south.z, radius)
		near(west.x, -radius)
		near(west.z, 0)
		near(north.x, 0)
		near(north.z, -radius)
		assert.equal(east.y, origin.y)

		local turned = DummyAutoTrainRules.stepOrbitAngle(0, 0.5, 90)
		near(turned, math.rad(45))
		local heldAngle = DummyAutoTrainRules.stepOrbitAngle(0.4, -1, 45)
		assert.equal(heldAngle, 0.4)
		local nanAngle = DummyAutoTrainRules.stepOrbitAngle(0.2, 0 / 0, 45)
		assert.equal(nanAngle, 0.2)

		local wide = DummyAutoTrainRules.resolveOrbitRadius({
			autoRadiusStuds = 6,
			exitOffsetRightStuds = 8,
			attackIntervalSec = 0.85,
			reentryCooldownSec = 0.6,
			orbitRadiusStuds = 20,
		})
		near(wide, 5.5)
		local fitted = DummyAutoTrainRules.resolveOrbitRadius({
			autoRadiusStuds = 6,
			exitOffsetRightStuds = 8,
			attackIntervalSec = 0.85,
			reentryCooldownSec = 0.6,
			orbitRadiusStuds = 4.5,
		})
		near(fitted, 4.5)
		local tight = DummyAutoTrainRules.resolveOrbitRadius({
			autoRadiusStuds = 2,
			exitOffsetRightStuds = 8,
			attackIntervalSec = 0.85,
			reentryCooldownSec = 0.6,
			orbitRadiusStuds = 4.5,
		})
		near(tight, 1.5)
		assert.truthy(wide < 6)
		assert.truthy(fitted < 6)
		assert.truthy(tight < 2)

		local locked = {
			autoRadiusStuds = 6,
			exitOffsetRightStuds = 8,
			attackIntervalSec = 0.2,
			reentryCooldownSec = 0.6,
			lockPositionWhileTraining = true,
			orbitSpeedDegPerSec = 90,
			orbitRadiusStuds = 4.5,
			masteryTickSec = 1,
		}
		local approach = { x = dummyPos.x + 3, y = dummyPos.y, z = dummyPos.z }
		local entered = DummyAutoTrainRules.step(DummyAutoTrainRules.createState(), approach, dummyPos, 0, 0, locked)
		assert.equal(entered.entered, true)
		assert.equal(entered.hitCount, 0)
		near(entered.state.orbitAngleRad, math.atan2(0, 3))

		local outside = { x = dummyPos.x + 40, y = dummyPos.y, z = dummyPos.z + 40 }
		local still = DummyAutoTrainRules.step(entered.state, outside, dummyPos, 0.5, 1, locked)
		assert.equal(still.state.isTraining, true)
		assert.equal(still.hitCount, 0)
		near(still.state.orbitAngleRad, math.rad(45))
		local ticked = DummyAutoTrainRules.step(still.state, outside, dummyPos, 0.5, 1.5, locked)
		assert.equal(ticked.state.isTraining, true)
		assert.equal(ticked.hitCount, 1)
		near(ticked.state.attackTimerSec, 0)

		local jumped = DummyAutoTrainRules.exitByJump(ticked.state, dummyPos, { x = 0, z = -1 }, 2, locked)
		assert.equal(jumped.exited, true)
		assert.equal(jumped.state.isTraining, false)
		assert.equal(DummyAutoTrainRules.isInsideZone(jumped.exitPosition, dummyPos, locked.autoRadiusStuds), false)

		local perHit = config.mastery.dummyLevels[1].masteryPerHit
		local fastInterval = DummyAutoTrainRules.computeMasteryPerSec(perHit, 0.2)
		local silent = DummyAutoTrainRules.computeMasteryPerSec(perHit, 1)
		assert.truthy(fastInterval > silent)
		near(silent, perHit)
		assert.equal(DummyAutoTrainRules.resolveMasteryTickSec(locked), 1)
		assert.equal(DummyAutoTrainRules.resolveMasteryTickSec(autoConfig), autoConfig.attackIntervalSec)
	end)

	t.test("starts a carry that blocks dungeon and pvp until the cage is stored or placed", function()
		local eggId = config.starterEggId
		local base = profile()
		local unknownOk, unknownReason = IdleSessionDomain.startCarryCage(base, config, "", 999999, 5, 1)
		assert.equal(unknownOk, false)
		assert.equal(unknownReason, "UnknownEgg")
		assert.equal(base.carryingCage, nil)

		local startedOk, carrying = IdleSessionDomain.startCarryCage(base, config, "carry-1", eggId, 20, 3)
		assert.truthy(startedOk)
		assert.equal(carrying.carryingCage.uid, "carry-1")
		assert.equal(carrying.carryingCage.eggId, eggId)
		assert.equal(carrying.carryingCage.acquiredAt, 20)
		assert.equal(carrying.carryingCage.sourceFloor, 3)
		assert.equal(base.carryingCage, nil)
		assertValid(carrying)

		local againOk, againReason = IdleSessionDomain.startCarryCage(carrying, config, "carry-2", eggId, 21, 4)
		assert.equal(againOk, false)
		assert.equal(againReason, "AlreadyCarryingCage")
		assert.equal(carrying.carryingCage.uid, "carry-1")

		local badFloorOk, badFloor = IdleSessionDomain.startCarryCage(base, config, "carry-x", eggId, 20, 0)
		assert.equal(badFloorOk, false)
		assert.equal(badFloor, "InvalidSourceFloor")

		local dungeonOk, dungeonReason = IdleSessionDomain.canEnterDungeon(carrying, config)
		local pvpOk, pvpReason = IdleSessionDomain.canEnablePvp(carrying, config)
		assert.equal(dungeonOk, false)
		assert.equal(dungeonReason, "CarryingCage")
		assert.equal(pvpOk, false)
		assert.equal(pvpReason, "CarryingCage")

		local openOk, openReason = IdleSessionDomain.canEnterDungeon(base, config)
		assert.equal(openOk, true)
		assert.equal(openReason, nil)

		local missingOk, missingReason = IdleSessionDomain.placeCarriedCageInPen(base, config, 20)
		assert.equal(missingOk, false)
		assert.equal(missingReason, "NoCarriedCage")

		local placedOk, placed = IdleSessionDomain.placeCarriedCageInPen(carrying, config, 40)
		assert.truthy(placedOk)
		assert.equal(placed.carryingCage, nil)
		assert.equal(#placed.penEggs, 1)
		assert.equal(placed.penEggs[1].uid, "carry-1")
		assert.equal(placed.penEggs[1].eggId, eggId)
		assert.equal(carrying.carryingCage.uid, "carry-1")
		assert.equal(#carrying.penEggs, 0)
		assertValid(placed)
		local placedEntryOk = IdleSessionDomain.canEnterDungeon(placed, config)
		assert.equal(placedEntryOk, true)

		local storedOk, stored = IdleSessionDomain.storeCarriedCageInInventory(carrying, config)
		assert.truthy(storedOk)
		assert.equal(stored.carryingCage, nil)
		assert.equal(#stored.cageInventory, 1)
		assert.equal(stored.cageInventory[1].uid, "carry-1")
		assert.equal(stored.cageInventory[1].eggId, eggId)
		assert.equal(stored.cageInventory[1].acquiredAt, 20)
		assert.equal(carrying.carryingCage.uid, "carry-1")
		assert.equal(#carrying.cageInventory, 0)
		assertValid(stored)
		local storedEntryOk, storedEntryReason = IdleSessionDomain.canEnterDungeon(stored, config)
		assert.equal(storedEntryOk, true)
		assert.equal(storedEntryReason, nil)

		local full = profile()
		local cages = {}
		for index = 1, config.cageInventoryMaxSlots do
			table.insert(cages, {
				uid = "slot-" .. index,
				eggId = eggId,
				acquiredAt = index,
			})
		end
		full.cageInventory = cages
		full.carryingCage = {
			uid = "hand",
			eggId = eggId,
			acquiredAt = 1,
			sourceFloor = 1,
		}
		local fullStoreOk, fullStoreReason = IdleSessionDomain.storeCarriedCageInInventory(full, config)
		assert.equal(fullStoreOk, false)
		assert.equal(fullStoreReason, "CageInventoryFull")
		assert.equal(full.carryingCage.uid, "hand")
		assert.equal(#full.cageInventory, config.cageInventoryMaxSlots)

		local packed = profile()
		packed.cageInventory = cages
		local packedOk, packedReason = IdleSessionDomain.canEnterDungeon(packed, config)
		local packedPvpOk, packedPvpReason = IdleSessionDomain.canEnablePvp(packed, config)
		assert.equal(packedOk, false)
		assert.equal(packedReason, "CageInventoryFull")
		assert.equal(packedPvpOk, false)
		assert.equal(packedPvpReason, "CageInventoryFull")
		local carryFirstOk, carryFirstReason = IdleSessionDomain.canEnterDungeon(full, config)
		assert.equal(carryFirstOk, false)
		assert.equal(carryFirstReason, "CarryingCage")

		local carrySnap = IdleSessionDomain.buildSnapshot(carrying, config, 40, false, "Hammer", nil)
		assert.equal(carrySnap.carryingCage.uid, "carry-1")
		assert.equal(carrySnap.entryBlockReason, "CarryingCage")
		assert.equal(carrySnap.cageInventoryMaxSlots, config.cageInventoryMaxSlots)
		assert.truthy(carrySnap.carryingCage ~= carrying.carryingCage)
		assert.truthy(carrySnap.cageInventory ~= carrying.cageInventory)
		near(
			carrySnap.dummyMasteryPerSec,
			config.mastery.dummyLevels[carrying.dummyLevel].masteryPerHit
				/ DummyAutoTrainRules.resolveMasteryTickSec(config.dummyAuto)
		)
		local packedSnap = IdleSessionDomain.buildSnapshot(packed, config, 40, true, "Staff", nil)
		assert.equal(packedSnap.entryBlockReason, "CageInventoryFull")
		assert.equal(#packedSnap.cageInventory, config.cageInventoryMaxSlots)
		assert.truthy(packedSnap.cageInventory ~= packed.cageInventory)
		assert.equal(packedSnap.cageInventory[1].uid, "slot-1")
	end)

	t.test("keeps a carried cage when the pen queue is full and rolls back a stored cage", function()
		local eggId = config.starterEggId
		local full = fillEggQueue(profile())
		assert.equal(#full.penEggs, config.pen.maxEggQueue)
		local startedOk, carrying = IdleSessionDomain.startCarryCage(full, config, "carry-full", eggId, 30, 2)
		assert.truthy(startedOk)
		local eggsBefore = carrying.penEggs
		local placeOk, placeReason = IdleSessionDomain.placeCarriedCageInPen(carrying, config, 30)
		assert.equal(placeOk, false)
		assert.equal(placeReason, "EggQueueFull")
		assert.equal(carrying.carryingCage.uid, "carry-full")
		assert.equal(carrying.penEggs, eggsBefore)
		assert.equal(#carrying.penEggs, config.pen.maxEggQueue)

		local rollback = profile()
		rollback.cageInventory = {
			{ uid = "stored-1", eggId = eggId, acquiredAt = 3, locked = true },
		}
		local queued = fillEggQueue(rollback)
		local inventoryRef = queued.cageInventory
		local eggsRef = queued.penEggs
		local rollbackOk, rollbackReason = IdleSessionDomain.placeStoredCageInPen(queued, config, "stored-1", 50)
		assert.equal(rollbackOk, false)
		assert.equal(rollbackReason, "EggQueueFull")
		assert.equal(queued.cageInventory, inventoryRef)
		assert.equal(queued.penEggs, eggsRef)
		assert.equal(#queued.cageInventory, 1)
		assert.equal(queued.cageInventory[1].uid, "stored-1")
		assert.equal(queued.cageInventory[1].locked, true)

		local unknownEgg = profile()
		unknownEgg.cageInventory = {
			{ uid = "bad-egg", eggId = 999999, acquiredAt = 1 },
		}
		local unknownOk, unknownReason = IdleSessionDomain.placeStoredCageInPen(unknownEgg, config, "bad-egg", 50)
		assert.equal(unknownOk, false)
		assert.equal(unknownReason, "UnknownEgg")
		assert.equal(#unknownEgg.cageInventory, 1)
		assert.equal(unknownEgg.cageInventory[1].uid, "bad-egg")

		local missingOk, missingReason = IdleSessionDomain.placeStoredCageInPen(profile(), config, "missing", 50)
		assert.equal(missingOk, false)
		assert.equal(missingReason, "CageNotFound")

		local ready = profile()
		ready.cageInventory = {
			{ uid = "stored-1", eggId = eggId, acquiredAt = 3, locked = true },
		}
		local inventoryBefore = ready.cageInventory
		local movedOk, moved = IdleSessionDomain.placeStoredCageInPen(ready, config, "stored-1", 50)
		assert.truthy(movedOk)
		assert.equal(#moved.cageInventory, 0)
		assert.equal(moved.penEggs[1].uid, "stored-1")
		assert.equal(moved.penEggs[1].eggId, eggId)
		assert.equal(#ready.cageInventory, 1)
		assert.equal(ready.cageInventory, inventoryBefore)
		assert.equal(ready.carryingCage, nil)
		assertValid(moved)
	end)

	t.test("locks monsters against single and batch dismantle and pays exact gold", function()
		assert.truthy(config.pen.monsters[1] ~= nil)
		assert.truthy(config.pen.grades[1] ~= nil)
		assert.truthy(config.pen.grades[2] ~= nil)

		local hunter = profile()
		hunter.gold = 40
		hunter.penMonsters = {
			{ uid = "dep", monsterId = 1, gradeId = 1 },
		}
		hunter.monsterInventory = {
			{ uid = "free", monsterId = 1, gradeId = 1 },
			{ uid = "hold", monsterId = 1, gradeId = 1 },
			{ uid = "rare", monsterId = 1, gradeId = 2 },
			{ uid = "dep", monsterId = 1, gradeId = 1 },
		}
		local inventoryRef = hunter.monsterInventory
		local penRef = hunter.penMonsters

		local missingOk, missingReason = IdleSessionDomain.setMonsterLocked(hunter, "nobody", true)
		assert.equal(missingOk, false)
		assert.equal(missingReason, "MonsterNotFound")
		assert.equal(hunter.monsterInventory, inventoryRef)
		assert.equal(hunter.gold, 40)

		local lockedOk, locked = IdleSessionDomain.setMonsterLocked(hunter, "hold", true)
		assert.truthy(lockedOk)
		assert.equal(locked.monsterInventory[2].locked, true)
		assert.equal(hunter.monsterInventory[2].locked, nil)
		assert.equal(hunter.monsterInventory, inventoryRef)

		local penLockedOk, penLocked = IdleSessionDomain.setMonsterLocked(locked, "dep", true)
		assert.truthy(penLockedOk)
		assert.equal(penLocked.penMonsters[1].locked, true)
		assert.equal(penLocked.monsterInventory[4].locked, true)
		assert.equal(locked.penMonsters[1].locked, nil)
		assert.equal(penRef[1].locked, nil)

		local unlockedOk, unlocked = IdleSessionDomain.setMonsterLocked(penLocked, "hold", false)
		assert.truthy(unlockedOk)
		assert.equal(unlocked.monsterInventory[2].locked, false)
		local relockedOk, relocked = IdleSessionDomain.setMonsterLocked(unlocked, "hold", true)
		assert.truthy(relockedOk)
		assert.equal(relocked.monsterInventory[2].locked, true)
		assertValid(relocked)

		local blockedOk, blockedReason, blockedResult =
			IdleSessionDomain.dismantleMonsters(relocked, config, { "hold", "dep", "missing" })
		assert.equal(blockedOk, false)
		assert.equal(blockedReason, "NothingToDismantle")
		assert.equal(blockedResult.goldGained, 0)
		assert.equal(blockedResult.skippedCount, 3)
		assert.equal(relocked.gold, 40)
		assert.equal(#relocked.monsterInventory, 4)
		assert.equal(relocked.penMonsters[1].uid, "dep")

		local oneGain = refundGold(config, 1, 1)
		local singleOk, single, singleResult = IdleSessionDomain.dismantleMonsters(relocked, config, { "free" })
		assert.truthy(singleOk)
		near(singleResult.goldGained, oneGain)
		near(single.gold, BigNumberRules.add(40, oneGain))
		assert.deepEqual(uidsOf(single.monsterInventory), { "hold", "rare", "dep" })
		assert.equal(single.monsterInventory[1].locked, true)
		assert.equal(#single.penMonsters, 1)
		assert.equal(single.penMonsters[1].uid, "dep")
		assert.equal(single.penMonsters[1].locked, true)
		assert.equal(relocked.gold, 40)
		assert.equal(#relocked.monsterInventory, 4)
		assert.truthy(single.monsterInventory ~= relocked.monsterInventory)
		assertValid(single)

		local batchOk, batched, batchResult = IdleSessionDomain.dismantleMonstersByMaxGrade(relocked, config, 1)
		assert.truthy(batchOk)
		near(batchResult.goldGained, oneGain)
		near(batched.gold, BigNumberRules.add(40, oneGain))
		assert.deepEqual(uidsOf(batched.monsterInventory), { "hold", "rare", "dep" })
		assert.equal(batched.penMonsters[1].uid, "dep")
		assert.equal(#batched.penMonsters, 1)

		local rareGain = refundGold(config, 1, 2)
		local bothOk, both, bothResult = IdleSessionDomain.dismantleMonstersByMaxGrade(relocked, config, 5)
		assert.truthy(bothOk)
		near(bothResult.goldGained, BigNumberRules.add(oneGain, rareGain))
		near(both.gold, BigNumberRules.add(40, bothResult.goldGained))
		assert.deepEqual(uidsOf(both.monsterInventory), { "hold", "dep" })
		assert.equal(both.monsterInventory[1].uid, "hold")
		assert.equal(both.monsterInventory[1].locked, true)
		assert.equal(both.penMonsters[1].uid, "dep")
		assert.equal(relocked.penMonsters, relocked.penMonsters)
		assertValid(both)

		local invalidOk, invalidReason = IdleSessionDomain.dismantleMonstersByMaxGrade(relocked, config, 0)
		assert.equal(invalidOk, false)
		assert.equal(invalidReason, "InvalidMaxGrade")
		assert.equal(relocked.gold, 40)
	end)

	t.test("resolves DummyAutoAttackAnimSpeedMult = 2 from ConstDataSheet and clamps invalid inputs", function()
		assert.equal(DummyAutoTrainRules.DEFAULT_ATTACK_ANIM_SPEED_MULT, 2)
		assert.equal(DummyAutoTrainRules.resolveAttackAnimSpeedMult(2), 2)
		assert.equal(DummyAutoTrainRules.resolveAttackAnimSpeedMult(nil), 2)
		assert.equal(DummyAutoTrainRules.resolveAttackAnimSpeedMult(0 / 0), 2)
		assert.equal(DummyAutoTrainRules.resolveAttackAnimSpeedMult(-1), 2)
		assert.equal(DummyAutoTrainRules.resolveAttackAnimSpeedMult(0.1), 0.25)
		assert.equal(DummyAutoTrainRules.resolveAttackAnimSpeedMult(20), 6.0)

		local found = false
		for _, row in
			CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/ConstDataSheet.txt") :: string)
		do
			if row.Key == "DummyAutoAttackAnimSpeedMult" then
				found = true
				assert.equal(tonumber(row.Value), 2)
			end
		end
		assert.truthy(found)
	end)
end
