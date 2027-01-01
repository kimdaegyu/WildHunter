--!strict

local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local PenIdleRules = require("../../src/ReplicatedStorage/Shared/Rules/PenIdleRules")
local WeightedRollRules = require("../../src/ReplicatedStorage/Shared/Rules/WeightedRollRules")

return function(t: any)
	local assert = t.assert

	local function emptyState()
		return {
			penLevel = 1,
			gold = 0,
			eggs = {},
			deployedMonsters = {},
			inventoryMonsters = {},
			lastGoldTickAt = 0,
		}
	end

	local function baseConfig()
		return {
			maxEggQueue = 4,
			offlineCapSeconds = 12 * 3600,
			grades = {
				[1] = { penGoldMult = 1, defaultRollWeight = 50 },
				[2] = { penGoldMult = 1.8, defaultRollWeight = 30 },
				[3] = { penGoldMult = 3.5, defaultRollWeight = 14 },
				[4] = { penGoldMult = 8, defaultRollWeight = 5 },
				[5] = { penGoldMult = 20, defaultRollWeight = 1 },
			},
			monsters = {
				[1] = { penGoldPerSec = 4 },
				[2] = { penGoldPerSec = 9 },
			},
			eggs = {
				[501] = {
					hatchSeconds = 15,
					monsterWeights = { { id = 1, weight = 65 }, { id = 2, weight = 35 } },
					gradeWeights = { { id = 1, weight = 1 } },
				},
			},
			penLevels = {
				[1] = { upgradeGoldCost = 0, penSlots = 1, penGoldMult = 1, penHatchSpeedMult = 1 },
				[2] = { upgradeGoldCost = 100, penSlots = 2, penGoldMult = 1.35, penHatchSpeedMult = 2 },
			},
		}
	end

	local function zeroRng(): number
		return 0
	end

	local function monster(uid: string, monsterId: number, gradeId: number)
		return {
			uid = uid,
			monsterId = monsterId,
			gradeId = gradeId,
		}
	end

	local function uids(list): { string }
		local copy = {}
		for _, entry in list do
			table.insert(copy, entry.uid)
		end
		return copy
	end

	t.test("parses weight lists and keeps a roll of 1 inside the table", function()
		local entries = WeightedRollRules.parseWeightList("1:58;2:27;3:10;4:4;5:1")
		assert.equal(#entries, 5)
		assert.equal(entries[1].id, 1)
		assert.equal(entries[5].weight, 1)
		local ignored = WeightedRollRules.parseWeightList(";1:2;;3:4;")
		assert.equal(#ignored, 2)
		assert.throws(function()
			WeightedRollRules.parseWeightList("1:0")
		end, "non-positive")
		assert.throws(function()
			WeightedRollRules.parseWeightList("nope")
		end, "malformed")
		assert.equal(
			WeightedRollRules.roll(entries, function()
				return 0
			end),
			1
		)
		assert.equal(
			WeightedRollRules.roll(entries, function()
				return 1
			end),
			5
		)
	end)

	t.test("rejects a full egg queue and unknown eggs without mutating state", function()
		local config = baseConfig()
		config.maxEggQueue = 1
		local state = emptyState()
		local ok, placed = PenIdleRules.placeEgg(state, config, 501, "egg-1", 0)
		assert.truthy(ok)
		assert.equal(#state.eggs, 0)
		assert.equal(#placed.eggs, 1)
		assert.equal(placed.eggs[1].hatchReadyAt, 15)

		local full, reason = PenIdleRules.placeEgg(placed, config, 501, "egg-2", 0)
		assert.falsy(full)
		assert.equal(reason, "EggQueueFull")
		assert.equal(#placed.eggs, 1)

		local unknown, unknownReason = PenIdleRules.placeEgg(state, config, 999, "egg-x", 0)
		assert.falsy(unknown)
		assert.equal(unknownReason, "UnknownEgg")
	end)

	t.test("scales hatch time by pen speed and floors a zero multiplier at 0.1", function()
		local config = baseConfig()
		local fast = emptyState()
		fast.penLevel = 2
		local ok, placed = PenIdleRules.placeEgg(fast, config, 501, "egg-fast", 10)
		assert.truthy(ok)
		assert.equal(placed.eggs[1].hatchReadyAt, 17.5)

		config.penLevels[1].penHatchSpeedMult = 0
		local slowedOk, slowed = PenIdleRules.placeEgg(emptyState(), config, 501, "egg-slow", 0)
		assert.truthy(slowedOk)
		assert.equal(slowed.eggs[1].hatchReadyAt, 150)
	end)

	t.test("blocks a click 0.01s early and hatches on the exact ready timestamp", function()
		local config = baseConfig()
		local _, placed = PenIdleRules.placeEgg(emptyState(), config, 501, "egg-1", 0)
		local egg = placed.eggs[1]
		local readyAt = egg.hatchReadyAt
		assert.falsy(PenIdleRules.canHatch(egg, readyAt - 0.01))
		assert.truthy(PenIdleRules.canHatch(egg, readyAt))

		local earlyOk, earlyReason =
			PenIdleRules.hatchEgg(placed, config, "egg-1", "Pen", "mon-1", readyAt - 0.01, zeroRng)
		assert.falsy(earlyOk)
		assert.equal(earlyReason, "NotReady")
		assert.equal(#placed.eggs, 1)

		local ok, hatched, monster = PenIdleRules.hatchEgg(placed, config, "egg-1", "Pen", "mon-1", readyAt, zeroRng)
		assert.truthy(ok)
		assert.equal(#hatched.eggs, 0)
		assert.equal(#hatched.deployedMonsters, 1)
		assert.equal(monster.uid, "mon-1")
		assert.equal(monster.monsterId, 1)
		assert.equal(monster.gradeId, 1)
		assert.equal(#placed.eggs, 1)
	end)

	t.test("pays grade 5 mythic companions 20x the gold per second of grade 1", function()
		local config = baseConfig()
		local function withGrade(gradeId: number)
			local state = emptyState()
			state.deployedMonsters = {
				{ uid = "m", monsterId = 1, gradeId = gradeId },
			}
			return state
		end
		local common = PenIdleRules.calculateGoldPerSec(withGrade(1), config)
		local mythic = PenIdleRules.calculateGoldPerSec(withGrade(5), config)
		assert.equal(common, 4)
		assert.equal(mythic, common * 20)

		local paired = withGrade(1)
		table.insert(paired.deployedMonsters, { uid = "m2", monsterId = 2, gradeId = 1 })
		assert.equal(PenIdleRules.calculateGoldPerSec(paired, config), 13)
	end)

	t.test("sends a full pen into inventory and keeps the egg when pen is chosen", function()
		local config = baseConfig()
		local state = emptyState()
		state.deployedMonsters = {
			{ uid = "occupied", monsterId = 1, gradeId = 1 },
		}
		local _, placed = PenIdleRules.placeEgg(state, config, 501, "egg-1", 0)
		local fullOk, fullReason = PenIdleRules.hatchEgg(placed, config, "egg-1", "Pen", "mon-2", 15, zeroRng)
		assert.falsy(fullOk)
		assert.equal(fullReason, "PenFull")
		assert.equal(#placed.eggs, 1)
		assert.equal(#placed.deployedMonsters, 1)

		local ok, stored, monster = PenIdleRules.hatchEgg(placed, config, "egg-1", "Inventory", "mon-2", 15, zeroRng)
		assert.truthy(ok)
		assert.equal(#stored.eggs, 0)
		assert.equal(#stored.deployedMonsters, 1)
		assert.equal(#stored.inventoryMonsters, 1)
		assert.equal(monster.uid, "mon-2")
		assert.equal(stored.deployedMonsters[1].uid, "occupied")
	end)

	t.test("caps 48 hours offline at 12 hours and ignores a rolled-back clock", function()
		local config = baseConfig()
		local state = emptyState()
		state.gold = 50
		state.lastGoldTickAt = 1000
		state.deployedMonsters = {
			{ uid = "m", monsterId = 1, gradeId = 1 },
		}

		local offlineState, offlineEarned = PenIdleRules.accrueGold(state, config, 1000 + (48 * 3600), true)
		assert.equal(offlineEarned, 4 * 43200)
		assert.equal(offlineState.gold, 50 + offlineEarned)
		assert.equal(state.gold, 50)
		assert.equal(state.lastGoldTickAt, 1000)

		local _, onlineEarned = PenIdleRules.accrueGold(state, config, 1000 + (48 * 3600), false)
		assert.equal(onlineEarned, 4 * 48 * 3600)
		assert.truthy(onlineEarned > offlineEarned)

		local rolled, rolledEarned = PenIdleRules.accrueGold(offlineState, config, 1000, false)
		assert.equal(rolledEarned, 0)
		assert.equal(rolled.gold, offlineState.gold)
		assert.truthy(rolled.gold >= 0)
		assert.equal(BigNumberRules.isFinite(rolled.gold), true)
	end)

	t.test("upgrades the pen when gold is exact and rejects a short or maxed wallet", function()
		local config = baseConfig()
		local state = emptyState()
		state.gold = 100
		local ok, upgraded = PenIdleRules.upgradePen(state, config)
		assert.truthy(ok)
		assert.equal(upgraded.penLevel, 2)
		assert.equal(upgraded.gold, 0)
		assert.equal(state.penLevel, 1)
		assert.equal(state.gold, 100)

		state.gold = 99
		local poor, poorReason = PenIdleRules.upgradePen(state, config)
		assert.falsy(poor)
		assert.equal(poorReason, "InsufficientGold")

		local maxed = emptyState()
		maxed.penLevel = 2
		maxed.gold = 100000
		local capped, cappedReason = PenIdleRules.upgradePen(maxed, config)
		assert.falsy(capped)
		assert.equal(cappedReason, "MaxLevel")
	end)

	t.test("getMonsterGoldPerSec scales by grade and an optional pen multiplier", function()
		local config = baseConfig()
		local common = monster("c", 1, 1)
		local mythic = monster("m", 1, 5)
		local commonGold = PenIdleRules.getMonsterGoldPerSec(common, config)
		local mythicGold = PenIdleRules.getMonsterGoldPerSec(mythic, config, nil)
		assert.equal(commonGold, 4)
		assert.equal(mythicGold, 80)
		assert.equal(mythicGold, commonGold * 20)
		assert.equal(PenIdleRules.getMonsterGoldPerSec(monster("s", 2, 1), config), 9)

		local scaled = PenIdleRules.getMonsterGoldPerSec(mythic, config, 2)
		assert.near(scaled, mythicGold * config.penLevels[2].penGoldMult, 1e-6)
		assert.equal(PenIdleRules.getMonsterGoldPerSec(mythic, config, 1), mythicGold)
		assert.equal(PenIdleRules.getMonsterGoldPerSec(monster("x", 999, 1), config), 0)
		assert.equal(PenIdleRules.getMonsterGoldPerSec(monster("x", 1, 999), config), 0)
		assert.equal(PenIdleRules.getMonsterGoldPerSec(monster("x", 999, 999), config, 2), 0)
		assert.equal(PenIdleRules.getMonsterGoldPerSec(mythic, config, 40), 0)
	end)

	t.test("deploys an inventory monster into an open pen slot without mutating the input", function()
		local config = baseConfig()
		local state = emptyState()
		state.gold = 12
		state.lastGoldTickAt = 3
		state.eggs = {
			{ uid = "egg", eggId = 501, placedAt = 1, hatchReadyAt = 2 },
		}
		state.inventoryMonsters = {
			monster("a", 1, 1),
			monster("b", 2, 1),
			monster("c", 1, 5),
		}
		local deployedRef = state.deployedMonsters
		local inventoryRef = state.inventoryMonsters
		local ok, deployed = PenIdleRules.deployMonster(state, config, "b")
		assert.truthy(ok)
		assert.equal(state.deployedMonsters, deployedRef)
		assert.equal(state.inventoryMonsters, inventoryRef)
		assert.deepEqual(uids(state.inventoryMonsters), { "a", "b", "c" })
		assert.equal(state.gold, 12)
		assert.deepEqual(uids(deployed.deployedMonsters), { "b" })
		assert.deepEqual(uids(deployed.inventoryMonsters), { "a", "c" })
		assert.equal(deployed.deployedMonsters[1].monsterId, 2)
		assert.equal(deployed.eggs[1].uid, "egg")
		assert.equal(deployed.gold, 12)
		assert.equal(deployed.lastGoldTickAt, 3)
		assert.equal(PenIdleRules.calculateGoldPerSec(deployed, config), 9)

		local emptyOk, emptyReason = PenIdleRules.deployMonster(state, config, "")
		assert.falsy(emptyOk)
		assert.equal(emptyReason, "InvalidUid")
		local deployAny = PenIdleRules.deployMonster :: any
		local typeOk, typeReason = deployAny(state, config, 0)
		assert.falsy(typeOk)
		assert.equal(typeReason, "InvalidUid")

		local unknownLevel = emptyState()
		unknownLevel.penLevel = 8
		unknownLevel.deployedMonsters = { monster("m", 1, 1) }
		unknownLevel.inventoryMonsters = { monster("bag", 1, 1) }
		local levelOk, levelReason = PenIdleRules.deployMonster(unknownLevel, config, "")
		assert.falsy(levelOk)
		assert.equal(levelReason, "InvalidUid")
		local levelMissOk, levelMissReason = PenIdleRules.deployMonster(unknownLevel, config, "m")
		assert.falsy(levelMissOk)
		assert.equal(levelMissReason, "UnknownPenLevel")
		assert.equal(#unknownLevel.deployedMonsters, 1)

		local taken = emptyState()
		taken.deployedMonsters = { monster("live", 1, 1) }
		local alreadyOk, alreadyReason = PenIdleRules.deployMonster(taken, config, "live")
		assert.falsy(alreadyOk)
		assert.equal(alreadyReason, "AlreadyDeployed")
		assert.equal(#taken.deployedMonsters, 1)

		local missingOk, missingReason = PenIdleRules.deployMonster(emptyState(), config, "missing")
		assert.falsy(missingOk)
		assert.equal(missingReason, "MonsterNotFound")

		local full = emptyState()
		full.deployedMonsters = { monster("live", 1, 1) }
		full.inventoryMonsters = { monster("bag", 1, 5) }
		local fullOk, fullReason = PenIdleRules.deployMonster(full, config, "bag")
		assert.falsy(fullOk)
		assert.equal(fullReason, "PenFull")
		assert.deepEqual(uids(full.inventoryMonsters), { "bag" })
		assert.deepEqual(uids(full.deployedMonsters), { "live" })
	end)

	t.test("recalls a deployed monster and drops that monster's gold per second", function()
		local config = baseConfig()
		local state = emptyState()
		state.deployedMonsters = {
			monster("keep", 2, 1),
			monster("bye", 1, 5),
		}
		state.inventoryMonsters = { monster("bag", 1, 1) }
		local beforeGold = PenIdleRules.calculateGoldPerSec(state, config)
		local deployedRef = state.deployedMonsters
		local ok, recalled = PenIdleRules.recallMonster(state, "bye")
		assert.truthy(ok)
		assert.equal(state.deployedMonsters, deployedRef)
		assert.deepEqual(uids(state.deployedMonsters), { "keep", "bye" })
		assert.deepEqual(uids(recalled.deployedMonsters), { "keep" })
		assert.deepEqual(uids(recalled.inventoryMonsters), { "bag", "bye" })
		assert.equal(PenIdleRules.calculateGoldPerSec(recalled, config), beforeGold - 80)
		assert.equal(recalled.inventoryMonsters[2].gradeId, 5)

		local emptyOk, emptyReason = PenIdleRules.recallMonster(state, "")
		assert.falsy(emptyOk)
		assert.equal(emptyReason, "InvalidUid")
		local recallAny = PenIdleRules.recallMonster :: any
		local typeOk, typeReason = recallAny(state, false)
		assert.falsy(typeOk)
		assert.equal(typeReason, "InvalidUid")

		local storedOk, storedReason = PenIdleRules.recallMonster(state, "bag")
		assert.falsy(storedOk)
		assert.equal(storedReason, "NotDeployed")
		local missingOk, missingReason = PenIdleRules.recallMonster(state, "missing")
		assert.falsy(missingOk)
		assert.equal(missingReason, "MonsterNotFound")
		assert.equal(#state.deployedMonsters, 2)
	end)

	t.test("swaps deployed and inventory monsters while preserving both indices", function()
		local state = emptyState()
		state.deployedMonsters = {
			monster("A", 1, 1),
			monster("B", 2, 3),
			monster("C", 1, 5),
		}
		state.inventoryMonsters = {
			monster("X", 2, 1),
			monster("Y", 1, 4),
			monster("Z", 2, 2),
		}
		local deployedRef = state.deployedMonsters
		local inventoryRef = state.inventoryMonsters
		local ok, swapped = PenIdleRules.swapMonster(state, "B", "Y")
		assert.truthy(ok)
		assert.equal(state.deployedMonsters, deployedRef)
		assert.equal(state.inventoryMonsters, inventoryRef)
		assert.deepEqual(uids(swapped.deployedMonsters), { "A", "Y", "C" })
		assert.equal(swapped.deployedMonsters[2].gradeId, 4)
		assert.deepEqual(uids(swapped.inventoryMonsters), { "X", "B", "Z" })
		assert.equal(swapped.inventoryMonsters[2].monsterId, 2)
		assert.equal(swapped.inventoryMonsters[2].gradeId, 3)
		assert.deepEqual(uids(state.deployedMonsters), { "A", "B", "C" })
		assert.deepEqual(uids(state.inventoryMonsters), { "X", "Y", "Z" })

		local emptyOk, emptyReason = PenIdleRules.swapMonster(state, "", "Y")
		assert.falsy(emptyOk)
		assert.equal(emptyReason, "InvalidUid")
		local otherEmptyOk, otherEmptyReason = PenIdleRules.swapMonster(state, "B", "")
		assert.falsy(otherEmptyOk)
		assert.equal(otherEmptyReason, "InvalidUid")
		local swapAny = PenIdleRules.swapMonster :: any
		local typeOk, typeReason = swapAny(state, "B", 3)
		assert.falsy(typeOk)
		assert.equal(typeReason, "InvalidUid")

		local sameOk, sameReason = PenIdleRules.swapMonster(state, "B", "B")
		assert.falsy(sameOk)
		assert.equal(sameReason, "SameMonster")
		local wrongListOk, wrongListReason = PenIdleRules.swapMonster(state, "Y", "B")
		assert.falsy(wrongListOk)
		assert.equal(wrongListReason, "MonsterNotFound")
		local missingOk, missingReason = PenIdleRules.swapMonster(state, "B", "missing")
		assert.falsy(missingOk)
		assert.equal(missingReason, "MonsterNotFound")
		assert.equal(state.deployedMonsters[2].uid, "B")
	end)

	t.test("autoDeployBest promotes mythic and epic monsters and fills open slots", function()
		local config = baseConfig()
		config.penLevels[1].penSlots = 2
		local crowded = emptyState()
		crowded.deployedMonsters = {
			monster("c1", 1, 1),
			monster("c2", 1, 1),
		}
		crowded.inventoryMonsters = {
			monster("epic", 1, 4),
			monster("mythic", 1, 5),
		}
		local promotedOk, promoted, promotedChanged = PenIdleRules.autoDeployBest(crowded, config)
		assert.truthy(promotedOk)
		assert.equal(promotedChanged, true)
		assert.deepEqual(uids(promoted.deployedMonsters), { "mythic", "epic" })
		assert.deepEqual(uids(promoted.inventoryMonsters), { "c1", "c2" })
		assert.deepEqual(uids(crowded.deployedMonsters), { "c1", "c2" })
		assert.deepEqual(uids(crowded.inventoryMonsters), { "epic", "mythic" })

		local againOk, again, againChanged = PenIdleRules.autoDeployBest(promoted, config)
		assert.truthy(againOk)
		assert.equal(againChanged, false)
		assert.deepEqual(uids(again.deployedMonsters), { "mythic", "epic" })
		assert.truthy(again.deployedMonsters ~= promoted.deployedMonsters)

		local open = emptyState()
		open.penLevel = 2
		open.deployedMonsters = { monster("common", 1, 1) }
		open.inventoryMonsters = { monster("mythic", 1, 5) }
		local filledOk, filled, filledChanged = PenIdleRules.autoDeployBest(open, config)
		assert.truthy(filledOk)
		assert.equal(filledChanged, true)
		assert.deepEqual(uids(filled.deployedMonsters), { "mythic", "common" })
		assert.equal(#filled.inventoryMonsters, 0)
		assert.equal(#open.deployedMonsters, 1)

		local reversed = emptyState()
		reversed.penLevel = 2
		reversed.deployedMonsters = {
			monster("common", 1, 1),
			monster("mythic", 1, 5),
		}
		local stableOk, stable, stableChanged = PenIdleRules.autoDeployBest(reversed, config)
		assert.truthy(stableOk)
		assert.equal(stableChanged, false)
		assert.deepEqual(uids(stable.deployedMonsters), { "common", "mythic" })
		assert.truthy(stable.deployedMonsters ~= reversed.deployedMonsters)
		assert.equal(reversed.deployedMonsters[1].uid, "common")
	end)

	t.test("autoDeployBest tie-breaks by gold, grade, monster id, then uid", function()
		local config = baseConfig()
		config.penLevels[1].penSlots = 2
		local state = emptyState()
		state.deployedMonsters = {
			monster("b", 30, 5),
			monster("c", 40, 4),
		}
		state.inventoryMonsters = {
			monster("a", 30, 5),
			monster("d", 10, 5),
		}
		local ok, ranked, changed = PenIdleRules.autoDeployBest(state, config)
		assert.truthy(ok)
		assert.equal(changed, true)
		assert.deepEqual(uids(ranked.deployedMonsters), { "a", "b" })
		assert.deepEqual(uids(ranked.inventoryMonsters), { "d", "c" })

		config.penLevels[1].penSlots = 1
		local rich = emptyState()
		rich.deployedMonsters = { monster("wolf", 1, 2) }
		rich.inventoryMonsters = { monster("slime", 2, 1) }
		local richOk, richNext, richChanged = PenIdleRules.autoDeployBest(rich, config)
		assert.truthy(richOk)
		assert.equal(richChanged, true)
		assert.deepEqual(uids(richNext.deployedMonsters), { "slime" })
		assert.deepEqual(uids(richNext.inventoryMonsters), { "wolf" })

		local unknown = emptyState()
		unknown.penLevel = 99
		unknown.inventoryMonsters = { monster("m", 1, 5) }
		local badOk, badReason, badChanged = PenIdleRules.autoDeployBest(unknown, config)
		assert.falsy(badOk)
		assert.equal(badReason, "UnknownPenLevel")
		assert.equal(badChanged, false)
		assert.equal(#unknown.inventoryMonsters, 1)

		local idleOk, idleNext, idleChanged = PenIdleRules.autoDeployBest(emptyState(), baseConfig())
		assert.truthy(idleOk)
		assert.equal(idleChanged, false)
		assert.equal(#idleNext.deployedMonsters, 0)
		assert.equal(#idleNext.inventoryMonsters, 0)
	end)

	t.test("releaseMonster deletes an inventory monster and refuses a deployed one", function()
		local state = emptyState()
		state.deployedMonsters = { monster("live", 1, 5) }
		state.inventoryMonsters = {
			monster("keep", 2, 1),
			monster("drop", 1, 4),
		}
		local inventoryRef = state.inventoryMonsters
		local original = state.inventoryMonsters[2]
		local ok, released, removed = PenIdleRules.releaseMonster(state, "drop")
		assert.truthy(ok)
		assert.equal(removed.uid, "drop")
		assert.equal(removed.monsterId, 1)
		assert.equal(removed.gradeId, 4)
		assert.truthy(removed ~= original)
		assert.deepEqual(uids(released.inventoryMonsters), { "keep" })
		assert.deepEqual(uids(released.deployedMonsters), { "live" })
		assert.equal(state.inventoryMonsters, inventoryRef)
		assert.deepEqual(uids(state.inventoryMonsters), { "keep", "drop" })

		local deployedOk, deployedReason, deployedRemoved = PenIdleRules.releaseMonster(state, "live")
		assert.falsy(deployedOk)
		assert.equal(deployedReason, "MonsterDeployed")
		assert.equal(deployedRemoved, nil)

		local missingOk, missingReason, missingRemoved = PenIdleRules.releaseMonster(state, "nope")
		assert.falsy(missingOk)
		assert.equal(missingReason, "MonsterNotFound")
		assert.equal(missingRemoved, nil)

		local emptyOk, emptyReason, emptyRemoved = PenIdleRules.releaseMonster(state, "")
		assert.falsy(emptyOk)
		assert.equal(emptyReason, "InvalidUid")
		assert.equal(emptyRemoved, nil)
		local releaseAny = PenIdleRules.releaseMonster :: any
		local typeOk, typeReason, typeRemoved = releaseAny(state, 4)
		assert.falsy(typeOk)
		assert.equal(typeReason, "InvalidUid")
		assert.equal(typeRemoved, nil)
		assert.equal(#state.inventoryMonsters, 2)

		local both = emptyState()
		both.deployedMonsters = { monster("same", 1, 1) }
		both.inventoryMonsters = { monster("same", 1, 1) }
		local bothOk, bothReason, bothRemoved = PenIdleRules.releaseMonster(both, "same")
		assert.falsy(bothOk)
		assert.equal(bothReason, "MonsterDeployed")
		assert.equal(bothRemoved, nil)
		assert.equal(#both.inventoryMonsters, 1)
	end)

	t.test("scales enclosure gold and stretches the offline cap", function()
		local config = baseConfig()
		local state = emptyState()
		state.gold = 50
		state.lastGoldTickAt = 1000
		state.deployedMonsters = {
			{ uid = "m", monsterId = 1, gradeId = 1 },
		}
		local baseRate = PenIdleRules.calculateGoldPerSec(state, config)
		assert.equal(baseRate, 4)
		assert.equal(PenIdleRules.calculateGoldPerSec(state, config, 1.5), 6)
		assert.equal(PenIdleRules.calculateGoldPerSec(state, config, 0), baseRate)
		assert.equal(PenIdleRules.calculateGoldPerSec(state, config, 0 / 0), baseRate)

		local boosted, earned = PenIdleRules.accrueGold(state, config, 1000 + (48 * 3600), true, 1.5, 1.25)
		local cappedSeconds = 12 * 3600 * 1.25
		assert.equal(earned, 6 * cappedSeconds)
		assert.equal(boosted.gold, 50 + earned)
		assert.equal(state.gold, 50)

		local online, onlineEarned = PenIdleRules.accrueGold(state, config, 1000 + (2 * 3600), false, 1.1, 1.25)
		assert.near(onlineEarned, baseRate * 1.1 * (2 * 3600), 1e-6)
		assert.equal(online.lastGoldTickAt, 1000 + (2 * 3600))
	end)

	t.test("locks eight cage slots and refills only the slot that finished taming", function()
		local config = baseConfig()
		config.maxEggQueue = 8
		local state = emptyState()
		for index = 1, 3 do
			local placedOk, placed = PenIdleRules.placeEgg(state, config, 501, "egg-" .. index, 0)
			assert.truthy(placedOk)
			assert.equal(placed.eggs[index].slotIndex, index)
			state = placed
		end

		local legacyFree = PenIdleRules.assignFreeSlotIndex({
			{ uid = "legacy-a", eggId = 501, placedAt = 0, hatchReadyAt = 1 },
			{ uid = "legacy-b", eggId = 501, placedAt = 0, hatchReadyAt = 1 },
			{ uid = "locked", eggId = 501, placedAt = 0, hatchReadyAt = 1, slotIndex = 3 },
		}, 8)
		assert.equal(legacyFree, 4)
		local displaced = PenIdleRules.assignFreeSlotIndex({
			{ uid = "legacy", eggId = 501, placedAt = 0, hatchReadyAt = 1 },
			{ uid = "locked", eggId = 501, placedAt = 0, hatchReadyAt = 1, slotIndex = 1 },
		}, 8)
		assert.equal(displaced, 3)

		local hatchedOk, hatched, _, hatchedSlot =
			PenIdleRules.hatchEgg(state, config, "egg-1", "Inventory", "mon-1", 15, zeroRng)
		assert.truthy(hatchedOk)
		assert.equal(hatchedSlot, 1)
		assert.equal(#hatched.eggs, 2)
		assert.equal(hatched.eggs[1].uid, "egg-2")
		assert.equal(hatched.eggs[1].slotIndex, 2)
		assert.equal(hatched.eggs[2].uid, "egg-3")
		assert.equal(hatched.eggs[2].slotIndex, 3)
		assert.equal(state.eggs[1].slotIndex, 1)

		local reusedOk, reused = PenIdleRules.placeEgg(hatched, config, 501, "egg-next", 15)
		assert.truthy(reusedOk)
		assert.equal(reused.eggs[3].slotIndex, 1)
		assert.equal(reused.eggs[1].slotIndex, 2)
		assert.equal(reused.eggs[2].slotIndex, 3)

		local filled = emptyState()
		for index = 1, 8 do
			local filledOk, nextState = PenIdleRules.placeEgg(filled, config, 501, "full-" .. index, 0)
			assert.truthy(filledOk)
			assert.equal(nextState.eggs[index].slotIndex, index)
			filled = nextState
		end
		local overflowOk, overflowReason = PenIdleRules.placeEgg(filled, config, 501, "full-9", 0)
		assert.falsy(overflowOk)
		assert.equal(overflowReason, "EggQueueFull")
		assert.equal(#filled.eggs, 8)
		assert.equal(PenIdleRules.assignFreeSlotIndex(filled.eggs, 8), nil)
	end)

	t.test("blocks inventory hatch and recall at the tamed storage cap", function()
		local config = baseConfig()
		config.maxInventoryMonsters = 2
		local state = emptyState()
		state.inventoryMonsters = {
			monster("bag-a", 1, 1),
			monster("bag-b", 2, 1),
		}
		local _, placed = PenIdleRules.placeEgg(state, config, 501, "egg-1", 0)
		local rngCalls = 0
		local function countingRng(): number
			rngCalls += 1
			return 0
		end
		local blockedOk, blockedReason =
			PenIdleRules.hatchEgg(placed, config, "egg-1", "Inventory", "mon-1", 15, countingRng)
		assert.falsy(blockedOk)
		assert.equal(blockedReason, "MonsterInventoryFull")
		assert.equal(rngCalls, 0)
		assert.equal(#placed.eggs, 1)
		assert.equal(placed.eggs[1].uid, "egg-1")
		assert.equal(#placed.inventoryMonsters, 2)
		assert.deepEqual(uids(placed.inventoryMonsters), { "bag-a", "bag-b" })

		local penState = emptyState()
		penState.inventoryMonsters = {
			monster("bag-a", 1, 1),
			monster("bag-b", 2, 1),
		}
		local _, penPlaced = PenIdleRules.placeEgg(penState, config, 501, "egg-pen", 0)
		local penOk, penHatched, penMonster =
			PenIdleRules.hatchEgg(penPlaced, config, "egg-pen", "Pen", "mon-pen", 15, zeroRng)
		assert.truthy(penOk)
		assert.equal(#penHatched.eggs, 0)
		assert.equal(#penHatched.deployedMonsters, 1)
		assert.equal(penMonster.uid, "mon-pen")
		assert.equal(#penHatched.inventoryMonsters, 2)

		local recallState = emptyState()
		recallState.deployedMonsters = { monster("live", 1, 1) }
		recallState.inventoryMonsters = {
			monster("bag-a", 1, 1),
			monster("bag-b", 2, 1),
		}
		local recallOk, recallReason = PenIdleRules.recallMonster(recallState, "live", config)
		assert.falsy(recallOk)
		assert.equal(recallReason, "MonsterInventoryFull")
		assert.deepEqual(uids(recallState.deployedMonsters), { "live" })
		assert.deepEqual(uids(recallState.inventoryMonsters), { "bag-a", "bag-b" })

		local below = emptyState()
		below.deployedMonsters = { monster("live", 1, 1) }
		below.inventoryMonsters = { monster("bag-a", 1, 1) }
		local belowOk, recalled = PenIdleRules.recallMonster(below, "live", config)
		assert.truthy(belowOk)
		assert.deepEqual(uids(recalled.deployedMonsters), {})
		assert.deepEqual(uids(recalled.inventoryMonsters), { "bag-a", "live" })

		local swapState = emptyState()
		swapState.deployedMonsters = { monster("live", 1, 1) }
		swapState.inventoryMonsters = {
			monster("bag-a", 1, 1),
			monster("bag-b", 2, 1),
		}
		local swapOk, swapped = PenIdleRules.swapMonster(swapState, "live", "bag-a")
		assert.truthy(swapOk)
		assert.deepEqual(uids(swapped.deployedMonsters), { "bag-a" })
		assert.deepEqual(uids(swapped.inventoryMonsters), { "live", "bag-b" })

		local over = emptyState()
		over.deployedMonsters = { monster("live", 1, 1) }
		over.inventoryMonsters = {
			monster("bag-a", 1, 1),
			monster("bag-b", 2, 1),
			monster("bag-c", 1, 2),
		}
		local overHatchState = emptyState()
		overHatchState.inventoryMonsters = over.inventoryMonsters
		local _, overPlaced = PenIdleRules.placeEgg(overHatchState, config, 501, "egg-over", 0)
		local overHatchOk, overHatchReason =
			PenIdleRules.hatchEgg(overPlaced, config, "egg-over", "Inventory", "mon-over", 15, countingRng)
		assert.falsy(overHatchOk)
		assert.equal(overHatchReason, "MonsterInventoryFull")
		assert.equal(#overPlaced.eggs, 1)
		local overRecallOk, overRecallReason = PenIdleRules.recallMonster(over, "live", config)
		assert.falsy(overRecallOk)
		assert.equal(overRecallReason, "MonsterInventoryFull")
		local overDeployState = emptyState()
		overDeployState.inventoryMonsters = {
			monster("bag-a", 1, 1),
			monster("bag-b", 2, 1),
			monster("bag-c", 1, 2),
		}
		local overDeployOk, overDeployed = PenIdleRules.deployMonster(overDeployState, config, "bag-c")
		assert.truthy(overDeployOk)
		assert.equal(#overDeployed.inventoryMonsters, 2)
		local overSwapOk, overSwapped = PenIdleRules.swapMonster(over, "live", "bag-a")
		assert.truthy(overSwapOk)
		assert.equal(#overSwapped.inventoryMonsters, 3)
		local overReleaseOk, overReleased = PenIdleRules.releaseMonster(over, "bag-c")
		assert.truthy(overReleaseOk)
		assert.equal(#overReleased.inventoryMonsters, 2)

		local uncappedValues = { nil, 0, -5, 0 / 0, math.huge }
		for _, badLimit in uncappedValues do
			local uncapped = baseConfig()
			uncapped.maxInventoryMonsters = badLimit
			local uncappedState = emptyState()
			uncappedState.inventoryMonsters = {
				monster("bag-a", 1, 1),
				monster("bag-b", 2, 1),
			}
			local _, uncappedPlaced = PenIdleRules.placeEgg(uncappedState, uncapped, 501, "egg-open", 0)
			local openOk, opened =
				PenIdleRules.hatchEgg(uncappedPlaced, uncapped, "egg-open", "Inventory", "mon-open", 15, zeroRng)
			assert.truthy(openOk)
			assert.equal(#opened.inventoryMonsters, 3)
			local openRecall = emptyState()
			openRecall.deployedMonsters = { monster("live", 1, 1) }
			openRecall.inventoryMonsters = {
				monster("bag-a", 1, 1),
				monster("bag-b", 2, 1),
			}
			local openRecallOk, openRecalled = PenIdleRules.recallMonster(openRecall, "live", uncapped)
			assert.truthy(openRecallOk)
			assert.equal(#openRecalled.inventoryMonsters, 3)
		end
	end)
end
