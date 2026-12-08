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
end
